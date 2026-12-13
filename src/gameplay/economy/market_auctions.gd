class_name MarketAuctions
extends RefCounted
## Staggered Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*, Phase C2) and Place Claim Box.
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
## (and uniform `1/9` fallback when weights are absent/empty).
const _HOUSE_CATS: Array[String] = [
	"artifact",
	"phu_bao",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
	"treasure",
]

static var _place_cache_db_id: int = 0
static var _active_auc_db_id: int = 0


static func _sync_cache_ids() -> void:
	_place_cache_db_id = _Pool.place_cache_db_id
	_active_auc_db_id = _Pool.active_auc_db_id


## Clears cached per-WorldDB venue and active-auction indices (primarily for test isolation).
static func clear_caches() -> void:
	_Pool.clear_caches()
	_place_cache_db_id = 0
	_active_auc_db_id = 0


## Evicts per-WorldDB venue and active-auction indices for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	_Pool.evict_db_cache(db_id)
	_sync_cache_ids()


## Returns the `auction` configuration block from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("auction", null)
	return raw as Dictionary if raw is Dictionary else {}


## Picks a House-lot category deterministically in canonical `_HOUSE_CATS` key order
## (plus optional data-enabled categories such as `"treasure"` when weighted `> 0`)
## using `auction.house_category_weights` from `assets/data/economy.json`.
static func pick_house_category(gd: GameData, arng: RandomNumberGenerator) -> String:
	return _Pool.pick_house_category(gd, arng)


## Owner id used for items held in escrow by auction [param auction_id].
static func auction_owner(auction_id: String) -> String:
	return AUCTION_OWNER_PREFIX + auction_id


## Owner id used for a player's non-decaying Place Claim Box at [param place_id].
static func claim_owner(place_id: String, person_id: String) -> String:
	return "%s%s:%s" % [CLAIM_OWNER_PREFIX, place_id, person_id]


## Deterministic quadrennial stagger predicate (`posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0`).
static func is_scheduled_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> bool:
	var m: int = maxi(1, stagger_mod)
	return posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0


## Next absolute season `>= s_abs` when [param place_id] fires an auction.
static func next_fire_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> int:
	var m: int = maxi(1, stagger_mod)
	var rem: int = posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m)
	return s_abs if rem == 0 else s_abs + (m - rem)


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


## Returns a Dictionary `{region_id: true}` for every region whose Great Seat currently has an `"announced"` auction.
static func s_spend_paused_regions(db: WorldDB) -> Dictionary:
	var res: Dictionary = _Pool.s_spend_paused_regions(db)
	_sync_cache_ids()
	return res


## Per-sect seasonal cash cost (`stipends + cash_costs`) used for surplus treasury calculations (Formula F7).
static func sect_cost(db: WorldDB, sect_id: String) -> float:
	return _Pool.sect_cost(db, sect_id)


## Initializes per-sect conserved Elder auction budgets `sect_auction_budget_rem[sid]` at fire time `T`.
static func init_sect_auction_budgets(gd: GameData, db: WorldDB, is_great_seat: bool) -> Dictionary:
	return _Pool.init_sect_auction_budgets(gd, db, is_great_seat)


## Un-gated projected Great-Seat Elder sect support (`sect_support_est`, Formula F7).
static func sect_support_est_of(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	sect_budgets_rem: Variant = null
) -> int:
	return _Pool.sect_support_est_of(gd, db, npc, is_great_seat, consignor_sect_id, sect_budgets_rem)


## Exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated Great-Seat Elder sect support (`sect_support` / `sect_support_2b`).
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
	return _Pool.sect_support_gated(
		gd, db, npc, is_great_seat, consignor_sect_id, g_eval, fit_raw, v_npc, cash_max, sect_budgets_rem
	)


## Runs one deterministic mirror duel between immutable profiles [param prof_a] and [param prof_b].
static func run_mirror_duel(
	prof_a: RefCounted, prof_b: RefCounted, k: CombatConstants, fight_seed: int, swap_sides: bool
) -> Array:
	return _Bidding.run_mirror_duel(prof_a, prof_b, k, fight_seed, swap_sides)


## Aggregates `[win_code, a_hp_frac, b_hp_frac]` duel results into canonical Formula F7 `g_eval`.
static func aggregate_mirror_results(duel_results: Array) -> Dictionary:
	return _Bidding.aggregate_mirror_results(duel_results)


## Builds immutable clone `A` and clone `B` build files and compiled `FighterProfile`s on the calling thread.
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


## Selects `T-2` Stage-2A combat-artifact finalists (`<= K_bidders = 8`) over living regional NPCs.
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
	return _Bidding.select_stage2a_finalists(
		gd,
		db,
		auc,
		lot,
		item,
		builds,
		sect_budgets_rem,
		pre_pool,
		reserve_arr_override,
		item_tags_override,
		npc_tags_cache,
		npc_combat_cache,
		budget_idx
	)


