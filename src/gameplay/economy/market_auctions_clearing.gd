extends RefCounted
## Season ticking, player consignment/bidding actions, lot settlement, and Claim Box
## lifecycle for [MarketAuctions].

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")
const _Bidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")


static func _fail(reason: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": reason, "message": msg}
	out.merge(extra, true)
	return out


static func _clear_consigned_flags(item: Dictionary) -> void:
	item.erase("consigned")
	item.erase("consignor_id")
	item.erase("consigned_auction_id")


static func _sync_player_lt(db: WorldDB, c: Character) -> void:
	if db == null or c == null:
		return
	var prec: Dictionary = db.get_record("people", c.id)
	if not prec.is_empty():
		prec["linh_thach"] = c.linh_thach


static func _player_winner_info(player: Character) -> Dictionary:
	return {
		"npc_id": player.id,
		"is_player": true,
		"cash_max": player.linh_thach,
		"sect_id": "",
		"g_eval": 0.0,
		"fit_raw": 0.0
	}


static func _validate_open_lot(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	arg_msg: String,
	not_att_msg: String,
	settled_msg: String
) -> Dictionary:
	if gd == null or db == null or money == null or player == null:
		return {"ok": false, "res": _fail("invalid_args", arg_msg)}
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
	if auc.is_empty() or str(auc.get("status", "")) != "open":
		return {"ok": false, "res": _fail("auction_not_open", "Auction is not open.")}
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	if not bool(ls.get("active", false)):
		return {"ok": false, "res": _fail("not_attending", not_att_msg)}
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var lot_idx: int = int(ls.get("lot_idx", 0))
	if lot_idx < 0 or lot_idx >= lots.size():
		return {"ok": false, "res": _fail("no_active_lot", "No active lot.")}
	var lot: Dictionary = lots[lot_idx] as Dictionary
	if str(lot.get("status", "pending")) != "pending":
		return {"ok": false, "res": _fail("lot_already_settled", settled_msg)}
	return {"ok": true, "auc": auc, "ls": ls, "lots": lots, "lot_idx": lot_idx, "lot": lot}


static func _finish_active_english_bidding(
	gd: GameData, ls: Dictionary, reserve: int, bidders: Array, player: Character, db: WorldDB = null, lot: Dictionary = {}
) -> Dictionary:
	var guard: int = 0
	while guard < 10000:
		guard += 1
		if _step_one_npc_response(gd, ls, reserve, db, lot).is_empty():
			break
	var win_id: String = str(ls.get("leader_id", ""))
	var winner_info: Dictionary = {}
	if player != null and win_id == player.id:
		winner_info = _player_winner_info(player)
	else:
		for b in bidders:
			if str(b.get("npc_id", "")) == win_id:
				winner_info = b
				break
	return {"winner": winner_info, "hammer": int(ls.get("current_bid", 0))}


static func _credit_sect_fee(db: WorldDB, fee_target: String, holder_id: String, amount: float) -> void:
	if fee_target.begins_with("sect:") and amount > 0.0:
		var hs: Dictionary = db.get_record("sects", holder_id)
		if not hs.is_empty():
			hs["auction_fee_income"] = float(hs.get("auction_fee_income", 0.0)) + amount


static func _deliver_to_player(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	item: Dictionary,
	check_present: bool,
	player_present: bool
) -> String:
	var fits: bool = (
		(not check_present or player_present)
		and (
			Market.cargo_weight(gd, db, player.id) + Market.item_weight_unit(gd, item)
			<= Market.cargo_capacity(gd, db, player.id)
		)
	)
	db.set_owner(item, player.id if fits else _Pool.claim_owner(place_id, player.id))
	return "inventory" if fits else "claim_box"


static func _mark_consignor_updated(
	pool_ctx: Variant, budget_idx: Variant, db: WorldDB, cid: String, reserve_arr: Array
) -> void:
	if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_sold_consignors"):
		((pool_ctx as Dictionary)["season_sold_consignors"] as Dictionary)[cid] = true
	if budget_idx is Dictionary:
		_Pool.update_auction_budget_idx(budget_idx as Dictionary, db, cid, reserve_arr)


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
	var cfg: Dictionary = _Pool.config(gd)
	var base_stagger: int = maxi(1, int(cfg.get("stagger_mod", 16)))
	var era_auc_mult: float = DynamicAgesEngine.active_modifier(db, "auction_mult", gd)
	var stagger_mod: int = (
		base_stagger
		if is_equal_approx(era_auc_mult, 1.0)
		else maxi(4, roundi(float(base_stagger) / era_auc_mult))
	)
	var announce_lead: int = maxi(1, int(cfg.get("auction_announce_seasons", 4)))
	var s_abs: int = MapChange.abs_season(year, season, gd)
	var pool_ctx: Dictionary = {} if not (shared_econ_idx is Dictionary) else {"_shared_econ_idx": shared_econ_idx}

	# 1. Pre-fire sweep: cancel fallen-sect auctions & dead NPC consignor lots.
	var places_tbl: Dictionary = db.table_view("places")
	var regs_tbl: Dictionary = db.table_view("regions")
	var sects_tbl: Dictionary = db.table_view("sects")
	var mkts_tbl: Dictionary = db.table_view(WorldEconomy.TABLE)
	var active_aucs: Array = []
	for auc in _Pool.active_auctions(db):
		if MarketAuctions._is_venue_closed_tables(db, str(auc.get("place_id", "")), places_tbl, regs_tbl, sects_tbl, mkts_tbl):
			cancel_auction(db, str(auc.id), null, "sect_fallen")
			news.append(_Pool.log_auction_news(db, year, season, "auction_cancelled", auc,
				"The scheduled Auction at %s was cancelled after its holding sect fell." % str(auc.get("place_name", auc.get("place_id", "")))))
		else:
			_Pool.sweep_dead_npc_lots(db, auc)
			active_aucs.append(auc)
	pool_ctx["_dead_lots_swept"] = true

	# 2. Identify staggered auctions announcing `announce_lead` (4) seasons ahead AND auctions opening at `s_abs`.
	var target_fire: int = s_abs + announce_lead
	_Pool.ensure_place_cache(db)
	var venues: Array = []
	for i in _Pool.place_cache_venue_ids.size():
		var pid: String = _Pool.place_cache_venue_ids[i]
		var phase: int = (
			_Pool.place_cache_venue_hashes[i]
			if stagger_mod == 16
			else RngUtils.keyed_index("auc_sched:%s" % pid, stagger_mod)
		)
		if (
			posmod(target_fire + phase, stagger_mod) != 0
			or MarketAuctions._is_venue_closed_tables(db, pid, places_tbl, regs_tbl, sects_tbl, mkts_tbl)
			or _Pool.find_auction(db, pid, target_fire) != ""
		):
			continue
		var p_v: Variant = places_tbl.get(pid)
		if p_v is Dictionary and not (p_v as Dictionary).is_empty():
			venues.append(p_v as Dictionary)

	var to_open: Array = []
	for auc in active_aucs:
		if str(auc.get("status", "")) == "announced" and int(auc.get("fire_season", -1)) == s_abs:
			to_open.append(auc)
	to_open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

	if not venues.is_empty() or (player_id == "" and money != null and not to_open.is_empty()):
		var reserve_arr_s: Array = _MarketEval.reserve_by_realm(gd)
		pool_ctx["_reserve_arr"] = reserve_arr_s
		pool_ctx["season_sold_consignors"] = {}
		var season_idx: Dictionary = _Pool.build_season_region_index(
			gd, db, venues, to_open, player_id, money != null, reserve_arr_s, shared_econ_idx
		)
		if not season_idx.is_empty():
			pool_ctx["season_idx"] = season_idx

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	if not venues.is_empty():
		pool_ctx["_item_factory"] = ItemFactory.new(gd); WorldSimBackendExt.auction_filter_artifact_stage1(gd, db, {"id": "_warm"}, [], [], 1, false, false, false, null)
	for p in venues:
		var pid: String = str(p.id)
		var auc_id: String = _Bidding.create_announced_auction(
			gd, db, p, s_abs, target_fire, spy, game_seed, builds, pool_ctx
		)
		if auc_id != "":
			var auc: Dictionary = db.peek_record(_Pool.TABLE, auc_id)
			news.append(
				_Pool.log_auction_news(
					db,
					year,
					season,
					"auction_announced",
					auc,
					(
						"%s announced a Periodic Auction opening in %d seasons (%d lots)."
						% [str(auc.get("place_name", pid)), announce_lead, Array(auc.get("lots", [])).size()]
					)
				)
			)

	# 3. Transition scheduled `"announced"` auctions with `fire_season == s_abs` to `"open"`.
	for auc in to_open:
		auc["status"] = "open"
		if player_id == "" and money != null and not _Pool.auction_has_player_lot(auc, player_id):
			var res_a: Dictionary = resolve_auction_npc_only(gd, db, money, null, auc, s_abs, false, builds, pool_ctx)
			var settled_lots: Array = Array(res_a.get("settled_lots", []))
			var sold_n: int = 0
			var total_hammer: int = 0
			for sl in settled_lots:
				if sl is Dictionary and str((sl as Dictionary).get("status", "")) == "sold":
					sold_n += 1
					total_hammer += int((sl as Dictionary).get("hammer", 0))
			news.append(
				_Pool.log_auction_news(
					db,
					year,
					season,
					"auction_settled",
					auc,
					(
						"The Periodic Auction at %s concluded (%d/%d lots sold, %d spirit stones)."
						% [
							str(auc.get("place_name", auc.get("place_id", ""))),
							sold_n,
							settled_lots.size(),
							total_hammer,
						]
					)
				)
			)
		else:
			news.append(
				_Pool.log_auction_news(
					db,
					year,
					season,
					"auction_opened",
					auc,
					(
						"The Periodic Auction at %s is now open this season."
						% str(auc.get("place_name", auc.get("place_id", "")))
					)
				)
			)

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
	builds: BuildGenerator = null,
	shared_econ_idx: Variant = null
) -> Dictionary:
	var out := {"resolved_count": 0, "auction_ids": [], "notices": [], "results": []}
	if gd == null or db == null or money == null or db.count(_Pool.TABLE) == 0:
		return out
	var open_aucs: Array = []
	for a in _Pool.active_auctions(db):
		if str(a.get("status", "")) == "open" and int(a.get("fire_season", 999999)) <= s_abs:
			open_aucs.append(a)
	open_aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var pool_ctx: Dictionary = {} if not (shared_econ_idx is Dictionary) else {"_shared_econ_idx": shared_econ_idx}
	for auc in open_aucs:
		if _Pool.is_venue_closed(db, str(auc.get("place_id", ""))):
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
	if p_rec.is_empty() or not p_rec.has(_Pool.PENDING_REFUND_KEY):
		return 0
	var delta: int = maxi(0, int(p_rec.get(_Pool.PENDING_REFUND_KEY, 0)))
	p_rec.erase(_Pool.PENDING_REFUND_KEY)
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
		return _fail("invalid_args", "Auction consignment unavailable.")
	if db.count(WorldEconomy.TABLE) == 0:
		return _fail("off_continent", "Periodic Auctions operate only on the continent.")
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
	if auc.is_empty():
		return _fail("unknown_auction", "Auction not found.")
	if str(auc.get("place_id", "")) != place_id:
		return _fail(
			"wrong_place",
			"Travel to %s to consign to this Auction." % str(auc.get("place_name", auc.get("place_id", "")))
		)
	var fire_s: int = int(auc.get("fire_season", -1))
	if str(auc.get("status", "")) != "announced" or s_abs >= fire_s:
		return _fail("consign_closed", "Consignment closed before opening season.")

	var max_lots: int = maxi(1, int(_Pool.config(gd).get("consign_max_lots", 2)))
	var cur_player_lots: int = 0
	for raw_l in Array(auc.get("lots", [])):
		if (
			raw_l is Dictionary
			and str((raw_l as Dictionary).get("consignor_id", "")) == c.id
			and str((raw_l as Dictionary).get("status", "pending")) == "pending"
		):
			cur_player_lots += 1
	if cur_player_lots >= max_lots:
		return _fail("consign_limit_reached", "You may consign at most %d lots per Auction." % max_lots)

	var vchk: Dictionary = Market.new(gd, db, ItemFactory.new(gd)).validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return _fail(str(vchk.reason), str(vchk.message))
	var item: Dictionary = vchk.item
	if not _MarketAppraisal.is_non_fungible(gd, item):
		return _fail("not_tier2", "Only Tier-2 non-fungible treasures can be consigned to an Auction.")
	if _MarketPavilion.is_t2_low_grade_junk(gd, item):
		return _fail("t2_low_grade_junk", "Low-grade Tier-2 gear is not accepted by the Auction House.")

	var is_natal: bool = bool(vchk.get("is_natal", false))
	if (
		is_natal
		and not bool(confirmed_flags.get("all", false))
		and not bool(confirmed_flags.get("natal_treasure", false))
	):
		return _fail(
			"confirm_required",
			"Confirm breaking Natal Treasure bond to consign %s." % str(item.get("name", item_id)),
			{"needs_confirm": true, "warnings": ["natal_treasure"], "natal_seasons": int(vchk.get("natal_seasons", 0))}
		)

	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var listing_fee: int = _Pool.listing_fee_of(gd, v_app)
	var max_res: int = _Pool.player_reserve_max_of(gd, v_app)
	if player_reserve < listing_fee or player_reserve > max_res:
		return _fail(
			"invalid_reserve",
			"Reserve must be between %d and %d spirit stones." % [listing_fee, max_res],
			{"min_reserve": listing_fee, "max_reserve": max_res}
		)
	if c.linh_thach < listing_fee:
		return _fail(
			"insufficient_stones",
			"You need %d spirit stones for the listing deposit." % listing_fee,
			{"listing_fee": listing_fee}
		)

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
	_sync_player_lt(db, c)

	db.set_owner(lot_item, _Pool.auction_owner(auction_id))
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

	var late_evals: int = (
		_Bidding.precompute_late_lot_mirrors(gd, db, auc, lot, game_seed, builds)
		if (str(lot_item.get("kind", "")) == "artifact" and s_abs >= fire_s - 2)
		else 0
	)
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
		"message":
		(
			"Consigned %s (reserve %d, deposit %d)."
			% [str(lot_item.get("name", lot_item_id)), player_reserve, listing_fee]
		),
	}


