extends RefCounted
## Read-only Market, Auction, Claim Box, and Barter projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _RARITY_WORDS := {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}


## The market's goods at [param place_id] as display lines (a stand-in until the trade window is designed).
static func market_lines(s: Object, place_id: String) -> Array:
	var out: Array = []
	for it in s.market.stock(place_id):
		out.append(s.items.describe(it))
	return out


## The market's goods at [param place_id] as structured item rows with PoE2-style [ItemCard] data.
## Strictly read-only (zero RNG draws, never calls ensure_stock / restock_raw); returns deep copies.
static func market_items(s: Object, place_id: String) -> Array:
	if s == null or s.market == null or s.player == null or s.gd == null:
		return []
	var gd: GameData = s.gd
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(c, gd, s.db, sh)
	var equipped_named_ids: Array = _QCommon.equipped_named_ids(s.db, placed)
	var holders: Dictionary = {}
	for slot in EquipSlots.base_slot_names(gd):
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return _QCommon.art_icon(aid, icon_cache)
	var out: Array = []
	for it in s.market.stock(place_id):
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = _QCommon.item_icon(it, icon_cache)
		var card_ctx: Dictionary = {
			"linh_can": c.linh_can,
			"equipped_named_ids": equipped_named_ids,
			"value": s.items.value_of(it),
			"icon": icon_path,
			"art_icon_fn": art_icon_fn,
		}
		if kind == "artifact":
			for slot in EquipSlots.base_slot_names(gd):
				var sl_s: String = str(slot)
				if EquipSlots.fits(gd, it, sl_s) and holders.has(sl_s) and not Array(holders[sl_s]).is_empty():
					card_ctx["compare_against"] = s.db.get_record("items", str(holders[sl_s][0]))
					card_ctx["compare_slot"] = sl_s
					break
		out.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", "")),
			"kind": kind,
			"rarity": ItemRarity.of(gd, it),
			"qty": int(it.get("qty", 1)),
			"price": s.market.buy_price(c, sh, it, place_id),
			"grade": str(gd_info.grade),
			"detail": str(gd_info.detail),
			"text": text,
			"icon": icon_path,
			"card": ItemCard.build(gd, it, card_ctx),
		})
	return out


