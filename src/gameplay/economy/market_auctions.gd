class_name MarketAuctions
extends RefCounted
## Staggered Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*, Phase C2) and Place Claim Box.
##
## Implements:
## - Deterministic quadrennial stagger (`posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, 16), 16) == 0`)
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

const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")
const _Bidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _Clearing := preload("res://src/gameplay/economy/market_auctions_clearing.gd")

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
## with precomputed `RngUtils.keyed_index("auc_sched:%s" % pid, 16)`) and `place_id -> region_id` map.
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
	_Pool.clear_caches()
	_place_cache_db_id = 0
	_active_auc_db_id = 0


## Evicts per-WorldDB venue and active-auction indices for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	_Pool.evict_db_cache(db_id)
	_place_cache_db_id = _Pool.place_cache_db_id
	_active_auc_db_id = _Pool.active_auc_db_id




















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


## Deterministic quadrennial stagger predicate (`posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0`,
## uniform mod-`m` phase offset per ADR-0002 Decision 4; market.md Rule 10 Ch. 2C, Formula F8, AC-MK-13d).
static func is_scheduled_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> bool:
	var m: int = maxi(1, stagger_mod)
	return posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0


## Next absolute season `>= s_abs` when [param place_id] fires an auction.
static func next_fire_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> int:
	var m: int = maxi(1, stagger_mod)
	var rem: int = posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m)
	return s_abs if rem == 0 else s_abs + (m - rem)


## Minimum bid step `step(b) = max(bid_step_min, ceil(bid_step_rate * b))` (default `max(10, ceil(0.05 * b))`).


static func _sync_cache_ids() -> void:
	_place_cache_db_id = _Pool.place_cache_db_id
	_active_auc_db_id = _Pool.active_auc_db_id


## Minimum bid step `step(b) = max(bid_step_min, ceil(bid_step_rate * b))` (default `max(10, ceil(0.05 * b))`).
static func bid_step(gd: GameData, bid: int) -> int:
	return _Pool.bid_step(gd, bid)


## Player listing fee deposit `max(1, floor(listing_fee_rate * V_appraised))` (`0.02 * V`).
static func listing_fee_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.listing_fee_of(gd, v_appraised)


## House lot reserve `max(1, ceil(house_reserve_mult * V_appraised - 1e-6))` (`1.15 * V`).
static func house_reserve_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.house_reserve_of(gd, v_appraised)


## NPC consignment reserve `max(1, ceil(npc_reserve_mult * V_appraised - 1e-6))` (`0.90 * V`).
static func npc_reserve_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.npc_reserve_of(gd, v_appraised)


## Maximum allowed player reserve `max(listing_fee, floor(player_reserve_max_mult * V_appraised))` (`10 * V`).
static func player_reserve_max_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.player_reserve_max_of(gd, v_appraised)


## Returns a Dictionary `{region_id: true}` for every region whose Great Seat currently has an
## `"announced"` auction (`T-4..T-1`), used by `WorldMoney` to pause Formula J `s_spend` for living
## `realm >= 2` NPCs (market.md Rule 10 Ch. 2C, AC-MK-13d). Pure read-only.
static func s_spend_paused_regions(db: WorldDB) -> Dictionary:
	var _res = _Pool.s_spend_paused_regions(db)
	_sync_cache_ids()
	return _res


## Per-sect seasonal cash cost (`stipends + cash_costs`) used for surplus treasury calculations (Formula F7).
static func sect_cost(db: WorldDB, sect_id: String) -> float:
	return _Pool.sect_cost(db, sect_id)


