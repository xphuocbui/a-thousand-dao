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

## Canonical House-lot category key order for `auction.house_category_weights`
## (and uniform `1/8` fallback when weights are absent/empty).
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

## Cached per-WorldDB static venue list (`great_seat`/`city` with `market == true`, pre-sorted by `id`
## with precomputed `RngUtils.stable_hash(pid)`) and `place_id -> region_id` map.
## Keyed by `(db_id, place_count)` with `is_same(instance_from_id(db_id), db)` validation (zero WeakRef / RefCounted leaks).
static var _place_cache_db_id: int = 0
static var _place_cache_count: int = -1
static var _place_cache_venue_ids := PackedStringArray()
static var _place_cache_venue_hashes := PackedInt64Array()
static var _place_cache_region_map: Dictionary = {}        # place_id -> region_id
static var _place_cache_places_by_region: Dictionary = {}  # region_id -> Array[String] of place_id

## Cached per-WorldDB set of active (`"announced"` / `"open"`) auction IDs plus `(place_id, fire_season)`
## lookup so settled/cancelled historical auctions are not linearly scanned on every tick/death.
## Invalidates automatically if `db` or `db.count(TABLE)` changes.
static var _active_auc_db_id: int = 0
static var _active_auc_total_count: int = -1
static var _active_auc_ids: Dictionary = {}        # auc_id -> true
static var _auc_by_place_fire: Dictionary = {}     # "place_id|fire_season" -> auc_id

## Cached per-GameData sorted House-lot candidate pools (validated by `instance_from_id`; zero strong refs).
static var _house_gd_id: int = 0
static var _house_cache: Dictionary = {}


## Clears cached per-WorldDB venue and active-auction indices (primarily for test isolation).
static func clear_caches() -> void:
	_place_cache_db_id = 0
	_place_cache_count = -1
	_place_cache_venue_ids.clear()
	_place_cache_venue_hashes.clear()
	_place_cache_region_map.clear()
	_place_cache_places_by_region.clear()
	_active_auc_db_id = 0
	_active_auc_total_count = -1
	_active_auc_ids.clear()
	_auc_by_place_fire.clear()
	_house_gd_id = 0
	_house_cache.clear()


## Evicts per-WorldDB venue and active-auction indices for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	if _place_cache_db_id == db_id:
		_place_cache_db_id = 0
		_place_cache_count = -1
		_place_cache_venue_ids.clear()
		_place_cache_venue_hashes.clear()
		_place_cache_region_map.clear()
		_place_cache_places_by_region.clear()
	if _active_auc_db_id == db_id:
		_active_auc_db_id = 0
		_active_auc_total_count = -1
		_active_auc_ids.clear()
		_auc_by_place_fire.clear()


# --- Config & Pure Formula Helpers ------------------------------------------------

## Returns the `auction` configuration block from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("auction", null)
	return raw as Dictionary if raw is Dictionary else {}