## Plans `T-2` `"m"` mirror wave tasks into [param batch] (`SeasonBatch`) for every `"announced"` auction at `fire_season == batch.season + 2`.
static func plan_batch_mirrors(gd: GameData, db: WorldDB, batch: Variant, sheet_fn: Callable = Callable()) -> int:
	var res: int = _Bidding.plan_batch_mirrors(gd, db, batch, sheet_fn)
	_sync_cache_ids()
	return res


## Applies finished `"m"` mirror wave results from [param batch] (`SeasonBatch`) into each auction's persisted `eval_cache`.
static func apply_batch_mirrors(db: WorldDB, batch: Variant) -> int:
	return _Bidding.apply_batch_mirrors(db, batch)


## Thread-safe `WorkerThreadPool` mirror pre-evaluation for late `T-2` / `T-1` player consignments.
static func precompute_late_lot_mirrors(
	gd: GameData, db: WorldDB, auc: Dictionary, lot: Dictionary, game_seed: int, builds: BuildGenerator = null
) -> int:
	return _Bidding.precompute_late_lot_mirrors(gd, db, auc, lot, game_seed, builds)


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
	budget_idx: Variant = null
) -> Array:
	return _Bidding.select_lot_finalists(
		gd,
		db,
		auc,
		lot,
		s_abs,
		sect_budgets_rem,
		builds,
		pre_pool,
		reserve_arr_override,
		npc_tags_cache,
		npc_combat_cache,
		budget_idx
	)


## Seasonal world-tick auction maintenance (called inside `WorldTicker.tick()` S7 strictly AFTER `WorldMoney.season()`).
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
	var res: Array = _Clearing.tick_world_season(
		gd, db, money, year, season, game_seed, player_id, builds, shared_econ_idx
	)
	_sync_cache_ids()
	return res