## Cancels a pending player consignment before the auction opens (`0` penalty, restores `reserved_listing_fee`
## directly without any `MoneyLedger` call and returns item via `db.set_owner()`).
static func cancel_consignment(db: WorldDB, c: Character, auction_id: String, item_id: String) -> Dictionary:
	if db == null or c == null:
		return _fail("invalid_args", "Cancel consignment unavailable.")
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
	if auc.is_empty():
		return _fail("unknown_auction", "Auction not found.")
	if str(auc.get("status", "")) != "announced":
		return _fail("auction_already_open", "Cannot cancel once the Auction has opened.")
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var found_idx: int = -1
	for i in lots.size():
		if lots[i] is Dictionary:
			var l: Dictionary = lots[i] as Dictionary
			if (
				str(l.get("item_id", "")) == item_id
				and str(l.get("consignor_id", "")) == c.id
				and str(l.get("status", "pending")) == "pending"
			):
				found_idx = i
				break
	if found_idx < 0:
		return _fail("lot_not_found", "Consigned lot not found.")
	var lot: Dictionary = lots[found_idx] as Dictionary
	var refund: int = int(lot.get("reserved_listing_fee", 0))
	if refund > 0:
		c.linh_thach += refund
		_sync_player_lt(db, c)
		lot["reserved_listing_fee"] = 0
	var item: Dictionary = db.get_record("items", item_id)
	if not item.is_empty():
		_clear_consigned_flags(item)
		db.set_owner(item, c.id)
	lots.remove_at(found_idx)
	auc["lots"] = lots
	return {
		"ok": true,
		"reason": "",
		"item_id": item_id,
		"refund": refund,
		"message": "Cancelled consignment and refunded %d spirit stones." % refund
	}