## Initializes per-sect conserved Elder auction budgets `sect_auction_budget_rem[sid]` at fire time `T`
## (`floor(sect_support_frac * max(0.0, treasury - reserve_mult * sect_cost(sid)))` for active, non-Strained
## sects at Great-Seat Auctions; empty Dictionary at non-Great-Seat Auctions; market.md Formula F7).
static func init_sect_auction_budgets(gd: GameData, db: WorldDB, is_great_seat: bool) -> Dictionary:
	return _Pool.init_sect_auction_budgets(gd, db, is_great_seat)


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
	return _Pool.sect_support_est_of(gd, db, npc, is_great_seat, consignor_sect_id, sect_budgets_rem)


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
	return _Pool.sect_support_gated(gd, db, npc, is_great_seat, consignor_sect_id, g_eval, fit_raw, v_npc, cash_max, sect_budgets_rem)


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
	return _Bidding.run_mirror_duel(prof_a, prof_b, k, fight_seed, swap_sides)


## Aggregates `[win_code, a_hp_frac, b_hp_frac]` duel results into canonical Formula F7 `g_eval`.
static func aggregate_mirror_results(duel_results: Array) -> Dictionary:
	return _Bidding.aggregate_mirror_results(duel_results)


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
	return _Bidding.compile_mirror_pair(gd, db, npc, item_id, target_slot, displaced_id, sheet_fn, baseline_cache)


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
	return _Bidding.select_stage2a_finalists(gd, db, auc, lot, item, builds, sect_budgets_rem, pre_pool, reserve_arr_override, item_tags_override, npc_tags_cache, npc_combat_cache, budget_idx)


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
	var _res = _Bidding.plan_batch_mirrors(gd, db, batch, sheet_fn)
	_sync_cache_ids()
	return _res


## Applies finished `"m"` mirror wave results from [param batch] (`SeasonBatch`) into each auction's
## persisted `eval_cache` (called by `RatingService.apply_batch` on `T-1 -> T`).
static func apply_batch_mirrors(db: WorldDB, batch: Variant) -> int:
	return _Bidding.apply_batch_mirrors(db, batch)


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
	return _Bidding.precompute_late_lot_mirrors(gd, db, auc, lot, game_seed, builds)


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
	return _Bidding.select_lot_finalists(gd, db, auc, lot, s_abs, sect_budgets_rem, builds, pre_pool, reserve_arr_override, npc_tags_cache, npc_combat_cache, budget_idx)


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
	var _res = _Clearing.tick_world_season(gd, db, money, year, season, game_seed, player_id, builds, shared_econ_idx)
	_sync_cache_ids()
	return _res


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
	var _res = _Clearing.auto_resolve_open_auctions(gd, db, money, player, s_abs, _game_seed, builds)
	_sync_cache_ids()
	return _res


## Drains any deferred fallen-sect auction refund queued on the player's DB record during `WorldTicker.tick()`
## onto live `player.linh_thach` so `sync_player()` never overwrites it.
static func reconcile_player_refunds(db: WorldDB, player: Character) -> int:
	return _Clearing.reconcile_player_refunds(db, player)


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
	return _Clearing.consign_item(gd, db, c, place_id, auction_id, item_id, player_reserve, s_abs, game_seed, confirmed_flags, builds)


## Cancels a pending player consignment before the auction opens (`0` penalty, restores `reserved_listing_fee`
## directly without any `MoneyLedger` call and returns item via `db.set_owner()`).
static func cancel_consignment(db: WorldDB, c: Character, auction_id: String, item_id: String) -> Dictionary:
	return _Clearing.cancel_consignment(db, c, auction_id, item_id)


## Cancels an entire `"announced"` or `"open"` auction (e.g., holding sect fell), restoring all pending
## `reserved_listing_fee` deposits (both live [param player] and DB) and returning all consigned items.
static func cancel_auction(db: WorldDB, auction_id: String, player: Character = null, reason: String = "cancelled") -> Dictionary:
	var _res = _Clearing.cancel_auction(db, auction_id, player, reason)
	_sync_cache_ids()
	return _res


