extends RefCounted
## Read-only Market, Auction, Claim Box, and Barter projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _RARITY_WORDS := {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}


static func _equip_ctx(s: Object) -> Dictionary:
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(s.player, gd, s.db, sh)
	var holders: Dictionary = {}
	for slot in EquipSlots.base_slot_names(gd):
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	return {
		"sh": sh,
		"equipped_named_ids": _QCommon.equipped_named_ids(s.db, placed),
		"holders": holders,
		"icon_cache": icon_cache,
		"owned_counts": _owned_counts(s.db, s.player),
		"art_icon_fn": func(aid: String) -> String: return _QCommon.art_icon(aid, icon_cache),
	}


## Canonical signature used to aggregate player-owned bag quantities across market and auction rows.
static func _item_ownership_key(it: Dictionary) -> String:
	var kind: String = str(it.get("kind", ""))
	match kind:
		"pill", "herb", "material", "treasure":
			var tpl: String = str(it.get("template", ""))
			return ("%s:%s" % [kind, tpl]) if tpl != "" else ""
		"talisman":
			if bool(it.get("is_phu_bao", false)):
				var pb_id: String = str(it.get("template", it.get("art_id", "")))
				return ("phu_bao:%s" % pb_id) if pb_id != "" else ""
			var tal_id: String = str(it.get("template", ""))
			return ("talisman:%s" % tal_id) if tal_id != "" else ""
		"talisman_pattern":
			var pat_id: String = str(it.get("template_id", it.get("template", "")))
			return ("talisman_pattern:%s" % pat_id) if pat_id != "" else ""
		"cong_phap":
			var tid: String = str(it.get("tech_id", it.get("template", "")))
			return ("cong_phap:%s" % tid) if tid != "" else ""
		"diagram_manual", "diagram":
			var did: String = str(it.get("diagram_id", it.get("template", "")))
			return ("diagram_manual:%s" % did) if did != "" else ""
		"artifact_blueprint", "blueprint":
			var bp_id: String = str(it.get("template", ""))
			return ("artifact_blueprint:%s" % bp_id) if bp_id != "" else ""
		"recipe", "recipe_manual", "alchemy_recipe":
			var rid: String = str(it.get("recipe_id", it.get("template", "")))
			return ("recipe:%s" % rid) if rid != "" else ""
		"artifact":
			var named_id: String = str(it.get("named", ""))
			return ("artifact_named:%s" % named_id) if named_id != "" else ""
		"storage":
			var st_id: String = str(it.get("template", it.get("name", "")))
			return ("storage:%s" % st_id) if st_id != "" else ""
		"beast_egg":
			var sp_id: String = str(it.get("species", it.get("family_id", "")))
			return ("beast_egg:%s" % sp_id) if sp_id != "" else ""
		"insect_brood":
			var ins_id: String = str(it.get("species_id", ""))
			return ("insect_brood:%s" % ins_id) if ins_id != "" else ""
		_:
			var fallback_tpl: String = str(it.get("template", ""))
			return ("%s:%s" % [kind, fallback_tpl]) if (kind != "" and fallback_tpl != "") else ""


static func _owned_counts(db: WorldDB, c: Character) -> Dictionary:
	var counts: Dictionary = {}
	if db == null or c == null or c.id == "":
		return counts
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var inv_it: Dictionary = raw_it as Dictionary
		if inv_it.has("destroyed_year") and inv_it.get("destroyed_year", null) != null:
			continue
		var sig: String = _item_ownership_key(inv_it)
		if sig != "":
			counts[sig] = int(counts.get(sig, 0)) + maxi(1, int(inv_it.get("qty", 1)))
	return counts


static func _owned_qty_for(owned_counts: Dictionary, it: Dictionary) -> int:
	if owned_counts.is_empty() or it.is_empty():
		return 0
	var sig: String = _item_ownership_key(it)
	return int(owned_counts.get(sig, 0)) if sig != "" else 0


## True when [param c] already knows the technique, diagram, blueprint, talisman pattern, or recipe taught by [param it].
static func _is_item_already_learned(c: Character, it: Dictionary) -> bool:
	if c == null or it.is_empty():
		return false
	match str(it.get("kind", "")):
		"cong_phap":
			var tid: String = str(it.get("tech_id", ""))
			return tid != "" and c.techniques.has(tid)
		"diagram_manual", "diagram":
			var did: String = str(it.get("diagram_id", ""))
			if did == "":
				return false
			for k in c.known_diagrams:
				if k is Dictionary and str((k as Dictionary).get("id", "")) == did:
					return true
			return false
		"artifact_blueprint", "blueprint":
			var bp_id: String = str(it.get("template", ""))
			return bp_id != "" and c.has_blueprint(bp_id)
		"talisman_pattern":
			var pat_id: String = str(it.get("template_id", it.get("template", "")))
			return pat_id != "" and c.has_talisman_pattern(pat_id)
		"recipe", "recipe_manual", "alchemy_recipe":
			var rid: String = str(it.get("recipe_id", it.get("template", "")))
			if rid == "":
				return false
			var kr: Variant = c.get("known_recipes")
			if kr is Array:
				return (kr as Array).has(rid)
			if kr is Dictionary:
				return (kr as Dictionary).has(rid)
			return false
	return false