## Cancels an entire `"announced"` or `"open"` auction (e.g., holding sect fell), restoring all pending
## `reserved_listing_fee` deposits (both live [param player] and DB) and returning all consigned items.
static func cancel_auction(
	db: WorldDB, auction_id: String, player: Character = null, reason: String = "cancelled"
) -> Dictionary:
	if db == null:
		return {"ok": false, "refunded": 0, "returned_items": []}
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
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
			_Pool.refund_person_deposit(db, cid, rfee, player)
			total_refund += rfee
			lot["reserved_listing_fee"] = 0
		var item: Dictionary = db.get_record("items", iid)
		if not item.is_empty():
			_clear_consigned_flags(item)
			if cid == "":
				if str(item.get("pavilion_source", "")) in ["pawn", "pawned"]:
					db.set_owner(item, _MarketPavilion.vault_owner(place_id))
				else:
					db.remove("items", iid)
			else:
				var crec: Dictionary = db.peek_record("people", cid)
				var is_player_c: bool = (player != null and cid == player.id) or bool(crec.get("is_player", false))
				if is_player_c:
					var at_venue: bool = (
						(player != null and player.location_id == place_id)
						or str(crec.get("location_id", "")) == place_id
					)
					db.set_owner(item, cid if at_venue else _Pool.claim_owner(place_id, cid))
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
	_Pool.mark_auction_inactive(db, auction_id)
	return {"ok": true, "refunded": total_refund, "returned_items": returned}


# --- Player-Attended Turn-Stepped English Bidding ---------------------------------