## Picks a House-lot category deterministically in canonical `_HOUSE_CATS` key order
## using `auction.house_category_weights` from `assets/data/economy.json`.
## Falls back to a uniform `1/8` draw over `_HOUSE_CATS` when `house_category_weights`
## is absent, empty, or contains no positive weights for canonical categories.
static func pick_house_category(gd: GameData, arng: RandomNumberGenerator) -> String:
	var raw_w: Variant = config(gd).get("house_category_weights", null)
	if raw_w is Dictionary and not (raw_w as Dictionary).is_empty():
		var wmap: Dictionary = raw_w as Dictionary
		var cats: Array[String] = []
		var weights: Array[float] = []
		var total: float = 0.0
		for cat in _HOUSE_CATS:
			var w: float = maxf(0.0, float(wmap.get(cat, 0.0)))
			if w > 0.0:
				cats.append(cat)
				weights.append(w)
				total += w
		if total > 0.0:
			var u: float = arng.randf() * total
			var acc: float = 0.0
			for i in cats.size():
				acc += weights[i]
				if u < acc:
					return cats[i]
			return cats[cats.size() - 1]
	return _HOUSE_CATS[arng.randi_range(0, _HOUSE_CATS.size() - 1)]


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
	for auc in _active_auctions(db):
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
			_ensure_place_cache(db)
			rid = str(_place_cache_region_map.get(pid, ""))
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
	var cfg: Dictionary = config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _consignor_sect_of(db, lot)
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
		eff_sect_budgets = init_sect_auction_budgets(gd, db, true)

	var use_bidx: bool = budget_idx is Dictionary and int((budget_idx as Dictionary).get("min_thresh", 999999999)) <= afford_floor
	var pool: Array = []
	if not use_bidx:
		pool = pre_pool as Array if pre_pool is Array else _regional_bidder_pool(db, auc, consignor_id)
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
				var s_est: int = sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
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
		var s_est: int = sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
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
	if gd == null or db == null or batch == null or db.count(TABLE) == 0:
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var target_fire: int = int(batch.season) + 2
	var game_seed: int = int(batch.game_seed)
	var added: int = 0

	var aucs: Array = []
	for a in _active_auctions(db):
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
				auc_pool = _regional_bidder_pool_ctx(db, auc, pool_ctx)
			if is_gs_a and gs_budgets == null:
				gs_budgets = init_sect_auction_budgets(gd, db, true)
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
	var cfg: Dictionary = config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _consignor_sect_of(db, lot)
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
		pool = pre_pool as Array if pre_pool is Array else _regional_bidder_pool(db, auc, consignor_id)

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
				var s_est: int = sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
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
			affordable = _affordable_from_budget_idx(budget_idx as Dictionary, reserve, is_gs, consignor_id, consignor_sect_id, sect_budgets_rem)
		else:
			affordable = []
			for npc in pool:
				var nid_a: String = str(npc.id)
				if consignor_id != "" and nid_a == consignor_id:
					continue
				var cm_a: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var se_a: int = sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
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
	builds: BuildGenerator = null,
	shared_econ_idx: Variant = null
) -> Array:
	var news: Array = []
	if gd == null or db == null or db.count(WorldEconomy.TABLE) == 0:
		return news
	var cfg: Dictionary = config(gd)
	var stagger_mod: int = maxi(1, int(cfg.get("stagger_mod", 16)))
	var announce_lead: int = maxi(1, int(cfg.get("auction_announce_seasons", 4)))
	var s_abs: int = MapChange.abs_season(year, season)

	var pool_ctx: Dictionary = {}

	# 1. Pre-fire sweep: cancel fallen-sect auctions & dead NPC consignor lots.
	for auc in _active_auctions(db):
		if _is_venue_closed(db, str(auc.get("place_id", ""))):
			cancel_auction(db, str(auc.id), null, "sect_fallen")
			news.append(_log_auction_news(db, year, season, "auction_cancelled", auc,
				"The scheduled Auction at %s was cancelled after its holding sect fell." % str(auc.get("place_name", auc.get("place_id", "")))))
		else:
			_sweep_dead_npc_lots(db, auc)

	# 2. Identify staggered auctions announcing `announce_lead` (4) seasons ahead AND auctions opening at `s_abs`,
	#    then build one fused per-region summary pass (top-48 smallest IDs for announcing regions + rich/elder
	#    lists for opening regions) so `living_raw()` is scanned at most once per season.
	var target_fire: int = s_abs + announce_lead
	_ensure_place_cache(db)
	var venues: Array = []
	var n_venues: int = _place_cache_venue_ids.size()
	for i in n_venues:
		if posmod(target_fire + _place_cache_venue_hashes[i], stagger_mod) != 0:
			continue
		var pid: String = _place_cache_venue_ids[i]
		if _is_venue_closed(db, pid):
			continue
		if _find_auction(db, pid, target_fire) != "":
			continue
		var p: Dictionary = db.get_record("places", pid)
		if not p.is_empty():
			venues.append(p)

	var to_open: Array = []
	for auc in _active_auctions(db):
		if str(auc.get("status", "")) == "announced" and int(auc.get("fire_season", -1)) == s_abs:
			to_open.append(auc)
	to_open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

	if not venues.is_empty() or (player_id == "" and money != null and not to_open.is_empty()):
		var reserve_arr_s: Array = _MarketEval.reserve_by_realm(gd)
		pool_ctx["_reserve_arr"] = reserve_arr_s
		pool_ctx["season_sold_consignors"] = {}
		var season_idx: Dictionary = _build_season_region_index(gd, db, venues, to_open, player_id, money != null, reserve_arr_s, shared_econ_idx)
		if not season_idx.is_empty():
			pool_ctx["season_idx"] = season_idx

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	if not venues.is_empty():
		pool_ctx["_item_factory"] = ItemFactory.new(gd)
	for p in venues:
		var pid: String = str(p.id)
		var auc_id: String = _create_announced_auction(gd, db, p, s_abs, target_fire, spy, game_seed, builds, pool_ctx)
		if auc_id != "":
			var auc: Dictionary = db.get_record(TABLE, auc_id)
			news.append(_log_auction_news(db, year, season, "auction_announced", auc,
				"%s announced a Periodic Auction opening in %d seasons (%d lots)." % [
					str(auc.get("place_name", pid)), announce_lead, Array(auc.get("lots", [])).size()
				]))

	# 3. Transition scheduled `"announced"` auctions with `fire_season == s_abs` to `"open"`.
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
			resolve_auction_npc_only(gd, db, money, null, auc, s_abs, false, builds, pool_ctx)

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
	for a in _active_auctions(db):
		if str(a.get("status", "")) == "open" and int(a.get("fire_season", 999999)) <= s_abs:
			open_aucs.append(a)
	open_aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var pool_ctx: Dictionary = {}
	for auc in open_aucs:
		if _is_venue_closed(db, str(auc.get("place_id", ""))):
			cancel_auction(db, str(auc.id), player, "sect_fallen")
			continue
		var res: Dictionary = resolve_auction_npc_only(gd, db, money, player, auc, s_abs, false, builds, pool_ctx)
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
				if str(item.get("pavilion_source", "")) in ["pawn", "pawned"]:
					db.set_owner(item, _MarketPavilion.vault_owner(place_id))
				else:
					db.remove("items", iid)
			else:
				var crec: Dictionary = db.peek_record("people", cid)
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
	_mark_auction_inactive(db, auction_id)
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
	builds: BuildGenerator = null,
	pool_ctx: Variant = null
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
	var auc_pool: Variant = null
	var budget_idx: Variant = null
	var reserve_arr: Array = _MarketEval.reserve_by_realm(gd)
	var npc_tags_cache: Dictionary
	var npc_combat_cache: Dictionary
	if pool_ctx is Dictionary:
		var pcd: Dictionary = pool_ctx as Dictionary
		if not pcd.has("npc_tags"):
			pcd["npc_tags"] = {}
		if not pcd.has("npc_combat"):
			pcd["npc_combat"] = {}
		npc_tags_cache = pcd["npc_tags"] as Dictionary
		npc_combat_cache = pcd["npc_combat"] as Dictionary
	else:
		npc_tags_cache = {}
		npc_combat_cache = {}

	for i in lots.size():
		if not (lots[i] is Dictionary):
			continue
		var lot: Dictionary = lots[i] as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var reserve: int = maxi(1, int(lot.get("reserve", 1)))
		var had_rfee: bool = int(lot.get("reserved_listing_fee", 0)) > 0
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
			if budget_idx == null:
				if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_idx"):
					budget_idx = _build_auction_budget_idx_from_season(gd, db, auc, lots, i, pool_ctx as Dictionary, reserve_arr)
				if budget_idx == null:
					auc_pool = _regional_bidder_pool_ctx(db, auc, pool_ctx as Dictionary, false) if pool_ctx is Dictionary else _regional_bidder_pool(db, auc, "")
					budget_idx = _build_auction_budget_idx(gd, db, auc, lots, i, auc_pool as Array, reserve_arr)
			finalists = select_lot_finalists(gd, db, auc, lot, s_abs, sect_budgets_rem, builds, auc_pool, reserve_arr, npc_tags_cache, npc_combat_cache, budget_idx)
			var clr: Dictionary = _clear_npc_only(gd, finalists, reserve)
			winner_info = clr.winner
			hammer = int(clr.hammer)

		var sres: Dictionary = _settle_lot(gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present)
		if str(sres.get("status", "")) == "sold":
			var wid_s: String = str(sres.get("winner_id", ""))
			if wid_s != "":
				npc_tags_cache.erase(wid_s)
				npc_combat_cache.erase(wid_s)
				if budget_idx is Dictionary and (player == null or wid_s != player.id):
					_update_auction_budget_idx(budget_idx as Dictionary, db, wid_s, reserve_arr)
			var cid_s: String = str(lot.get("consignor_id", ""))
			if cid_s != "" and (player == null or cid_s != player.id):
				if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_sold_consignors"):
					((pool_ctx as Dictionary)["season_sold_consignors"] as Dictionary)[cid_s] = true
				if budget_idx is Dictionary:
					_update_auction_budget_idx(budget_idx as Dictionary, db, cid_s, reserve_arr)
		else:
			var cid_u: String = str(lot.get("consignor_id", ""))
			if cid_u != "" and (player == null or cid_u != player.id):
				npc_combat_cache.erase(cid_u)
				if had_rfee:
					if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_sold_consignors"):
						((pool_ctx as Dictionary)["season_sold_consignors"] as Dictionary)[cid_u] = true
					if budget_idx is Dictionary:
						_update_auction_budget_idx(budget_idx as Dictionary, db, cid_u, reserve_arr)
		settled_lots.append(sres)
		if str(sres.get("notice", "")) != "":
			notices.append(str(sres.notice))

	auc["status"] = "settled"
	auc["settled_season"] = s_abs
	auc["live_state"] = {"active": false, "sect_budgets_rem": sect_budgets_rem}
	_mark_auction_inactive(db, str(auc.get("id", "")))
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
	# O(1) short-circuit via WorldDB's claim-box index (eliminates O(N_owners) scan on every NPC death).
	if not db.has_claim_items(person_id):
		return out
	var claim_keys_v: Variant = db._claim_by_person.get(person_id, null)
	var iter_keys: Array = (claim_keys_v as Dictionary).keys() if claim_keys_v is Dictionary else db._owner_ix.keys()
	var suffix: String = ":" + person_id
	for raw_owner in iter_keys:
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
	for auc in _active_auctions(db):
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
	for auc in _active_auctions(db):
		var st: String = str(auc.get("status", ""))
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
		_mark_auction_inactive(db, str(auc.get("id", "")))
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
				if str(item.get("pavilion_source", "")) in ["pawn", "pawned"]:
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
				var crec: Dictionary = db.peek_record("people", consignor_id)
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
	builds: BuildGenerator,
	pool_ctx: Variant = null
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
	_register_active_auction(db, auc_id, place_id, fire_s)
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
	var items: ItemFactory
	if pool_ctx is Dictionary and (pool_ctx as Dictionary).get("_item_factory", null) is ItemFactory:
		items = (pool_ctx as Dictionary)["_item_factory"] as ItemFactory
	else:
		items = ItemFactory.new(gd)
	var house_res_mult: float = float(cfg.get("house_reserve_mult", 1.15))
	var npc_res_mult: float = float(cfg.get("npc_reserve_mult", 0.90))
	var npc_cap: int = mini(lots.size() + 2, target_lots - 1)
	if lots.size() < npc_cap:
		var reg_npcs: Array = _top_k_npcs_for_auction(db, auc, pool_ctx, 48)
		var ix_ready: bool = db._ix_on
		var owner_ix: Dictionary = db._owner_ix
		var items_tbl: Dictionary = db._tables.items if ix_ready else {}
		var ord_map: Dictionary = db._ord if ix_ready else {}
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
				var v_app: int = _v_appraised_fast(gd, items, single_it)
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
	var house_pools: Dictionary = _house_pool_for(gd, items)
	var spawned_max_uses: bool = false
	if is_gs and lots.size() < target_lots and arng.randf() < 0.65:
		var elixir: Dictionary = _spawn_house_max_uses_pill(gd, items, arng, house_pools)
		if not elixir.is_empty():
			elixir["owner_id"] = auc_owner_id
			elixir["consigned"] = true
			elixir["consignor_id"] = ""
			elixir["consigned_auction_id"] = auc_id
			var eid: String = db.add("items", elixir)
			var erec: Dictionary = db.get_record("items", eid)
			var v_app_e: int = _v_appraised_fast(gd, items, erec)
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
		var hit: Dictionary = _spawn_house_lot_item(gd, items, arng, is_gs, house_pools)
		if hit.is_empty():
			continue
		hit["owner_id"] = auc_owner_id
		hit["consigned"] = true
		hit["consignor_id"] = ""
		hit["consigned_auction_id"] = auc_id
		var hid: String = db.add("items", hit)
		var hrec: Dictionary = db.get_record("items", hid)
		var v_app_h: int = _v_appraised_fast(gd, items, hrec)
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