static func _is_breakthrough_pill(gd: GameData, it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "pill":
		return false
	if bool(it.get("is_breakthrough", false)):
		return true
	if str(Dictionary(it.get("effect", {})).get("type", "")) == "breakthrough":
		return true
	var tpl: String = str(it.get("template", ""))
	if tpl != "" and gd != null:
		var rec: Dictionary = gd.recipe(tpl)
		if not rec.is_empty():
			if str(Dictionary(rec.get("effect", {})).get("type", "")) == "breakthrough":
				return true
			if Alchemy.is_breakthrough(rec):
				return true
	return false


static func _collect_needed_herbs(s: Object, gd: GameData, c: Character) -> Dictionary:
	var pp_set: Dictionary = {}
	var rec_set: Dictionary = {}
	if gd != null and c != null:
		# Active Plant Plan herbs (pure read-only; zero DB/RNG mutations).
		if s != null and s.get("field") != null and s.get("alchemy") != null:
			var pp: Dictionary = _PlantPlan.plant_plan(s)
			for raw_step in Array(pp.get("recommended_steps", [])):
				if raw_step is Dictionary:
					var sd: Dictionary = raw_step as Dictionary
					for k in ["herb_id", "target_id"]:
						var hv: String = str(sd.get(k, ""))
						if hv != "":
							pp_set[hv] = true
			for raw_bs in Array(pp.get("blocked_seed_steps", [])):
				if raw_bs is Dictionary:
					var bh: String = str((raw_bs as Dictionary).get("herb_id", ""))
					if bh != "":
						pp_set[bh] = true
			for raw_plot_sched in Array(pp.get("schedule", [])):
				for raw_task in Array(raw_plot_sched):
					if raw_task is Dictionary:
						var td: Dictionary = raw_task as Dictionary
						for k in ["herb", "item_id"]:
							var tv: String = str(td.get(k, ""))
							if tv != "":
								pp_set[tv] = true
			for raw_uh in Array(pp.get("unplantable_herbs", [])):
				var uhs: String = str(raw_uh)
				if uhs != "":
					pp_set[uhs] = true
			var plan_rid: String = str(pp.get("recipe_id", ""))
			if plan_rid != "":
				var plan_rec: Dictionary = gd.recipe(plan_rid)
				for ing in Array(plan_rec.get("ingredients", [])):
					if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
						var mh: String = str((ing as Dictionary).get("herb", ""))
						if mh != "":
							pp_set[mh] = true
				var ing_plan: Dictionary = s.alchemy.find_ingredients(c, plan_rec)
				for raw_pid in Array(ing_plan.get("items", [])):
					var pid_s: String = str(raw_pid)
					if pid_s != "":
						pp_set[pid_s] = true
		# Next-realm & breakthrough recipe main herbs.
		if c.realm_index < gd.realms().size() - 1:
			var next_req: Dictionary = Dictionary(gd.realm(c.realm_index + 1).get("entry_requirement", {}))
			var next_tag: String = str(next_req.get("item_tag", ""))
			if next_tag != "":
				var next_rec: Dictionary = _PlantPlan.recipe_for_tag(gd, next_tag)
				for ing in Array(next_rec.get("ingredients", [])):
					if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
						var mh: String = str((ing as Dictionary).get("herb", ""))
						if mh != "":
							rec_set[mh] = true
		for raw_r in gd.recipes():
			if not (raw_r is Dictionary):
				continue
			var r: Dictionary = raw_r as Dictionary
			if not Alchemy.is_breakthrough(r):
				continue
			for ing in Array(r.get("ingredients", [])):
				if ing is Dictionary and Alchemy.is_herb_entry(ing as Dictionary):
					var mh: String = str((ing as Dictionary).get("herb", ""))
					if mh != "":
						rec_set[mh] = true
	var union_set: Dictionary = {}
	var pp_herbs: Array[String] = []
	for k in pp_set.keys():
		var ks: String = str(k)
		pp_herbs.append(ks)
		union_set[ks] = true
	pp_herbs.sort()
	var rec_herbs: Array[String] = []
	for k in rec_set.keys():
		var ks: String = str(k)
		rec_herbs.append(ks)
		union_set[ks] = true
	rec_herbs.sort()
	var needed_herbs: Array[String] = []
	for k in union_set.keys():
		needed_herbs.append(str(k))
	needed_herbs.sort()
	return {
		"plant_plan_herbs": pp_herbs,
		"recipe_herbs": rec_herbs,
		"needed_herbs": needed_herbs,
		"needed_set": union_set,
	}


static func _base_item_row(s: Object, it: Dictionary, ectx: Dictionary, include_meta: bool = true) -> Dictionary:
	var gd: GameData = s.gd
	var text: String = s.items.describe(it)
	var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
	var icon_path: String = _QCommon.item_icon(it, ectx.icon_cache)
	var owned_qty: int = _owned_qty_for(ectx.get("owned_counts", {}) as Dictionary, it)
	var already_learned: bool = _is_item_already_learned(s.player, it)
	var card_ctx: Dictionary = _market_card_ctx(
		gd, s.db, s.items, s.player, it, ectx.equipped_named_ids, ectx.holders, icon_path, ectx.art_icon_fn
	)
	card_ctx["known"] = already_learned
	var row := {
		"id": str(it.get("id", "")),
		"name": str(it.get("name", "")),
		"kind": str(it.get("kind", "")),
		"rarity": ItemRarity.of(gd, it),
		"qty": maxi(1, int(it.get("qty", 1))) if include_meta else int(it.get("qty", 1)),
		"owned_qty": owned_qty,
		"already_learned": already_learned,
		"grade": str(gd_info.grade),
		"detail": str(gd_info.detail),
		"text": text,
		"icon": icon_path,
		"card": ItemCard.build(gd, it, card_ctx),
	}
	if include_meta:
		row["tier"] = _market_item_tier(gd, it)
		row["grade_rank"] = int(it.get("grade", 0))
		row["item"] = it.duplicate(true)
	return row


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
	var ectx: Dictionary = _equip_ctx(s)
	var out: Array = []
	for it in s.market.stock(place_id):
		var row: Dictionary = _base_item_row(s, it, ectx, false)
		row["price"] = s.market.buy_price(s.player, ectx.sh, it, place_id)
		out.append(row)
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
	var ectx: Dictionary = _equip_ctx(s)
	var sh: StatSheet = ectx.sh

	var m_cfg: Dictionary = gd.session().market
	var profiles: Dictionary = (
		m_cfg.get("by_place_kind", {}) as Dictionary if m_cfg.get("by_place_kind", null) is Dictionary else {}
	)
	var prof: Dictionary = profiles.get(pkind, profiles.get("town", {})) as Dictionary if has_mkt else {}
	var cargo_w: int = Market.cargo_weight(gd, db, c.id)
	var cargo_cap: int = Market.cargo_capacity(gd, db, c.id)
	var pstat: Dictionary = _MarketPavilion.pawn_pool_status(gd, db, eff_pid)

	# 1. Tier-1 Buy shelf rows
	var buy_rows: Array = []
	for it in s.market.stock(eff_pid):
		var row: Dictionary = _base_item_row(s, it, ectx)
		var ic: Dictionary = s.market.item_class(it)
		var bd_buy: Breakdown = s.market.buy_price_breakdown(c, sh, it, eff_pid)
		(
			row
			. merge(
				{
					"price": int(roundi(bd_buy.total)),
					"breakdown": bd_buy.to_dict(),
					"is_raw": bool(ic.get("raw", false)),
					"shelf_protected": bool(it.get("shelf_protected", false)),
					"origin_market": str(it.get("origin_market", "")),
					"weight_unit": Market.item_weight_unit(gd, it),
				},
				true
			)
		)
		buy_rows.append(row)

	# 2. Tier-1 Sell & Tier-2 Pawn candidate rows from player's owned items
	var needed_info: Dictionary = _collect_needed_herbs(s, gd, c)
	var needed_set: Dictionary = Dictionary(needed_info.get("needed_set", {}))
	var armed_belt_ids: Dictionary = {}
	var fp_t: Variant = s.get("_fight_prep_talismans")
	if fp_t is Dictionary:
		var fp_dict: Dictionary = fp_t as Dictionary
		var bp_single: Variant = fp_dict.get("combat_belt_pill", null)
		if bp_single is Dictionary:
			var bp_iid: String = str((bp_single as Dictionary).get("item_id", ""))
			if bp_iid != "":
				armed_belt_ids[bp_iid] = true
		var bp_multi: Variant = fp_dict.get("combat_belt_pills", null)
		if bp_multi is Array:
			for raw_bp in bp_multi as Array:
				if raw_bp is Dictionary:
					var bp_id: String = str((raw_bp as Dictionary).get("item_id", ""))
					if bp_id != "":
						armed_belt_ids[bp_id] = true
				elif raw_bp is String and str(raw_bp) != "":
					armed_belt_ids[str(raw_bp)] = true
	var sell_rows: Array = []
	var pawn_rows: Array = []
	for it in db.items_of(c.id):
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		var iid: String = str(it.get("id", ""))
		var base_row: Dictionary = _base_item_row(s, it, ectx)
		var is_t2: bool = _MarketAppraisal.is_non_fungible(gd, it)
		var is_pb: bool = bool(it.get("is_phu_bao", false))
		var is_bt: bool = _is_breakthrough_pill(gd, it)
		var is_armed_belt: bool = armed_belt_ids.has(iid)
		var tpl_s: String = str(it.get("template", ""))
		var is_rec_needed: bool = (
			str(it.get("kind", "")) == "herb"
			and (needed_set.has(iid) or (tpl_s != "" and needed_set.has(tpl_s)))
		)
		var vchk: Dictionary = s.market.validate_outbound_item(c, eff_pid, iid, true)
		var bd_sell: Breakdown = s.market.sell_price_breakdown(c, sh, it, eff_pid)
		var srow: Dictionary = base_row.duplicate(false)
		(
			srow
			. merge(
				{
					"price": int(roundi(bd_sell.total)),
					"breakdown": bd_sell.to_dict(),
					"is_non_fungible": is_t2,
					"is_phu_bao": is_pb,
					"is_breakthrough": is_bt,
					"armed_combat_belt": is_armed_belt,
					"reserved": bool(it.get("reserved", false)) or is_armed_belt,
					"recipe_needed": is_rec_needed,
					"outbound_ok": bool(vchk.get("ok", false)),
					"outbound_reason": str(vchk.get("reason", "")),
					"outbound_message": str(vchk.get("message", "")),
					"is_natal": bool(vchk.get("is_natal", false)),
					"natal_seasons": int(vchk.get("natal_seasons", 0)),
					"weight_unit": Market.item_weight_unit(gd, it),
				},
				true
			)
		)
		sell_rows.append(srow)
		if is_t2:
			var pq: Dictionary = _MarketPavilion.pawn_quote(gd, db, c, eff_pid, iid)
			var prow: Dictionary = base_row.duplicate(false)
			(
				prow
				. merge(
					{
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
						"breakdown": _pawn_breakdown_from_quote(gd, it, pq).to_dict(),
					},
					true
				)
			)
			pawn_rows.append(prow)

	# 3. Pavilion Showcase rows
	var showcase_rows: Array = []
	for it in _MarketPavilion.showcase_items(db, eff_pid):
		var row: Dictionary = _base_item_row(s, it, ectx)
		var w_unit: int = Market.item_weight_unit(gd, it)
		var bd_sc: Breakdown = _MarketPavilion.showcase_price_breakdown(gd, it)
		var sc_price: int = int(roundi(bd_sc.total))
		(
			row
			. merge(
				{
					"v_appraised": _MarketAppraisal.v_appraised(gd, it),
					"price": sc_price,
					"breakdown": bd_sc.to_dict(),
					"pavilion_source": str(it.get("pavilion_source", "auto")),
					"pawned_year": int(it.get("pawned_year", -1)),
					"market_bought_note": str(it.get("kind", "")) == "cong_phap",
					"weight_unit": w_unit,
					"can_afford": c.linh_thach >= sc_price,
					"fits_cargo": cargo_w + w_unit <= cargo_cap,
				},
				true
			)
		)
		showcase_rows.append(row)

	# 4. Periodic Auctions & Place Claim Box blocks (Phase C2, pure read-only)
	var auc_rows: Array = []
	var s_now: int = s.season_index()
	for raw_a in db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var ast: String = str(a.get("status", ""))
		if str(a.get("place_id", "")) != eff_pid or (ast != "announced" and ast != "open"):
			continue
		var fire_s: int = int(a.get("fire_season", 0))
		(
			auc_rows
			. append(
				{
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
				}
			)
		)
	auc_rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (
				int(a.fire_season) < int(b.fire_season)
				if int(a.fire_season) != int(b.fire_season)
				else str(a.id) < str(b.id)
			)
	)

	var p_cid: int = int(place.get("continent_id", -1))
	var provider: Object = active_l10n_provider(null)
	var bm: Dictionary = black_market_by_continent_id(gd, p_cid, provider)
	var feats: Array = continent_features_for_place(gd, db, place, provider)

	return (
		{
			"place_id": eff_pid,
			"place_name": str(place.get("name", eff_pid)),
			"place_kind": pkind,
			"has_market": has_mkt,
			"access": acc,
			"is_here": eff_pid == c.location_id,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"max_tier_consumable": int(prof.get("max_tier_consumable", 0)) if has_mkt else 0,
			"cargo_weight": cargo_w,
			"cargo_capacity": cargo_cap,
			"player_stones": c.linh_thach,
			"on_continent": bool(pstat.on_continent),
			"market_id": str(pstat.market_id),
			"market_sect_id": str(pstat.sect_id),
			"pool_balance": float(pstat.pool_balance),
			"pool_start_of_season": float(pstat.pool_start_of_season),
			"black_market": bm,
			"black_market_id": str(bm.get("id", "")),
			"black_market_name": str(bm.get("name", "")),
			"black_market_lore": str(bm.get("lore", "")),
			"black_market_opening": str(bm.get("opening_condition", "")),
			"features": feats,
			"buy": buy_rows,
			"sell": sell_rows,
			"plant_plan_herbs": needed_info.get("plant_plan_herbs", []),
			"recipe_herbs": needed_info.get("recipe_herbs", []),
			"needed_herbs": needed_info.get("needed_herbs", []),
			"pavilion":
			{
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
			"claim_box": claim_box(s, eff_pid),
		}
		. duplicate(true)
	)


## Returns the active [Loc]-compatible localization provider registered via weak reference on [Engine],
## or [param loc] when explicitly injected.
static func active_l10n_provider(loc: Variant = null) -> Object:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		return loc as Object
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"resolve_data"):
			return inst as Object
	return null