## Enters an `"open"` auction at the player's current settlement in `0` seasons (AC-MK-13d, AC-MK-13e).
static func auction_enter(
	gd: GameData,
	db: WorldDB,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var _res = _Clearing.auction_enter(gd, db, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	return _res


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
	var _res = _Clearing.auction_bid(gd, db, money, player, auction_id, bid_amount, s_abs, builds)
	_sync_cache_ids()
	return _res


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
	var _res = _Clearing.auction_pass(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	return _res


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
	var _res = _Clearing.auction_leave(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	return _res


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
	var _res = _Clearing.resolve_auction_npc_only(gd, db, money, player, auc, s_abs, player_present, builds, pool_ctx)
	_sync_cache_ids()
	return _res


## Returns non-destroyed items in [param person_id]'s Place Claim Box at [param place_id].
static func claim_box_items(db: WorldDB, place_id: String, person_id: String) -> Array:
	return _Clearing.claim_box_items(db, place_id, person_id)


## Returns `{place_id: Array[item]}` across ALL `"claim:<place_id>:<person_id>"` buckets in [param db].
static func all_claim_boxes_for(db: WorldDB, person_id: String) -> Dictionary:
	return _Clearing.all_claim_boxes_for(db, person_id)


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
	return _Clearing.collect_claim_box(gd, db, c, place_id, item_ids)


## Pre-death auction & Claim Box cleanup (market.md Rule 10 Ch. 2C, AC-MK-13e, R3-B3, R4-N5).
## MUST be called strictly BEFORE `_settle_player_purse()` (`game_session.gd`) and strictly BEFORE
## `estate_at_death` / `WorldMoney.settle_death()` (`world_ticker.gd`):
## 1. Cancels all pending consigned lots owned by [param person_id] across BOTH `"announced"` and `"open"`
##    auctions, refunding `lot.reserved_listing_fee` onto BOTH live [param player] (when non-null) and DB.
## 2. Returns consigned items via `db.set_owner(item, person_id)`.
## 3. Sweeps ALL `"claim:*:<person_id>"` Place Claim Box items via `db.set_owner(item, person_id)` so
##    `db.items_on_death` / Continue estate holding inherits or drops them with `0` orphans.
static func on_person_death(db: WorldDB, person_id: String, player: Character = null) -> Dictionary:
	var _res = _Clearing.on_person_death(db, person_id, player)
	_sync_cache_ids()
	return _res


## Returns all active (`"announced"` or `"open"`) consigned lot descriptors for [param person_id] across
## all auctions in [param db] (used by `GameQuery.inventory` to project read-only `Consigned` rows at `0` wt).
static func consigned_lots_of(db: WorldDB, person_id: String) -> Array:
	var _res = _Clearing.consigned_lots_of(db, person_id)
	_sync_cache_ids()
	return _res


## Deterministic NPC-only clearing helper for a pre-built [param finalists] array (each having `npc_id`, `wtp_eff`)
## and [param reserve] (Formula F8):
## - Unsold if no finalist has `wtp_eff >= reserve`
## - 1 bidder meeting reserve -> `hammer = reserve`
## - >= 2 bidders -> `hammer = min(wtp_1, max(reserve, wtp_2 + step(wtp_2)))`
static func clear_npc_only_for_test(gd: GameData, finalists: Array, reserve: int) -> Dictionary:
	return _Clearing.clear_npc_only_for_test(gd, finalists, reserve)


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
	return _Clearing.settle_lot_direct(gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present)


static func _ensure_place_cache(db: WorldDB) -> void:
	_Pool.ensure_place_cache(db)
	_sync_cache_ids()


static func _ensure_active_auctions(db: WorldDB) -> void:
	_Pool.ensure_active_auctions(db)
	_sync_cache_ids()


static func _active_auctions(db: WorldDB) -> Array:
	var _res = _Pool.active_auctions(db)
	_sync_cache_ids()
	return _res


static func _house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	return _Pool.house_pool_for(gd, items)


static func _spawn_house_lot_item(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool, house_pools: Dictionary = {}) -> Dictionary:
	return _Pool.spawn_house_lot_item(gd, items, arng, is_great_seat, house_pools)