static func _house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	if gd == null:
		return {}
	var gid: int = gd.get_instance_id()
	if _house_gd_id == gid and is_instance_id_valid(_house_gd_id) and is_same(instance_from_id(_house_gd_id), gd):
		return _house_cache
	var max_uses_pills: Array[String] = []
	for r in gd.recipes():
		if not (r is Dictionary):
			continue
		var eff_v: Variant = r.get("effect", null)
		if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0:
			var rid: String = str(r.get("id", ""))
			if rid != "":
				max_uses_pills.append(rid)
	max_uses_pills.sort()

	var bp_g2: Array[String] = []
	var bp_g23: Array[String] = []
	if gd.registry != null and gd.registry.has_file("items_named"):
		for nv in Array(gd.file("items_named").get("named", [])):
			if nv is Dictionary:
				var nd: Dictionary = nv as Dictionary
				var g: int = int(nd.get("grade", -1))
				var nid: String = str(nd.get("id", ""))
				if nid != "" and (g == 2 or g == 3) and items.is_craftable_named(nid):
					if g == 2:
						bp_g2.append(nid)
					bp_g23.append(nid)
	bp_g2.sort()
	bp_g23.sort()

	var dm_g2: Array[String] = []
	var dm_g23: Array[String] = []
	if gd.registry != null and gd.registry.has_file("crafting_diagrams"):
		for dv in Array(gd.file("crafting_diagrams").get("diagrams", [])):
			if dv is Dictionary:
				var dd: Dictionary = dv as Dictionary
				var g: int = int(dd.get("grade", -1))
				var did: String = str(dd.get("id", ""))
				if did != "" and did != "truong_xa" and (g == 2 or g == 3):
					if g == 2:
						dm_g2.append(did)
					dm_g23.append(did)
	dm_g2.sort()
	dm_g23.sort()

	var fams: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var fm: Variant = gd.file("creatures_linh_thu").get("beast_families", null)
		if fm is Dictionary:
			for k in (fm as Dictionary).keys():
				fams.append(str(k))
	fams.sort()

	var sps: Array[String] = []
	if gd.registry != null and gd.registry.has_file("creatures_linh_trung"):
		var sm: Variant = gd.file("creatures_linh_trung").get("species", null)
		if sm is Dictionary:
			for k in (sm as Dictionary).keys():
				sps.append(str(k))
	sps.sort()

	_house_gd_id = gid
	_house_cache = {
		"max_uses_pills": max_uses_pills,
		"bp_g2": bp_g2,
		"bp_g23": bp_g23,
		"dm_g2": dm_g2,
		"dm_g23": dm_g23,
		"beast_fams": fams,
		"insect_sps": sps,
	}
	return _house_cache


static func _spawn_house_max_uses_pill(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, house_pools: Dictionary = {}) -> Dictionary:
	var pools: Dictionary = house_pools if not house_pools.is_empty() else _house_pool_for(gd, items)
	var cands: Array = pools.get("max_uses_pills", []) as Array
	if cands.is_empty():
		return {}
	var chosen: String = str(cands[arng.randi_range(0, cands.size() - 1)])
	return items.pill(chosen, 1, 1)


static func _spawn_house_lot_item(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool, house_pools: Dictionary = {}) -> Dictionary:
	var pools: Dictionary = house_pools if not house_pools.is_empty() else _house_pool_for(gd, items)
	var cat: String = pick_house_category(gd, arng)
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
			var bps: Array = (pools.get("bp_g23", []) if is_great_seat else pools.get("bp_g2", [])) as Array
			if bps.is_empty():
				return items.artifact(arng, 2, 2)
			return items.artifact_blueprint(str(bps[arng.randi_range(0, bps.size() - 1)]), 1)
		"diagram_manual":
			var dms: Array = (pools.get("dm_g23", []) if is_great_seat else pools.get("dm_g2", [])) as Array
			if dms.is_empty():
				return items.artifact(arng, 2, 2)
			return items.diagram_manual(str(dms[arng.randi_range(0, dms.size() - 1)]))
		"talisman_pattern":
			var pb_tier_p: int = 3 if (is_great_seat and arng.randf() < 0.4) else 2
			return items.talisman_pattern("phu_bao_t%d" % pb_tier_p, pb_tier_p, true)
		"storage":
			var sr: int = arng.randi_range(3, 5) if is_great_seat else arng.randi_range(3, 4)
			return items.storage(sr)
		"beast_egg":
			var fams: Array = pools.get("beast_fams", []) as Array
			if fams.is_empty():
				return items.storage(3)
			var er: int = arng.randi_range(3, 4) if is_great_seat else 3
			return items.beast_egg(str(fams[arng.randi_range(0, fams.size() - 1)]), er)
		"insect_brood":
			var sps: Array = pools.get("insect_sps", []) as Array
			if sps.is_empty():
				return items.storage(3)
			return items.insect_brood(str(sps[arng.randi_range(0, sps.size() - 1)]), 1)
	return items.artifact(arng, 2, 2)


# --- Internal Helpers -------------------------------------------------------------

static func _ensure_place_cache(db: WorldDB) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	var pcount: int = db.count("places")
	if _place_cache_db_id == db_id and _place_cache_count == pcount \
			and is_instance_id_valid(_place_cache_db_id) \
			and is_same(instance_from_id(_place_cache_db_id), db):
		return
	_place_cache_db_id = db_id
	_place_cache_count = pcount
	_place_cache_venue_ids.clear()
	_place_cache_venue_hashes.clear()
	_place_cache_region_map.clear()
	_place_cache_places_by_region.clear()
	var vids: Array[String] = []
	for p in db.all("places"):
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var rid: String = str(p.get("region_id", ""))
		_place_cache_region_map[pid] = rid
		if rid != "":
			if not _place_cache_places_by_region.has(rid):
				_place_cache_places_by_region[rid] = []
			(_place_cache_places_by_region[rid] as Array).append(pid)
		if not bool(p.get("market", false)):
			continue
		var pk: String = str(p.get("kind", ""))
		if pk == "great_seat" or pk == "city":
			vids.append(pid)
	vids.sort()
	var n: int = vids.size()
	_place_cache_venue_ids.resize(n)
	_place_cache_venue_hashes.resize(n)
	for i in n:
		var vid: String = vids[i]
		_place_cache_venue_ids[i] = vid
		_place_cache_venue_hashes[i] = int(RngUtils.stable_hash(vid))