static func _resolve_optional_l10n(provider: Object, domain: String, rec_id: String, field: String) -> String:
	if provider == null or rec_id == "" or not provider.has_method(&"resolve_optional_data"):
		return ""
	return str(provider.call(&"resolve_optional_data", domain, rec_id, field)).strip_edges()


## Single shared Black Market (`economy.json["black_markets"]["hubs"]`) index keyed by `continent_id`,
## localized through Tier-2 `l10n/{en,vi}/economy.json` (`black_market.<id>`) via [method Loc.resolve_optional_data].
static func black_markets_index(gd: GameData, provider: Object = null) -> Dictionary:
	var out := {}
	if gd == null:
		return out
	var econ: Dictionary = gd.file("economy")
	var bm_v: Variant = econ.get("black_markets", null)
	if not (bm_v is Dictionary):
		return out
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	for raw_h in Array((bm_v as Dictionary).get("hubs", [])):
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var pid: int = int(h.get("place_id", -1))
		if pid < 0:
			continue
		var hid: String = str(h.get("id", "")).strip_edges()
		var rec_key: String = ("black_market." + hid) if hid != "" else ""
		var name_vi: String = str(h.get("name_vi", "")).strip_edges()
		var name_en: String = str(h.get("name_en", "")).strip_edges()
		var lore_vi: String = str(h.get("lore_vi", "")).strip_edges()
		var lore_en: String = str(h.get("lore_en", "")).strip_edges()
		var cond_vi: String = str(h.get("opening_condition_vi", "")).strip_edges()
		var cond_en: String = str(h.get("opening_condition_en", "")).strip_edges()
		var default_name: String = (
			"%s (%s)" % [name_en, name_vi]
			if (name_en != "" and name_vi != "")
			else (name_en if name_en != "" else name_vi)
		)
		var ov_name: String = _resolve_optional_l10n(prov, "economy", rec_key, "name")
		var ov_lore: String = _resolve_optional_l10n(prov, "economy", rec_key, "lore")
		var ov_open: String = _resolve_optional_l10n(prov, "economy", rec_key, "opening")
		out[pid] = {
			"id": hid,
			"place_id": pid,
			"name": ov_name if ov_name != "" else default_name,
			"name_vi": name_vi,
			"name_en": name_en,
			"name_han": str(h.get("name_han", "")),
			"lore": ov_lore if ov_lore != "" else (lore_en if lore_en != "" else lore_vi),
			"lore_vi": lore_vi,
			"lore_en": lore_en,
			"opening_condition": ov_open if ov_open != "" else (cond_en if cond_en != "" else cond_vi),
			"opening_condition_vi": cond_vi,
			"opening_condition_en": cond_en,
			"patron_sect": str(h.get("patron_sect", "")),
			"sovereign_sect": str(h.get("sovereign_sect", "")),
			"markup_mult": float(h.get("markup_mult", 1.35)),
			"fence_buyback_mult": float(h.get("fence_buyback_mult", 0.72)),
			"scandal_risk": float(h.get("scandal_risk", 0.15)),
			"contraband_tags": Array(h.get("contraband_tags", [])).duplicate(),
		}
	return out