## Enters an `"open"` auction at the player's current settlement in `0` seasons (AC-MK-13d, AC-MK-13e).
static func auction_enter(
	gd: GameData, db: WorldDB, player: Character, auction_id: String, s_abs: int, builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or player == null:
		return _fail("invalid_args", "Cannot enter auction.")
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
	if auc.is_empty():
		return _fail("unknown_auction", "Auction not found.")
	if str(auc.get("status", "")) != "open":
		return _fail("auction_not_open", "This Auction is not open right now.")
	var place_id: String = str(auc.get("place_id", ""))
	if player.location_id != place_id:
		return _fail("wrong_place", "You must be at %s to attend this Auction." % str(auc.get("place_name", place_id)))
	var acc: Dictionary = Market.new(gd, db, ItemFactory.new(gd)).market_access_check(place_id, player.sect_id)
	if not bool(acc.ok):
		return _fail(str(acc.reason), str(acc.message))

	_Pool.sweep_dead_npc_lots(db, auc)
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	if not bool(ls.get("active", false)):
		ls = {
			"active": true,
			"lot_idx": 0,
			"sect_budgets_rem": _Pool.init_sect_auction_budgets(gd, db, bool(auc.get("is_great_seat", false))),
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
	var v: Dictionary = _validate_open_lot(
		gd,
		db,
		money,
		player,
		auction_id,
		"Cannot place bid.",
		"Enter the Auction before bidding.",
		"This lot has already closed."
	)
	if not bool(v.ok):
		return v.res
	var auc: Dictionary = v.auc
	var ls: Dictionary = v.ls
	var lot_idx: int = int(v.lot_idx)
	var lot: Dictionary = v.lot
	if str(lot.get("consignor_id", "")) == player.id:
		return _fail("consignor_cannot_bid", "You cannot bid on your own consigned lot.")
	if bool(ls.get("player_passed", false)):
		return _fail("already_passed", "You already passed on this lot.")

	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var max_affordable: int = maxi(0, player.linh_thach)
	if bid_amount > max_affordable:
		return _fail(
			"insufficient_stones",
			"You only have %d spendable spirit stones." % max_affordable,
			{"max_affordable": max_affordable}
		)

	var step_v: int = _Pool.bid_step(gd, current_bid) if leader_id != "" else 0
	var min_raise: int = current_bid + step_v
	if leader_id == "":
		if bid_amount < reserve:
			return _fail("below_reserve", "Opening bid must be at least %d." % reserve, {"reserve": reserve})
	else:
		if leader_id == player.id:
			return _fail("already_leader", "You already hold the highest bid.")
		if bid_amount <= current_bid:
			return _fail("bid_too_low", "Bid must exceed current bid (%d)." % current_bid, {"current_bid": current_bid})
		var is_all_in: bool = (
			bid_amount == max_affordable and current_bid < max_affordable and max_affordable < min_raise
		)
		if bid_amount < min_raise and not is_all_in:
			return _fail(
				"illegal_partial_raise",
				"Raise must be at least %d (or exact All-In %d)." % [min_raise, max_affordable],
				{"min_raise": min_raise, "max_affordable": max_affordable}
			)

	ls["leader_id"] = player.id
	ls["current_bid"] = bid_amount
	(ls["log"] as Array).append(
		{
			"bidder_id": player.id,
			"amount": bid_amount,
			"all_in": bid_amount == max_affordable and leader_id != "" and bid_amount < min_raise
		}
	)

	var npc_raised: Dictionary = _step_one_npc_response(gd, ls, reserve, db, lot)
	if not npc_raised.is_empty():
		var is_spite: bool = bool(npc_raised.get("spite_bid", false))
		var sealed_scr: bool = bool(auc.get("sealed_screen", false)) or bool(ls.get("sealed_screen", false))
		var rname: String = str(npc_raised.get("name", npc_raised.get("npc_id", "")))
		if sealed_scr:
			var rnid: String = str(npc_raised.get("npc_id", ""))
			var b_arr: Array = Array(ls.get("bidders", []))
			var found_idx: int = -1
			for bi in b_arr.size():
				if b_arr[bi] is Dictionary and str((b_arr[bi] as Dictionary).get("npc_id", "")) == rnid:
					found_idx = bi
					break
			var slot_n: int = (found_idx + 1) if found_idx >= 0 else (int(RngUtils.stable_hash(rnid) % 9) + 1)
			rname = "Silk Screen #%d" % slot_n
		return {
			"ok": true,
			"reason": "",
			"lot_settled": false,
			"leader_id": str(ls.leader_id),
			"current_bid": int(ls.current_bid),
			"spite_bid": is_spite,
			"npc_response": npc_raised,
			"live_state": ls.duplicate(true),
			"message": (
				"%s slammed a Rival Spite Bid of %d!" % [rname, int(ls.current_bid)]
				if is_spite
				else "%s raised to %d." % [rname, int(ls.current_bid)]
			),
		}

	var settled: Dictionary = _settle_lot(
		gd,
		db,
		money,
		player,
		auc,
		lot,
		_player_winner_info(player),
		int(ls.current_bid),
		s_abs,
		ls.sect_budgets_rem,
		true
	)
	ls["lot_idx"] = lot_idx + 1
	_advance_to_next_pending_lot(gd, db, player, auc, s_abs, builds)
	return {
		"ok": true,
		"reason": "",
		"lot_settled": true,
		"spite_bid": false,
		"settlement": settled,
		"auction_status": str(auc.get("status", "")),
		"live_state": (auc.get("live_state", {}) as Dictionary).duplicate(true),
		"message": "Won lot for %d spirit stones." % int(settled.get("hammer", 0)),
	}


## Submits a Jump Bid (`+15%` / `+30%`) during turn-stepped English bidding (0 seasons).
static func auction_jump_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	jump_pct: float,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var v: Dictionary = _validate_open_lot(
		gd,
		db,
		money,
		player,
		auction_id,
		"Cannot place jump bid.",
		"Enter the Auction before bidding.",
		"This lot has already closed."
	)
	if not bool(v.ok):
		return v.res
	var ls: Dictionary = v.ls
	var lot: Dictionary = v.lot
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var target_bid: int = MarketAuctions.compute_jump_bid(gd, current_bid, reserve, leader_id, jump_pct)
	var log_before: int = Array(ls.get("log", [])).size()
	var res: Dictionary = auction_bid(gd, db, money, player, auction_id, target_bid, s_abs, builds)
	if bool(res.get("ok", false)):
		res["jump_bid"] = true
		res["jump_pct"] = jump_pct
		res["jump_amount"] = target_bid
		var log_arr: Array = Array(ls.get("log", []))
		if not bool(res.get("lot_settled", false)) and log_before < log_arr.size() and log_arr[log_before] is Dictionary:
			(log_arr[log_before] as Dictionary)["jump_bid"] = true
			(log_arr[log_before] as Dictionary)["jump_pct"] = jump_pct
			res["live_state"] = ls.duplicate(true)
	return res


## Submits a Proxy Max Bid: auto-steps minimum valid raises up to [param max_bid], settling if the player
## wins outright or pausing cleanly (`proxy_outbid: true`) the instant an NPC pushes past [param max_bid].
static func auction_proxy_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	max_bid: int,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var v: Dictionary = _validate_open_lot(
		gd,
		db,
		money,
		player,
		auction_id,
		"Cannot set proxy bid.",
		"Enter the Auction before bidding.",
		"This lot has already closed."
	)
	if not bool(v.ok):
		return v.res
	var ls: Dictionary = v.ls
	var lot: Dictionary = v.lot
	if str(lot.get("consignor_id", "")) == player.id:
		return _fail("consignor_cannot_bid", "You cannot bid on your own consigned lot.")
	if bool(ls.get("player_passed", false)):
		return _fail("already_passed", "You already passed on this lot.")
	var max_affordable: int = maxi(0, player.linh_thach)
	if max_bid > max_affordable:
		return _fail(
			"insufficient_stones",
			"Proxy max (%d) exceeds your spendable spirit stones (%d)." % [max_bid, max_affordable],
			{"max_affordable": max_affordable}
		)
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var min_req: int = reserve if leader_id == "" else current_bid + _Pool.bid_step(gd, current_bid)
	var is_all_in_max: bool = (
		leader_id != "" and max_bid == max_affordable and current_bid < max_affordable and max_affordable < min_req
	)
	if max_bid < min_req and not is_all_in_max:
		return _fail(
			"proxy_below_min",
			"Proxy max must be at least %d." % min_req,
			{"min_raise": min_req}
		)

	ls["proxy_max_bid"] = max_bid
	var steps_taken: int = 0
	var spite_seen: bool = false
	var last_res: Dictionary = {}
	var guard: int = 0
	while guard < 1000:
		guard += 1
		var cur_leader: String = str(ls.get("leader_id", ""))
		var cur_bid: int = int(ls.get("current_bid", 0))
		if cur_leader == player.id:
			break
		var next_min: int = reserve if cur_leader == "" else cur_bid + _Pool.bid_step(gd, cur_bid)
		var bid_amt: int = next_min
		if bid_amt > max_bid:
			if cur_leader != "" and max_bid == max_affordable and cur_bid < max_affordable and max_affordable < next_min:
				bid_amt = max_affordable
			else:
				break
		last_res = auction_bid(gd, db, money, player, auction_id, bid_amt, s_abs, builds)
		if not bool(last_res.get("ok", false)):
			return last_res
		steps_taken += 1
		if bool(last_res.get("spite_bid", false)):
			spite_seen = true
		if bool(last_res.get("lot_settled", false)):
			last_res["proxy_max_bid"] = max_bid
			last_res["proxy_outbid"] = false
			last_res["steps_taken"] = steps_taken
			last_res["spite_bid_triggered"] = spite_seen
			return last_res
	last_res["proxy_max_bid"] = max_bid
	last_res["proxy_outbid"] = str(ls.get("leader_id", "")) != player.id
	last_res["steps_taken"] = steps_taken
	last_res["spite_bid_triggered"] = spite_seen
	last_res["live_state"] = ls.duplicate(true)
	return last_res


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
	var v: Dictionary = _validate_open_lot(
		gd, db, money, player, auction_id, "Cannot pass.", "Enter the Auction first.", "Lot already settled."
	)
	if not bool(v.ok):
		return v.res
	var auc: Dictionary = v.auc
	var ls: Dictionary = v.ls
	var lot_idx: int = int(v.lot_idx)
	var lot: Dictionary = v.lot

	ls["player_passed"] = true
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var bidders: Array = Array(ls.get("bidders", []))
	var res_bid: Dictionary = (
		_clear_npc_only(gd, bidders, reserve)
		if str(ls.get("leader_id", "")) == ""
		else _finish_active_english_bidding(gd, ls, reserve, bidders, player, db, lot)
	)
	var settled: Dictionary = _settle_lot(
		gd, db, money, player, auc, lot, res_bid.winner, int(res_bid.hammer), s_abs, ls.sect_budgets_rem, true
	)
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
		return _fail("invalid_args", "Cannot leave auction.")
	var auc: Dictionary = db.get_record(_Pool.TABLE, auction_id)
	if auc.is_empty():
		return _fail("unknown_auction", "Auction not found.")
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
	if not (pool_ctx is Dictionary and bool((pool_ctx as Dictionary).get("_dead_lots_swept", false))):
		_Pool.sweep_dead_npc_lots(db, auc)
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var auc_id: String = str(auc.get("id", ""))
	var auc_place_id: String = str(auc.get("place_id", ""))
	var player_id: String = player.id if player != null else ""
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	var sect_budgets_rem: Dictionary = (
		ls["sect_budgets_rem"] as Dictionary
		if (bool(ls.get("active", false)) and ls.get("sect_budgets_rem", null) is Dictionary)
		else _Pool.init_sect_auction_budgets(gd, db, is_gs)
	)
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var settled_lots: Array = []
	var notices: Array = []
	var active_lot_idx: int = int(ls.get("lot_idx", -1)) if bool(ls.get("active", false)) else -1
	var auc_pool: Variant = null
	var budget_idx: Variant = null
	var reserve_arr: Array = (
		(pool_ctx as Dictionary)["_reserve_arr"] as Array
		if (pool_ctx is Dictionary and (pool_ctx as Dictionary).has("_reserve_arr"))
		else _MarketEval.reserve_by_realm(gd)
	)
	var npc_tags_cache: Dictionary = {}
	var npc_combat_cache: Dictionary = {}
	if pool_ctx is Dictionary:
		var pcd: Dictionary = pool_ctx as Dictionary
		if not pcd.has("npc_tags"):
			pcd["npc_tags"] = {}
		if not pcd.has("npc_combat"):
			pcd["npc_combat"] = {}
		npc_tags_cache = pcd["npc_tags"] as Dictionary
		npc_combat_cache = pcd["npc_combat"] as Dictionary
	var eval_cache_v: Variant = auc.get("eval_cache", null)
	var eval_by_item: Variant = (
		_Bidding.index_eval_cache_by_item(eval_cache_v as Dictionary)
		if (eval_cache_v is Dictionary and not (eval_cache_v as Dictionary).is_empty())
		else null
	)
	var pre_gs_visitors: Variant = (
		_Bidding.great_seat_visitor_pool_cached(db, auc, 3, pool_ctx)
		if is_gs
		else null
	)

	for i in lots.size():
		var lot_v: Variant = lots[i]
		if not (lot_v is Dictionary):
			continue
		var lot: Dictionary = lot_v as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var reserve: int = maxi(1, int(lot.get("reserve", 1)))
		var had_rfee: bool = int(lot.get("reserved_listing_fee", 0)) > 0
		var clr: Dictionary
		var active_leader_id: String = str(ls.get("leader_id", ""))
		var use_active_english: bool = false
		if i == active_lot_idx and active_leader_id != "":
			if player_id != "" and active_leader_id == player_id:
				use_active_english = true
			else:
				for b_chk in Array(ls.get("bidders", [])):
					if b_chk is Dictionary and str((b_chk as Dictionary).get("npc_id", "")) == active_leader_id:
						use_active_english = true
						break
		if use_active_english:
			clr = _finish_active_english_bidding(gd, ls, reserve, Array(ls.get("bidders", [])), player, db, lot)
		else:
			if budget_idx == null:
				if pool_ctx is Dictionary and (pool_ctx as Dictionary).has("season_idx"):
					budget_idx = _Pool.build_auction_budget_idx_from_season(
						gd, db, auc, lots, i, pool_ctx as Dictionary, reserve_arr
					)
				if budget_idx == null:
					auc_pool = (
						_Pool.regional_bidder_pool_ctx(db, auc, pool_ctx as Dictionary, false)
						if pool_ctx is Dictionary
						else _Pool.regional_bidder_pool(db, auc, "")
					)
					budget_idx = _Pool.build_auction_budget_idx(gd, db, auc, lots, i, auc_pool as Array, reserve_arr)
				if budget_idx is Dictionary:
					var bidx_d: Dictionary = budget_idx as Dictionary
					if eval_by_item is Dictionary: bidx_d["_eval_by_item"] = eval_by_item
					_Pool.ensure_place_cache(db)
					bidx_d["_place_id"] = auc_place_id
					bidx_d["_allowed_regs"] = _Pool._allowed_regs_map(db, auc_place_id, str(auc.get("region_id", "")), str(auc.get("market_sect_id", "")))
					if is_gs: bidx_d["_gs_visitors"] = pre_gs_visitors as Array if pre_gs_visitors is Array else _Bidding._gs_visitors_shared(db, auc, pool_ctx)
			var finalists: Array = _Bidding.select_lot_finalists(
				gd, db, auc, lot, s_abs, sect_budgets_rem, builds, auc_pool, reserve_arr, npc_tags_cache, npc_combat_cache, budget_idx, eval_by_item, pre_gs_visitors
			)
			clr = _clear_npc_only(gd, finalists, reserve)

		var sres: Dictionary = _settle_lot(
			gd, db, money, player, auc, lot, clr.winner, int(clr.hammer), s_abs, sect_budgets_rem, player_present
		)
		var cid_l: String = str(lot.get("consignor_id", ""))
		var is_npc_c: bool = cid_l != "" and cid_l != player_id
		if str(sres.get("status", "")) == "sold":
			var wid_s: String = str(sres.get("winner_id", ""))
			if wid_s != "":
				npc_tags_cache.erase(wid_s)
				npc_combat_cache.erase(wid_s)
				if budget_idx is Dictionary and wid_s != player_id:
					_Pool.update_auction_budget_idx(budget_idx as Dictionary, db, wid_s, reserve_arr)
			if is_npc_c:
				_mark_consignor_updated(pool_ctx, budget_idx, db, cid_l, reserve_arr)
		elif is_npc_c:
			npc_combat_cache.erase(cid_l)
			if had_rfee:
				_mark_consignor_updated(pool_ctx, budget_idx, db, cid_l, reserve_arr)
		settled_lots.append(sres)
		var s_notice: String = str(sres.get("notice", ""))
		if s_notice != "": notices.append(s_notice)

	auc["status"] = "settled"
	auc["settled_season"] = s_abs
	auc["live_state"] = {"active": false, "sect_budgets_rem": sect_budgets_rem}
	_Pool.mark_auction_inactive(db, auc_id)
	return {"auction_id": auc_id, "place_id": auc_place_id, "settled_lots": settled_lots, "notices": notices}


# --- Place Claim Box & Death Cleanup Hooks ----------------------------------------


## Returns non-destroyed items in [param person_id]'s Place Claim Box at [param place_id].
static func claim_box_items(db: WorldDB, place_id: String, person_id: String) -> Array:
	if db == null or place_id == "" or person_id == "":
		return []
	var out: Array = []
	for it in db.items_of(_Pool.claim_owner(place_id, person_id)):
		if not (it.has("destroyed_year") and it.get("destroyed_year", null) != null):
			out.append(it)
	return out


## Returns `{place_id: Array[item]}` across ALL `"claim:<place_id>:<person_id>"` buckets in [param db].
static func all_claim_boxes_for(db: WorldDB, person_id: String) -> Dictionary:
	var out: Dictionary = {}
	if db == null or person_id == "" or not db.has_claim_items(person_id):
		return out
	var claim_keys: Dictionary = db.claim_buckets_of(person_id)
	var iter_keys: Array = claim_keys.keys() if not claim_keys.is_empty() else db.owner_index_view().keys()
	var suffix: String = ":" + person_id
	var pfx_len: int = _Pool.CLAIM_OWNER_PREFIX.length()
	for raw_owner in iter_keys:
		var owner_s: String = str(raw_owner)
		if not owner_s.begins_with(_Pool.CLAIM_OWNER_PREFIX) or not owner_s.ends_with(suffix):
			continue
		var mid: String = owner_s.substr(pfx_len, owner_s.length() - pfx_len - suffix.length())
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
	gd: GameData, db: WorldDB, c: Character, place_id: String, item_ids: Array = []
) -> Dictionary:
	if gd == null or db == null or c == null or place_id == "":
		return _fail("invalid_args", "Claim Box unavailable.", {"collected_ids": []})
	if c.location_id != place_id:
		return _fail("wrong_place", "Travel to %s to collect from its Claim Box." % place_id, {"collected_ids": []})
	var avail: Array = claim_box_items(db, place_id, c.id)
	if avail.is_empty():
		return _fail("claim_box_empty", "Your Claim Box here is empty.", {"collected_ids": []})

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
				return _fail("item_not_in_claim_box", "Item %s is not in this Claim Box." % sid, {"collected_ids": []})
			wanted.append(avail_map[sid])

	var cur_wt: int = Market.cargo_weight(gd, db, c.id)
	var cap: int = Market.cargo_capacity(gd, db, c.id)
	var add_wt: int = 0
	for it in wanted:
		add_wt += Market.item_weight_unit(gd, it) * maxi(1, int(it.get("qty", 1)))
	if cur_wt + add_wt > cap:
		return _fail(
			"cargo_full",
			"Carry capacity exceeded (%d + %d > %d)." % [cur_wt, add_wt, cap],
			{"collected_ids": [], "cargo_weight": cur_wt, "add_weight": add_wt, "cargo_capacity": cap}
		)

	var collected: Array = []
	for it in wanted:
		db.set_owner(it, c.id)
		collected.append(str(it.id))
	return {
		"ok": true,
		"reason": "",
		"collected_ids": collected,
		"message": "Collected %d item(s) from the Claim Box." % collected.size()
	}


## Shared pending-lot cancel/refund and Claim Box sweep helper (`market.md` Rule 10 Ch. 2C, `ADR-0017` Decision 1.4).
## 1. Cancels all pending consigned lots owned by [param person_id] across BOTH `"announced"` and `"open"`
##    auctions, refunding `lot.reserved_listing_fee` onto BOTH live [param player] (when matching) and DB.
## 2. Returns consigned items via `db.set_owner(item, person_id)`.
## 3. Sweeps ALL `"claim:*:<person_id>"` Place Claim Box items via `db.set_owner(item, person_id)` with `0` orphans.
static func _cancel_consignments_and_sweep_claims(
	db: WorldDB, person_id: String, player: Character = null
) -> Dictionary:
	var out := {"cancelled_lots": 0, "refunded_fee": 0, "returned_consigned": [], "swept_claim_items": []}
	if db == null or person_id == "":
		return out
	for auc in _Pool.active_auctions(db):
		var lots_v: Variant = auc.get("lots", null)
		if not (lots_v is Array):
			continue
		for raw_l in lots_v as Array:
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("consignor_id", "")) != person_id or str(lot.get("status", "pending")) != "pending":
				continue
			var rfee: int = int(lot.get("reserved_listing_fee", 0))
			if rfee > 0:
				_Pool.refund_person_deposit(db, person_id, rfee, player)
				lot["reserved_listing_fee"] = 0
				out.refunded_fee = int(out.refunded_fee) + rfee
			var iid: String = str(lot.get("item_id", ""))
			var item: Dictionary = db.get_record("items", iid)
			if not item.is_empty():
				_clear_consigned_flags(item)
				db.set_owner(item, person_id)
				(out.returned_consigned as Array).append(iid)
			lot["status"] = "cancelled"
			out.cancelled_lots = int(out.cancelled_lots) + 1

	var boxes: Dictionary = all_claim_boxes_for(db, person_id)
	var place_keys: Array = boxes.keys()
	place_keys.sort()
	for pid in place_keys:
		for it in Array(boxes[pid]).duplicate():
			if it is Dictionary:
				db.set_owner(it as Dictionary, person_id)
				(out.swept_claim_items as Array).append(str((it as Dictionary).get("id", "")))
	return out