static func _ensure_active_auctions(db: WorldDB) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	var acount: int = db.count(TABLE)
	if _active_auc_db_id == db_id and _active_auc_total_count == acount \
			and is_instance_id_valid(_active_auc_db_id) \
			and is_same(instance_from_id(_active_auc_db_id), db):
		return
	_active_auc_db_id = db_id
	_active_auc_total_count = acount
	_active_auc_ids.clear()
	_auc_by_place_fire.clear()
	if acount == 0:
		return
	for raw_a in db.all(TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		var st: String = str(a.get("status", ""))
		if st == "announced" or st == "open":
			_active_auc_ids[aid] = true
		var pfk: String = "%s|%d" % [str(a.get("place_id", "")), int(a.get("fire_season", -1))]
		if not _auc_by_place_fire.has(pfk):
			_auc_by_place_fire[pfk] = aid


static func _active_auctions(db: WorldDB) -> Array:
	var out: Array = []
	if db == null or db.count(TABLE) == 0:
		return out
	_ensure_active_auctions(db)
	var stale: Array = []
	for aid_v in _active_auc_ids:
		var aid: String = str(aid_v)
		var auc: Dictionary = db.get_record(TABLE, aid)
		if auc.is_empty():
			stale.append(aid)
			continue
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			stale.append(aid)
			continue
		out.append(auc)
	for sid in stale:
		_active_auc_ids.erase(sid)
	return out


static func _register_active_auction(db: WorldDB, auc_id: String, place_id: String, fire_season: int) -> void:
	if db == null or auc_id == "":
		return
	var db_id: int = db.get_instance_id()
	var acount: int = db.count(TABLE)
	if _active_auc_db_id == db_id and _active_auc_total_count == acount - 1 \
			and is_instance_id_valid(_active_auc_db_id) \
			and is_same(instance_from_id(_active_auc_db_id), db):
		_active_auc_total_count = acount
		_active_auc_ids[auc_id] = true
		var pfk: String = "%s|%d" % [place_id, fire_season]
		if not _auc_by_place_fire.has(pfk):
			_auc_by_place_fire[pfk] = auc_id
	else:
		_active_auc_total_count = -1


static func _mark_auction_inactive(db: WorldDB, auc_id: String) -> void:
	if db == null or auc_id == "":
		return
	if _active_auc_db_id == db.get_instance_id() \
			and is_instance_id_valid(_active_auc_db_id) \
			and is_same(instance_from_id(_active_auc_db_id), db):
		_active_auc_ids.erase(auc_id)


static func _find_auction(db: WorldDB, place_id: String, fire_season: int) -> String:
	if db == null or db.count(TABLE) == 0:
		return ""
	_ensure_active_auctions(db)
	return str(_auc_by_place_fire.get("%s|%d" % [place_id, fire_season], ""))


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
		return str(db.peek_record("people", cid).get("sect_id", ""))
	return ""


static func _auction_has_player_lot(auc: Dictionary, player_id: String) -> bool:
	if player_id == "":
		return false
	for raw_l in Array(auc.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("consignor_id", "")) == player_id:
			return true
	return false


static func _sort_npcs_by_id(arr: Array) -> void:
	var n: int = arr.size()
	if n <= 1:
		return
	var id_map: Dictionary = {}
	var ids := PackedStringArray()
	ids.resize(n)
	for i in n:
		var p: Dictionary = arr[i] as Dictionary
		var pid: String = str(p.id)
		ids[i] = pid
		id_map[pid] = p
	ids.sort()
	for i in n:
		arr[i] = id_map[ids[i]]


static func _collect_allowed_regions(db: WorldDB, place_id: String, reg_id: String, market_sect_id: String, out_regs: Dictionary) -> bool:
	var eff_reg: String = reg_id
	if eff_reg == "" and place_id != "":
		eff_reg = str(_place_cache_region_map.get(place_id, ""))
	var place_reg: String = str(_place_cache_region_map.get(place_id, "")) if place_id != "" else ""
	var local_regs: Dictionary = {}
	if eff_reg != "":
		local_regs[eff_reg] = true
	if market_sect_id != "":
		var mrec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(market_sect_id))
		var mregs: Variant = mrec.get("regions", null)
		if mregs is Dictionary:
			for rk in (mregs as Dictionary):
				var rks: String = str(rk)
				if rks != "":
					local_regs[rks] = true
	if local_regs.is_empty():
		return false
	if place_id != "" and (place_reg == "" or not local_regs.has(place_reg)):
		return false
	for rk in local_regs:
		out_regs[rk] = true
	return true


static func _top_k_npcs_by_id(arr: Array, k: int) -> Array:
	var n: int = arr.size()
	if n <= 1 or k <= 0:
		return arr.slice(0, maxi(0, k)) if n > 0 and k > 0 else []
	if n <= k * 2:
		var cp: Array = arr.duplicate()
		_sort_npcs_by_id(cp)
		return cp if n <= k else cp.slice(0, k)
	var top_ids: Array[String] = []
	var id_map: Dictionary = {}
	var cutoff: String = ""
	for raw_p in arr:
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.id)
		if top_ids.size() < k:
			top_ids.append(pid)
			id_map[pid] = p
			if top_ids.size() == k:
				top_ids.sort()
				cutoff = top_ids[k - 1]
		elif pid < cutoff:
			var evicted: String = top_ids[k - 1]
			id_map.erase(evicted)
			id_map[pid] = p
			var ins: int = k - 2
			while ins >= 0 and top_ids[ins] > pid:
				top_ids[ins + 1] = top_ids[ins]
				ins -= 1
			top_ids[ins + 1] = pid
			cutoff = top_ids[k - 1]
	if top_ids.size() < k:
		top_ids.sort()
	var out: Array = []
	out.resize(top_ids.size())
	for i in top_ids.size():
		out[i] = id_map[top_ids[i]]
	return out


static func _v_appraised_fast(gd: GameData, items: ItemFactory, item: Dictionary) -> int:
	if gd == null or item.is_empty():
		return 1
	var kind: String = str(item.get("kind", ""))
	if kind == "artifact":
		return _MarketAppraisal.v_appraised(gd, item)
	if kind == "talisman":
		if bool(item.get("is_phu_bao", false)):
			return items.phu_bao_value(item)
		return maxi(1, items.talisman_value(item))
	return maxi(1, items.value_of(item))