## Single shared lookup of any Black Market hub at [param continent_id].
static func black_market_by_continent_id(gd: GameData, continent_id: int, provider: Object = null) -> Dictionary:
	if gd == null or continent_id < 0:
		return {}
	var idx: Dictionary = black_markets_index(gd, provider)
	return (idx.get(continent_id, {}) as Dictionary).duplicate(true) if idx.has(continent_id) else {}


## Resolves localized Grand Auction venue display fields (`grand_auction.<place_id>`) from
## Tier-2 `l10n/{en,vi}/economy.json` overlays with clean fallbacks to base `economy.json`.
static func grand_auction_venue_info(venue: Dictionary, provider: Object = null) -> Dictionary:
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	var vpid: int = int(venue.get("place_id", -1))
	var rec_key: String = ("grand_auction.%d" % vpid) if vpid >= 0 else ""
	var name_vi: String = str(venue.get("name_vi", "")).strip_edges()
	var name_en: String = str(venue.get("name_en", "")).strip_edges()
	var theme_vi: String = str(venue.get("theme_vi", "")).strip_edges()
	var theme_en: String = str(venue.get("theme_en", "")).strip_edges()
	var lore_vi: String = str(venue.get("lore_vi", "")).strip_edges()
	var lore_en: String = str(venue.get("lore_en", "")).strip_edges()
	var ov_name: String = _resolve_optional_l10n(prov, "economy", rec_key, "name")
	var ov_theme: String = _resolve_optional_l10n(prov, "economy", rec_key, "theme")
	var ov_lore: String = _resolve_optional_l10n(prov, "economy", rec_key, "lore")
	return {
		"place_id": vpid,
		"name": ov_name if ov_name != "" else (name_en if name_en != "" else name_vi),
		"name_vi": name_vi,
		"name_en": name_en,
		"theme": ov_theme if ov_theme != "" else (theme_en if theme_en != "" else theme_vi),
		"theme_vi": theme_vi,
		"theme_en": theme_en,
		"lore": ov_lore if ov_lore != "" else (lore_en if lore_en != "" else lore_vi),
	}