## Pre-death auction & Claim Box cleanup (market.md Rule 10 Ch. 2C, AC-MK-13e, R3-B3, R4-N5).
## MUST be called strictly BEFORE `_settle_player_purse()` (`game_session.gd`) and strictly BEFORE
## `estate_at_death` / `WorldMoney.settle_death()` (`world_ticker.gd`).
static func on_person_death(db: WorldDB, person_id: String, player: Character = null) -> Dictionary:
	var rec_ref: int = 0
	if player != null and player.id == person_id:
		rec_ref = reconcile_player_refunds(db, player)
	var out: Dictionary = _cancel_consignments_and_sweep_claims(db, person_id, player)
	out["reconciled_refund"] = rec_ref
	return out


## Pre-detach auction, escrow & Claim Box cleanup (`ADR-0017` Decision 1.4, Story 1.1).
## MUST be called strictly BEFORE `SessionSuccession._mark_prior_player()` and Step 3's `"detach"`
## `MoneyLedger.transfer()` while [param player] is still live and bound (`is_player == true`):
## 1. Reconciles any pending fallen-sect refunds onto live `player.linh_thach`.
## 2. Auto-leaves any entered `"open"` auction (`live_state.active == true`) cleanly.
## 3. Cancels and refunds every remaining `"pending"` lot consigned by `player.id` across BOTH
##    `"announced"` and `"open"` auctions via shared [method _cancel_consignments_and_sweep_claims].
## 4. Sweeps all `"claim:*:<player.id>"` Claim Box items back to `player.id` with zero dangling records.
static func cleanup_for_detach(
	db: WorldDB,
	player: Character,
	gd: GameData = null,
	money: MoneyLedger = null,
	s_abs: int = 0,
	builds: BuildGenerator = null
) -> Dictionary:
	var out := {
		"reconciled_refund": 0,
		"left_auctions": [],
		"settled_lots": [],
		"cancelled_lots": 0,
		"refunded_fee": 0,
		"returned_consigned": [],
		"swept_claim_items": [],
	}
	if db == null or player == null or player.id == "":
		return out

	var rec_ref: int = reconcile_player_refunds(db, player)
	out["reconciled_refund"] = rec_ref

	var active_open: Array = []
	for auc in _Pool.active_auctions(db):
		if str(auc.get("status", "")) != "open":
			continue
		var ls_v: Variant = auc.get("live_state", null)
		if ls_v is Dictionary and bool((ls_v as Dictionary).get("active", false)):
			active_open.append(auc)
	active_open.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", ""))
	)
	if not active_open.is_empty():
		var eff_money: MoneyLedger = money
		if eff_money == null and gd != null and db.count(WorldEconomy.TABLE) > 0:
			eff_money = MoneyLedger.new(db, player)
		for auc in active_open:
			var auc_id: String = str(auc.get("id", ""))
			if auc_id == "":
				continue
			if gd != null and eff_money != null:
				var eff_s: int = s_abs if s_abs > 0 else int(auc.get("fire_season", 0))
				var leave_res: Dictionary = auction_leave(gd, db, eff_money, player, auc_id, eff_s, builds)
				(out["left_auctions"] as Array).append(auc_id)
				for sl in Array(leave_res.get("settled_lots", [])):
					(out["settled_lots"] as Array).append(sl)
			else:
				var ls: Dictionary = auc["live_state"] as Dictionary
				ls["active"] = false
				ls["player_passed"] = true
				ls["is_consignor_spectator"] = false
				ls["proxy_max_bid"] = 0
				if str(ls.get("leader_id", "")) == player.id:
					ls["leader_id"] = ""
					ls["current_bid"] = 0
				(out["left_auctions"] as Array).append(auc_id)

	var swept: Dictionary = _cancel_consignments_and_sweep_claims(db, player.id, player)
	out["cancelled_lots"] = int(swept.get("cancelled_lots", 0))
	out["refunded_fee"] = int(swept.get("refunded_fee", 0))
	out["returned_consigned"] = swept.get("returned_consigned", [])
	out["swept_claim_items"] = swept.get("swept_claim_items", [])

	out["reconciled_refund"] = int(out["reconciled_refund"]) + reconcile_player_refunds(db, player)
	return out