static func _build_season_region_index(
	gd: GameData,
	db: WorldDB,
	venues: Array,
	to_open: Array,
	player_id: String,
	has_money: bool,
	reserve_arr: Array,
	shared_econ_idx: Variant = null
) -> Dictionary:
	_ensure_place_cache(db)
	var ann_k: int = 48
	var ann_regs: Dictionary = {}
	for p in venues:
		var pd: Dictionary = p as Dictionary
		var pid: String = str(pd.get("id", ""))
		_collect_allowed_regions(db, pid, str(pd.get("region_id", "")), MoneyLedger.market_sect_of(db, pid), ann_regs)

	var open_regs: Dictionary = {}
	var reg_min_thresh_map: Dictionary = {}
	var reg_need_gs_map: Dictionary = {}
	var auc_open_meta: Dictionary = {}
	if player_id == "" and has_money:
		for auc_v in to_open:
			var auc: Dictionary = auc_v as Dictionary
			if _auction_has_player_lot(auc, player_id):
				continue
			var aid: String = str(auc.get("id", ""))
			if aid == "":
				continue
			var local_regs: Dictionary = {}
			if not _collect_allowed_regions(db, str(auc.get("place_id", "")), str(auc.get("region_id", "")), str(auc.get("market_sect_id", "")), local_regs):
				continue
			var is_gs: bool = bool(auc.get("is_great_seat", false))
			var eval_cache_v: Variant = auc.get("eval_cache", null)
			var eval_cache_empty: bool = not (eval_cache_v is Dictionary) or (eval_cache_v as Dictionary).is_empty()
			var lots_v: Variant = auc.get("lots", null)
			var lots_arr: Array = lots_v as Array if lots_v is Array else []
			var min_thresh: int = 999999999
			var lot_consignors: Dictionary = {}
			for lj_v in lots_arr:
				if not (lj_v is Dictionary):
					continue
				var lj: Dictionary = lj_v as Dictionary
				if str(lj.get("status", "pending")) != "pending":
					continue
				var rj: int = maxi(1, int(lj.get("reserve", 1)))
				if rj < min_thresh:
					min_thresh = rj
				var cid_j: String = str(lj.get("consignor_id", ""))
				if cid_j != "":
					lot_consignors[cid_j] = true
				if eval_cache_empty:
					var it_j: Dictionary = db.get_record("items", str(lj.get("item_id", "")))
					if not it_j.is_empty() and str(it_j.get("kind", "")) == "artifact":
						var vj: int = int(lj.get("v_appraised", _MarketAppraisal.v_appraised(gd, it_j)))
						var af_j: int = int(floor(0.90 * float(maxi(rj, int(floor(0.55 * float(vj)))))))
						if af_j < min_thresh:
							min_thresh = af_j
			if min_thresh == 999999999:
				min_thresh = 1
			auc_open_meta[aid] = {
				"regs": local_regs.keys(),
				"allowed_regs": local_regs,
				"min_thresh": min_thresh,
				"is_gs": is_gs,
				"lot_consignors": lot_consignors,
			}
			for rk in local_regs:
				open_regs[rk] = true
				if not reg_min_thresh_map.has(rk) or min_thresh < int(reg_min_thresh_map[rk]):
					reg_min_thresh_map[rk] = min_thresh
				if is_gs:
					reg_need_gs_map[rk] = true

	var reg_to_idx: Dictionary = {}
	var reg_list: Array[String] = []
	for rk in ann_regs:
		var rks: String = str(rk)
		if not reg_to_idx.has(rks):
			reg_to_idx[rks] = reg_list.size()
			reg_list.append(rks)
	for rk in open_regs:
		var rks: String = str(rk)
		if not reg_to_idx.has(rks):
			reg_to_idx[rks] = reg_list.size()
			reg_list.append(rks)

	var n_regs: int = reg_list.size()
	if n_regs == 0:
		return {}

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	var min_res_f: float = 0.0
	for ri in r_sz:
		var rv: float = float(reserve_arr[ri])
		res_f[ri] = rv
		if ri == 0 or rv < min_res_f:
			min_res_f = rv

	var use_soa: bool = false
	var soa_recs: Array = []
	var soa_reg := PackedInt32Array()
	var soa_rl := PackedInt32Array()
	var soa_reg_ids := PackedStringArray()
	var soa_slot := PackedInt32Array()
	var soa_has_deaths: bool = false
	var final_purses := PackedFloat64Array()
	var head_upd: Dictionary = {}
	var has_head_upd: bool = false
	var slot_ids := PackedStringArray()
	if shared_econ_idx is Dictionary:
		var sxd: Dictionary = shared_econ_idx as Dictionary
		if sxd.has("soa_recs") and sxd.has("soa_reg") and sxd.has("soa_rl") and sxd.has("soa_reg_ids"):
			soa_recs = sxd["soa_recs"] as Array
			soa_reg = sxd["soa_reg"] as PackedInt32Array
			soa_rl = sxd["soa_rl"] as PackedInt32Array
			soa_reg_ids = sxd["soa_reg_ids"] as PackedStringArray
			if soa_reg.size() == soa_recs.size() and soa_rl.size() == soa_recs.size() and soa_reg_ids.size() == db.count("regions"):
				use_soa = true
				soa_has_deaths = bool(sxd.get("soa_has_deaths", false))
				if sxd.has("soa_slot"):
					var ss_v: PackedInt32Array = sxd["soa_slot"] as PackedInt32Array
					if ss_v.size() == soa_recs.size():
						soa_slot = ss_v
						if db._slots_on:
							slot_ids = db._slot_ids
				if sxd.has("final_purses"):
					var fp_v: PackedFloat64Array = sxd["final_purses"] as PackedFloat64Array
					if fp_v.size() == soa_recs.size():
						final_purses = fp_v
						var hu_v: Variant = sxd.get("head_purse_updates", null)
						if hu_v is Dictionary and not (hu_v as Dictionary).is_empty():
							if not soa_slot.is_empty():
								head_upd = hu_v as Dictionary
								has_head_upd = true
							else:
								final_purses = PackedFloat64Array()

	var place_to_ridx: Dictionary = {}
	var reg_flags := PackedByteArray()   # bit 1: ann, bit 2: open, bit 4: gs
	reg_flags.resize(n_regs)
	var reg_min_thresh := PackedInt32Array()
	reg_min_thresh.resize(n_regs)
	var reg_min_purse := PackedFloat64Array()
	reg_min_purse.resize(n_regs)
	var reg_top_ids: Array = []
	reg_top_ids.resize(n_regs)
	var reg_top_map: Array = []
	reg_top_map.resize(n_regs)
	var reg_top_cut: Array[String] = []
	reg_top_cut.resize(n_regs)
	var reg_rich: Array = []
	reg_rich.resize(n_regs)
	var reg_elders: Array = []
	reg_elders.resize(n_regs)

	for i in n_regs:
		var rk: String = reg_list[i]
		if not use_soa:
			var plist_v: Variant = _place_cache_places_by_region.get(rk, null)
			if plist_v is Array:
				for pid_w in (plist_v as Array):
					place_to_ridx[pid_w] = i
		var fl: int = 0
		if ann_regs.has(rk):
			fl |= 1
			var empty_ids: Array[String] = []
			reg_top_ids[i] = empty_ids
			reg_top_map[i] = {}
			reg_top_cut[i] = "\uffff"
		if open_regs.has(rk):
			fl |= 2
			var mt: int = int(reg_min_thresh_map[rk])
			reg_min_thresh[i] = mt
			reg_min_purse[i] = float(mt) + min_res_f - 1e-6
			reg_rich[i] = []
			if reg_need_gs_map.has(rk):
				fl |= 4
				reg_elders[i] = []
		reg_flags[i] = fl

	if use_soa:
		var n_soa_regs: int = soa_reg_ids.size()
		var soa_to_local_ridx := PackedInt32Array()
		soa_to_local_ridx.resize(n_soa_regs)
		soa_to_local_ridx.fill(-1)
		for sri in n_soa_regs:
			var lr_v: Variant = reg_to_idx.get(soa_reg_ids[sri])
			if lr_v != null:
				soa_to_local_ridx[sri] = int(lr_v)
		var use_fp: bool = not final_purses.is_empty()
		var use_slot_ids: bool = not soa_slot.is_empty() and not slot_ids.is_empty()
		var slot_ids_sz: int = slot_ids.size()
		var rl_exact: bool = (r_max == 4)
		var n_soa: int = soa_recs.size()
		for k in n_soa:
			var sri: int = soa_reg[k]
			if sri < 0 or sri >= n_soa_regs:
				continue
			var ridx: int = soa_to_local_ridx[sri]
			if ridx < 0:
				continue
			var p: Dictionary = soa_recs[k] as Dictionary
			if soa_has_deaths and not bool(p.get("alive", false)):
				continue
			var fl: int = reg_flags[ridx]
			if (fl & 1) != 0:
				var pid_s: String = ""
				if use_slot_ids:
					var sl_k: int = soa_slot[k]
					if sl_k >= 0 and sl_k < slot_ids_sz:
						pid_s = slot_ids[sl_k]
				if pid_s == "":
					var pid_v: Variant = p.get("id")
					if pid_v is String:
						pid_s = pid_v as String
				if pid_s != "" and pid_s < reg_top_cut[ridx]:
					var tids: Array[String] = reg_top_ids[ridx] as Array[String]
					tids.append(pid_s)
					(reg_top_map[ridx] as Dictionary)[pid_s] = p
					var tsz: int = tids.size()
					if tsz == ann_k and reg_top_cut[ridx] == "\uffff":
						tids.sort()
						reg_top_cut[ridx] = tids[ann_k - 1]
					elif tsz >= 128:
						tids.sort()
						tids.resize(ann_k)
						reg_top_cut[ridx] = tids[ann_k - 1]
			if (fl & 2) != 0:
				var purse: float
				if use_fp:
					purse = final_purses[k]
					if has_head_upd:
						var sl_h: int = soa_slot[k]
						if head_upd.has(sl_h):
							purse = float(head_upd[sl_h])
				else:
					var lt_v: Variant = p.get("linh_thach")
					purse = float(lt_v) if lt_v != null else 0.0
				var rich_cand: bool = purse >= reg_min_purse[ridx]
				var elder_cand: bool = false
				if (fl & 4) != 0:
					var rk_v: Variant = p.get("sect_rank")
					if rk_v == "truong_lao" or rk_v == "tong_chu":
						elder_cand = true
				if rich_cand or elder_cand:
					if str(p.get("id", "")) == "":
						continue
					if rich_cand:
						var r_clamped: int
						if rl_exact:
							r_clamped = soa_rl[k]
						else:
							var r_idx: int = int(p.get("realm_index", 0))
							r_clamped = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
						if int(floor(purse - res_f[r_clamped])) >= reg_min_thresh[ridx]:
							(reg_rich[ridx] as Array).append(p)
					if elder_cand:
						(reg_elders[ridx] as Array).append(p)
	else:
		var liv: Array = db.living_raw()
		for p: Dictionary in liv:
			var ridx: int = int(place_to_ridx.get(p.get("location_id"), -1))
			if ridx < 0:
				continue
			var fl: int = reg_flags[ridx]
			var valid_checked: bool = false
			if (fl & 1) != 0:
				var pid_v: Variant = p.get("id")
				if pid_v is String:
					var pid_s: String = pid_v as String
					if pid_s != "" and pid_s < reg_top_cut[ridx]:
						if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
							continue
						valid_checked = true
						var tids: Array[String] = reg_top_ids[ridx] as Array[String]
						tids.append(pid_s)
						(reg_top_map[ridx] as Dictionary)[pid_s] = p
						var tsz: int = tids.size()
						if tsz == ann_k and reg_top_cut[ridx] == "\uffff":
							tids.sort()
							reg_top_cut[ridx] = tids[ann_k - 1]
						elif tsz >= 128:
							tids.sort()
							tids.resize(ann_k)
							reg_top_cut[ridx] = tids[ann_k - 1]
			if (fl & 2) != 0:
				var lt_v: Variant = p.get("linh_thach")
				var purse: float = float(lt_v) if lt_v != null else 0.0
				var rich_cand: bool = purse >= reg_min_purse[ridx]
				var elder_cand: bool = false
				if (fl & 4) != 0:
					var rk_v: Variant = p.get("sect_rank")
					if rk_v == "truong_lao" or rk_v == "tong_chu":
						elder_cand = true
				if rich_cand or elder_cand:
					if not valid_checked:
						if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
							continue
					if str(p.get("id", "")) == "":
						continue
					if rich_cand:
						var r_idx: int = int(p.get("realm_index", 0))
						var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
						if int(floor(purse - res_f[r_clamped])) >= reg_min_thresh[ridx]:
							(reg_rich[ridx] as Array).append(p)
					if elder_cand:
						(reg_elders[ridx] as Array).append(p)

	var reg_top_npcs: Array = []
	reg_top_npcs.resize(n_regs)
	for i in n_regs:
		if (reg_flags[i] & 1) != 0:
			var tids: Array[String] = reg_top_ids[i] as Array[String]
			tids.sort()
			var take_n: int = mini(ann_k, tids.size())
			var tmap: Dictionary = reg_top_map[i] as Dictionary
			var top_npcs: Array = []
			top_npcs.resize(take_n)
			for ti in take_n:
				top_npcs[ti] = tmap[tids[ti]]
			reg_top_npcs[i] = top_npcs

	return {
		"ann_top_k": ann_k,
		"reg_to_idx": reg_to_idx,
		"ann_regs": ann_regs,
		"open_regs": open_regs,
		"reg_top_npcs": reg_top_npcs,
		"reg_rich": reg_rich,
		"reg_elders": reg_elders,
		"auc_open_meta": auc_open_meta,
	}