## Single shared index of canonical continental features (`world_continent.json["features"]`),
## localized through Tier-2 `l10n/{en,vi}/world_continent.json` (`feature.<id>`).
static func continent_features_index(gd: GameData, provider: Object = null) -> Dictionary:
	var by_place := {}
	var by_region := {}
	var all_feats: Array = []
	if gd == null:
		return {"by_place": by_place, "by_region": by_region, "all": all_feats}
	var prov: Object = provider if provider != null else active_l10n_provider(null)
	var wc: Dictionary = gd.file("world_continent")
	for raw_f in Array(wc.get("features", [])):
		if not (raw_f is Dictionary):
			continue
		var f: Dictionary = raw_f as Dictionary
		var fid: String = str(f.get("id", "")).strip_edges()
		var rec_key: String = ("feature." + fid) if fid != "" else ""
		var nm: String = str(f.get("name", ""))
		var gloss: String = str(f.get("gloss", ""))
		var lore: String = str(f.get("lore", ""))
		if prov != null and rec_key != "":
			var ov_nm: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "name")
			if not ov_nm.is_empty():
				nm = ov_nm
			var ov_gl: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "gloss")
			if not ov_gl.is_empty():
				gloss = ov_gl
			var ov_lr: String = _resolve_optional_l10n(prov, "world_continent", rec_key, "lore")
			if not ov_lr.is_empty():
				lore = ov_lr
		var pid_v: Variant = f.get("place_id", null)
		var has_pid: bool = pid_v != null and (pid_v is int or pid_v is float)
		var pid_i: int = int(pid_v) if has_pid else -1
		var reg_i: int = int(f.get("region", -1))
		var entry := {
			"id": fid,
			"kind": str(f.get("kind", "")),
			"name": nm,
			"name_han": str(f.get("name_han", "")),
			"gloss": gloss,
			"lore": lore,
			"region": reg_i,
			"place_id": pid_i if has_pid else null,
			"tile": Array(f.get("tile", [])).duplicate(),
			"holder": str(f.get("holder", "")),
		}
		all_feats.append(entry)
		if has_pid:
			if not by_place.has(pid_i):
				by_place[pid_i] = []
			(by_place[pid_i] as Array).append(entry)
		elif reg_i >= 0:
			if not by_region.has(reg_i):
				by_region[reg_i] = []
			(by_region[reg_i] as Array).append(entry)
	return {"by_place": by_place, "by_region": by_region, "all": all_feats}