## Returns all active (`"announced"` or `"open"`) consigned lot descriptors for [param person_id] across
## all auctions in [param db] (used by `GameQuery.inventory` to project read-only `Consigned` rows at `0` wt).
static func consigned_lots_of(db: WorldDB, person_id: String) -> Array:
	var out: Array = []
	if db == null or person_id == "" or db.count(_Pool.TABLE) == 0:
		return out
	var items_tbl: Dictionary = db.table_view("items")
	for auc in _Pool.active_auctions(db):
		var st: String = str(auc.get("status", ""))
		for raw_l in Array(auc.get("lots", [])):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("consignor_id", "")) == person_id and str(lot.get("status", "pending")) == "pending":
				var iid: String = str(lot.get("item_id", ""))
				var it_v: Variant = items_tbl.get(iid)
				if it_v is Dictionary and not (it_v as Dictionary).is_empty():
					var it: Dictionary = it_v as Dictionary
					(
						out
						. append(
							{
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
							}
						)
					)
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
	elig.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var wa: int = int(a.wtp_eff)
			var wb: int = int(b.wtp_eff)
			return wa > wb if wa != wb else str(a.npc_id) < str(b.npc_id)
	)
	var first: Dictionary = elig[0]
	if elig.size() == 1:
		return {"winner": first, "hammer": reserve}
	var wtp2: int = int((elig[1] as Dictionary).wtp_eff)
	return {"winner": first, "hammer": mini(int(first.wtp_eff), maxi(reserve, wtp2 + _Pool.bid_step(gd, wtp2)))}