static func _top_k_npcs_for_auction(db: WorldDB, auc: Dictionary, pool_ctx: Variant, k: int) -> Array:
	if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_idx"):
		var sidx: Dictionary = (pool_ctx as Dictionary)["season_idx"] as Dictionary
		if k <= int(sidx.get("ann_top_k", 0)):
			_ensure_place_cache(db)
			var local_regs: Dictionary = {}
			if _collect_allowed_regions(db, str(auc.get("place_id", "")), str(auc.get("region_id", "")), str(auc.get("market_sect_id", "")), local_regs):
				var ann_regs: Dictionary = sidx["ann_regs"] as Dictionary
				var all_ok: bool = true
				for rk in local_regs:
					if not ann_regs.has(rk):
						all_ok = false
						break
				if all_ok:
					var reg_to_idx: Dictionary = sidx["reg_to_idx"] as Dictionary
					var reg_top_npcs: Array = sidx["reg_top_npcs"] as Array
					if local_regs.size() == 1:
						var only_rk: String = str(local_regs.keys()[0])
						var bucket: Array = reg_top_npcs[int(reg_to_idx[only_rk])] as Array
						return bucket if bucket.size() <= k else bucket.slice(0, k)
					var merged: Array = []
					for rk in local_regs:
						merged.append_array(reg_top_npcs[int(reg_to_idx[rk])] as Array)
					return _top_k_npcs_by_id(merged, k)
	var pool: Array = _regional_bidder_pool_ctx(db, auc, pool_ctx as Dictionary, false) if pool_ctx is Dictionary else _regional_bidder_pool(db, auc, "")
	return _top_k_npcs_by_id(pool, k)


static func _build_auction_budget_idx_from_season(
	_gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	_lots: Array,
	_start_idx: int,
	pool_ctx: Dictionary,
	reserve_arr: Array
) -> Variant:
	var sidx: Dictionary = pool_ctx["season_idx"] as Dictionary
	var aid: String = str(auc.get("id", ""))
	var auc_meta_map: Dictionary = sidx["auc_open_meta"] as Dictionary
	if not auc_meta_map.has(aid):
		return null
	var meta: Dictionary = auc_meta_map[aid] as Dictionary
	var allowed_regs: Dictionary = meta["allowed_regs"] as Dictionary
	var regs: Array = meta["regs"] as Array
	var is_gs: bool = bool(meta["is_gs"])
	var min_thresh: int = int(meta["min_thresh"])
	var lot_consignors: Dictionary = meta["lot_consignors"] as Dictionary
	var reg_to_idx: Dictionary = sidx["reg_to_idx"] as Dictionary
	var reg_rich: Array = sidx["reg_rich"] as Array
	var reg_elders: Array = sidx["reg_elders"] as Array

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	for ri in r_sz:
		res_f[ri] = float(reserve_arr[ri])

	var cash_entries: Array = []
	var elders: Array = []
	var entry_by_id: Dictionary = {}
	var consignor_npcs: Dictionary = {}

	for rk in regs:
		var ridx: int = int(reg_to_idx[rk])
		for raw_npc in (reg_rich[ridx] as Array):
			var npc: Dictionary = raw_npc as Dictionary
			var nid: String = str(npc.id)
			var r_idx: int = int(npc.get("realm_index", 0))
			var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
			var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
			if cm < 0:
				cm = 0
			var is_elder: bool = false
			var sid: String = ""
			if is_gs:
				var rk_v: Variant = npc.get("sect_rank", "")
				if rk_v == "truong_lao" or rk_v == "tong_chu":
					is_elder = true
					sid = str(npc.get("sect_id", ""))
			if cm >= min_thresh:
				var ent := {
					"npc": npc,
					"nid": nid,
					"cash_max": cm,
					"realm": r_idx,
					"is_elder": is_elder,
					"sect_id": sid,
					"in_cash": true,
				}
				cash_entries.append(ent)
				entry_by_id[nid] = ent
				if is_elder:
					elders.append(ent)
			elif is_elder:
				var e_ent := {
					"npc": npc,
					"nid": nid,
					"cash_max": cm,
					"realm": r_idx,
					"is_elder": true,
					"sect_id": sid,
					"in_cash": false,
				}
				elders.append(e_ent)
				entry_by_id[nid] = e_ent
		if is_gs:
			var elist_v: Variant = reg_elders[ridx]
			if elist_v is Array:
				for raw_npc in (elist_v as Array):
					var npc: Dictionary = raw_npc as Dictionary
					var nid: String = str(npc.id)
					if entry_by_id.has(nid):
						continue
					var r_idx: int = int(npc.get("realm_index", 0))
					var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
					var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
					if cm < 0:
						cm = 0
					var in_c: bool = cm >= min_thresh
					var e_ent := {
						"npc": npc,
						"nid": nid,
						"cash_max": cm,
						"realm": r_idx,
						"is_elder": true,
						"sect_id": str(npc.get("sect_id", "")),
						"in_cash": in_c,
					}
					elders.append(e_ent)
					entry_by_id[nid] = e_ent
					if in_c:
						cash_entries.append(e_ent)

	# Any NPC consignor whose purse grew from an earlier auction settlement in this same season.
	var sold_c_v: Variant = pool_ctx.get("season_sold_consignors", null)
	if sold_c_v is Dictionary and not (sold_c_v as Dictionary).is_empty():
		for cid_k in (sold_c_v as Dictionary):
			var cid: String = str(cid_k)
			if entry_by_id.has(cid):
				continue
			var npc: Dictionary = db.peek_record("people", cid)
			if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
				continue
			var pr: String = str(_place_cache_region_map.get(str(npc.get("location_id", "")), ""))
			if not allowed_regs.has(pr):
				continue
			var r_idx: int = int(npc.get("realm_index", 0))
			var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
			var cm: int = int(floor(float(npc.get("linh_thach", 0.0)) - res_f[r_clamped]))
			if cm < min_thresh:
				continue
			var is_elder: bool = false
			var sid: String = ""
			if is_gs:
				var rk_v: Variant = npc.get("sect_rank", "")
				if rk_v == "truong_lao" or rk_v == "tong_chu":
					is_elder = true
					sid = str(npc.get("sect_id", ""))
			var ent := {
				"npc": npc,
				"nid": cid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": is_elder,
				"sect_id": sid,
				"in_cash": true,
			}
			cash_entries.append(ent)
			entry_by_id[cid] = ent
			if is_elder:
				elders.append(ent)

	# Track regional consignors of this auction's pending lots so selling Lot k can promote them for Lot k+1.
	if not lot_consignors.is_empty():
		for cid_k in lot_consignors:
			var cid: String = str(cid_k)
			if entry_by_id.has(cid):
				continue
			var npc: Dictionary = db.peek_record("people", cid)
			if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
				continue
			var pr: String = str(_place_cache_region_map.get(str(npc.get("location_id", "")), ""))
			if allowed_regs.has(pr):
				consignor_npcs[cid] = npc

	cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["cash_max"]) > int(b["cash_max"])
	)
	return {
		"min_thresh": min_thresh,
		"is_gs": is_gs,
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": entry_by_id,
		"consignor_npcs": consignor_npcs,
	}