static func features_for_place_from_index(idx: Dictionary, place_cid: int, region_cid: int) -> Array:
	var out: Array = []
	var by_place: Dictionary = idx.get("by_place", {}) as Dictionary
	var by_region: Dictionary = idx.get("by_region", {}) as Dictionary
	if place_cid >= 0 and by_place.has(place_cid):
		for f in by_place[place_cid] as Array:
			var fd: Dictionary = (f as Dictionary).duplicate(true)
			fd["scope"] = "place"
			out.append(fd)
	if region_cid >= 0 and by_region.has(region_cid):
		for f in by_region[region_cid] as Array:
			var fd: Dictionary = (f as Dictionary).duplicate(true)
			fd["scope"] = "region"
			out.append(fd)
	return out


static func continent_features_for_place(gd: GameData, db: WorldDB, p: Dictionary, provider: Object = null) -> Array:
	if gd == null or p.is_empty():
		return []
	var place_cid: int = int(p.get("continent_id", -1))
	var reg_cid: int = -1
	var rid_s: String = str(p.get("region_id", ""))
	if db != null and rid_s != "":
		reg_cid = int(db.get_record("regions", rid_s).get("continent_id", -1))
	return features_for_place_from_index(continent_features_index(gd, provider), place_cid, reg_cid)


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
	var max_consign: int = maxi(1, int(_MarketAuctions.config(gd).get("consign_max_lots", 2)))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var owned_counts: Dictionary = _owned_counts(db, c)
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
		(
			lot_rows
			. append(
				{
					"lot_id": str(lot.get("lot_id", "")),
					"item_id": iid,
					"name": str(it.get("name", iid)),
					"kind": str(it.get("kind", "")),
					"named": str(it.get("named", "")),
					"tech_id": str(it.get("tech_id", "")),
					"template": str(it.get("template", "")),
					"rarity": ItemRarity.of(gd, it) if not it.is_empty() else 1,
					"tier": _market_item_tier(gd, it) if not it.is_empty() else 0,
					"owned_qty": _owned_qty_for(owned_counts, it) if not it.is_empty() else 0,
					"already_learned": _is_item_already_learned(c, it) if not it.is_empty() else false,
					"text": s.items.describe(it) if (s.items != null and not it.is_empty()) else "",
					"icon": _QCommon.item_icon(it, icon_cache) if not it.is_empty() else "",
					"consignor_id": cid,
					"is_player_consignor": cid == c.id,
					"source": str(lot.get("source", "")),
					"v_appraised":
					int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, it) if not it.is_empty() else 0)),
					"reserve": int(lot.get("reserve", 0)),
					"listing_fee": int(lot.get("listing_fee", 0)),
					"reserved_listing_fee": int(lot.get("reserved_listing_fee", 0)),
					"hammer": int(lot.get("hammer", 0)),
					"winner_id": str(lot.get("winner_id", "")),
					"status": lst,
					"delivery": str(lot.get("delivery", "")),
				}
			)
		)
	var ls_v: Variant = auc.get("live_state", {})
	var ls_out: Dictionary = (ls_v as Dictionary).duplicate(true) if ls_v is Dictionary else {}
	if ls_out.get("bidders", null) is Array:
		var bidders_out: Array = []
		for raw_b in Array(ls_out["bidders"]):
			if raw_b is Dictionary:
				var bd: Dictionary = (raw_b as Dictionary).duplicate(true)
				var bnid: String = str(bd.get("npc_id", ""))
				if bnid != "":
					var bnpc: Dictionary = c.to_dict() if bnid == c.id else db.peek_record("people", bnid)
					if not bnpc.is_empty():
						var bsid: String = str(bnpc.get("sect_id", bd.get("sect_id", "")))
						var bsect: Dictionary = db.peek_record("sects", bsid) if bsid != "" else {}
						bd["portrait"] = _QCommon.portrait_fields(gd, bnpc, bsect)
						if str(bd.get("sect_name", "")) == "" and not bsect.is_empty():
							bd["sect_name"] = str(bsect.get("name", ""))
						if str(bd.get("realm_label", "")) == "":
							bd["realm_label"] = gd.realm_label(
								int(bnpc.get("realm_index", 0)), int(bnpc.get("stage", 0))
							)
				bidders_out.append(bd)
			else:
				bidders_out.append(raw_b)
		ls_out["bidders"] = bidders_out
	return (
		{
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
			"can_consign":
			(
				st == "announced"
				and s_now < fire_s
				and pid == c.location_id
				and bool(acc.get("ok", false))
				and player_consigned < max_consign
			),
			"can_attend": st == "open" and pid == c.location_id and bool(acc.get("ok", false)),
			"lots": lot_rows,
			"live_state": ls_out,
			"resolved_lots": Array(auc.get("resolved_lots", [])).duplicate(true),
		}
		. duplicate(true)
	)