## Composite pure-peek read-only market & *Vạn Bảo Lâu* Pavilion view for [param place_id]
## (defaults to `s.player.location_id` when empty; ADR-0006, ADR-0013, market.md UI Requirements & AC-MK-14).
## Builds `s.sheet()` ONCE per call, performs zero DB/RNG mutations (leaves `s.to_dict()` and `s.rng.state`
## bit-identical), and returns complete deep copies (`duplicate(true)`) including `Breakdown.to_dict()` payloads.
static func market_view(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.market == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var place: Dictionary = db.get_record("places", eff_pid)
	var pkind: String = str(place.get("kind", ""))
	var has_mkt: bool = bool(place.get("market", false))
	var acc: Dictionary = s.market.market_access_check(eff_pid, c.sect_id)

	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(c, gd, db, sh)
	var equipped_named_ids: Array = _QCommon.equipped_named_ids(db, placed)
	var holders: Dictionary = {}
	for slot in EquipSlots.base_slot_names(gd):
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))

	var m_cfg: Dictionary = gd.session().market
	var profiles: Dictionary = m_cfg.get("by_place_kind", {}) as Dictionary if m_cfg.get("by_place_kind", null) is Dictionary else {}
	var prof: Dictionary = profiles.get(pkind, profiles.get("town", {})) as Dictionary if has_mkt else {}
	var max_tier_c: int = int(prof.get("max_tier_consumable", 0)) if has_mkt else 0

	var cargo_w: int = Market.cargo_weight(gd, db, c.id)
	var cargo_cap: int = Market.cargo_capacity(gd, db, c.id)
	var pstat: Dictionary = _MarketPavilion.pawn_pool_status(gd, db, eff_pid)

	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return _QCommon.art_icon(aid, icon_cache)

	# 1. Tier-1 Buy shelf rows
	var buy_rows: Array = []
	for it in s.market.stock(eff_pid):
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = _QCommon.item_icon(it, icon_cache)
		var card_ctx: Dictionary = _market_card_ctx(gd, db, s.items, c, it, equipped_named_ids, holders, icon_path, art_icon_fn)
		var ic: Dictionary = s.market.item_class(it)
		var bd_buy: Breakdown = s.market.buy_price_breakdown(c, sh, it, eff_pid)
		buy_rows.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", "")),
			"kind": kind,
			"rarity": ItemRarity.of(gd, it),
			"tier": _market_item_tier(gd, it),
			"grade_rank": int(it.get("grade", 0)),
			"qty": maxi(1, int(it.get("qty", 1))),
			"price": int(roundi(bd_buy.total)),
			"breakdown": bd_buy.to_dict(),
			"is_raw": bool(ic.get("raw", false)),
			"shelf_protected": bool(it.get("shelf_protected", false)),
			"origin_market": str(it.get("origin_market", "")),
			"weight_unit": Market.item_weight_unit(gd, it),
			"grade": str(gd_info.grade),
			"detail": str(gd_info.detail),
			"text": text,
			"icon": icon_path,
			"card": ItemCard.build(gd, it, card_ctx),
			"item": it.duplicate(true),
		})

	# 2. Tier-1 Sell & Tier-2 Pawn candidate rows from player's owned items
	var sell_rows: Array = []
	var pawn_rows: Array = []
	for it in db.items_of(c.id):
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		var iid: String = str(it.get("id", ""))
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = _QCommon.item_icon(it, icon_cache)
		var card_ctx: Dictionary = _market_card_ctx(gd, db, s.items, c, it, equipped_named_ids, holders, icon_path, art_icon_fn)
		var is_t2: bool = _MarketAppraisal.is_non_fungible(gd, it)
		var is_pb: bool = bool(it.get("is_phu_bao", false))
		var vchk: Dictionary = s.market.validate_outbound_item(c, eff_pid, iid, true)
		var bd_sell: Breakdown = s.market.sell_price_breakdown(c, sh, it, eff_pid)
		sell_rows.append({
			"id": iid,
			"name": str(it.get("name", "")),
			"kind": kind,
			"rarity": ItemRarity.of(gd, it),
			"tier": _market_item_tier(gd, it),
			"grade_rank": int(it.get("grade", 0)),
			"qty": maxi(1, int(it.get("qty", 1))),
			"price": int(roundi(bd_sell.total)),
			"breakdown": bd_sell.to_dict(),
			"is_non_fungible": is_t2,
			"is_phu_bao": is_pb,
			"outbound_ok": bool(vchk.get("ok", false)),
			"outbound_reason": str(vchk.get("reason", "")),
			"outbound_message": str(vchk.get("message", "")),
			"is_natal": bool(vchk.get("is_natal", false)),
			"natal_seasons": int(vchk.get("natal_seasons", 0)),
			"weight_unit": Market.item_weight_unit(gd, it),
			"grade": str(gd_info.grade),
			"detail": str(gd_info.detail),
			"text": text,
			"icon": icon_path,
			"card": ItemCard.build(gd, it, card_ctx),
			"item": it.duplicate(true),
		})
		if is_t2:
			var pq: Dictionary = _MarketPavilion.pawn_quote(gd, db, c, eff_pid, iid)
			var bd_pawn: Breakdown = _pawn_breakdown_from_quote(gd, it, pq)
			pawn_rows.append({
				"id": iid,
				"name": str(it.get("name", "")),
				"kind": kind,
				"rarity": ItemRarity.of(gd, it),
				"tier": _market_item_tier(gd, it),
				"grade_rank": int(it.get("grade", 0)),
				"qty": maxi(1, int(it.get("qty", 1))),
				"will_split": int(it.get("qty", 1)) > 1,
				"v_appraised": int(pq.get("v_appraised", _MarketAppraisal.v_appraised(gd, it))),
				"offer_raw": int(pq.get("offer_raw", 0)),
				"capped_offer": int(pq.get("capped_offer", 0)),
				"is_capped": bool(pq.get("is_capped", false)),
				"shortfall": int(pq.get("shortfall", 0)),
				"ok": bool(pq.get("ok", false)),
				"reason": str(pq.get("reason", "")),
				"message": str(pq.get("message", "")),
				"warnings": Array(pq.get("warnings", [])).duplicate(),
				"is_phu_bao": is_pb,
				"is_forbidden_outside": bool(pq.get("is_forbidden_outside", false)),
				"breakdown": bd_pawn.to_dict(),
				"grade": str(gd_info.grade),
				"detail": str(gd_info.detail),
				"text": text,
				"icon": icon_path,
				"card": ItemCard.build(gd, it, card_ctx),
				"item": it.duplicate(true),
			})

	# 3. Pavilion Showcase rows
	var showcase_rows: Array = []
	for it in _MarketPavilion.showcase_items(db, eff_pid):
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = _QCommon.item_icon(it, icon_cache)
		var card_ctx: Dictionary = _market_card_ctx(gd, db, s.items, c, it, equipped_named_ids, holders, icon_path, art_icon_fn)
		var v_app: int = _MarketAppraisal.v_appraised(gd, it)
		var w_unit: int = Market.item_weight_unit(gd, it)
		var bd_sc: Breakdown = _MarketPavilion.showcase_price_breakdown(gd, it)
		var sc_price: int = int(roundi(bd_sc.total))
		showcase_rows.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", "")),
			"kind": kind,
			"rarity": ItemRarity.of(gd, it),
			"tier": _market_item_tier(gd, it),
			"grade_rank": int(it.get("grade", 0)),
			"qty": maxi(1, int(it.get("qty", 1))),
			"v_appraised": v_app,
			"price": sc_price,
			"breakdown": bd_sc.to_dict(),
			"pavilion_source": str(it.get("pavilion_source", "auto")),
			"pawned_year": int(it.get("pawned_year", -1)),
			"market_bought_note": kind == "cong_phap",
			"weight_unit": w_unit,
			"can_afford": c.linh_thach >= sc_price,
			"fits_cargo": cargo_w + w_unit <= cargo_cap,
			"grade": str(gd_info.grade),
			"detail": str(gd_info.detail),
			"text": text,
			"icon": icon_path,
			"card": ItemCard.build(gd, it, card_ctx),
			"item": it.duplicate(true),
		})

	# 4. Periodic Auctions & Place Claim Box blocks (Phase C2, pure read-only)
	var auc_rows: Array = []
	var s_now: int = s.season_index()
	for raw_a in db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		if str(a.get("place_id", "")) != eff_pid:
			continue
		var ast: String = str(a.get("status", ""))
		if ast != "announced" and ast != "open":
			continue
		var fire_s: int = int(a.get("fire_season", 0))
		auc_rows.append({
			"id": str(a.get("id", "")),
			"place_id": eff_pid,
			"place_name": str(a.get("place_name", eff_pid)),
			"is_great_seat": bool(a.get("is_great_seat", false)),
			"status": ast,
			"announce_season": int(a.get("announce_season", 0)),
			"fire_season": fire_s,
			"seasons_until_fire": maxi(0, fire_s - s_now),
			"lot_count": Array(a.get("lots", [])).size(),
			"can_consign": ast == "announced" and s_now < fire_s and eff_pid == c.location_id and bool(acc.ok),
			"can_attend": ast == "open" and eff_pid == c.location_id and bool(acc.ok),
		})
	auc_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: int = int(a.fire_season)
		var fb: int = int(b.fire_season)
		return fa < fb if fa != fb else str(a.id) < str(b.id)
	)
	var cb_view: Dictionary = claim_box(s, eff_pid)

	var view := {
		"place_id": eff_pid,
		"place_name": str(place.get("name", eff_pid)),
		"place_kind": pkind,
		"has_market": has_mkt,
		"access": acc,
		"is_here": eff_pid == c.location_id,
		"look_only": s.has_pending_event() or s.has_pending_mercy(),
		"max_tier_consumable": max_tier_c,
		"cargo_weight": cargo_w,
		"cargo_capacity": cargo_cap,
		"player_stones": c.linh_thach,
		"on_continent": bool(pstat.on_continent),
		"market_id": str(pstat.market_id),
		"market_sect_id": str(pstat.sect_id),
		"pool_balance": float(pstat.pool_balance),
		"pool_start_of_season": float(pstat.pool_start_of_season),
		"buy": buy_rows,
		"sell": sell_rows,
		"pavilion": {
			"showcase_slot_max": _MarketPavilion.max_showcase_slots_for_kind(gd, pkind),
			"vault_dest_place_id": _MarketPavilion.resolve_vault_destination(gd, db, eff_pid),
			"vault_count": _MarketPavilion.vault_items_fifo(db, eff_pid).size(),
			"pawn_season_cap": int(pstat.pawn_season_cap),
			"pawn_paid_season": int(pstat.pawn_paid_season),
			"pawn_cap_remaining": int(pstat.pawn_cap_remaining),
			"pool_balance": float(pstat.pool_balance),
			"pool_start_of_season": float(pstat.pool_start_of_season),
			"showcase": showcase_rows,
			"pawn_candidates": pawn_rows,
		},
		"auctions": auc_rows,
		"claim_box": cb_view,
	}
	return view.duplicate(true)