## Auto-resolves every still-`"open"` auction with `fire_season <= s_abs` at the end of season `T`.
static func auto_resolve_open_auctions(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	s_abs: int,
	_game_seed: int = 0,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auto_resolve_open_auctions(gd, db, money, player, s_abs, _game_seed, builds)
	_sync_cache_ids()
	if player != null:
		for raw_ar in Array(res.get("results", [])):
			if raw_ar is Dictionary:
				_refund_sold_player_lot_trees(player, Array((raw_ar as Dictionary).get("settled_lots", [])))
	return res


## Sets or clears the persistent `"watched"` flag on auction [param auction_id] (Council P0-6, Codex GP15).
static func set_watched(db: WorldDB, auction_id: String, watched: bool = true) -> Dictionary:
	if db == null or auction_id == "":
		return {"ok": false, "reason": "invalid_args", "message": "Invalid auction."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction '%s' not found." % auction_id}
	var st: String = str(auc.get("status", ""))
	if st == "settled" or st == "cancelled":
		return {"ok": false, "reason": "auction_closed", "message": "Auction '%s' is already closed." % auction_id}
	auc["watched"] = watched
	db.put(TABLE, auc)
	var msg: String = (
		"Watching auction at %s." % str(auc.get("place_name", auc.get("place_id", "")))
		if watched
		else "Stopped watching auction at %s." % str(auc.get("place_name", auc.get("place_id", "")))
	)
	return {
		"ok": true,
		"reason": "",
		"auction_id": auction_id,
		"watched": watched,
		"place_id": str(auc.get("place_id", "")),
		"place_name": str(auc.get("place_name", auc.get("place_id", ""))),
		"fire_season": int(auc.get("fire_season", -1)),
		"message": msg,
		"lines": [msg],
	}


static func _refund_sold_player_lot_trees(player: Character, settled_lots: Array) -> void:
	if player == null:
		return
	for raw_st in settled_lots:
		if not (raw_st is Dictionary):
			continue
		var sd: Dictionary = raw_st as Dictionary
		if str(sd.get("status", "")) == "sold" and str(sd.get("winner_id", "")) != player.id:
			var iid: String = str(sd.get("item_id", ""))
			if iid != "":
				SideTree.refund_item_tree(player, iid)


## Drains any deferred fallen-sect auction refund queued on the player's DB record onto live `player.linh_thach`.
static func reconcile_player_refunds(db: WorldDB, player: Character) -> int:
	return _Clearing.reconcile_player_refunds(db, player)


## Consigns one unit (`qty == 1` atomic split) of [param item_id] to announced auction [param auction_id].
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
	return _Clearing.consign_item(
		gd, db, c, place_id, auction_id, item_id, player_reserve, s_abs, game_seed, confirmed_flags, builds
	)


## Cancels a pending player consignment before the auction opens (`0` penalty).
static func cancel_consignment(db: WorldDB, c: Character, auction_id: String, item_id: String) -> Dictionary:
	return _Clearing.cancel_consignment(db, c, auction_id, item_id)


## Cancels an entire `"announced"` or `"open"` auction, restoring pending listing fees and consigned items.
static func cancel_auction(
	db: WorldDB, auction_id: String, player: Character = null, reason: String = "cancelled"
) -> Dictionary:
	var res: Dictionary = _Clearing.cancel_auction(db, auction_id, player, reason)
	_sync_cache_ids()
	return res


## Enters an `"open"` auction at the player's current settlement in `0` seasons.
static func auction_enter(
	gd: GameData, db: WorldDB, player: Character, auction_id: String, s_abs: int, builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_enter(gd, db, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	return res


## Submits a player bid during turn-stepped English bidding (0 seasons; market.md Formula F8).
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
	var res: Dictionary = _Clearing.auction_bid(gd, db, money, player, auction_id, bid_amount, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Player passes on the active lot (or steps a Consignor Spectator lot), resolving NPC bidding and advancing to Lot `i+1`.
static func auction_pass(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_pass(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Player leaves an open auction early (`Back to map`), clearing remaining lots immediately via NPC-only clearing.
static func auction_leave(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_leave(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	if player != null:
		_refund_sold_player_lot_trees(player, Array(res.get("settled_lots", [])))
	return res


## Resolves all remaining pending lots of [param auc] sequentially via NPC-only clearing.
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
	var res: Dictionary = _Clearing.resolve_auction_npc_only(
		gd, db, money, player, auc, s_abs, player_present, builds, pool_ctx
	)
	_sync_cache_ids()
	if player != null:
		_refund_sold_player_lot_trees(player, Array(res.get("settled_lots", [])))
	return res


## Returns non-destroyed items in [param person_id]'s Place Claim Box at [param place_id].
static func claim_box_items(db: WorldDB, place_id: String, person_id: String) -> Array:
	return _Clearing.claim_box_items(db, place_id, person_id)


## Returns `{place_id: Array[item]}` across ALL `"claim:<place_id>:<person_id>"` buckets in [param db].
static func all_claim_boxes_for(db: WorldDB, person_id: String) -> Dictionary:
	return _Clearing.all_claim_boxes_for(db, person_id)


## Collects items from `"claim:<place_id>:<c.id>"` into the player's inventory (0 seasons; works under Embargo/Closed).
static func collect_claim_box(
	gd: GameData, db: WorldDB, c: Character, place_id: String, item_ids: Array = []
) -> Dictionary:
	return _Clearing.collect_claim_box(gd, db, c, place_id, item_ids)


## Pre-death auction & Claim Box cleanup (market.md Rule 10 Ch. 2C, AC-MK-13e).
static func on_person_death(db: WorldDB, person_id: String, player: Character = null) -> Dictionary:
	var res: Dictionary = _Clearing.on_person_death(db, person_id, player)
	_sync_cache_ids()
	return res


## Returns all active (`"announced"` or `"open"`) consigned lot descriptors for [param person_id].
static func consigned_lots_of(db: WorldDB, person_id: String) -> Array:
	var res: Array = _Clearing.consigned_lots_of(db, person_id)
	_sync_cache_ids()
	return res


## Deterministic NPC-only clearing helper for a pre-built [param finalists] array and [param reserve] (Formula F8).
static func clear_npc_only_for_test(gd: GameData, finalists: Array, reserve: int) -> Dictionary:
	return _Clearing.clear_npc_only_for_test(gd, finalists, reserve)


## Settles one lot directly with exact per-lot `reserved_listing_fee` restore and 4-leg Formula H conservation.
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
	var res: Dictionary = _Clearing.settle_lot_direct(
		gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present
	)
	if player != null:
		_refund_sold_player_lot_trees(player, [res])
	return res


static func _ensure_place_cache(db: WorldDB) -> void:
	_Pool.ensure_place_cache(db)
	_sync_cache_ids()


static func _ensure_active_auctions(db: WorldDB) -> void:
	_Pool.ensure_active_auctions(db)
	_sync_cache_ids()


static func _active_auctions(db: WorldDB) -> Array:
	var res: Array = _Pool.active_auctions(db)
	_sync_cache_ids()
	return res


static func _house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	return _Pool.house_pool_for(gd, items)


static func _spawn_house_lot_item(
	gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool, house_pools: Dictionary = {}
) -> Dictionary:
	return _Pool.spawn_house_lot_item(gd, items, arng, is_great_seat, house_pools)