## Pure-peek read-only view of the player's non-decaying Place Claim Box at [param place_id]
## (`"claim:<place_id>:<player_id>"`; ADR-0006, market.md Rule 10 Ch. 2C, AC-MK-13e).
static func claim_box(s: Object, place_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var rows: Array = []
	var total_wt: int = 0
	for it in _MarketAuctions.claim_box_items(db, eff_pid, c.id):
		var w_u: int = Market.item_weight_unit(gd, it)
		var q: int = maxi(1, int(it.get("qty", 1)))
		total_wt += w_u * q
		(
			rows
			. append(
				{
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
				}
			)
		)
	return (
		{
			"place_id": eff_pid,
			"place_name": str(db.get_record("places", eff_pid).get("name", eff_pid)),
			"is_here": eff_pid == c.location_id,
			"look_only": s.has_pending_event() or s.has_pending_mercy(),
			"count": rows.size(),
			"total_weight": total_wt,
			"cargo_weight": Market.cargo_weight(gd, db, c.id),
			"cargo_capacity": Market.cargo_capacity(gd, db, c.id),
			"items": rows,
		}
		. duplicate(true)
	)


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
	var auc_lock_s: int = int(_MarketAppraisal.config(gd).get("auction_resale_lock_seasons", 4))
	var s_abs: int = s.season_index()
	var mkt: Market = (
		s.market if s.market != null else Market.new(gd, db, s.items if s.items != null else ItemFactory.new(gd))
	)

	var player_rows: Array = []
	for it in db.items_of(c.id):
		if (
			(it.has("destroyed_year") and it.get("destroyed_year", null) != null)
			or not _MarketAppraisal.is_non_fungible(gd, it)
		):
			continue
		var iid: String = str(it.get("id", ""))
		var vchk: Dictionary = mkt.validate_outbound_item(c, c.location_id, iid, false)
		var is_forb_here: bool = mkt.is_forbidden_manual_here(it, c.location_id)
		var banned: bool = Market.is_npc_trade_banned(it)
		var out_reason: String = str(vchk.get("reason", ""))
		if out_reason == "":
			out_reason = "npc_trade_banned" if banned else ("forbidden_sect_manual" if is_forb_here else "")
		var lock_rem: int = (
			maxi(0, auc_lock_s - (s_abs - int(it.get("auction_bought_s", 0)))) if it.has("auction_bought_s") else 0
		)
		(
			player_rows
			. append(
				{
					"id": iid,
					"name": str(it.get("name", iid)),
					"kind": str(it.get("kind", "")),
					"rarity": ItemRarity.of(gd, it),
					"tier": _market_item_tier(gd, it),
					"grade_rank": int(it.get("grade", 0)),
					"qty": maxi(1, int(it.get("qty", 1))),
					"will_split": int(it.get("qty", 1)) > 1,
					"v_appraised": _MarketAppraisal.v_appraised(gd, it),
					"outbound_ok": bool(vchk.get("ok", false)) and not banned and not is_forb_here,
					"outbound_reason": out_reason,
					"outbound_message": str(vchk.get("message", "")),
					"is_natal": bool(vchk.get("is_natal", false)),
					"natal_seasons": int(vchk.get("natal_seasons", 0)),
					"is_forbidden_outside": str(it.get("sect_owner_id", "")) != "" and not is_forb_here,
					"is_max_uses_pill": _MarketAppraisal.is_permanent_max_uses_pill(gd, it),
					"shelf_origin": bool(it.get("shelf_origin", false)),
					"market_bought": bool(it.get("market_bought", false)),
					"auction_lock_remaining": lock_rem,
					"weight_unit": Market.item_weight_unit(gd, it),
					"item": it.duplicate(true),
				}
			)
		)

	var nsid: String = str(npc.get("sect_id", ""))
	var nsect: Dictionary = db.peek_record("sects", nsid) if nsid != "" else {}
	return (
		{
			"ok": true,
			"npc_id": npc_id,
			"npc_name": str(npc.get("name", npc_id)),
			"npc_alive": bool(npc.get("alive", false)),
			"portrait": _QCommon.portrait_fields(gd, npc, nsect),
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
		. duplicate(true)
	)


## Pure-peek off-thread-safe Tier-2 Direct NPC Barter appraisal (`ADR-0006`, `AC-MK-13a`).
## Evaluates [param player_ids] and [param npc_ids] via `MarketEval` (running Stage-2A mirror duels
## on immutable clones or Stage-2B domain dispatch) with structured `Breakdown.to_dict()` payloads.
## Memoizes strictly inside non-serialized `s._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`
## (never in a `static var`, never serialized in `s.to_dict()`), leaving `s.to_dict()` and `s.rng`
## bit-identical before and after every call. Safe to run off the main thread via `BackgroundCall`
## under `ADR-0006`'s one-job guard.
static func appraise_barter(s: Object, npc_id: String, player_ids: Array, npc_ids: Array) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "valid": false, "reason": "invalid_session", "from_cache": false}
	var build_sig: String = _MarketEval.npc_build_sig(s.gd, s.db, s.db.peek_record("people", npc_id))
	var cache_v: Variant = s._read_cache.get("barter_eval", null)
	var cache: Dictionary
	if cache_v is Dictionary and int((cache_v as Dictionary).get("rev", -1)) == s.state_revision:
		cache = cache_v as Dictionary
	else:
		cache = {"rev": s.state_revision, "items": {}, "proposals": {}}
		s.cache_put("barter_eval", cache)

	var prop_key: String = (
		"%d|%s|%s|%s|%s" % [s.state_revision, npc_id, build_sig, _sorted_csv(player_ids), _sorted_csv(npc_ids)]
	)
	var proposals: Dictionary = cache["proposals"] as Dictionary
	if proposals.has(prop_key):
		var hit: Dictionary = (proposals[prop_key] as Dictionary).duplicate(true)
		hit["from_cache"] = true
		hit["cache_hits"] = maxi(1, int(hit.get("cache_hits", 0)))
		hit["mirror_fights_run"] = 0
		return hit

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
		cache["items"] as Dictionary,
		"%d|%s|%s" % [s.state_revision, npc_id, build_sig]
	)
	res["from_cache"] = false
	proposals[prop_key] = res.duplicate(true)
	return res.duplicate(true)