## Pure-peek read-only view of one Periodic Auction [param auction_id] (ADR-0006, market.md Rule 10 Ch. 2C).
## Leaves `WorldDB` and `rng` completely untouched; returns a complete deep copy.
static func auction_view(s: Object, auction_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or auction_id == "":
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, auction_id)
	if auc.is_empty():
		return {}
	var pid: String = str(auc.get("place_id", ""))
	var st: String = str(auc.get("status", ""))
	var fire_s: int = int(auc.get("fire_season", 0))
	var s_now: int = s.season_index()
	var acc: Dictionary = s.market.market_access_check(pid, c.sect_id) if s.market != null else {"ok": true}
	var cfg: Dictionary = _MarketAuctions.config(gd)
	var max_consign: int = maxi(1, int(cfg.get("consign_max_lots", 2)))

	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var lot_rows: Array = []
	var player_consigned: int = 0
	for raw_l in Array(auc.get("lots", [])):
		if not (raw_l is Dictionary):
			continue
		var lot: Dictionary = raw_l as Dictionary
		var iid: String = str(lot.get("item_id", ""))
		var it: Dictionary = db.get_record("items", iid)
		var cid: String = str(lot.get("consignor_id", ""))
		var lst: String = str(lot.get("status", "pending"))
		if cid == c.id and lst == "pending":
			player_consigned += 1
		var v_app: int = int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, it) if not it.is_empty() else 0))
		lot_rows.append({
			"lot_id": str(lot.get("lot_id", "")),
			"item_id": iid,
			"name": str(it.get("name", iid)),
			"kind": str(it.get("kind", "")),
			"rarity": ItemRarity.of(gd, it) if not it.is_empty() else 1,
			"tier": _market_item_tier(gd, it) if not it.is_empty() else 0,
			"text": s.items.describe(it) if (s.items != null and not it.is_empty()) else "",
			"icon": _QCommon.item_icon(it, icon_cache) if not it.is_empty() else "",
			"consignor_id": cid,
			"is_player_consignor": cid == c.id,
			"source": str(lot.get("source", "")),
			"v_appraised": v_app,
			"reserve": int(lot.get("reserve", 0)),
			"listing_fee": int(lot.get("listing_fee", 0)),
			"reserved_listing_fee": int(lot.get("reserved_listing_fee", 0)),
			"hammer": int(lot.get("hammer", 0)),
			"winner_id": str(lot.get("winner_id", "")),
			"status": lst,
			"delivery": str(lot.get("delivery", "")),
		})

	var ls_v: Variant = auc.get("live_state", {})
	var ls_copy: Dictionary = (ls_v as Dictionary).duplicate(true) if ls_v is Dictionary else {}
	var view := {
		"id": auction_id,
		"place_id": pid,
		"place_name": str(auc.get("place_name", pid)),
		"place_kind": str(auc.get("place_kind", "")),
		"is_great_seat": bool(auc.get("is_great_seat", false)),
		"status": st,
		"announce_season": int(auc.get("announce_season", 0)),
		"fire_season": fire_s,
		"seasons_until_fire": maxi(0, fire_s - s_now),
		"is_here": pid == c.location_id,
		"look_only": s.has_pending_event() or s.has_pending_mercy(),
		"access": acc,
		"player_stones": c.linh_thach,
		"consign_count": player_consigned,
		"consign_max_lots": max_consign,
		"can_consign": st == "announced" and s_now < fire_s and pid == c.location_id and bool(acc.get("ok", false)) and player_consigned < max_consign,
		"can_attend": st == "open" and pid == c.location_id and bool(acc.get("ok", false)),
		"lots": lot_rows,
		"live_state": ls_copy,
		"resolved_lots": Array(auc.get("resolved_lots", [])).duplicate(true),
	}
	return view.duplicate(true)