static func _step_one_npc_response(
	gd: GameData, ls: Dictionary, reserve: int, db: WorldDB = null, lot: Dictionary = {}
) -> Dictionary:
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var best_bidder: Dictionary = {}
	var best_bid: int = -1
	var best_is_spite: bool = false
	var best_eff_limit: int = 0
	var min_raise: int = current_bid + (_Pool.bid_step(gd, current_bid) if leader_id != "" else 0)

	for b_v in Array(ls.get("bidders", [])):
		if not (b_v is Dictionary):
			continue
		var b: Dictionary = b_v as Dictionary
		var nid: String = str(b.get("npc_id", ""))
		if nid == "" or nid == leader_id or bool(b.get("passed", false)):
			continue
		var wtp_eff: int = int(b.get("wtp_eff", 0))
		var eff_limit: int = wtp_eff
		if db != null and not lot.is_empty() and leader_id != "":
			eff_limit = _Bidding.compute_feud_spite_wtp(gd, db, b, lot, leader_id)
		var proposed: int = -1
		if leader_id == "":
			if wtp_eff >= reserve:
				proposed = reserve
		elif eff_limit >= min_raise:
			proposed = min_raise
		elif eff_limit > current_bid:
			proposed = eff_limit
		if (
			proposed >= 0
			and (proposed > best_bid or (proposed == best_bid and nid < str(best_bidder.get("npc_id", ""))))
		):
			best_bid = proposed
			best_bidder = b
			best_is_spite = proposed > wtp_eff
			best_eff_limit = eff_limit

	if best_bidder.is_empty():
		return {}
	ls["leader_id"] = str(best_bidder.npc_id)
	ls["current_bid"] = best_bid
	(
		(ls["log"] as Array)
		. append(
			{
				"bidder_id": str(best_bidder.npc_id),
				"amount": best_bid,
				"spite_bid": best_is_spite,
				"all_in": leader_id != "" and best_bid == best_eff_limit and best_bid < min_raise,
			}
		)
	)
	var out_b: Dictionary = best_bidder.duplicate()
	out_b["spite_bid"] = best_is_spite
	return out_b