static func _build_auction_budget_idx(
	gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	lots: Array,
	start_idx: int,
	pool: Array,
	reserve_arr: Array
) -> Dictionary:
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var eval_cache_v: Variant = auc.get("eval_cache", null)
	var eval_cache_empty: bool = not (eval_cache_v is Dictionary) or (eval_cache_v as Dictionary).is_empty()
	var min_thresh: int = 999999999
	var lot_consignors: Dictionary = {}
	for j in range(start_idx, lots.size()):
		if not (lots[j] is Dictionary):
			continue
		var lj: Dictionary = lots[j] as Dictionary
		if str(lj.get("status", "pending")) != "pending":
			continue
		var rj: int = maxi(1, int(lj.get("reserve", 1)))
		if rj < min_thresh:
			min_thresh = rj
		var cid_j: String = str(lj.get("consignor_id", ""))
		if cid_j != "":
			lot_consignors[cid_j] = true
		if eval_cache_empty:
			var it_j: Dictionary = db.get_record("items", str(lj.get("item_id", "")))
			if not it_j.is_empty() and str(it_j.get("kind", "")) == "artifact":
				var vj: int = int(lj.get("v_appraised", _MarketAppraisal.v_appraised(gd, it_j)))
				var af_j: int = int(floor(0.90 * float(maxi(rj, int(floor(0.55 * float(vj)))))))
				if af_j < min_thresh:
					min_thresh = af_j
	if min_thresh == 999999999:
		min_thresh = 1

	var r_sz: int = reserve_arr.size()
	var r_max: int = r_sz - 1
	var res_f := PackedFloat64Array()
	res_f.resize(r_sz)
	for ri in r_sz:
		res_f[ri] = float(reserve_arr[ri])

	var cash_entries: Array = []
	var elders: Array = []
	var entry_by_id: Dictionary = {}
	var consignor_npcs: Dictionary = {}
	var has_consignors: bool = not lot_consignors.is_empty()

	for raw_npc in pool:
		var npc: Dictionary = raw_npc as Dictionary
		var nid: String = str(npc.id)
		if has_consignors and lot_consignors.has(nid):
			consignor_npcs[nid] = npc
		var r_idx: int = int(npc.get("realm_index", 0))
		var r_clamped: int = 0 if r_idx < 0 else (r_max if r_idx > r_max else r_idx)
		var purse: float = float(npc.get("linh_thach", 0.0))
		var cm: int = int(floor(purse - res_f[r_clamped]))
		if cm < 0:
			cm = 0
		var is_elder: bool = false
		var sid: String = ""
		if is_gs:
			var rk_s: String = str(npc.get("sect_rank", ""))
			if rk_s == "truong_lao" or rk_s == "tong_chu":
				is_elder = true
				sid = str(npc.get("sect_id", ""))
		if cm >= min_thresh:
			var ent := {
				"npc": npc,
				"nid": nid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": is_elder,
				"sect_id": sid,
				"in_cash": true,
			}
			cash_entries.append(ent)
			entry_by_id[nid] = ent
			if is_elder:
				elders.append(ent)
		elif is_elder:
			var e_ent := {
				"npc": npc,
				"nid": nid,
				"cash_max": cm,
				"realm": r_idx,
				"is_elder": true,
				"sect_id": sid,
				"in_cash": false,
			}
			elders.append(e_ent)
			entry_by_id[nid] = e_ent

	cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["cash_max"]) > int(b["cash_max"])
	)
	return {
		"min_thresh": min_thresh,
		"is_gs": is_gs,
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": entry_by_id,
		"consignor_npcs": consignor_npcs,
	}


static func _update_auction_budget_idx(bidx: Dictionary, db: WorldDB, npc_id: String, reserve_arr: Array) -> void:
	if npc_id == "":
		return
	var entry_by_id: Dictionary = bidx["entry_by_id"] as Dictionary
	var cash_entries: Array = bidx["cash_entries"] as Array
	var min_thresh: int = int(bidx["min_thresh"])
	var npc: Dictionary
	var ent: Dictionary
	if entry_by_id.has(npc_id):
		ent = entry_by_id[npc_id] as Dictionary
		npc = ent["npc"] as Dictionary
	else:
		var cons_npcs: Dictionary = bidx["consignor_npcs"] as Dictionary
		if not cons_npcs.has(npc_id):
			return
		npc = cons_npcs[npc_id] as Dictionary
	var r_idx: int = int(npc.get("realm_index", 0))
	var r_clamped: int = clampi(r_idx, 0, reserve_arr.size() - 1)
	var new_cm: int = maxi(0, int(floor(float(npc.get("linh_thach", 0.0)) - float(reserve_arr[r_clamped]))))
	if entry_by_id.has(npc_id):
		var old_cm: int = int(ent["cash_max"])
		if new_cm == old_cm:
			return
		ent["cash_max"] = new_cm
		if not bool(ent["in_cash"]) and new_cm >= min_thresh:
			ent["in_cash"] = true
			cash_entries.append(ent)
		if bool(ent["in_cash"]):
			cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["cash_max"]) > int(b["cash_max"])
			)
	elif new_cm >= min_thresh:
		var is_gs: bool = bool(bidx["is_gs"])
		var is_elder: bool = false
		var sid: String = ""
		if is_gs:
			var rk_s: String = str(npc.get("sect_rank", ""))
			if rk_s == "truong_lao" or rk_s == "tong_chu":
				is_elder = true
				sid = str(npc.get("sect_id", ""))
		var new_ent := {
			"npc": npc,
			"nid": npc_id,
			"cash_max": new_cm,
			"realm": r_idx,
			"is_elder": is_elder,
			"sect_id": sid,
			"in_cash": true,
		}
		entry_by_id[npc_id] = new_ent
		cash_entries.append(new_ent)
		if is_elder:
			(bidx["elders"] as Array).append(new_ent)
		cash_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["cash_max"]) > int(b["cash_max"])
		)