## Pure-peek read-only view of the player's non-decaying Place Claim Box at [param place_id]
## (`"claim:<place_id>:<player_id>"`; ADR-0006, market.md Rule 10 Ch. 2C, AC-MK-13e).
static func claim_box(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var place: Dictionary = db.get_record("places", eff_pid)
	var raw_items: Array = _MarketAuctions.claim_box_items(db, eff_pid, c.id)
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var rows: Array = []
	var total_wt: int = 0
	for it in raw_items:
		var w_u: int = Market.item_weight_unit(gd, it)
		var q: int = maxi(1, int(it.get("qty", 1)))
		total_wt += w_u * q
		rows.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", it.get("id", ""))),
			"kind": str(it.get("kind", "")),
			"rarity": ItemRarity.of(gd, it),
			"tier": _market_item_tier(gd, it),
			"qty": q,
			"weight_unit": w_u,
			"text": s.items.describe(it) if s.items != null else "",
			"icon": _QCommon.item_icon(it, icon_cache),
			"item": it.duplicate(true),
		})
	return {
		"place_id": eff_pid,
		"place_name": str(place.get("name", eff_pid)),
		"is_here": eff_pid == c.location_id,
		"look_only": s.has_pending_event() or s.has_pending_mercy(),
		"count": rows.size(),
		"total_weight": total_wt,
		"cargo_weight": Market.cargo_weight(gd, db, c.id),
		"cargo_capacity": Market.cargo_capacity(gd, db, c.id),
		"items": rows,
	}.duplicate(true)