static func _sorted_csv(ids: Array) -> String:
	var arr: Array[String] = []
	for id in ids:
		arr.append(str(id))
	arr.sort()
	return ",".join(arr)


static func _pawn_breakdown_from_quote(gd: GameData, item: Dictionary, q: Dictionary) -> Breakdown:
	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var b := Breakdown.new("Phù Bảo collector offer" if is_pb else "Pavilion Pawn offer")
	var v_app: int = int(q.get("v_appraised", 0))
	if v_app <= 0:
		b.base("Unavailable", 0.0)
		return b
	if is_pb:
		b.base("Charge-prorated value", float(v_app))
		b.mul("Collector ratio", float(gd.file(WorldEconomy.FILE).get("shop", {}).get("phu_bao_collector_ratio", 0.6)))
		var sl: float = float(q.get("slip_eff", 1.0))
		if sl < 1.0 - 1e-9:
			b.mul("Tier-4 talisman slippage (read-only)", sl)
	else:
		var app_cfg: Dictionary = _MarketAppraisal.config(gd)
		b.base("Appraised value (V_appraised)", float(v_app))
		b.mul("Pavilion Pawn rate", float(app_cfg.get("pawn_rate", 0.55)))
		if (
			bool(q.get("is_forbidden_outside", false))
			and not bool(item.get("shelf_origin", false))
			and not bool(item.get("market_bought", false))
		):
			b.mul("Outside-territory black-market bonus", float(app_cfg.get("pawn_forbidden_mult", 1.5)))
	var offer_raw: int = int(q.get("offer_raw", 0))
	if absf(float(offer_raw) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(offer_raw) - b.total)
	if bool(q.get("is_capped", false)):
		b.clamp_to(
			-INF,
			float(int(q.get("capped_offer", 0))),
			"Pool liquidity cap" if is_pb else "Seasonal Pawn / pool liquidity cap",
			"ceil"
		)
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
	if it.has("tier"):
		return int(it.get("tier", 0))
	match str(it.get("kind", "")):
		"pill":
			var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
			var rec: Dictionary = gd.recipe(str(it.get("template", "")))
			if not rec.is_empty():
				return clampi(
					(
						int(rec.get("tier", 0))
						if rec.has("tier")
						else CraftEconomy.tier_of(gd, float(rec.get("price", 1))) - 1
					),
					0,
					max_r
				)
		"talisman_pattern":
			return int(it.get("tier_hint", 0))
		"beast_egg":
			return int(it.get("realm_index", 0))
	return 0


static func _market_item_grade_detail(
	gd: GameData, items: ItemFactory, it: Dictionary, text: String, rarity_words: Dictionary = {}
) -> Dictionary:
	var rarity: int = ItemRarity.of(gd, it)
	var rwords: Dictionary = rarity_words if not rarity_words.is_empty() else _RARITY_WORDS
	var rword: String = str(rwords.get(str(rarity), str(rarity)))
	var rb: int = text.find("]")
	match str(it.get("kind", "")):
		"artifact":
			var elem: String = str(it.get("element", ""))
			var g: String = (
				"%s %s%s"
				% [
					str(gd.artifact_grade(int(it.get("grade", 0))).get("name", "")),
					str(gd.artifact_tier(int(it.get("tier", 0))).get("name", "")),
					(", " + gd.element_name(elem)) if elem != "" else ""
				]
			)
			return {
				"grade": g.strip_edges(),
				"detail":
				(
					text.substr(rb + 1).strip_edges()
					if rb >= 0
					else ("ATK %.0f DEF %.0f" % [float(it.get("attack", 0.0)), float(it.get("defense", 0.0))])
				)
			}
		"cong_phap":
			return {
				"grade": ("%s %s" % [str(it.get("tier_name", "")), str(it.get("tech_kind", ""))]).strip_edges(),
				"detail": text.substr(rb + 1).strip_edges() if rb >= 0 else ("%d layers" % int(it.get("layers", 0)))
			}
		"diagram_manual":
			var drec: Dictionary = Diagrams.record_of(gd, str(it.get("diagram_id", "")))
			return {
				"grade": "Grade %d" % int(drec.get("grade", it.get("grade", 0))), "detail": str(drec.get("idea", ""))
			}
		"pill":
			return {
				"grade": "phẩm %d" % int(it.get("quality", 0)),
				"detail": str(gd.recipe(str(it.get("template", ""))).get("desc", ""))
			}
		"herb":
			return {
				"grade": gd.element_name(str(it.get("element", ""))),
				"detail": "%.1f năm, E %.2f" % [float(it.get("age", 0.0)), items.herb_equivalents(it)]
			}
		"treasure":
			return {"grade": rword, "detail": str(gd.treasure(str(it.get("template", ""))).get("desc", ""))}
		"talisman":
			return {"grade": rword, "detail": str(Talismans.def_of(gd, str(it.get("template", ""))).get("desc", ""))}
		"material":
			var elem: String = str(it.get("element", ""))
			return {"grade": gd.element_name(elem) if elem != "" else rword, "detail": "x%d" % int(it.get("qty", 1))}
	return {"grade": rword, "detail": text}