static func _affordable_from_budget_idx(
	bidx: Dictionary,
	thresh: int,
	is_gs: bool,
	consignor_id: String,
	consignor_sect_id: String,
	sect_budgets_rem: Dictionary
) -> Array:
	var out: Array = []
	for e in (bidx["cash_entries"] as Array):
		var cash_max: int = int(e["cash_max"])
		if cash_max < thresh:
			break
		var nid: String = str(e["nid"])
		if consignor_id != "" and nid == consignor_id:
			continue
		var s_est: int = 0
		if is_gs and bool(e["is_elder"]):
			var sid_e: String = str(e["sect_id"])
			if sid_e != "" and sid_e != consignor_sect_id:
				s_est = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
		out.append([e["npc"], nid, cash_max, s_est, int(e["realm"])])
	if is_gs:
		for e in (bidx["elders"] as Array):
			var cash_max: int = int(e["cash_max"])
			if cash_max >= thresh:
				continue
			var nid: String = str(e["nid"])
			if consignor_id != "" and nid == consignor_id:
				continue
			var sid_e: String = str(e["sect_id"])
			if sid_e == "" or sid_e == consignor_sect_id:
				continue
			var s_est: int = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
			if cash_max + s_est < thresh:
				continue
			out.append([e["npc"], nid, cash_max, s_est, int(e["realm"])])
	return out


static func _regional_bidder_pool_ctx(db: WorldDB, auc: Dictionary, pool_ctx: Dictionary, sorted_by_id: bool = true) -> Array:
	if db == null:
		return []
	_ensure_place_cache(db)
	var place_id: String = str(auc.get("place_id", ""))
	var reg_id: String = str(auc.get("region_id", ""))
	if reg_id == "" and place_id != "":
		reg_id = str(_place_cache_region_map.get(place_id, ""))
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
	var place_reg: String = str(_place_cache_region_map.get(place_id, ""))

	# Verify whether a partial wanted_regs build covers this auction; if not, upgrade to full build.
	var need_full: bool = allowed_regs.is_empty() or (place_id != "" and not allowed_regs.has(place_reg))
	if not need_full and bool(pool_ctx.get("built", false)) and bool(pool_ctx.get("partial", false)):
		var covered: Dictionary = pool_ctx.get("wanted_regs", {}) as Dictionary
		for rk in allowed_regs:
			if not covered.has(rk):
				need_full = true
				break

	if not bool(pool_ctx.get("built", false)) or (need_full and bool(pool_ctx.get("partial", false))):
		var wanted_v: Variant = pool_ctx.get("wanted_regs", null) if not need_full else null
		if wanted_v is Dictionary and not (wanted_v as Dictionary).is_empty():
			var wregs: Dictionary = wanted_v as Dictionary
			var wanted_place_to_reg: Dictionary = {}
			var by_region_p: Dictionary = {}
			for rk in wregs:
				by_region_p[rk] = []
				var plist_v: Variant = _place_cache_places_by_region.get(rk, null)
				if plist_v is Array:
					for pid_w in (plist_v as Array):
						wanted_place_to_reg[pid_w] = rk
			for p in db.living_raw():
				var pr_v: Variant = wanted_place_to_reg.get(p.get("location_id", ""), null)
				if pr_v == null:
					continue
				if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
					continue
				if str(p.get("id", "")) == "":
					continue
				(by_region_p[pr_v] as Array).append(p)
			pool_ctx["built"] = true
			pool_ctx["partial"] = true
			pool_ctx["by_region"] = by_region_p
			pool_ctx["sorted_regions"] = {}
			pool_ctx["auc_pools"] = {}
			pool_ctx["auc_pools_raw"] = {}
		else:
			var by_region: Dictionary = {}
			var by_place: Dictionary = {}
			var all_living: Array = []
			for p in db.living_raw():
				if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
					continue
				var pid: String = str(p.get("id", ""))
				if pid == "":
					continue
				all_living.append(p)
				var loc: String = str(p.get("location_id", ""))
				var pr: String = str(_place_cache_region_map.get(loc, ""))
				if not by_region.has(pr):
					by_region[pr] = []
				(by_region[pr] as Array).append(p)
				if loc != "":
					if not by_place.has(loc):
						by_place[loc] = []
					(by_place[loc] as Array).append(p)
			pool_ctx["built"] = true
			pool_ctx["partial"] = false
			pool_ctx["all_living"] = all_living
			pool_ctx["all_sorted"] = false
			pool_ctx["by_region"] = by_region
			pool_ctx["sorted_regions"] = {}
			pool_ctx["by_place"] = by_place
			pool_ctx["auc_pools"] = {}
			pool_ctx["auc_pools_raw"] = {}

	if allowed_regs.is_empty():
		var all_l: Array = pool_ctx["all_living"] as Array
		if sorted_by_id and not bool(pool_ctx["all_sorted"]):
			_sort_npcs_by_id(all_l)
			pool_ctx["all_sorted"] = true
		return all_l

	var by_region_cur: Dictionary = pool_ctx["by_region"] as Dictionary
	if allowed_regs.size() == 1:
		var only_reg: String = str(allowed_regs.keys()[0])
		if place_id == "" or place_reg == only_reg:
			var bucket_v: Variant = by_region_cur.get(only_reg, null)
			if not (bucket_v is Array):
				return []
			var bucket: Array = bucket_v as Array
			if sorted_by_id:
				var sorted_regs: Dictionary = pool_ctx["sorted_regions"] as Dictionary
				if not sorted_regs.has(only_reg):
					_sort_npcs_by_id(bucket)
					sorted_regs[only_reg] = true
			return bucket

	var regs_arr: Array[String] = []
	for rk in allowed_regs:
		regs_arr.append(str(rk))
	regs_arr.sort()
	var ckey: String = "%s|%s" % [place_id, ",".join(regs_arr)]
	if sorted_by_id:
		var auc_pools: Dictionary = pool_ctx["auc_pools"] as Dictionary
		var cached_v: Variant = auc_pools.get(ckey, null)
		if cached_v is Array:
			return cached_v as Array
	else:
		var auc_pools_raw: Dictionary = pool_ctx["auc_pools_raw"] as Dictionary
		var cached_raw: Variant = auc_pools_raw.get(ckey, null)
		if cached_raw is Array:
			return cached_raw as Array

	var out: Array = []
	for rk in regs_arr:
		var b_v: Variant = by_region_cur.get(rk, null)
		if b_v is Array:
			out.append_array(b_v as Array)
	if place_id != "" and not allowed_regs.has(place_reg):
		var bp_v: Variant = (pool_ctx["by_place"] as Dictionary).get(place_id, null)
		if bp_v is Array:
			out.append_array(bp_v as Array)
	if sorted_by_id:
		_sort_npcs_by_id(out)
		(pool_ctx["auc_pools"] as Dictionary)[ckey] = out
	else:
		(pool_ctx["auc_pools_raw"] as Dictionary)[ckey] = out
	return out


static func _regional_bidder_pool(db: WorldDB, auc: Dictionary, exclude_id: String) -> Array:
	var out: Array = []
	if db == null:
		return out
	_ensure_place_cache(db)
	var place_id: String = str(auc.get("place_id", ""))
	var reg_id: String = str(auc.get("region_id", ""))
	if reg_id == "" and place_id != "":
		reg_id = str(_place_cache_region_map.get(place_id, ""))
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
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_id:
			continue
		if not allowed_regs.is_empty():
			var loc: String = str(p.get("location_id", ""))
			if loc != place_id:
				var pr: String = str(_place_cache_region_map.get(loc, ""))
				if not allowed_regs.has(pr):
					continue
		out.append(p)
	_sort_npcs_by_id(out)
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
		var crec: Dictionary = db.peek_record("people", cid)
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