## Pure-peek read-only Tier-2 Direct NPC Barter view for [param npc_id] (ADR-0006, market.md
## Rule 10 Ch. 2B, AC-MK-13b). Lists the NPC's unequipped Tier-2 surplus (strictly omitting
## equipped gear per `#30` Rule 9) and the player's Tier-2 inventory with outbound/provenance metadata.
## Leaves `s.to_dict()` and `s.rng` bit-identical; returns a complete deep copy (`duplicate(true)`).
static func barter_view(s: Object, npc_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or npc_id == "":
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var npc: Dictionary = db.peek_record("people", npc_id)
	if npc.is_empty():
		return {"ok": false, "reason": "not_found", "npc_id": npc_id}

	var offer: Dictionary = _MarketBarter.npc_barter_items(gd, db, npc)
	var held_traits: Array = NpcTraits.held(npc)
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var auc_lock_s: int = int(app_cfg.get("auction_resale_lock_seasons", 4))
	var s_abs: int = s.season_index()
	var mkt: Market = s.market if s.market != null else Market.new(gd, db, s.items if s.items != null else ItemFactory.new(gd))

	var player_rows: Array = []
	for it in db.items_of(c.id):
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		if not _MarketAppraisal.is_non_fungible(gd, it):
			continue
		var iid: String = str(it.get("id", ""))
		var vchk: Dictionary = mkt.validate_outbound_item(c, c.location_id, iid, false)
		var is_forb_here: bool = mkt.is_forbidden_manual_here(it, c.location_id)
		var is_forb_out: bool = str(it.get("sect_owner_id", "")) != "" and not is_forb_here
		var out_ok: bool = bool(vchk.get("ok", false)) and not Market.is_npc_trade_banned(it) and not is_forb_here
		var out_reason: String = str(vchk.get("reason", ""))
		if out_reason == "" and Market.is_npc_trade_banned(it):
			out_reason = "npc_trade_banned"
		elif out_reason == "" and is_forb_here:
			out_reason = "forbidden_sect_manual"
		var lock_rem: int = 0
		if it.has("auction_bought_s"):
			lock_rem = maxi(0, auc_lock_s - (s_abs - int(it.get("auction_bought_s", 0))))
		player_rows.append({
			"id": iid,
			"name": str(it.get("name", iid)),
			"kind": str(it.get("kind", "")),
			"rarity": ItemRarity.of(gd, it),
			"tier": _market_item_tier(gd, it),
			"grade_rank": int(it.get("grade", 0)),
			"qty": maxi(1, int(it.get("qty", 1))),
			"will_split": int(it.get("qty", 1)) > 1,
			"v_appraised": _MarketAppraisal.v_appraised(gd, it),
			"outbound_ok": out_ok,
			"outbound_reason": out_reason,
			"outbound_message": str(vchk.get("message", "")),
			"is_natal": bool(vchk.get("is_natal", false)),
			"natal_seasons": int(vchk.get("natal_seasons", 0)),
			"is_forbidden_outside": is_forb_out,
			"is_max_uses_pill": _MarketAppraisal.is_permanent_max_uses_pill(gd, it),
			"shelf_origin": bool(it.get("shelf_origin", false)),
			"market_bought": bool(it.get("market_bought", false)),
			"auction_lock_remaining": lock_rem,
			"weight_unit": Market.item_weight_unit(gd, it),
			"item": it.duplicate(true),
		})

	var view := {
		"ok": true,
		"npc_id": npc_id,
		"npc_name": str(npc.get("name", npc_id)),
		"npc_alive": bool(npc.get("alive", false)),
		"is_here": str(npc.get("location_id", "")) == c.location_id,
		"attitude": int(offer.get("attitude", 0)),
		"band": str(offer.get("band", "neutral")),
		"can_barter_non_unique": bool(offer.get("can_barter_non_unique", false)),
		"can_barter_unique": bool(offer.get("can_barter_unique", false)),
		"cash_max": int(offer.get("cash_max", 0)),
		"is_collector": held_traits.has("collector"),
		"is_refiner": held_traits.has("refiner"),
		"npc_build_sig": _MarketEval.npc_build_sig(gd, db, npc),
		"look_only": s.has_pending_event() or s.has_pending_mercy(),
		"player_stones": c.linh_thach,
		"cargo_weight": Market.cargo_weight(gd, db, c.id),
		"cargo_capacity": Market.cargo_capacity(gd, db, c.id),
		"rule9_equipped_excluded": true,
		"npc_items": Array(offer.get("offered", [])),
		"npc_locked": Array(offer.get("locked", [])),
		"player_items": player_rows,
	}
	return view.duplicate(true)


## Pure-peek off-thread-safe Tier-2 Direct NPC Barter appraisal (`ADR-0006`, `AC-MK-13a`).
## Evaluates [param player_ids] and [param npc_ids] via `MarketEval` (running Stage-2A mirror duels
## on immutable clones or Stage-2B domain dispatch) with structured `Breakdown.to_dict()` payloads.
## Memoizes strictly inside non-serialized `s._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`
## (never in a `static var`, never serialized in `s.to_dict()`), leaving `s.to_dict()` and `s.rng`
## bit-identical before and after every call. Safe to run off the main thread via `BackgroundCall`
## under `ADR-0006`'s one-job guard.
static func appraise_barter(
	s: Object,
	npc_id: String,
	player_ids: Array,
	npc_ids: Array
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "valid": false, "reason": "invalid_session", "from_cache": false}
	var npc: Dictionary = s.db.peek_record("people", npc_id)
	var build_sig: String = _MarketEval.npc_build_sig(s.gd, s.db, npc)

	# Ensure ephemeral per-session cache bucket exists and invalidates cleanly on state_revision change.
	var cache_v: Variant = s._read_cache.get("barter_eval", null)
	var cache: Dictionary
	if cache_v is Dictionary and int((cache_v as Dictionary).get("rev", -1)) == s.state_revision:
		cache = cache_v as Dictionary
	else:
		cache = {"rev": s.state_revision, "items": {}, "proposals": {}}
		s.cache_put("barter_eval", cache)

	var p_key_arr: Array[String] = []
	for pid in player_ids:
		p_key_arr.append(str(pid))
	p_key_arr.sort()
	var n_key_arr: Array[String] = []
	for nid in npc_ids:
		n_key_arr.append(str(nid))
	n_key_arr.sort()
	var prop_key: String = "%d|%s|%s|%s|%s" % [
		s.state_revision,
		npc_id,
		build_sig,
		",".join(p_key_arr),
		",".join(n_key_arr),
	]
	var proposals: Dictionary = cache["proposals"] as Dictionary
	if proposals.has(prop_key):
		var hit: Dictionary = (proposals[prop_key] as Dictionary).duplicate(true)
		hit["from_cache"] = true
		hit["cache_hits"] = maxi(1, int(hit.get("cache_hits", 0)))
		hit["mirror_fights_run"] = 0
		return hit

	var item_cache: Dictionary = cache["items"] as Dictionary
	var item_prefix: String = "%d|%s|%s" % [s.state_revision, npc_id, build_sig]
	var res: Dictionary = _MarketBarter.appraise_barter(
		s.gd,
		s.db,
		s.player,
		npc_id,
		player_ids,
		npc_ids,
		s.season_index(),
		s.seed_value,
		s.builds,
		item_cache,
		item_prefix
	)
	res["from_cache"] = false
	proposals[prop_key] = res.duplicate(true)
	return res.duplicate(true)


static func _pawn_breakdown_from_quote(gd: GameData, item: Dictionary, q: Dictionary) -> Breakdown:
	if bool(item.get("is_phu_bao", false)):
		var b_pb := Breakdown.new("Phù Bảo collector offer")
		var v_pb: int = int(q.get("v_appraised", 0))
		if v_pb <= 0:
			b_pb.base("Unavailable", 0.0)
			return b_pb
		var ratio: float = float(gd.file(WorldEconomy.FILE).get("shop", {}).get("phu_bao_collector_ratio", 0.6))
		b_pb.base("Charge-prorated value", float(v_pb))
		b_pb.mul("Collector ratio", ratio)
		var sl: float = float(q.get("slip_eff", 1.0))
		if sl < 1.0 - 1e-9:
			b_pb.mul("Tier-4 talisman slippage (read-only)", sl)
		var raw_pb: int = int(q.get("offer_raw", 0))
		if absf(float(raw_pb) - b_pb.total) > 1e-9:
			b_pb.add("Rounding (floor)", float(raw_pb) - b_pb.total)
		if bool(q.get("is_capped", false)):
			b_pb.clamp_to(-INF, float(int(q.get("capped_offer", 0))), "Pool liquidity cap", "ceil")
		return b_pb
	var b := Breakdown.new("Pavilion Pawn offer")
	var v_app: int = int(q.get("v_appraised", 0))
	if v_app <= 0:
		b.base("Unavailable", 0.0)
		return b
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var rate: float = float(app_cfg.get("pawn_rate", 0.55))
	b.base("Appraised value (V_appraised)", float(v_app))
	b.mul("Pavilion Pawn rate", rate)
	if bool(q.get("is_forbidden_outside", false)):
		if not bool(item.get("shelf_origin", false)) and not bool(item.get("market_bought", false)):
			b.mul("Outside-territory black-market bonus", float(app_cfg.get("pawn_forbidden_mult", 1.5)))
	var offer_raw: int = int(q.get("offer_raw", 0))
	if absf(float(offer_raw) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(offer_raw) - b.total)
	if bool(q.get("is_capped", false)):
		var cap_to: int = int(q.get("capped_offer", 0))
		b.clamp_to(-INF, float(cap_to), "Seasonal Pawn / pool liquidity cap", "ceil")
	return b


static func _market_card_ctx(
	gd: GameData,
	db: WorldDB,
	items: ItemFactory,
	c: Character,
	it: Dictionary,
	equipped_named_ids: Array,
	holders: Dictionary,
	icon_path: String,
	art_icon_fn: Variant = null
) -> Dictionary:
	var card_ctx: Dictionary = {
		"linh_can": c.linh_can,
		"equipped_named_ids": equipped_named_ids,
		"value": items.value_of(it),
		"icon": icon_path,
		"art_icon_fn": art_icon_fn if art_icon_fn is Callable else Callable(_QCommon, "art_icon"),
	}
	if str(it.get("kind", "")) == "artifact":
		for slot in EquipSlots.base_slot_names(gd):
			var sl_s: String = str(slot)
			if EquipSlots.fits(gd, it, sl_s) and holders.has(sl_s) and not Array(holders[sl_s]).is_empty():
				card_ctx["compare_against"] = db.get_record("items", str(holders[sl_s][0]))
				card_ctx["compare_slot"] = sl_s
				break
	return card_ctx


static func _market_item_tier(gd: GameData, it: Dictionary) -> int:
	var kind: String = str(it.get("kind", ""))
	if it.has("tier"):
		return int(it.get("tier", 0))
	if kind == "pill":
		var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
		var rec: Dictionary = gd.recipe(str(it.get("template", "")))
		if not rec.is_empty():
			if rec.has("tier"):
				return clampi(int(rec.get("tier", 0)), 0, max_r)
			return clampi(CraftEconomy.tier_of(gd, float(rec.get("price", 1))) - 1, 0, max_r)
	if kind == "talisman_pattern":
		return int(it.get("tier_hint", 0))
	if kind == "beast_egg":
		return int(it.get("realm_index", 0))
	return 0



static func _market_item_grade_detail(gd: GameData, items: ItemFactory, it: Dictionary, text: String, rarity_words: Dictionary = {}) -> Dictionary:
	var kind: String = str(it.get("kind", ""))
	var rarity: int = ItemRarity.of(gd, it)
	var rwords: Dictionary = rarity_words if not rarity_words.is_empty() else _RARITY_WORDS
	var rword: String = str(rwords.get(str(rarity), str(rarity)))
	match kind:
		"artifact":
			var elem: String = str(it.get("element", ""))
			var g: String = "%s %s%s" % [
				str(gd.artifact_grade(int(it.get("grade", 0))).get("name", "")),
				str(gd.artifact_tier(int(it.get("tier", 0))).get("name", "")),
				(", " + gd.element_name(elem)) if elem != "" else "",
			]
			var rb: int = text.find("]")
			var d: String = text.substr(rb + 1).strip_edges() if rb >= 0 else ("ATK %.0f DEF %.0f" % [float(it.get("attack", 0.0)), float(it.get("defense", 0.0))])
			return {"grade": g.strip_edges(), "detail": d}
		"cong_phap":
			var g: String = "%s %s" % [str(it.get("tier_name", "")), str(it.get("tech_kind", ""))]
			var rb: int = text.find("]")
			var d: String = text.substr(rb + 1).strip_edges() if rb >= 0 else ("%d layers" % int(it.get("layers", 0)))
			return {"grade": g.strip_edges(), "detail": d}
		"diagram_manual":
			var drec: Dictionary = Diagrams.record_of(gd, str(it.get("diagram_id", "")))
			return {"grade": "Grade %d" % int(drec.get("grade", it.get("grade", 0))), "detail": str(drec.get("idea", ""))}
		"pill":
			var rec: Dictionary = gd.recipe(str(it.get("template", "")))
			return {"grade": "phẩm %d" % int(it.get("quality", 0)), "detail": str(rec.get("desc", ""))}
		"herb":
			return {
				"grade": gd.element_name(str(it.get("element", ""))),
				"detail": "%.1f năm, E %.2f" % [float(it.get("age", 0.0)), items.herb_equivalents(it)],
			}
		"treasure":
			return {"grade": rword, "detail": str(gd.treasure(str(it.get("template", ""))).get("desc", ""))}
		"talisman":
			return {"grade": rword, "detail": str(Talismans.def_of(gd, str(it.get("template", ""))).get("desc", ""))}
		"material":
			var elem: String = str(it.get("element", ""))
			return {"grade": gd.element_name(elem) if elem != "" else rword, "detail": "x%d" % int(it.get("qty", 1))}
	return {"grade": rword, "detail": text}