static func _advance_to_next_pending_lot(
	gd: GameData, db: WorldDB, player: Character, auc: Dictionary, s_abs: int, builds: BuildGenerator
) -> void:
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var idx: int = int(ls.get("lot_idx", 0))
	while (
		idx < lots.size()
		and not (lots[idx] is Dictionary and str((lots[idx] as Dictionary).get("status", "pending")) == "pending")
	):
		idx += 1
	ls["leader_id"] = ""
	ls["current_bid"] = 0
	ls["proxy_max_bid"] = 0
	if idx >= lots.size():
		auc["status"] = "settled"
		auc["settled_season"] = s_abs
		ls["active"] = false
		ls["lot_idx"] = lots.size()
		ls["bidders"] = []
		_Pool.mark_auction_inactive(db, str(auc.get("id", "")))
		return
	var lot: Dictionary = lots[idx] as Dictionary
	ls["lot_idx"] = idx
	ls["player_passed"] = false
	ls["is_consignor_spectator"] = (player != null and str(lot.get("consignor_id", "")) == player.id)
	ls["log"] = []
	var fins: Array = _Bidding.select_lot_finalists(
		gd, db, auc, lot, s_abs, ls.get("sect_budgets_rem", {}) as Dictionary, builds
	)
	if player != null:
		fins = _Bidding.append_feud_rivals(gd, db, auc, lot, player, fins)
	ls["bidders"] = fins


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
	var is_player_consignor: bool = player != null and consignor_id == player.id
	var listing_fee: int = int(lot.get("listing_fee", 0))
	var reserved_fee: int = int(lot.get("reserved_listing_fee", 0))

	# 1. Per-lot reserved_listing_fee restore strictly inside Lot i's settlement step (R3-B1).
	if reserved_fee > 0:
		if is_player_consignor:
			player.linh_thach += reserved_fee
			_sync_player_lt(db, player)
		elif consignor_id != "":
			_Pool.refund_person_deposit(db, consignor_id, reserved_fee, null)
		lot["reserved_listing_fee"] = 0

	var hm: Array[String] = MarketAuctions._active_holder_and_market_sect(db, place_id)
	var holder_id: String = hm[0]
	var market_sect_id: String = hm[1]
	var fee_target: String = (
		("sect:" + holder_id) if holder_id != "" else (("pool:" + market_sect_id) if market_sect_id != "" else "")
	)
	var house_target: String = (
		("pool:" + market_sect_id) if market_sect_id != "" else (("sect:" + holder_id) if holder_id != "" else "")
	)
	var winner_id: String = str(winner_info.get("npc_id", ""))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var is_player_winner: bool = false
	var winner_holder: String = ""
	var winner_sect_id: String = ""
	var winner_sect_holder: String = ""
	var p_part: int = 0
	var s_part: int = 0

	if winner_id != "" and hammer > 0:
		is_player_winner = player != null and winner_id == player.id
		winner_holder = MoneyLedger.PLAYER if is_player_winner else ("npc:" + winner_id)
		winner_sect_id = "" if is_player_winner else str(winner_info.get("sect_id", ""))
		var avail_winner_cash: int = maxi(0, int(floor(money.balance(winner_holder))))
		var declared_cash: int = (
			hammer if is_player_winner else mini(hammer, maxi(0, int(winner_info.get("cash_max", avail_winner_cash))))
		)
		p_part = mini(hammer, mini(declared_cash, avail_winner_cash))
		s_part = hammer - p_part
		winner_sect_holder = ("sect:" + winner_sect_id) if (s_part > 0 and winner_sect_id != "") else ""

		if s_part > 0:
			var sect_avail: int = (
				maxi(0, int(floor(money.balance(winner_sect_holder)))) if winner_sect_holder != "" else 0
			)
			if winner_sect_id != "" and sect_budgets_rem.has(winner_sect_id):
				sect_avail = mini(sect_avail, maxi(0, int(sect_budgets_rem.get(winner_sect_id, 0))))
			if sect_avail < s_part:
				s_part = sect_avail
				hammer = p_part + s_part

	if winner_id == "" or hammer <= 0 or hammer < reserve:
		if is_player_consignor and listing_fee > 0:
			_credit_sect_fee(
				db,
				fee_target,
				holder_id,
				_pay_to(money, MoneyLedger.PLAYER, fee_target, listing_fee, "auction_listing_fee")
			)
		var delivery: String = "removed"
		if not item.is_empty():
			_clear_consigned_flags(item)
			if consignor_id == "":
				if str(item.get("pavilion_source", "")) in ["pawn", "pawned"]:
					item["auction_unsold_count"] = int(item.get("auction_unsold_count", 0)) + 1
					db.set_owner(item, _MarketPavilion.vault_owner(place_id))
					delivery = "vault"
				else:
					db.remove("items", item_id)
			elif is_player_consignor:
				delivery = _deliver_to_player(gd, db, player, place_id, item, true, player_present)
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
		var notice_u: String = (
			(
				"Auction lot %s went unsold (fee %d; %s)."
				% [
					str(item.get("name", item_id)),
					listing_fee,
					"sent to Claim Box" if delivery == "claim_box" else "returned"
				]
			)
			if is_player_consignor
			else ""
		)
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

	var fee_eff: int = 0
	var seller_net: int = 0
	var legs: Array = [0, 0, 0, 0]

	if consignor_id == "":
		_pay_to(money, winner_holder, house_target, p_part, "auction_house_buy")
		if s_part > 0 and winner_sect_holder != "":
			_pay_to(money, winner_sect_holder, house_target, s_part, "auction_house_sect_support")
		if is_player_winner and market_sect_id != "":
			var m_rec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(market_sect_id))
			if not m_rec.is_empty():
				m_rec["turnover_player"] = float(m_rec.get("turnover_player", 0.0)) + float(hammer)
		legs = [p_part, s_part, 0, 0]
	else:
		var eff_listing: int = listing_fee if is_player_consignor else 0
		fee_eff = mini(
			hammer, maxi(eff_listing, int(floor(float(hammer) * float(_Pool.config(gd).get("house_fee", 0.10)))))
		)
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
		_credit_sect_fee(db, fee_target, holder_id, moved_3 + moved_4)

	if s_part > 0 and winner_sect_id != "":
		sect_budgets_rem[winner_sect_id] = maxi(0, int(sect_budgets_rem.get(winner_sect_id, 0)) - s_part)

	var delivery_s: String = "npc_inventory"
	if not item.is_empty():
		_clear_consigned_flags(item)
		item["auction_bought_s"] = s_abs
		if str(item.get("kind", "")) == "cong_phap":
			item["market_bought"] = true
		if market_sect_id != "":
			item["origin_market"] = WorldEconomy.market_id(market_sect_id)
		var sect_owner_id: String = str(item.get("sect_owner_id", ""))
		if (
			sect_owner_id != ""
			and sect_owner_id != holder_id
			and sect_owner_id != market_sect_id
			and consignor_id != ""
		):
			var spy_l: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
			_MarketPavilion.arm_manual_leak(
				gd,
				db,
				sect_owner_id,
				consignor_id,
				winner_id,
				place_id,
				item_id,
				str(item.get("name", item_id)),
				int(s_abs / spy_l),
				s_abs % spy_l,
				"auction"
			)
		if is_player_winner:
			delivery_s = _deliver_to_player(gd, db, player, place_id, item, false, true)
		else:
			db.set_owner(item, winner_id)
			delivery_s = "npc_inventory"
			if (
				str(item.get("kind", "")) == "artifact"
				and float(winner_info.get("g_eval", 0.0)) > 0.0
				and float(winner_info.get("fit_raw", 0.0)) >= 0.0
			):
				_equip_won_artifact_on_npc(
					db,
					winner_id,
					item_id,
					str(winner_info.get("target_slot", "")),
					str(winner_info.get("displaced_id", ""))
				)
		if winner_id != "" and ItemFactory.is_legendary_or_unique(item):
			var spy_p: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
			@warning_ignore("integer_division")
			var p_year: int = int(s_abs / spy_p)
			var p_season: int = posmod(s_abs, spy_p)
			ItemFactory.record_provenance(
				db,
				item_id,
				"transferred",
				p_year,
				p_season,
				{
					"person_id": winner_id,
					"from_person_id": consignor_id,
					"place_id": place_id,
					"cause_ref": "auction:%s" % str(auc.get("id", "")),
					"item": item,
					"gd": gd,
				},
				true,
				gd
			)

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
		"notice":
		(
			(
				"Auction lot %s sold for %d (net +%d after %d fee)."
				% [str(item.get("name", item_id)), hammer, seller_net, fee_eff]
			)
			if is_player_consignor
			else (
				(
					"Won Auction lot %s for %d (%s)."
					% [
						str(item.get("name", item_id)),
						hammer,
						"sent to Claim Box" if delivery_s == "claim_box" else "added to inventory"
					]
				)
				if is_player_winner
				else ""
			)
		),
	}
	for k in ["status", "hammer", "winner_id", "fee_eff", "seller_net", "p_part", "s_part", "legs", "delivery"]:
		lot[k] = res_s[k]
	_append_resolved(auc, res_s)
	return res_s


static func _pay_to(money: MoneyLedger, from_holder: String, to_holder: String, amount: int, cause: String) -> float:
	if amount <= 0 or from_holder == "":
		return 0.0
	if to_holder == "":
		return money.burn(from_holder, float(amount), "burn_craft")
	return 0.0 if from_holder == to_holder else money.transfer(from_holder, to_holder, float(amount), cause)


static func _equip_won_artifact_on_npc(
	db: WorldDB, npc_id: String, item_id: String, target_slot: String, displaced_id: String
) -> void:
	var npc: Dictionary = db.get_record("people", npc_id)
	if npc.is_empty():
		return
	var eq: Array = Array(npc.get("equipped", [])).duplicate()
	var eslots: Dictionary = (
		(npc.get("equip_slots", {}) as Dictionary).duplicate() if npc.get("equip_slots", null) is Dictionary else {}
	)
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
