class_name GameQuery
extends RefCounted

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

const _EventEngine := preload("res://src/gameplay/events/event_engine.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")
## The read-only queries a shipped frontend uses beside GameSession's read methods, StateSnapshot and Advisor
## (ADR-0006 decision 3). Static functions that take the session and return deep copies built for the purpose, never a
## World DB record or a live service object, and never change the world (tests/unit/session/session_reads_test.gd).
## A frontend calls them only while no session job runs (decision 6). They grow screen by screen.
## Holds zero `static var` mutable caches (ADR-0006, AC-GL-30); ephemeral memoization lives strictly in
## bounded non-serialized [member GameSession._read_cache].


## The clock: {year, season, index, label, season_name}.
static func clock(s: GameSession) -> Dictionary:
	var names: Array = s.gd.world_gen().get("season_names", [])
	return {"year": s.year, "season": s.season, "index": s.season_index(), "label": s.clock_label(),
		"season_name": str(names[s.season]) if s.season < names.size() else ""}


## The world seed (world-generation.md: shown in the game menu so a world can be shared).
static func world_seed(s: GameSession) -> int:
	return s.seed_value


## The player's essentials a screen needs beside StateSnapshot: {id, name, location_id, home_id, realm_label}.
static func player(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	return {"id": c.id, "name": c.name, "location_id": str(c.location_id), "home_id": str(c.home_id),
		"realm_label": s.gd.realm_label(c.realm_index, c.stage),
		"portrait": portrait_of(s, {"id": c.id, "gender": c.gender, "age": c.age, "realm_index": c.realm_index, "sect_id": c.sect_id})}


## A known place as a copy, with what screens show: the record's fields plus region_name, holder_name, land_match
## (how well its qi suits the player), here (the player is there), known. {} for a hidden or unknown place.
static func place(s: GameSession, place_id: String) -> Dictionary:
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty() or not _shown(s, p):
		return {}
	return _place_view(s, p)


## The player's own place (always known).
static func here(s: GameSession) -> Dictionary:
	var p: Dictionary = s.db.get_record("places", str(s.player.location_id))
	return {} if p.is_empty() else _place_view(s, p)


## Every place the player knows (not hidden, on the map), as [method place] copies.
## Memoized ephemerally in [member GameSession._read_cache] keyed by `(state_revision, location_id)` (ADR-0006);
## always returns fresh deep copies so callers cannot mutate cached dicts.
static func known_places(s: GameSession) -> Array:
	var c: Character = s.player
	var loc_id: String = str(c.location_id) if c != null else ""
	var known_n: int = s.knowledge.places.size() if s.knowledge != null else -1
	var cache_key: Array = [s.state_revision, loc_id, s.db.count("places"), known_n]
	var cached_v: Variant = s._read_cache.get("known_places", null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return ((cached_v as Dictionary)["data"] as Array).duplicate(true)
	var reg_names: Dictionary = {}
	for reg in s.db.all("regions"):
		reg_names[str(reg.id)] = str(reg.get("name", ""))
	var sect_names: Dictionary = {}
	for sec in s.db.all("sects"):
		sect_names[str(sec.id)] = str(sec.get("name", ""))
	var mctx: Dictionary = LandQi.prepare_match_context(c, s.gd) if c != null else {}
	var out: Array = []
	for p in s.db.all("places"):
		if p.has("tile") and _shown(s, p):
			var v: Dictionary = p.duplicate(true)
			var rid: String = str(p.get("region_id", ""))
			v["region_name"] = str(reg_names.get(rid, ""))
			var holder: String = str(p.get("holder", ""))
			v["holder_name"] = str(sect_names.get(holder, holder)) if holder != "" else ""
			var qi: Dictionary = p.get("qi", {})
			v["land_match"] = LandQi.land_match_total_ctx(mctx, c, s.gd, qi) if (not qi.is_empty() and c != null) else 0.0
			v["here"] = str(p.id) == loc_id
			v["known"] = true
			out.append(v)
	s.cache_put("known_places", {"key": cache_key, "data": out})
	return out.duplicate(true)


## People the player has met who are at [param place_id] now: [{id, name, realm_label, line}] (line: one display line).
static func people_met_at(s: GameSession, place_id: String) -> Array:
	var out: Array = []
	for x in s.db.living_raw():
		if not bool(x.get("alive", true)) or bool(x.get("is_player", false)):
			continue
		if not bool(x.get("met_player", false)) or str(x.get("location_id", "")) != place_id:
			continue
		out.append({"id": str(x.id), "name": str(x.get("name", "")),
			"realm_label": s.gd.realm_label(int(x.get("realm_index", 0)), int(x.get("stage", 0))),
			"line": _person_summary_line(s, x)})
	return out


## Pure read-only one-line person summary (ADR-0006 Decision 4: zero debug-terminal dependency).
static func _person_summary_line(s: GameSession, p: Dictionary) -> String:
	var sect: Dictionary = s.db.get_record("sects", str(p.get("sect_id", "")))
	var tags: PackedStringArray = []
	if bool(p.get("is_beast", false)):
		tags.append("yêu thú")
	else:
		var arch: String = str(p.get("archetype", ""))
		tags.append(str(s.gd.archetype(arch).get("name", arch)))
	if not sect.is_empty():
		tags.append(str(sect.get("name", "")))
	if not bool(p.get("alive", true)):
		tags.append("đã mất (%s)" % str(p.get("death_cause", "")))
	var pid: String = str(p.get("id", ""))
	return "%-6s %-20s %-22s %s | %s | attitude %d" % [
		pid,
		str(p.get("name", "")),
		s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
		", ".join(tags),
		str(s.power_of_person(pid).get("text", "")),
		int(p.get("attitude", 0)),
	]


## Everyone alive at [param place_id] except the player, met or not (the player sees everyone, design/ux/person.md):
## [{id, name, realm_label, met}], strongest realm first.
static func people_at(s: GameSession, place_id: String) -> Array:
	var out: Array = []
	for x in s.db.living_raw():
		if not bool(x.get("alive", true)) or bool(x.get("is_player", false)) or bool(x.get("is_beast", false)):
			continue
		if str(x.get("location_id", "")) != place_id:
			continue
		out.append({"id": str(x.id), "name": str(x.get("name", "")), "realm_index": int(x.get("realm_index", 0)),
			"realm_label": s.gd.realm_label(int(x.get("realm_index", 0)), int(x.get("stage", 0))), "met": bool(x.get("met_player", false))})
	out.sort_custom(func(a, b): return int(a.realm_index) > int(b.realm_index))
	return out


## The travel time in seasons from the player's place to [param dest_id] by the game's own route (TravelGrid.trip on
## the terrain, the road network when there is none), at the player's travel speed; -1 when there is no route.
static func route_seasons(s: GameSession, dest_id: String) -> float:
	var here_p: Dictionary = s.db.get_record("places", str(s.player.location_id))
	var dest: Dictionary = s.db.get_record("places", dest_id)
	if here_p.is_empty() or dest.is_empty():
		return -1.0
	var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
	var tg: TravelGrid = TravelGrid.of(s.gd)
	if tg.errors.is_empty() and here_p.has("tile") and dest.has("tile"):
		var trip: Dictionary = tg.trip(Vector2i(int(here_p.tile[0]), int(here_p.tile[1])), Vector2i(int(dest.tile[0]), int(dest.tile[1])), "ground", f)
		if not trip.is_empty():
			return float(trip.seasons)
	var route: Dictionary = Travel.quickest(s.db, str(here_p.id), dest_id, f)
	return float(route.seasons) if not route.is_empty() else -1.0


## True when the player has clue search areas to show (Places panel).
static func has_clues(s: GameSession) -> bool:
	return s.knowledge != null and not s.knowledge.clues.is_empty()


## Enriched deep copy of the pending event (or pending Mercy decision), preserving all base keys
## (title, text, choices, source, ...) and adding Event Engine (#23) choice previews, badges,
## check breakdowns, fight odds, and story/follow-up metadata. Strictly read-only (never mutates DB or RNG).
static func pending_event(s: GameSession, preset_override: Dictionary = {}) -> Dictionary:
	if s == null:
		return {}
	if s.pending_event.is_empty() and not s.has_pending_mercy():
		return {}
	if s.pending_event.is_empty() and s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_rec: Dictionary = s.db.get_record("people", m_tid) if s.db != null and m_tid != "" else {}
		var m_name: String = str(m_rec.get("name", m_tid))
		return {
			"title": str(s.pending_mercy.get("title", "Định đoạt sinh tử")),
			"text": "%s đã gục ngã. Bạn chọn tha mạng hay kết liễu?" % m_name,
			"kind": "mercy",
			"story_name": "",
			"story_stage": "",
			"followup_of": "",
			"illustration": "",
			"mercy_pending": true,
			"mercy_target_id": m_tid,
			"mercy_target_name": m_name,
			"choices": [],
		}
	var ev: Dictionary = s.pending_event.duplicate(true)
	ev["kind"] = str(ev.get("kind", "pulse"))
	var sinst: String = str(ev.get("story_instance_id", ""))
	var sname: String = str(ev.get("story_name", ""))
	if sname == "" and sinst != "" and s.db != null:
		var srec: Dictionary = _EventStore.get_story(s.db, sinst)
		sname = str(srec.get("name", ""))
	ev["story_name"] = sname
	ev["story_stage"] = str(ev.get("story_stage", ""))
	ev["followup_of"] = str(ev.get("followup_of", ""))
	ev["illustration"] = str(ev.get("illustration", ""))
	ev["mercy_pending"] = s.has_pending_mercy()
	ev["mercy_target_id"] = str(s.pending_mercy.get("target_id", ""))
	var choices_in: Array = Array(ev.get("choices", []))
	var enriched: Array = []
	for i in choices_in.size():
		if not (choices_in[i] is Dictionary):
			enriched.append(choices_in[i])
			continue
		var ch: Dictionary = (choices_in[i] as Dictionary).duplicate(true)
		var prev: Dictionary = Advisor.event_choice_preview(s, ev, i, preset_override)
		ch["affordable"] = bool(prev.get("ok", true))
		ch["disable_reason"] = str(prev.get("reason", ""))
		ch["trait_badge"] = str(ch.get("trait_badge", ch.get("trait", "")))
		ch["always_costs"] = Array(ch.get("always", [])).duplicate(true)
		var is_hidden: bool = bool(ch.get("hidden", false))
		ch["hidden"] = is_hidden
		ch["deadly"] = bool(ch.get("deadly", false))
		var chk: Dictionary = Dictionary(ch.get("check", {}))
		ch["situation"] = str(chk.get("situation", ev.get("situation", "foreseen")))
		ch["preview"] = prev.duplicate(true)
		ch["check_breakdown"] = Dictionary(prev.get("check_breakdown", {})).duplicate(true)
		ch["fight_odds"] = Dictionary(prev.get("fight_odds", {})).duplicate(true)
		ch["outcome_summary"] = "" if is_hidden else _summarize_choice_outcomes(ch)
		enriched.append(ch)
	ev["choices"] = enriched
	return ev


static func _summarize_choice_outcomes(ch: Dictionary) -> String:
	var parts: Array = []
	var fmt_effs := func(effs: Array) -> String:
		var tags: Array = []
		for fx in effs:
			if fx is Dictionary:
				var d: Dictionary = fx as Dictionary
				var t: String = str(d.get("type", ""))
				if t == "linh_thach":
					tags.append("%+d LT" % int(d.get("amount", 0)))
				elif t == "tu_vi":
					tags.append("%+.0f tu vi" % float(d.get("amount", 0.0)))
				elif t == "relationship":
					tags.append("hảo cảm %+d" % int(d.get("amount", 0)))
				elif t != "":
					tags.append(t)
		return ", ".join(tags)
	var alw: String = fmt_effs.call(Array(ch.get("always", [])))
	if alw != "":
		parts.append("Chi phí: " + alw)
	var suc: String = fmt_effs.call(Array(Dictionary(ch.get("success", {})).get("effects", [])))
	if suc != "":
		parts.append("Thành công: " + suc)
	var fail: String = fmt_effs.call(Array(Dictionary(ch.get("failure", {})).get("effects", [])))
	if fail != "":
		parts.append("Thất bại: " + fail)
	return " | ".join(parts)


## The market's goods at [param place_id] as display lines (a stand-in until the trade window is designed).
static func market_lines(s: GameSession, place_id: String) -> Array:
	var out: Array = []
	for it in s.market.stock(place_id):
		out.append(s.items.describe(it))
	return out


## The market's goods at [param place_id] as structured item rows with PoE2-style [ItemCard] data.
## Strictly read-only (zero RNG draws, never calls ensure_stock / restock_raw); returns deep copies.
static func market_items(s: GameSession, place_id: String) -> Array:
	if s == null or s.market == null or s.player == null or s.gd == null:
		return []
	var gd: GameData = s.gd
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(c, gd, s.db, sh)
	var equipped_named_ids: Array = _equipped_named_ids(s.db, placed)
	var holders: Dictionary = {}
	for slot in EquipSlots.base_slot_names(gd):
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)
	var out: Array = []
	for it in s.market.stock(place_id):
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = item_icon(it, icon_cache)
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
static func market_view(s: GameSession, place_id: String = "") -> Dictionary:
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
	var equipped_named_ids: Array = _equipped_named_ids(db, placed)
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

	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)

	# 1. Tier-1 Buy shelf rows
	var buy_rows: Array = []
	for it in s.market.stock(eff_pid):
		var kind: String = str(it.get("kind", ""))
		var text: String = s.items.describe(it)
		var gd_info: Dictionary = _market_item_grade_detail(gd, s.items, it, text)
		var icon_path: String = item_icon(it, icon_cache)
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
		var icon_path: String = item_icon(it, icon_cache)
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
		var icon_path: String = item_icon(it, icon_cache)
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
static func auction_view(s: GameSession, auction_id: String) -> Dictionary:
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

	var icon_cache: Dictionary = _icon_cache(s)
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
			"icon": item_icon(it, icon_cache) if not it.is_empty() else "",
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
static func claim_box(s: GameSession, place_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var eff_pid: String = place_id if place_id != "" else c.location_id
	var place: Dictionary = db.get_record("places", eff_pid)
	var raw_items: Array = _MarketAuctions.claim_box_items(db, eff_pid, c.id)
	var icon_cache: Dictionary = _icon_cache(s)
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
			"icon": item_icon(it, icon_cache),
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
static func barter_view(s: GameSession, npc_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or npc_id == "":
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var npc: Dictionary = db.get_record("people", npc_id)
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
	s: GameSession,
	npc_id: String,
	player_ids: Array,
	npc_ids: Array
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "valid": false, "reason": "invalid_session", "from_cache": false}
	var npc: Dictionary = s.db.get_record("people", npc_id)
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
		"art_icon_fn": art_icon_fn if art_icon_fn is Callable else Callable(GameQuery, "art_icon"),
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
		var rec: Dictionary = gd.recipe(str(it.get("template", "")))
		if not rec.is_empty():
			if rec.has("tier"):
				return clampi(int(rec.get("tier", 0)), 0, 4)
			return clampi(CraftEconomy.tier_of(gd, float(rec.get("price", 1))) - 1, 0, 4)
	if kind == "talisman_pattern":
		return int(it.get("tier_hint", 0))
	if kind == "beast_egg":
		return int(it.get("realm_index", 0))
	return 0


static func _equipped_named_ids(db: WorldDB, placed: Dictionary) -> Array:
	if db == null:
		return []
	var seen: Dictionary = {}
	var out: Array = []
	for iid in Array(placed.get("base", [])) + Array(placed.get("extra", [])):
		var rec: Dictionary = db.get_record("items", str(iid))
		var nid: String = str(rec.get("named", ""))
		if nid != "" and not seen.has(nid):
			seen[nid] = true
			out.append(nid)
	return out


static func _market_item_grade_detail(gd: GameData, items: ItemFactory, it: Dictionary, text: String) -> Dictionary:
	var kind: String = str(it.get("kind", ""))
	var rarity: int = ItemRarity.of(gd, it)
	var rwords: Dictionary = gd.file("ui_windows").get("rarity_words", {})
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


## A derived number with its Breakdown: [param what] is "rate" (cultivation per season here) or "lifespan".
## Returns {total, lines}; {} for an unknown name.
static func breakdown(s: GameSession, what: String) -> Dictionary:
	var c: Character = s.player
	var b: Breakdown = null
	match what:
		"rate":
			var p: Dictionary = s.db.get_record("places", str(c.location_id))
			b = CultivationRules.rate_per_season(c, s.gd, s.db, s.sheet(), float(p.get("density", 1.0)), false, p.get("qi", {}))
		"lifespan":
			b = CultivationRules.lifespan(c, s.gd, s.sheet())
	if b == null:
		return {}
	var lines_out: Array = Array(b.lines())
	if what == "rate" and c != null and c.sealing_exhaustion_seasons > 0:
		var pb_cfg: Dictionary = s.gd.file(Talismans.CONFIG_FILE).get("phu_bao", {}) if s.gd != null else {}
		var pen: int = int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30))
		lines_out.append("%d%% Sealing Exhaustion (%d seasons left)" % [pen, c.sealing_exhaustion_seasons])
	return {"total": b.total, "lines": lines_out}


## The top bar's resource boxes beside StateSnapshot (design/ux/hud.md elements 8, 33-35): {rate_pct (progress per
## season if the player cultivates at the current place, as a % of the level's requirement), power (the shown power
## number, -1 when the player has no rating yet), provisional (a world-generation rating), in_sect, contribution (0 outside a sect), renown (-1: not tracked by
## the game yet), held (at the bottleneck or a realm cap: progress does not move)}. Reads only: an unrated player gets no rating record.
static func resources(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	var req: float = CultivationRules.level_requirement(c, s.gd)
	var rate: Dictionary = breakdown(s, "rate")
	var rec: Dictionary = s.db.get_record(RatingService.TABLE, c.id)
	var rated: bool = not rec.is_empty()
	var in_sect: bool = c.sect_id != ""
	return {"rate_pct": (100.0 * float(rate.get("total", 0.0)) / req) if req > 0.0 else 0.0,
		"power": s.ratings.ladder.power_number(s.ratings.rating_of(c.id)) if rated else -1,
		"provisional": rated and str(rec.get("state", "")) == RatingService.PROVISIONAL,
		"in_sect": in_sect, "contribution": s.sect_members.contribution(c.sect_id, c.id) if in_sect else 0,
		"renown": -1, "held": CultivationRules.at_bottleneck(c, s.gd) or CultivationRules.is_capped(c, s.gd)}


## The cultivation requirement of the player's current level (the bar's full mark).
static func level_requirement(s: GameSession) -> float:
	return CultivationRules.level_requirement(s.player, s.gd)


## The player's travel speed factor (Travel.speed_factor of the sheet's travel_speed_pct).
static func travel_factor(s: GameSession) -> float:
	return Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))


## Display lines for a place's stand-in details panel (ADR-0006 Decision 4: pure read-only gameplay
## formatting with zero debug-terminal dependency; parsed by TextPanel._parse_place_lines).
static func place_lines(s: GameSession, place_id: String) -> Array:
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty():
		return []
	var qi: Dictionary = Dictionary(p.get("qi", {}))
	if qi.is_empty():
		return []
	var out: Array = []
	var shares_map: Dictionary = Dictionary(qi.get("shares", {}))
	var shares: PackedStringArray = []
	for e in ["moc", "hoa", "tho", "kim", "thuy"]:
		shares.append("%s %d" % [s.gd.element_name(e), int(round(float(shares_map.get(e, 0.0))))])
	var var_text: PackedStringArray = []
	var vars_map: Dictionary = Dictionary(qi.get("variants", {}))
	for v in vars_map:
		var_text.append("%s %.1f" % [str(v), float(vars_map[v])])
	var tile: Array = Array(p.get("tile", [0, 0]))
	var tx: int = int(tile[0]) if tile.size() >= 1 else 0
	var ty: int = int(tile[1]) if tile.size() >= 2 else 0
	var p_dens: float = float(p.get("density", 1.0))
	out.append("  Land: %s (tile %d,%d), land density %.2f, shares %s%s" % [
		str(qi.get("part_biome", "")).replace("_", " "),
		tx, ty,
		float(qi.get("land_density", p_dens)),
		", ".join(shares),
		(", variants " + ", ".join(var_text)) if not var_text.is_empty() else "",
	])
	if p.has("temp_c"):
		out.append("  Climate: %.1f C, %d mm a year" % [float(p.get("temp_c", 0.0)), int(p.get("rain_mm", 0))])
	for item in LandQi.active_layer3(qi):
		var push_d: Dictionary = Dictionary(item.get("push", {}))
		out.append("  Layer 3: %s, density +%.2f%s" % [
			str(item.get("name", "")),
			float(item.get("dD", 0.0)),
			(", pushes " + str(push_d)) if not push_d.is_empty() else "",
		])
	var sh: StatSheet = s.sheet()
	var st: Dictionary = LandQi.stacked_density(
		s.gd, s.player, qi, p_dens,
		sh.total("density_bonus"), sh.total("home_array_density"), sh.total("formation_power_pct")
	)
	var st_lines: Array = Array(st.get("lines", []))
	out.append("  Density for you: %.2f (place %.2f%s); land match for you: x%.3f" % [
		float(st.get("total", p_dens)),
		p_dens,
		(", " + ", ".join(PackedStringArray(st_lines))) if not st_lines.is_empty() else "",
		LandQi.land_match_total(s.player, s.gd, qi),
	])
	var site: Dictionary = Dictionary(p.get("site", {}))
	if not site.is_empty():
		out.append("  Site: %s (%s), reserve %d%%, last season %d units" % [
			str(site.get("resource", "")),
			str(site.get("grade", "")),
			int(round(100.0 * float(site.get("reserve", 0.0)) / maxf(1.0, float(site.get("reserve_max", 1.0))))),
			int(site.get("last_output", 0)),
		])
	return out


## The regions for the map's names and the political map (art bible 7.14; hud.md Map zoom and the political map):
## [{id, name, name_han, centre: [x, y] tile, grid_id (the grid's REGN value), holder_key and holder_name (the holding
## great sect, "" when none)}], every region: names and great sects' holdings are common knowledge (travel-map.md
## rule 14).
static func regions(s: GameSession) -> Array:
	var out: Array = []
	for r in s.db.all("regions"):
		var h: Dictionary = _holder_sect(s, str(r.get("holder", "")))
		var great: bool = str(h.get("kind", "")) == "great"
		out.append({"id": str(r.id), "name": str(r.get("name", "")), "name_han": str(r.get("name_han", "")),
			"centre": Array(r.get("centre_tile", [0, 0])), "grid_id": int(r.get("continent_id", 0)),
			"holder_key": str(h.get("key", "")) if great else "", "holder_name": str(h.get("name", "")) if great else ""})
	return out


## The sect a region's holder names: the holder is the sect's record id once politics runs, its authored key before.
static func _holder_sect(s: GameSession, holder: String) -> Dictionary:
	if holder == "":
		return {}
	var rec: Dictionary = s.db.get_record("sects", holder)
	if not rec.is_empty():
		return rec
	var by_key: Array = s.db.find("sects", func(x): return str(x.get("key", "")) == holder)
	return by_key[0] if not by_key.is_empty() else {}


## A place's authored look, lore and history (assets/data/world_place_lore.json, keyed by the continent place id the
## world record carries): {look, lore, history, special, levels, projects}; {} when the place has none.
## The provinces' records (assets/data/world_provinces.json, branch provinces-v2: land, places, lore and the start
## record; design/ux/province-panel.md). Returns shallow copies enriched with live stats and named main trade good
## metadata when live province records exist (or bake fallback icons otherwise).
static func _as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func provinces(s: GameSession) -> Array:
	if s == null or s.gd == null:
		return []
	var shapes: Array = s.gd.file("world_provinces").get("provinces", [])
	var has_live: bool = s.db != null and s.db.count(Provinces.TABLE) > 0
	var spec_map: Dictionary = {}
	if has_live:
		Provinces.flush_values(s.db)
		spec_map = _world_specialties_cached(s)
	# provinces-runtime Stage 8: the map modes read the live development, goods, population and access (shallow copies)
	var out: Array = []
	for r_v in shapes:
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var live: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(int(r.get("id", 0)))) if has_live else {}
		var c: Dictionary = r.duplicate()
		var r_st_v: Variant = r.get("stats", null)
		var st: Dictionary = (r_st_v as Dictionary).duplicate() if r_st_v is Dictionary else {}
		if live.is_empty():
			_enrich_bake_good_fields(st, s.gd)
		else:
			_live_numbers(st, live, s.gd, spec_map)
		c["stats"] = st
		out.append(c)
	return out


# Canonical trade-good icon path: individual good icon when main_good_item is set, else class icon, else "".
static func _trade_good_icon(good_id: String, good_class: String = "") -> String:
	if good_id != "":
		return "res://assets/icons/trade_goods/%s.png" % good_id
	if good_class != "":
		return "res://assets/icons/trade_goods/class_%s.png" % good_class
	return ""


static func _trade_good_class_icon(good_class: String) -> String:
	return ("res://assets/icons/trade_goods/class_%s.png" % good_class) if good_class != "" else ""


static func _trade_good_display_name(gd: GameData, good_id: String) -> String:
	if good_id == "":
		return ""
	if gd == null:
		return good_id
	var h: Dictionary = gd.herb(good_id)
	if not h.is_empty():
		return str(h.get("name", good_id))
	var m: Dictionary = gd.material(good_id)
	if not m.is_empty():
		return str(m.get("name", good_id))
	return good_id


static func _trade_good_meta(gd: GameData, good_id: String) -> Dictionary:
	var kind: String = WorldEconomy.kind_of(gd, good_id) if gd != null else "ore"
	var good_class: String = WorldEconomy.class_of(gd, good_id) if gd != null else "ore1"
	var h: Dictionary = gd.herb(good_id) if gd != null else {}
	var name_s: String = good_id
	var element_s: String = ""
	var rarity_i: int = 1
	var uval: float = 1.0
	var weight_f: float = 1.0
	if not h.is_empty():
		name_s = str(h.get("name", good_id))
		kind = "herb"
		element_s = str(h.get("element", ""))
		rarity_i = int(h.get("rarity", 1))
		uval = TradeGoods.unit_value(gd, good_id)
		weight_f = float(h.get("weight", 1.0))
	elif gd != null:
		var m: Dictionary = gd.material(good_id)
		if not m.is_empty():
			name_s = str(m.get("name", good_id))
			element_s = str(m.get("element", ""))
			rarity_i = int(m.get("rarity", 1))
			uval = TradeGoods.unit_value(gd, good_id)
			weight_f = float(m.get("weight", 1.0))
	return {
		"id": good_id,
		"name": name_s,
		"kind": kind,
		"good_class": good_class,
		"element": element_s,
		"rarity": rarity_i,
		"unit_value": uval,
		"weight": weight_f,
		"icon": _trade_good_icon(good_id, good_class),
		"class_icon": _trade_good_class_icon(good_class),
	}


# Highest-output individual named trade good ID from a {good_id: value} map, tie-broken deterministically by id.
# When [param class_filter] is non-empty and [param gd] is provided, restricts candidates to goods of that raw class.
static func _top_good_id(val_map: Dictionary, gd: GameData = null, class_filter: String = "") -> String:
	var best_id: String = ""
	var best_v: float = 0.0
	var filter_cls: bool = class_filter != "" and gd != null
	for g_k in val_map:
		var gv: float = float(val_map[g_k])
		if gv <= 0.0:
			continue
		var gs: String = str(g_k)
		if filter_cls and WorldEconomy.class_of(gd, gs) != class_filter:
			continue
		if best_id == "" or gv > best_v + 1e-9 or (absf(gv - best_v) <= 1e-9 and gs < best_id):
			best_id = gs
			best_v = gv
	return best_id


static func _enrich_bake_good_fields(st: Dictionary, gd: GameData) -> void:
	var main_item: String = str(st.get("main_good_item", ""))
	var mg_v: Variant = st.get("main_good", null)
	var mg_cls: String = "" if mg_v == null else str(mg_v)
	st["main_good_item"] = main_item
	st["main_good_item_name"] = _trade_good_display_name(gd, main_item) if main_item != "" else ""
	st["main_good_icon"] = _trade_good_icon(main_item, mg_cls)
	st["main_good_is_specialty"] = false
	st["main_good_output"] = 0.0


# The live numbers a province view and the map modes share: population, capacity, development (built levels plus
# population units, the panel's index), main and secondary goods, named main good item/icon, slots, access,
# infrastructure and usage (F6).
static func _live_numbers(st: Dictionary, live: Dictionary, gd: GameData = null, spec_map: Dictionary = {}) -> void:
	var levels: int = 0
	for b in live.get("buildings", []):
		if str(b.get("state", "")) != "cancelled":
			levels += int(b.get("level", 0))
	st["population"] = snappedf(float(live.get("population", 0.0)), 0.01)
	st["capacity"] = snappedf(float(live.get("capacity", live.get("population", 0.0))), 0.01)
	st["development"] = int(round(float(levels) + float(live.get("population", 0.0))))
	var mg_str: String = str(live.get("main_good", ""))
	st["main_good"] = null if mg_str == "" else mg_str
	st["secondary_goods"] = Array(live.get("secondary_goods", [])).duplicate()
	var pv: Dictionary = _as_dict(live.get("production_value", null))
	var ov: Dictionary = _as_dict(live.get("own_value", null))
	var main_item: String = _top_good_id(pv, gd, mg_str)
	if main_item == "":
		main_item = _top_good_id(ov, gd, mg_str)
	if main_item == "" and mg_str != "":
		main_item = _top_good_id(pv)
		if main_item == "":
			main_item = _top_good_id(ov)
	if main_item == "" and str(st.get("main_good_item", "")) != "":
		main_item = str(st.get("main_good_item", ""))
	var mg_out: float = 0.0
	if main_item != "":
		mg_out = float(pv.get(main_item, 0.0))
		if mg_out <= 0.0:
			mg_out = float(ov.get(main_item, 0.0))
	st["main_good_item"] = main_item
	st["main_good_item_name"] = _trade_good_display_name(gd, main_item) if main_item != "" else ""
	st["main_good_icon"] = _trade_good_icon(main_item, mg_str)
	st["main_good_is_specialty"] = main_item != "" and spec_map.has(main_item)
	st["main_good_output"] = snappedf(mg_out, 0.01)
	st["slots"] = int(live.get("slots", st.get("slots", 0)))
	if str(live.get("kind", "")) == "settlement":
		st["access"] = snappedf(float(live.get("access", 1.0)), 0.001)
		st["infrastructure"] = int(round(float(live.get("infra", 0.0))))
		st["infra_old"] = int(round(maxf(0.0, float(live.get("infra_old", 0.0)))))
		st["usage"] = int(round(float(live.get("usage", 0.0))))


static func _region_production_map(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var by_region: Dictionary = {}
	var prov_regions: Dictionary = {}
	if db.count(Provinces.TABLE) > 0:
		Provinces.flush_values(db)
		for v in db.all(Provinces.TABLE):
			if str(v.get("kind", "")) != "settlement":
				continue
			var rid: String = str(v.get("region_id", ""))
			if rid == "":
				continue
			var pv: Dictionary = _as_dict(v.get("production_value", null))
			if pv.is_empty():
				continue
			prov_regions[rid] = true
			var acc_v: Variant = by_region.get(rid, null)
			var acc: Dictionary = acc_v as Dictionary if acc_v is Dictionary else {}
			for g_k in pv:
				var gv: float = float(pv[g_k])
				if gv > 0.0:
					var gs: String = str(g_k)
					acc[gs] = float(acc.get(gs, 0.0)) + gv
			by_region[rid] = acc
	for r in db.all("regions"):
		var rid: String = str(r.get("id", ""))
		if rid == "" or prov_regions.has(rid):
			continue
		var rpv: Dictionary = _as_dict(r.get("production_value", null))
		if rpv.is_empty():
			continue
		var acc: Dictionary = {}
		for g_k in rpv:
			var gv: float = float(rpv[g_k])
			if gv > 0.0:
				acc[str(g_k)] = gv
		if not acc.is_empty():
			by_region[rid] = acc
	return by_region


static func _world_specialties(gd: GameData, db: WorldDB, by_region_opt: Dictionary = {}) -> Dictionary:
	if gd == null or db == null:
		return {}
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	if econ_cfg.is_empty() or not econ_cfg.has("goods"):
		return {}
	var by_region: Dictionary = by_region_opt if not by_region_opt.is_empty() else _region_production_map(db)
	if by_region.is_empty():
		return {}
	return TradeGoods.specialties(econ_cfg, by_region, TradeGoods.unit_value_map(gd))


# Session-scoped ephemeral cache for world specialties in non-serialized s._read_cache (ADR-0006; zero static vars).
static func _world_specialties_cached(s: GameSession) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {}
	var cached_v: Variant = s._read_cache.get("world_specialties", null)
	if cached_v is Dictionary and int((cached_v as Dictionary).get("rev", -1)) == s.state_revision:
		var data_v: Variant = (cached_v as Dictionary).get("data", null)
		if data_v is Dictionary:
			return data_v as Dictionary
	var spec_map: Dictionary = _world_specialties(s.gd, s.db)
	s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})
	return spec_map


static func _province_good_rows(gd: GameData, src_map: Dictionary, own_map: Dictionary, spec_map: Dictionary, own_only: bool) -> Array[Dictionary]:
	var pairs: Array = []
	for g_k in src_map:
		var gv: float = float(src_map[g_k])
		if gv <= 0.0:
			continue
		pairs.append([str(g_k), gv])
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		var va: float = float(a[1])
		var vb: float = float(b[1])
		if absf(va - vb) > 1e-9:
			return va > vb
		return str(a[0]) < str(b[0])
	)
	var out: Array[Dictionary] = []
	for p in pairs:
		var gid: String = str(p[0])
		var val: float = float(p[1])
		var own_v: float = val if own_only else float(own_map.get(gid, 0.0))
		var wild_v: float = 0.0 if own_only else maxf(0.0, val - own_v)
		var meta: Dictionary = _trade_good_meta(gd, gid)
		var uval: float = maxf(1.0, float(meta.unit_value))
		out.append({
			"id": gid,
			"name": str(meta.name),
			"good_class": str(meta.good_class),
			"kind": str(meta.kind),
			"element": str(meta.element),
			"rarity": int(meta.rarity),
			"value": snappedf(val, 0.01),
			"own_value": snappedf(own_v, 0.01),
			"from_wilds": snappedf(wild_v, 0.01),
			"unit_value": uval,
			"units_est": snappedf(val / uval, 0.01),
			"is_specialty": spec_map.has(gid),
			"icon": str(meta.icon),
			"class_icon": str(meta.class_icon),
		})
	return out


## The province window's view (design/ux/province-panel.md) for province [param province_id]: a copy of its record
## plus region_id, market_id, region_name, holder_name (the region's great sect), lord_name (a minor sect seated
## in the province, Provinces rule 2), place_ids ({continent id: session place id} for the places the player knows,
## the links), art_order (continent ids, seat first, to look for a painting), and rich named trade-good breakdowns
## (main_good_item, main_good_item_name, main_good_icon, production_goods, own_goods, goods_by_class,
## secondary_good_items). {} for an unknown id. A copy.
static func province(s: GameSession, province_id: int) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	var shapes: Array = s.gd.file("world_provinces").get("provinces", [])
	var shape: Dictionary = {}
	if province_id >= 1 and province_id <= shapes.size() and int((shapes[province_id - 1] as Dictionary).get("id", -1)) == province_id:
		shape = shapes[province_id - 1] as Dictionary
	else:
		for r in shapes:
			if int((r as Dictionary).get("id", -1)) == province_id:
				shape = r as Dictionary
				break
	if shape.is_empty():
		return {}
	var rec: Dictionary = shape.duplicate(true)
	var live: Dictionary = s.db.get_record(Provinces.TABLE, Provinces.rid(province_id)) if s.db != null else {}
	var region: Dictionary = {}
	if s.db != null:
		if not live.is_empty() and str(live.get("region_id", "")) != "":
			region = s.db.get_record("regions", str(live.region_id))
		if region.is_empty():
			var want_reg: int = int(rec.get("region", 0))
			for r in s.db.all("regions"):
				if int(r.get("continent_id", -1)) == want_reg:
					region = r
					break
	rec["region_id"] = str(region.get("id", "")) if not region.is_empty() else str(live.get("region_id", ""))
	rec["market_id"] = WorldEconomy.market_of_region(s.db, region) if (s.db != null and not region.is_empty()) else ""
	rec["region_name"] = str(region.get("name", ""))
	var holder: String = str(region.get("holder", ""))
	rec["holder_name"] = str(s.db.get_record("sects", holder).get("name", "")) if (s.db != null and holder != "") else ""
	var by_cid: Dictionary = {}
	if s.db != null:
		if not live.is_empty() and live.has("places"):
			for pid in Array(live["places"]):
				var p: Dictionary = s.db.get_record("places", str(pid))
				if not p.is_empty():
					by_cid[int(p.get("continent_id", -1))] = p
			var sp_id: String = str(live.get("seat_place", ""))
			if sp_id != "":
				var sp: Dictionary = s.db.get_record("places", sp_id)
				if not sp.is_empty():
					by_cid[int(sp.get("continent_id", -1))] = sp
		else:
			for p in s.db.all("places"):
				by_cid[int(p.get("continent_id", -1))] = p
	var ids: Dictionary = {}
	var order: Array = []
	if rec.get("seat_place") != null:
		order.append(int(rec.seat_place))
	rec["lord_name"] = ""
	for q in rec.get("places", []):
		if not q.has("id"):
			continue
		var cid: int = int(q.id)
		order.append(cid)
		var p: Dictionary = by_cid.get(cid, {})
		if p.is_empty():
			continue
		if _shown(s, p):
			ids[str(cid)] = str(p.id)
		if s.db != null and str(p.get("kind", "")) == "minor_seat" and str(p.get("sect_id", "")) != "" and str(rec.lord_name) == "":
			rec["lord_name"] = str(s.db.get_record("sects", str(p.sect_id)).get("name", ""))
	rec["place_ids"] = ids
	rec["art_order"] = order
	# ADR-0008 Stage 1: the live province record replaces the bake for what is live (production by class, goods,
	# population, slots); buildings, infrastructure and access stay the bake's start values until Stages 2 and 6
	if not live.is_empty():
		Provinces.flush_values(s.db)
		var st: Dictionary = rec.get("stats", {})
		var prod := {}
		var live_pcls: Dictionary = _as_dict(live.get("production_class", null))
		for k in live_pcls:
			if float(live_pcls[k]) > 0.05:
				prod[k] = snappedf(float(live_pcls[k]), 0.1)
		st["production"] = prod
		var own := {}
		var raw_own: Dictionary = _as_dict(live.get("own_value", null))
		for g in raw_own:
			var k: String = WorldEconomy.class_of(s.gd, str(g))
			own[k] = float(own.get(k, 0.0)) + float(raw_own[g])
		for k in own.keys():
			own[k] = snappedf(float(own[k]), 0.1)
		st["own_output"] = own
		st["main_good"] = null if str(live.get("main_good", "")) == "" else str(live.main_good)
		st["secondary_goods"] = Array(live.get("secondary_goods", [])).duplicate()
		st["population"] = snappedf(float(live.get("population", 0.0)), 0.01)
		var spec_map: Dictionary = _world_specialties_cached(s)
		_live_numbers(st, live, s.gd, spec_map)   # Stage 8: population, capacity, development, main_good_item/icon, access, infra, usage
		var raw_prod: Dictionary = _as_dict(live.get("production_value", null))
		var eff_prod: Dictionary = raw_prod if not raw_prod.is_empty() else raw_own
		var prod_goods: Array[Dictionary] = _province_good_rows(s.gd, eff_prod, raw_own, spec_map, false)
		var own_goods: Array[Dictionary] = _province_good_rows(s.gd, raw_own, raw_own, spec_map, true)
		var by_cls: Dictionary = {}
		for row in prod_goods:
			var gc: String = str(row.good_class)
			if not by_cls.has(gc):
				var bucket: Array[Dictionary] = []
				by_cls[gc] = bucket
			(by_cls[gc] as Array).append(row.duplicate(true))
		var main_item_id: String = str(st.get("main_good_item", ""))
		var sec_items: Array[Dictionary] = []
		for row in prod_goods:
			if str(row.id) == main_item_id:
				continue
			sec_items.append({
				"id": str(row.id),
				"name": str(row.name),
				"good_class": str(row.good_class),
				"value": float(row.value),
				"icon": str(row.icon),
				"is_specialty": bool(row.is_specialty),
			})
			if sec_items.size() >= 3:
				break
		st["production_goods"] = prod_goods
		st["own_goods"] = own_goods
		st["goods_by_class"] = by_cls
		st["secondary_good_items"] = sec_items
		# Stage 2: the live buildings with their states (the panel lists kind, name and level)
		st["buildings"] = Array(live.get("buildings", [])).filter(func(b): return str(b.get("state", "")) != "cancelled").map(func(b):
			return {"kind": str(b.kind), "name": str(ProvinceBuildings.kind(s.gd, str(b.kind)).get("name", b.kind)),
				"level": int(b.get("level", 0)), "target": int(b.get("target", 0)), "state": str(b.get("state", "active"))})
		st["live"] = true
		# Stage 7: each modifier as its own line with its source (rule 12), and the province's states
		st["modifiers"] = Array(live.get("modifiers", [])).map(func(m):
			var pct: int = int(round(float(m.get("value", 0.0)) * 100.0))
			var what: String = "%s%s %+d %%" % [str(m.get("stat", "")), (" of " + str(m.scope)) if str(m.get("scope", "")) != "" else "", pct]
			var left: String = (" (%d seasons)" % int(m.seasons)) if int(m.get("seasons", -1)) > 0 else ""
			return {"text": what + left, "source": str(m.get("source", "")), "event": str(m.get("event", ""))})
		st["states"] = Array(live.get("states", ["normal"])).duplicate()
		rec["stats"] = st
		rec["orders"] = province_orders(s, province_id)   # Stage 8: what the player could fund here
	else:
		var st_empty: Dictionary = rec.get("stats", {})
		_enrich_bake_good_fields(st_empty, s.gd)
		var empty_prod: Array[Dictionary] = []
		var empty_own: Array[Dictionary] = []
		var empty_sec: Array[Dictionary] = []
		st_empty["production_goods"] = empty_prod
		st_empty["own_goods"] = empty_own
		st_empty["goods_by_class"] = {}
		st_empty["secondary_good_items"] = empty_sec
		rec["stats"] = st_empty
	return rec


static func _build_recipe_herb_index(gd: GameData) -> Dictionary:
	var by_herb: Dictionary = {}   # herb_id -> Array[String]
	var by_elem: Dictionary = {}   # element -> Array of [recipe_idx: int, rname: String]
	if gd == null:
		return {"by_herb": by_herb, "by_elem": by_elem, "ref_min": [1, 2, 3, 4, 4], "tal_min": [1, 2, 3, 4, 4]}
	var r_idx: int = 0
	for r_v in gd.recipes():
		if not (r_v is Dictionary):
			r_idx += 1
			continue
		var r: Dictionary = r_v as Dictionary
		var rname: String = str(r.get("name", r.get("id", "")))
		var direct_herbs: Dictionary = {}
		var elem_set: Dictionary = {}
		var ings_v: Variant = r.get("ingredients", null)
		if ings_v is Array:
			for ing_v in ings_v as Array:
				if not (ing_v is Dictionary):
					continue
				var ing: Dictionary = ing_v as Dictionary
				var h_id: String = str(ing.get("herb", ""))
				if h_id != "":
					direct_herbs[h_id] = true
				var u_id: String = str(ing.get("usual", ""))
				if u_id != "":
					direct_herbs[u_id] = true
				var el_s: String = str(ing.get("element", ""))
				if el_s != "":
					elem_set[el_s] = true
		for hid in direct_herbs:
			var arr_v: Variant = by_herb.get(hid, null)
			var arr: Array
			if arr_v is Array:
				arr = arr_v as Array
			else:
				arr = []
				by_herb[hid] = arr
			if not arr.has(rname):
				arr.append(rname)
		for el_s in elem_set:
			var earr_v: Variant = by_elem.get(el_s, null)
			var earr: Array
			if earr_v is Array:
				earr = earr_v as Array
			else:
				earr = []
				by_elem[el_s] = earr
			earr.append([r_idx, rname])
		r_idx += 1
	return {
		"by_herb": by_herb,
		"by_elem": by_elem,
		"ref_min": Array(gd.file("crafting_refining").get("min_rarity", [1, 2, 3, 4, 4])),
		"tal_min": Array(gd.file("crafting_talismans").get("min_rarity", [1, 2, 3, 4, 4])),
	}


static func _good_crafting_uses(gd: GameData, good_id: String, kind: String, rarity: int, element: String, recipe_index: Dictionary = {}) -> Array[String]:
	var uses: Array[String] = []
	if gd == null:
		return uses
	var idx: Dictionary = recipe_index if not recipe_index.is_empty() else _build_recipe_herb_index(gd)
	if kind == "herb":
		var by_herb: Dictionary = _as_dict(idx.get("by_herb", null))
		var direct_v: Variant = by_herb.get(good_id, null)
		if direct_v is Array and not (direct_v as Array).is_empty():
			for rname in direct_v as Array:
				uses.append(str(rname))
			return uses
		var h: Dictionary = gd.herb(good_id)
		var h_elems_v: Variant = h.get("elements", null)
		var h_elems: Array = h_elems_v as Array if h_elems_v is Array else []
		if h_elems.is_empty() and element != "":
			h_elems = [element]
		var by_elem: Dictionary = _as_dict(idx.get("by_elem", null))
		if h_elems.size() == 1:
			var rows_v: Variant = by_elem.get(str(h_elems[0]), null)
			if rows_v is Array:
				for pair in rows_v as Array:
					var rn: String = str((pair as Array)[1])
					if not uses.has(rn):
						uses.append(rn)
						if uses.size() >= 3:
							break
		elif h_elems.size() > 1:
			var merged: Array = []
			for el_v in h_elems:
				var rows_v: Variant = by_elem.get(str(el_v), null)
				if rows_v is Array:
					merged.append_array(rows_v as Array)
			merged.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
			for pair in merged:
				var rn: String = str((pair as Array)[1])
				if not uses.has(rn):
					uses.append(rn)
					if uses.size() >= 3:
						break
		if uses.is_empty():
			uses.append("Alchemy")
		return uses
	if good_id == "linh_thach_khoang":
		uses.append("Spirit Stone Smelting")
		return uses
	var ref_min: Array = idx.get("ref_min", [1, 2, 3, 4, 4]) as Array
	var ref_max_t: int = 0
	for i in ref_min.size():
		if rarity >= int(ref_min[i]):
			ref_max_t = i + 1
	if ref_max_t == 1:
		uses.append("Artifacts (T1)")
	elif ref_max_t > 1:
		uses.append("Artifacts (T1–T%d)" % ref_max_t)
	var tal_min: Array = idx.get("tal_min", [1, 2, 3, 4, 4]) as Array
	var tal_max_t: int = 0
	for i in tal_min.size():
		if rarity >= int(tal_min[i]):
			tal_max_t = i + 1
	if tal_max_t == 1:
		uses.append("Talismans (T1)")
	elif tal_max_t > 1:
		uses.append("Talismans (T1–T%d)" % tal_max_t)
	if kind == "ore" and (good_id == "huyen_hoang_thach" or element == "tho"):
		uses.append("Formations")
	elif kind == "beast" and (good_id.contains("yeu_dan") or good_id == "yeu_hon_tinh"):
		uses.append("Spirit Beasts & Insects")
	elif kind == "special":
		uses.append("High-Tier Catalysts")
	return uses


## Pure read-only snapshot of the Trade Goods & World Economy ledger (ADR-0006 deep copy, zero mutations,
## safe on null or uninitialized sessions). Returns summary KPIs, all 36 catalogued raw trade goods with
## global output/stock/pricing/top provinces/market prices/crafting uses, all active regional markets with
## specialties/top goods/class prices/trade links, and raw class aggregates (herb1..3, ore1..2, beast1..2,
## special1..2).
static func economy_view(s: GameSession) -> Dictionary:
	var empty_summary := {
		"total_goods": 0,
		"active_goods": 0,
		"specialty_count": 0,
		"market_count": 0,
		"active_links": 0,
		"world_output_lt": 0.0,
		"world_stock_lt": 0.0,
	}
	if s == null:
		var empty_goods: Array[Dictionary] = []
		var empty_markets: Array[Dictionary] = []
		var empty_classes: Array[Dictionary] = []
		return {
			"season": 0,
			"year": 0,
			"player_market_id": "",
			"player_region_id": "",
			"player_region_name": "",
			"summary": empty_summary,
			"goods": empty_goods,
			"markets": empty_markets,
			"classes": empty_classes,
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var season_i: int = s.season
	var year_i: int = s.year
	var player_region_id: String = ""
	var player_region_name: String = ""
	var player_market_id: String = ""
	if db != null and s.player != null and str(s.player.location_id) != "":
		var pl_rec: Dictionary = db.get_record("places", str(s.player.location_id))
		player_region_id = str(pl_rec.get("region_id", ""))
		if player_region_id != "":
			var pr_rec: Dictionary = db.get_record("regions", player_region_id)
			player_region_name = str(pr_rec.get("name", ""))
			player_market_id = WorldEconomy.market_of_region(db, pr_rec)
	if gd == null:
		var empty_goods2: Array[Dictionary] = []
		var empty_markets2: Array[Dictionary] = []
		var empty_classes2: Array[Dictionary] = []
		return {
			"season": season_i,
			"year": year_i,
			"player_market_id": player_market_id,
			"player_region_id": player_region_id,
			"player_region_name": player_region_name,
			"summary": empty_summary,
			"goods": empty_goods2,
			"markets": empty_markets2,
			"classes": empty_classes2,
		}

	# 1. Build the canonical catalogue of all 36 raw trade goods (11 herbs + 25 materials).
	var catalog_ids: Array[String] = []
	var catalog_set: Dictionary = {}
	var catalog_meta: Dictionary = {}
	for h_v in gd.herbs():
		if not (h_v is Dictionary):
			continue
		var hid: String = str((h_v as Dictionary).get("id", ""))
		if hid == "" or catalog_set.has(hid):
			continue
		catalog_set[hid] = true
		catalog_ids.append(hid)
		catalog_meta[hid] = _trade_good_meta(gd, hid)
	for m_v in gd.materials():
		if not (m_v is Dictionary):
			continue
		var mid_g: String = str((m_v as Dictionary).get("id", ""))
		if mid_g == "" or catalog_set.has(mid_g):
			continue
		catalog_set[mid_g] = true
		catalog_ids.append(mid_g)
		catalog_meta[mid_g] = _trade_good_meta(gd, mid_g)

	var kind_order := {"herb": 0, "ore": 1, "beast": 2, "special": 3}
	catalog_ids.sort_custom(func(a: String, b: String) -> bool:
		var ma: Dictionary = catalog_meta[a]
		var mb: Dictionary = catalog_meta[b]
		var ka: int = int(kind_order.get(str(ma.kind), 99))
		var kb: int = int(kind_order.get(str(mb.kind), 99))
		if ka != kb:
			return ka < kb
		var ra: int = int(ma.rarity)
		var rb: int = int(mb.rarity)
		if ra != rb:
			return ra < rb
		return a < b
	)

	var class_list: Array = WorldEconomy.class_ids(gd)
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)

	# 2. Index sects, regions, markets, provinces, production, and specialties from WorldDB.
	var sect_names: Dictionary = {}
	var reg_names: Dictionary = {}
	var reg_holder_names: Dictionary = {}
	var reg_to_market: Dictionary = {}
	var market_recs: Array = []
	var market_by_id: Dictionary = {}
	var market_hub_rid: Dictionary = {}
	var market_reg_name: Dictionary = {}
	var market_holder_name: Dictionary = {}
	var market_prov_count: Dictionary = {}
	var market_settle_acc_sum: Dictionary = {}
	var market_settle_acc_n: Dictionary = {}
	var by_region: Dictionary = {}
	var good_provs: Dictionary = {}   # gid -> Array[Dictionary]

	if db != null:
		for sec in db.all("sects"):
			sect_names[str(sec.get("id", ""))] = str(sec.get("name", ""))
		for reg in db.all("regions"):
			var rid: String = str(reg.get("id", ""))
			reg_names[rid] = str(reg.get("name", ""))
			var h_id: String = str(reg.get("holder", ""))
			reg_holder_names[rid] = str(sect_names.get(h_id, "")) if h_id != "" else ""
		for m_rec in db.all(WorldEconomy.TABLE):
			var mid_s: String = str(m_rec.get("id", ""))
			if not mid_s.begins_with("mk:"):
				continue
			market_recs.append(m_rec)
			market_by_id[mid_s] = m_rec
		market_recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var m_sect: String = str(m_rec.get("sect_id", ""))
			var h_name: String = str(sect_names.get(m_sect, ""))
			market_holder_name[mid_s] = h_name
			var m_regs: Dictionary = _as_dict(m_rec.get("regions", null))
			var hub_rid: String = ""
			var hub_pid: String = str(m_rec.get("hub_place_id", ""))
			if hub_pid != "":
				hub_rid = str(db.get_record("places", hub_pid).get("region_id", ""))
			if hub_rid == "" or (not m_regs.is_empty() and not m_regs.has(hub_rid)):
				var rkeys: Array = m_regs.keys()
				rkeys.sort()
				hub_rid = str(rkeys[0]) if not rkeys.is_empty() else ""
			market_hub_rid[mid_s] = hub_rid
			var r_disp: String = str(reg_names.get(hub_rid, ""))
			market_reg_name[mid_s] = r_disp if r_disp != "" else h_name
			for rid_k in m_regs:
				reg_to_market[str(rid_k)] = mid_s
			market_prov_count[mid_s] = 0
			market_settle_acc_sum[mid_s] = 0.0
			market_settle_acc_n[mid_s] = 0

		# Aggregate province production (settlements only for totals to prevent wild double-counting) and province metadata.
		var prov_regions_populated: Dictionary = {}
		if db.count(Provinces.TABLE) > 0:
			Provinces.flush_values(db)
			for v in db.all(Provinces.TABLE):
				var rid: String = str(v.get("region_id", ""))
				var mid_v: String = str(reg_to_market.get(rid, ""))
				if mid_v != "":
					market_prov_count[mid_v] = int(market_prov_count.get(mid_v, 0)) + 1
				if str(v.get("kind", "")) != "settlement":
					continue
				if mid_v != "":
					market_settle_acc_sum[mid_v] = float(market_settle_acc_sum.get(mid_v, 0.0)) + float(v.get("access", 1.0))
					market_settle_acc_n[mid_v] = int(market_settle_acc_n.get(mid_v, 0)) + 1
				var pv: Dictionary = _as_dict(v.get("production_value", null))
				if pv.is_empty():
					continue
				if rid != "":
					prov_regions_populated[rid] = true
				var mg_str: String = str(v.get("main_good", ""))
				var main_g: String = _top_good_id(pv, gd, mg_str)
				if main_g == "" and mg_str != "":
					var ov: Dictionary = _as_dict(v.get("own_value", null))
					main_g = _top_good_id(ov, gd, mg_str)
				if main_g == "" and mg_str != "":
					main_g = _top_good_id(pv)
				var vid_s: String = str(v.get("id", ""))
				var pid_num: int = int(vid_s.substr(1)) if vid_s.begins_with("v") and vid_s.substr(1).is_valid_int() else 0
				var pname: String = str(v.get("name", vid_s))
				var rname: String = str(reg_names.get(rid, ""))
				var hname: String = str(reg_holder_names.get(rid, ""))
				var reg_acc_v: Variant = by_region.get(rid, null) if rid != "" else null
				var reg_acc: Dictionary = reg_acc_v as Dictionary if reg_acc_v is Dictionary else {}
				for g_k in pv:
					var gid_s: String = str(g_k)
					if not catalog_set.has(gid_s):
						continue
					var gv: float = float(pv[g_k])
					if gv <= 0.0:
						continue
					if rid != "":
						reg_acc[gid_s] = float(reg_acc.get(gid_s, 0.0)) + gv
					if not good_provs.has(gid_s):
						good_provs[gid_s] = []
					(good_provs[gid_s] as Array).append({
						"province_id": pid_num,
						"name": pname,
						"region_name": rname,
						"holder_name": hname,
						"value": gv,
						"is_main_good": gid_s == main_g,
					})
				if rid != "":
					by_region[rid] = reg_acc

		# Fallback to region.production_value for regions without live settlement province production.
		for reg in db.all("regions"):
			var rid: String = str(reg.get("id", ""))
			if rid == "" or prov_regions_populated.has(rid):
				continue
			var rpv: Dictionary = _as_dict(reg.get("production_value", null))
			if rpv.is_empty():
				continue
			var reg_acc: Dictionary = {}
			for g_k in rpv:
				var gid_s: String = str(g_k)
				if not catalog_set.has(gid_s):
					continue
				var gv: float = float(rpv[g_k])
				if gv > 0.0:
					reg_acc[gid_s] = gv
			if not reg_acc.is_empty():
				by_region[rid] = reg_acc

	var spec_map: Dictionary = _world_specialties(gd, db, by_region)
	if db != null:
		s.cache_put("world_specialties", {"rev": s.state_revision, "data": spec_map})

	# 3. Per-good and per-market seasonal output & stock + per-(market, class) scarcity tables.
	var good_world_out: Dictionary = {}
	var good_producing_regs: Dictionary = {}
	var good_top_reg_out: Dictionary = {}
	var good_reg_vals: Dictionary = {}   # gid -> Array[float]
	var market_good_out: Dictionary = {}
	var market_total_out: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		market_good_out[mid_s] = {}
		market_total_out[mid_s] = 0.0
	for rid in by_region:
		var rmap: Dictionary = _as_dict(by_region[rid])
		var mid_r: String = str(reg_to_market.get(rid, ""))
		for gid_s in rmap:
			var gv: float = float(rmap[gid_s])
			if gv <= 0.0:
				continue
			good_world_out[gid_s] = float(good_world_out.get(gid_s, 0.0)) + gv
			good_producing_regs[gid_s] = int(good_producing_regs.get(gid_s, 0)) + 1
			if gv > float(good_top_reg_out.get(gid_s, 0.0)):
				good_top_reg_out[gid_s] = gv
			var rv_arr_v: Variant = good_reg_vals.get(gid_s, null)
			if rv_arr_v is Array:
				(rv_arr_v as Array).append(gv)
			else:
				good_reg_vals[gid_s] = [gv]
			if mid_r != "":
				var mg_d: Dictionary = market_good_out[mid_r]
				mg_d[gid_s] = float(mg_d.get(gid_s, 0.0)) + gv
				market_total_out[mid_r] = float(market_total_out[mid_r]) + gv

	var goods_cfg: Dictionary = _as_dict(econ_cfg.get("goods", null))
	var theta_s: float = float(goods_cfg.get("theta_s", 0.25))

	var wsh_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_world_shares") if db != null else {}
	var scarcity_by_mc: Dictionary = {}   # mid -> {cid -> {good -> sf}}
	var good_world_stock: Dictionary = {}
	var market_total_stock: Dictionary = {}
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		scarcity_by_mc[mid_s] = {}
		var m_stock_tot: float = 0.0
		var m_cls: Dictionary = _as_dict(m_rec.get("classes", null))
		for cid_k in m_cls:
			var cid_s: String = str(cid_k)
			var c_rec: Dictionary = _as_dict(m_cls[cid_k])
			var c_pool: Dictionary = _as_dict(c_rec.get("pool", null))
			for g_k in c_pool:
				var gid_s: String = str(g_k)
				var sv: float = float(c_pool[g_k])
				if sv > 0.0 and catalog_set.has(gid_s):
					good_world_stock[gid_s] = float(good_world_stock.get(gid_s, 0.0)) + sv
					m_stock_tot += sv
			var wsh_c: Dictionary = _as_dict(wsh_rec.get(cid_s, null))
			if not wsh_c.is_empty() and econ_cfg.has("goods"):
				scarcity_by_mc[mid_s][cid_s] = TradeGoods.scarcity(econ_cfg, c_pool, wsh_c, uval_map)
			else:
				scarcity_by_mc[mid_s][cid_s] = {}
		market_total_stock[mid_s] = m_stock_tot

	# 4. Build the 36 goods rows.
	var recipe_index: Dictionary = _build_recipe_herb_index(gd)
	var player_market: Dictionary = _as_dict(market_by_id.get(player_market_id, null))
	var player_market_cls: Dictionary = _as_dict(player_market.get("classes", null)) if not player_market.is_empty() else {}
	var player_reg_pi: Dictionary = _as_dict(db.get_record("regions", player_region_id).get("price_index", null)) if (db != null and player_region_id != "") else {}
	var goods_out: Array[Dictionary] = []
	var active_goods_n: int = 0
	var spec_count_n: int = 0
	var world_output_sum: float = 0.0
	var world_stock_sum: float = 0.0
	var class_out_sum: Dictionary = {}
	var class_stock_sum: Dictionary = {}

	for gid_s in catalog_ids:
		var meta: Dictionary = catalog_meta[gid_s]
		var cid_s: String = str(meta.good_class)
		var uval: float = float(meta.unit_value)
		var w_out: float = float(good_world_out.get(gid_s, 0.0))
		var w_stk: float = float(good_world_stock.get(gid_s, 0.0))
		world_output_sum += w_out
		world_stock_sum += w_stk
		class_out_sum[cid_s] = float(class_out_sum.get(cid_s, 0.0)) + w_out
		class_stock_sum[cid_s] = float(class_stock_sum.get(cid_s, 0.0)) + w_stk
		if w_out > 0.0 or w_stk > 0.0:
			active_goods_n += 1
		var is_spec: bool = spec_map.has(gid_s)
		if is_spec:
			spec_count_n += 1

		var qual_regs_n: int = 0
		if good_top_reg_out.has(gid_s) and econ_cfg.has("goods"):
			var bar_g: float = maxf(float(uval_map.get(gid_s, 1.0)) / 16.0, theta_s * float(good_top_reg_out[gid_s]))
			var rv_list_v: Variant = good_reg_vals.get(gid_s, null)
			if rv_list_v is Array:
				for rv_f in rv_list_v as Array:
					var gvf: float = float(rv_f)
					if gvf >= bar_g and gvf > 0.0:
						qual_regs_n += 1
		var spec_region_names: Array[String] = []
		if is_spec:
			for s_rid in Array(spec_map[gid_s]):
				var s_rname: String = str(reg_names.get(str(s_rid), str(s_rid)))
				if s_rname != "":
					spec_region_names.append(s_rname)

		# Market prices (markets where this good has stock or supply, sorted by unit_price asc).
		var m_prices: Array[Dictionary] = []
		var all_mult_sum: float = 0.0
		var all_mult_n: int = 0
		for m_rec in market_recs:
			var mid_s: String = str(m_rec.id)
			var m_cls: Dictionary = _as_dict(m_rec.get("classes", null))
			var c_rec: Dictionary = _as_dict(m_cls.get(cid_s, null))
			var cls_p: float = float(c_rec.get("p", 1.0))
			var sc_m: Dictionary = _as_dict(scarcity_by_mc.get(mid_s, null))
			var sc_c: Dictionary = _as_dict(sc_m.get(cid_s, null))
			var sf: float = float(sc_c.get(gid_s, 1.0))
			var p_mult: float = cls_p * sf
			all_mult_sum += p_mult
			all_mult_n += 1
			var c_pool: Dictionary = _as_dict(c_rec.get("pool", null))
			var stk: float = float(c_pool.get(gid_s, 0.0))
			var m_gout: Dictionary = _as_dict(market_good_out.get(mid_s, null))
			var sup: float = float(m_gout.get(gid_s, 0.0))
			if stk > 0.0 or sup > 0.0:
				m_prices.append({
					"market_id": mid_s,
					"region_id": str(market_hub_rid.get(mid_s, "")),
					"region_name": str(market_reg_name.get(mid_s, "")),
					"holder_name": str(market_holder_name.get(mid_s, "")),
					"price_mult": snappedf(p_mult, 0.001),
					"scarcity": snappedf(sf, 0.001),
					"unit_price": snappedf(uval * p_mult, 0.1),
					"stock": snappedf(stk, 0.1),
					"supply": snappedf(sup, 0.1),
				})
		m_prices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: float = float(a.unit_price)
			var pb: float = float(b.unit_price)
			if absf(pa - pb) > 1e-6:
				return pa < pb
			return str(a.market_id) < str(b.market_id)
		)

		var avg_mult: float = 1.0
		if not m_prices.is_empty():
			var mp_sum: float = 0.0
			for mp in m_prices:
				mp_sum += float(mp.price_mult)
			avg_mult = mp_sum / float(m_prices.size())
		elif all_mult_n > 0:
			avg_mult = all_mult_sum / float(all_mult_n)

		var local_cls_p: float = 1.0
		var local_sf: float = 1.0
		var local_stk: float = 0.0
		if not player_market.is_empty():
			var pc_rec: Dictionary = _as_dict(player_market_cls.get(cid_s, null))
			local_cls_p = float(player_reg_pi.get(cid_s, float(pc_rec.get("p", 1.0))))
			var pm_sc: Dictionary = _as_dict(scarcity_by_mc.get(player_market_id, null))
			local_sf = float(_as_dict(pm_sc.get(cid_s, null)).get(gid_s, 1.0))
			local_stk = float(_as_dict(pc_rec.get("pool", null)).get(gid_s, 0.0))
		var local_mult: float = local_cls_p * local_sf
		var local_unit_p: float = snappedf(uval * local_mult, 0.1)

		var min_m := {"market_id": "", "region_name": "", "price_mult": 1.0, "unit_price": snappedf(uval, 0.1)}
		var max_m := {"market_id": "", "region_name": "", "price_mult": 1.0, "unit_price": snappedf(uval, 0.1)}
		if not m_prices.is_empty():
			var lo_mp: Dictionary = m_prices[0]
			var hi_mp: Dictionary = m_prices[m_prices.size() - 1]
			min_m = {
				"market_id": str(lo_mp.market_id),
				"region_name": str(lo_mp.region_name),
				"price_mult": float(lo_mp.price_mult),
				"unit_price": float(lo_mp.unit_price),
			}
			max_m = {
				"market_id": str(hi_mp.market_id),
				"region_name": str(hi_mp.region_name),
				"price_mult": float(hi_mp.price_mult),
				"unit_price": float(hi_mp.unit_price),
			}

		var top_p: Array[Dictionary] = []
		if good_provs.has(gid_s):
			var raw_p: Array = good_provs[gid_s]
			raw_p.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var va: float = float(a.value)
				var vb: float = float(b.value)
				if absf(va - vb) > 1e-9:
					return va > vb
				return int(a.province_id) < int(b.province_id)
			)
			for i in mini(6, raw_p.size()):
				var pr: Dictionary = raw_p[i]
				top_p.append({
					"province_id": int(pr.province_id),
					"name": str(pr.name),
					"region_name": str(pr.region_name),
					"holder_name": str(pr.holder_name),
					"value": snappedf(float(pr.value), 0.1),
					"is_main_good": bool(pr.is_main_good),
				})

		goods_out.append({
			"id": gid_s,
			"name": str(meta.name),
			"kind": str(meta.kind),
			"good_class": cid_s,
			"element": str(meta.element),
			"rarity": int(meta.rarity),
			"unit_value": uval,
			"weight": float(meta.weight),
			"icon": str(meta.icon),
			"class_icon": str(meta.class_icon),
			"is_specialty": is_spec,
			"producing_regions": int(good_producing_regs.get(gid_s, 0)),
			"qualifying_regions": qual_regs_n,
			"specialty_region_names": spec_region_names,
			"world_output": snappedf(w_out, 0.1),
			"world_stock": snappedf(w_stk, 0.1),
			"avg_price_mult": snappedf(avg_mult, 0.001),
			"local_price_mult": snappedf(local_mult, 0.001),
			"local_scarcity": snappedf(local_sf, 0.001),
			"local_stock": snappedf(local_stk, 0.1),
			"local_unit_price": local_unit_p,
			"price_breakdown": {
				"base_value": uval,
				"class_price_mult": snappedf(local_cls_p, 0.001),
				"scarcity_factor": snappedf(local_sf, 0.001),
				"local_unit_price": local_unit_p,
			},
			"min_market": min_m,
			"max_market": max_m,
			"top_provinces": top_p,
			"market_prices": m_prices,
			"used_in_crafts": _good_crafting_uses(gd, gid_s, str(meta.kind), int(meta.rarity), str(meta.element), recipe_index),
		})

	# 5. Open trade links & persisted executed directional flows from WorldEconomy._flows().
	var open_links: Array = WorldEconomy.links(gd, db) if db != null else []
	var links_by_market: Dictionary = {}
	for m_rec in market_recs:
		var empty_links: Array[Dictionary] = []
		links_by_market[str(m_rec.id)] = empty_links
	for l_v in open_links:
		if not (l_v is Dictionary):
			continue
		var l: Dictionary = l_v as Dictionary
		var aid: String = str(l.get("a", ""))
		var bid: String = str(l.get("b", ""))
		if not market_by_id.has(aid) or not market_by_id.has(bid):
			continue
		var ab_flow: float = float(l.get("flow_ab", 0.0))
		var ba_flow: float = float(l.get("flow_ba", 0.0))
		var is_array: bool = bool(l.get("array", false))
		var tot_flow: float = snappedf(ab_flow + ba_flow, 0.1)
		var dir_a: String = "balanced"
		var dir_b: String = "balanced"
		if ab_flow > ba_flow * 1.1 and ab_flow > 0.0:
			dir_a = "export"
			dir_b = "import"
		elif ba_flow > ab_flow * 1.1 and ba_flow > 0.0:
			dir_a = "import"
			dir_b = "export"
		(links_by_market[aid] as Array).append({
			"other_market_id": bid,
			"other_region_name": str(market_reg_name.get(bid, "")),
			"flow_lt": tot_flow,
			"direction": dir_a,
			"is_array": is_array,
		})
		(links_by_market[bid] as Array).append({
			"other_market_id": aid,
			"other_region_name": str(market_reg_name.get(aid, "")),
			"flow_lt": tot_flow,
			"direction": dir_b,
			"is_array": is_array,
		})

	# 6. Build markets array sorted by total_output descending.
	var markets_out: Array[Dictionary] = []
	for m_rec in market_recs:
		var mid_s: String = str(m_rec.id)
		var m_regs: Dictionary = _as_dict(m_rec.get("regions", null))
		var m_cls: Dictionary = _as_dict(m_rec.get("classes", null))
		var cls_prices: Dictionary = {}
		var p_sum: float = 0.0
		var p_n: int = 0
		for cid_k in m_cls:
			var pv_c: float = float(_as_dict(m_cls[cid_k]).get("p", 1.0))
			cls_prices[str(cid_k)] = snappedf(pv_c, 0.001)
			p_sum += pv_c
			p_n += 1
		var avg_p: float = (p_sum / float(p_n)) if p_n > 0 else 1.0

		var acc_sum: float = 0.0
		var acc_n: int = 0
		for rid_k in m_regs:
			var rm: Dictionary = _as_dict(m_regs[rid_k])
			if rm.has("acc"):
				acc_sum += float(rm.get("acc", 1.0))
				acc_n += 1
		var avg_acc: float = 1.0
		if acc_n > 0:
			avg_acc = acc_sum / float(acc_n)
		elif int(market_settle_acc_n.get(mid_s, 0)) > 0:
			avg_acc = float(market_settle_acc_sum[mid_s]) / float(market_settle_acc_n[mid_s])

		var m_specs: Array[Dictionary] = []
		for gid_s in catalog_ids:
			if not spec_map.has(gid_s):
				continue
			var spec_regs: Array = Array(spec_map[gid_s])
			var belongs: bool = false
			for s_rid in spec_regs:
				if m_regs.has(str(s_rid)):
					belongs = true
					break
			if belongs:
				var meta: Dictionary = catalog_meta[gid_s]
				m_specs.append({
					"id": gid_s,
					"name": str(meta.name),
					"icon": str(meta.icon),
					"good_class": str(meta.good_class),
				})

		var mg_d: Dictionary = _as_dict(market_good_out.get(mid_s, null))
		var mg_pairs: Array = []
		for gid_s in mg_d:
			var gv: float = float(mg_d[gid_s])
			if gv > 0.0:
				mg_pairs.append([str(gid_s), gv])
		mg_pairs.sort_custom(func(a: Array, b: Array) -> bool:
			var va: float = float(a[1])
			var vb: float = float(b[1])
			if absf(va - vb) > 1e-9:
				return va > vb
			return str(a[0]) < str(b[0])
		)
		var top_g: Array[Dictionary] = []
		for i in mini(5, mg_pairs.size()):
			var gid_s: String = str(mg_pairs[i][0])
			var meta: Dictionary = catalog_meta[gid_s]
			top_g.append({
				"id": gid_s,
				"name": str(meta.name),
				"icon": str(meta.icon),
				"good_class": str(meta.good_class),
				"value": snappedf(float(mg_pairs[i][1]), 0.1),
			})

		var m_links: Array[Dictionary] = []
		if links_by_market.has(mid_s):
			m_links = links_by_market[mid_s]
		m_links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: float = float(a.flow_lt)
			var fb: float = float(b.flow_lt)
			if absf(fa - fb) > 1e-6:
				return fa > fb
			return str(a.other_market_id) < str(b.other_market_id)
		)

		markets_out.append({
			"market_id": mid_s,
			"region_id": str(market_hub_rid.get(mid_s, "")),
			"region_name": str(market_reg_name.get(mid_s, "")),
			"holder_name": str(market_holder_name.get(mid_s, "")),
			"is_player_here": mid_s == player_market_id and player_market_id != "",
			"avg_price_mult": snappedf(avg_p, 0.001),
			"total_output": snappedf(float(market_total_out.get(mid_s, 0.0)), 0.1),
			"total_stock": snappedf(float(market_total_stock.get(mid_s, 0.0)), 0.1),
			"province_count": int(market_prov_count.get(mid_s, 0)),
			"avg_access": snappedf(avg_acc, 0.001),
			"specialties": m_specs,
			"top_goods": top_g,
			"class_prices": cls_prices,
			"links": m_links,
		})

	markets_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: float = float(a.total_output)
		var ob: float = float(b.total_output)
		if absf(oa - ob) > 1e-6:
			return oa > ob
		return str(a.market_id) < str(b.market_id)
	)

	# 7. Build raw good class summaries (herb1..3, ore1..2, beast1..2, special1..2).
	var classes_out: Array[Dictionary] = []
	for cid_v in class_list:
		var cid_s: String = str(cid_v)
		var kind_s: String = WorldEconomy.kind_of_class(cid_s)
		var band_str: String = cid_s.substr(kind_s.length())
		var band_i: int = int(band_str) if band_str.is_valid_int() else 1
		var cp_sum: float = 0.0
		var cp_n: int = 0
		for m_rec in market_recs:
			var m_cls: Dictionary = _as_dict(m_rec.get("classes", null))
			if m_cls.has(cid_s):
				cp_sum += float(_as_dict(m_cls[cid_s]).get("p", 1.0))
				cp_n += 1
		var avg_cp: float = (cp_sum / float(cp_n)) if cp_n > 0 else 1.0
		var loc_cp: float = 1.0
		if not player_market.is_empty():
			var pc_rec: Dictionary = _as_dict(player_market_cls.get(cid_s, null))
			loc_cp = float(player_reg_pi.get(cid_s, float(pc_rec.get("p", 1.0))))
		var c_stk: float = float(class_stock_sum.get(cid_s, 0.0))
		classes_out.append({
			"id": cid_s,
			"kind": kind_s,
			"rarity_band": band_i,
			"icon": _trade_good_class_icon(cid_s),
			"world_output": snappedf(float(class_out_sum.get(cid_s, 0.0)), 0.1),
			"world_stock": snappedf(c_stk, 0.1),
			"avg_price_mult": snappedf(avg_cp, 0.001),
			"local_price_mult": snappedf(loc_cp, 0.001),
		})

	return {
		"season": season_i,
		"year": year_i,
		"player_market_id": player_market_id,
		"player_region_id": player_region_id,
		"player_region_name": player_region_name,
		"summary": {
			"total_goods": catalog_ids.size(),
			"active_goods": active_goods_n,
			"specialty_count": spec_count_n,
			"market_count": markets_out.size(),
			"active_links": open_links.size(),
			"world_output_lt": snappedf(world_output_sum, 0.1),
			"world_stock_lt": snappedf(world_stock_sum, 0.1),
		},
		"goods": goods_out,
		"markets": markets_out,
		"classes": classes_out,
	}


## Formula J's price of home work [param id] at [param level] with the grade's surcharge (Cave Abode F3).
static func _abode_price(gd: GameData, id: String, level: int, g: int) -> Dictionary:
	var c: Dictionary = MapWorks.cost(gd, id, level)
	c["lt"] = int(round(float(c.lt) * CaveAbode.price_mult(gd, g, level)))
	return c


## Provinces Stage 8: what the player could fund in province [param province_id] for their sect now (its candidates
## there: kind, name, level, cost, repair, the player's purse against it). [] with no sect or nothing to order. A copy.
static func province_orders(s: GameSession, province_id: int) -> Array:
	if s.player == null or s.player.sect_id == "" or not s.db.has_record("sects", s.player.sect_id):
		return []
	var sect: Dictionary = s.db.get_record("sects", s.player.sect_id)
	var rid: String = Provinces.rid(province_id)
	return SectWorks.candidates(s.gd, s.db, sect).filter(func(c): return str(c.province) == rid).map(func(c):
		return {"kind": str(c.kind), "name": str(ProvinceBuildings.kind(s.gd, str(c.kind)).get("name", c.kind)), "level": int(c.level),
			"cost": int(ceil(float(c.cost))), "repair": bool(c.get("repair", false)), "affordable": s.player.linh_thach >= int(ceil(float(c.cost)))})


static func place_lore(s: GameSession, place_id: String) -> Dictionary:
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty() or not p.has("continent_id"):
		return {}
	return s.gd.file("world_place_lore").get("places", {}).get(str(int(p.continent_id)), {}).duplicate(true)


## Plain-text display lines for the stand-in character sheet (ADR-0006 Decision 4: pure read-only
## gameplay formatting with zero TerminalViews / TerminalIO dependency).
static func sheet_lines(s: GameSession) -> Array:
	if s == null or s.player == null or s.gd == null:
		return []
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var lines: Array = []
	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var origin: Dictionary = gd.origin(c.origin)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id) if s.db != null else {}
	var layer: int = Ladder.layer_of_level(gd, c.level)
	var lvl_txt: String = "%s L%d%s" % [gd.realm_label(c.realm_index, c.stage), c.level, " (tầng %d)" % layer if layer > 0 else ""]
	lines.append("%s — %s%s" % [c.name, lvl_txt, "" if c.alive else " (đã mất)"])
	var rank_txt: String = (" (%s)" % s.sect_members.rank_name(c.sect_rank)) if (s.sect_members != null and c.sect_rank != "") else ""
	lines.append(" Tuổi %d / %d · Xuất thân %s · Tông môn %s%s · %s" % [
		int(c.age), int(life), str(origin.get("name", c.origin)), str(sect.get("name", "—")),
		rank_txt, "Thiên Định (achievements on)" if c.birth_mode == "thien_dinh" else "Tự Định (casual)",
	])
	lines.append(" ROOT [linh căn]  %s — curve row %d, now x%.2f vs a single root" % [
		c.linh_can.tier_name(gd), c.linh_can.n_eff(gd), CultivationRules.curve_factor(c, gd),
	])
	for e in gd.element_cycle():
		var p: float = c.linh_can.purity(e)
		var val: String = ("%s %s" % [LinhCan.fmt(p), gd.grade_name(p)]) if p > 0.0 else "—"
		lines.append("   %-4s %s" % [gd.element_name(e), val])
	for def in gd.variant_defs():
		if c.linh_can.variants.has(def.id):
			var line_txt: PackedStringArray = []
			for l in c.linh_can.variant_lines(gd, str(def.id)):
				line_txt.append(gd.format_mod(str(l.stat), float(l.value)))
			lines.append("   %s %s (%s) %s" % [gd.element_label(str(def.id)), LinhCan.fmt(c.linh_can.purity(str(def.id))), str(def.get("origin", "")), ", ".join(line_txt)])
	var tp_parts: PackedStringArray = []
	for def in gd.thien_phu_defs():
		var v: float = sh.effective(def.id, c)
		tp_parts.append("%s %d (%s)" % [str(def.name), int(v), gd.grade_name(v)])
	lines.append(" THIÊN PHÚ  " + " · ".join(tp_parts))
	var kh: float = CharacterRules.khi_huyet_max(c, gd, sh).total
	lines.append(" TRẠNG THÁI  Linh lực %.0f · Thần thức %.0f · Khí huyết %.0f/%.0f" % [
		CharacterRules.linh_luc(c, gd, sh).total, CharacterRules.than_thuc(c, gd, sh).total, kh * c.vitality, kh,
	])
	lines.append("             Đan độc %.0f (pills -%d%%) · Tâm ma %.0f (backlash %.0f%%) · Linh thạch %d" % [
		c.dan_doc, int(c.dan_doc), c.tam_ma, CultivationRules.backlash_chance(c, gd, sh).total, c.linh_thach,
	])
	var loc: Dictionary = s.db.get_record("places", c.location_id) if s.db != null else {}
	var rate: float = CultivationRules.rate_per_season(c, gd, s.db, sh, float(loc.get("density", 1.0)), false, loc.get("qi", {})).total
	lines.append(" CÔNG PHÁP   %s · tu vi %.1f per season here" % [str(CongPhap.speed_factor(c, gd).label), rate])
	var skills: PackedStringArray = []
	for k in c.skills.keys():
		skills.append("%s level %d" % [str(k), int(Dictionary(c.skills[k]).get("level", 0))])
	lines.append(" ĐẠO NGHỆ    %s" % (", ".join(skills) if not skills.is_empty() else "none yet"))
	var power: Dictionary = CombatPower.compute(c, gd, s.db, sh)
	lines.append(" CHIẾN LỰC   %.0f = offense %.0f + defense %.0f · extra slots %d/%d" % [
		float(power.total), float(power.offense), float(power.defense), int(power.extra_used), int(power.extra_limit),
	])
	lines.append(" ĐẠO ĐỒ      %d đạo văn open, %d point(s) unspent" % [c.tree_nodes.size(), c.tree_points])
	if not c.perks.is_empty():
		var pk: PackedStringArray = []
		for id in c.perks:
			var p: Dictionary = ProgressionEdges.perk(gd, str(id))
			pk.append("%s — %s" % [str(p.get("name", id)), str(p.get("desc", ""))])
		lines.append(" THIÊN MỆNH  " + "; ".join(pk))
	return lines


## Everything the person window shows about [param person_id] (design/ux/person.md: the player always sees everything),
## as a copy: identity, standing, attitude and band, power number, linh căn, stats, công pháp, traits, ties, where they
## are and their recent history. {} when there is no such person; {"gone": true, ...} for a dead one.
static func person(s: GameSession, person_id: String) -> Dictionary:
	var p: Dictionary = s.db.get_record("people", person_id)
	if p.is_empty():
		return {}
	var gd: GameData = s.gd
	var c := Character.from_dict(p.duplicate(true))
	var sh: StatSheet = s.builds.sheet_of(c) if s.builds != null else null
	var sect: Dictionary = s.db.get_record("sects", str(p.get("sect_id", "")))
	var here_id: String = str(s.player.location_id)
	var at: Dictionary = s.db.get_record("places", str(p.get("location_id", "")))
	var att: int = int(p.get("attitude", 0))
	var out := {
		"id": person_id, "name": str(p.get("name", "")), "gender": str(p.get("gender", "")), "age": float(p.get("age", 0.0)),
		"portrait": portrait_of(s, p),
		"alive": bool(p.get("alive", true)), "death_cause": str(p.get("death_cause", "")), "is_beast": bool(p.get("is_beast", false)),
		"is_player": bool(p.get("is_player", false)), "met": bool(p.get("met_player", false)),
		"realm_label": gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))), "level": int(p.get("level", 1)),
		"archetype": str(gd.archetype(str(p.get("archetype", ""))).get("name", p.get("archetype", ""))),
		"sect": str(sect.get("name", "")), "sect_id": str(p.get("sect_id", "")),
		"rank": s.sect_members.rank_name(str(p.get("sect_rank", ""))) if s.sect_members != null and str(p.get("sect_rank", "")) != "" else "",
		"attitude": att, "band": attitude_band(gd, att),
		"power": str(s.power_of_person(person_id).get("text", "")),
		"linh_can": c.linh_can.describe(gd),
		"place_id": str(p.get("location_id", "")), "place": str(at.get("name", "")), "here": str(p.get("location_id", "")) == here_id,
		"home": str(s.db.get_record("places", str(p.get("home_id", ""))).get("name", "")),
		"stats": [], "techniques": [], "traits": [], "ties": [], "history": [], "talents": [],
	}
	if sh != null:
		out.stats = [
			{"label": "Health (khí huyết)", "value": CharacterRules.khi_huyet_max(c, gd, sh).total},
			{"label": "Linh lực", "value": CharacterRules.linh_luc(c, gd, sh).total},
			{"label": "Thần thức", "value": CharacterRules.than_thuc(c, gd, sh).total},
			{"label": "Vitality", "value": float(p.get("vitality", 1.0))},
		]
	for t in Array(gd.attributes().get("thien_phu", [])):
		if (p.get("thien_phu", {}) as Dictionary).has(str(t.id)):
			out.talents.append({"label": str(t.name), "value": float(p.thien_phu[str(t.id)])})
	var techs: Dictionary = p.get("techniques", {})
	for key in techs:
		var e: Dictionary = techs[key]
		var slot: String = ""
		if str(key) == str(p.get("main_tech", "")):
			slot = "main"
		elif str(key) == str(p.get("second_tech", "")):
			slot = "second"
		elif Array(p.get("aux_tech", [])).has(key):
			slot = "art"
		out.techniques.append({"name": str((e.get("def", {}) as Dictionary).get("name", key)), "slot": slot,
			"layer": int(e.get("layer", 0)), "layers": int((e.get("def", {}) as Dictionary).get("layers", 0))})
	out.techniques.sort_custom(func(a, b): return ["main", "second", "art", ""].find(a.slot) < ["main", "second", "art", ""].find(b.slot))
	out.traits = traits_view(gd, p.get("npc_traits", {}))
	var mine: Array = []
	var other: Array = []
	for t in s.db.all(Ties.TABLE):
		if str(t.a) != person_id and str(t.b) != person_id:
			continue
		var partner: String = str(t.b) if str(t.a) == person_id else str(t.a)
		var kinds: Array = []
		for k in (t.get("pin", {}) as Dictionary):
			kinds.append("master" if k == "su_do" and str(t.pin.su_do) == partner else ("disciple" if k == "su_do" else str(k)))
		if not (t.get("feud", {}) as Dictionary).is_empty():
			kinds.append("feud")
		if not (t.get("soft", {}) as Dictionary).is_empty():
			kinds.append(str(t.soft.get("kind", "")))
		if not (t.get("debt", {}) as Dictionary).is_empty():
			kinds.append("debt")
		if kinds.is_empty():
			continue
		var prec: Dictionary = s.db.get_record("people", partner)
		var row := {"partner_id": partner, "partner": str(prec.get("name", partner)), "kinds": kinds,
			"portrait": portrait_of(s, prec) if not prec.is_empty() else {}}
		(mine if partner == str(s.player.id) else other).append(row)
	out.ties = mine + other.slice(0, 3)
	for e in s.db.events_of(person_id).slice(-5):
		out.history.append(str(e.get("text", "")))
	var can_interact: bool = s.interactions != null and not bool(out.is_player) and bool(out.alive) and not bool(out.is_beast)
	if can_interact:
		var pv: Dictionary = person_verbs(s, person_id)
		out["verbs"] = pv
		out["loans"] = Array(pv.get("open_loans", [])).duplicate(true)
		out["flags"] = Array(pv.get("flags", [])).duplicate(true)
	else:
		out["verbs"] = {}
		out["loans"] = []
		out["flags"] = []
	return out


## Read-only. Current season's focus time spent on timed interactions and remaining focus yield (GDD Rule 4).
## Returns [code]{used, remaining, pct}[/code] as a copy; never mutates session state.
static func season_focus_yield(s: GameSession) -> Dictionary:
	if s == null:
		return {"used": 0.0, "remaining": 1.0, "pct": 100}
	var used: float = clampf(s.season_time_used, 0.0, 1.0)
	var rem: float = InteractionRules.focus_yield_share(used)
	return {
		"used": used,
		"remaining": rem,
		"pct": int(roundf(rem * 100.0)),
	}


## Read-only. Grouped NPC interaction verbs, acceptance breakdowns, picker options, open loans, remembered flags,
## trade preview, and focus-yield state for [param person_id] (NPC Interaction & Dialogue #30 + 19 Trait hooks).
## Returns deep copies only; never mutates [param s], WorldDB, or RNG.
static func person_verbs(s: GameSession, person_id: String) -> Dictionary:
	var fy: Dictionary = season_focus_yield(s)
	var empty_groups: Array = [
		{"id": "social", "label": "Social", "verbs": []},
		{"id": "favour", "label": "Favours", "verbs": []},
		{"id": "conflict", "label": "Conflict", "verbs": []},
		{"id": "bond", "label": "Bonds", "verbs": []},
	]
	var empty_out := {
		"groups": empty_groups,
		"interactions_used": 0,
		"interactions_max": int(InteractionRules.knobs(s.gd).get("interactions_per_person_per_season", 2)) if s != null and s.gd != null else 2,
		"season_time_used": float(fy.used),
		"season_time_left": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"player_stones": s.player.linh_thach if s != null and s.player != null else 0,
		"npc_stones": 0,
		"giftable_items": [],
		"gift_presets": [],
		"teachable_manuals": [],
		"player_sellable": [],
		"open_loans": [],
		"flags": [],
		"trade_preview": {"shown": [], "locked": [], "band": "neutral", "haggled": false},
		"next_evict": {},
	}
	if s == null or s.player == null or s.db == null or s.interactions == null:
		return empty_out
	var npc: Dictionary = s.db.get_record("people", person_id)
	if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
		return empty_out
	s.db.sync_purse(person_id)

	var sh: StatSheet = s.sheet()
	var season_now: int = s.season_index()
	var year_now: int = s.year
	var raw_verbs: Array = s.interactions.list_verbs(s.player, sh, person_id, season_now, year_now, s.season_time_used, s.has_pending_event(), s.knowledge)
	var by_group := {
		"social": [],
		"favour": [],
		"conflict": [],
		"bond": [],
	}
	for raw_v in raw_verbs:
		if not (raw_v is Dictionary):
			continue
		var vc: Dictionary = (raw_v as Dictionary).duplicate(true)
		var gkey: String = str(vc.get("group", "social"))
		if not by_group.has(gkey):
			gkey = "social"
		(by_group[gkey] as Array).append(vc)

	var groups: Array = [
		{"id": "social", "label": "Social", "verbs": by_group["social"]},
		{"id": "favour", "label": "Favours", "verbs": by_group["favour"]},
		{"id": "conflict", "label": "Conflict", "verbs": by_group["conflict"]},
		{"id": "bond", "label": "Bonds", "verbs": by_group["bond"]},
	]

	var flags_dict: Dictionary = InteractionRules.npc_flags(npc)
	var haggled: bool = flags_dict.has("haggled_season") and int(flags_dict.get("haggled_season", -9999)) == season_now
	var pr: float = sh.effective("mi_luc", s.player) - 50.0
	var meta_raw: Dictionary = Dictionary(npc.get("interact_meta", {}))
	var n_gift: int = int(meta_raw.get("gift_year_count", 0)) if int(meta_raw.get("year", -9999)) == year_now else 0

	var giftable: Array = []
	var sellable: Array = []
	var mkt: Market = s.market if s.market != null else Market.new(s.gd, s.db, s.items)
	for it in s.db.items_of(s.player.id):
		var iid: String = str(it.get("id", ""))
		var vchk: Dictionary = mkt.validate_npc_outbound(s.player, s.player.location_id, iid)
		if not bool(vchk.ok):
			continue
		var val: int = maxi(0, s.items.value_of(it)) if s.items != null else int(it.get("value", 0))
		var rar: int = ItemRarity.of(s.gd, it)
		giftable.append({
			"id": iid,
			"name": str(it.get("name", iid)),
			"value": val,
			"rarity": rar,
			"is_natal": bool(vchk.get("is_natal", false)),
			"predicted_delta": InteractionRules.gift_delta(s.gd, val, npc, pr, n_gift),
		})
		if s.market != null:
			var base_b: int = s.market.buy_price(s.player, sh, it, s.player.location_id)
			var base_s: int = s.market.sell_price(s.player, sh, it, s.player.location_id)
			var hp: Dictionary = InteractionRules.haggle_prices(s.gd, base_b, base_s, haggled)
			sellable.append({
				"id": iid,
				"name": str(it.get("name", iid)),
				"sell_price": int(hp.sell),
				"rarity": rar,
				"is_natal": bool(vchk.get("is_natal", false)),
			})

	var gift_presets: Array = []
	for amt in [50, 100, 300]:
		gift_presets.append({
			"stones": amt,
			"delta": InteractionRules.gift_delta(s.gd, amt, npc, pr, n_gift),
		})

	var manuals: Array = []
	for m in InteractionRules.teachable_manuals(s.gd, npc, s.player):
		manuals.append({
			"tech_id": str(m.tech_id),
			"name": str(m.name),
			"layer": int(m.layer),
		})

	var open_loans: Array = []
	for loan in InteractionService.loans_of(s.db, s.player.id, person_id):
		var st: String = str(loan.get("status", ""))
		if st in ["open", "overdue"]:
			var lc: Dictionary = loan.duplicate(true)
			lc["seasons_left"] = int(loan.get("due_season", season_now)) - season_now
			open_loans.append(lc)

	var tr_raw: Dictionary = Market.filter_npc_trade_offer(npc, InteractionRules.trade_items_for(s.gd, s.db, npc))
	var tr_shown: Array = []
	for it in Array(tr_raw.get("shown", [])):
		var price: int = int(it.get("value", 1))
		if s.market != null:
			var bb: int = s.market.buy_price(s.player, sh, it, s.player.location_id)
			var bs: int = s.market.sell_price(s.player, sh, it, s.player.location_id)
			price = int(InteractionRules.haggle_prices(s.gd, bb, bs, haggled).buy)
		tr_shown.append({
			"id": str(it.get("id", "")),
			"name": str(it.get("name", "")),
			"price": price,
			"rarity": ItemRarity.of(s.gd, it),
		})
	var tr_locked: Array = []
	for lk in Array(tr_raw.get("locked", [])):
		var lit: Dictionary = lk.item
		tr_locked.append({
			"id": str(lit.get("id", "")),
			"name": str(lit.get("name", "")),
			"band_needed": str(lk.band_needed),
			"rarity": ItemRarity.of(s.gd, lit),
		})

	var next_evict: Dictionary = {}
	if Ties.enabled(s.gd):
		var rel: Dictionary = relationships(s)
		if rel.get("next_evict") is Dictionary:
			next_evict = (rel.next_evict as Dictionary).duplicate(true)

	return {
		"groups": groups,
		"interactions_used": s.interactions.interactions_used_this_season(person_id, season_now),
		"interactions_max": int(InteractionRules.knobs(s.gd).get("interactions_per_person_per_season", 2)),
		"season_time_used": float(fy.used),
		"season_time_left": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"player_stones": s.player.linh_thach,
		"npc_stones": maxi(0, int(floorf(float(npc.get("linh_thach", 0.0))))),
		"giftable_items": giftable,
		"gift_presets": gift_presets,
		"teachable_manuals": manuals,
		"player_sellable": sellable,
		"open_loans": open_loans,
		"flags": _interaction_flag_rows(flags_dict, season_now),
		"trade_preview": {
			"shown": tr_shown,
			"locked": tr_locked,
			"band": str(tr_raw.get("band", "neutral")),
			"haggled": haggled,
		},
		"next_evict": next_evict,
	}


## Read-only. Everyone the player has met (from [member Character.met_list] and [code]met_player[/code] records),
## as deep copies with attitude, band, location, open loans, and active flags (GDD UI Requirement "The known list").
static func known_people(s: GameSession) -> Array:
	if s == null or s.player == null or s.db == null:
		return []
	var seen := {}
	var ids: Array = []
	for pid in s.player.met_list:
		var sid: String = str(pid)
		if sid != "" and sid != s.player.id and not seen.has(sid):
			seen[sid] = true
			ids.append(sid)
	for rec in s.db.living_raw():
		if not bool(rec.get("alive", true)):
			continue
		var sid: String = str(rec.get("id", ""))
		if sid == "" or sid == s.player.id or seen.has(sid):
			continue
		if bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
			continue
		if bool(rec.get("met_player", false)):
			seen[sid] = true
			ids.append(sid)

	var season_now: int = s.season_index()
	var here_id: String = str(s.player.location_id)
	var out: Array = []
	for sid in ids:
		var p: Dictionary = s.db.get_record("people", str(sid))
		if p.is_empty() or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var att: int = int(p.get("attitude", 0))
		var pid_place: String = str(p.get("location_id", ""))
		var at: Dictionary = s.db.get_record("places", pid_place)
		var loans: Array = []
		for loan in InteractionService.loans_of(s.db, s.player.id, str(sid)):
			if str(loan.get("status", "")) in ["open", "overdue"]:
				var lc: Dictionary = loan.duplicate(true)
				lc["seasons_left"] = int(loan.get("due_season", season_now)) - season_now
				loans.append(lc)
		out.append({
			"id": str(sid),
			"name": str(p.get("name", sid)),
			"alive": bool(p.get("alive", true)),
			"realm_index": int(p.get("realm_index", 0)),
			"realm_label": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
			"attitude": att,
			"band": InteractionRules.attitude_band(s.gd, att),
			"place_id": pid_place,
			"place": str(at.get("name", "")),
			"here": pid_place == here_id,
			"open_loans": loans,
			"flags": _interaction_flag_rows(InteractionRules.npc_flags(p), season_now),
		})
	out.sort_custom(func(a, b):
		if bool(a.alive) != bool(b.alive):
			return bool(a.alive)
		if bool(a.here) != bool(b.here):
			return bool(a.here)
		if int(a.attitude) != int(b.attitude):
			return int(a.attitude) > int(b.attitude)
		return str(a.id) < str(b.id))
	return out


static func _interaction_flag_rows(flags: Dictionary, season_now: int) -> Array:
	const LABELS := {
		"gifted_by": "Received notable gift",
		"taught": "Taught you",
		"owes_loan": "Open loan",
		"owes_loan_overdue": "Overdue loan",
		"threatened_by": "Threatened by you",
		"sparred": "Sparred with you",
		"challenged": "Challenged you",
		"spared_by": "Spared by you",
		"clan_invoked": "Clan name invoked",
		"haggled_season": "Haggled this season",
		"charmed": "Charmed",
		"tempted": "Tempted",
		"counseled_deviation": "Counseled on deviation",
		"grudge": "Holds a grudge",
		"passed_false_clue": "Passed a false clue",
	}
	var out: Array = []
	for k in flags.keys():
		var ks: String = str(k)
		var v: Variant = flags[k]
		if typeof(v) == TYPE_BOOL and not bool(v):
			continue
		if ks == "clan_invoked" and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and int(v) <= season_now:
			continue
		if ks == "haggled_season" and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and int(v) != season_now:
			continue
		out.append({
			"key": ks,
			"value": v,
			"label": str(LABELS.get(ks, ks.replace("_", " ").capitalize())),
		})
	out.sort_custom(func(a, b): return str(a.key) < str(b.key))
	return out


## Everything the character sheet shows about the player (design/ux/character-sheet.md), as a copy, Breakdowns
## included ({total, lines} each, so the window never reads the session on hover). Reads only: no rating record is
## created, nothing in the world changes. {} before a world exists.
##
## [param person_id] another person (user 2026-11-24: one character window for everyone): the same sheet built from
## their record and their build's stat sheet, with no cultivation rate, bottleneck or slot choices (look-only), and a
## "person" block (GameQuery.person: attitude, met, where, home, ties, recent history) for the Interact tab.
## "" or the player's id: the player as before. {gone: true} for an id no longer in the world (a stale history entry;
## the dead keep their record and show as died).
static func character(s: GameSession, person_id: String = "") -> Dictionary:
	if s.player == null:
		return {}
	var is_me: bool = person_id == "" or person_id == s.player.id
	var c: Character = s.player
	var sh: StatSheet = null
	if is_me:
		sh = s.sheet()
	else:
		var rec0: Dictionary = s.db.get_record("people", person_id)
		if rec0.is_empty():   # a history entry about someone no longer in the world: the window says so
			return {"gone": true, "id": person_id, "is_player": false}
		if s.builds == null:
			return {}
		c = Character.from_dict(rec0.duplicate(true))
		sh = s.builds.sheet_of(c)
	var gd: GameData = s.gd
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)
	var bd := func(b: Breakdown) -> Dictionary: return {"total": b.total, "lines": Array(b.lines())}
	var life: Breakdown = CultivationRules.lifespan(c, gd, sh)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	var res: Dictionary = resources(s) if is_me else {"power": int(s.power_of_person(c.id).get("value", -1)),
		"provisional": bool(s.power_of_person(c.id).get("provisional", false)), "held": false}
	var req: float = CultivationRules.level_requirement(c, gd)
	var rate: Dictionary = breakdown(s, "rate") if is_me else {}
	var layer: int = Ladder.layer_of_level(gd, c.level)
	var edge_on: bool = is_me and s.edge
	var has_next_gate: bool = edge_on and c.realm_index >= 0 and c.realm_index < gd.realms().size() - 1
	var gate_bonus_pp: float = ProgressionEdges.protagonist_gate_bonus(gd, c.realm_index) if has_next_gate else 0.0
	var cd_limit: int = ProgressionEdges.co_duyen_limit(gd, c.realm_index) if has_next_gate else 0
	var cd_left: int = maxi(0, cd_limit - int(s.co_duyen_used.get(c.realm_index, 0))) if has_next_gate else 0
	var out := {
		"id": c.id, "name": c.name, "alive": c.alive, "death_cause": c.death_cause, "is_player": is_me,
		"realm_label": gd.realm_label(c.realm_index, c.stage), "level": c.level, "layer": layer,
		# the record's cast_key (Character.to_dict drops it): a named character wears their own painting, never a type
		# face (fixed 2026-11-26, world-depth Stage 7 screenshots)
		"portrait": portrait_of(s, c.to_dict().merged({"cast_key": str(s.db.get_record("people", c.id).get("cast_key", ""))}, true)),
		"gender": c.gender, "traits": traits_view(gd, c.npc_traits, icon_cache),
		"sect": str(sect.get("name", "")), "rank": s.sect_members.rank_name(c.sect_rank) if s.sect_members != null and c.sect_rank != "" else "",
		"age": c.age, "lifespan": life.total, "power": int(res.get("power", -1)), "provisional": bool(res.get("provisional", false)),
		"event_waiting": s.has_pending_event(),
		"cultivation": {"tu_vi": c.tu_vi, "requirement": req, "rate": float(rate.get("total", 0.0)),
			"seasons_to_next": ceili((req - c.tu_vi) / float(rate.total)) if float(rate.get("total", 0.0)) > 0.0 and req > c.tu_vi else -1,
			"held": bool(res.get("held", false)), "top": c.realm_index >= gd.realms().size() - 1 and CultivationRules.is_capped(c, gd),
			"bottleneck": {}},
		"roots": {"tier": c.linh_can.tier_name(gd), "speed": CultivationRules.curve_factor(c, gd), "elements": [], "variants": []},
		"talents": [], "vitals": [], "combat": [], "slots": [], "known": [], "speed_label": "", "gear": [], "crafts": [],
		"dao_do": {"open": c.tree_nodes.size(), "unspent": c.tree_points},
		"fate": {
			"origin": str(gd.origin(c.origin).get("name", c.origin)),
			"background": c.background,
			"birth_mode": c.birth_mode,
			"perks": [],
			"edge_on": edge_on,
			"gate_bonus_pp": gate_bonus_pp,
			"co_duyen_left": cd_left,
			"co_duyen_limit": cd_limit,
		},
		"breakdowns": {"rate": rate, "lifespan": bd.call(life)},
	}
	if not is_me:
		out["person"] = person(s, c.id)
	for e in gd.element_cycle():
		var p: float = c.linh_can.purity(e)
		out.roots.elements.append({"id": str(e), "name": gd.element_name(e), "purity": p, "grade": gd.grade_name(p) if p > 0.0 else "",
			"role": str(gd.element(e).get("role_desc", ""))})
	for def in gd.variant_defs():
		if c.linh_can.variants.has(def.id):
			var parts: Array = []
			for l in c.linh_can.variant_lines(gd, str(def.id)):
				parts.append(gd.format_mod(str(l.stat), float(l.value)))
			out.roots.variants.append({"id": str(def.id), "name": gd.element_label(str(def.id)), "purity": c.linh_can.purity(str(def.id)),
				"origin": str(def.get("origin", "")), "lines": parts})
	for def in gd.thien_phu_defs():
		var base_v: int = c.base_stat(def.id)
		var base_g: String = gd.grade_name(float(base_v))
		var eff_v: float = sh.effective(def.id, c)
		var eff_g: String = gd.grade_name(eff_v)
		var tiers: Array = NpcTraits.talent_tier_sources(gd, {"npc_traits": c.npc_traits}, str(def.id))
		var grade_display: String = format_talent_grade(eff_g, base_g, tiers)
		out.talents.append({
			"id": str(def.id), "name": str(def.name), "value": eff_v, "base": base_v,
			"grade": eff_g, "base_grade": base_g, "grade_display": grade_display,
			"talent_tiers": tiers, "bonus": int(roundf(eff_v)) - base_v,
		})
		out.breakdowns["talent:" + str(def.id)] = bd.call(sh.explain_thien_phu(def.id, c, def.name))
	var kh: Breakdown = CharacterRules.khi_huyet_max(c, gd, sh)
	var ll: Breakdown = CharacterRules.linh_luc(c, gd, sh)
	var tt: Breakdown = CharacterRules.than_thuc(c, gd, sh)
	var bl: Breakdown = CultivationRules.backlash_chance(c, gd, sh)
	var dd: Breakdown = CharacterRules.dan_doc_decay(c, gd, sh)
	out.breakdowns["health"] = bd.call(kh)
	out.breakdowns["linh_luc"] = bd.call(ll)
	out.breakdowns["than_thuc"] = bd.call(tt)
	out.breakdowns["backlash"] = bd.call(bl)
	out.breakdowns["dan_doc"] = bd.call(dd)
	out.vitals = [
		{"key": "health", "label": "Health (khí huyết)", "value": kh.total * c.vitality, "max": kh.total},
		{"key": "linh_luc", "label": "Linh lực", "value": ll.total},
		{"key": "than_thuc", "label": "Thần thức", "value": tt.total},
		{"key": "vitality", "label": "Vitality", "value": c.vitality * 100.0, "unit": "%"},
		{"key": "dan_doc", "label": "Pill toxicity (đan độc)", "value": c.dan_doc, "note": "pills −%d %%" % int(c.dan_doc)},
		{"key": "backlash", "label": "Heart demon (tâm ma)", "value": c.tam_ma, "note": "backlash %.0f %%" % bl.total},
	]
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	if prof != null:
		Diagrams.compile_read(gd, s.db, c, prof, sh)   # the sheet's fighter carries its formation (reservation, arts)
		out.combat = [
			{"key": "ward_pts", "label": "Ward points", "value": prof.ward_pts}, {"key": "ward_layer", "label": "Ward layer", "value": prof.ward_layer},
			{"key": "body_shield", "label": "Body shield share", "value": prof.body_shield}, {"key": "block", "label": "Block", "value": prof.block},
			{"key": "evade", "label": "Evade", "value": prof.evade}, {"key": "crit", "label": "Critical chance", "value": prof.crit},
			{"key": "crit_mult", "label": "Critical multiplier", "value": prof.crit_mult}, {"key": "soul_res", "label": "Soul resistance", "value": prof.soul_res},
			{"key": "hregen", "label": "Health regeneration", "value": prof.hregen},
		]
		var resist: Dictionary = prof.resist
		for k in resist:
			out.combat.append({"key": "resist:" + str(k), "label": "Resistance: " + str(k), "value": float(resist[k])})
	# Công pháp slots (Realms rule 14; CongPhap.set_slot): main, second (with the capability), two arts.
	var has_second: bool = c.has_capability(int(gd.cong_phap_file().second_main_capability))
	var slot_rows: Array = [["main", 0, c.main_tech]]
	if has_second:
		slot_rows.append(["second", 0, c.second_tech])
	for i in c.aux_tech.size():
		slot_rows.append(["aux", i, str(c.aux_tech[i])])
	var tech_view := func(key: String) -> Dictionary:
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty():
			return {}
		var d: Dictionary = e.def
		var nxt: int = int(e.layer) + 1
		return {"key": key, "name": str(d.get("name", key)), "kind": str(d.get("tech_kind", "")), "layer": int(e.layer), "layers": int(d.get("layers", 0)),
			"mastery": float(e.get("mastery", 0.0)), "next_cost": CongPhap.layer_cost(gd, d, nxt, c.realm_index) if nxt <= int(d.get("layers", 0)) else -1.0,
			"gated": nxt <= int(d.get("layers", 0)) and CongPhap.gated(c, nxt), "usable": CongPhap.usable(c, d),
			"elements": Array(d.get("elements", d.get("names", []))).duplicate(), "id": str(d.get("tech_id", d.get("id", ""))),
			"icon": tech_icon(d, icon_cache)}
	for row in slot_rows:
		out.slots.append({"slot": row[0], "index": row[1], "tech": tech_view.call(str(row[2]))})
	for key in c.techniques:
		var tv: Dictionary = tech_view.call(str(key))
		tv["slotted"] = c.main_tech == key or c.second_tech == key or c.aux_tech.has(key)
		out.known.append(tv)
	out.speed_label = "%s = x%.2f" % [CongPhap.speed_factor(c, gd).label, float(CongPhap.speed_factor(c, gd).mult)]
	# Gear: the equipped pieces and where EquipSlots puts them.
	var placed: Dictionary = EquipSlots.assign(c, gd, s.db, sh)
	var equipped_named_ids: Array = _equipped_named_ids(s.db, placed)
	var now_s: int = Ties.now(s.db) if s.db != null else 0
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	for iid in c.equipped:
		var it: Dictionary = s.db.get_record("items", str(iid))
		if it.is_empty():
			continue
		var is_unslotted: bool = Array(placed.unslotted).has(iid)
		var slot: String = "unslotted" if is_unslotted else str(placed.slot_of.get(iid, ""))
		var is_natal: bool = str(iid) == c.natal_item_id
		var nat_eff: int = 0
		if is_natal:
			if c.is_player:
				nat_eff = c.natal_seasons
			else:
				nat_eff = c.natal_base_seasons if c.natal_paused else BuildGenerator.natal_seasons_eff(c, now_s)
		var nurture_yrs: int = int(nat_eff / spy) if is_natal else 0
		var icon_path: String = item_icon(it, icon_cache)
		var card: Dictionary = ItemCard.build(gd, it, {
			"linh_can": c.linh_can,
			"equipped": true,
			"slot": "" if is_unslotted else slot,
			"unslotted": is_unslotted,
			"is_natal": is_natal,
			"natal_seasons": nat_eff if is_natal else 0,
			"natal_paused": c.natal_paused if is_natal else false,
			"nurtured_years": nurture_yrs,
			"equipped_named_ids": equipped_named_ids,
			"value": s.items.value_of(it),
			"icon": icon_path,
			"art_icon_fn": art_icon_fn,
		})
		out.gear.append({
			"id": str(iid),
			"name": str(it.get("name", iid)),
			"slot": slot,
			"rarity": ItemRarity.of(gd, it),
			"text": s.items.describe(it),
			"icon": icon_path,
			"card": card,
		})
	for k in c.skills:
		out.crafts.append({"id": str(k), "level": int(c.skills[k].get("level", 0))})
	for pid in c.perks:
		var pk: Dictionary = ProgressionEdges.perk(gd, str(pid))
		out.fate.perks.append({"id": str(pid), "name": str(pk.get("name", pid)), "text": str(pk.get("desc", ""))})
	# The bottleneck block (canh-gioi.md UI Requirements), only at great perfection, and only the player's.
	if is_me and CultivationRules.at_great_perfection(c, gd) and c.realm_index < gd.realms().size() - 1:
		var odds: Dictionary = Advisor.breakthrough_odds(s)
		var cond: Dictionary = odds.get("condition", {})
		var bar_cost: float = Ladder.bar_cost(gd, c.realm_index)
		out.cultivation.bottleneck = {"tu_vi": c.tu_vi, "bar_cost": bar_cost, "full": CultivationRules.at_bottleneck(c, gd),
			"condition": str(cond.get("text", "")), "condition_met": bool(cond.get("met", true)),
			"pill": str(odds.pill.get("name", "")) if not (odds.pill as Dictionary).is_empty() else "",
			"pill_quality": int(odds.pill.get("quality", 0)) if not (odds.pill as Dictionary).is_empty() else -1,
			"talisman": "used" if c.talisman_used else ("held" if s.talisman_available() else "none"),
			"chance": float(odds.chance), "backlash": bl.total,
			"bare_attempts": c.bare_attempts, "bare_cap": int(gd.ladder().get("bare_attempt_cap", 0)),
			"tribulation": tribulation_preview(s)}
		if odds.get("breakdown") != null:
			out.breakdowns["breakthrough"] = bd.call(odds.breakdown)
	if is_me:   # the Combat tab's formation editor (design/ux/diagram-editor.md)
		out["formations"] = formations(s)
	return out


## The inventory window's view (design/ux/inventory.md): every item the player owns (planted herbs excepted) with its
## kind, rarity, text, equipped slot, the slots it fits and what it would displace, a comparison with the equipped
## piece, and its verbs (the session's item commands: equip, unequip, nurture, use_item, learn). A copy; reads only.
static func inventory(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(c, gd, s.db, sh)
	var equipped_named_ids: Array = _equipped_named_ids(s.db, placed)
	var base_total: int = 0
	var holders: Dictionary = {}   # base slot -> [item ids in it]
	for slot in EquipSlots.base_slot_names(gd):
		base_total += EquipSlots.base_slot_size(gd, str(slot))
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)
	var out := {"stones": c.linh_thach, "items": [],
		"gear": {"base_used": Array(placed.base).size(), "base_total": base_total, "extra_used": Array(placed.extra).size(),
			"extra_limit": int(placed.limit), "unslotted": Array(placed.unslotted).size()}}
	for it in s.db.items_of(c.id):
		var kind: String = str(it.get("kind", ""))
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		var iid: String = str(it.id)
		var equipped: bool = c.equipped.has(iid)
		var is_unslotted: bool = equipped and Array(placed.unslotted).has(iid)
		var compare_other: Dictionary = {}
		var compare_slot: String = ""
		var row := {"id": iid, "kind": kind, "name": str(it.get("name", iid)), "rarity": ItemRarity.of(gd, it),
			"text": s.items.describe(it), "qty": int(it.get("qty", 1)), "equipped": equipped, "slot": "", "known": false,
			"fact": "", "fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": item_icon(it, icon_cache)}
		match kind:
			"artifact":
				row.fact = "ATK %d · DEF %d" % [int(float(it.get("attack", 0.0))), int(float(it.get("defense", 0.0)))]
				if equipped:
					row.slot = "unslotted" if is_unslotted else str(placed.slot_of.get(iid, ""))
					row.verbs = [{"id": "unequip", "label": "Unequip", "reason": ""}, {"id": "nurture", "label": "Nurture", "reason": ""}]
				else:
					for slot in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
						if not EquipSlots.fits(gd, it, str(slot)):
							continue
						row.fits.append(str(slot))
						if holders.has(str(slot)) and Array(holders[slot]).size() >= EquipSlots.base_slot_size(gd, str(slot)) and not Array(holders[slot]).is_empty():
							row.displaces[str(slot)] = str(s.db.get_record("items", str(holders[slot][0])).get("name", ""))
					row.verbs = [{"id": "equip", "label": "Equip…", "reason": "" if not Array(row.fits).is_empty() else "it fits no slot"}]
					# comparison (Item tooltip pattern): the piece in the first fitting base slot that is taken
					for slot in row.fits:
						if holders.has(slot) and not Array(holders[slot]).is_empty():
							var other: Dictionary = s.db.get_record("items", str(holders[slot][0]))
							compare_other = other
							compare_slot = str(slot)
							row.compare = [{"label": "ATK", "mine": float(it.get("attack", 0.0)), "equipped": float(other.get("attack", 0.0)), "against": str(other.get("name", ""))},
								{"label": "DEF", "mine": float(it.get("defense", 0.0)), "equipped": float(other.get("defense", 0.0)), "against": str(other.get("name", ""))}]
							break
			"diagram_manual":   # a formation manual: reading it teaches the formation (Formations rule 8)
				var drec: Dictionary = Diagrams.record_of(gd, str(it.get("diagram_id", "")))
				row.known = c.known_diagrams.any(func(k): return str(k.id) == str(it.get("diagram_id", "")))
				row.fact = "formation · grade %d · %d nodes" % [int(drec.get("grade", 0)), Array(drec.get("nodes", [])).size()] + (" · known" if row.known else "")
				row.text = str(drec.get("idea", ""))
				row.verbs = [{"id": "learn", "label": "Read", "reason": "you already know it" if row.known else ""}]
			"cong_phap":
				row.known = c.techniques.has(str(it.get("tech_id", "")))
				row.fact = "%s · %d layers" % [str(it.get("tech_kind", "")), int(it.get("layers", 0))] + (" · known" if row.known else "")
				row.verbs = [{"id": "learn", "label": "Read", "reason": "you already know it" if row.known else ""}]
			"pill":
				row.fact = "x%d · phẩm %d" % [int(it.get("qty", 1)), int(it.get("quality", 0))]
				row.verbs = [{"id": "use_item", "label": "Eat", "reason": "", "confirm": true}]
			"treasure":
				row.fact = str(gd.treasure(str(it.get("template", ""))).get("desc", ""))
				row.verbs = [{"id": "use_item", "label": "Use", "reason": "", "confirm": true}]
			"talisman":
				row.fact = "x%d · used automatically" % int(it.get("qty", 1))
			"herb":
				row.fact = "%s · %.1f năm" % [gd.element_name(str(it.get("element", ""))), float(it.get("age", 0.0))]
			"material":
				row.fact = "x%d" % int(it.get("qty", 1))
		var is_natal_row: bool = iid == c.natal_item_id
		var card_ctx: Dictionary = {
			"linh_can": c.linh_can,
			"equipped": equipped,
			"slot": "" if is_unslotted else str(row.slot),
			"unslotted": is_unslotted,
			"known": bool(row.known),
			"is_natal": is_natal_row,
			"natal_seasons": c.natal_seasons if is_natal_row else 0,
			"natal_paused": c.natal_paused if is_natal_row else false,
			"nurtured_years": int(c.natal_seasons / 4) if is_natal_row else 0,
			"equipped_named_ids": equipped_named_ids,
			"value": s.items.value_of(it),
			"icon": str(row.icon),
			"art_icon_fn": art_icon_fn,
		}
		if not compare_other.is_empty():
			card_ctx["compare_against"] = compare_other
			card_ctx["compare_slot"] = compare_slot
		row["card"] = ItemCard.build(gd, it, card_ctx)
		out.items.append(row)
	# Projected read-only Consigned Auction rows (0 carried weight, market.md Rule 10 Ch. 2C & AC-MK-11c).
	var consigned_lots: Array = _MarketAuctions.consigned_lots_of(s.db, c.id)
	out["consigned_count"] = consigned_lots.size()
	for cl in consigned_lots:
		var cit: Dictionary = cl.item
		var ciid: String = str(cl.item_id)
		var ckind: String = str(cit.get("kind", ""))
		var cicon: String = item_icon(cit, icon_cache)
		var crow := {
			"id": ciid,
			"kind": ckind,
			"name": str(cit.get("name", ciid)),
			"rarity": ItemRarity.of(gd, cit),
			"text": s.items.describe(cit),
			"qty": maxi(1, int(cit.get("qty", 1))),
			"equipped": false,
			"slot": "",
			"known": false,
			"consigned": true,
			"carried_wt": 0.0,
			"auction_id": str(cl.auction_id),
			"place_id": str(cl.place_id),
			"place_name": str(cl.place_name),
			"fire_season": int(cl.fire_season),
			"reserve": int(cl.reserve),
			"reserved_listing_fee": int(cl.reserved_listing_fee),
			"fact": "Consigned · %s (reserve %d)" % [str(cl.place_name), int(cl.reserve)],
			"fits": [],
			"displaces": {},
			"compare": [],
			"verbs": [],
			"icon": cicon,
			"card": ItemCard.build(gd, cit, {
				"linh_can": c.linh_can,
				"equipped": false,
				"slot": "",
				"unslotted": false,
				"known": false,
				"equipped_named_ids": equipped_named_ids,
				"value": s.items.value_of(cit),
				"icon": cicon,
				"art_icon_fn": art_icon_fn,
			}),
		}
		out.items.append(crow)
	# the equipment panel (weak-point review 2026-11-24: "no equipment shown"): each base slot with its size and what
	# sits in it, then the extra slots
	out["slots"] = []
	for slot in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
		var size: int = int(placed.limit) if str(slot) == EquipSlots.EXTRA else EquipSlots.base_slot_size(gd, str(slot))
		var held: Array = []
		for iid in placed.slot_of:
			if str(placed.slot_of[iid]) == str(slot):
				var it2: Dictionary = s.db.get_record("items", str(iid))
				var is_unslotted2: bool = Array(placed.unslotted).has(iid)
				var icon2: String = item_icon(it2, icon_cache)
				var is_natal2: bool = str(iid) == c.natal_item_id
				var card2: Dictionary = ItemCard.build(gd, it2, {
					"linh_can": c.linh_can,
					"equipped": true,
					"slot": "" if is_unslotted2 else str(slot),
					"unslotted": is_unslotted2,
					"is_natal": is_natal2,
					"natal_seasons": c.natal_seasons if is_natal2 else 0,
					"natal_paused": c.natal_paused if is_natal2 else false,
					"nurtured_years": int(c.natal_seasons / 4) if is_natal2 else 0,
					"equipped_named_ids": equipped_named_ids,
					"value": s.items.value_of(it2),
					"icon": icon2,
					"art_icon_fn": art_icon_fn,
				})
				held.append({
					"id": str(iid),
					"name": str(it2.get("name", iid)),
					"icon": icon2,
					"rarity": ItemRarity.of(gd, it2),
					"text": s.items.describe(it2),
					"card": card2,
				})
		out.slots.append({"slot": str(slot), "size": size, "items": held})
	return out


## The relationships page's view (design/ux/relationships-page.md; npc-relationships.md UI Requirements): every tie
## record of the player with its kinds, strengths (0-100), bands, directions, causes and inherited marks; the cap, the
## held and outside-cap counts, the room left and the record rule 7 would evict next; then the people met with no tie.
## Built from Ties' read functions (they never write, GDD rule 3). A copy.
static func relationships(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null or not Ties.enabled(s.gd):
		return {} if c == null else {"cap": 0, "held": 0, "outside_cap": 0, "room": 0, "next_evict": {}, "ties": [], "met": [], "off": true}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var pid: String = c.id
	var cfgd: Dictionary = Ties.cfg(gd)
	var now: int = Ties.now(db)
	var band := func(st: int) -> String:
		var v: int = int(ceil(float(st) / 100.0))
		return "" if v <= 0 else ("faint" if v <= 33 else ("firm" if v <= 66 else "deep"))
	var person := func(id: String) -> Dictionary:
		var p: Dictionary = db.get_record("people", id)
		var at: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		return {"partner_id": id, "partner": str(p.get("name", id)), "alive": bool(p.get("alive", true)),
			"realm": gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))) if not p.is_empty() else "",
			"place": str(at.get("name", "")), "attitude": int(p.get("attitude", 0)), "band_word": attitude_band(gd, int(p.get("attitude", 0))),
			"sect": str(db.get_record("sects", str(p.get("sect_id", ""))).get("name", "")), "portrait": portrait_of(s, p) if not p.is_empty() else {}}
	var ties: Array = []
	var outside: int = 0
	var partners: Dictionary = {}
	for rec in db.ties_of(pid):
		var other: String = str(rec.b) if str(rec.a) == pid else str(rec.a)
		partners[other] = true
		if str(rec.get("outside_cap", "")) == pid:
			outside += 1
		var row: Dictionary = person.call(other)
		var kinds: Array = []
		for k in (rec.get("pin", {}) as Dictionary):
			var kk: String = str(k)
			if kk == "su_do":
				kk = "master" if str(rec.pin.su_do) == other else "disciple"
			kinds.append({"kind": kk, "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""})
		for holder in (rec.get("feud", {}) as Dictionary):
			var f: Dictionary = rec.feud[holder]
			kinds.append({"kind": "feud", "strength": -1, "band": "", "direction": "toward_them" if str(holder) == pid else "toward_you",
				"inherited": bool(f.get("inherited", false)), "cause": str(f.get("cause", ""))})
		var soft: Dictionary = rec.get("soft", {})
		if not soft.is_empty():
			if str(soft.get("kind", "")) == "enmity":
				for holder in (soft.get("dir", {}) as Dictionary):
					var sv: int = Ties.soft_s(cfgd, rec, str(holder), now)
					kinds.append({"kind": "enmity", "strength": int(ceil(sv / 100.0)), "band": band.call(sv),
						"direction": "toward_them" if str(holder) == pid else "toward_you", "inherited": bool(soft.dir[holder].get("inherited", false)),
						"cause": str(soft.dir[holder].get("cause", ""))})
			else:
				var sv2: int = Ties.soft_s(cfgd, rec, pid, now)
				kinds.append({"kind": str(soft.kind), "strength": int(ceil(sv2 / 100.0)), "band": band.call(sv2), "direction": "",
					"inherited": false, "cause": str(soft.get("cause", ""))})
		var debt: Dictionary = rec.get("debt", {})
		if not debt.is_empty():
			var dv: int = Ties.debt_s(cfgd, rec, now)
			kinds.append({"kind": "debt", "strength": int(ceil(dv / 100.0)), "band": band.call(dv),
				"direction": "you_owe" if str(debt.get("debtor", "")) == pid else "they_owe", "inherited": bool(debt.get("inherited", false)),
				"cause": str(debt.get("cause", ""))})
		row["kinds"] = kinds
		row["group"] = "pinned" if not (rec.get("pin", {}) as Dictionary).is_empty() else ("feud" if not (rec.get("feud", {}) as Dictionary).is_empty() else "soft")
		row["favour"] = str(db.get_record("people", str(rec.get("favour", ""))).get("name", "")) if str(rec.get("favour", "")) != "" else ""
		if row.favour != "":
			# rule 15c's favour block; the call-in's state (awaiting, presented, accepted) is not stored in the record yet
			var sib: Dictionary = db.get_record("people", other)
			row["favour_info"] = {"state": "awaiting", "recorded": false, "refuse_delta": int(cfgd.get("delta", {}).get("refuse_delta", 30)),
				"cost": Ties.favour_cost(gd, int(sib.get("realm_index", 0))), "call_seasons": int(cfgd.get("favour_call_seasons", 4))}
		row["strength"] = int(Ties.evict_s(cfgd, rec, now) / 100.0)
		ties.append(row)
	var room: Variant = Ties.room(gd, db, pid, 1 << 30, now)
	var next_evict: Dictionary = {}
	if room is Array and not (room as Array).is_empty():
		var r0: Dictionary = room[0]
		var o0: String = str(r0.b) if str(r0.a) == pid else str(r0.a)
		var soft0: Dictionary = r0.get("soft", {})
		next_evict = {"partner_id": o0, "partner": str(db.get_record("people", o0).get("name", o0)),
			"kind": str(soft0.get("kind", "debt")) if not soft0.is_empty() else "debt", "band": band.call(Ties.evict_s(cfgd, r0, now))}
	var met: Array = []
	for p in db.find("people", func(q): return bool(q.get("met_player", false)) and not bool(q.get("is_player", false))):
		if partners.has(str(p.id)):
			continue
		var m: Dictionary = person.call(str(p.id))
		met.append({"id": str(p.id), "name": m.partner, "realm": m.realm, "place": m.place, "attitude": m.attitude, "band_word": m.band_word, "alive": m.alive,
			"sect": m.sect, "portrait": m.portrait})
	var soft_used: int = Ties.soft_only(db, pid).size()
	var soft_limit: int = Ties.soft_limit(gd, db, pid)
	return {"cap": Ties.cap(gd, db, pid), "held": db.ties_of(pid).size() - outside, "outside_cap": outside,
		"soft_used": soft_used, "soft_limit": soft_limit, "room": maxi(0, soft_limit - soft_used),
		"next_evict": next_evict if soft_used >= soft_limit else {}, "ties": ties, "met": met}


## The rankings window's view (design/ux/rankings.md; power-rankings.md rule 9): [param which] a realm index 0-4, or
## "top" for the Vấn Đỉnh Bảng (Nguyên Anh and Hóa Thần together). Rows are ordered as rule 9 orders them (rating,
## rated fights, age, id; Provisional mixed in by their estimate, user 2026-11-24) but each person is read with RatingService.peek_person, which never
## writes: no panel runs, nobody is marked Stale, no record is created (ADR-0006 decision 1). {on: false} when Power
## Rankings is off.
static func rankings(s: GameSession, which: Variant) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	if not s.ratings_on():
		return {"on": false, "realm": c.realm_index, "player_realm": c.realm_index}
	var which_s: String = str(which)
	var is_top: bool = which_s == "top"
	var target_realm: int = -1 if is_top else clampi(int(which), 0, 4)
	var db: WorldDB = s.db
	var b: Dictionary = s.last_rating_batch
	var ratings_sum: float = 0.0
	var ratings_prev_cnt: int = 0
	for rrec in db.all(RatingService.TABLE):
		ratings_sum += float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
		if rrec.has("prev"):
			ratings_prev_cnt += 1
			ratings_sum += float(rrec["prev"])
	var cache_slot: String = "rankings:" + which_s
	var cache_key: Array = [
		s.state_revision,
		which_s,
		s.season_index(),
		c.realm_index,
		c.level,
		c.stage,
		db.count(RatingService.TABLE),
		ratings_prev_cnt,
		ratings_sum,
		int(b.get("panels", 0)),
		int(b.get("pair_fights", 0)),
	]
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var realms: Array = RatingService.TOP_REALMS.duplicate() if is_top else [target_realm]
	var title: String = "Vấn Đỉnh Bảng" if is_top else str(gd.realm(target_realm).get("name", ""))
	var ratings_svc: RatingService = s.ratings
	var ladder: RatingLadder = ratings_svc.ladder

	# Pre-cache sect name + portrait dress for all ~61 sects, realm names/lifespans/labels, and provisional (base, power).
	var sect_name_map: Dictionary = {}
	var sect_dress_map: Dictionary = {}
	for sec in db.all("sects"):
		var sid: String = str(sec.id)
		sect_name_map[sid] = str(sec.get("name", ""))
		sect_dress_map[sid] = str(sec.get("key", "")) if str(sec.get("kind", "")) == "great" else "minor_" + str(sec.get("alignment", "trung"))
	var realm_names: PackedStringArray = PackedStringArray()
	var realm_lifespans: PackedFloat64Array = PackedFloat64Array()
	realm_names.resize(5)
	realm_lifespans.resize(5)
	for ri_i in 5:
		var rd: Dictionary = gd.realm(ri_i)
		realm_names[ri_i] = str(rd.get("name", ""))
		realm_lifespans[ri_i] = maxf(1.0, float(rd.get("lifespan", 120.0)))
	var stage_labels: Dictionary = {}
	var prov_cache: Dictionary = {}   # ri * 16 + stage -> [base, power]

	var me: Dictionary = c.to_dict()
	var cid: String = c.id
	var sort_tuples: Array = []   # [rating, n, age, id_len, id_str, row_dict]
	var any_prev: bool = false
	var any_prev_diff: bool = false
	for p in db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.id)
		var is_me: bool = pid == cid
		if bool(p.get("is_player", false)) and not is_me:
			continue
		var src: Dictionary = me if is_me else p   # the player as they are now (GameSession.power_of_person)
		var ri: int = int(src.get("realm_index", 0))
		if is_top:
			if ri != 3 and ri != 4:
				continue
		elif ri != target_realm:
			continue
		var stored: Dictionary = db.get_record(RatingService.TABLE, pid)
		var st_i: int = int(src.get("stage", 0))
		var r: float
		var base_v: float
		var off_v: float
		var pwr_v: int
		var state_s: String
		if stored.is_empty():
			var pk: int = ri * 16 + st_i
			var pc_v: Variant = prov_cache.get(pk)
			if pc_v != null:
				base_v = float((pc_v as Array)[0])
				pwr_v = int((pc_v as Array)[1])
			else:
				base_v = snappedf(ladder.provisional(ri, st_i, gd), 0.1)
				pwr_v = ladder.power_number(base_v)
				prov_cache[pk] = [base_v, pwr_v]
			off_v = 0.0
			r = base_v
			state_s = RatingService.PROVISIONAL
		else:
			var st_raw: String = str(stored.state)
			if st_raw == RatingService.GONE:
				continue
			if st_raw == RatingService.PROVISIONAL or int(stored.realm) != ri:
				var pk2: int = ri * 16 + st_i
				var pc_v2: Variant = prov_cache.get(pk2)
				if pc_v2 != null:
					base_v = float((pc_v2 as Array)[0])
				else:
					base_v = snappedf(ladder.provisional(ri, st_i, gd), 0.1)
					prov_cache[pk2] = [base_v, ladder.power_number(base_v)]
				off_v = float(stored.offset)
				state_s = RatingService.PROVISIONAL
				if is_me:
					r = float(stored.base) + off_v
					pwr_v = ladder.power_number(r)
				elif off_v == 0.0:
					r = base_v
					pwr_v = int((prov_cache[pk2] as Array)[1])
				else:
					r = base_v + off_v
					pwr_v = ladder.power_number(r)
			else:
				var rec: Dictionary = ratings_svc.peek_person(src)
				state_s = str(rec.state)
				if state_s == RatingService.GONE:
					continue
				base_v = float(rec.base)
				off_v = float(rec.offset)
				r = (float(stored.base) + float(stored.offset)) if is_me else (base_v + off_v)
				pwr_v = ladder.power_number(r)
		var sect_id: String = str(src.get("sect_id", ""))
		var stage_k: int = ri * 16 + st_i
		var stage_lbl: Variant = stage_labels.get(stage_k)
		if stage_lbl == null:
			stage_lbl = gd.realm_label(ri, st_i)
			stage_labels[stage_k] = stage_lbl
		var ri_c: int = clampi(ri, 0, 4)
		var age_v: float = float(src.get("age", 0.0))
		var frac: float = age_v / realm_lifespans[ri_c]
		var look: String = "youth" if frac < 0.3 else ("elder" if frac > 0.75 else "prime")
		var dress: String = str(sect_dress_map.get(sect_id, "loose")) if sect_id != "" else "loose"
		var n_v: int = int(stored.get("n", 0)) if not stored.is_empty() else 0
		var has_p: bool = (not stored.is_empty()) and stored.has("prev")
		if has_p:
			any_prev = true
		var prev_v: float = float(stored["prev"]) if has_p else r
		if prev_v != r:
			any_prev_diff = true
		var prev_r: int = int(stored.get("prev_realm", -1)) if not stored.is_empty() else -1
		var row: Dictionary = {
			"id": pid, "name": str(src.get("name", pid)), "sect": str(sect_name_map.get(sect_id, "")),
			"stage": str(stage_lbl), "rating": r,
			"realm": realm_names[ri_c],
			"base": base_v, "offset": off_v, "power": pwr_v, "state": state_s,
			"n": n_v, "age": age_v, "you": is_me,
			"prev": prev_v, "prev_realm": prev_r, "has_prev": has_p,
			"portrait": {
				"id": pid, "cast": str(p.get("cast_key", "")),
				"sex": "f" if str(src.get("gender", "male")) == "female" else "m",
				"look": look, "dress": dress, "tier": "high" if ri >= 2 else "low", "alive": true,
			},
		}
		sort_tuples.append([r, n_v, age_v, pid.length(), pid, row])

	sort_tuples.sort_custom(func(x: Array, y: Array) -> bool:
		if x[0] != y[0]:
			return x[0] > y[0]
		if x[1] != y[1]:
			return x[1] > y[1]
		if x[2] != y[2]:
			return x[2] > y[2]
		if x[3] != y[3]:
			return x[3] < y[3]
		return x[4] < y[4])

	var n_rows: int = sort_tuples.size()
	var rows: Array = []
	rows.resize(n_rows)
	var mine: int = 0
	for i in n_rows:
		var row: Dictionary = sort_tuples[i][5]
		row["rank"] = i + 1
		if bool(row.you):
			mine = i + 1
		rows[i] = row

	if not any_prev:
		for i in n_rows:
			var row: Dictionary = rows[i]
			row["new"] = false
			row["move"] = 0
	elif not any_prev_diff:
		for i in n_rows:
			var x: Dictionary = rows[i]
			var pr: int = int(x.prev_realm)
			var in_r: bool = (pr == 3 or pr == 4) if is_top else (pr == target_realm)
			x["new"] = bool(x.has_prev) and not in_r
			x["move"] = 0
	else:
		var before_tuples: Array = []
		before_tuples.resize(n_rows)
		for i in n_rows:
			var t: Array = sort_tuples[i]
			var row: Dictionary = t[5]
			before_tuples[i] = [float(row.prev), t[1], t[2], t[3], t[4], row]
		before_tuples.sort_custom(func(x: Array, y: Array) -> bool:
			if x[0] != y[0]:
				return x[0] > y[0]
			if x[1] != y[1]:
				return x[1] > y[1]
			if x[2] != y[2]:
				return x[2] > y[2]
			if x[3] != y[3]:
				return x[3] < y[3]
			return x[4] < y[4])
		for i in n_rows:
			var x: Dictionary = before_tuples[i][5]
			var pr: int = int(x.prev_realm)
			var in_r: bool = (pr == 3 or pr == 4) if is_top else (pr == target_realm)
			var is_new: bool = bool(x.has_prev) and not in_r
			x["new"] = is_new
			x["move"] = 0 if is_new else (i + 1) - int(x.rank)

	var out: Dictionary = {
		"on": true, "which": which_s, "title": title, "realms": realms, "player_realm": c.realm_index, "total": n_rows,
		"player_rank": mine, "rows": rows,
		"last_batch": {} if b.is_empty() else {"panels": int(b.get("panels", 0)), "queued": int(b.get("queued", 0)),
			"panel_fights": int(b.get("panel_fights", 0)), "pair_fights": int(b.get("pair_fights", 0))},
	}
	s.cache_put(cache_slot, {"key": cache_key, "data": out})
	return out.duplicate(true)


## The sect window's view (design/ux/sect-window.md; sects.md rules 19-22): [param sect_id] "" for the player's sect,
## or the sect seated at the player's place when they have none. mode: member (the player's own), loose (no sect),
## other (another sect). Built with SectMembers' pure reads (standing, contribution, promotion_needs, can_join), never
## record(), which creates a record. A copy.
static func sect(s: GameSession, sect_id: String = "") -> Dictionary:
	var c: Character = s.player
	if c == null or s.sect_members == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sm: SectMembers = s.sect_members
	var here: Dictionary = db.get_record("places", c.location_id)
	var here_sect: String = str(here.get("sect_id", ""))
	var sid: String = sect_id if sect_id != "" else (c.sect_id if c.sect_id != "" else here_sect)
	var mode: String = "member" if sid != "" and sid == c.sect_id else ("loose" if c.sect_id == "" and sect_id == "" else "other")
	var view_sect := func(rec: Dictionary) -> Dictionary:
		if rec.is_empty():
			return {}
		var seat: Dictionary = db.get_record("places", str(rec.get("hq_place_id", "")))
		var head: Dictionary = db.get_record("people", str(rec.get("leader_id", "")))
		var liege: Dictionary = db.get_record("sects", str(rec.get("lord_id", "")))
		var held: Array = []
		for r in db.all("regions"):
			if str(r.get("holder", "")) == str(rec.id):
				held.append(str(r.get("name", "")))
		return {"id": str(rec.id), "name": str(rec.get("name", "")), "name_han": str(rec.get("name_han", "")), "gloss": str(rec.get("gloss", "")),
			"kind": str(rec.get("kind", "")), "alignment_name": str(rec.get("alignment_name", "")), "specialty": str(rec.get("specialty", "")),
			"specialty_name": str(gd.archetype(str(rec.get("specialty", ""))).get("name", rec.get("specialty", ""))),
			"status": str(rec.get("status", "active")), "founded_year": int(rec.get("founded_year", 0)), "fell_year": int(rec.get("fell_year", 0)),
			"cause": str(rec.get("cause", "")), "seat": {"id": str(seat.get("id", "")), "name": str(seat.get("name", ""))},
			"region": str(db.get_record("regions", str(rec.get("region_id", ""))).get("name", "")),
			"head": {"id": str(head.get("id", "")), "name": str(head.get("name", "")),
				"realm_label": gd.realm_label(int(head.get("realm_index", 0)), int(head.get("stage", 0))) if not head.is_empty() else "",
				"portrait": portrait_of(s, head) if not head.is_empty() else {}},
			"seat_art": int(seat.get("continent_id", -1)), "notables": _sect_notables(s, rec),
			"lore": str(place_lore(s, str(seat.get("id", ""))).get("look", "")),
			"members": Array(rec.get("members", [])).size(),
			"treasury": int(rec.get("treasury", 0)), "levels": Dictionary(rec.get("levels", {})).duplicate(true), "regions": held,
			"liege": {"id": str(liege.get("id", "")), "name": str(liege.get("name", ""))}}
	var srec: Dictionary = db.get_record("sects", sid)
	var out := {"mode": mode, "sect": view_sect.call(srec), "in_sect": c.sect_id != "", "event_waiting": s.has_pending_event(),
		"you": {}, "ladder": [], "next": {}, "join": {}, "others": [], "great": []}
	# what the sect teaches (Formations rule 8, sects_teaching.json; user 2026-11-24): each formation with the rank it
	# needs, its contribution and whether the player can learn it now
	out["teaching"] = []   # shown before joining too: what a sect teaches helps choose one
	for t in Diagrams.taught_at(gd, str(srec.get("key", ""))):
		var drec: Dictionary = Diagrams.record_of(gd, str(t.id))
		if drec.is_empty():
			continue
		var chk: Dictionary = s.sect_teach_check(str(t.id)) if mode == "member" else 			{"ok": false, "cost": Diagrams.learn_cost(gd, int(drec.get("grade", 0))), "reason": "Join %s to learn it (from the %s)." % [str(srec.get("name", "")), sm.rank_name(str(t.rank))]}
		out.teaching.append({"id": str(t.id), "name": str(drec.name), "name_vi": str(drec.get("name_vi", "")), "grade": int(drec.get("grade", 0)),
			"rank": str(t.rank), "rank_name": sm.rank_name(str(t.rank)), "cost": int(chk.cost), "ok": bool(chk.ok), "reason": str(chk.reason),
			"known": c.known_diagrams.any(func(k): return str(k.id) == str(t.id)), "idea": str(drec.get("idea", "")),
			"view": diagram_view(gd, c, drec, int(drec.get("max_level", 1)), [], {}, int(drec.get("max_level", 1)))})
	if mode == "member":
		out.you = {"rank": c.sect_rank, "rank_name": sm.rank_name(c.sect_rank), "contribution": sm.contribution(sid, c.id),
			"standing": sm.standing(sid, c.id), "hostile": sm.hostile(sid, c.id)}
		for r in Array(gd.world_gen().sects.rank_ladder):
			out.ladder.append({"rank": str(r), "name": sm.rank_name(str(r)), "current": str(r) == c.sect_rank})
		var need: Dictionary = sm.promotion_needs(c)
		var gate: Dictionary = need.get("gate", {})
		var g: Array = []
		if not gate.is_empty():
			g.append({"label": "realm", "have": gd.realm(c.realm_index).name, "need": gd.realm(int(gate.realm)).name, "met": c.realm_index >= int(gate.realm)})
			g.append({"label": "contribution", "have": sm.contribution(sid, c.id), "need": int(gate.contribution), "met": sm.contribution(sid, c.id) >= int(gate.contribution)})
			g.append({"label": "standing", "have": int(sm.standing(sid, c.id)), "need": int(float(gate.standing)), "met": sm.standing(sid, c.id) >= float(gate.standing)})
		# the leave preview (rule 22, F10): what each way of leaving does, as the session's leave_sect does it
		var dcfg: Dictionary = sm.config().get("desertion", {})
		var st0: float = sm.standing(sid, c.id)
		var after: float = minf(st0 + SectMembers.standing_step(st0, float(dcfg.get("fall", -40))), float(dcfg.get("ceiling", -30)))
		out["leave_preview"] = {"standing_now": st0, "desert_standing": after, "desert_hostile": after <= float(sm.config().get("hostile_threshold", -30)),
			"hostile_threshold": float(sm.config().get("hostile_threshold", -30))}
		out.next = {"rank": str(need.get("rank", "")), "rank_name": sm.rank_name(str(need.get("rank", ""))) if str(need.get("rank", "")) != "" else "",
			"gate": g, "reachable": not gate.is_empty(), "top": str(need.get("rank", "")) == "", "missing": Array(need.get("missing", [])),
			"cost": int(gate.get("contribution", 0))}
	if c.sect_id == "" and not srec.is_empty():
		var cj: Dictionary = sm.can_join(c, srec)
		out.join = {"here": str(srec.get("hq_place_id", "")) == c.location_id, "ok": bool(cj.ok), "reasons": Array(cj.reasons),
			"standing": sm.standing(sid, c.id)}
	for rec in db.all(SectMembers.TABLE):
		if str(rec.person) == c.id and str(rec.sect) != c.sect_id and float(rec.standing) != 0.0:
			out.others.append({"id": str(rec.sect), "name": str(db.get_record("sects", str(rec.sect)).get("name", rec.sect)),
				"standing": float(rec.standing), "hostile": sm.hostile(str(rec.sect), c.id)})
	if c.sect_id == "":
		for rec in db.all("sects"):
			if str(rec.get("kind", "")) == "great" and str(rec.get("status", "active")) == "active":
				var seat: Dictionary = db.get_record("places", str(rec.get("hq_place_id", "")))
				var seat_id: String = str(seat.get("id", ""))
				var spec: String = str(rec.get("specialty", ""))
				out.great.append({
					"id": str(rec.id),
					"name": str(rec.get("name", "")),
					"seat": str(seat.get("name", "")),
					"region": str(db.get_record("regions", str(rec.get("region_id", ""))).get("name", "")),
					"alignment": str(rec.get("alignment_name", "")),
					"seat_id": seat_id,
					"seat_art": int(seat.get("continent_id", -1)),
					"name_han": str(rec.get("name_han", "")),
					"specialty_name": str(gd.archetype(spec).get("name", spec)),
					"members": Array(rec.get("members", [])).size(),
					"here": seat_id == c.location_id,
				})
	return out


## The abode screen's view (design/ux/abode-screen.md; cave-abode.md rule 13 and UI Requirements): the player's home
## (cave abode or residence) with grade, slots, upkeep, the next grade, each work's level, effective level, gain and
## state, the clamp lines, the home-work catalogue with costs and the ceiling at this grade; residences for rent at the
## current place and a claimable abode here. Built with CaveAbode and MapWorks reads, which never write. A copy.
static func abode(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var home: Dictionary = db.get_record("places", c.home_id)
	var qi: Dictionary = home.get("qi", {})
	var rec: Dictionary = CaveAbode.home_rec(qi, c.id) if not qi.is_empty() else {}
	var here_p: Dictionary = db.get_record("places", c.location_id)
	var out := {"has_home": not rec.is_empty(), "here": c.location_id == c.home_id and not rec.is_empty(),
		"home_place": {"id": str(home.get("id", "")), "name": str(home.get("name", "")), "art": int(home.get("continent_id", -1))},
		"at": str(here_p.get("name", "")),
		"event_waiting": s.has_pending_event(), "works": [], "clamps": [], "catalogue": [], "rent": [], "claim": {}, "density": {}}
	if not rec.is_empty():
		var g: int = CaveAbode.grade_of(rec)
		var is_ab: bool = CaveAbode.is_abode(rec)
		out["kind"] = "abode" if is_ab else "residence"
		out["grade"] = g
		out["slots"] = CaveAbode.slots(gd, g)
		out["used"] = CaveAbode.used(qi, c)
		out["upkeep"] = CaveAbode.grade_upkeep(gd, g, c.realm_index, c.linh_can.purity("tho")) if is_ab else 0
		out["rent_paid"] = int(rec.get("rent", 0)) if not is_ab and not bool(rec.get("own", false)) and not bool(rec.get("origin", false)) else 0
		out["origin"] = bool(rec.get("origin", false))
		out["pending"] = int(rec.get("pending", 0))
		out["unpaid"] = int(rec.get("unpaid", 0))
		out["next"] = {} if not is_ab or g >= 5 else {"grade": g + 1, "cost": CaveAbode.grade_cost(gd, g + 1, c.realm_index),
			"slots": CaveAbode.slots(gd, g + 1), "realm_ok": g + 1 <= CaveAbode.top_grade(gd, c.realm_index)}
		var dormant: Array = rec.get("dormant", [])
		for k in rec.get("order", []):
			var id: String = str(k).substr(2)
			var is_w: bool = str(k).begins_with("w:")
			var lv: int = int(qi.get("layer1", {}).get(c.id, {}).get(id, {}).get("level", 0)) if is_w else int(c.formations.get(id, 0))
			var d: Dictionary = MapWorks.work(gd, id) if is_w else CaveAbode._formation_def(gd, id)
			# no highest level since 2026-11-24 (user decision): a work's "max" is 0 (none), an array's its Tran Phap cap
			var wmax: int = int(d.get("max", 0)) if is_w else s.formations.max_level(c, id)
			var eff: int = CaveAbode.eff_level(gd, qi, c.id, str(k), lv, wmax)
			var stat: String = str(d.get("stat", ""))
			var gp_cut: Variant = _gp_tu_linh_upkeep_cut(s, c.home_id) if (not is_w and id == "tu_linh") else null
			out.works.append({"key": str(k), "id": id, "kind": "work" if is_w else "array", "name": str(d.get("name", id)), "level": lv, "max": wmax,
				"eff": eff, "dormant": dormant.has(k), "stat": stat, "share": stat == "share",
				"gain": gd.format_mod("density_bonus" if stat == "density" else stat, float(d.get("per_level", 0.0)) * eff) if eff > 0 and stat != "" else "",
				"upkeep": int(d.get("upkeep", 0)) if str(d.get("kind", "")) == "upkept" else 0,
				"element": str(qi.get("layer1", {}).get(c.id, {}).get(id, {}).get("element", "")),
				"free_level": CaveAbode.free_level(gd, g), "surcharge": CaveAbode.price_mult(gd, g, lv + 1),
				"next_cost": _abode_price(gd, id, lv + 1, g) if is_w else {},
				"gp_upkeep_cut": gp_cut})
		var dens: Dictionary = MapWorks.density(gd, qi, c, 0, sh.total("home_array_density"), sh.total("formation_power_pct"))
		# the total is the density the player cultivates at there (place_density: the place plus density_bonus, Formula B's
		# stack); the works' own layer and its clamp lines come from MapWorks.density
		out.density = {"total": s.place_density(c.home_id), "works": float(dens.get("total", 0.0)),
			"lines": Array(dens.get("lines", [])).map(func(l): return str(l))}
		for l in out.density.lines:
			if str(l).contains("clamped"):
				out.clamps.append(str(l))
		var held: Array = CaveAbode.held(qi, c)
		for id in MapWorks.cfg(gd).works:
			var w: Dictionary = MapWorks.work(gd, str(id))
			if int(w.get("layer", 0)) != 1 or held.has("w:%s" % id):
				continue
			var ok: Dictionary = CaveAbode.can_raise(gd, qi, c, "w:%s" % id, 1, 0)
			out.catalogue.append({"id": str(id), "name": str(w.get("name", id)), "stat": str(w.stat), "per_level": float(w.per_level),
				"gain": gd.format_mod("density_bonus" if str(w.stat) == "density" else str(w.stat), float(w.per_level)),
				"next_cost": MapWorks.cost(gd, str(id), 1), "upkeep": int(w.get("upkeep", 0)) if str(w.kind) == "upkept" else 0, "kind": str(w.kind),
				"max": 0, "ceiling": CaveAbode.free_level(gd, g), "free_level": CaveAbode.free_level(gd, g), "ok": bool(ok.ok),
				"reason": str(ok.reason), "share": str(w.stat) == "share"})
	# residences for rent here (Travel & Map rule 34) and a claimable abode here (rule 11)
	var cfgw: Dictionary = MapWorks.cfg(gd)
	if not here_p.get("qi", {}).is_empty() and MapWorks.settled(gd, here_p) and not (c.sect_id != "" and str(here_p.get("sect_id", "")) == c.sect_id):
		var max_g: int = int(cfgw.max_grade.get(str(here_p.get("kind", "")), 1))
		for gr in range(1, max_g + 1):
			var d_res: float = float(LandQi.stacked_density(gd, c, here_p.qi, float(here_p.get("density", 1.0)), 0.0).total) + float(cfgw.furnish_per_grade) * gr
			var rent: int = MapWorks.rent(gd, c.realm_index, d_res)
			var need: int = int(cfgw.grade_realm_min.get(str(gr), 0))
			out.rent.append({"grade": gr, "rent": rent, "price": rent * int(cfgw.buy_seasons), "realm_ok": c.realm_index >= need,
				"realm_need": str(gd.realm(need).get("name", "")), "slots": CaveAbode.slots(gd, gr)})
	if CaveAbode.claimable(here_p, c):
		var ab: Dictionary = here_p.qi.abode
		var kept: Array = []   # rule 11: the permanent works and any upkept one not yet faded pass to the claimant
		var old: Dictionary = here_p.qi.get("layer1", {}).get(str(ab.get("owner", "")), {})
		for wid in old:
			var wd: Dictionary = MapWorks.work(gd, str(wid))
			kept.append({"name": str(wd.get("name", wid)), "level": int(old[wid].get("level", 0)), "upkept": str(wd.get("kind", "")) == "upkept"})
		out.claim = {"grade": int(ab.get("grade", 1)), "after": CaveAbode.grade_after(gd, int(ab.get("grade", 1)), c.realm_index),
			"fee": CaveAbode.claim_fee(gd, c.realm_index), "state": str(ab.get("state", "")), "works": kept}
	return out


## The outliner's view (design/ux/outliner.md; hud.md element 6) for the pinned person ids [param pins]: each pinned
## person's current place (or travelling, died) and attitude band; the home and the sect seat with "here" or the
## travel time; the event waiting. A copy; reads only.
static func outliner(s: GameSession, pins: Array) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	var db: WorldDB = s.db
	var out := {"people": [], "home": {}, "seat": {}, "event": {}}
	for pid in pins:
		var p: Dictionary = db.get_record("people", str(pid))
		if p.is_empty():
			continue
		var at: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		out.people.append({"id": str(pid), "name": str(p.get("name", pid)), "alive": bool(p.get("alive", true)),
			"place": str(at.get("name", "")), "travelling": false, "attitude": int(p.get("attitude", 0)),
			"band": attitude_band(s.gd, int(p.get("attitude", 0))), "realm": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0)))})
	var place_row := func(id: String) -> Dictionary:
		var pl: Dictionary = db.get_record("places", id)
		if pl.is_empty():
			return {}
		var here: bool = id == c.location_id
		return {"id": id, "name": str(pl.get("name", "")), "here": here, "seasons": 0.0 if here else route_seasons(s, id)}
	out.home = place_row.call(c.home_id)
	if c.sect_id != "":
		out.seat = place_row.call(str(db.get_record("sects", c.sect_id).get("hq_place_id", "")))
	if s.has_pending_event():
		out.event = {"title": str(s.pending_event.get("title", ""))}
	if s.has_pending_mercy():
		out["mercy"] = {"title": str(s.pending_mercy.get("title", "")), "target_id": str(s.pending_mercy.get("target_id", ""))}
	out["quests"] = _outliner_quests(s)
	out["stories"] = event_stories(s)
	return out


## The Đạo Đồ view's player state (design/ux/dao-do-view.md): {has_start, open (node ids), open_marks_count,
## points, side_tree_points_spent, way_points_spent, points_total, start (node id), starts (with land, node,
## preview_9pt), can_change_start, gate_open, gate_purity, purities, frontier, next_points, next_sources,
## bt_tree_summary, capabilities, realm, event_waiting, migration_refund_pts, mastery_budget, mastery_spent,
## mastery_remaining, masteries, mastery_clusters, unlocked_mastery_clusters, mastery_budget_by_realm}.
## Pure-peek deep copy (ADR-0006).
static func dao_do(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null or s.tree == null:
		return {}
	var start: int = s.tree.start_of_character(c)
	var marks: int = c.tree_nodes.filter(func(n): return int(n) != start).size()
	var side_spent: int = SideTree.points_spent_total(c)
	var way_spent: int = DaoWay.points_spent_total(c, s.gd)
	var chaos: Dictionary = {"hon_don": c.linh_can.purity(DaoDoTree.CHAOS)}
	for e in s.gd.element_cycle():
		chaos[str(e)] = c.linh_can.purity(str(e))
	var starts_out: Array = []
	if marks == 0:
		for st in s.tree_starts():
			var st_d: Dictionary = (st as Dictionary).duplicate(true)
			var sid: int = int(st_d.get("id", -1))
			var snd: Dictionary = s.tree.node(sid)
			st_d["node"] = sid
			st_d["land"] = str(snd.get("area", "el:" + str(st_d.get("key", ""))))
			st_d["preview_9pt"] = s.tree.start_preview_9pt(sid, c.linh_can, s.gd, 9)
			starts_out.append(st_d)
	var sh: StatSheet = s.sheet()
	var bt_raw: float = sh.tree_breakthrough_raw()
	var bt_curved: float = sh.tree_breakthrough()
	var bt_k: float = float(s.gd.dao_do_config().tree_breakthrough_k)
	var caps_out: Array = []
	for raw_cid in c.capabilities:
		var cid: int = int(raw_cid)
		var cdef: Dictionary = s.gd.capability(cid)
		var sup_reason: String = DaoDoTree.capability_suppression_reason(c, s.gd, cid, sh, s.tree)
		var is_sup: bool = DaoDoTree.is_capability_suppressed(c, s.gd, cid, sh, s.tree) or sup_reason != ""
		caps_out.append({
			"id": cid,
			"name": str(cdef.get("name", "#%d" % cid)),
			"name_en": str(cdef.get("name_en", cdef.get("name", "#%d" % cid))),
			"rule_text": str(cdef.get("desc", "")),
			"suppressed": is_sup,
			"reason": sup_reason,
		})
	var mastery_budget: int = DaoDoMastery.points_total(c, s.gd)
	var mastery_spent: int = DaoDoMastery.points_spent(c)
	var mastery_remaining: int = DaoDoMastery.points_unspent(c, s.gd)
	var norm_masteries: Dictionary = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	var unlocked_typed: Array[int] = DaoDoMastery.unlocked_clusters(c, s.tree)
	var unlocked_cids: Array = []
	var cluster_set: Dictionary = {}
	for u_cid in unlocked_typed:
		unlocked_cids.append(u_cid)
		cluster_set[u_cid] = true
	for mk in norm_masteries:
		var mk_s: String = str(mk)
		if mk_s.is_valid_int():
			var m_cid: int = mk_s.to_int()
			if m_cid >= 0:
				cluster_set[m_cid] = true
	var summary_cids: Array = cluster_set.keys()
	if summary_cids.size() > 1:
		summary_cids.sort()
	var mastery_clusters_out: Array = []
	for raw_mcid in summary_cids:
		var mcid: int = int(raw_mcid)
		var gid: String = DaoDoMastery.cluster_group(s.tree, mcid)
		if gid == "":
			continue
		var gdef: Dictionary = DaoDoMastery.group(s.gd, gid)
		var gname: String = _mastery_l10n_text(s, "group:" + gid, "name", {"name": str(gdef.get("name", gid))}, null)
		var chosen_mid: String = str(norm_masteries.get(str(mcid), ""))
		var chosen_name: String = ""
		if chosen_mid != "":
			var opt_def: Dictionary = DaoDoMastery.option(s.gd, chosen_mid)
			chosen_name = _mastery_l10n_text(s, chosen_mid, "name", opt_def if not opt_def.is_empty() else {"name": chosen_mid}, null)
		mastery_clusters_out.append({
			"cluster_id": mcid,
			"group_id": gid,
			"group_name": gname,
			"accent": str(gdef.get("accent", "")),
			"unlocked": unlocked_cids.has(mcid),
			"mastery_id": chosen_mid,
			"mastery_name": chosen_name,
		})
	var budget_curve: Array = []
	for b_v in DaoDoMastery.budget_by_realm(s.gd):
		budget_curve.append(int(b_v))
	var out: Dictionary = {
		"has_start": start >= 0,
		"open": c.tree_nodes.map(func(n): return int(n)),
		"open_marks_count": marks,
		"points": c.tree_points,
		"side_tree_points_spent": side_spent,
		"way_points_spent": way_spent,
		"points_total": c.tree_points + marks + side_spent + way_spent,
		"start": start,
		"starts": starts_out,
		"can_change_start": marks == 0,
		"gate_open": s.tree.gate_open(c.linh_can, s.gd),
		"gate_purity": float(s.gd.tree_config().chaos_gate_purity),
		"purities": chaos,
		"frontier": s.tree.frontier(c, s.gd),
		"next_points": DaoDoTree.next_points_line(s.gd, c),
		"next_sources": DaoDoTree.next_point_sources(s.gd, c),
		"bt_tree_summary": {"raw_sum": bt_raw, "curved_bt_tree": bt_curved, "k": bt_k},
		"capabilities": caps_out,
		"realm": c.realm_index,
		"event_waiting": s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse(),
		"migration_refund_pts": s.player_migration_refund_pts(),
		"mastery_budget": mastery_budget,
		"mastery_spent": mastery_spent,
		"mastery_remaining": mastery_remaining,
		"mastery_points": mastery_remaining,
		"mastery_points_total": mastery_budget,
		"mastery_points_spent": mastery_spent,
		"masteries": norm_masteries,
		"unlocked_mastery_clusters": unlocked_cids,
		"mastery_budget_by_realm": budget_curve,
		"mastery_allow_reallocate": DaoDoMastery.allow_reallocate(s.gd),
		"mastery_clusters": mastery_clusters_out,
	}
	return out.duplicate(true)


## Loads and ephemerally caches the Tier-2 `dao_do_masteries` L10n overlay records for [param locale_code]
## inside [member GameSession._read_cache] (zero `static var`, zero `src/ui/` import; ADR-0006).
static func _mastery_overlay_records(s: GameSession, locale_code: String) -> Dictionary:
	var cache_key: String = "mastery_l10n_overlay:" + locale_code
	var cached_v: Variant = s._read_cache.get(cache_key, null)
	if cached_v is Dictionary:
		return cached_v as Dictionary
	var records: Dictionary = {}
	var path: String = "res://assets/data/l10n/%s/%s.json" % [locale_code, DaoDoMastery.DATA_FILE]
	if FileAccess.file_exists(path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if raw is Dictionary:
			var rec_v: Variant = (raw as Dictionary).get("records", null)
			if rec_v is Dictionary:
				records = rec_v as Dictionary
	s.cache_put(cache_key, records)
	return records


## Resolves a localized string from the `dao_do_masteries` Tier-2 overlay, preferring an injected
## [Loc]-compatible object (`resolve_data`), then `s.llm.language`, then `"en"`, then [param base_rec].
static func _mastery_l10n_text(
	s: GameSession,
	record_id: String,
	field: String,
	base_rec: Dictionary,
	loc: Variant = null
) -> String:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		var resolved: String = str((loc as Object).call(&"resolve_data", DaoDoMastery.DATA_FILE, record_id, field, base_rec, "en"))
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			return resolved
	var lang: String = "en"
	if s != null and s.llm != null:
		var ll: String = str(s.llm.language).strip_edges()
		if not ll.is_empty():
			lang = ll
	if s != null:
		var recs: Dictionary = _mastery_overlay_records(s, lang)
		var entry_v: Variant = recs.get(record_id, null)
		if entry_v is Dictionary:
			var val: String = str((entry_v as Dictionary).get(field, "")).strip_edges()
			if not val.is_empty():
				return val
		if lang != "en":
			var en_recs: Dictionary = _mastery_overlay_records(s, "en")
			var en_v: Variant = en_recs.get(record_id, null)
			if en_v is Dictionary:
				var en_val: String = str((en_v as Dictionary).get(field, "")).strip_edges()
				if not en_val.is_empty():
					return en_val
	return str(base_rec.get(field, ""))


## Pure-peek Cluster Mastery popover DTO for [param cluster_id] (ADR-0006, Expansion 3 Lane M3).
## Optional [param pending_nodes] and [param pending_masteries] support Plan -> Apply staging previews;
## optional [param loc] accepts a UI [Loc] instance (`resolve_data`) while defaulting to the session's
## `dao_do_masteries` Tier-2 L10n overlay. Leaves `s.to_dict()` and `s.rng` bit-identical.
static func dao_do_cluster_mastery(
	s: GameSession,
	cluster_id: int,
	pending_nodes: Array = [],
	pending_masteries: Dictionary = {},
	loc: Variant = null
) -> Dictionary:
	var ev_waiting: bool = s != null and (s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse())
	if s == null or s.player == null or s.gd == null or s.tree == null:
		return {
			"cluster_id": cluster_id,
			"valid": false,
			"group_id": "",
			"group_name": "",
			"accent": "",
			"unlocked": false,
			"unlocked_committed": false,
			"notable_ids": [],
			"chosen_mastery_id": "",
			"planned_mastery_id": "",
			"effective_mastery_id": "",
			"allow_reallocate": false,
			"budget": 0,
			"spent": 0,
			"remaining": 0,
			"pending_spent": 0,
			"remaining_after_plan": 0,
			"event_waiting": ev_waiting,
			"options": [],
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var tr0: DaoDoTree = s.tree
	var budget: int = DaoDoMastery.points_total(c, gd)
	var spent: int = DaoDoMastery.points_spent(c)
	var remaining: int = DaoDoMastery.points_unspent(c, gd)
	var allow_realloc: bool = DaoDoMastery.allow_reallocate(gd)
	var norm_masteries: Dictionary = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	var norm_pending: Dictionary = Character.normalize_dao_do_masteries(pending_masteries)
	var pending_new: int = 0
	for pk in norm_pending:
		if not norm_masteries.has(pk):
			pending_new += 1
	var rem_after_plan: int = maxi(0, budget - spent - pending_new)

	var gid: String = DaoDoMastery.cluster_group(tr0, cluster_id)
	if gid == "":
		return {
			"cluster_id": cluster_id,
			"valid": false,
			"group_id": "",
			"group_name": "",
			"accent": "",
			"unlocked": false,
			"unlocked_committed": false,
			"notable_ids": [],
			"chosen_mastery_id": "",
			"planned_mastery_id": "",
			"effective_mastery_id": "",
			"allow_reallocate": allow_realloc,
			"budget": budget,
			"spent": spent,
			"remaining": remaining,
			"pending_spent": pending_new,
			"remaining_after_plan": rem_after_plan,
			"event_waiting": ev_waiting,
			"options": [],
		}

	var gdef: Dictionary = DaoDoMastery.group(gd, gid)
	var gname: String = _mastery_l10n_text(s, "group:" + gid, "name", {"name": str(gdef.get("name", gid))}, loc)
	var is_unlk: bool = DaoDoMastery.is_cluster_unlocked(c, tr0, cluster_id, pending_nodes)
	var is_unlk_committed: bool = DaoDoMastery.is_cluster_unlocked(c, tr0, cluster_id)
	var notable_ids: Array = []
	for nid in DaoDoMastery.cluster_notables(tr0, cluster_id):
		notable_ids.append(nid)
	var ckey: String = str(cluster_id)
	var committed_mid: String = str(norm_masteries.get(ckey, ""))
	var planned_mid: String = str(norm_pending.get(ckey, ""))
	var eff_mid: String = planned_mid if planned_mid != "" else committed_mid
	var taken_other: Dictionary = DaoDoMastery.taken_mastery_ids(c, cluster_id, norm_pending)

	# Simulate committed + staged masteries on OTHER clusters so can_allocate checks global
	# uniqueness and remaining budget accurately while still permitting replacing this cluster's staged pick.
	var sim_for_check: Dictionary = norm_masteries.duplicate()
	for pk in norm_pending:
		var pks: String = str(pk)
		if pks != ckey:
			sim_for_check[pks] = str(norm_pending[pk])

	var options_out: Array = []
	for raw_opt in DaoDoMastery.group_options(gd, gid):
		if not (raw_opt is Dictionary):
			continue
		var opt: Dictionary = raw_opt as Dictionary
		var opt_id: String = str(opt.get("id", "")).strip_edges()
		if opt_id == "":
			continue
		var opt_name: String = _mastery_l10n_text(s, opt_id, "name", opt, loc)
		var opt_summary: String = _mastery_l10n_text(s, opt_id, "desc", opt, loc)
		var amp_pct: float = float(opt.get("cluster_amp_pct", 0.0))
		var mods_out: Array = []
		var mod_lines: Array = []
		var raw_mods: Variant = opt.get("mods", null)
		if raw_mods is Array:
			for raw_m in raw_mods as Array:
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", [])).duplicate()
				mods_out.append({"stat": st, "value": val, "scope": sc})
				if st != "" and not is_zero_approx(val):
					var line: String = gd.format_mod(st, val)
					if not sc.is_empty():
						line += " [%s]" % ",".join(PackedStringArray(sc))
					mod_lines.append(line)
		var is_selected: bool = (eff_mid == opt_id)
		var is_committed: bool = (committed_mid == opt_id)
		var is_planned: bool = (planned_mid == opt_id)
		var is_taken_elsewhere: bool = taken_other.has(opt_id)
		var taken_by_cid: int = int(taken_other[opt_id]) if is_taken_elsewhere else (cluster_id if is_selected else -1)
		var chk: Dictionary = DaoDoMastery.can_allocate(c, gd, tr0, cluster_id, opt_id, sim_for_check, pending_nodes)
		var is_selectable: bool = bool(chk.get("ok", false))
		var disable_reason: String = "" if is_selectable else str(chk.get("reason", ""))
		var reason_code: String = "" if is_selectable else str(chk.get("reason_code", ""))
		options_out.append({
			"id": opt_id,
			"name": opt_name,
			"summary": opt_summary,
			"desc": opt_summary,
			"mods": mods_out,
			"mod_lines": mod_lines,
			"cluster_amp_pct": amp_pct,
			"effect": str(opt.get("effect", "")),
			"taken_by_cluster_id": taken_by_cid,
			"taken_elsewhere": is_taken_elsewhere,
			"selectable": is_selectable,
			"selected": is_selected,
			"committed": is_committed,
			"planned": is_planned,
			"disable_reason": disable_reason,
			"reason_code": reason_code,
		})

	var dto := {
		"cluster_id": cluster_id,
		"valid": true,
		"group_id": gid,
		"group_name": gname,
		"accent": str(gdef.get("accent", "")),
		"unlocked": is_unlk,
		"unlocked_committed": is_unlk_committed,
		"notable_ids": notable_ids,
		"chosen_mastery_id": committed_mid,
		"planned_mastery_id": planned_mid,
		"effective_mastery_id": eff_mid,
		"allow_reallocate": allow_realloc,
		"budget": budget,
		"spent": spent,
		"remaining": remaining,
		"pending_spent": pending_new,
		"remaining_after_plan": rem_after_plan,
		"event_waiting": ev_waiting,
		"options": options_out,
	}
	return dto.duplicate(true)


## Aggregated net stat deltas and purity grants for a list of pending Đạo Đồ node IDs (`D1 Points` tooltip).
## Pure-peek read: never mutates the session or RNG.
static func dao_do_plan_summary(s: GameSession, pending: Array) -> Array:
	if s == null or s.player == null or s.tree == null or pending.is_empty():
		return []
	return _aggregate_dao_do_nodes(s.player, s.gd, s.tree, pending)


static func _aggregate_dao_do_nodes(c: Character, gd: GameData, tr0: DaoDoTree, node_ids: Array) -> Array:
	var sums: Dictionary = {}      # key -> {stat, scope, value}
	var order: Array[String] = []
	var purities: Dictionary = {}  # elem_id -> float
	var rp: float = float(gd.tree_config().road_purity)
	for raw_nid in node_ids:
		var nid: int = int(raw_nid)
		var nd: Dictionary = tr0.node(nid)
		if nd.is_empty():
			continue
		var sc_val: float = tr0.node_scale(nid, c.linh_can, gd)
		for m in Array(nd.get("mods", [])):
			var md: Dictionary = m as Dictionary
			var st: String = str(md.get("stat", ""))
			var scope: Array = Array(md.get("scope", []))
			var key: String = st + ("|" + ",".join(PackedStringArray(scope)) if not scope.is_empty() else "")
			if not sums.has(key):
				sums[key] = {"stat": st, "scope": scope, "value": 0.0}
				order.append(key)
			sums[key]["value"] = float(sums[key]["value"]) + float(md.get("value", 0.0)) * sc_val
		if nd.has("grants"):
			for e in Dictionary(nd.get("grants", {})):
				var es: String = str(e)
				purities[es] = float(purities.get(es, 0.0)) + float(nd.grants[e]) * rp
	var out: Array = []
	for key in order:
		var rec: Dictionary = sums[key] as Dictionary
		var val: float = float(rec.value)
		if is_zero_approx(val):
			continue
		var line: String = gd.format_mod(str(rec.stat), val)
		var sc: Array = Array(rec.scope)
		if not sc.is_empty():
			line += " [%s]" % ",".join(PackedStringArray(sc))
		out.append(line)
	var pkeys: Array = purities.keys()
	pkeys.sort()
	for e in pkeys:
		out.append("+%s %s purity" % [LinhCan.fmt(float(purities[e])), gd.element_label(str(e))])
	return out


## Pure-peek read of all cultivation-technique and tree-bearing item Side-Trees for the player (`m2-gd-007`).
## Returns a deep copy leaving `session.to_dict()` and `session.rng.state` bitwise identical (ADR-0006).
static func side_trees(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var budget: Dictionary = SideTree.shared_point_budget(c, s.tree, gd)
	var raw_trees: Array = SideTree.trees_for(c, gd, s.db)
	var trees_out: Array = []
	for raw_td in raw_trees:
		var td: Dictionary = (raw_td as Dictionary).duplicate(true)
		var nodes_formatted: Array = []
		for raw_nd in Array(td.get("nodes", [])):
			var nd: Dictionary = (raw_nd as Dictionary).duplicate(true)
			var rk: int = int(nd.get("rank", 0))
			var per_rank_lines: Array = []
			var active_lines: Array = []
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", []))
				var suffix: String = (" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else ""
				per_rank_lines.append(gd.format_mod(st, val) + suffix)
				if rk > 0:
					active_lines.append(gd.format_mod(st, val * float(rk)) + suffix)
			nd["mod_lines_per_rank"] = per_rank_lines
			nd["mod_lines_active"] = active_lines
			nodes_formatted.append(nd)
		td["nodes"] = nodes_formatted
		trees_out.append(td)
	var out: Dictionary = {
		"points": int(budget.unspent),
		"open_dao_marks": int(budget.open_dao_marks),
		"side_tree_points_spent": int(budget.side_tree_points_spent),
		"way_points_spent": int(budget.way_points_spent),
		"points_total": int(budget.points_total),
		"next_points": DaoDoTree.next_points_line(gd, c),
		"event_waiting": s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse(),
		"trees": trees_out,
	}
	return out.duplicate(true)


## Pure-peek deep-copied snapshot of System #39 The Way (Đạo) for the player (`m3-way-002`, ADR-0006,
## ADR-0016 Decision 6): glimpsed Ways, derived states (`glimpsed`/`keystoned`/`mastered`), unified shared
## point budget, per-node buyability/shortfalls, intra-/cross-Way rival & shared-minor lock reasons,
## curved-stat marginal gains, and enriched `pending_way_glimpse`.
## Leaves `s.to_dict()` and `s.rng.state` bitwise identical.
static func dao_ways(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var budget: Dictionary = SideTree.shared_point_budget(c, s.tree, gd)
	var cost_per: int = DaoWay.node_cost(gd)
	var sh: StatSheet = s.sheet()
	var held_caps: Dictionary = DaoWay.held_capstones(c, gd)
	var cap_by_ref: Dictionary = held_caps["by_ref"] as Dictionary
	var cap_by_eff: Dictionary = held_caps["by_effect"] as Dictionary
	var held_minors: Dictionary = DaoWay.held_shared_minors(c, gd)

	var ways_out: Array = []
	for raw_wid in c.ways_unlocked:
		var wid: String = str(raw_wid)
		var w: Dictionary = DaoWay.way(gd, wid)
		if w.is_empty():
			continue
		var start_id: int = int(w.get("start_id", 0))
		var open_set: Dictionary = {}
		open_set[start_id] = true
		var open_arr: Array = []
		if c.way_nodes_open.has(wid) and c.way_nodes_open[wid] is Array:
			for raw_nid in c.way_nodes_open[wid] as Array:
				var nid_i: int = int(raw_nid)
				open_set[nid_i] = true
				if not open_arr.has(nid_i):
					open_arr.append(nid_i)
		if not open_arr.has(start_id):
			open_arr.push_front(start_id)

		var raw_nodes: Array = DaoWay.way_nodes(gd, wid)
		var nearest_map: Dictionary = DaoWay.nearest_open_nodes(gd, wid, open_set)
		var near_name_cache: Dictionary = {}
		var w_scale: float = DaoWay.way_stat_scale(c, wid)
		var affordable: bool = c.tree_points >= cost_per
		var nodes_out: Array = []
		nodes_out.resize(raw_nodes.size())
		var n_idx: int = 0
		for nv in raw_nodes:
			var nd: Dictionary = (nv as Dictionary).duplicate(true)
			var nid: int = int(nd.get("id", -1))
			var is_open: bool = open_set.has(nid)
			var kind: String = str(nd.get("kind", ""))
			var is_adj: bool = false
			if not is_open:
				for nb in DaoWay.neighbors(gd, wid, nid):
					if open_set.has(nb):
						is_adj = true
						break
			var rival_info: Dictionary = {}
			if not is_open and kind == "capstone":
				rival_info = DaoWay._rival_conflict_with(wid, nd, cap_by_ref, cap_by_eff)
			var is_rival_locked: bool = not rival_info.is_empty()
			var eff_s: String = str(nd.get("effect", ""))
			var eff_tier: String = str(nd.get("effect_tier", ""))
			var sm_dup: bool = false
			var sm_src_way: String = ""
			var sm_src_name: String = ""
			if not is_open and eff_s != "" and eff_tier == "minor" and held_minors.has(eff_s):
				var own_d: Dictionary = held_minors[eff_s] as Dictionary
				if str(own_d.get("way_id", "")) != wid:
					sm_dup = true
					sm_src_way = str(own_d.get("way_id", ""))
					sm_src_name = str(own_d.get("way_name", sm_src_way))
			var mods_arr: Array = Array(nd.get("mods", []))
			var is_dead_end: bool = sm_dup and mods_arr.is_empty()
			var shortfall: int = 0 if is_open else maxi(0, cost_per - c.tree_points)
			var near_open: int = -1
			var lock_code: String = ""
			var lock_reason: String = ""
			if is_open:
				lock_code = "already_open"
			elif is_rival_locked:
				lock_code = "rival_locked"
				lock_reason = "Rival to %s (%s)." % [str(rival_info.get("node_name", rival_info.get("ref", ""))), str(rival_info.get("way_name", rival_info.get("way_id", "")))]
			elif is_dead_end:
				lock_code = "duplicate_shared_minor"
				lock_reason = "Shared minor Effect '%s' is already held through %s." % [eff_s, sm_src_name]
			elif not is_adj:
				lock_code = "not_adjacent"
				near_open = int(nearest_map.get(nid, -1))
				var near_name: String = ""
				if near_open >= 0:
					if not near_name_cache.has(near_open):
						var near_nd: Dictionary = DaoWay.node(gd, wid, near_open)
						near_name_cache[near_open] = str(near_nd.get("name", "#%d" % near_open))
					near_name = str(near_name_cache[near_open])
				else:
					near_name = "#%d" % near_open
				lock_reason = "Not connected to an open node (nearest bought: #%d %s)." % [near_open, near_name]
			elif not affordable:
				lock_code = "insufficient_points"
				lock_reason = "Needs %d points (shortfall: %d)." % [cost_per, shortfall]

			var buyable: bool = (not is_open) and is_adj and (not is_rival_locked) and (not is_dead_end) and affordable
			var mod_lines: Array = []
			for raw_m in mods_arr:
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0)) * w_scale
				var sc: Array = Array(m.get("scope", []))
				var suffix: String = (" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else ""
				mod_lines.append(gd.format_mod(st, val) + suffix)

			var marginal_gains: Array = []
			var cap_warning: bool = false
			var advisor_warning_id: String = ""
			var advisor_text: String = ""
			if not mods_arr.is_empty() or (eff_s != "" and eff_tier == "minor"):
				nd["way_id"] = wid
				var preview: Dictionary = Advisor.dao_node_preview(s, nd, sh)
				nd.erase("way_id")
				marginal_gains = Array(preview.get("marginal_gains", []))
				cap_warning = bool(preview.get("cap_warning", false))
				advisor_warning_id = str(preview.get("warning_id", ""))
				advisor_text = str(preview.get("text", ""))

			nd["open"] = is_open
			nd["cost"] = 0 if (is_open or nid == start_id) else cost_per
			nd["adjacent"] = is_adj
			nd["buyable"] = buyable
			nd["affordable"] = affordable
			nd["shortfall"] = shortfall
			nd["nearest_open_id"] = near_open
			nd["lock_reason_code"] = lock_code
			nd["lock_reason"] = lock_reason
			nd["rival_locked"] = is_rival_locked
			nd["rival_by"] = str(rival_info.get("ref", "")) if is_rival_locked else ""
			nd["shared_minor_duplicate"] = sm_dup
			nd["shared_minor_source_way"] = sm_src_way
			nd["dead_end"] = is_dead_end
			nd["mod_lines"] = mod_lines
			nd["marginal_gains"] = marginal_gains
			nd["cap_warning"] = cap_warning
			nd["advisor_warning_id"] = advisor_warning_id
			nd["advisor_text"] = advisor_text
			nodes_out[n_idx] = nd
			n_idx += 1

		ways_out.append({
			"id": wid,
			"name": str(w.get("name", wid)),
			"title": str(w.get("title", "")),
			"gloss": str(w.get("gloss", "")),
			"summary": str(w.get("summary", "")),
			"category": str(w.get("category", "")),
			"accent": str(w.get("accent", "")),
			"start_id": start_id,
			"state": DaoWay.way_state(c, gd, wid),
			"is_avatar_dao": (c.avatar_way_id != "" and wid == c.avatar_way_id),
			"stat_scale": DaoWay.way_stat_scale(c, wid),
			"points_spent": DaoWay.points_spent_in(c, gd, wid),
			"open_nodes": open_arr,
			"facets": Array(w.get("facets", [])).duplicate(true),
			"theme_stats": Array(w.get("theme_stats", [])).duplicate(true),
			"nodes": nodes_out,
			"edges": DaoWay.way_edges(gd, wid).duplicate(true),
		})

	var pending_out: Dictionary = {}
	if s.has_pending_way_glimpse():
		pending_out = s.pending_way_glimpse.duplicate(true)
		var cards: Array = []
		for raw_oid in Array(pending_out.get("offer", [])):
			var oid: String = str(raw_oid)
			var ow: Dictionary = DaoWay.way(gd, oid)
			if ow.is_empty():
				continue
			var cap_names: Array = []
			for onv in DaoWay.way_nodes(gd, oid):
				var ond: Dictionary = onv as Dictionary
				if str(ond.get("kind", "")) == "capstone":
					cap_names.append(str(ond.get("name", "")))
			cards.append({
				"id": oid,
				"name": str(ow.get("name", oid)),
				"title": str(ow.get("title", "")),
				"gloss": str(ow.get("gloss", "")),
				"summary": str(ow.get("summary", "")),
				"category": str(ow.get("category", "")),
				"accent": str(ow.get("accent", "")),
				"req": Dictionary(ow.get("req", {})).duplicate(true),
				"facets": Array(ow.get("facets", [])).duplicate(true),
				"capstones": cap_names,
			})
		pending_out["offer_cards"] = cards
		pending_out["is_avatar"] = (str(pending_out.get("slot_key", "")) == DaoWay.AVATAR_GLIMPSE_KEY)

	var out: Dictionary = {
		"points": int(budget.unspent),
		"open_dao_marks": int(budget.open_dao_marks),
		"side_tree_points_spent": int(budget.side_tree_points_spent),
		"way_points_spent": int(budget.way_points_spent),
		"points_total": int(budget.points_total),
		"budget": budget,
		"node_cost": cost_per,
		"realm": c.realm_index,
		"glimpse_realm_min": DaoWay.glimpse_realm_min(gd),
		"can_glimpse": DaoWay.can_glimpse(c, gd),
		"glimpse_slot_key": DaoWay.glimpse_slot_key(c, gd),
		"max_ways": DaoWay.max_ways(c, gd),
		"avatar_way_id": c.avatar_way_id,
		"has_fifth_dao_slot": DaoWay.has_avatar_fifth_dao(c, gd),
		"way_glimpses_used": c.way_glimpses_used.duplicate(true),
		"ways_unlocked": c.ways_unlocked.duplicate(true),
		"next_points": DaoDoTree.next_points_line(gd, c),
		"event_waiting": s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse(),
		"pending_way_glimpse": pending_out,
		"ways": ways_out,
	}
	return out.duplicate(true)


## Pure-peek deep-copied snapshot of active R8 Pre-Fight Preparation Choices, saved presets, Advisor
## recommendations, R30 `stored_jade_art` / `max_guards_per_art`, and R37 `si_chosen_tag` for [param situation]
## (`"foreseen"`, `"ambush"`, `"blind"`, or `"all"`). Leaves `s.to_dict()` and `s.rng.state` untouched.
static func prep_choices(s: GameSession, situation: String = "foreseen") -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {
			"situation": situation,
			"choices": [],
			"presets": {},
			"active": {},
			"recommended": {},
			"si_chosen_tag": "",
			"stored_jade_art": "",
			"max_guards_per_art": 1,
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var specs: Array = DaoWay.available_prep_choices(c, gd, sit)
	var active_map: Dictionary = s.effective_prep_choices(sit)
	var rec_map: Dictionary = Advisor.recommend_prep_choices(c, gd, s.db, sit)
	var enriched: Array = []
	for raw_sp in specs:
		var sp: Dictionary = (raw_sp as Dictionary).duplicate(true)
		var sid: String = str(sp.get("id", ""))
		sp["current_value"] = active_map.get(sid, sp.get("default"))
		sp["preset_value"] = c.prep_choice_presets.get(sid, null)
		sp["recommended_value"] = rec_map.get(sid, sp.get("default"))
		enriched.append(sp)
	return {
		"situation": sit,
		"choices": enriched,
		"presets": c.prep_choice_presets.duplicate(true),
		"active": active_map,
		"recommended": rec_map,
		"si_chosen_tag": c.si_chosen_tag,
		"stored_jade_art": c.stored_jade_art,
		"max_guards_per_art": DaoWay.max_guards_per_art(c, gd),
	}.duplicate(true)


## The next Đạo Đồ point sources from the character's level peak (AC-KMD-56 / AC-GL-04).
## Delegates directly to pure gameplay helper [method DaoDoTree.next_points_line].
static func next_points_line(gd: GameData, c: Character) -> String:
	return DaoDoTree.next_points_line(gd, c)


## One Đạo Đồ node for the inspector and the route preview: its fields, its lines at the player's root (describe_mods),
## the shortest route to it from the open set plus the pending plan [param pending] (DaoDoTree.path_to on a copy), the
## route's cost and purity gains, whether it can be planned and why not. Reads only: the player is never changed.
static func dao_do_node(s: GameSession, node_id: int, pending: Array = []) -> Dictionary:
	var c: Character = s.player
	if c == null or s.tree == null:
		return {}
	var gd: GameData = s.gd
	var tr0: DaoDoTree = s.tree
	var nd: Dictionary = tr0.node(node_id)
	if nd.is_empty():
		return {}
	var ghost := Character.new()   # the player with the plan opened, for the route (path_to reads nodes, root and realm)
	ghost.id = c.id
	ghost.linh_can = c.linh_can
	ghost.realm_index = c.realm_index
	ghost.tree_nodes = c.tree_nodes.duplicate() + pending.duplicate()
	var open: bool = c.tree_nodes.has(node_id)
	var planned: bool = pending.has(node_id)
	var route: Array = [] if open or planned else tr0.path_to(ghost, gd, node_id)
	var gains: Dictionary = {}
	for nid in route:
		var g: Dictionary = tr0.node(int(nid)).get("grants", {})
		for e in g:
			gains[str(e)] = float(gains.get(str(e), 0.0)) + float(g[e]) * float(gd.tree_config().road_purity)
	var cap: int = int(nd.get("cap", 0))
	var pending_caps: Array = []
	for pid in pending:
		var pc: int = int(tr0.node(int(pid)).get("cap", 0))
		if pc > 0 and not pending_caps.has(pc):
			pending_caps.append(pc)
	var cap_sup_reason: String = DaoDoTree.capability_suppression_reason(c, gd, cap, null, tr0, pending_caps) if cap > 0 else ""
	var rival_conflict: int = DaoDoTree.rival_capability_conflict(c, gd, cap, pending_caps) if cap > 0 else 0
	var cap_suppressed: bool = (cap > 0 and (DaoDoTree.is_capability_suppressed(c, gd, cap, null, tr0) or rival_conflict > 0))
	var reason: String = ""
	if open:
		reason = "already open"
	elif planned:
		reason = "already in the plan"
	elif not tr0.accessible(c, node_id, gd):
		reason = "the Chaos land opens only to Primordial Chaos or five elements above %s" % LinhCan.fmt(float(gd.tree_config().chaos_gate_purity))
	elif tr0.realm_min(node_id, gd) >= 0 and c.realm_index < tr0.realm_min(node_id, gd):
		reason = "a capability notable needs %s" % str(gd.realm(tr0.realm_min(node_id, gd)).get("name", "?"))
	elif rival_conflict > 0:
		reason = cap_sup_reason
	elif route.is_empty():
		reason = "no route from your open marks"
	# the node's own lines one by one, at the player's root (DaoDoTree.describe_mods' parts, for the PoE-style hover card)
	var scale: float = tr0.node_scale(node_id, c.linh_can, gd)
	var stats: Array = []
	for m in nd.get("mods", []):
		var t: String = gd.format_mod(str(m.stat), float(m.value) * scale)
		if not Array(m.get("scope", [])).is_empty():
			t += " [%s]" % ",".join(PackedStringArray(Array(m.scope)))
		stats.append(t)
	if nd.has("grants"):
		for e in nd.grants:
			stats.append("+%s %s purity" % [LinhCan.fmt(float(nd.grants[e]) * float(gd.tree_config().road_purity)), gd.element_label(str(e))])
	for p in nd.get("pending", []):
		stats.append("(pending: %s)" % str(p.stat))
	var now_p: Dictionary = {}   # each granted element's purity now, for "Hỏa 34 → 36" (dao-do.md UI Requirements)
	for e in gains:
		now_p[e] = c.linh_can.purity(str(e))
	var route_net: Array = _aggregate_dao_do_nodes(c, gd, tr0, route) if route.size() > 1 else []
	var out: Dictionary = {"id": node_id, "name": str(nd.get("name", "")), "kind": str(nd.get("kind", "")), "area": str(nd.get("area", "")),
		"gated": bool(nd.get("gated", false)), "cap": cap, "cap_name": str(gd.capability(cap).get("name", "")) if cap > 0 else "",
		"cap_suppressed": cap_suppressed, "cap_reason": cap_sup_reason,
		"lines": tr0.describe_mods(node_id, c.linh_can, gd), "open": open, "planned": planned, "route": route, "cost": route.size(),
		"route_net_stats": route_net, "gains": gains, "purity_now": now_p,
		"route_lines": route.slice(0, 12).map(func(n): return "%s: %s" % [str(tr0.node(int(n)).get("name", "#%d" % int(n))) if str(tr0.node(int(n)).get("name", "")) != "" else str(tr0.node(int(n)).get("kind", "")), tr0.describe_mods(int(n), c.linh_can, gd)]),
		"stats": stats, "scale": scale, "effect": str(nd.get("effect", "")),
		"effect_rule": str(effect_of(gd, "eff:" + str(nd.get("effect", ""))).get("rule", "")) if str(nd.get("effect", "")) != "" else "",
		"cap_desc": str(gd.capability(cap).get("desc", "")) if cap > 0 else "", "closes": str(nd.get("closes", "")),
		"ok": reason == "", "reason": reason}
	return out.duplicate(true)


## The attitude band word for [param attitude] (npc-interaction-dialogue.md rule 13; thresholds in ui_hud.json).
static func attitude_band(gd: GameData, attitude: int) -> String:
	var bands: Array = Array(gd.file("ui_hud").get("attitude_bands", []))
	var word: String = "neutral"
	for b in bands:
		if attitude >= int(b[0]):
			word = str(b[1])
	return word


## Extracts the read-only combat engine rule subset needed by [FightScreen] tooltips
## (`K`, `BUFF`, `DEBUFF`, `STATUS`, `TICK_TYPE`) from [param gd]'s [DataRegistry] (ADR-0006, ADR-0012).
static func combat_engine_rules(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file("combat_engine"):
		return {}
	return _extract_combat_engine_rules(gd.file("combat_engine"))


## Loads the default combat engine rule summary via [DataRegistry] for standalone
## UI widgets/tests invoked without a [GameSession] or `practice_fight` DTO (ADR-0012).
static func default_combat_engine_rules() -> Dictionary:
	var reg := DataRegistry.new()
	var parsed: Variant = reg.load_json_file("res://assets/data/combat_engine.json")
	if parsed is Dictionary:
		return _extract_combat_engine_rules(parsed as Dictionary)
	return {}


static func _extract_combat_engine_rules(ce_file: Dictionary) -> Dictionary:
	if ce_file.is_empty():
		return {}
	return {
		"K": _as_dict(ce_file.get("K", {})).duplicate(true),
		"BUFF": _as_dict(ce_file.get("BUFF", {})).duplicate(true),
		"DEBUFF": _as_dict(ce_file.get("DEBUFF", {})).duplicate(true),
		"STATUS": _as_dict(ce_file.get("STATUS", {})).duplicate(true),
		"TICK_TYPE": _as_dict(ce_file.get("TICK_TYPE", {})).duplicate(true),
	}


## A practice fight between the player and [param person_id] for the fight screen: keyed on the two ids and the season,
## so it is the same every time and draws nothing from the session stream; it changes nothing (a read, ADR-0006). Returns
## {ok, rows: [{kind, t_ms, side, art, values}], a/b: {name, realm, arts}, winner, ending, seconds, engine_rules} or {ok: false, reason}.
static func practice_fight(s: GameSession, person_id: String, fight_prep: Dictionary = {}) -> Dictionary:
	if s == null or s.gd == null or s.db == null or s.player == null:
		return {"ok": false, "reason": "Session unavailable."}
	var fe: Dictionary = s.gd.combat().get("fight_engine", {})
	if not bool(fe.get("enabled", false)):
		return {"ok": false, "reason": "The fight engine is switched off in this build."}
	var p: Dictionary = s.db.get_record("people", person_id)
	if p.is_empty() or not bool(p.get("alive", true)):
		return {"ok": false, "reason": "No living person to fight."}
	var foe := Character.from_dict(p.duplicate(true))
	var player_sheet: StatSheet = s.sheet()
	var foe_sheet: StatSheet = s.builds.sheet_of(foe)
	var compile_errs: Array = []
	var a: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, player_sheet, [], compile_errs, fight_prep)
	var b: FighterProfile = FighterCompiler.compile(foe, s.gd, s.db, foe_sheet, [], compile_errs)
	var dinfo: Dictionary = {}   # what each side's formation did in this fight (as in an event fight: foreseen, no fuel)
	var cinfo: Dictionary = {}   # side_info.companions & UI-only side_info.overload_notes (outside Fight.log_rows)
	if a != null and b != null:
		dinfo["a"] = Diagrams.compile_read_info(s.gd, s.db, s.player, a, player_sheet)
		dinfo["b"] = Diagrams.compile_read_info(s.gd, s.db, foe, b, foe_sheet)
		cinfo["a"] = FighterCompiler.compile_companions(s.player, s.gd, s.db, player_sheet, fight_prep)
		cinfo["b"] = FighterCompiler.compile_companions(foe, s.gd, s.db, foe_sheet)
	if a == null or b == null:
		return {"ok": false, "reason": compile_errs[0] if not compile_errs.is_empty() else "A fighter could not be compiled."}
	var req := FightRequest.new()
	req.a = a
	req.b = b
	req.fight_seed = RngUtils.stable_hash("practice:%s:%s:%d" % [s.player.id, person_id, s.season_index()])
	req.log_enabled = true
	var r: FightResult = CombatService.new(CombatConstants.from_game_data(s.gd)).resolve(req)
	if r == null:
		return {"ok": false, "reason": "The fight did not run."}
	var rows: Array = []
	for row in r.log_rows:
		rows.append({"kind": FightLogRow.Kind.keys()[row.kind].to_lower(), "t_ms": row.t_ms, "side": row.side,
			"other": row.other, "art": str(row.art_id), "hit_kind": str(row.hit_kind), "values": Array(row.values)})
	var ce_file: Dictionary = s.gd.file("combat_engine") if s.gd.registry.has_file("combat_engine") else {}
	var scope_el: Dictionary = _as_dict(_as_dict(ce_file.get("CHARACTER_MODS", null)).get("scope_element", null))
	var engine_rules: Dictionary = _extract_combat_engine_rules(ce_file)
	var side_info := func(c: Character, prof: FighterProfile) -> Dictionary:
		var arts: Array = []
		var lib: Dictionary = s.gd.file("combat_library").get("arts", {})
		for x in prof.arts:
			var rec: Dictionary = lib.get(str(x.id), {})
			arts.append({"id": str(x.id), "name": str(rec.get("name", "")), "rule": str(rec.get("rule", "")), "cd": x.cd, "cost": x.cost, "element": str(x.element), "dtype": str(x.dtype),
				"charges": x.charges, "steps": x.steps.size(), "empower": x.empower.size(), "heal": x.heal,
				"pool": str(x.pool), "statuses": x.statuses.map(func(st): return st.id)})
		var wards: Array = []
		for w in prof.wards:
			wards.append({"id": w.id, "model": ExtraWardDef.Model.keys()[w.model].to_lower(), "cost": w.cost, "drain": w.drain,
				"cooldown": w.cooldown, "up": w.up, "shield": w.shield, "block": w.block, "evade": w.evade})
		var shields: Array = []
		for sh in prof.shields:
			shields.append({"size": sh.size, "body": sh.body, "standing": sh.standing, "pieces": sh.pieces})
		var effect_info := {}
		for e in prof.effects:
			effect_info[str(e.id)] = effect_of(s.gd, str(e.id))
		for x in prof.arts:
			var aid: String = str(x.id)
			var rec: Dictionary = lib.get(aid, {})
			for ef in Array(rec.get("effects", [])):
				if ef is Dictionary:
					var eid: String = str((ef as Dictionary).get("id", ""))
					if eid != "":
						var einfo: Dictionary = effect_info.get(eid, effect_of(s.gd, eid))
						einfo["art_id"] = aid
						var aicon: String = art_icon(aid)
						if aicon != "":
							einfo["art_icon"] = aicon
						else:
							einfo.erase("art_icon")
						effect_info[eid] = einfo
		var dnames: Dictionary = {}
		for x in arts:
			dnames[str(x.id)] = {"name": str(x.name), "icon": art_icon(str(x.id))}
		var di: Dictionary = dinfo.get("a" if c == s.player else "b", {})
		var drec: Dictionary = Diagrams.record_of(s.gd, str(di.get("id", ""))) if bool(di.get("applied", false)) else {}
		var c_preset: Dictionary = Diagrams.player_foreseen_preset(c) if c == s.player else c.diagram
		var dview: Dictionary = diagram_view(s.gd, c, drec, int(c_preset.get("level", 1)), Array(c_preset.get("placement", [])), dnames)
		if not dview.is_empty():   # the share and laid state the fight really used (Diagrams.compile_for_info)
			dview["share"] = float(di.share)
			dview["laid"] = bool(di.laid)
		var ci: Dictionary = cinfo.get("a" if c == s.player else "b", {})
		var roots_grade: String = ""
		var roots_list: Array = []
		if c.linh_can != null:
			match c.linh_can.base_count():
				1: roots_grade = "Single Root"
				2: roots_grade = "Dual Root"
				3: roots_grade = "Triple Root"
				4: roots_grade = "Quad Root"
				5: roots_grade = "Five-Element Root"
				_:
					var tn: String = c.linh_can.tier_name(s.gd)
					if tn != "" and tn != "Mortal":
						roots_grade = tn
			for e in s.gd.element_cycle():
				if c.linh_can.elements.has(e):
					var eid: String = str(e)
					roots_list.append({
						"id": eid,
						"label": s.gd.element_label(eid),
						"purity": c.linh_can.purity(eid),
						"variant": false,
					})
			for def in s.gd.variant_defs():
				var vid: String = str(def.id)
				if c.linh_can.variants.has(vid):
					roots_list.append({
						"id": vid,
						"label": s.gd.element_label(vid),
						"purity": c.linh_can.purity(vid),
						"variant": true,
					})
		var sect_name: String = str(s.db.get_record("sects", c.sect_id).get("name", "")) if c.sect_id != "" else ""
		var techniques: Array = []
		var seen_tech: Dictionary = {}
		var add_tech := func(tkey: String) -> void:
			if tkey == "" or seen_tech.has(tkey):
				return
			seen_tech[tkey] = true
			var te: Variant = c.techniques.get(tkey, null)
			if not (te is Dictionary):
				return
			var tdef: Variant = (te as Dictionary).get("def", {})
			var tname: String = str((tdef as Dictionary).get("name", tkey)) if tdef is Dictionary else tkey
			if tname != "":
				techniques.append(tname)
		add_tech.call(c.main_tech)
		add_tech.call(c.second_tech)
		for ak in c.aux_tech:
			add_tech.call(str(ak))
		for tk in c.techniques.keys():
			add_tech.call(str(tk))
		var c_sheet: StatSheet = player_sheet if c == s.player else foe_sheet
		var side_prep: Dictionary = fight_prep if c == s.player else {}
		var side_skip_consumables: bool = bool(side_prep.get("exclude_consumables", false)) or bool(side_prep.get("for_ranking", false))
		var stock_cap: int = Talismans.fight_stock_cap(c_sheet, s.gd)
		var slotted_combat: Array = []
		if not side_skip_consumables:
			for raw_st in c.slotted_talismans:
				if not (raw_st is Dictionary):
					continue
				var st: Dictionary = (raw_st as Dictionary).duplicate(true)
				var tpl: String = str(st.get("template", ""))
				if tpl == "":
					continue
				var tdef: Dictionary = Talismans.def_of(s.gd, tpl)
				if tdef.is_empty():
					continue
				var t_tier: int = int(st.get("tier", 0))
				var qty: int = Talismans.owned_talisman_qty(s.db, c.id, tpl, t_tier)
				var uses: int = mini(maxi(0, qty), stock_cap)
				var raw_el: String = str(tdef.get("element", "")).to_lower()
				var eng_el: String = str(scope_el.get(raw_el, raw_el)).to_lower()
				st["name"] = str(tdef.get("name", tpl))
				st["owned_qty"] = qty
				st["uses_per_fight"] = uses
				st["uses"] = uses
				st["remaining"] = uses
				st["category"] = str(tdef.get("category", "slotted_combat"))
				st["element"] = eng_el
				slotted_combat.append(st)
		var slotted_phu_bao: Dictionary = {}
		if not side_skip_consumables and c.slotted_phu_bao is Dictionary and not c.slotted_phu_bao.is_empty():
			var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
			var pb_rec: Dictionary = s.db.get_record("items", pb_id) if pb_id != "" else {}
			if not pb_rec.is_empty() and bool(pb_rec.get("is_phu_bao", false)):
				var pb_charges: int = int(pb_rec.get("charges", 0))
				if pb_charges > 0:
					var pb_tier: int = int(pb_rec.get("tier", 2))
					var pb_blind_auto: bool = bool(c.slotted_phu_bao.get("blind_auto_arm", pb_rec.get("blind_auto_arm", true)))
					var side_sit: String = str(side_prep.get("situation", "foreseen")).to_lower()
					var pb_armed: bool = pb_blind_auto if side_sit == "blind" else bool(side_prep.get("phu_bao_armed", false))
					var pb_raw_el: String = str(pb_rec.get("sealed_element", "")).to_lower()
					var pb_eng_el: String = str(scope_el.get(pb_raw_el, pb_raw_el)).to_lower()
					slotted_phu_bao = {
						"item_id": pb_id,
						"name": str(pb_rec.get("name", "Talisman Treasure")),
						"tier": pb_tier,
						"owner_realm": c.realm_index,
						"charges": pb_charges,
						"start_charges": pb_charges,
						"max_charges": int(pb_rec.get("max_charges", 3)),
						"sealed_art_id": str(pb_rec.get("sealed_art_id", "")),
						"sealed_element": pb_eng_el,
						"gap": maxi(0, pb_tier - c.realm_index),
						"armed": pb_armed,
						"blind_auto_arm": pb_blind_auto,
						"safety_latch_armed": pb_armed,
						"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])).duplicate(true),
					}
		return {"name": c.name, "realm": s.gd.realm_label(c.realm_index, c.stage), "roots": c.linh_can.describe(s.gd),
			"roots_grade": roots_grade, "roots_list": roots_list, "sect_name": sect_name, "techniques": techniques,
			"portrait": portrait_of(s, {"id": c.id, "cast_key": str(s.db.get_record("people", c.id).get("cast_key", "")), "gender": c.gender,
				"age": c.age, "realm_index": c.realm_index, "sect_id": c.sect_id}),
			"diagram": dview, "diagram_lines": Array(dinfo.get("a" if c == s.player else "b", {}).get("lines", [])),
			"arts": arts, "companions": Array(ci.get("side_info_companions", [])).duplicate(true),
			"overload_notes": Array(ci.get("overload_notes", [])).duplicate(),
			"wards": wards, "shields": shields, "body_shield": prof.body_shield, "block": prof.block,
			"evade": prof.evade, "crit": prof.crit, "reserved": prof.reserved, "feeds": prof.feeds.duplicate(true),
			"effects": prof.effects.map(func(e): return e.id), "effect_info": effect_info, "items": [],
			"slotted_combat": slotted_combat, "slotted_phu_bao": slotted_phu_bao,
			"sheet": {"ward_pts": prof.ward_pts, "ward_layer": prof.ward_layer, "drain": prof.drain, "resist": prof.resist.duplicate(),
				"soul_res": prof.soul_res, "divine_sense": prof.divine_sense, "crit_mult": prof.crit_mult, "hregen": prof.hregen,
				"healing": prof.healing, "power": str(s.power_of_person(c.id).get("text", ""))}}
	return {"ok": true, "rows": rows, "a": side_info.call(s.player, a), "b": side_info.call(foe, b),
		"winner": r.win_code(), "ending": FightResult.Ending.keys()[r.ending].to_lower(), "seconds": r.seconds,
		"engine_rules": engine_rules}


## A combat diagram for drawing (the Combat tab editor, its thumbnails, the fight screen; Formations rules 1-7):
## [param rec] at stored level [param level] for [param c], [param placement] the art per node, [param names] art id ->
## {name, icon}. Nodes: {n, polarity, words, pos, open, unlock, art, art_name, icon, slot (its index in the compiled
## art order, -1 when empty or closed)}; links: {kind, a, b, seconds, bend, open, unlock}; plus figure, level_eff,
## max_level, strength and the open node count. A copy.
static func diagram_view(gd: GameData, c: Character, rec: Dictionary, level: int, placement: Array, names: Dictionary, at_level: int = 0) -> Dictionary:
	if rec.is_empty():
		return {}
	var l_eff: int = at_level if at_level > 0 else Diagrams.level_eff(gd, level, c.skill_level("tran_phap"), c.has_capability(15), int(rec.get("max_level", 99)))
	var s_now: float = Diagrams.strength(gd, int(rec.get("grade", 0)), l_eff, 0.0)
	var nodes: Array = []
	var slot: int = 0
	for i in Array(rec.nodes).size():
		var nd: Dictionary = rec.nodes[i]
		var open: bool = Diagrams.is_open(nd, l_eff)
		var art: String = str(placement[i]) if i < placement.size() and placement[i] != null and open else ""
		if art != "" and not names.has(art):
			art = ""
		nodes.append({"n": i + 1, "polarity": str(nd.polarity), "words": Diagrams.rule_words(nd.rule, str(nd.polarity), s_now), "pos": Array(nd.get("pos", [0, 0])),
			"open": open, "unlock": int(nd.get("unlock", 1)), "art": art, "art_name": str(names.get(art, {}).get("name", "")),
			"icon": str(names.get(art, {}).get("icon", "")), "slot": slot if art != "" else -1})
		if art != "":
			slot += 1
	var links: Array = []
	for l in Array(rec.get("links", [])):
		var feed: bool = str(l.kind) == "feed"
		links.append({"kind": str(l.kind), "a": int(l.get("from", l.get("a", 0))), "b": int(l.get("to", l.get("b", 0))),
			"seconds": Diagrams.scaled(float(l.get("seconds", 0.0)), "+", s_now, 1.0) if feed else 0.0, "bend": float(l.get("bend", 0.0)),
			"open": Diagrams.is_open(l, l_eff), "unlock": int(l.get("unlock", 1))})
	return {"id": str(rec.id), "name": str(rec.get("name", "")), "name_vi": str(rec.get("name_vi", "")), "grade": int(rec.get("grade", 0)),
		"level": level, "level_eff": l_eff, "max_level": int(rec.get("max_level", 5)), "strength": s_now, "nodes": nodes, "links": links,
		"figure": Array(rec.get("figure", [])).duplicate(true), "open_nodes": Diagrams.open_count(rec, l_eff), "total_nodes": Array(rec.nodes).size(),
		"reserve_share": float(rec.get("reserve_share", 0.0)), "idea": str(rec.get("idea", "")), "taught_by": str(rec.get("taught_by", ""))}


## Every catalogue formation drawn at its highest level (the catalogue gallery screenshot; a wiki page later). Read-only.
static func formation_catalogue(s: GameSession) -> Array:
	var out: Array = []
	for rec in Array(Diagrams.cfg(s.gd).get("diagrams", [])):
		out.append(diagram_view(s.gd, s.player, rec, int(rec.get("max_level", 5)), [], {}, int(rec.get("max_level", 5))))
	return out


## The Combat tab's formation view (the diagram collection and editor; Formations UI Requirements): the Plain Row and
## every known diagram ({view, set, can, reason}), the Set one drawn with the player's arts in its nodes, the art pool
## ({id, name, icon, node}), the art slots, the lay preference, the lay fuel against the stones held, the reservation
## against the cap, and the share by situation. A copy; it never writes (ADR-0006).
static func formations(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c == null:
		return {}
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	var lib: Dictionary = gd.file("combat_library").get("arts", {})
	var names: Dictionary = {}
	var pool: Array = []
	if prof != null:
		for a in prof.arts:
			var aid: String = str(a.id)
			names[aid] = {"name": str(lib.get(aid, {}).get("name", aid)), "icon": art_icon(aid)}
			pool.append({"id": aid, "name": names[aid].name, "icon": names[aid].icon, "tags": Array(a.tags_s), "node": 0})
	var foreseen_p: Dictionary = Diagrams.player_foreseen_preset(c)
	var ambush_p: Dictionary = Diagrams.player_ambush_preset(c)
	var set_id: String = str(foreseen_p.get("id", ""))
	var ambush_id: String = str(ambush_p.get("id", ""))
	var placement: Array = Array(foreseen_p.get("placement", []))
	var ambush_placement: Array = Array(ambush_p.get("placement", []))
	for p in pool:
		var at: int = placement.find(p.id)
		p["node"] = at + 1
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) + int(sh.total("bonus_slots"))
	var known: Array = [{"id": "", "name": "Plain Row", "name_vi": "Nhất Tự Trận", "set": set_id == "", "ambush_set": ambush_id == "", "can": true, "reason": "",
		"view": {"id": "", "name": "Plain Row", "nodes": [], "links": [], "figure": [], "open_nodes": 0, "total_nodes": 0, "level": 1, "max_level": 1,
			"idea": "Your arts in plain slots, in your order: no rules, no reservation, no fuel. Everyone knows it."}}]
	for k in c.known_diagrams:
		var rec: Dictionary = Diagrams.record_of(gd, str(k.id))
		if rec.is_empty():
			continue
		var chk: Dictionary = s.diagram_check(rec, int(k.get("level", 1)))
		known.append({"id": str(k.id), "name": str(rec.name), "name_vi": str(rec.get("name_vi", "")), "set": set_id == str(k.id), "ambush_set": ambush_id == str(k.id),
			"can": bool(chk.ok), "reason": str(chk.reason),
			"view": diagram_view(gd, c, rec, int(k.get("level", 1)), placement if set_id == str(k.id) else [], names)})
	var current: Dictionary = {}
	var fuel: int = 0
	var reserved: float = 0.0
	if set_id != "":
		var rec2: Dictionary = Diagrams.record_of(gd, set_id)
		current = diagram_view(gd, c, rec2, int(foreseen_p.get("level", 1)), placement, names)
		if not current.is_empty():
			fuel = Diagrams.fuel(gd, int(current.open_nodes), int(rec2.get("grade", 0)), int(current.level_eff), c.realm_index)
			reserved = Diagrams.reserved(rec2, sh.total("reserve_eff_pct"))
	var ambush_current: Dictionary = {}
	var ambush_reserved: float = 0.0
	if ambush_id != "":
		var rec_a: Dictionary = Diagrams.record_of(gd, ambush_id)
		ambush_current = diagram_view(gd, c, rec_a, int(ambush_p.get("level", 1)), ambush_placement, names)
		if not ambush_current.is_empty():
			ambush_reserved = Diagrams.reserved(rec_a, sh.total("reserve_eff_pct"))
	var sh_cfg: Dictionary = Diagrams.cfg(gd).share
	var raise: Dictionary = s.diagram_raise_check(set_id) if set_id != "" else {}
	var lay_foreseen: bool = bool(foreseen_p.get("lay", true))
	return {"slots": slots, "set": set_id, "lay": lay_foreseen, "known": known, "current": current, "pool": pool, "raise": raise,
		"fuel": fuel, "stones": c.linh_thach, "reserved": reserved, "reserve_cap": CombatConstants.from_game_data(gd).reserve_cap,
		"shares": {"laid": float(sh_cfg.laid), "carried": float(sh_cfg.carried), "blind": float(sh_cfg.blind)},
		"event_waiting": s.has_pending_event(),
		"foreseen_set": set_id, "ambush_set": ambush_id, "ambush_current": ambush_current, "ambush_reserved": ambush_reserved,
		"presets": {
			"foreseen": {"id": set_id, "lay": lay_foreseen, "fuel": fuel, "reserved": reserved, "current": current.duplicate(true), "placement": placement.duplicate()},
			"ambush": {"id": ambush_id, "lay": false, "fuel": 0, "reserved": ambush_reserved, "current": ambush_current.duplicate(true), "placement": ambush_placement.duplicate()},
		}}


## Session-scoped ephemeral `ResourceLoader.exists()` memo stored inside non-serialized [member GameSession._read_cache]
## (zero `static var` on GameQuery per ADR-0006 & AC-GL-30).
static func _icon_cache(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	var ic_v: Variant = s._read_cache.get("_icon_exists", null)
	if ic_v is Dictionary:
		return ic_v as Dictionary
	var ic: Dictionary = {}
	s.cache_put("_icon_exists", ic)
	return ic


static func _res_exists(path: String, icon_cache: Dictionary, check_file: bool = false) -> bool:
	var hit: Variant = icon_cache.get(path, null)
	if hit != null:
		return bool(hit)
	var ok: bool = ResourceLoader.exists(path) or (check_file and FileAccess.file_exists(path))
	icon_cache[path] = ok
	return ok


## The painted icon of combat art [param art_id] (assets/icons/arts/art_<slug>.png), or "" when none is installed.
static func art_icon(art_id: String, icon_cache: Dictionary = {}) -> String:
	var slug: String = art_id.strip_edges().replace("-", "_").to_lower()
	if slug == "":
		return ""
	var path: String = "res://assets/icons/arts/art_%s.png" % slug
	if _res_exists(path, icon_cache, true):
		return path
	return ""


## Stateless lookup of parent art id for an inline art effect id (`combat_library.json` `arts[aid].effects[].id`).
static func _inline_effect_parent_art(gd: GameData, body: String, record_id: String) -> String:
	var arts: Dictionary = gd.file("combat_library").get("arts", {})
	var fallback: String = ""
	for aid in arts:
		var rec: Variant = arts[aid]
		if not (rec is Dictionary):
			continue
		for ef in Array((rec as Dictionary).get("effects", [])):
			if ef is Dictionary:
				var eid: String = str((ef as Dictionary).get("id", ""))
				if eid == body:
					return str(aid)
				if fallback == "" and eid == record_id:
					fallback = str(aid)
	return fallback


## The Effect a fight record id belongs to (combat_effects.json): a record id is "eff:<Effect name>" with an optional
## suffix (" phase 2", " (closes)", " closes"), so the longest Effect name it starts with is its Effect. Returns {name,
## rule} plus art_id and art_icon (when non-empty) for inline art effects; an unknown id comes back as its own name
## with no rule.
static func effect_of(gd: GameData, record_id: String) -> Dictionary:
	var body: String = record_id.trim_prefix("eff:")
	var lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var best: String = ""
	for name in lib:
		var n: String = str(name)
		if n.length() > best.length() and (body == n or body.begins_with(n + " ")):
			best = n
	var out: Dictionary = {"name": body, "rule": ""} if best == "" else {"name": best, "rule": str(lib[best].get("rule", ""))}
	var parent_art: String = _inline_effect_parent_art(gd, body, record_id)
	if parent_art != "":
		out["art_id"] = parent_art
		var aicon: String = art_icon(parent_art)
		if aicon != "":
			out["art_icon"] = aicon
	return out


## A sect's notable members for its window (the round-3 mock-up): the head, then the elders and the highest ranks after,
## up to [code]ui_windows.json sect.notables[/code] (default 4), each with rank, realm and portrait fields.
static func _sect_notables(s: GameSession, rec: Dictionary) -> Array:
	var n: int = int(s.gd.file("ui_windows").get("sect", {}).get("notables", 4))
	if n <= 0:
		return []
	var ladder: Array = Array(s.gd.world_gen().sects.rank_ladder)
	var rank_idx: Dictionary = {}
	for i in ladder.size():
		rank_idx[str(ladder[i])] = i
	var top_p: Array = []
	var top_k: PackedInt32Array = PackedInt32Array()
	var db: WorldDB = s.db
	for pid in Array(rec.get("members", [])):
		var p: Dictionary = db.get_record("people", str(pid))
		if p.is_empty() or not bool(p.get("alive", true)):
			continue
		var rk: int = int(rank_idx.get(str(p.get("sect_rank", "")), -1))
		var key: int = (rk + 1) * 16 + clampi(int(p.get("realm_index", 0)), 0, 15)
		var cur_sz: int = top_p.size()
		if cur_sz >= n and key <= top_k[n - 1]:
			continue
		var pos: int = cur_sz
		while pos > 0 and key > top_k[pos - 1]:
			pos -= 1
		if cur_sz < n:
			top_p.insert(pos, p)
			top_k.insert(pos, key)
		else:
			top_p.insert(pos, p)
			top_p.resize(n)
			top_k.insert(pos, key)
			top_k.resize(n)
	var out: Array = []
	for p in top_p:
		out.append({"id": str(p.id), "name": str(p.get("name", "")), "rank": s.sect_members.rank_name(str(p.get("sect_rank", ""))) if s.sect_members != null else "",
			"realm_label": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))), "portrait": portrait_of(s, p)})
	return out


## The painted icon of technique definition [param d] (tools/asset-pipeline/icons/gen_tech_icons.py): its own
## assets/icons/techniques/tech_<tech_id>.png when one was painted for it, else the type's
## tech_<kind>_<element>_<band>.png (kind main / secret / body; element the one it names, "multi" for several; band low
## for Hoàng and Huyền giai, high for Địa and Thiên). "" when neither exists.
static func tech_icon(d: Dictionary, icon_cache: Dictionary = {}) -> String:
	var tid: String = str(d.get("tech_id", d.get("id", ""))).replace("-", "_").to_lower()
	if tid != "":
		var own: String = "res://assets/icons/techniques/tech_%s.png" % tid
		if _res_exists(own, icon_cache):
			return own
	var kind: String = str(d.get("tech_kind", "main"))
	var els: Array = Array(d.get("names", d.get("elements", [])))
	var el: String = "body" if kind == "body" else (str(els[0]) if els.size() == 1 else "multi")
	if not el in ["kim", "moc", "thuy", "hoa", "tho", "multi", "body"]:
		el = "multi"
	var band: String = "high" if int(d.get("tier", 0)) >= 2 else "low"
	var path: String = "res://assets/icons/techniques/tech_%s_%s_%s.png" % [kind if kind in ["main", "secret", "body"] else "main", el, band]
	return path if _res_exists(path, icon_cache) else ""


## The painted icon of item record [param it] (tools/asset-pipeline/icons/gen_item_icons.py): res:// path of
## assets/icons/items/<kind>_<template>.png (an artifact by its base, or a named legendary one by its own
## named_<id>.png; a công pháp manual by its first element), or "" when the template has none yet.
static func item_icon(it: Dictionary, icon_cache: Dictionary = {}) -> String:
	var k: String = str(it.get("kind", ""))
	var key: String = ""
	match k:
		"artifact":
			key = "artifact_" + str(it.get("base", ""))
			var named_id: String = str(it.get("named", ""))
			if named_id != "":   # a named item's own icon, or none yet: the placeholder, never its base's
				var named: String = "res://assets/icons/items/named_%s.png" % named_id
				return named if _res_exists(named, icon_cache) else ""
		"cong_phap":
			if str(it.get("tech_id", "")) != "":
				var ticon: String = tech_icon(it, icon_cache)
				if ticon != "":
					return ticon
			var els: Array = Array(it.get("elements", it.get("names", [])))
			var e: String = str(els[0]).to_lower() if not els.is_empty() else ""
			key = "cong_phap_" + str({"metal": "kim", "wood": "moc", "water": "thuy", "fire": "hoa", "earth": "tho"}.get(e, e))
		"diagram_manual":   # one painted icon for every formation manual (a rolled scroll with a glowing array)
			key = "diagram_manual"
		_:
			key = "%s_%s" % [k, str(it.get("template", ""))]
	var path: String = "res://assets/icons/items/%s.png" % key
	if _res_exists(path, icon_cache):
		return path
	return "res://assets/icons/items/cong_phap_.png" if k == "cong_phap" and _res_exists("res://assets/icons/items/cong_phap_.png", icon_cache) else ""


## Resolves the painted portrait path for a Spirit Beast record [param rec]: returns an explicit
## [code]portrait_path[/code] when set and present, else the authored cast portrait
## [code]res://assets/portraits/cast/<cast_key>.webp[/code] (from [code]cast_key[/code] or
## [code]key[/code]). Returns [code]""[/code] for unpainted/wild beasts so callers preserve
## [PlaceholderArt] stripes.
static func beast_portrait_path(rec: Dictionary, icon_cache: Dictionary = {}) -> String:
	var explicit_path: String = str(rec.get("portrait_path", ""))
	if explicit_path != "" and _res_exists(explicit_path, icon_cache):
		return explicit_path
	var ck: String = str(rec.get("cast_key", ""))
	if ck == "":
		ck = str(rec.get("key", ""))
	if ck != "":
		var p: String = "res://assets/portraits/cast/%s.webp" % ck
		if _res_exists(p, icon_cache):
			return p
	return ""


## Formats a talent's C3 grade display (Character Stats rule 5, amended 2026-11-25; AC-NT-39):
## returns [param eff_grade] alone when it matches [param base_grade]; otherwise names the base grade
## and each NPC Traits talent tier on that talent (e.g. "Thượng (base Trung, Genius +20)").
static func format_talent_grade(eff_grade: String, base_grade: String, talent_tiers: Array) -> String:
	if eff_grade == base_grade:
		return eff_grade
	var tier_str: String = ""
	for ts in talent_tiers:
		if ts is Dictionary:
			tier_str += ", %s %+d" % [str(ts.get("name", "")), int(roundf(float(ts.get("value", 0.0))))]
	return "%s (base %s%s)" % [eff_grade, base_grade, tier_str]


## A person's traits (NPC Traits #42, assets/data/traits.json) for a window: in ten-kind order
## (personality, calling, upbringing, talent, path, lifestyle, health, coping, fate, gained), each
## {group, id, name, name_vi, icon (res:// path of its medallion, "" when none), lines (stat lines with
## optional [scope] suffix), leans}. [param nt] is a record's npc_traits. A copy.
static func traits_view(gd: GameData, nt: Dictionary, icon_cache: Dictionary = {}) -> Array:
	var tr_data: Dictionary = gd.file("traits")
	var out: Array = []
	var fmt_row := func(m: Dictionary) -> String:
		var s: String = gd.format_mod(str(m.get("stat", "")), float(m.get("value", 0.0)))
		var scope: Array = Array(m.get("scope", []))
		if not scope.is_empty():
			var parts: Array = []
			for sc in scope:
				parts.append(str(sc))
			s += " [%s]" % ", ".join(parts)
		return s
	for group in ["personality", "calling", "upbringing", "talent", "path", "lifestyle", "health", "coping", "fate", "gained"]:
		var raw: Variant = nt.get(group)
		var entries: Array = []
		if raw is Array:
			entries = raw
		elif raw is Dictionary:
			if not (raw as Dictionary).is_empty() and str((raw as Dictionary).get("id", "")) != "":
				entries = [raw]
		elif raw != null and str(raw) != "":
			entries = [raw]
		var table: Array = Array(tr_data.get("callings" if group == "calling" else group, []))
		for entry in entries:
			var tid: String = str((entry as Dictionary).get("id", "")) if entry is Dictionary else str(entry)
			if tid == "":
				continue
			var rec: Dictionary = {}
			for r in table:
				if str(r.get("id", "")) == tid:
					rec = r
					break
			var name_str: String = str(rec.get("name", tid))
			var name_vi_str: String = str(rec.get("name_vi", ""))
			var lines: Array = []
			var tier_val: int = 0
			if group == "talent":
				var tiers: Array = Array(rec.get("tiers", []))
				tier_val = clampi(int((entry as Dictionary).get("tier", 1)) if entry is Dictionary else 1, 1, maxi(tiers.size(), 1))
				var idx: int = tier_val - 1
				var tnames: Array = Array(rec.get("tier_names", []))
				var tnames_vi: Array = Array(rec.get("tier_names_vi", []))
				if idx < tnames.size():
					name_str = str(tnames[idx])
				if idx < tnames_vi.size():
					name_vi_str = str(tnames_vi[idx])
				if idx < tiers.size():
					var td: Dictionary = tiers[idx]
					var t_adds: Dictionary = td.get("talent", {})
					for stat_k in t_adds:
						lines.append(gd.format_mod(str(stat_k), float(t_adds[stat_k])))
					for m in Array(td.get("rows", [])):
						lines.append(fmt_row.call(m))
			else:
				if group == "coping" and entry is Dictionary and bool((entry as Dictionary).get("hardened", false)):
					name_str += " (hardened)"
				for key in ["boon", "rows", "cost"]:
					for m in Array(rec.get(key, [])):
						lines.append(fmt_row.call(m))
			var icon: String = "res://assets/icons/traits/%s.png" % tid
			var more: Array = []
			var less: Array = []
			var tags: Dictionary = rec.get("tags", {})
			for tag in tags:
				(more if float(tags[tag]) >= 1.0 else less).append(str(tag).replace("_", " "))
			var leans: String = ("Leans to: " + ", ".join(more)) if not more.is_empty() else ""
			if not less.is_empty():
				leans += ("; " if leans != "" else "") + "less: " + ", ".join(less)
			out.append({
				"group": group, "id": tid, "name": name_str, "name_vi": name_vi_str, "tier": tier_val,
				"icon": icon if _res_exists(icon, icon_cache) else "", "lines": lines, "leans": leans,
			})
	return out


## Read-only deep copy of the traits data table from [GameData] (ADR-0006 & ADR-0012: frontends
## read trait metadata through GameQuery rather than bypassing GameData via FileAccess).
static func traits_data(s: GameSession) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	return s.gd.file("traits").duplicate(true)


## Precomputed talent tier lookup map ({trait_id: {tier_name_lower: tier_int}}) from [param s]'s
## [GameData] (for [method CharacterWindow.configure_talent_tiers], ADR-0012). Returns a fresh copy.
static func talent_tier_map(s: GameSession) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	return talent_tier_map_from_data(s.gd)


## Precomputed talent tier lookup map ({trait_id: {tier_name_lower: tier_int}}) from [param gd].
static func talent_tier_map_from_data(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var out: Dictionary = {}
	var tr_data: Dictionary = gd.file("traits")
	for rec in Array(tr_data.get("talent", [])):
		if not (rec is Dictionary):
			continue
		var tid: String = str((rec as Dictionary).get("id", ""))
		if tid == "":
			continue
		var by_name: Dictionary = {}
		var tnames: Array = Array((rec as Dictionary).get("tier_names", []))
		for i in tnames.size():
			by_name[str(tnames[i]).to_lower()] = i + 1
		var tnames_vi: Array = Array((rec as Dictionary).get("tier_names_vi", []))
		for i in tnames_vi.size():
			by_name[str(tnames_vi[i]).to_lower()] = i + 1
		out[tid] = by_name
	return out


## What a portrait is chosen from (PortraitPicker, user decision 2026-11-24 "Set + special characters"), for a person
## record (or the player's to_dict): the cast key when the person is one of the fixed cast; else sex, how old they look
## (age over the realm's lifespan: a cultivator ages slowly), the dress (a great sect's own, a minor sect's alignment, or
## loose) and the tier (Kết Đan and up wear rich robes). A copy.
static func portrait_of(s: GameSession, p: Dictionary) -> Dictionary:
	return portrait_fields(s.gd, p, s.db.get_record("sects", str(p.get("sect_id", ""))))


## [method portrait_of] from the data alone: [param p] a person record, [param sect] their sect record ({} when loose).
static func portrait_fields(gd: GameData, p: Dictionary, sect: Dictionary) -> Dictionary:
	var ri: int = int(p.get("realm_index", 0))
	var life: float = float(gd.realm(ri).get("lifespan", 120.0))
	var frac: float = float(p.get("age", 16.0)) / maxf(1.0, life)
	var look: String = "youth" if frac < 0.3 else ("elder" if frac > 0.75 else "prime")
	var dress: String = "loose"
	if not sect.is_empty():
		dress = str(sect.get("key", "")) if str(sect.get("kind", "")) == "great" else "minor_" + str(sect.get("alignment", "trung"))
	return {"id": str(p.get("id", "")), "cast": str(p.get("cast_key", "")), "sex": "f" if str(p.get("gender", "male")) == "female" else "m",
		"look": look, "dress": dress, "tier": "high" if ri >= 2 else "low", "alive": bool(p.get("alive", true))}


static func _shown(s: GameSession, p: Dictionary) -> bool:
	if bool(p.get("hidden", false)):
		return false
	return s.knowledge == null or str(p.id) == str(s.player.location_id) or s.knowledge.knows_place(str(p.id))


static func _place_view(s: GameSession, p: Dictionary) -> Dictionary:
	var v: Dictionary = p.duplicate(true)
	v["region_name"] = str(s.db.get_record("regions", str(p.get("region_id", ""))).get("name", ""))
	var holder: String = str(p.get("holder", ""))
	v["holder_name"] = str(s.db.get_record("sects", holder).get("name", holder)) if holder != "" else ""
	var qi: Dictionary = p.get("qi", {})
	v["land_match"] = LandQi.land_match_total(s.player, s.gd, qi) if not qi.is_empty() else 0.0
	v["here"] = str(p.id) == str(s.player.location_id)
	v["known"] = true
	return v


# --- Heavenly Tribulation (#22) & Codex / Succession (#12) Read-Only Views -----------

## Read-only. Previews the active Heavenly Tribulation step, boss pool with draw weights, player setup,
## and escape-art warning as a deep copy. Never calls the wave draw or mutates session state (AC-TK-80, 81).
static func tribulation_preview(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	return s.tribulation_preview().duplicate(true)


## Read-only. Deep copy of the last tribulation result (per-wave summaries, FightLogRows, tempered buff,
## and pending reward choices). Never mutates session state (AC-TK-58, 59, 82, 83).
static func tribulation_result(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	var out: Dictionary = s.last_tribulation.duplicate(true) if not s.last_tribulation.is_empty() else {}
	out["pending_reward"] = s.pending_tribulation_reward.duplicate(true)
	return out


## Read-only. Playthrough mode, lifecycle status, id, karma, and death_reloaded metadata.
static func playthrough_meta(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	return {
		"playthrough_mode": s.playthrough_mode,
		"playthrough_status": s.playthrough_status,
		"playthrough_id": s.playthrough_id,
		"tribulation_enabled": s.tribulation_enabled,
		"karma": s.karma,
		"death_reloaded": s.death_reloaded,
		"is_heir_life": s.is_heir_life,
		"k_new_this_life": s.k_new_this_life,
		"recognition_used": s.recognition_used,
		"recognition_max": KarmicRules.recognition_max(s.gd) if s.gd != null else 2,
	}


## Read-only. Overview of all 10 Codex books with seen/known/total counts and metadata (AC-CK-19).
static func codex_overview(s: GameSession) -> Dictionary:
	if s == null or s.codex == null or s.codex_store == null:
		return {"books": [], "total_entries": 0, "lives_count": 0, "notice": ""}
	var books_out: Array = []
	for bm in s.codex.books_meta():
		var bid: String = str(bm.get("id", ""))
		var counts: Dictionary = s.codex_store.count_book(bid)
		books_out.append({
			"id": bid,
			"name": str(bm.get("name", bid)),
			"effect": str(bm.get("effect", "")),
			"counts_for_karma": bool(bm.get("counts_for_karma", true)),
			"has_known_tier": bool(bm.get("has_known_tier", true)),
			"seen": int(counts.get("seen", 0)),
			"known": int(counts.get("known", 0)),
			"total": int(counts.get("total", 0)),
		})
	return {
		"books": books_out,
		"total_entries": s.codex_store.total_entries(),
		"lives_count": s.codex_store.lives.size(),
		"notice": s.codex_store.load_notice,
	}


## Read-only. Detailed deep-copy view of one Codex book [param book_id] (entries with seen/known levels,
## descriptions, gameplay effects, and candidate-only regions/sites for known secrets — never rolled sites; AC-CK-14, 19).
static func codex_book(s: GameSession, book_id: String) -> Dictionary:
	if s == null or s.codex == null or s.codex_store == null:
		return {"id": book_id, "name": book_id, "effect": "", "seen": 0, "known": 0, "total": 0, "entries": []}
	var meta: Dictionary = s.codex.book_meta(book_id)
	var counts: Dictionary = s.codex_store.count_book(book_id)
	return {
		"id": book_id,
		"name": str(meta.get("name", book_id)),
		"effect": str(meta.get("effect", "")),
		"counts_for_karma": bool(meta.get("counts_for_karma", true)),
		"has_known_tier": bool(meta.get("has_known_tier", true)),
		"seen": int(counts.get("seen", 0)),
		"known": int(counts.get("known", 0)),
		"total": int(counts.get("total", 0)),
		"entries": s.codex.visible_entries(book_id).duplicate(true),
	}


## Read-only. Deep-copied Achievements (Thành Tựu) profile snapshot for UI/terminal display
## (ADR-0006, achievements.md Rules 8 & 10, Formula F5, AC-AC-18).
## Strictly pure-peek: never mutates `WorldDB`, `rng`, or `AchievementStore` (peeks `store.load_notice`
## without calling `take_notice()`). Accepts `s == null` with an explicit [param book] for start-menu
## inspection (or `s == null, book == null` returning an empty well-formed snapshot).
static func achievements_view(s: GameSession, book: _Achievements = null) -> Dictionary:
	var active_book: _Achievements = book
	if active_book == null and s != null:
		active_book = s.achievements
	var elig: Dictionary = _achievements_eligibility(s)
	if active_book == null or active_book.store == null:
		var empty_tiers: Array[int] = []
		return {
			"total": 0,
			"earned_count": 0,
			"pct": 0.0,
			"categories": [],
			"eligibility": elig,
			"hoa_than_root_tiers": empty_tiers,
			"notice_key": "",
			"notice_params": {},
			"notice": "",
		}.duplicate(true)

	var hoa_than_tiers: Array[int] = []
	var seen_tiers: Dictionary = {}
	var raw_tiers: Variant = active_book.store.meta.get("hoa_than_root_tiers", [])
	if raw_tiers is Array:
		for raw_t in (raw_tiers as Array):
			var ti: int = int(raw_t)
			if ti >= 1 and ti <= 5 and not seen_tiers.has(ti):
				seen_tiers[ti] = true
				hoa_than_tiers.append(ti)
	hoa_than_tiers.sort()

	var cat_order: Array = []
	var cat_map: Dictionary = {}
	for raw_c in active_book.categories():
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var cid: String = str(cd.get("id", ""))
		if cid == "" or cat_map.has(cid):
			continue
		var cat_obj: Dictionary = {
			"id": cid,
			"name_key": "ui.achievements.cat." + cid,
			"name": str(cd.get("name", cid)),
			"earned_count": 0,
			"total": 0,
			"entries": [],
		}
		cat_order.append(cat_obj)
		cat_map[cid] = cat_obj

	var total: int = 0
	var earned_count: int = 0
	var uncategorized: Array = []
	var uncategorized_earned: int = 0
	var seen_ids: Dictionary = {}
	for raw_a in active_book.all():
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "" or seen_ids.has(aid):
			continue
		seen_ids[aid] = true
		var cid: String = str(a.get("category", ""))
		var is_earned: bool = active_book.store.has(aid)
		var rec: Dictionary = {}
		if is_earned:
			var raw_rec: Variant = active_book.store.earned.get(aid, {})
			if raw_rec is Dictionary:
				rec = raw_rec as Dictionary

		var progress_key: String = ""
		var progress_params: Dictionary = {}
		var progress_text: String = ""
		var cond: Variant = a.get("condition", {})
		if cond is Dictionary and str((cond as Dictionary).get("type", "")) == "root_tier_mastery":
			var prog: Dictionary = _root_tier_mastery_progress(cond as Dictionary, seen_tiers)
			progress_key = str(prog.get("progress_key", ""))
			progress_params = Dictionary(prog.get("progress_params", {}))
			progress_text = str(prog.get("progress_text", ""))

		var entry: Dictionary = {
			"id": aid,
			"name": str(a.get("name", aid)),
			"desc": str(a.get("desc", "")),
			"category": cid,
			"one_life": bool(a.get("one_life", false)),
			"requires_tribulation": bool(a.get("requires_tribulation", false)),
			"earned": is_earned,
			"life": str(rec.get("life", "")) if is_earned else "",
			"year": int(rec.get("year", 0)) if is_earned else 0,
			"age": int(rec.get("age", 0)) if is_earned else 0,
			"progress_key": progress_key,
			"progress_params": progress_params,
			"progress_text": progress_text,
		}
		total += 1
		if is_earned:
			earned_count += 1
		if cat_map.has(cid):
			var cobj: Dictionary = cat_map[cid]
			(cobj["entries"] as Array).append(entry)
			cobj["total"] = int(cobj["total"]) + 1
			if is_earned:
				cobj["earned_count"] = int(cobj["earned_count"]) + 1
		else:
			uncategorized.append(entry)
			if is_earned:
				uncategorized_earned += 1

	if not uncategorized.is_empty():
		cat_order.append({
			"id": "_other",
			"name_key": "ui.achievements.cat._other",
			"name": "Other",
			"earned_count": uncategorized_earned,
			"total": uncategorized.size(),
			"entries": uncategorized,
		})

	var pct: float = 0.0 if total == 0 else (100.0 * float(earned_count) / float(total))
	var raw_notice: String = str(active_book.store.load_notice)
	return {
		"total": total,
		"earned_count": earned_count,
		"pct": pct,
		"categories": cat_order,
		"eligibility": elig,
		"hoa_than_root_tiers": hoa_than_tiers,
		"notice_key": "ui.achievements.notice.store" if raw_notice != "" else "",
		"notice_params": {"message": raw_notice} if raw_notice != "" else {},
		"notice": raw_notice,
	}.duplicate(true)


static func _achievements_eligibility(s: GameSession) -> Dictionary:
	var reason_entries: Array = []
	var reasons: Array[String] = []
	if s == null or s.player == null:
		var msg: String = "No active life in progress (start a Fated life to earn achievements)."
		reason_entries.append({"reason_key": "ui.achievements.eligibility.no_active_life", "params": {}})
		reasons.append(msg)
		return {
			"can_earn_normal": false,
			"can_earn_one_life": false,
			"can_earn_tribulation": false,
			"birth_mode": "",
			"cheated": false,
			"playthrough_mode": "",
			"death_reloaded": false,
			"tribulation_enabled": true,
			"reason_entries": reason_entries,
			"reasons": reasons,
		}
	var c: Character = s.player
	var birth_mode: String = str(c.birth_mode)
	var cheated: bool = bool(s.cheated)
	var mode: String = str(s.playthrough_mode)
	var death_reloaded: bool = bool(s.death_reloaded)
	var trib_on: bool = bool(s.tribulation_enabled)
	var enabled: bool = _Achievements.enabled_for(c)
	var can_normal: bool = enabled and not cheated
	var can_one_life: bool = can_normal and _Achievements.one_life_eligible(s)
	var can_trib: bool = can_normal and trib_on

	if not enabled:
		var m_sm: String = "Self-made (Tự Định) life: achievements are disabled."
		reason_entries.append({"reason_key": "ui.achievements.eligibility.self_made", "params": {"birth_mode": birth_mode}})
		reasons.append(m_sm)
	if cheated:
		var m_ch: String = "Debug commands, buildgen, or --set overrides were used in this playthrough: achievements are disabled."
		reason_entries.append({"reason_key": "ui.achievements.eligibility.cheated", "params": {}})
		reasons.append(m_ch)
	if mode == KarmicRules.MODE_CONTINUE:
		var m_ct: String = "Continue mode playthrough: [One Life] prestige achievements are unavailable."
		reason_entries.append({"reason_key": "ui.achievements.eligibility.continue_mode", "params": {"playthrough_mode": mode}})
		reasons.append(m_ct)
	elif mode == KarmicRules.MODE_ONE_LIFE:
		if death_reloaded:
			var m_dr: String = "One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked."
			reason_entries.append({"reason_key": "ui.achievements.eligibility.death_reloaded", "params": {}})
			reasons.append(m_dr)
		elif str(s.playthrough_id) == "":
			var m_id: String = "Missing playthrough identifier (playthrough_id): [One Life] prestige achievements are blocked."
			reason_entries.append({"reason_key": "ui.achievements.eligibility.missing_playthrough_id", "params": {}})
			reasons.append(m_id)
	if not trib_on:
		var m_tr: String = "Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked."
		reason_entries.append({"reason_key": "ui.achievements.eligibility.tribulation_off", "params": {}})
		reasons.append(m_tr)

	return {
		"can_earn_normal": can_normal,
		"can_earn_one_life": can_one_life,
		"can_earn_tribulation": can_trib,
		"birth_mode": birth_mode,
		"cheated": cheated,
		"playthrough_mode": mode,
		"death_reloaded": death_reloaded,
		"tribulation_enabled": trib_on,
		"reason_entries": reason_entries,
		"reasons": reasons,
	}


static func _root_tier_mastery_progress(cond: Dictionary, seen_tiers: Dictionary) -> Dictionary:
	var req_tiers: Array[int] = []
	var seen_req: Dictionary = {}
	var raw_req: Variant = cond.get("tiers", [1, 2, 3, 4, 5])
	if raw_req is Array:
		for raw_t in (raw_req as Array):
			var ti: int = int(raw_t)
			if not seen_req.has(ti):
				seen_req[ti] = true
				req_tiers.append(ti)
	req_tiers.sort()
	var completed: Array[int] = []
	var remaining: Array[int] = []
	for ti in req_tiers:
		if seen_tiers.has(ti):
			completed.append(ti)
		else:
			remaining.append(ti)
	var completed_strs: PackedStringArray = PackedStringArray()
	for ti in completed:
		completed_strs.append(str(ti))
	var remaining_strs: PackedStringArray = PackedStringArray()
	for ti in remaining:
		remaining_strs.append(str(ti))
	var text: String = ""
	if completed.is_empty():
		text = "%d / %d root tiers (remaining: %s)" % [0, req_tiers.size(), ", ".join(remaining_strs)]
	elif remaining.is_empty():
		text = "%d / %d root tiers (completed: %s)" % [completed.size(), req_tiers.size(), ", ".join(completed_strs)]
	else:
		text = "%d / %d root tiers (completed: %s; remaining: %s)" % [
			completed.size(),
			req_tiers.size(),
			", ".join(completed_strs),
			", ".join(remaining_strs),
		]
	return {
		"progress_key": "ui.achievements.progress.root_tier_mastery",
		"progress_params": {
			"earned": completed.size(),
			"total": req_tiers.size(),
			"earned_tiers": completed,
			"remaining_tiers": remaining,
			"required_tiers": req_tiers,
		},
		"progress_text": text,
	}


## Read-only. Full Codex view combining the 10 Codex books (overview counts + per-book visible entries)
## plus the synthetic 11th Achievements (Thành Tựu) book descriptor (`counts_for_karma: false`,
## `has_known_tier: false`) and embedded `achievements` snapshot (AC-CK-14, AC-CK-19, AC-AC-19).
## Strictly pure-peek: never mutates `WorldDB`, `CodexStore`, `AchievementStore`, or `rng`.
static func codex_view(s: GameSession) -> Dictionary:
	var ov: Dictionary = codex_overview(s)
	var books: Array = Array(ov.get("books", [])).duplicate(true)
	var by_book: Dictionary = {}
	for b in books:
		var bid: String = str(b.get("id", ""))
		by_book[bid] = codex_book(s, bid)
	var av: Dictionary = achievements_view(s)
	books.append({
		"id": "achievements",
		"name_key": "ui.codex.book.achievements",
		"name": "Achievements (Thành Tựu)",
		"effect": "",
		"counts_for_karma": false,
		"has_known_tier": false,
		"earned": int(av.get("earned_count", 0)),
		"total": int(av.get("total", 0)),
	})
	ov["books"] = books
	ov["by_book"] = by_book
	ov["achievements"] = av
	return ov.duplicate(true)


## Read-only. Succession screen view (epitaph, karma, heirs with portraits & costs, lineage survival,
## rebirth origins, perk-extra bounds). Never mutates session state or RNG (AC-CK-18).
static func succession_view(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	var opts: Dictionary = s.succession_options().duplicate(true)
	var heirs_with_portraits: Array = []
	for h in Array(opts.get("heirs", [])):
		var hc: Dictionary = Dictionary(h).duplicate(true)
		var prec: Dictionary = s.db.get_record("people", str(hc.get("id", ""))) if s.db != null else {}
		hc["portrait"] = portrait_of(s, prec) if not prec.is_empty() else {}
		heirs_with_portraits.append(hc)
	opts["heirs"] = heirs_with_portraits
	return opts


## Read-only. Alchemy recipes with Codex remembered status and current craftability (AC-CK-13).
## Materials, Đan Đạo level, and success odds stay unchanged by Codex knowledge.
static func recipes_view(s: GameSession) -> Array:
	if s == null or s.player == null:
		return []
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var dan_lv: int = c.skill_level(Alchemy.SKILL)
	var out: Array = []
	for r in s.gd.recipes():
		var rid: String = str(r.get("id", ""))
		var remembered: bool = s.codex != null and s.codex.is_recipe_known(rid)
		var req_lv: int = int(r.get("min_level", 0))
		var level_ok: bool = dan_lv >= req_lv
		var ing: Dictionary = s.alchemy.find_ingredients(c, r) if s.alchemy != null else {"ok": false}
		var chance: float = s.alchemy.success_chance(c, sh, r).total if s.alchemy != null else 0.0
		out.append({
			"id": rid,
			"name": str(r.get("name", rid)),
			"desc": str(r.get("desc", "")),
			"min_level": req_lv,
			"difficulty": int(r.get("difficulty", 50)),
			"price": int(r.get("price", 0)),
			"remembered": remembered,
			"level_ok": level_ok,
			"has_ingredients": bool(ing.get("ok", false)),
			"usable": level_ok and bool(ing.get("ok", false)),
			"chance": chance,
		})
	return out


# --- Event Engine (#23) & Template Quests (#31) Read-Only Views -----------------------

## Read-only. Active non-quest Event Engine stories for the player:
## [{id, story_id, name, stage, stage_label, last_event, budget_left, items_left, timeout_left}].
static func event_stories(s: GameSession) -> Array:
	if s == null or s.player == null or s.db == null:
		return []
	var out: Array = []
	var now_s: int = s.season_index()
	for st in _EventStore.active_stories(s.db, s.player.id, false):
		var sid_def: String = str(st.get("story_id", ""))
		var stage_id: String = str(st.get("stage", ""))
		var stage_label: String = stage_id
		if s.templates != null:
			var st_def: Dictionary = s.templates.get_story(sid_def)
			for sd in Array(st_def.get("stages", [])):
				if sd is Dictionary and str((sd as Dictionary).get("id", "")) == stage_id:
					stage_label = str((sd as Dictionary).get("label", (sd as Dictionary).get("name", stage_id)))
					break
		var ch_id: String = str(st.get("chain_id", ""))
		var cb: Dictionary = _EventStore.get_chain_budget(s.db, ch_id) if ch_id != "" else {}
		var b_left: int = int(roundf(float(Dictionary(cb.get("left", {})).get("linh_thach", 0.0)))) if not cb.is_empty() else 0
		var i_left: int = maxi(0, int(cb.get("items_max", 0)) - int(cb.get("items_used", 0))) if not cb.is_empty() else 0
		var timeout_at: int = int(st.get("started_season", now_s)) + int(st.get("timeout_seasons", 24))
		out.append({
			"id": str(st.get("id", "")),
			"story_id": sid_def,
			"name": str(st.get("name", sid_def)),
			"stage": stage_id,
			"stage_label": stage_label,
			"last_event": str(st.get("last_event", "")),
			"budget_left": b_left,
			"items_left": i_left,
			"timeout_left": maxi(0, timeout_at - now_s),
		})
	return out


## Read-only. Recent player-relevant news and uncovered chronicles: {news: Array, annals_uncovered: Array}.
## Strictly excludes hidden chronicles where [method EventEngine.is_hidden_chronicle] is true (AC-WG-56).
static func event_news(s: GameSession, limit: int = 50) -> Dictionary:
	if s == null or s.player == null or s.db == null:
		return {"news": [], "annals_uncovered": []}
	var news: Array = []
	var annals: Array = []
	var all_ev: Array = s.db.all("events")
	var cap: int = maxi(0, limit)
	for i in range(all_ev.size() - 1, -1, -1):
		var ev: Dictionary = all_ev[i]
		if _EventEngine.is_hidden_chronicle(ev):
			continue
		var data: Dictionary = Dictionary(ev.get("data", {}))
		if bool(data.get("uncovered", false)) and annals.size() < cap:
			annals.append(ev.duplicate(true))
		if news.size() < cap and _EventEngine.is_news_for_player(s.db, ev, s.player.id):
			news.append(ev.duplicate(true))
		if news.size() >= cap and annals.size() >= cap:
			break
	return {
		"news": news,
		"annals_uncovered": annals,
	}


## Read-only. Full Template Quests (#31) journal view:
## {active_cap, active, offers, board, completed, stories, gain_total_w, gain_cap_w, can_gain_boon}.
## Never mutates WorldDB, QuestBoard, or RNG.
static func quests_journal(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.quests == null:
		return {
			"active_cap": 3,
			"active": [],
			"offers": [],
			"board": [],
			"completed": [],
			"stories": [],
			"gain_total_w": 0.0,
			"gain_cap_w": 48.0,
			"can_gain_boon": false,
		}
	var c: Character = s.player
	var cfg: Dictionary = _QuestRules.config(s.gd)
	var cap: int = int(cfg.get("active_cap", 3))
	var room: Dictionary = _QuestRules.lasting_gain_room(s.gd, float(c.quest_gain_total_w), int(c.quest_tree_points_used))
	var active_views: Array = []
	for q in s.quests.active_quests(c.id):
		active_views.append(_quest_entry_view(s, q))
	var offer_views: Array = []
	for q in s.quests.offered_quests(c.id):
		offer_views.append(_quest_entry_view(s, q))
	var board_views: Array = []
	if s.quest_board != null and s.quest_board.has_board(c.location_id):
		for bq in s.quest_board.list_board(c.location_id):
			board_views.append(_quest_entry_view(s, bq))
	var completed_views: Array = []
	for q in s.quests.ended_quests(c.id):
		completed_views.append(_quest_entry_view(s, q))
	return {
		"active_cap": cap,
		"active": active_views,
		"offers": offer_views,
		"board": board_views,
		"completed": completed_views,
		"stories": event_stories(s),
		"gain_total_w": float(c.quest_gain_total_w),
		"gain_cap_w": float(cfg.get("quest_gain_cap_w", 48.0)),
		"can_gain_boon": float(room.get("allowed_w", 0.0)) > 0.0,
	}


## Read-only. Full Wave 4 Quest Offer sheet view for [param quest_id] (AC-QS-79..81, 89, 119, 128).
## Looks up both offered quests in WorldDB and current place's QuestBoard without mutating anything.
static func quest_offer_view(s: GameSession, quest_id: String) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.quests == null or quest_id == "":
		return {}
	var q: Dictionary = s.quests.get_quest(quest_id)
	if q.is_empty() and s.quest_board != null and s.quest_board.has_board(s.player.location_id):
		for bq in s.quest_board.list_board(s.player.location_id):
			if str(bq.get("id", "")) == quest_id:
				q = bq.duplicate(true)
				break
	if q.is_empty():
		return {}
	var summ: Dictionary = s.quests.offer_summary(s.player, q)
	var plan_q: Dictionary = Dictionary(q.get("plan", q))
	var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
	var stage_1: Dictionary = Dictionary(stages[0]).duplicate(true) if not stages.is_empty() else {}
	if not stage_1.is_empty():
		var p1: String = str(stage_1.get("place_id", ""))
		stage_1["place_name"] = str(s.db.get_record("places", p1).get("name", "")) if p1 != "" else ""
	var later: Array = []
	for i in range(1, stages.size()):
		var st_i: Dictionary = Dictionary(stages[i])
		var pi: String = str(st_i.get("place_id", ""))
		later.append({
			"stage": i + 1,
			"kind": str(st_i.get("kind", "")),
			"place_id": pi,
			"place_name": str(s.db.get_record("places", pi).get("name", "")) if pi != "" else "",
		})
	var off_id: String = str(q.get("offerer_id", ""))
	var off_rec: Dictionary = s.db.lookup(off_id) if off_id != "" else {}
	var adv_id: String = str(q.get("adversary_id", ""))
	var adv_rec: Dictionary = s.db.lookup(adv_id) if adv_id != "" else {}
	var pl_id: String = str(q.get("place_id", ""))
	var pl_rec: Dictionary = s.db.get_record("places", pl_id) if pl_id != "" else {}
	var out: Dictionary = summ.duplicate(true)
	out["id"] = str(q.get("id", quest_id))
	out["template_id"] = str(q.get("template_id", ""))
	out["name"] = str(q.get("name", quest_id))
	out["tier"] = str(q.get("tier", "minor"))
	out["offer_kind"] = str(q.get("offer_kind", "person"))
	out["state"] = str(q.get("state", "offered"))
	out["offerer_id"] = off_id
	out["offerer_name"] = str(off_rec.get("name", off_id))
	out["adversary_id"] = adv_id
	out["adversary_name"] = str(adv_rec.get("name", adv_id)) if adv_id != "" else ""
	out["place_id"] = pl_id
	out["place_name"] = str(pl_rec.get("name", pl_id)) if pl_id != "" else ""
	out["source_fact"] = Dictionary(q.get("source_fact", {})).duplicate(true)
	out["stake_text"] = str(q.get("stake_text", ""))
	var ot_raw: Variant = q.get("offer_text", [])
	out["offer_text"] = (ot_raw as Array).duplicate(true) if ot_raw is Array else ([str(ot_raw)] if str(ot_raw) != "" else [])
	out["outcomes"] = Array(q.get("outcomes", [])).duplicate(true)
	out["budget"] = Dictionary(q.get("budget", {})).duplicate(true)
	out["deadline"] = int(q.get("deadline", 0))
	out["stage_1"] = stage_1
	out["later_stages"] = later
	return out


static func _quest_entry_view(s: GameSession, q: Dictionary) -> Dictionary:
	var now_s: int = s.season_index()
	var plan_q: Dictionary = Dictionary(q.get("plan", q))
	var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
	var stage_num: int = int(q.get("stage", 1))
	var st_idx: int = clampi(stage_num - 1, 0, maxi(0, stages.size() - 1))
	var cur_stage: Dictionary = Dictionary(stages[st_idx]).duplicate(true) if not stages.is_empty() else {}
	if not cur_stage.is_empty():
		var cp: String = str(cur_stage.get("place_id", ""))
		cur_stage["place_name"] = str(s.db.get_record("places", cp).get("name", "")) if cp != "" else ""
	var later: Array = []
	for i in range(st_idx + 1, stages.size()):
		var st_i: Dictionary = Dictionary(stages[i])
		var pi: String = str(st_i.get("place_id", ""))
		later.append({
			"stage": i + 1,
			"kind": str(st_i.get("kind", "")),
			"place_id": pi,
			"place_name": str(s.db.get_record("places", pi).get("name", "")) if pi != "" else "",
		})
	var rem_s: int = 0
	for i in range(st_idx, stages.size()):
		var st_r: Dictionary = Dictionary(stages[i])
		var si: int = _QuestRules.stage_seasons(s.gd, st_r)
		if i == st_idx and str(st_r.get("kind", "")) == "mission":
			si = maxi(0, si - int(st_r.get("seasons_done", 0)))
		rem_s += si
	var state_s: String = str(q.get("state", ""))
	var seasons_left: int = maxi(0, int(q.get("deadline_season", now_s)) - now_s) if state_s in ["active", "orphaned"] else int(q.get("deadline", 0))
	var off_id: String = str(q.get("offerer_id", ""))
	var adv_id: String = str(q.get("adversary_id", ""))
	var pl_id: String = str(q.get("place_id", ""))
	return {
		"id": str(q.get("id", "")),
		"template_id": str(q.get("template_id", "")),
		"name": str(q.get("name", "")),
		"tier": str(q.get("tier", "minor")),
		"offer_kind": str(q.get("offer_kind", "person")),
		"state": state_s,
		"stage": stage_num,
		"stage_count": stages.size(),
		"offerer_id": off_id,
		"offerer_name": str(s.db.lookup(off_id).get("name", off_id)) if off_id != "" else "",
		"adversary_id": adv_id,
		"adversary_name": str(s.db.lookup(adv_id).get("name", adv_id)) if adv_id != "" else "",
		"place_id": pl_id,
		"place_name": str(s.db.get_record("places", pl_id).get("name", pl_id)) if pl_id != "" else "",
		"seasons_left": seasons_left,
		"remaining_s_i": rem_s,
		"tight_deadline_warn": (state_s in ["active", "orphaned"]) and rem_s > seasons_left,
		"current_stage": cur_stage,
		"later_stages": later,
		"outcomes": Array(q.get("outcomes", [])).duplicate(true),
		"budget": Dictionary(q.get("budget", {})).duplicate(true),
		"paid_total": int(q.get("paid_total", 0)),
		"story_id": str(q.get("story_id", "")),
		"stake_text": str(q.get("stake_text", "")),
		"offer_text": (q.get("offer_text") as Array).duplicate(true) if q.get("offer_text") is Array else ([str(q.get("offer_text", ""))] if str(q.get("offer_text", "")) != "" else []),
	}


static func _outliner_quests(s: GameSession) -> Array:
	if s == null or s.player == null or s.quests == null:
		return []
	var out: Array = []
	for q in s.quests.active_quests(s.player.id):
		var v: Dictionary = _quest_entry_view(s, q)
		var cur: Dictionary = Dictionary(v.get("current_stage", {}))
		out.append({
			"id": str(v.id),
			"name": str(v.name),
			"tier": str(v.tier),
			"state": str(v.state),
			"stage": int(v.stage),
			"stage_count": int(v.stage_count),
			"current_kind": str(cur.get("kind", "")),
			"target_place": str(cur.get("place_name", "")),
			"seasons_left": int(v.seasons_left),
			"tight_deadline_warn": bool(v.tight_deadline_warn),
		})
	return out


# --- Artifact Refining (#16, ADR-0006 Pure-Peek Facade; refining-window.md Section 8) ---

static func _refining_cache_key(s: GameSession) -> Array:
	var c: Character = s.player
	var sk: String = s.refinery.skill() if s.refinery != null else "luyen_khi"
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	return [
		s.state_revision,
		s.season_index(),
		c.location_id,
		c.home_id,
		c.realm_index,
		c.linh_thach,
		c.natal_item_id,
		c.natal_seasons,
		c.natal_paused,
		c.known_blueprints.size(),
		c.equipped.size(),
		s.db.items_of(c.id).size(),
		s.season_time_used,
		s.has_pending_event(),
		s.has_pending_mercy(),
		int(sk_rec.get("level", 0)),
		float(sk_rec.get("xp", 0.0)),
		c.capabilities.size(),
	]


## Pure-peek Refining Window workbench snapshot (design/ux/refining-window.md Section 8, ADR-0006).
## Memoized ephemerally in [member GameSession._read_cache] by [member GameSession.state_revision] and returned
## as a deep copy ([method Dictionary.duplicate](true)). Never mutates WorldDB, Character, or RNG.
static func refining_view(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {}
	var key: Array = _refining_cache_key(s)
	var cached_v: Variant = s._read_cache.get("refining_view", null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var sh: StatSheet = s.sheet()
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)

	# 1. Context & active Earth-Fire Furnace (Rule 4 pre-guards -> CaveAbode.eff_level)
	var place: Dictionary = db.get_record("places", c.location_id)
	var at_home: bool = c.home_id != "" and c.location_id == c.home_id
	var furn_eff: int = Refinery.furnace_level_eff(gd, db, c)
	var furn_owned_lv: int = 0
	if c.home_id != "":
		var home_p: Dictionary = db.get_record("places", c.home_id)
		var l1_mine: Variant = home_p.get("qi", {}).get("layer1", {}).get(c.id, {})
		if l1_mine is Dictionary:
			var f_ent: Variant = (l1_mine as Dictionary).get(Refinery.FURNACE_WORK_ID, {})
			if f_ent is Dictionary and not bool((f_ent as Dictionary).get("left", false)):
				furn_owned_lv = int((f_ent as Dictionary).get("level", 0))
	var furn_state: String = "none"
	if furn_eff > 0:
		furn_state = "active"
	elif furn_owned_lv > 0:
		furn_state = "dormant" if at_home else "away"
	var furn_bonuses := {
		"rs": float(furn_eff) * float(rcfg.get("furnace_success_per_level", 4.0)),
		"heat": float(furn_eff) * float(rcfg.get("furnace_grade_heat", 0.08)),
		"cut_raw": float(furn_eff) * float(rcfg.get("furnace_fuel_cut_per_level", 0.03)),
	}

	# 2. Seat artifact_forge & W4 Commission status
	var seat_st: Dictionary = rf.seat_commission_status(c, c.location_id)
	var comm_reason: String = str(seat_st.get("refusal_reason", ""))
	var seat_view := {
		"forge_level": int(seat_st.get("forge_level", 0)),
		"seat_max_tier": int(seat_st.get("seat_max_tier", 0)),
		"seat_holder_realm_index": int(seat_st.get("seat_holder_realm_index", 0)),
		"commission_allowed": bool(seat_st.get("allowed", false)),
		"commission_refusal_reason": comm_reason,
		"commission_refusal_key": "" if comm_reason == "" else ("err.refining.commission." + comm_reason),
		"embargo_state": str(seat_st.get("embargo_state", "open")),
		"is_member": bool(seat_st.get("is_member", false)),
		"standing": float(seat_st.get("standing", 0.0)),
		"holder_sect_id": str(seat_st.get("holder_sect_id", "")),
		"controlling_sect_id": str(seat_st.get("controlling_sect_id", "")),
	}

	# 3. Crafter mastery & sheet modifiers
	var sk: String = rf.skill()
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	var lv: int = int(sk_rec.get("level", 0))
	var max_lv: int = int(rcfg.get("max_level", 9))
	var xp: float = float(sk_rec.get("xp", 0.0))
	var xp_next: float = 0.0 if lv >= max_lv else float(rcfg.get("xp_per_level", 100.0)) * float(lv + 1)
	var crafter_view := {
		"realm_index": c.realm_index,
		"linh_thach": c.linh_thach,
		"level": lv,
		"max_level": max_lv,
		"xp": xp,
		"xp_next": xp_next,
		"kim": c.linh_can.purity("kim"),
		"hoa": c.linh_can.purity("hoa"),
		"rs_total": sh.total("refining_success") + float(furn_bonuses.rs),
		"rgc": sh.total("refine_grade_chance"),
		"has_forge_scarred": rf.has_forge_scarred(c),
	}

	# 4. Lock / focus status
	var ev_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var focus_share: float = InteractionRules.focus_yield_share(s.season_time_used)
	var has_focus: bool = InteractionRules.has_focus_time(s.season_time_used, Refinery.FOCUS_TIME_REQUIRED)
	var blocker_key: String = ""
	if ev_wait:
		blocker_key = "err.refining.event_waiting"
	elif not has_focus:
		blocker_key = "err.refining.insufficient_focus_time"
	var locks_view := {
		"event_waiting": ev_wait,
		"focus_yield_share": focus_share,
		"season_time_used": s.season_time_used,
		"can_timed_action": (not ev_wait) and has_focus,
		"can_free_action": not ev_wait,
		"top_blocker_key": blocker_key,
		"top_blocker_params": {"focus_pct": int(round(focus_share * 100.0))},
	}

	# 5. 22 Artifact Bases
	var bases_out: Array = []
	for raw_b in gd.artifacts_file().get("bases", []):
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var bid: String = str(b.get("id", ""))
		var roles_a: Array = Array(b.get("roles", [])).duplicate()
		var atk_b: float = float(b.get("attack", 0.0))
		var def_b: float = float(b.get("defense", 0.0))
		bases_out.append({
			"id": bid,
			"name": str(b.get("name", bid)),
			"role": str(roles_a[0]) if not roles_a.is_empty() else "",
			"roles": roles_a,
			"icon_path": item_icon({"kind": "artifact", "base": bid}, icon_cache),
			"base_value": int(b.get("base_value", 0)),
			"attack": atk_b,
			"defense": def_b,
			"is_zero_stat": atk_b <= 0.0 and def_b <= 0.0,
		})

	# 6. Repeatable Named Blueprints catalogue
	var bp_min_tiers: Array = Array(rcfg.get("blueprint_min_tier", [0, 0, 1, 2]))
	var bp_min_levels: Array = Array(rcfg.get("blueprint_min_level", [0, 1, 3, 5]))
	var blueprints_out: Array = []
	for raw_n in gd.named_items():
		if not (raw_n is Dictionary):
			continue
		var nt: Dictionary = raw_n as Dictionary
		var nid: String = str(nt.get("id", ""))
		if nid == "" or not s.items.is_craftable_named(nid):
			continue
		var g_idx: int = int(nt.get("grade", 1))
		var b_id: String = str(nt.get("base", ""))
		var b_def: Dictionary = gd.artifact_base(b_id)
		var b_roles: Array = Array(b_def.get("roles", []))
		var b_atk: float = float(b_def.get("attack", 0.0))
		var b_def_v: float = float(b_def.get("defense", 0.0))
		var min_t: int = int(bp_min_tiers[clampi(g_idx, 0, maxi(0, bp_min_tiers.size() - 1))]) if not bp_min_tiers.is_empty() else 0
		var min_l: int = int(bp_min_levels[clampi(g_idx, 0, maxi(0, bp_min_levels.size() - 1))]) if not bp_min_levels.is_empty() else 0
		var sect_hint: String = str(nt.get("sect", ""))
		blueprints_out.append({
			"id": nid,
			"name": str(nt.get("name", nid)),
			"base_id": b_id,
			"role": str(b_roles[0]) if not b_roles.is_empty() else "",
			"icon_path": item_icon({"kind": "artifact", "base": b_id, "named": nid}, icon_cache),
			"base_value": int(b_def.get("base_value", 0)),
			"attack": b_atk,
			"defense": b_def_v,
			"grade": g_idx,
			"element": str(nt.get("element", "")),
			"min_tier": min_t,
			"min_level": min_l,
			"known": c.has_blueprint(nid),
			"is_zero_stat": b_atk <= 0.0 and b_def_v <= 0.0,
			"source_hint_key": ("sect." + sect_hint) if sect_hint != "" else "source.market_or_ruins",
		})

	# 7. Owned Materials, Artifacts, & Blueprint Items (single pass over db.items_of(c.id))
	var placed: Dictionary = EquipSlots.assign(c, gd, db, sh)
	var slot_of: Dictionary = Dictionary(placed.get("slot_of", {}))
	var unslotted_arr: Array = Array(placed.get("unslotted", []))
	var materials_out: Array = []
	var artifacts_out: Array = []
	var blueprint_items_out: Array = []
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1
	var grades_max: int = maxi(0, Array(gd.artifacts_file().get("grades", [])).size() - 1)

	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if it.has("destroyed_year"):
			continue
		var iid: String = str(it.get("id", ""))
		var kind: String = str(it.get("kind", ""))
		if kind == "material":
			var tpl: String = str(it.get("template", ""))
			var mdef: Dictionary = gd.material(tpl)
			var forbidden: bool = tpl == Refinery.FORBIDDEN_MATERIAL_ID or mdef.is_empty()
			var r_val: int = int(mdef.get("rarity", it.get("rarity", 0)))
			var bv: int = int(mdef.get("base_value", it.get("value", 1)))
			materials_out.append({
				"item_id": iid,
				"template_id": tpl,
				"name": str(it.get("name", mdef.get("name", tpl))),
				"kind": "material",
				"rarity": r_val,
				"element": str(mdef.get("element", it.get("element", ""))),
				"resource_kind": rf.material_resource_kind(tpl) if not mdef.is_empty() else "ore",
				"base_value": bv,
				"qty": int(it.get("qty", 1)),
				"origin_market": str(it.get("origin_market", "")),
				"bound": bool(it.get("bound", false)),
				"reserved": bool(it.get("reserved", false)),
				"icon_path": item_icon(it, icon_cache),
				"eligible": not forbidden,
				"refusal_key": "err.refining.forbidden_material" if tpl == Refinery.FORBIDDEN_MATERIAL_ID else ("" if not forbidden else "err.refining.unknown_material"),
			})
		elif kind == "artifact":
			var b_id: String = str(it.get("base", ""))
			var b_def: Dictionary = gd.artifact_base(b_id)
			var is_zero: bool = float(b_def.get("attack", it.get("attack", 0.0))) <= 0.0 and float(b_def.get("defense", it.get("defense", 0.0))) <= 0.0
			var is_eq: bool = c.equipped.has(iid)
			var is_unslot: bool = is_eq and unslotted_arr.has(iid)
			var active_sl: String = "" if (not is_eq or is_unslot) else str(slot_of.get(iid, ""))
			var is_natal: bool = iid == c.natal_item_id
			var tier_v: int = int(it.get("tier", 0))
			var grade_v: int = int(it.get("grade", 0))
			var named_v: String = str(it.get("named", ""))
			var is_uniq: bool = bool(it.get("unique", false))
			var is_bound: bool = bool(it.get("bound", false))
			var affixes_v: Array = Array(it.get("affixes", [])).duplicate(true)
			var can_tr: bool = (not is_zero) and (not b_def.is_empty()) and tier_v < max_tier and (tier_v + 1) <= c.realm_index
			var is_rolled: bool = named_v == "" and not is_uniq
			var can_ta: bool = is_rolled and (not b_def.is_empty()) and tier_v <= c.realm_index and not affixes_v.is_empty()
			var can_tb: bool = is_rolled and (not b_def.is_empty()) and tier_v <= c.realm_index and grade_v < mini(grades_max, tier_v + 2)
			var can_nat: bool = is_eq and (not is_unslot) and (not is_natal) and (float(it.get("attack", 0.0)) > 0.0 or float(it.get("defense", 0.0)) > 0.0)
			var is_qtoken: bool = bool(it.get("quest_token", false)) or bool(it.get("is_quest_item", false)) or str(it.get("quest_id", "")) != ""
			var req_quest: bool = is_bound and s._is_item_required_by_active_quest(iid, it)
			var can_disc: bool = is_bound and (not is_qtoken) and (not req_quest)
			artifacts_out.append({
				"item_id": iid,
				"template_id": named_v if named_v != "" else b_id,
				"base_id": b_id,
				"name": str(it.get("name", iid)),
				"kind": "artifact",
				"rarity": ItemRarity.of(gd, it),
				"element": str(it.get("element", "")),
				"resource_kind": "",
				"base_value": int(b_def.get("base_value", 0)),
				"value": int(s.items.value_of(it)),
				"qty": 1,
				"origin_market": str(it.get("origin_market", "")),
				"tier": tier_v,
				"grade": grade_v,
				"attack": float(it.get("attack", 0.0)),
				"defense": float(it.get("defense", 0.0)),
				"bound": is_bound,
				"unique": is_uniq,
				"named": named_v,
				"affixes": affixes_v,
				"equipped": is_eq,
				"active_slot": active_sl,
				"is_natal": is_natal,
				"icon_path": item_icon(it, icon_cache),
				"is_zero_stat": is_zero,
				"can_tier_raise": can_tr,
				"can_temper_a": can_ta,
				"can_temper_b": can_tb,
				"can_attune_natal": can_nat,
				"can_discard": can_disc,
				"eligible": can_tr or can_ta or can_tb or can_nat,
				"refusal_key": "err.refining.active_quest_target" if req_quest else ("err.refining.zero_stat_jewellery" if is_zero else ""),
			})
		elif kind == "artifact_blueprint":
			var tpl_bp: String = str(it.get("template", ""))
			var tmpl_d: Dictionary = gd.named_item(tpl_bp)
			var valid_bp: bool = (not tmpl_d.is_empty()) and s.items.is_craftable_named(tpl_bp)
			var known_bp: bool = c.has_blueprint(tpl_bp)
			var rkey: String = ""
			if not valid_bp:
				rkey = "err.refining.removed_template" if tmpl_d.is_empty() else "err.refining.not_craftable"
			elif known_bp:
				rkey = "err.refining.already_known"
			blueprint_items_out.append({
				"item_id": iid,
				"template_id": tpl_bp,
				"name": str(it.get("name", tpl_bp)),
				"grade": int(it.get("grade", 1)),
				"qty": int(it.get("qty", 1)),
				"known": known_bp,
				"valid": valid_bp,
				"refusal_key": rkey,
			})

	materials_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.base_value) != int(b.base_value):
			return int(a.base_value) < int(b.base_value)
		if str(a.template_id) != str(b.template_id):
			return str(a.template_id) < str(b.template_id)
		if str(a.origin_market) != str(b.origin_market):
			return str(a.origin_market) < str(b.origin_market)
		return str(a.item_id) < str(b.item_id)
	)
	artifacts_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_natal) != bool(b.is_natal):
			return bool(a.is_natal)
		if bool(a.equipped) != bool(b.equipped):
			return bool(a.equipped)
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.grade) != int(b.grade):
			return int(a.grade) > int(b.grade)
		return str(a.item_id) < str(b.item_id)
	)

	# 8. Natal Treasure Status & W4 Cap #3 (cap_3_slot_active strictly keyed on natal_item_id != "")
	var now_s: int = Ties.now(db) if db != null else 0
	var nat_eff: int = c.natal_seasons if c.is_player else (c.natal_base_seasons if c.natal_paused else BuildGenerator.natal_seasons_eff(c, now_s))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var natal_card: Dictionary = {}
	if c.natal_item_id != "":
		var nit: Dictionary = db.get_record("items", c.natal_item_id)
		if not nit.is_empty():
			var n_unslotted: bool = unslotted_arr.has(c.natal_item_id)
			var n_slot: String = "" if n_unslotted else str(slot_of.get(c.natal_item_id, ""))
			natal_card = ItemCard.build(gd, nit, {
				"linh_can": c.linh_can,
				"equipped": c.equipped.has(c.natal_item_id),
				"slot": n_slot,
				"unslotted": n_unslotted,
				"is_natal": true,
				"natal_seasons": nat_eff,
				"natal_paused": c.natal_paused,
				"nurtured_years": int(nat_eff / spy),
				"equipped_named_ids": _equipped_named_ids(db, placed),
				"value": s.items.value_of(nit),
				"icon": item_icon(nit, icon_cache),
				"art_icon_fn": art_icon_fn,
			})
	var has_cap3: bool = c.has_capability(3)
	var natal_view := {
		"natal_item_id": c.natal_item_id,
		"natal_item_card": natal_card,
		"natal_seasons": nat_eff,
		"natal_paused": c.natal_paused,
		"natal_bonus_pct": 0.0 if c.natal_paused else Refinery.natal_bonus_pct(gd, nat_eff),
		"natal_mult": BuildGenerator.natal_mult(gd, c, now_s),
		"has_single_artifact": sh.has_flag("single_artifact"),
		"has_cap_3": has_cap3,
		"cap_3_slot_active": has_cap3 and c.natal_item_id != "",
	}

	var view := {
		"context": {
			"place_id": c.location_id,
			"place_name": str(place.get("name", c.location_id)),
			"at_home": at_home,
			"furnace_level_eff": furn_eff,
			"furnace_state": furn_state,
			"bonuses": furn_bonuses,
		},
		"seat": seat_view,
		"crafter": crafter_view,
		"locks": locks_view,
		"bases": bases_out,
		"blueprints": blueprints_out,
		"blueprint_items": blueprint_items_out,
		"materials": materials_out,
		"artifacts": artifacts_out,
		"natal": natal_view,
	}
	s.cache_put("refining_view", {"key": key, "data": view})
	return view.duplicate(true)


static func _normalize_query_mats(cfg: Dictionary) -> Variant:
	if cfg.has("materials") and cfg["materials"] != null:
		var raw_a: Variant = cfg["materials"]
		if raw_a is Array:
			var out_a: Array = []
			for entry in raw_a as Array:
				if entry is Dictionary:
					var d: Dictionary = entry as Dictionary
					var qty_v: int = int(d.get("take", d.get("qty", 0)))
					if qty_v > 0:
						out_a.append({"id": str(d.get("id", d.get("item_id", ""))), "take": qty_v})
			return out_a
	if cfg.has("mats") and cfg["mats"] != null:
		var raw_m: Variant = cfg["mats"]
		if raw_m is Array:
			var out_m: Array = []
			for entry in raw_m as Array:
				if entry is Dictionary:
					var d: Dictionary = entry as Dictionary
					var qty_v: int = int(d.get("qty", d.get("take", 0)))
					if qty_v > 0:
						out_m.append({"id": str(d.get("item_id", d.get("id", ""))), "take": qty_v})
			return out_m
		elif raw_m is Dictionary:
			var out_d: Array = []
			var mkeys: Array = (raw_m as Dictionary).keys()
			mkeys.sort()
			for k in mkeys:
				var qty_v: int = int((raw_m as Dictionary)[k])
				if qty_v > 0:
					out_d.append({"id": str(k), "take": qty_v})
			return out_d
	return null


static func _pad_grade_probs(probs: PackedFloat64Array) -> Array:
	var out: Array = []
	for i in 5:
		out.append(float(probs[i]) if i < probs.size() else 0.0)
	return out


## Pure-peek live Refining preview for any RefiningWindow configuration [param cfg]
## (design/ux/refining-window.md Section 8, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_preview(s: GameSession, cfg: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {"ok": false, "code": "unavailable", "refusal_key": "err.refining.unavailable", "reason": "session unavailable"}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var sh: StatSheet = s.sheet()

	var op: String = str(cfg.get("op", Refinery.OP_CUSTOM)).strip_edges().to_lower()
	if op == "temper_reroll":
		op = Refinery.OP_TEMPER_A
	elif op == "temper_elevate" or op == "elevate_grade":
		op = Refinery.OP_TEMPER_B
	elif op == "commission_tier_raise":
		op = Refinery.OP_COMMISSION

	var ev_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var seat_st: Dictionary = rf.seat_commission_status(c, c.location_id)
	var comm_reason: String = str(seat_st.get("refusal_reason", ""))
	var furn_eff: int = Refinery.furnace_level_eff(gd, db, c)
	var hoa: float = c.linh_can.purity("hoa")
	var rgc: float = sh.total("refine_grade_chance")
	var scarred: bool = rf.has_forge_scarred(c)
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1

	var mats_norm: Variant = _normalize_query_mats(cfg)
	var check_opts: Dictionary = {
		"event_waiting": s.has_pending_event(),
		"pending_mercy": s.has_pending_mercy(),
		"season_time_used": s.season_time_used,
		"furnace_level_eff": furn_eff,
		"refine_grade_chance": rgc,
		"forge_scarred": scarred,
	}
	if mats_norm != null:
		check_opts["materials"] = mats_norm
	if cfg.has("tie_break_elem"):
		check_opts["tie_break_elem"] = str(cfg["tie_break_elem"])
	if cfg.has("variant_elem"):
		check_opts["variant_elem"] = str(cfg["variant_elem"])
	if cfg.has("lock_affix_id"):
		check_opts["lock_affix_id"] = str(cfg["lock_affix_id"])
	if cfg.has("lock_index"):
		check_opts["lock_index"] = int(cfg["lock_index"])
	if cfg.has("current_market"):
		check_opts["current_market"] = str(cfg["current_market"])

	var out := {
		"ok": false,
		"code": "",
		"refusal_key": "",
		"refusal_params": {},
		"reason": "",
		"op": op,
		"tier": 0,
		"p_refine": 0.0,
		"p_breakdown": {},
		"v_struct": 0,
		"v_cat": 0,
		"v_req": 0,
		"min_rarity": 1,
		"rho": 0.0,
		"rho_bonus_pp": 0.0,
		"base_elem": "",
		"element": "",
		"tied_elems": [],
		"eligible_variants": [],
		"origin_market": "",
		"grade_cap": 0,
		"grade_probs": [0.0, 0.0, 0.0, 0.0, 0.0],
		"p_crit": 0.0,
		"affix_weights": {},
		"diff": {},
		"fuel_total": 0,
		"fuel_burn_craft": 0,
		"fuel_commission_fee": 0,
		"fuel_payee": "",
		"fuel_payee_cause": "burn_craft",
		"fuel_payee_label": "burn_craft",
		"fuel_breakdown": {
			"hoa_purity": hoa,
			"furnace_level_eff": furn_eff,
			"fuel_cut": rf.fuel_cut(hoa, furn_eff),
		},
		"unbound_fuel": 0,
		"personal_fuel": 0,
		"xp_success": 0.0,
		"xp_fail": 0.0,
		"commission_allowed": bool(seat_st.get("allowed", false)),
		"commission_refusal_key": "" if comm_reason == "" else ("err.refining.commission." + comm_reason),
		"embargo_state": str(seat_st.get("embargo_state", "open")),
		"advisories": [],
		"confirm_reasons": [],
	}

	if op == "attune_natal":
		var iid: String = str(cfg.get("item_id", ""))
		var ck: Dictionary = rf.check_attune_natal(c, iid, sh, check_opts)
		out["ok"] = bool(ck.ok)
		out["code"] = str(ck.get("code", ""))
		out["reason"] = str(ck.get("reason", ""))
		out["refusal_key"] = "" if bool(ck.ok) else ("err.refining." + str(ck.get("code", "invalid")))
		out["p_refine"] = 1.0
		if bool(ck.ok) and bool(ck.get("switching", false)):
			(out["confirm_reasons"] as Array).append("natal_switch_reset")
		return out.duplicate(true)

	# Determine target tier, base_id, grade, and run authoritative Refinery check
	var tier: int = clampi(int(cfg.get("tier", c.realm_index)), 0, max_tier)
	var base_id: String = str(cfg.get("base_id", ""))
	var named_id: String = str(cfg.get("named_id", ""))
	var item_id: String = str(cfg.get("item_id", ""))
	var grade: int = 0
	var target_elem: String = ""
	var bound_mode: bool = false
	if cfg.has("bound"):
		bound_mode = bool(cfg["bound"])
	elif cfg.has("bound_mode"):
		var bm: Variant = cfg["bound_mode"]
		bound_mode = bool(bm) if bm is bool else (str(bm).strip_edges().to_lower() in ["personal", "bound", "true", "1"])

	var item_rec: Dictionary = db.get_record("items", item_id) if item_id != "" else {}
	var ck: Dictionary = {}

	if op == Refinery.OP_CUSTOM:
		check_opts["op"] = Refinery.OP_CUSTOM
		check_opts["bound"] = bound_mode
		ck = rf.check(c, base_id, tier, sh, check_opts)
		var bdef: Dictionary = gd.artifact_base(base_id)
		if not bdef.is_empty() and float(bdef.get("attack", 0.0)) <= 0.0 and float(bdef.get("defense", 0.0)) <= 0.0 and tier > 2:
			(out["advisories"] as Array).append("advisory.refining.zero_stat_jewellery_high_tier")
		if bound_mode:
			(out["advisories"] as Array).append("advisory.refining.personal_bound_no_deliver_gift")
			(out["confirm_reasons"] as Array).append("bind_on_forge")
	elif op == Refinery.OP_NAMED:
		var tmpl: Dictionary = gd.named_item(named_id)
		base_id = str(tmpl.get("base", ""))
		grade = int(tmpl.get("grade", 1))
		target_elem = str(tmpl.get("element", ""))
		ck = rf.check_named(c, named_id, tier, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_forge")
		var bdef_n: Dictionary = gd.artifact_base(base_id)
		var bp_mins: Array = Array(rcfg.get("blueprint_min_tier", [0, 0, 1, 2]))
		var min_t_bp: int = int(bp_mins[clampi(grade, 0, maxi(0, bp_mins.size() - 1))]) if not bp_mins.is_empty() else 0
		if not bdef_n.is_empty() and float(bdef_n.get("attack", 0.0)) <= 0.0 and float(bdef_n.get("defense", 0.0)) <= 0.0 and tier > min_t_bp:
			(out["advisories"] as Array).append("advisory.refining.zero_stat_jewellery_high_tier")
	elif op == Refinery.OP_TIER_RAISE:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = mini(max_tier, int(item_rec.get("tier", 0)) + 1)
		ck = rf.check_tier_raise(c, item_id, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_reforge")
	elif op == Refinery.OP_COMMISSION:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = mini(max_tier, int(item_rec.get("tier", 0)) + 1)
		ck = rf.check_commission(c, item_id, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_reforge")
	elif op == Refinery.OP_TEMPER_A or op == Refinery.OP_TEMPER_B:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = clampi(int(item_rec.get("tier", 0)), 0, max_tier)
		ck = rf.check_temper(c, item_id, op, sh, check_opts)
		if op == Refinery.OP_TEMPER_B:
			(out["confirm_reasons"] as Array).append("bind_on_reforge")
	else:
		out["code"] = "invalid_op"
		out["refusal_key"] = "err.refining.invalid_op"
		out["reason"] = "unknown refining operation '%s'" % op
		return out.duplicate(true)

	# Populate baseline requirements & material stats even when check fails (zero divide-by-zero / NaN)
	var min_r: int = int(Array(rcfg.get("min_rarity", [1, 2, 3, 4, 4]))[tier])
	var v_req: int = rf.required_v_struct(tier, op, grade)
	out["tier"] = tier
	out["min_rarity"] = min_r
	out["v_req"] = v_req

	var units_for_stats: Array = []
	if bool(ck.ok) and ck.has("materials"):
		units_for_stats = Array(ck.materials)
	elif mats_norm is Array:
		units_for_stats = mats_norm as Array

	var v_struct: int = int(ck.get("v_struct", 0))
	var v_cat: int = int(ck.get("v_cat", 0))
	var avg_r: float = float(ck.get("avg_rarity", float(min_r)))
	var rho: float = float(ck.get("rho", 0.0))
	if not bool(ck.ok) and not units_for_stats.is_empty():
		var analysis_fb: Dictionary = rf.analyze_structural_materials(units_for_stats, min_r)
		v_struct = int(analysis_fb.v_struct)
		var r_sum: float = 0.0
		for en in Array(analysis_fb.entries):
			var md_fb: Dictionary = gd.material(str((en as Dictionary).get("template", "")))
			r_sum += float((en as Dictionary).get("value", 0)) * float(md_fb.get("rarity", min_r))
		if v_struct > 0:
			avg_r = r_sum / float(v_struct)
			rho = float(v_struct) / float(maxi(1, v_req))
		for u_fb in units_for_stats:
			var it_fb: Dictionary = db.get_record("items", str((u_fb as Dictionary).get("id", "")))
			var md_c: Dictionary = gd.material(str(it_fb.get("template", "")))
			if not md_c.is_empty() and int(md_c.get("rarity", 0)) < min_r:
				v_cat += int((u_fb as Dictionary).get("take", 0)) * maxi(1, int(md_c.get("base_value", 1)))
	out["v_struct"] = v_struct
	out["v_cat"] = v_cat
	out["rho"] = rho
	var eff_rho: float = maxf(1.0, rho) if v_struct >= v_req and v_req > 0 else 1.0
	out["rho_bonus_pp"] = rf.rho_bonus_pp(op, eff_rho)

	# Success chance Breakdown (always computed cleanly)
	var chance_bd: Breakdown
	if op == Refinery.OP_COMMISSION:
		var flv: int = int(seat_st.get("forge_level", 0))
		chance_bd = rf.commission_success_chance(tier, flv, eff_rho)
	else:
		chance_bd = rf.success_chance(c, sh, tier, {
			"op": op,
			"grade": grade,
			"rho": eff_rho,
			"furnace_level_eff": furn_eff,
		})
	out["p_refine"] = chance_bd.total / 100.0
	out["p_breakdown"] = chance_bd.to_dict()

	# Grade cap / probabilities / crit / element / affix weights / origin_market
	var cap: int = int(ck.get("grade_cap", rf.grade_cap(tier, c.skill_level(rf.skill()), avg_r, rgc)))
	out["grade_cap"] = cap
	if op == Refinery.OP_CUSTOM:
		var heat_s: float = rf.grade_heat(tier, eff_rho, avg_r, rgc, furn_eff)
		var probs: PackedFloat64Array = rf.grade_probs_pre_crit(cap, heat_s, scarred)
		out["grade_probs"] = _pad_grade_probs(probs)
		out["p_crit"] = rf.crit_chance(c, sh)
		if not units_for_stats.is_empty() and v_struct > 0:
			var an_c: Dictionary = rf.analyze_structural_materials(units_for_stats, min_r)
			var el_c: Dictionary = rf.resolve_custom_element(c, an_c.elem_values, an_c.elem_shares, check_opts)
			out["element"] = str(el_c.get("element", ""))
			out["base_elem"] = str(el_c.get("tied_elements", [""])[0]) if not Array(el_c.get("tied_elements", [])).is_empty() else ""
			out["tied_elems"] = Array(el_c.get("tied_elements", [])).duplicate()
			out["eligible_variants"] = Array(el_c.get("eligible_variants", [])).duplicate()
			out["affix_weights"] = rf.compute_affix_weights(base_id, str(el_c.get("element", "")), units_for_stats, min_r)
			out["origin_market"] = rf.origin_market_of_structural(c, units_for_stats, min_r, str(cfg.get("current_market", "")))
		else:
			out["eligible_variants"] = []
	elif op == Refinery.OP_NAMED:
		out["element"] = target_elem
		out["base_elem"] = target_elem
		if not units_for_stats.is_empty() and v_struct > 0:
			out["origin_market"] = rf.origin_market_of_structural(c, units_for_stats, min_r, str(cfg.get("current_market", "")))
	elif op == Refinery.OP_TEMPER_A or op == Refinery.OP_TEMPER_B:
		out["element"] = target_elem
		out["base_elem"] = target_elem
		if bool(ck.ok) and ck.has("affix_weights"):
			out["affix_weights"] = Dictionary(ck.affix_weights).duplicate(true)
	else:
		out["element"] = target_elem
		out["base_elem"] = target_elem

	# Fuel & Ledger Split
	if not gd.artifact_base(base_id).is_empty():
		if op == Refinery.OP_CUSTOM:
			var u_fuel: int = rf.custom_fuel_from_inputs(base_id, tier, false, c.skill_level(rf.skill()), avg_r, eff_rho, hoa, furn_eff, rgc, scarred)
			var p_fuel: int = rf.custom_fuel_from_inputs(base_id, tier, true, c.skill_level(rf.skill()), avg_r, eff_rho, hoa, furn_eff, rgc, scarred)
			out["unbound_fuel"] = u_fuel
			out["personal_fuel"] = p_fuel
			var chosen_f: int = p_fuel if bound_mode else u_fuel
			out["fuel_total"] = chosen_f
			out["fuel_burn_craft"] = chosen_f
		elif op == Refinery.OP_NAMED:
			var nf: int = rf.named_fuel_from_inputs(base_id, tier, grade, hoa, furn_eff)
			out["fuel_total"] = nf
			out["fuel_burn_craft"] = nf
		elif op == Refinery.OP_TIER_RAISE:
			var from_t: int = int(item_rec.get("tier", maxi(0, tier - 1)))
			var trf: int = rf.tier_raise_fuel_from_inputs(base_id, from_t, grade, hoa, furn_eff, eff_rho)
			out["fuel_total"] = trf
			out["fuel_burn_craft"] = trf
		elif op == Refinery.OP_COMMISSION:
			var from_tc: int = int(item_rec.get("tier", maxi(0, tier - 1)))
			var split: Dictionary = rf.commission_fuel_breakdown(base_id, from_tc, grade)
			var payee_info: Dictionary = rf.commission_fee_payee(c, c.location_id)
			out["fuel_total"] = int(split.total)
			out["fuel_burn_craft"] = int(split.base)
			out["fuel_commission_fee"] = int(split.fee)
			out["fuel_payee"] = str(payee_info.payee)
			out["fuel_payee_cause"] = str(payee_info.cause)
			out["fuel_payee_label"] = str(payee_info.label)
			out["fuel_breakdown"]["fuel_cut"] = 0.0
		elif op == Refinery.OP_TEMPER_A:
			var locked_a: bool = str(cfg.get("lock_affix_id", "")) != "" or int(cfg.get("lock_index", -1)) >= 0
			var taf: int = rf.temper_a_fuel_from_inputs(base_id, tier, grade, locked_a, scarred, hoa, furn_eff)
			out["fuel_total"] = taf
			out["fuel_burn_craft"] = taf
		elif op == Refinery.OP_TEMPER_B:
			var tbf: int = rf.temper_b_fuel_from_inputs(base_id, tier, grade, hoa, furn_eff, eff_rho)
			out["fuel_total"] = tbf
			out["fuel_burn_craft"] = tbf

	# Before/after diff for upgrades & named preview
	if not item_rec.is_empty() and (op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION or op == Refinery.OP_TEMPER_B):
		var before_d := {
			"tier": int(item_rec.get("tier", 0)),
			"grade": int(item_rec.get("grade", 0)),
			"attack": float(item_rec.get("attack", 0.0)),
			"defense": float(item_rec.get("defense", 0.0)),
			"value": int(s.items.value_of(item_rec)),
			"bound": bool(item_rec.get("bound", false)),
		}
		var sim_it: Dictionary = item_rec.duplicate(true)
		if op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION:
			sim_it["tier"] = mini(max_tier, int(sim_it.get("tier", 0)) + 1)
		else:
			sim_it["grade"] = mini(maxi(0, Array(gd.artifacts_file().get("grades", [])).size() - 1), int(sim_it.get("grade", 0)) + 1)
		sim_it["bound"] = true
		s.items.recompute_artifact_stats(sim_it)
		out["diff"] = {
			"before": before_d,
			"after": {
				"tier": int(sim_it.get("tier", 0)),
				"grade": int(sim_it.get("grade", 0)),
				"attack": float(sim_it.get("attack", 0.0)),
				"defense": float(sim_it.get("defense", 0.0)),
				"value": int(s.items.value_of(sim_it)),
				"bound": true,
			},
		}

	# XP preview
	var xp_base_arr: Array = Array(rcfg.get("xp_base", [40, 80, 140, 220, 320]))
	var op_mult: float = float(Dictionary(rcfg.get("op_xp_mult", {})).get(op, 1.0))
	var xp_succ: float = float(xp_base_arr[clampi(tier, 0, maxi(0, xp_base_arr.size() - 1))]) * op_mult
	out["xp_success"] = xp_succ
	out["xp_fail"] = xp_succ * float(rcfg.get("fail_xp_fraction", 0.5))

	out["ok"] = bool(ck.ok) and not ev_wait
	out["code"] = str(ck.get("code", ""))
	out["reason"] = str(ck.get("reason", ""))
	out["refusal_key"] = "" if bool(out["ok"]) else ("err.refining." + (str(ck.get("code", "")) if str(ck.get("code", "")) != "" else "invalid"))
	return out.duplicate(true)


## Pure-peek two-stage minimal-overshoot knapsack auto-fill helper for RefiningWindow
## (design/ux/refining-window.md Section 9, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_autofill(s: GameSession, cfg: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {"ok": false, "mats": [], "units": [], "v_struct": 0, "v_cat": 0, "v_req": 0, "overshoot": 0, "max_rarity": 0, "missing": "session unavailable", "catalyst_added": false}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1

	var op: String = str(cfg.get("op", Refinery.OP_CUSTOM)).strip_edges().to_lower()
	if op == "temper_reroll":
		op = Refinery.OP_TEMPER_A
	elif op == "temper_elevate" or op == "elevate_grade":
		op = Refinery.OP_TEMPER_B
	elif op == "commission_tier_raise":
		op = Refinery.OP_COMMISSION

	var tier: int = clampi(int(cfg.get("tier", c.realm_index)), 0, max_tier)
	var grade: int = int(cfg.get("grade", 0))
	var req_elem: String = str(cfg.get("required_element", ""))
	var named_id: String = str(cfg.get("named_id", ""))
	var item_id: String = str(cfg.get("item_id", ""))
	if op == Refinery.OP_NAMED and named_id != "":
		var nt: Dictionary = gd.named_item(named_id)
		if not nt.is_empty():
			grade = int(nt.get("grade", grade))
			if req_elem == "":
				req_elem = str(nt.get("element", ""))
	elif item_id != "":
		var it: Dictionary = db.get_record("items", item_id)
		if not it.is_empty():
			grade = int(it.get("grade", grade))
			if op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION:
				tier = mini(max_tier, int(it.get("tier", 0)) + 1)
				if req_elem == "":
					req_elem = str(it.get("element", ""))
			else:
				tier = clampi(int(it.get("tier", 0)), 0, max_tier)

	var v_req: int = int(cfg["v_req"]) if cfg.has("v_req") and int(cfg["v_req"]) >= 0 else rf.required_v_struct(tier, op, grade)
	var min_r: int = int(cfg["min_rarity"]) if cfg.has("min_rarity") and int(cfg["min_rarity"]) >= 0 else int(Array(rcfg.get("min_rarity", [1, 2, 3, 4, 4]))[tier])

	var picked: Dictionary = rf.pick_materials(c, tier, v_req, min_r)
	if not bool(picked.ok):
		return {
			"ok": false,
			"mats": [],
			"units": [],
			"v_struct": 0,
			"v_cat": 0,
			"v_req": v_req,
			"overshoot": 0,
			"max_rarity": 0,
			"missing": str(picked.get("missing", "")),
			"catalyst_added": false,
		}

	var units: Array = Array(picked.units).duplicate(true)
	var v_cat: int = 0
	var catalyst_added: bool = false
	var missing_msg: String = ""
	var ok_final: bool = true
	if (op == Refinery.OP_NAMED or op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION) and req_elem != "":
		if not bool(rf.validate_element_catalyst(req_elem, units).ok):
			var cat_id: String = rf._pick_catalyst_stack(c, req_elem, units)
			if cat_id != "":
				units.append({"id": cat_id, "take": 1})
				catalyst_added = true
				var cat_it: Dictionary = db.get_record("items", cat_id)
				var cat_def: Dictionary = gd.material(str(cat_it.get("template", "")))
				if not cat_def.is_empty() and int(cat_def.get("rarity", 0)) < min_r:
					v_cat += maxi(1, int(cat_def.get("base_value", 1)))
			else:
				ok_final = false
				missing_msg = str(rf.validate_element_catalyst(req_elem, units).get("reason", "missing element catalyst"))

	var mats_out: Array = []
	for u in units:
		var ud: Dictionary = u as Dictionary
		mats_out.append({
			"item_id": str(ud.get("id", "")),
			"id": str(ud.get("id", "")),
			"qty": int(ud.get("take", 0)),
			"take": int(ud.get("take", 0)),
		})
	return {
		"ok": ok_final,
		"mats": mats_out,
		"units": units,
		"v_struct": int(picked.v_struct),
		"v_cat": v_cat,
		"v_req": int(picked.v_req),
		"overshoot": int(picked.overshoot),
		"max_rarity": int(picked.max_rarity),
		"missing": missing_msg,
		"catalyst_added": catalyst_added,
	}.duplicate(true)


# --- Spirit Beasts & Spirit Insects (#19, ADR-0006 Pure-Peek Facade; beasts-window.md §8) ---

static func _beasts_cache_key(s: GameSession) -> Array:
	var c: Character = s.player
	var sk: String = str(s.gd.file("creatures_linh_thu").get("skill", "ngu_thu"))
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	var b_sig: Array = []
	for raw_bid in c.beasts:
		var bid: String = str(raw_bid)
		var rec: Dictionary = s.db.get_record("people", bid)
		if rec.is_empty():
			b_sig.append([bid, false])
		else:
			b_sig.append([
				bid,
				bool(rec.get("alive", false)),
				int(rec.get("realm_index", 0)),
				int(rec.get("stage", 0)),
				float(rec.get("tu_vi", 0.0)),
				int(rec.get("loyalty", 0)),
				bool(rec.get("is_natal", false)),
				float(rec.get("bond_years", 0.0)),
				int(rec.get("injured_seasons", 0)),
				bool(rec.get("injured_this_season", false)),
				bool(rec.get("hatched_this_season", false)),
				bool(rec.get("active_in_combat", true)),
				str(rec.get("nickname", "")),
				float(rec.get("age", 0.0)),
				float(rec.get("advance_insight_pp", 0.0)),
			])
	var c_sig: Array = []
	for raw_col in c.insect_colonies:
		if raw_col is Dictionary:
			var col: Dictionary = raw_col as Dictionary
			c_sig.append([
				str(col.get("id", "")),
				str(col.get("species_id", "")),
				int(col.get("tier", 0)),
				int(col.get("count", 1)),
				str(col.get("mode", "maintain")),
				int(col.get("deploy_count", 0)),
				int(col.get("breed_target", 0)),
				float(col.get("diet_credit", 0.0)),
				bool(col.get("stone_substitute", false)),
				bool(col.get("sovereign", false)),
				int(col.get("dormant_seasons", 0)),
				int(col.get("prepaid_feed_lt", 0)),
				bool(col.get("hatched_this_season", false)),
				bool(col.get("evolved_this_season", false)),
				bool(col.get("heirloom_locked", false)),
				float(col.get("evolve_insight_pp", 0.0)),
			])
	return [
		s.state_revision,
		s.season_index(),
		c.location_id,
		c.home_id,
		c.realm_index,
		c.stage,
		c.linh_thach,
		c.capabilities.size(),
		c.tree_nodes.size(),
		s.db.items_of(c.id).size(),
		s.season_time_used,
		s.has_pending_event(),
		s.has_pending_mercy(),
		s.playthrough_status,
		s.life_over,
		int(sk_rec.get("level", 0)),
		float(sk_rec.get("xp", 0.0)),
		b_sig,
		c_sig,
	]


## Pure-peek Beasts & Spirit Insects window snapshot (design/ux/beasts-window.md §8, ADR-0006, AC-BW-01/04/10).
## Memoized ephemerally in [member GameSession._read_cache] keyed by [member GameSession.state_revision]
## and returned as a fresh deep copy ([method Dictionary.duplicate](true)). Pre-computes all 7 structured
## `Breakdown.to_dict()` payloads once per refresh so hover frames perform 0 `StatSheet`/`Breakdown` rebuilds.
## When [param subject_id] is non-empty and refers to a dead or S11-compacted beast, resolves safely to
## `{dead: true, id, name, codex_key}` without null dereference (beasts-window.md Open Question 4).
static func beasts(s: GameSession, subject_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		if subject_id != "":
			var empty_fb := {"dead": true, "id": subject_id, "name": subject_id, "codex_key": ""}
			return {"dead": true, "id": subject_id, "name": subject_id, "codex_key": "", "subject": empty_fb}
		return {}
	var key: Array = _beasts_cache_key(s)
	var cached_v: Variant = s._read_cache.get("beasts", null)
	var base_view: Dictionary
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		base_view = ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)
	else:
		base_view = _build_beasts_snapshot(s)
		s.cache_put("beasts", {"key": key, "data": base_view})
		base_view = base_view.duplicate(true)

	if subject_id != "":
		for raw_b in Array(base_view.get("beasts", [])):
			if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == subject_id:
				base_view["dead"] = false
				base_view["selected_beast_id"] = subject_id
				base_view["subject"] = (raw_b as Dictionary).duplicate(true)
				return base_view
		var fb: Dictionary = _dead_beast_fallback(s, subject_id)
		base_view["dead"] = true
		base_view["id"] = str(fb.id)
		base_view["name"] = str(fb.name)
		base_view["codex_key"] = str(fb.codex_key)
		base_view["selected_beast_id"] = subject_id
		base_view["subject"] = fb
	return base_view


## Pure-peek resolution for a single beast ID (living owned or dead/S11-compacted; beasts-window.md Open Question 4).
## Returns `{dead: false, ...}` for a living owned beast or `{dead: true, id, name, codex_key}` for a dead/compacted ID.
static func beast_subject(s: GameSession, beast_id: String) -> Dictionary:
	if beast_id == "":
		return {}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"dead": true, "id": beast_id, "name": beast_id, "codex_key": ""}
	var view: Dictionary = beasts(s, beast_id)
	var subj: Variant = view.get("subject", null)
	if subj is Dictionary and not (subj as Dictionary).is_empty():
		return (subj as Dictionary).duplicate(true)
	return _dead_beast_fallback(s, beast_id)


static func _dead_beast_fallback(s: GameSession, beast_id: String) -> Dictionary:
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var rec: Dictionary = db.get_record("people", beast_id) if db != null else {}
	var bname: String = ""
	var codex_key: String = ""
	if not rec.is_empty():
		bname = str(rec.get("nickname", ""))
		if bname == "":
			bname = str(rec.get("name", ""))
		var cast_k: String = str(rec.get("cast_key", rec.get("key", "")))
		if cast_k != "":
			codex_key = cast_k
		else:
			var fid: String = BeastKeeper.beast_family_id(gd, rec)
			if fid != "":
				codex_key = "family:" + fid
	if (bname == "" or codex_key == "") and gd != null and gd.registry != null:
		if gd.registry.has_file("world_history"):
			for raw_wb in Array(gd.file("world_history").get("beasts", [])):
				if raw_wb is Dictionary:
					var wb: Dictionary = raw_wb as Dictionary
					var wk: String = str(wb.get("key", ""))
					if wk == beast_id or (codex_key != "" and wk == codex_key):
						if codex_key == "":
							codex_key = wk
						if bname == "":
							bname = str(wb.get("name_hv", wk))
						break
	if bname == "" and db != null:
		for raw_ev in db.all("events"):
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var refs: Variant = ev.get("refs", {})
			if refs is Dictionary and (str((refs as Dictionary).get("b", "")) == beast_id or str((refs as Dictionary).get("beast_id", "")) == beast_id):
				var ev_bname: String = str(ev.get("beast_name", ""))
				if ev_bname != "":
					bname = ev_bname
					break
	if codex_key == "" and s.codex != null and gd != null:
		if s.codex.is_seen(Codex.BOOK_BEASTS, beast_id):
			codex_key = beast_id
			if bname == "":
				for raw_ve in s.codex.visible_entries(Codex.BOOK_BEASTS):
					if raw_ve is Dictionary and str((raw_ve as Dictionary).get("id", "")) == beast_id:
						bname = str((raw_ve as Dictionary).get("title", beast_id))
						break
	if bname == "":
		bname = beast_id
	return {
		"dead": true,
		"id": beast_id,
		"name": bname,
		"codex_key": codex_key,
	}


static func _build_beasts_snapshot(s: GameSession) -> Dictionary:
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var cfg_b: Dictionary = gd.file("creatures_linh_thu")
	var cfg_i: Dictionary = gd.file("creatures_linh_trung")
	var sh: StatSheet = s.sheet()
	var icon_cache: Dictionary = _icon_cache(s)
	var compiled: Dictionary = FighterCompiler.compile_companions(c, gd, db, sh)

	# 1. Capacity & mode flags
	var cap_b_bd: Breakdown = bk.capacity_breakdown(c, sh, s.tree)
	var cap_c_bd: Breakdown = ck.colony_slots_breakdown(c)
	var living_beasts: Array = bk.owned(c)
	var beast_total: int = int(cap_b_bd.total)
	var colony_total: int = int(cap_c_bd.total)
	var has_sg: bool = BeastKeeper.has_spirit_garden(c, gd, sh, s.tree)
	var has_cap16: bool = c.has_capability(16)
	var has_cap17: bool = c.has_capability(17)
	var capacity_view := {
		"beast_used": living_beasts.size(),
		"beast_total": beast_total,
		"colony_used": c.insect_colonies.size(),
		"colony_total": colony_total,
		"over_beast_cap": living_beasts.size() > beast_total,
		"over_colony_cap": c.insect_colonies.size() > colony_total,
		"has_spirit_garden": has_sg,
		"has_cap16": has_cap16,
		"has_cap17": has_cap17,
	}

	# 2. Mastery & Vitality
	var skill_id: String = str(cfg_b.get("skill", "ngu_thu"))
	var sk_rec: Dictionary = Dictionary(c.skills.get(skill_id, {}))
	var mastery_view := {
		"skill_id": skill_id,
		"level": c.skill_level(skill_id),
		"xp": float(sk_rec.get("xp", 0.0)),
		"xp_req": float(cfg_b.get("xp_per_level", 100.0)),
		"max_level": int(cfg_b.get("max_level", 9)),
	}
	var vit_pct: float = sh.total("companion_health_pct")
	var v_mit: float = BeastKeeper.vitality_mitigation(vit_pct)
	var vitality_view := {
		"pct": vit_pct,
		"v_mit": v_mit,
	}
	var vit_bd := Breakdown.new("Companion Vitality / Endurance")
	vit_bd.base("companion_health_pct", vit_pct)
	vit_bd.mul("Endurance mitigation (V_mit)", v_mit)

	# 3. Cave Abode Beast Pen (`home` | `away_active` | `fading` | `dormant` | `none`)
	var pen_view: Dictionary = _beasts_pen_view(gd, db, c)

	# 4. Mount Travel Bonus (Active + Fallback)
	var mount_view: Dictionary = _beasts_mount_view(gd, db, c)
	var mount_bd: Breakdown = BeastKeeper.mount_bonus_breakdown(c, gd, db)

	# 5. Swarm Budget & Reverse-Priority Overload Trim
	var budget_bd: Breakdown = ck.swarm_budget_breakdown(c, sh)
	var swarm_metrics: Dictionary = Dictionary(compiled.get("swarm_metrics", {}))
	var trim: Dictionary = Dictionary(swarm_metrics.get("trim", {}))
	if trim.is_empty():
		trim = ck.evaluate_overload_trim(c, sh, {"active_beasts_override": Array(compiled.get("active_beasts", []))})
	var trims_out: Array = []
	for raw_tr in Array(trim.get("trims", [])):
		if not (raw_tr is Dictionary):
			continue
		var tr: Dictionary = raw_tr as Dictionary
		var tr_sid: String = str(tr.get("species_id", ""))
		var tr_sdef: Dictionary = ck.species_def(tr_sid)
		trims_out.append({
			"colony_id": str(tr.get("id", "")),
			"species_id": tr_sid,
			"name": str(tr_sdef.get("name_vi", tr_sdef.get("name", tr_sid))),
			"n_deploy": int(tr.get("before", 0)),
			"n_eff": int(tr.get("after", 0)),
			"zeroed_stump": bool(tr.get("zeroed_stump", false)),
			"load_before": int(tr.get("load_before", 0)),
			"load_after": int(tr.get("load_after", 0)),
		})
	var swarm_budget_view := {
		"budget": int(trim.get("budget", maxi(1, int(budget_bd.total)))),
		"total_load": int(trim.get("raw_total_load", 0)),
		"raw_total_load": int(trim.get("raw_total_load", 0)),
		"post_trim_load": int(trim.get("total_load", 0)),
		"overloaded": bool(trim.get("overloaded", false)),
		"trims": trims_out,
	}

	# Index compiled companion previews by comp_id (`beast:<id>`, `colony:<id>`)
	var comp_by_id: Dictionary = {}
	for raw_comp in Array(compiled.get("companions", [])):
		if raw_comp is Dictionary:
			var cd: Dictionary = raw_comp as Dictionary
			comp_by_id[str(cd.get("comp_id", ""))] = cd
	var compiled_beast_ids: Array = Array(compiled.get("active_beast_ids", []))
	var metrics_by_col_id: Dictionary = Dictionary(swarm_metrics.get("by_id", {}))
	var z_all: float = float(swarm_metrics.get("z_all", 0.0))

	# 6. Pre-compute symmetric Pack Resonance pairs between living active loyal beasts and colonies
	var beast_res_map: Dictionary = {} # beast_id -> Array[colony_id]
	var col_res_map: Dictionary = {}   # colony_id -> Array[beast_id]
	for raw_b in living_beasts:
		var brec: Dictionary = raw_b as Dictionary
		var bid: String = str(brec.get("id", ""))
		beast_res_map[bid] = []
		if not bool(brec.get("active_in_combat", true)):
			continue
		if int(brec.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, brec):
			continue
		var bel: String = BeastKeeper.beast_primary_element(gd, brec)
		var br: int = int(brec.get("realm_index", 0))
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var cid: String = str(col.get("id", ""))
			var sp_el: String = str(ck.species_def(str(col.get("species_id", ""))).get("element", ""))
			if br >= maxi(0, int(col.get("tier", 0)) - 1) and _InsectColonyKeeper.elements_resonate(gd, bel, sp_el):
				(beast_res_map[bid] as Array).append(cid)
				if not col_res_map.has(cid):
					col_res_map[cid] = []
				(col_res_map[cid] as Array).append(bid)

	# 7. Build Spirit Beasts Roster & per-beast Breakdowns
	var max_realm: int = maxi(0, gd.realms().size() - 1)
	var max_stage: int = int(cfg_b.get("max_stage", 3))
	var stage_req: float = maxf(1.0, float(cfg_b.get("stage_req", 100.0)))
	var tend_healthy_min: int = int(cfg_b.get("loyalty", {}).get("tend_healthy_min", 70))
	var cross_beast_count: int = bk.count_cross_realm_beasts(c)
	var ce: Dictionary = gd.file("combat_engine")
	var u_table: Array = Array(ce.get("U", [6.31, 15.85, 39.81, 100.0, 1758.33]))
	var u_owner: float = maxf(1e-9, float(u_table[clampi(c.realm_index, 0, maxi(0, u_table.size() - 1))]))
	var stage_o: float = maxf(1e-9, Ladder.stage_mult(gd, c.stage))
	var cap17_params: Dictionary = gd.capability(17).get("params", {}) if has_cap17 else {}
	var inj_mult_cfg: float = float(cfg_b.get("injured_power_mult", 0.70))

	var beasts_out: Array = []
	var dead_history: Array = []
	var seen_dead: Dictionary = {}
	for raw_id in c.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)):
			if not seen_dead.has(bid):
				seen_dead[bid] = true
				dead_history.append(_dead_beast_fallback(s, bid))
			continue
		var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, max_realm)
		var st_b: int = clampi(int(rec.get("stage", 0)), 0, max_stage)
		var key_v: String = str(rec.get("key", rec.get("cast_key", "")))
		var is_authored: bool = bool(rec.get("is_authored", false)) or key_v != ""
		var fid: String = BeastKeeper.beast_family_id(gd, rec)
		var fdef: Dictionary = cfg_b.get("beast_families", {}).get(fid, {})
		var elem: String = BeastKeeper.beast_primary_element(gd, rec)
		var dtype: String = BeastKeeper.beast_combat_dtype(gd, rec)
		var btags: Array = BeastKeeper.beast_tags(rec)
		var bname: String = str(rec.get("name", bid))
		var nick: String = str(rec.get("nickname", ""))
		var disp_name: String = nick if nick != "" else bname
		var codex_k: String = key_v if key_v != "" else (("family:" + fid) if fid != "" else "")
		var age_v: float = float(rec.get("age", 0.0))
		var life_v: float = BeastKeeper.beast_lifespan_for(gd, r_b)
		var loy_v: int = int(rec.get("loyalty", 0))
		var loy_min: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, rec)
		var loy_fl: int = bk.loyalty_floor(c, rec)
		var is_natal: bool = bool(rec.get("is_natal", false))
		var bond_y: float = float(rec.get("bond_years", 0.0))
		var natal_pct: float = BeastKeeper.natal_bond_pct(gd, rec)
		var inj_s: int = int(rec.get("injured_seasons", 0))
		var inj_this: bool = bool(rec.get("injured_this_season", false))
		var hatch_this: bool = bool(rec.get("hatched_this_season", false))
		var active_v: bool = bool(rec.get("active_in_combat", true))
		var is_cross: bool = r_b > c.realm_index
		var cross_capped: bool = is_cross and active_v and loy_v >= loy_min and not compiled_beast_ids.has(bid)
		var feed_bill: int = bk.beast_feed_season(c, rec)
		var t_cost: int = bk.tend_cost(c, rec)
		var tv_gain: float = bk.beast_growth_season(c, sh, rec)

		# Advancement readiness & exact blocked reason
		var adv_blocked: String = ""
		var target_r: int = r_b + 1
		if r_b >= max_realm:
			adv_blocked = "max_realm"
		elif inj_s > 0:
			adv_blocked = "beast_injured"
		elif st_b < max_stage:
			adv_blocked = "stage_not_peak"
		elif target_r > bk.max_allowed_realm_for(c, bid, rec):
			adv_blocked = "realm_cap"
		elif target_r > c.realm_index and cross_beast_count >= 1:
			adv_blocked = "cross_realm_beast_cap_reached"
		var adv_ready: bool = adv_blocked == ""
		var adv_fuel: int = bk.advance_fuel(c, target_r) if target_r <= max_realm else 0

		# Per-beast combat preview + structured combat Breakdown
		var comp_entry: Dictionary = Dictionary(comp_by_id.get("beast:" + bid, {}))
		var u_ratio: float = float(u_table[clampi(r_b, 0, maxi(0, u_table.size() - 1))]) / u_owner
		var inj_mult: float = inj_mult_cfg if inj_s > 0 else 1.0
		var hook_scale: float = (sqrt(u_ratio) if is_cross else u_ratio) * inj_mult
		var b_combat_bd: Breakdown = _beast_combat_breakdown(
			gd, cfg_b, c, rec, u_ratio, stage_o, has_cap17, cap17_params, inj_mult, hook_scale
		)
		var b_feed_bd: Breakdown = bk.feed_cost_breakdown(c, rec)
		var b_growth_bd: Breakdown = _beast_growth_breakdown(cfg_b, gd, db, c, sh, rec, tv_gain)
		var b_life_bd := Breakdown.new("Beast lifespan (years)")
		b_life_bd.base("Realm %d beast_lifespan" % r_b, life_v)
		var b_adv_bd: Breakdown = bk.advance_chance(c, sh, bid) if target_r <= max_realm else Breakdown.new("Beast advancement chance").base("Max realm", 0.0)

		var hooks_map: Dictionary = fdef.get("hooks", {})
		var hooks_list: Array = Array(hooks_map.get(elem, hooks_map.get("default", [])))

		beasts_out.append({
			"id": bid,
			"key": key_v,
			"codex_key": codex_k,
			"dead": false,
			"is_authored": is_authored,
			"name": bname,
			"nickname": nick,
			"display_name": disp_name,
			"family_id": fid,
			"family_name": str(fdef.get("name_vi", fdef.get("name", fid))),
			"species": str(rec.get("species", fdef.get("name_vi", fdef.get("name", fid)))),
			"element": elem,
			"dtype": dtype,
			"tags": btags,
			"realm_index": r_b,
			"realm_name": str(gd.realm(r_b).get("name", "")),
			"stage": st_b,
			"stage_label": gd.realm_label(r_b, st_b),
			"tu_vi": float(rec.get("tu_vi", 0.0)),
			"tu_vi_req": stage_req,
			"tu_vi_gain": tv_gain,
			"age": age_v,
			"beast_lifespan": life_v,
			"lifespan_warn": life_v > 0.0 and (life_v - age_v) <= 0.10 * life_v,
			"loyalty": loy_v,
			"loyalty_min": loy_min,
			"loyalty_floor": loy_fl,
			"disobedient": loy_v < loy_min,
			"is_natal": is_natal,
			"bond_years": bond_y,
			"natal_bond_pct": natal_pct,
			"injured_seasons": inj_s,
			"injured_this_season": inj_this,
			"hatched_this_season": hatch_this,
			"active_in_combat": active_v,
			"is_cross_realm": is_cross,
			"cross_realm_active_capped": cross_capped,
			"pack_resonance_with": Array(beast_res_map.get(bid, [])).duplicate(),
			"feed_bill": feed_bill,
			"tend_cost": t_cost,
			"tend_enabled": inj_s > 0 or loy_v < tend_healthy_min,
			"advance_ready": adv_ready,
			"advance_blocked_reason": adv_blocked,
			"advance_insight_pp": float(rec.get("advance_insight_pp", 0.0)),
			"advance_fuel": adv_fuel,
			"combat_preview": {
				"compiled": not comp_entry.is_empty(),
				"c_comp": float(comp_entry.get("c", b_combat_bd.total)),
				"cd": float(comp_entry.get("cd", float(ce.get("K", {}).get("basic_cooldown", 1.0)) / maxf(0.01, 1.0 + natal_pct / 100.0))),
				"dtype": dtype,
				"hook_scale": hook_scale,
			},
			"innate_hook": {
				"family_id": fid,
				"element": elem,
				"hooks_count": hooks_list.size(),
				"hook_scale": hook_scale,
			},
			"portrait_path": beast_portrait_path(rec, icon_cache),
			"breakdowns": {
				"combat": b_combat_bd.to_dict(),
				"feed": b_feed_bd.to_dict(),
				"growth": b_growth_bd.to_dict(),
				"lifespan": b_life_bd.to_dict(),
				"advance_odds": b_adv_bd.to_dict(),
			},
		})

	if s._last_death_natal_beast_id != "" and not seen_dead.has(s._last_death_natal_beast_id):
		var ld_rec: Dictionary = db.get_record("people", s._last_death_natal_beast_id)
		if ld_rec.is_empty() or not bool(ld_rec.get("alive", false)):
			seen_dead[s._last_death_natal_beast_id] = true
			dead_history.append(_dead_beast_fallback(s, s._last_death_natal_beast_id))

	# 8. Build Spirit Insect Colonies Roster (exact player priority order) & per-colony Breakdowns
	var nref_arr: Array = Array(cfg_i.get("n_ref", [50, 120, 300, 750, 1800]))
	var min_dep_arr: Array = Array(cfg_i.get("n_deploy_min", [5, 12, 30, 75, 180]))
	var evo_min_arr: Array = Array(cfg_i.get("evolve_min_count", [100, 250, 600, 1500]))
	var v_evo_arr: Array = Array(cfg_i.get("v_evolve", [0, 100, 320, 1100, 3800]))
	var credit_cap_mult: float = float(cfg_i.get("diet_credit_cap_mult", 2.0))
	var dormant_grace: int = int(cfg_i.get("dormant_grace_seasons", 8))
	var g_breed_val: float = ck.g_breed(c, sh)
	var n_eff_by_id: Dictionary = Dictionary(trim.get("n_eff_by_id", {}))
	var load_by_id: Dictionary = Dictionary(trim.get("load_by_id", {}))
	var eff_ul_by_id: Dictionary = Dictionary(trim.get("eff_unit_load_by_id", {}))
	var pr_by_id: Dictionary = Dictionary(trim.get("pack_resonance_by_id", {}))

	var colonies_out: Array = []
	for idx in c.insect_colonies.size():
		var raw_col: Variant = c.insect_colonies[idx]
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var sid: String = str(col.get("species_id", ""))
		var sdef: Dictionary = ck.species_def(sid)
		var tier: int = clampi(int(col.get("tier", 0)), 0, max_realm)
		var cnt: int = maxi(1, int(col.get("count", 1)))
		var mode: String = str(col.get("mode", "maintain"))
		var dep: int = clampi(int(col.get("deploy_count", 0)), 0, cnt)
		var n_eff: int = int(n_eff_by_id.get(cid, 0 if mode == "dormant" else dep))
		var ld: int = int(load_by_id.get(cid, 0))
		var pr: bool = bool(pr_by_id.get(cid, not Array(col_res_map.get(cid, [])).is_empty()))
		var eul: float = float(eff_ul_by_id.get(cid, ck.eff_unit_load(c, col, pr)))
		var n_ref: int = int(nref_arr[clampi(tier, 0, maxi(0, nref_arr.size() - 1))])
		var n_dep_min: int = int(min_dep_arr[clampi(tier, 0, maxi(0, min_dep_arr.size() - 1))])
		var h_locked: bool = bool(col.get("heirloom_locked", false)) or tier > c.realm_index + 1
		var h_req_realm: int = maxi(0, tier - 1) if h_locked else 0
		var h_req_name: String = str(gd.realm(h_req_realm).get("name", "")) if h_locked else ""
		var f_bill: int = ck.swarm_feed_season(c, col)
		var m_feed: int = ck.maintain_feed(c, col)
		var v_diet: int = ck.v_diet_season(c, col)
		var hatch_this: bool = bool(col.get("hatched_this_season", false))
		var evo_this: bool = bool(col.get("evolved_this_season", false))
		var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))

		var plan: Dictionary = ck.plan_auto_feed(c, col) if mode == "breed" else {}
		var rare_skipped: int = Array(plan.get("skipped_rare_aged", [])).size()
		var cov_state: String = "covered"
		if hatch_this or evo_this:
			cov_state = "waived"
		elif mode == "dormant":
			cov_state = "dormant"
		elif mode == "maintain":
			var m_due: int = maxi(0, m_feed - prepaid)
			cov_state = "covered" if c.linh_thach >= m_due else "shortfall"
		else:
			if bool(plan.get("can_pay", false)):
				cov_state = "stone_substitute" if int(plan.get("sub_cost", 0)) > 0 else "covered"
			else:
				cov_state = "shortfall"

		var target_t: int = tier + 1
		var max_allowed_t: int = mini(max_realm, c.realm_index + 1)
		var ev_min_c: int = int(evo_min_arr[clampi(tier, 0, maxi(0, evo_min_arr.size() - 1))]) if tier < max_realm else 0
		var v_evo: int = int(v_evo_arr[clampi(target_t, 0, maxi(0, v_evo_arr.size() - 1))]) if target_t <= max_realm else 0
		var ev_fuel: int = ck.evolve_fuel(c, target_t) if target_t <= max_realm else 0
		var ev_blocked: String = ""
		if h_locked:
			ev_blocked = "heirloom_locked"
		elif mode == "dormant":
			ev_blocked = "colony_dormant"
		elif tier >= max_allowed_t:
			ev_blocked = "tier_cap"
		elif cnt < ev_min_c:
			ev_blocked = "count_too_low"
		var ev_ready: bool = ev_blocked == ""

		var mrow: Dictionary = Dictionary(metrics_by_col_id.get(cid, {}))
		var comp_entry: Dictionary = Dictionary(comp_by_id.get("colony:" + cid, {}))
		var col_split: float = float(mrow.get("colony_split_mult", 1.0))
		var pay_split: float = float(mrow.get("payload_split_mult", 1.0))
		var pay_scale: float = float(mrow.get("payload_scale", 0.0))
		var pay_active: bool = bool(mrow.get("payload_active", n_eff >= n_dep_min and n_eff > 0))
		var z_i: float = float(mrow.get("z_i", 0.0))
		var share_pct: float = (z_i / z_all * 100.0) if z_all > 1e-9 else 0.0
		var c_combat_bd: Breakdown = _colony_combat_breakdown(cfg_i, c, col, mrow, has_cap17, cap17_params, pr)
		var c_feed_bd: Breakdown = ck.swarm_feed_breakdown(c, col)
		var c_diet_bd: Breakdown = ck.v_diet_breakdown(c, col)
		var c_load_bd: Breakdown = ck.colony_load_breakdown(c, col, dep, Array(compiled.get("active_beasts", [])))
		var c_evo_bd: Breakdown = ck.evolve_chance(c, sh, cid) if target_t <= max_realm else Breakdown.new("Devouring Evolution chance").base("Max tier", 0.0)

		var eff_sum: Array = []
		for raw_h in Array(sdef.get("hooks", [])):
			if raw_h is Dictionary:
				eff_sum.append(str((raw_h as Dictionary).get("slot", "a")))

		colonies_out.append({
			"id": cid,
			"species_id": sid,
			"codex_key": "insect:" + sid,
			"priority_index": idx,
			"name": str(sdef.get("name_vi", sdef.get("name", sid))),
			"name_en": str(sdef.get("name", sid)),
			"element": str(sdef.get("element", "")),
			"dtype": str(sdef.get("dtype", "phys")),
			"tier": tier,
			"tier_realm_name": str(gd.realm(tier).get("name", "")),
			"count": cnt,
			"mode": mode,
			"deploy_count": dep,
			"n_eff": n_eff,
			"load": ld,
			"eff_unit_load": eul,
			"n_ref": n_ref,
			"n_deploy_min": n_dep_min,
			"payload_active": pay_active,
			"colony_split_mult": col_split,
			"payload_split_mult": pay_split,
			"payload_scale": pay_scale,
			"swarm_share_pct": share_pct,
			"combat_preview": {
				"compiled": not comp_entry.is_empty(),
				"c_comp": float(comp_entry.get("c", c_combat_bd.total)),
				"cd": float(comp_entry.get("cd", float(mrow.get("cd_swarm_base", float(ce.get("K", {}).get("basic_cooldown", 1.0)))))),
				"dtype": str(sdef.get("dtype", "phys")),
				"payload_scale": pay_scale,
				"payload_active": pay_active,
			},
			"effects_summary": eff_sum,
			"breed_target": int(col.get("breed_target", 0)),
			"diet_credit": float(col.get("diet_credit", 0.0)),
			"diet_credit_cap": credit_cap_mult * float(v_diet),
			"stone_substitute": bool(col.get("stone_substitute", false)),
			"sovereign": bool(col.get("sovereign", false)),
			"pack_resonance": pr,
			"pack_resonance_with": Array(col_res_map.get(cid, [])).duplicate(),
			"evolve_insight_pp": float(col.get("evolve_insight_pp", 0.0)),
			"dormant_seasons": int(col.get("dormant_seasons", 0)),
			"dormant_grace_seasons": dormant_grace,
			"dormant_protected_by_pen": bool(pen_view.has_active_pen),
			"prepaid_feed_lt": prepaid,
			"hatched_this_season": hatch_this,
			"evolved_this_season": evo_this,
			"heirloom_locked": h_locked,
			"heirloom_req_realm": h_req_realm,
			"heirloom_req_realm_name": h_req_name,
			"feed_bill": f_bill,
			"maintain_feed": m_feed,
			"v_diet_season": v_diet,
			"g_breed": g_breed_val,
			"coverage_state": cov_state,
			"rare_aged_skipped_count": rare_skipped,
			"evolve_ready": ev_ready,
			"evolve_blocked_reason": ev_blocked,
			"evolve_min_count": ev_min_c,
			"v_evolve": v_evo,
			"evolve_fuel": ev_fuel,
			"icon_path": str(sdef.get("icon_path", "")),
			"breakdowns": {
				"combat": c_combat_bd.to_dict(),
				"feed": c_feed_bd.to_dict(),
				"diet": c_diet_bd.to_dict(),
				"load": c_load_bd.to_dict(),
				"evolve_odds": c_evo_bd.to_dict(),
			},
		})

	# 9. Step 13b payment order (`Natal → other beasts → colonies`) + top-level 7 Breakdowns (AC-BW-10)
	var payment_order: Array = []
	var total_feed_lt: int = 0
	var feed_bd := Breakdown.new("Seasonal companion feed (Step 13b)")
	feed_bd.base("Base", 0.0)
	var feed_cut_val: float = bk.feed_cut(c)
	var order_i: int = 0
	for pass_natal in [true, false]:
		for raw_bo in beasts_out:
			var bo: Dictionary = raw_bo as Dictionary
			if bool(bo.is_natal) != pass_natal:
				continue
			var waived: bool = bool(bo.hatched_this_season)
			var bill: int = 0 if waived else int(bo.feed_bill)
			total_feed_lt += bill
			var lbl: String = "%s (%s)" % [str(bo.display_name), "Natal" if pass_natal else "Beast"]
			if waived:
				feed_bd.add("%s [waived]" % lbl, 0.0)
			else:
				feed_bd.add(lbl, float(bill))
			payment_order.append({
				"order_index": order_i,
				"kind": "beast",
				"id": str(bo.id),
				"name": str(bo.display_name),
				"is_natal": pass_natal,
				"mode": "active" if bool(bo.active_in_combat) else "benched",
				"waived": waived,
				"feed_lt": bill,
				"v_diet_season": 0,
			})
			order_i += 1
	for raw_co in colonies_out:
		var co: Dictionary = raw_co as Dictionary
		var waived: bool = bool(co.hatched_this_season) or bool(co.evolved_this_season)
		var mode_c: String = str(co.mode)
		var bill: int = 0
		var v_diet_c: int = 0
		if not waived and mode_c != "dormant":
			var raw_bill: int = int(co.feed_bill) if mode_c == "breed" else int(co.maintain_feed)
			bill = maxi(0, raw_bill - int(co.prepaid_feed_lt))
			if mode_c == "breed":
				v_diet_c = int(co.v_diet_season)
		total_feed_lt += bill
		var lbl_c: String = "%s (%s)" % [str(co.name), mode_c]
		if waived:
			feed_bd.add("%s [waived]" % lbl_c, 0.0)
		elif mode_c == "dormant":
			feed_bd.add("%s [dormant]" % lbl_c, 0.0)
		else:
			feed_bd.add(lbl_c, float(bill))
		payment_order.append({
			"order_index": order_i,
			"kind": "colony",
			"id": str(co.id),
			"name": str(co.name),
			"is_natal": false,
			"mode": mode_c,
			"waived": waived,
			"feed_lt": bill,
			"v_diet_season": v_diet_c,
		})
		order_i += 1
	if feed_cut_val > 0.0:
		feed_bd.add("Asymptotic feed_cut applied (-%.1f%%)" % (feed_cut_val * 100.0), 0.0)

	# Combat summary Breakdown (F3 / F5)
	var combat_bd := Breakdown.new("Companion combat contribution (c_comp)")
	combat_bd.base("Active companions", 0.0)
	for raw_comp in Array(compiled.get("companions", [])):
		if raw_comp is Dictionary:
			var cd: Dictionary = raw_comp as Dictionary
			combat_bd.add("%s (%s)" % [str(cd.get("comp_name", cd.get("comp_id", ""))), str(cd.get("comp_kind", ""))], float(cd.get("c", 0.0)))

	# Swarm Load summary Breakdown
	var swarm_load_bd := Breakdown.new("Swarm control load")
	swarm_load_bd.base("Total deployed load", 0.0)
	for raw_co in colonies_out:
		var co: Dictionary = raw_co as Dictionary
		if int(co.load) > 0:
			swarm_load_bd.add("%s (x%d)" % [str(co.name), int(co.deploy_count)], float(co.load))

	# F2 Odds summary Breakdown (wild taming odds; per-beast advance_odds and per-colony evolve_odds live on rows)
	var f2_bd: Breakdown = bk.tame_chance(c, sh)

	var fshare: float = InteractionRules.focus_yield_share(s.season_time_used)
	var guard_view := {
		"look_only": s.has_pending_event() or s.has_pending_mercy() or s.life_over or s.playthrough_status != KarmicRules.STATUS_ACTIVE or not c.alive,
		"event_waiting": s.has_pending_event() or s.has_pending_mercy(),
		"focus_yield_share": fshare,
		"focus_low": fshare + 1e-6 < 0.50,
		"playthrough_status": str(s.playthrough_status),
		"life_over": bool(s.life_over or not c.alive),
	}

	return {
		"capacity": capacity_view,
		"swarm_budget": swarm_budget_view,
		"mastery": mastery_view,
		"vitality": vitality_view,
		"pen": pen_view,
		"mount": mount_view,
		"guard": guard_view,
		"beasts": beasts_out,
		"colonies": colonies_out,
		"payment_order": payment_order,
		"total_seasonal_feed_lt": total_feed_lt,
		"feed_cut_pct": feed_cut_val * 100.0,
		"overload_notes": Array(compiled.get("overload_notes", [])).duplicate(true),
		"dead_history": dead_history,
		"breakdowns": {
			"capacity": cap_b_bd.to_dict(),
			"colony_capacity": cap_c_bd.to_dict(),
			"swarm_budget": budget_bd.to_dict(),
			"swarm_load": swarm_load_bd.to_dict(),
			"f2_odds": f2_bd.to_dict(),
			"combat": combat_bd.to_dict(),
			"feed": feed_bd.to_dict(),
			"vitality": vit_bd.to_dict(),
			"mount": mount_bd.to_dict(),
		},
	}


static func _beasts_pen_view(gd: GameData, db: WorldDB, c: Character) -> Dictionary:
	var pen_here: int = BeastKeeper.pen_eff_here(gd, db, c)
	var has_active: bool = BeastKeeper.has_active_pen(gd, db, c)
	var level: int = 0
	var unpaid: int = 0
	var state: String = "none"
	if c.home_id != "":
		var home_p: Dictionary = db.get_record("places", c.home_id)
		var qi: Dictionary = home_p.get("qi", {})
		var hrec: Dictionary = CaveAbode.home_rec(qi, c.id)
		var mine: Variant = qi.get("layer1", {}).get(c.id, {})
		if mine is Dictionary:
			var entry: Variant = (mine as Dictionary).get(BeastKeeper.PEN_WORK_ID, {})
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				var ed: Dictionary = entry as Dictionary
				if not bool(ed.get("left", false)) and int(ed.get("level", 0)) > 0:
					level = int(ed.get("level", 0))
					unpaid = int(ed.get("unpaid", 0))
					var dormant_arr: Array = Array(hrec.get("dormant", []))
					if hrec.is_empty() or dormant_arr.has(BeastKeeper.PEN_KEY):
						state = "dormant"
					elif unpaid > 0 or (CaveAbode.is_abode(hrec) and int(hrec.get("unpaid", 0)) > 0 and CaveAbode.grade_of(hrec) > 1):
						state = "fading"
					elif c.location_id == c.home_id:
						state = "home"
					else:
						state = "away_active"
	return {
		"state": state,
		"level": level,
		"pen_eff_here": pen_here,
		"has_active_pen": has_active,
		"unpaid": unpaid,
	}


static func _beasts_mount_view(gd: GameData, db: WorldDB, c: Character) -> Dictionary:
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var table: Array = Array(cfg.get("mount_travel_speed_pct", [15, 25, 35, 45, 55]))
	var mounts: Array = []
	if not table.is_empty():
		for raw_id in c.beasts:
			var bid: String = str(raw_id)
			var rec: Dictionary = db.get_record("people", bid)
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if not BeastKeeper.beast_tags(rec).has("mount"):
				continue
			if int(rec.get("injured_seasons", 0)) > 0:
				continue
			if int(rec.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, rec):
				continue
			var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, table.size() - 1)
			var disp: String = str(rec.get("nickname", ""))
			if disp == "":
				disp = str(rec.get("name", bid))
			mounts.append({
				"id": bid,
				"name": disp,
				"realm_index": r_b,
				"stage": int(rec.get("stage", 0)),
				"bonus_pct": int(roundf(float(table[r_b]))),
			})
	mounts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.bonus_pct) != int(b.bonus_pct):
			return int(a.bonus_pct) > int(b.bonus_pct)
		if int(a.realm_index) != int(b.realm_index):
			return int(a.realm_index) > int(b.realm_index)
		if int(a.stage) != int(b.stage):
			return int(a.stage) > int(b.stage)
		return str(a.id) < str(b.id))
	var active_m: Dictionary = mounts[0] if mounts.size() >= 1 else {}
	var fallback_m: Dictionary = mounts[1] if mounts.size() >= 2 else {}
	return {
		"active_id": str(active_m.get("id", "")),
		"active_name": str(active_m.get("name", "")),
		"bonus_pct": int(active_m.get("bonus_pct", 0)),
		"fallback_id": str(fallback_m.get("id", "")),
		"fallback_name": str(fallback_m.get("name", "")),
		"fallback_pct": int(fallback_m.get("bonus_pct", 0)),
	}


static func _beast_combat_breakdown(
	gd: GameData,
	cfg_b: Dictionary,
	c: Character,
	rec: Dictionary,
	u_ratio: float,
	stage_o: float,
	has_cap17: bool,
	cap17_params: Dictionary,
	inj_mult: float,
	hook_scale: float
) -> Breakdown:
	var base_share: float = float(cfg_b.get("beast_base_share", 0.35))
	var stage_b: float = Ladder.stage_mult(gd, int(rec.get("stage", 0)))
	var is_natal: bool = bool(rec.get("is_natal", false))
	var natal_pct: float = BeastKeeper.natal_bond_pct(gd, rec)
	var cap17_natal: float = float(cap17_params.get("natal_bonus_pct", 20.0)) if (has_cap17 and is_natal) else 0.0
	var loy: float = float(rec.get("loyalty", 0))
	var loy_mult: float = 0.85 + 0.15 * clampf((loy - 30.0) / 70.0, 0.0, 1.0)
	var b := Breakdown.new("Beast combat share (F3)")
	b.base("Base share", base_share)
	if has_cap17:
		b.mul("Beast Soul Union (#17)", float(cap17_params.get("share_mult", 2.0)))
	b.mul("Realm ratio (U_b / U_owner)", u_ratio)
	b.mul("Stage ratio", stage_b / stage_o)
	if natal_pct + cap17_natal > 0.0:
		b.add_pct("Natal bond + #17 bonus", natal_pct + cap17_natal)
	b.mul("Loyalty factor", loy_mult)
	if inj_mult < 1.0:
		b.mul("Injured (-30%)", inj_mult)
	b.add("Innate hook scale (%.2fx)" % hook_scale, 0.0)
	return b


static func _beast_growth_breakdown(
	cfg_b: Dictionary,
	gd: GameData,
	db: WorldDB,
	c: Character,
	sh: StatSheet,
	rec: Dictionary,
	final_gain: float
) -> Breakdown:
	var raw_base: Variant = cfg_b.get("beast_base_tu_vi", 10.0)
	var base_tv: float = 10.0
	if raw_base is Array and not (raw_base as Array).is_empty():
		var arr: Array = raw_base as Array
		base_tv = float(arr[clampi(int(rec.get("realm_index", 0)), 0, arr.size() - 1)])
	else:
		base_tv = float(raw_base)
	var lv: int = c.skill_level(str(cfg_b.get("skill", "ngu_thu")))
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = BeastKeeper.pen_eff_here(gd, db, c)
	var vit: float = maxf(0.0, sh.total("companion_health_pct")) if sh != null else 0.0
	var pct_sum: float = 0.0
	pct_sum += float(lv) * float(cfg_b.get("growth_per_skill_level", 0.10)) * 100.0
	pct_sum += moc * float(cfg_b.get("growth_per_moc_purity", 0.003)) * 100.0
	pct_sum += float(pen) * float(cfg_b.get("growth_per_pen_level", 0.12)) * 100.0
	pct_sum += vit * float(cfg_b.get("growth_per_vitality_pct", 0.005)) * 100.0
	var b := Breakdown.new("Seasonal beast growth (tu vi)")
	b.base("Base tu vi / season", base_tv)
	if pct_sum > 0.0:
		b.add_pct("Skill + Wood + Pen + Vitality", pct_sum)
	if absf(final_gain - b.total) > 1e-6:
		b.add("Adjustment", final_gain - b.total)
	return b


static func _colony_combat_breakdown(
	cfg_i: Dictionary,
	_c: Character,
	col: Dictionary,
	mrow: Dictionary,
	has_cap17: bool,
	cap17_params: Dictionary,
	pack_res: bool
) -> Breakdown:
	var b := Breakdown.new("Swarm combat share (F5)")
	if mrow.is_empty():
		b.base("Not deployed", 0.0)
		return b
	b.base("Base swarm share", float(cfg_i.get("c_swarm_base", 0.45)))
	if has_cap17:
		b.mul("Beast Soul Union (#17)", float(cap17_params.get("share_mult", 2.0)))
	b.mul("Realm ratio (U_t / U_owner)", float(mrow.get("u_ratio", 1.0)))
	b.mul("Swarm size curve (S_N)", float(mrow.get("s_n", 1.0)))
	var col_split: float = float(mrow.get("colony_split_mult", 1.0))
	if col_split < 1.0 - 1e-6:
		b.mul("Share-weighted colony split", col_split)
	if bool(col.get("sovereign", false)):
		b.mul("Swarm Sovereign", float(cfg_i.get("sovereign_power_mult", 1.15)))
	var pay_scale: float = float(mrow.get("payload_scale", 0.0))
	var pay_note: String = "Payload scale %.2fx%s" % [pay_scale, " (Pack Res)" if pack_res else ""]
	b.add(pay_note, 0.0)
	return b


## Pure-peek material picker pool for Beast Advancement (`target_kind == "beast"`) or
## Devouring Evolution (`target_kind == "colony"`), memoized ephemerally in
## [member GameSession._read_cache] keyed by [member GameSession.state_revision] (beasts-window.md §8, AC-BW-04/08).
## Returns a deep copy (`duplicate(true)`), leaves `to_dict()` and `rng` byte-identical,
## computes exact `herb_credit`, `preview_success_count`/`preview_fail_count`, `p_sovereign`,
## and per-item `eligible` / `ineligible_reason`.
static func companion_materials(s: GameSession, target_kind: String, target_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "companion_materials:%s:%s" % [target_kind, target_id]
	var key: Array = _beasts_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var sh: StatSheet = s.sheet()
	var items_f := ItemFactory.new(gd)
	var bt_herbs: Array = Market.breakthrough_main_herbs(gd)
	var max_realm: int = maxi(0, gd.realms().size() - 1)

	var target_value: int = 0
	var min_rarity: int = 0
	var needs_beast_catalyst: bool = false
	var fuel_lt: int = 0
	var odds_breakdown: Dictionary = {}
	var preview_success_count: int = 1
	var preview_fail_count: int = 1
	var p_sovereign: float = 0.0
	var already_sovereign: bool = false

	var allowed_els: Dictionary = {}
	var diet_mats: Array = []
	var diet_herb_els: Array = []

	if target_kind == "beast":
		var rec: Dictionary = db.get_record("people", target_id)
		if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(target_id):
			return {"ok": false, "reason": "not_owned", "target_kind": target_kind, "target_id": target_id, "items": []}
		var cfg_b: Dictionary = gd.file("creatures_linh_thu")
		var target_r: int = mini(max_realm, int(rec.get("realm_index", 0)) + 1)
		var v_core_arr: Array = Array(cfg_b.get("v_core", [0, 80, 240, 800, 2800]))
		var min_r_arr: Array = Array(cfg_b.get("min_rarity", [0, 2, 3, 4, 5]))
		target_value = int(v_core_arr[clampi(target_r, 0, maxi(0, v_core_arr.size() - 1))])
		min_rarity = int(min_r_arr[clampi(target_r, 0, maxi(0, min_r_arr.size() - 1))])
		needs_beast_catalyst = true
		fuel_lt = bk.advance_fuel(c, target_r)
		odds_breakdown = bk.advance_chance(c, sh, target_id).to_dict()
		allowed_els = BeastKeeper.allowed_advance_elements(gd, rec)
	elif target_kind == "colony":
		var col: Dictionary = ck.find_colony(c, target_id)
		if col.is_empty():
			return {"ok": false, "reason": "not_found", "target_kind": target_kind, "target_id": target_id, "items": []}
		var cfg_i: Dictionary = gd.file("creatures_linh_trung")
		var target_t: int = mini(max_realm, int(col.get("tier", 0)) + 1)
		var v_arr: Array = Array(cfg_i.get("v_evolve", [0, 100, 320, 1100, 3800]))
		var min_r_arr: Array = Array(cfg_i.get("min_rarity", [0, 2, 3, 4, 5]))
		target_value = int(v_arr[clampi(target_t, 0, maxi(0, v_arr.size() - 1))])
		min_rarity = int(min_r_arr[clampi(target_t, 0, maxi(0, min_r_arr.size() - 1))])
		needs_beast_catalyst = false
		fuel_lt = ck.evolve_fuel(c, target_t)
		odds_breakdown = ck.evolve_chance(c, sh, target_id).to_dict()
		var cur_count: int = maxi(1, int(col.get("count", 1)))
		var dev_ratio: float = float(cfg_i.get("devour_ratio", 0.80))
		var surv_floor: int = int(cfg_i.get("devour_survivor_floor", 10))
		preview_success_count = maxi(surv_floor, int(floor(float(cur_count) * (1.0 - dev_ratio) + 1e-9)))
		var fail_ratio: float = float(cfg_i.get("evolve_fail_cull_ratio", 0.40))
		preview_fail_count = maxi(1, int(floor(float(cur_count) * (1.0 - fail_ratio) + 1e-9)))
		already_sovereign = bool(col.get("sovereign", false))
		p_sovereign = 0.0 if already_sovereign else ck.sovereign_chance(c, sh, target_t)
		var sdef: Dictionary = ck.species_def(str(col.get("species_id", "")))
		var diet: Dictionary = sdef.get("diet", {})
		diet_mats = Array(diet.get("materials", []))
		diet_herb_els = Array(diet.get("herb_elements", []))
	else:
		return {"ok": false, "reason": "invalid_target_kind", "target_kind": target_kind, "target_id": target_id, "items": []}

	var items_out: Array = []
	for raw_it in db.items_of(c.id):
		var it: Dictionary = raw_it as Dictionary
		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			continue
		var iid: String = str(it.get("id", ""))
		var tpl: String = str(it.get("template", ""))
		var item_r: int = ItemRarity.of(gd, it)
		var held_v: int = items_f.value_of(it)
		var qty: int = maxi(1, int(it.get("qty", 1)))
		var elem_s: String = ""
		var elems: Array = []
		var rk: String = ""
		var raw_rarity: int = 0
		var credit_v: int = 1
		var is_catalyst: bool = false
		var ineligible_reason: String = ""

		if kind == "material":
			var mdef: Dictionary = gd.material(tpl)
			elem_s = str(mdef.get("element", ""))
			if elem_s != "":
				elems = [elem_s]
			rk = str(mdef.get("resource_kind", ""))
			raw_rarity = int(mdef.get("rarity", 0))
			credit_v = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			is_catalyst = (rk == "beast")
			if bool(it.get("bound", false)):
				ineligible_reason = "bound_item"
			elif bool(it.get("reserved", false)):
				ineligible_reason = "reserved_item"
			elif tpl == BeastKeeper.FORBIDDEN_MATERIAL_ID:
				ineligible_reason = "forbidden_material"
			elif mdef.is_empty():
				ineligible_reason = "unknown_material"
			elif item_r < min_rarity:
				ineligible_reason = "low_rarity"
			elif target_kind == "beast":
				if not is_catalyst and (elem_s == "" or not allowed_els.has(elem_s)):
					ineligible_reason = "element_mismatch"
			else:
				if not diet_mats.has(tpl):
					ineligible_reason = "diet_mismatch"
		else:
			var hdef: Dictionary = gd.herb(tpl)
			elems = ItemFactory.herb_elements(hdef)
			elem_s = str(elems[0]) if not elems.is_empty() else ""
			raw_rarity = int(hdef.get("rarity", 0))
			credit_v = BeastKeeper.herb_credit(gd, it)
			if bool(it.get("bound", false)):
				ineligible_reason = "bound_item"
			elif bool(it.get("reserved", false)):
				ineligible_reason = "reserved_item"
			elif int(it.get("plot", -1)) >= 0:
				ineligible_reason = "planted_herb"
			elif bt_herbs.has(tpl):
				ineligible_reason = "breakthrough_herb"
			elif hdef.is_empty():
				ineligible_reason = "unknown_herb"
			elif item_r < min_rarity:
				ineligible_reason = "low_rarity"
			elif target_kind == "beast":
				var el_ok: bool = false
				for he in elems:
					if allowed_els.has(str(he)):
						el_ok = true
						break
				if not el_ok:
					ineligible_reason = "element_mismatch"
			else:
				var diet_ok: bool = false
				for he in elems:
					if diet_herb_els.has(str(he)):
						diet_ok = true
						break
				if not diet_ok:
					ineligible_reason = "diet_mismatch"

		var row := {
			"id": iid,
			"template": tpl,
			"name": str(it.get("name", tpl)),
			"kind": kind,
			"element": elem_s,
			"elements": elems.duplicate(),
			"resource_kind": rk,
			"rarity": raw_rarity,
			"item_rarity": item_r,
			"credit_value": credit_v,
			"herb_credit": credit_v if kind == "herb" else 0,
			"held_value": held_v,
			"qty": qty,
			"age": float(it.get("age", 0.0)),
			"is_beast_catalyst": is_catalyst,
			"eligible": ineligible_reason == "",
			"ineligible_reason": ineligible_reason,
		}
		items_out.append(row)

	items_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea: bool = bool(a.eligible)
		var eb: bool = bool(b.eligible)
		if ea != eb:
			return ea
		if int(a.credit_value) != int(b.credit_value):
			return int(a.credit_value) > int(b.credit_value)
		return str(a.id) < str(b.id))

	var out := {
		"ok": true,
		"target_kind": target_kind,
		"target_id": target_id,
		"target_value": target_value,
		"min_rarity": min_rarity,
		"needs_beast_catalyst": needs_beast_catalyst,
		"fuel_lt": fuel_lt,
		"odds_breakdown": odds_breakdown,
		"items": items_out,
		"preview_success_count": preview_success_count,
		"preview_fail_count": preview_fail_count,
		"p_sovereign": p_sovereign,
		"already_sovereign": already_sovereign,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


# ─────────────────────────────────────────────────────────────────────────────
# Talismans (Phù Lục / Phù Đạo) — Story m1-tl-007 pure-peek GameQuery reads
# ─────────────────────────────────────────────────────────────────────────────

const _TALISMAN_MATERIAL_HINT_IDS := [
	"yeu_dan",
	"han_ngoc",
	"xich_dong",
	"linh_moc_tam",
	"huyen_hoang_thach",
	"dia_hoa_tinh",
	"loi_kich_moc",
	"tu_kim_sa",
]

const _TALISMAN_MATERIAL_HINTS_META := {
	"yeu_dan": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Demon-beast hunts, wild encounters, and regional markets (R2 beast core).",
	},
	"han_ngoc": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Cold mountain veins, alpine biomes, and northern markets (R2 Water ore).",
	},
	"xich_dong": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Volcanic foothills, highland mines, and trade markets (R2 Fire ore).",
	},
	"linh_moc_tam": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Ancient spirit forests, wood-rich wilds, and major city markets (R3 Wood).",
	},
	"huyen_hoang_thach": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Deep earth quarries, karst ridges, and sect/city markets (R3 Earth ore).",
	},
	"dia_hoa_tinh": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Lava vents, volcanic rifts, and specialty trade goods routes (R3 Fire).",
	},
	"loi_kich_moc": {
		"eligible_tiers": [3, 4],
		"sourcing_hint": "Storm-struck peaks, high-tier expeditions, and auction/sect vaults (R4; excluded from 6,000 LT standard shelves).",
	},
	"tu_kim_sa": {
		"eligible_tiers": [3, 4],
		"sourcing_hint": "Salt flats and desert ore veins, secret realms, and auctions (R4; excluded from 6,000 LT standard shelves).",
	},
}

const _SEALING_STOP_TRIGGERS := [
	"Player Stop latched on Map Z5 (Esc / B)",
	"Blocking world event or decision card requires attention",
	"Lifespan danger or aging threshold reached mid-sealing",
	"Hostile ambush, duel, or severe injury interrupts the workshop",
	"Workshop venue becomes unavailable or abandoned",
	"Escrow integrity or solvency broken before completion",
	"Character death ends the sealing job immediately",
]


static func _talisman_cache_key(s: GameSession, extra: Array = []) -> Array:
	var c: Character = s.player
	var blk: Dictionary = s.pending_blocker()
	var sj: Variant = c.sealing_job if c != null else null
	var sj_sig: String = ""
	if sj is Dictionary:
		var sjd: Dictionary = sj as Dictionary
		sj_sig = "%d:%s:%d/%d:%d" % [
			int(sjd.get("tier", 0)),
			str(sjd.get("sealed_art_id", "")),
			int(sjd.get("seasons_done", 0)),
			int(sjd.get("seasons_total", 0)),
			int(sjd.get("reserved_ink", 0)),
		]
	var key: Array = [
		s.state_revision,
		s.year,
		s.season_index(),
		int(roundf(s.season_time_used * 1000.0)),
		str(blk.get("kind", "none")),
		c.location_id if c != null else "",
		c.realm_index if c != null else 0,
		c.skill_level("phu_luc") if c != null else 0,
		c.known_talisman_patterns.size() if c != null else 0,
		c.slotted_talismans.size() if c != null else 0,
		str(c.slotted_phu_bao.get("item_id", "")) if (c != null and c.slotted_phu_bao is Dictionary) else "",
		c.linh_thach if c != null else 0,
		c.sealing_exhaustion_seasons if c != null else 0,
		sj_sig,
		not s._multi_run.is_empty(),
		s._multi_stop_latched,
		s._fight_prep_talismans.hash(),
		s._fight_prep_choices.hash(),
		c.prep_choice_presets.hash() if c != null else 0,
		s._travel_talisman_toggles.hash(),
		s._event_talisman_toggles.hash(),
		str(s._breakthrough_pha_canh_override),
	]
	key.append_array(extra)
	return key


static func _talisman_venue_info(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var loc_id: String = str(c.location_id)
	var place: Dictionary = db.get_record("places", loc_id)
	var loc_name: String = str(place.get("name", loc_id))
	var altar_eff: int = Talismans.altar_level_eff(gd, db, c)
	var raw_altar_lv: int = 0
	var altar_state: String = "none"
	if c.home_id != "":
		var hp: Dictionary = db.get_record("places", c.home_id)
		var qi: Dictionary = Dictionary(hp.get("qi", {}))
		var ab: Variant = qi.get("abode", null)
		if ab is Dictionary and not (ab as Dictionary).is_empty():
			altar_state = str((ab as Dictionary).get("state", "open"))
		var mine: Variant = qi.get("layer1", {}).get(c.id, {})
		if mine is Dictionary:
			var entry: Variant = (mine as Dictionary).get(Talismans.ALTAR_WORK_ID, {})
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				raw_altar_lv = int((entry as Dictionary).get("level", 0))
				if bool((entry as Dictionary).get("left", false)):
					altar_state = "left"
				elif raw_altar_lv > 0 and altar_state == "none":
					altar_state = "open"
				if raw_altar_lv > 0 and c.location_id == c.home_id and altar_eff < raw_altar_lv and altar_state == "open":
					altar_state = "damaged"
	var hall_bonus: float = Talismans.seat_hall_talisman_success(gd, db, c, sh)
	var altar_per_lv: float = float(cfg.get("altar_success_per_level", 4.0))
	var altar_ink_per_lv: float = float(cfg.get("altar_ink_cut_per_level", 0.03))
	var altar_bonus: float = float(altar_eff) * altar_per_lv
	var altar_yield_k: float = float(cfg.get("altar_yield_k", 10.0))
	var altar_yield_p: float = float(altar_eff) / (float(altar_eff) + altar_yield_k) if altar_eff > 0 else 0.0

	var venue_kind: String = "portable"
	var venue_label: String = "Portable Brush (No Facility)"
	var non_stack_note: String = ""
	if altar_eff > 0 and altar_bonus >= hall_bonus:
		venue_kind = "altar"
		venue_label = "Home Spirit-Brush Altar L%d (+%.0f%% success, -%.0f%% ink)" % [altar_eff, altar_bonus, float(altar_eff) * altar_ink_per_lv * 100.0]
		if hall_bonus > 0.0:
			non_stack_note = "Home Altar and Sect Hall do not stack; using stronger Home Altar (+%.0f%% vs +%.0f%%)." % [altar_bonus, hall_bonus]
	elif hall_bonus > 0.0:
		venue_kind = "hall"
		venue_label = "Sect Talisman Hall (+%.0f%% success)" % hall_bonus
		if altar_eff > 0:
			non_stack_note = "Home Altar and Sect Hall do not stack; using stronger Sect Hall (+%.0f%% vs +%.0f%%)." % [hall_bonus, altar_bonus]
	elif raw_altar_lv > 0 and c.location_id != c.home_id:
		venue_label = "Portable Brush (Home Altar L%d is at your abode)" % raw_altar_lv
	elif raw_altar_lv > 0 and altar_eff == 0:
		venue_label = "Portable Brush (Home Altar %s)" % altar_state

	return {
		"kind": venue_kind,
		"label": venue_label,
		"home_altar_level": raw_altar_lv,
		"altar_level_eff": altar_eff,
		"altar_state": altar_state,
		"altar_bonus_pct": altar_bonus,
		"altar_ink_cut_pct": float(altar_eff) * altar_ink_per_lv * 100.0,
		"altar_yield_chance": altar_yield_p,
		"hall_bonus_pct": hall_bonus,
		"non_stacking_note": non_stack_note,
		"location_id": loc_id,
		"location_name": loc_name,
	}


static func _talisman_payload_summary(d: Dictionary, eff_tier: int, gd: GameData, tp_pct: float) -> String:
	var cat: String = str(d.get("category", ""))
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	if cat == "slotted_combat":
		var aspec: Dictionary = Dictionary(d.get("art_spec", {}))
		var akind: String = str(aspec.get("kind", "attack"))
		if akind == "attack":
			var c_art: float = float(aspec.get("c_art", 2.6))
			var cd: float = float(aspec.get("cooldown", 3.0))
			return "0-Qi Fire Strike (c=%.1f, T%d anchor, %.1fs CD)" % [c_art, eff_tier, cd]
		if akind == "cast_ward":
			var s_tal: float = float(aspec.get("s_tal", 4.5))
			var dur: float = float(aspec.get("duration", 4.0))
			return "0-Qi Shield Ward (S=%.1f W4_tal, %.0fs duration, T%d anchor)" % [s_tal, dur, eff_tier]
		if akind == "cleanse":
			var cc: int = int(aspec.get("cleanse_curses", 1))
			var cs: int = int(roundf(float(aspec.get("cleanse_share", 0.5)) * 100.0))
			return "0-Qi Cleanse (%d curse + %d%% debuffs, fixed)" % [cc, cs]
		return str(d.get("desc", ""))
	if cat == "fight_prep":
		var fp: Dictionary = Dictionary(d.get("fight_payload", {}))
		var base_arr: Array = Array(cfg.get("prep_base_pts", [12, 16, 20, 25, 30]))
		var base_pts: float = float(base_arr[clampi(eff_tier, 0, base_arr.size() - 1)])
		var mult: float = maxf(0.5, 1.0 + tp_pct / 100.0)
		var eff_pts: float = base_pts * mult
		var layer: String = str(fp.get("target_layer", "L4"))
		var scope_s: String = ", ".join(PackedStringArray(Array(fp.get("scope", []))))
		return "Fight-Start Opt-In: +%.1f%% %s (%s)" % [eff_pts, layer, scope_s]
	if cat == "world_utility":
		var tid: String = str(d.get("id", ""))
		if tid == "than_hanh":
			return "Dual-Use: +%d Flee on Event OR 0-Qi Combat Escape (e=0.55)" % int(cfg.get("than_hanh_event_bonus", 20))
		if tid == "an_than":
			return "+%d Stealth on Event OR 0.50x Travel Hazard (first %d seasons)" % [
				int(cfg.get("an_than_stealth_bonus", 25)),
				int(cfg.get("conceal_max_seasons", 3)),
			]
		if tid == "suc_dia":
			return "+%d%% Non-Teleport Travel Speed (up to %.1f seasons)" % [
				int(cfg.get("suc_dia_travel_speed_pct", 100)),
				float(cfg.get("suc_dia_max_seasons", 2.0)),
			]
		return str(d.get("desc", ""))
	if cat == "breakthrough":
		return "+%d pp Pill Breakthrough Chance (1 per realm step; default ON first try)" % int(d.get("value", 5))
	return str(d.get("desc", ""))


static func _talisman_material_rows(s: GameSession) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var items_f := ItemFactory.new(gd)
	var rows: Array = []
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			continue
		if bool(it.get("reserved", false)) or bool(it.get("bound", false)):
			continue
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		var qty: int = int(it.get("qty", 1))
		if qty <= 0:
			continue
		var tpl: String = str(it.get("template", ""))
		var is_forbidden: bool = (kind == "material" and tpl == Talismans.FORBIDDEN_MATERIAL_ID)
		var elem_s: String = ""
		var elems: Array = []
		var raw_r: int = 1
		var base_v: int = 1
		var rk: String = ""
		if kind == "material":
			var mdef: Dictionary = gd.material(tpl)
			elem_s = str(mdef.get("element", ""))
			if elem_s != "":
				elems = [elem_s]
			raw_r = int(mdef.get("rarity", 1))
			base_v = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			rk = str(mdef.get("resource_kind", ""))
		else:
			var hdef: Dictionary = gd.herb(tpl)
			elems = ItemFactory.herb_elements(hdef)
			elem_s = str(elems[0]) if not elems.is_empty() else ""
			raw_r = int(hdef.get("rarity", 1))
			base_v = maxi(1, items_f.value_of(it))
			rk = "herb"
		var item_r: int = ItemRarity.of(gd, it)
		rows.append({
			"id": str(it.get("id", "")),
			"template": tpl,
			"name": str(it.get("name", tpl)),
			"kind": kind,
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "",
			"elements": elems.duplicate(),
			"rarity": raw_r,
			"item_rarity": item_r,
			"base_value": base_v,
			"value": base_v,
			"qty": qty,
			"origin_market": str(it.get("origin_market", "")),
			"resource_kind": rk,
			"is_forbidden": is_forbidden,
			"ineligible_reason": "forbidden_material" if is_forbidden else "",
			"icon_path": "",
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_forbidden) != bool(b.is_forbidden):
			return not bool(a.is_forbidden)
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.base_value) != int(b.base_value):
			return int(a.base_value) < int(b.base_value)
		return str(a.id) < str(b.id))
	return rows


static func _talisman_origin_markets(db: WorldDB, picked_materials: Array, picked_catalyst: Dictionary) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for entry in picked_materials:
		if entry is Dictionary:
			var iid: String = str((entry as Dictionary).get("id", ""))
			var rec: Dictionary = db.get_record("items", iid) if iid != "" else {}
			var om: String = str(rec.get("origin_market", (entry as Dictionary).get("origin_market", "")))
			if om != "" and not seen.has(om):
				seen[om] = true
				out.append(om)
	if not picked_catalyst.is_empty():
		var cid: String = str(picked_catalyst.get("id", ""))
		var crec: Dictionary = db.get_record("items", cid) if cid != "" else {}
		var com: String = str(crec.get("origin_market", picked_catalyst.get("origin_market", "")))
		if com != "" and not seen.has(com):
			seen[com] = true
			out.append(com)
	return out


static func _talisman_known_arts_partition(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var lib_arts: Dictionary = {}
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		lib_arts = Dictionary(gd.file("combat_library").get("arts", {}))
	var pb_cfg: Dictionary = gd.file(Talismans.CONFIG_FILE).get("phu_bao", {})
	var c_base: float = float(pb_cfg.get("c_pb_base", 2.8))
	var c_slope: float = float(pb_cfg.get("c_pb_slope", 0.25))
	var c_min: float = float(pb_cfg.get("c_pb_min", 3.0))
	var c_max: float = float(pb_cfg.get("c_pb_max", 4.5))
	var whitelisted: Array = []
	var excluded: Array = []
	var seen_ids: Dictionary = {}
	if c != null:
		for tk in c.techniques:
			var td_v: Variant = c.techniques[tk]
			if not (td_v is Dictionary):
				continue
			var td: Dictionary = td_v as Dictionary
			var layer: int = int(td.get("layer", 1))
			var def_d: Dictionary = td.get("def", {}) as Dictionary if td.get("def", null) is Dictionary else {}
			var tech_name: String = str(def_d.get("name", td.get("name", str(tk))))
			var ab_list: Array = Array(def_d.get("abilities", td.get("abilities", [])))
			for ab in ab_list:
				if not (ab is Dictionary):
					continue
				var abd: Dictionary = ab as Dictionary
				if layer < int(abd.get("unlock_layer", 1)):
					continue
				var aid: String = str(abd.get("ability_id", abd.get("id", "")))
				if aid == "" or seen_ids.has(aid):
					continue
				seen_ids[aid] = true
				var art_def: Dictionary = {}
				if lib_arts.has(aid) and lib_arts[aid] is Dictionary:
					art_def = (lib_arts[aid] as Dictionary).duplicate(true)
				else:
					art_def = abd.duplicate(true)
				if str(art_def.get("id", "")) == "":
					art_def["id"] = aid
				var art_name: String = str(art_def.get("name", abd.get("name", aid)))
				var chk: Dictionary = Talismans.is_sealable_art(art_def)
				var sealed_el: String = Talismans.art_sealed_element(gd, art_def)
				var c_art: float = float(art_def.get("c_art", art_def.get("c", 0.0)))
				if bool(chk.ok):
					var c_pb: float = clampf(c_base + c_slope * c_art, c_min, c_max)
					whitelisted.append({
						"id": aid,
						"name": art_name,
						"element": sealed_el,
						"element_name": gd.element_name(sealed_el) if sealed_el != "" else "Elementless",
						"c_art": c_art,
						"c_pb": c_pb,
						"technique_id": str(tk),
						"technique_name": tech_name,
					})
				else:
					excluded.append({
						"id": aid,
						"name": art_name,
						"element": sealed_el,
						"reason_key": str(chk.get("reason_key", "")),
						"reason": str(chk.get("reason", "Not eligible for Phù Bảo sealing.")),
						"technique_id": str(tk),
						"technique_name": tech_name,
					})
	whitelisted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.c_art), float(b.c_art)):
			return float(a.c_art) > float(b.c_art)
		return str(a.id) < str(b.id))
	excluded.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.id) < str(b.id))
	return {"whitelisted": whitelisted, "excluded": excluded}


## Pure-peek Talisman Workshop root snapshot (`design/ux/talisman-screen.md §2–§6`, AC-1).
## Deep-copied via `duplicate(true)`, memoized only in non-serialized `GameSession._read_cache`,
## leaves `to_dict()` and `rng.state` byte-identical.
static func talismans(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "talismans:root"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var skill_id: String = str(cfg.get("skill", "phu_luc"))
	var cur_lv: int = c.skill_level(skill_id)
	var max_lv: int = int(cfg.get("max_level", 9))
	var xp_per: int = int(cfg.get("xp_per_level", 100))
	var sk_rec: Variant = c.skills.get(skill_id, null)
	var cur_xp: int = int(floor(float((sk_rec as Dictionary).get("xp", 0.0)))) if sk_rec is Dictionary else 0
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))

	var fy: Dictionary = season_focus_yield(s)
	var blk: Dictionary = s.pending_blocker().duplicate(true)
	var look_only: bool = str(blk.get("kind", "none")) != "none"
	var life_ended: bool = (
		s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not c.alive
	)

	# Index owned pattern items in bag
	var bag_patterns: Dictionary = {}
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "talisman_pattern":
			continue
		var pid: String = str(it.get("pattern_id", it.get("template", "")))
		if pid != "" and not bag_patterns.has(pid):
			bag_patterns[pid] = {
				"item_id": str(it.get("id", "")),
				"qty": maxi(1, int(it.get("qty", 1))),
				"name": str(it.get("name", pid)),
			}

	var templates_out: Array = []
	var pattern_entries: Array = []
	var pattern_seen: Dictionary = {}
	for raw_d in Array(cfg.get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
		var fixed_t: int = int(d.get("fixed_tier", 0)) if is_fixed else -1
		var max_t: int = fixed_t if is_fixed else mini(4, c.realm_index)
		var def_t: int = fixed_t if is_fixed else clampi(c.realm_index, 0, 4)
		var owned_by_tier: Dictionary = {}
		var owned_total: int = 0
		if is_fixed:
			var qf: int = Talismans.owned_talisman_qty(db, c.id, tid, fixed_t)
			owned_by_tier[fixed_t] = qf
			owned_total = qf
		else:
			for t_idx in range(5):
				var qt: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if qt > 0:
					owned_by_tier[t_idx] = qt
					owned_total += qt
		var req_pat: bool = bool(d.get("requires_pattern", false))
		var pat_known: bool = (not req_pat) or c.has_talisman_pattern(tid)
		var min_lv: int = int(d.get("min_level", 0))
		var lock_reason: String = ""
		if req_pat and not pat_known:
			lock_reason = "Requires learning pattern first."
		elif cur_lv < min_lv:
			lock_reason = "Requires Way of Talismans L%d." % min_lv
		elif is_fixed and fixed_t > c.realm_index:
			lock_reason = "Requires %s realm." % str(gd.realm(fixed_t).get("name", "Realm %d" % fixed_t))
		var elem_s: String = str(d.get("element", ""))
		templates_out.append({
			"id": tid,
			"name": str(d.get("name", tid)),
			"name_en": str(d.get("name_en", d.get("name", tid))),
			"category": str(d.get("category", "slotted_combat")),
			"use": str(d.get("use", "")),
			"dual_use_combat": bool(d.get("dual_use_combat", false)),
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
			"tier_mode": str(d.get("tier_mode", "scaled")),
			"fixed_tier": fixed_t,
			"min_level": min_lv,
			"tier_min_levels": min_lv_by_tier.duplicate(),
			"requires_pattern": req_pat,
			"pattern_known": pat_known,
			"pattern_in_bag_id": str(bag_patterns.get(tid, {}).get("item_id", "")),
			"difficulty": int(d.get("difficulty", 45)),
			"yield_base": int(d.get("yield_base", 1)),
			"allow_bonus_yield": bool(d.get("allow_bonus_yield", true)),
			"base_value": int(d.get("base_value", 4)),
			"market_shelved": bool(d.get("market_shelved", true)),
			"desc": str(d.get("desc", "")),
			"owned_total": owned_total,
			"owned_by_tier": owned_by_tier,
			"default_tier": def_t,
			"max_tier": max_t,
			"unlocked": lock_reason == "",
			"lock_reason": lock_reason,
			"icon_path": "",
			"art_spec": Dictionary(d.get("art_spec", {})).duplicate(true),
			"fight_payload": Dictionary(d.get("fight_payload", {})).duplicate(true),
			"utility_spec": Dictionary(d.get("utility_spec", {})).duplicate(true),
		})
		if req_pat:
			pattern_seen[tid] = true
			var bag_info: Dictionary = Dictionary(bag_patterns.get(tid, {}))
			var status: String = "known" if c.has_talisman_pattern(tid) else ("in_bag" if not bag_info.is_empty() else "codex_only")
			pattern_entries.append({
				"id": tid,
				"name": "%s Pattern" % str(d.get("name", tid)),
				"kind": "slip",
				"target_id": tid,
				"tier": fixed_t if is_fixed else 0,
				"rarity": clampi((fixed_t if is_fixed else 2) + 1, 1, 6),
				"status": status,
				"item_id": str(bag_info.get("item_id", "")),
				"qty": int(bag_info.get("qty", 0)),
				"desc": str(d.get("desc", "")),
				"sourcing_hint": "Sect pavilions, high-tier auctions, and ruin vaults.",
			})

	var pb_rarities: Array = Array(cfg.get("phu_bao_pattern_rarities", [4, 5, 6]))
	var pb_tier_names := {2: "Core Formation (T2)", 3: "Nascent Soul (T3)", 4: "Deity Transformation (T4)"}
	for idx in range(3):
		var t_pb: int = 2 + idx
		var pid_pb: String = "phu_bao_t%d" % t_pb
		pattern_seen[pid_pb] = true
		var is_known_pb: bool = c.has_talisman_pattern(pid_pb) or c.has_talisman_pattern("pb_t%d" % t_pb) or c.has_talisman_pattern("phu_bao")
		var bag_pb: Dictionary = Dictionary(bag_patterns.get(pid_pb, bag_patterns.get("pb_t%d" % t_pb, {})))
		var st_pb: String = "known" if is_known_pb else ("in_bag" if not bag_pb.is_empty() else "codex_only")
		pattern_entries.append({
			"id": pid_pb,
			"name": "Talisman Treasure Seal Pattern — %s" % str(pb_tier_names.get(t_pb, "T%d" % t_pb)),
			"kind": "phu_bao",
			"target_id": pid_pb,
			"tier": t_pb,
			"rarity": int(pb_rarities[idx]) if idx < pb_rarities.size() else (t_pb + 2),
			"status": st_pb,
			"item_id": str(bag_pb.get("item_id", "")),
			"qty": int(bag_pb.get("qty", 0)),
			"desc": "Unlocks sealing a direct-hit combat art into a 3-charge Tier %d Talisman Treasure." % t_pb,
			"sourcing_hint": "Sect Talisman Hall vaults, grand auctions, and Core Formation+ ruins.",
		})

	var known_pat_count: int = 0
	for pe in pattern_entries:
		if str((pe as Dictionary).get("status", "")) == "known":
			known_pat_count += 1

	var life_bd: Breakdown = CultivationRules.lifespan(c, gd, sh)
	var out := {
		"venue": _talisman_venue_info(s),
		"skill": {
			"id": skill_id,
			"level": cur_lv,
			"max_level": max_lv,
			"xp": cur_xp,
			"next_xp": xp_per,
			"xp_per_level": xp_per,
		},
		"stats": {
			"than_hon": sh.effective("than_hon", c),
			"thuy_purity": c.linh_can.purity("thuy") if c.linh_can != null else 0.0,
			"khi_van": sh.effective("khi_van", c),
			"talisman_power_pct": sh.total("talisman_power_pct"),
			"has_calligrapher": s.talismans.has_calligrapher(c) if s.talismans != null else false,
		},
		"exhaustion_seasons": c.sealing_exhaustion_seasons,
		"exhaustion_penalty_pct": int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30)),
		"focus_yield_share": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"focus_low": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"stones": c.linh_thach,
		"realm_index": c.realm_index,
		"realm_name": str(gd.realm(c.realm_index).get("name", "Realm %d" % c.realm_index)),
		"age": c.age,
		"lifespan": life_bd.total,
		"year": s.year,
		"season_index": s.season_index(),
		"blocker": blk,
		"look_only": look_only,
		"read_only": look_only or life_ended,
		"sealing_job": sealing_job(s),
		"templates": templates_out,
		"patterns": {
			"known_count": known_pat_count,
			"total_count": pattern_entries.size(),
			"entries": pattern_entries,
		},
		"materials": _talisman_material_rows(s),
		"pouch": talisman_pouch(s),
		"material_hints": talisman_material_hints(s),
		"r4_shelf_cap_lt": 6000,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek live preview for drawing a normal talisman slip batch (`design/ux/talisman-screen.md §2–§3`, AC-1).
## Returns deep-copied Breakdown dicts (`to_dict()`), smart-default vs manual inputs, surplus/Origin/R4/focus
## warnings, XP gains, and purse `before -> after`. Zero WorldDB/Character/RNG mutation.
static func talisman_preview(s: GameSession, req: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {"ok": false, "code": "no_game", "reason": "No active game session."}
	var template_id: String = str(req.get("template_id", req.get("talisman_id", "")))
	var tier: int = int(req.get("tier", -1))
	var cache_slot: String = "talisman_preview:%s:%d:%d" % [template_id, tier, req.hash()]
	var key: Array = _talisman_cache_key(s, [template_id, tier, req.hash()])
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var d: Dictionary = s.talismans.def(template_id)
	var blk: Dictionary = s.pending_blocker()
	var fy: Dictionary = season_focus_yield(s)
	var opts: Dictionary = {
		"season_time_used": s.season_time_used,
		"look_only": str(blk.get("kind", "none")) != "none",
	}
	var explicit_inputs: bool = false
	for k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids", "current_market", "altar_level_eff", "seat_hall_success"]:
		if req.has(k):
			opts[k] = req[k]
			if k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids"]:
				explicit_inputs = true
	if req.has("tier"):
		opts["tier"] = tier

	var pv: Dictionary = s.talismans.preview_draw(c, sh, template_id, tier, opts)
	var eff_tier: int = int(pv.get("tier", 0))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var ink_req: int = int(pv.get("ink", 0))
	var callig: bool = bool(pv.get("calligrapher", false))
	var fail_ref: int = int(floor(float(ink_req) * float(cfg.get("calligrapher_fail_refund", 0.5)))) if callig else 0
	var succ_bd_v: Variant = pv.get("success_breakdown", null)
	var succ_bd_dict: Dictionary = (succ_bd_v as Breakdown).to_dict() if succ_bd_v is Breakdown else {}
	var ink_bd_v: Variant = pv.get("ink_breakdown", null)
	var ink_bd_dict: Dictionary = (ink_bd_v as Breakdown).to_dict() if ink_bd_v is Breakdown else {}
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(db, picked_mats, picked_cat)
	var raw_warns: Array = Array(pv.get("warnings", [])).duplicate(true)
	var origin_split_warn: bool = origin_markets.size() >= 2
	if not origin_split_warn:
		for w in raw_warns:
			var ws: String = str(w).to_lower()
			if ws.find("origin") != -1 or ws.find("mixed") != -1:
				origin_split_warn = true
				break
	var v_req: int = int(pv.get("v_req", 0))
	var elem_s: String = str(d.get("element", ""))
	var requires_cat: bool = (elem_s != "")
	var v_cat_req: int = maxi(1, int(ceil(0.20 * float(v_req) - 1e-6))) if requires_cat and v_req > 0 else 0

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": str(pv.get("code", "")),
		"reason": str(pv.get("reason", "")),
		"template_id": template_id,
		"template_name": str(d.get("name", template_id)),
		"tier": eff_tier,
		"min_rarity": min_r,
		"element": elem_s,
		"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
		"requires_catalyst": requires_cat,
		"smart_default_used": not explicit_inputs,
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown": succ_bd_dict,
		"ink": ink_req,
		"ink_fail_refund": fail_ref,
		"ink_breakdown": ink_bd_dict,
		"stones_before": c.linh_thach,
		"stones_after": maxi(0, c.linh_thach - ink_req),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"v_struct": int(pv.get("v_struct", 0)),
		"v_req": v_req,
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": v_cat_req,
		"surplus_lt": int(pv.get("surplus", 0)),
		"origin_market": str(pv.get("origin_market", "")),
		"origin_markets": origin_markets,
		"origin_split_warn": origin_split_warn,
		"r4_shelf_cap_warn": min_r >= 4,
		"focus_low_warn": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"focus_yield_pct": int(fy.pct),
		"yield_base": int(pv.get("yield_base", 0)),
		"allow_bonus_yield": bool(pv.get("allow_bonus_yield", true)),
		"expected_yield": float(pv.get("expected_yield", 0.0)),
		"altar_level_eff": int(pv.get("altar_level_eff", 0)),
		"p_altar": float(pv.get("p_altar", 0.0)),
		"p_crit": float(pv.get("p_crit", 0.0)),
		"calligrapher": callig,
		"xp_success": s.talismans.xp_for_draw(d, eff_tier, true, cur_lv, false) if not d.is_empty() else 0,
		"xp_fail": s.talismans.xp_for_draw(d, eff_tier, false, cur_lv, false) if not d.is_empty() else 0,
		"payload_summary": _talisman_payload_summary(d, eff_tier, gd, sh.total("talisman_power_pct")) if not d.is_empty() else "",
		"warnings": raw_warns,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek preview for Tab 3 Phù Bảo sealing & Z7 `Confirm Seal` modal (`design/ux/talisman-screen.md §4–§5`, AC-1).
## Evaluates all 3 unlock gates, partitions known arts via `Talismans.is_sealable_art()`, computes `c_pb`, `M_pb`,
## `sealed_l4_pts`, `gap = 0..2` risk rows, lifespan `before -> after`, and all 7 stop triggers.
static func phu_bao_seal_preview(s: GameSession, req: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {"ok": false, "code": "no_game", "reason": "No active game session.", "unlocked": false}
	var cache_slot: String = "phu_bao_seal_preview:%d" % req.hash()
	var key: Array = _talisman_cache_key(s, [req.hash()])
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var min_realm: int = int(pb_cfg.get("min_realm", 2))
	var min_pb_lv: int = int(pb_cfg.get("min_level", 5))
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))

	var eff_tier: int = clampi(int(req.get("tier", clampi(c.realm_index, min_realm, 4))), min_realm, 4)
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var req_lv: int = maxi(min_pb_lv, int(min_lv_by_tier[clampi(eff_tier, 0, min_lv_by_tier.size() - 1)]))
	var has_any_pb_pat: bool = false
	for t_cand in [2, 3, 4]:
		if c.has_talisman_pattern("phu_bao_t%d" % t_cand) or c.has_talisman_pattern("pb_t%d" % t_cand) or c.has_talisman_pattern("phu_bao"):
			has_any_pb_pat = true
			break
	var has_tier_pat: bool = c.has_talisman_pattern("phu_bao_t%d" % eff_tier) or c.has_talisman_pattern("pb_t%d" % eff_tier) or c.has_talisman_pattern("phu_bao")

	var realm_ok: bool = c.realm_index >= min_realm
	var skill_ok: bool = cur_lv >= min_pb_lv
	var gates := {
		"realm_ok": realm_ok,
		"realm_current": c.realm_index,
		"realm_required": min_realm,
		"realm_label": "Core Formation or higher (%s)" % str(gd.realm(min_realm).get("name", "Realm %d" % min_realm)),
		"skill_ok": skill_ok,
		"skill_tier_ok": cur_lv >= req_lv,
		"skill_current": cur_lv,
		"skill_required": min_pb_lv,
		"skill_tier_required": req_lv,
		"pattern_any_ok": has_any_pb_pat,
		"pattern_tier_ok": has_tier_pat,
		"exhaustion_ok": c.sealing_exhaustion_seasons == 0,
		"exhaustion_seasons": c.sealing_exhaustion_seasons,
		"no_active_job": c.sealing_job == null,
	}
	var unlocked: bool = realm_ok

	var arts_part: Dictionary = _talisman_known_arts_partition(s)
	var whitelisted: Array = Array(arts_part.whitelisted)
	var excluded: Array = Array(arts_part.excluded)
	var art_id: String = str(req.get("art_id", req.get("sealed_art_id", "")))
	if art_id == "" and not whitelisted.is_empty():
		art_id = str((whitelisted[0] as Dictionary).get("id", ""))

	var blk: Dictionary = s.pending_blocker()
	var opts: Dictionary = {
		"season_time_used": s.season_time_used,
		"look_only": str(blk.get("kind", "none")) != "none",
	}
	var explicit_inputs: bool = false
	for k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids", "pattern_id", "art_def"]:
		if req.has(k):
			opts[k] = req[k]
			if k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids"]:
				explicit_inputs = true

	var pv: Dictionary = s.talismans.preview_seal_phu_bao(c, sh, eff_tier, art_id, opts)
	var succ_bd_v: Variant = pv.get("success_breakdown", null)
	var succ_bd_dict: Dictionary = (succ_bd_v as Breakdown).to_dict() if succ_bd_v is Breakdown else {}
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(db, picked_mats, picked_cat)
	var origin_split_warn: bool = origin_markets.size() >= 2
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])

	var art_def: Dictionary = Dictionary(s.talismans.resolve_known_art(c, art_id, opts).get("art_def", {}))
	var sealed_el: String = str(pv.get("sealed_element", ""))
	var l4_pts: int = int(pv.get("sealed_l4_pts", 0))
	var synth_item := {
		"id": "preview_phu_bao",
		"is_phu_bao": true,
		"tier": eff_tier,
		"charges": int(pb_cfg.get("charges", 3)),
		"sealed_art_id": art_id,
		"sealed_element": sealed_el,
		"sealed_l4_pts": l4_pts,
	}
	var spec_own: Dictionary = Talismans.compile_phu_bao_spec(synth_item, c, sh, gd, {"sealed_art_def": art_def})
	var c_pb: float = float(spec_own.get("c_pb", 3.0))
	var m_pb: float = float(spec_own.get("M_pb", 45.0))
	var gap_rows: Array = []
	for g_val in [0, 1, 2]:
		var mock_wielder := Character.new()
		mock_wielder.realm_index = maxi(0, eff_tier - g_val)
		mock_wielder.skills[s.talismans.skill()] = {"level": cur_lv, "xp": 0.0}
		var gspec: Dictionary = Talismans.compile_phu_bao_spec(synth_item, mock_wielder, sh, gd, {"sealed_art_def": art_def})
		gap_rows.append({
			"gap": g_val,
			"wielder_realm_index": mock_wielder.realm_index,
			"wielder_realm_name": str(gd.realm(mock_wielder.realm_index).get("name", "Realm %d" % mock_wielder.realm_index)),
			"windup_s": float(gspec.get("windup_ms", 0)) / 1000.0,
			"qi_share_pct": float(gspec.get("qi_share", 0.0)) * 100.0,
			"blood_ratio_pct": float(gspec.get("blood_ratio", 0.50)) * 100.0,
		})

	var seasons_req: int = int(pv.get("seasons", 2))
	var ink_pb: int = int(pv.get("ink", 0))
	var life_total: float = CultivationRules.lifespan(c, gd, sh).total
	var age_after: float = c.age + float(seasons_req) / 4.0
	var ends_year: int = s.year + int(floor(float(s.season_index() + seasons_req) / 4.0))
	var art_name: String = str(art_def.get("name", art_id))
	var fy: Dictionary = season_focus_yield(s)

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": str(pv.get("code", "")),
		"reason": str(pv.get("reason", "")),
		"unlocked": unlocked,
		"gates": gates,
		"tier": eff_tier,
		"min_rarity": min_r,
		"sealed_art_id": art_id,
		"sealed_art_name": art_name,
		"sealed_element": sealed_el,
		"sealed_element_name": gd.element_name(sealed_el) if sealed_el != "" else "Elementless",
		"pattern_id": str(pv.get("pattern_id", "")),
		"seasons": seasons_req,
		"ink": ink_pb,
		"v_req": int(pv.get("v_req", 0)),
		"v_struct": int(pv.get("v_struct", 0)),
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": maxi(1, int(ceil(0.20 * float(int(pv.get("v_req", 0))) - 1e-6))) if sealed_el != "" else 0,
		"surplus_lt": int(pv.get("surplus", 0)),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"smart_default_used": not explicit_inputs,
		"origin_market": str(pv.get("origin_market", "")),
		"origin_markets": origin_markets,
		"origin_split_warn": origin_split_warn,
		"r4_shelf_cap_warn": min_r >= 4,
		"focus_low_warn": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"focus_yield_pct": int(fy.pct),
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown": succ_bd_dict,
		"c_pb": c_pb,
		"m_pb": m_pb,
		"sealed_l4_pts": l4_pts,
		"charges": int(pb_cfg.get("charges", 3)),
		"uses_per_fight": int(pb_cfg.get("uses_per_fight", 1)),
		"v_q0": int(pv.get("v_q0", 0)),
		"xp_success": s.talismans.xp_for_draw({}, eff_tier, true, cur_lv, true),
		"xp_fail": s.talismans.xp_for_draw({}, eff_tier, false, cur_lv, true),
		"exhaustion_success": int(pv.get("exhaustion_success", 4)),
		"exhaustion_fail": int(pv.get("exhaustion_fail", 2)),
		"exhaustion_penalty_pct": int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30)),
		"stones_before": c.linh_thach,
		"stones_after": maxi(0, c.linh_thach - ink_pb),
		"age_before": c.age,
		"age_after": age_after,
		"lifespan_before": life_total,
		"lifespan_after": life_total,
		"ends_year": ends_year,
		"gap_risk_table": gap_rows,
		"stop_triggers": Array(_SEALING_STOP_TRIGGERS).duplicate(),
		"whitelisted_arts": whitelisted,
		"excluded_arts": excluded,
		"warnings": Array(pv.get("warnings", [])).duplicate(true),
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek active Phù Bảo sealing job snapshot (`null` when idle, or enriched 8-field Dict).
## Deep-copied; leaves `to_dict()` and `rng.state` byte-identical.
static func sealing_job(s: GameSession) -> Variant:
	if s == null or s.player == null or s.player.sealing_job == null:
		return null
	if not (s.player.sealing_job is Dictionary):
		return null
	var raw: Dictionary = (s.player.sealing_job as Dictionary).duplicate(true)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var total_s: int = maxi(1, int(raw.get("seasons_total", 2)))
	var done_s: int = clampi(int(raw.get("seasons_done", 0)), 0, total_s)
	var art_id: String = str(raw.get("sealed_art_id", ""))
	var art_name: String = art_id
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
		if lib_arts.has(art_id) and lib_arts[art_id] is Dictionary:
			art_name = str((lib_arts[art_id] as Dictionary).get("name", art_id))
	var sealed_el: String = str(raw.get("sealed_element", ""))
	var item_details: Array = []
	for raw_id in Array(raw.get("reserved_items", [])):
		var iid: String = str(raw_id)
		var rec: Dictionary = db.get_record("items", iid) if db != null else {}
		item_details.append({
			"id": iid,
			"name": str(rec.get("name", iid)),
			"qty": int(rec.get("qty", 1)),
			"rarity": ItemRarity.of(gd, rec) if (gd != null and not rec.is_empty()) else 1,
		})
	var multi_run: Dictionary = s._multi_run if s._multi_run is Dictionary else {}
	var multi_attached: bool = (not multi_run.is_empty()) and str(multi_run.get("kind", "")) == "seal_phu_bao"
	var blk: Dictionary = s.pending_blocker()
	raw["total_seasons"] = total_s
	raw["elapsed_seasons"] = done_s
	raw["current_season_num"] = mini(total_s, done_s + 1)
	raw["remaining_seasons"] = maxi(0, total_s - done_s)
	raw["sealed_art_name"] = art_name
	raw["sealed_element_name"] = gd.element_name(sealed_el) if (gd != null and sealed_el != "") else "Elementless"
	raw["reserved_item_details"] = item_details
	raw["multi_attached"] = multi_attached
	raw["paused"] = (not multi_attached) or bool(multi_run.get("paused", false))
	raw["stop_latched"] = s._multi_stop_latched
	raw["stop_reason"] = str(multi_run.get("stop_reason", ""))
	raw["can_continue"] = str(blk.get("kind", "none")) == "none" and done_s < total_s
	raw["can_cancel"] = str(blk.get("kind", "none")) == "none"
	return raw.duplicate(true)


## Pure-peek table of the 8 R2–R4 prerequisite crafting materials with live owned quantities
## and biome/market sourcing hints (`design/ux/talisman-screen.md §3.3`, AC-1).
static func talisman_material_hints(s: GameSession) -> Array:
	if s == null or s.gd == null:
		return []
	var cache_slot: String = "talisman_material_hints"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Array).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var owned_by_tpl: Dictionary = {}
	if db != null and c != null:
		for raw_it in db.items_of(c.id):
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) != "material":
				continue
			if bool(it.get("reserved", false)) or bool(it.get("bound", false)):
				continue
			var tpl: String = str(it.get("template", ""))
			owned_by_tpl[tpl] = int(owned_by_tpl.get(tpl, 0)) + maxi(0, int(it.get("qty", 1)))

	var out: Array = []
	for mid in _TALISMAN_MATERIAL_HINT_IDS:
		var mdef: Dictionary = gd.material(mid)
		var meta: Dictionary = Dictionary(_TALISMAN_MATERIAL_HINTS_META.get(mid, {}))
		var elem_s: String = str(mdef.get("element", ""))
		var rar: int = int(mdef.get("rarity", 2))
		out.append({
			"id": mid,
			"name": str(mdef.get("name", mid)),
			"rarity": rar,
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
			"base_value": int(mdef.get("base_value", 0)),
			"resource_kind": str(mdef.get("resource_kind", "")),
			"owned_qty": int(owned_by_tpl.get(mid, 0)),
			"eligible_tiers": Array(meta.get("eligible_tiers", [])).duplicate(),
			"sourcing_hint": str(meta.get("sourcing_hint", "")),
			"r4_shelf_excluded": rar >= 4,
			"forbidden_note": "linh_thach_khoang is always excluded from talisman crafting.",
		})
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek snapshot of the player's combat talisman pouch, Phù Bảo slot, held fight-prep and
## utility slips, and active transient toggles (`design/ux/talisman-screen.md §3.6`, AC-1).
static func talisman_pouch(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "talisman_pouch"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var stock_cap: int = Talismans.fight_stock_cap(sh, gd)
	var slot_cap: int = int(sh.total("talisman_slots"))
	if slot_cap <= 0:
		slot_cap = 2 + int(c.realm_index >= 2)
	var slotted_combat: Array = []
	for raw_st in c.slotted_talismans:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = (raw_st as Dictionary).duplicate(true)
		var tpl: String = str(st.get("template", ""))
		var t_tier: int = int(st.get("tier", 0))
		var tdef: Dictionary = Talismans.def_of(gd, tpl)
		var qty: int = Talismans.owned_talisman_qty(db, c.id, tpl, t_tier)
		st["name"] = str(tdef.get("name", tpl))
		st["owned_qty"] = qty
		st["uses_per_fight"] = mini(qty, stock_cap)
		st["category"] = str(tdef.get("category", "slotted_combat"))
		st["element"] = str(tdef.get("element", ""))
		slotted_combat.append(st)

	var pb_out: Dictionary = {}
	var run_pb_charges: int = 0
	if c.slotted_phu_bao is Dictionary and not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_rec: Dictionary = db.get_record("items", pb_id) if pb_id != "" else {}
		if not pb_rec.is_empty():
			var charges: int = int(pb_rec.get("charges", 0))
			run_pb_charges = charges
			var spec: Dictionary = Talismans.compile_phu_bao_spec(pb_rec, c, sh, gd, {
				"phu_bao_armed": bool(s._fight_prep_talismans.get("phu_bao_armed", false)),
			})
			var pb_tier: int = int(pb_rec.get("tier", 2))
			pb_out = {
				"item_id": pb_id,
				"name": str(pb_rec.get("name", "Talisman Treasure")),
				"tier": pb_tier,
				"charges": charges,
				"max_charges": int(pb_rec.get("max_charges", 3)),
				"sealed_art_id": str(pb_rec.get("sealed_art_id", "")),
				"sealed_element": str(pb_rec.get("sealed_element", "")),
				"gap": maxi(0, pb_tier - c.realm_index),
				"windup_s": float(spec.get("windup_ms", 0)) / 1000.0,
				"qi_share_pct": float(spec.get("qi_share", 0.0)) * 100.0,
				"blood_ratio_pct": float(spec.get("blood_ratio", 0.50)) * 100.0,
				"blind_auto_arm": bool(pb_rec.get("blind_auto_arm", true)),
				"safety_latch_armed": bool(s._fight_prep_talismans.get("phu_bao_armed", false)),
				"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])).duplicate(true),
			}

	var held_prep: Array = []
	var held_util: Array = []
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	for raw_d in Array(cfg.get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var cat: String = str(d.get("category", ""))
		if cat == "fight_prep":
			for t_idx in range(5):
				var q: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if q > 0:
					held_prep.append({
						"template": tid,
						"name": str(d.get("name", tid)),
						"use": str(d.get("use", "")),
						"tier": t_idx,
						"qty": q,
					})
		elif cat in ["world_utility", "breakthrough"]:
			var qu: int = Talismans.owned_talisman_qty(db, c.id, tid)
			if qu > 0:
				held_util.append({
					"template": tid,
					"name": str(d.get("name", tid)),
					"category": cat,
					"use": str(d.get("use", "")),
					"qty": qu,
				})

	var out := {
		"slotted_combat": slotted_combat,
		"slot_cap": slot_cap,
		"free_slots_talisman": maxi(0, slot_cap - slotted_combat.size()),
		"fight_stock_cap": stock_cap,
		"slotted_phu_bao": pb_out,
		"run_pb_charges": run_pb_charges,
		"held_prep": held_prep,
		"held_utilities": held_util,
		"breakthrough_used_this_step": c.talisman_used_this_breakthrough,
		"fight_prep": s._fight_prep_talismans.duplicate(true),
		"dao_prep_choices": prep_choices(s, "foreseen"),
		"utility_toggles": {
			"breakthrough_override": s._breakthrough_pha_canh_override,
			"event": s._event_talisman_toggles.duplicate(true),
			"travel": s._travel_talisman_toggles.duplicate(true),
		},
		"has_slotted_shield_ward": s._player_has_slotted_shield_ward(),
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Read-only deep-copied Realms (#8) Plant Plan view for UI/HUD panels (guidance-layer.md Rule 4, Formula F2,
## AC-GL-13, AC-GL-14, W2). Cached ephemerally in [member GameSession._read_cache] keyed by `state_revision`.
static func plant_plan(s: GameSession, recipe_id: String = "") -> Dictionary:
	if s == null or s.player == null:
		return Advisor._empty_plant_plan()
	var cache_key: String = "plant_plan:%d:%s" % [s.state_revision, recipe_id]
	var cached: Variant = s._read_cache.get(cache_key, null)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var out: Dictionary = Advisor.plant_plan(s, recipe_id)
	s.cache_put(cache_key, out.duplicate(true))
	return out.duplicate(true)


## Read-only deep-copied confirm-dialog preview for `retreat_until_ripe(recipe_id)` (time-and-turn.md Rule 8, AC-TT-28).
## Performs 0 WorldDB writes and 0 session.rng draws.
static func retreat_until_ripe_preview(s: GameSession, recipe_id: String = "") -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "code": "no_game", "reason": "no_game", "seasons_spent": 0, "lines": ["No game in progress."]}
	var cache_key: String = "retreat_ripe_preview:%d:%s" % [s.state_revision, recipe_id]
	var cached: Variant = s._read_cache.get(cache_key, null)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var out: Dictionary = s.preview_retreat_until_ripe(recipe_id)
	s.cache_put(cache_key, out.duplicate(true))
	return out.duplicate(true)


## Pure read-only precondition check for a season focus (`time-and-turn.md` Rule 16, `guidance-layer.md` Rule 7).
static func can_do(s: GameSession, focus: String, params: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "reason": "no_game", "reason_key": "focus.reason.no_game", "params": {}}
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		var bk: String = str(blk.get("kind", "event"))
		return {"ok": false, "reason": bk, "reason_key": "focus.reason.blocked_" + bk, "params": {}}
	if focus == "retreat_until_ripe":
		var pv: Dictionary = retreat_until_ripe_preview(s, str(params.get("recipe_id", "")))
		return {"ok": bool(pv.get("ok", false)), "reason": str(pv.get("reason", "")), "reason_key": "focus.reason." + str(pv.get("reason", "")), "params": {}}
	var fp: Dictionary = Advisor.focus_preview(s, focus, params)
	var cd: Dictionary = Dictionary(fp.get("can_do", {}))
	return {
		"ok": bool(cd.get("ok", false)),
		"reason": str(cd.get("reason_key", "")),
		"reason_key": str(cd.get("reason_key", "")),
		"params": Dictionary(cd.get("params", {})).duplicate(true),
	}


## Pure read-only preview for a season focus (`time-and-turn.md` Rules 8 & 16, `guidance-layer.md` Rule 7).
static func preview(s: GameSession, focus: String, params: Dictionary = {}) -> Dictionary:
	if focus == "retreat_until_ripe":
		return retreat_until_ripe_preview(s, str(params.get("recipe_id", "")))
	return Advisor.focus_preview(s, focus, params)


## Deterministic, `_read_cache`-memoized, O(1) Focus Previews for all 10 legal Season Focuses
## (`Cultivate`, `Explore`, `Mission`, `Travel`, `ClosedDoor`, `Brew`, `Refine`, `Talisman`,
## `Breakthrough`, `RetreatUntilRipe`) scaled by `focus_yield_share` with 5-tier Risk Bands
## (guidance-layer.md Rule 7, Formula F4, AC-GL-22, AC-GL-23).
## Strictly read-only: < 1 ms, 0 WorldDB writes, 0 session.rng draws, 0 trial fights, 0 secret-tile leaks.
static func focus_previews(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"state_revision": 0, "focus_yield_share": 0.0, "focuses": {}}
	var opt_hash: String = Advisor._focus_params_hash(opts)
	var cache_key: String = "%d|focus_previews|%s" % [s.state_revision, opt_hash]
	var cached: Variant = s._read_cache.get(cache_key, null)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)

	var shared: Dictionary = Advisor._build_focus_shared_ctx(s)
	var focuses: Dictionary = {}
	var focus_specs := [
		["Cultivate", Dictionary(opts.get("Cultivate", {}))],
		["Explore", Dictionary(opts.get("Explore", {}))],
		["Mission", Dictionary(opts.get("Mission", {}))],
		["Travel", Dictionary(opts.get("Travel", {"dest_id": str(opts.get("travel_dest_id", ""))}))],
		["ClosedDoor", Dictionary(opts.get("ClosedDoor", {"years": int(opts.get("closed_door_years", 5))}))],
		["Brew", Dictionary(opts.get("Brew", {"recipe_id": str(opts.get("brew_recipe_id", ""))}))],
		["Refine", Dictionary(opts.get("Refine", {}))],
		["Talisman", Dictionary(opts.get("Talisman", {}))],
		["Breakthrough", Dictionary(opts.get("Breakthrough", {}))],
		["RetreatUntilRipe", Dictionary(opts.get("RetreatUntilRipe", {"recipe_id": str(opts.get("retreat_recipe_id", ""))}))],
	]
	for spec in focus_specs:
		var fname: String = str(spec[0])
		var fparams: Dictionary = spec[1] as Dictionary
		focuses[fname] = Advisor._focus_preview_impl(s, fname, fparams, shared)

	var out := {
		"state_revision": s.state_revision,
		"focus_yield_share": InteractionRules.focus_yield_share(s.season_time_used),
		"focuses": focuses,
	}
	s.cache_put(cache_key, out.duplicate(true))
	return out.duplicate(true)


# --- Great Projects (#49) Pure-Peek Projections (`ADR-0006`, `ADR-0013`, `UX R3`, `UX R6`) ---

## Pure-peek list of Great Project records & eligible unbuilt sites inside [param province_id]
## (accepts either integer province id e.g. `83` or `"v83"` record id). Ordered by ascending
## numeric `continent_id`, fallback lexicographical `place_id`; returns `[]` for non-eligible
## provinces. Enforces `UX B2` Option A (`can_pledge = false`, `can_start_work = false` when
## `holder_kind == "player"`). Deep-copied, zero `WorldDB` or `rng` writes.
static func province_great_projects(s: GameSession, province_id: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null:
		return out
	var vid: String = Provinces.rid(int(province_id)) if (province_id is int or province_id is float) else str(province_id)
	if vid.is_valid_int():
		vid = Provinces.rid(vid.to_int())
	if vid == "":
		return out
	var prov: Dictionary = s.db.peek_record(Provinces.TABLE, vid)
	if prov.is_empty():
		return out

	var place_ids: Array[String] = []
	var seen: Dictionary = {}
	var seat_pid: String = str(prov.get("seat_place", ""))
	if seat_pid != "":
		seen[seat_pid] = true
		place_ids.append(seat_pid)
	var plist_v: Variant = prov.get("places", null)
	if plist_v is Array:
		for raw_pid in plist_v as Array:
			var pid: String = str(raw_pid)
			if pid != "" and not seen.has(pid):
				seen[pid] = true
				place_ids.append(pid)
	for rec_v in GreatProjects.province_records(s.db, vid):
		if rec_v is Dictionary:
			var rpid: String = str((rec_v as Dictionary).get("place_id", (rec_v as Dictionary).get("id", "")))
			if rpid != "" and not seen.has(rpid):
				seen[rpid] = true
				place_ids.append(rpid)

	var projected: Array[Dictionary] = []
	for pid in place_ids:
		var place: Dictionary = s.db.peek_record("places", pid)
		if place.is_empty():
			continue
		var existing: Dictionary = GreatProjects.place_record(s.db, pid)
		if not existing.is_empty():
			projected.append(_gp_project_record(s, place, prov, existing, true))
		elif not bool(place.get("hidden", false)):
			var elig: Array[String] = GreatProjects.eligible_kinds(s.gd, s.db, place, prov)
			if not elig.is_empty():
				var synth: Dictionary = GreatProjects.make_record(pid, int(place.get("continent_id", -1)), vid, "", 0)
				projected.append(_gp_project_record(s, place, prov, synth, true))

	projected.sort_custom(GreatProjects._compare_records)
	for item in projected:
		out.append(item.duplicate(true))
	return out


## Pure-peek Formula F5 active Signature Landmark Perk access evaluation at [param place_id]
## (`province-panel.md`, `UX R6`). Covers all 7 F5 access statuses, cadence, structured
## `fee_breakdown` & `perk_breakdown` (`Breakdown.to_dict()`), pass toggle state, and auto-pause
## detection. Deep-copied, zero `WorldDB` or `rng` writes.
static func great_project_access(s: GameSession, place_id: String) -> Dictionary:
	var empty_bd: Dictionary = Breakdown.new("").to_dict()
	var base_empty := {
		"has_active_perk": false,
		"place_id": place_id,
		"kind": "",
		"perk_name": "",
		"perk_desc": "",
		"perk_cadence": "",
		"standing_state": GreatProjects.STANDING_UNBUILT,
		"perk_active": false,
		"access_status": "",
		"access_status_key": "",
		"access_tier": "none",
		"access_fee": 0,
		"holder_id": "",
		"holder_kind": "unheld",
		"holder_name": "",
		"holder_openness": 0,
		"player_st": 0.0,
		"is_patron": false,
		"fee_breakdown": empty_bd,
		"perk_breakdown": empty_bd,
		"pass_enabled": false,
		"auto_paused": false,
		"auto_pause_reason": "",
		"can_toggle": false,
		"toggle_refusal_reason": "",
	}
	if s == null or s.gd == null or s.db == null or place_id == "":
		return base_empty.duplicate(true)
	var place: Dictionary = s.db.peek_record("places", place_id)
	var rec: Dictionary = GreatProjects.place_record(s.db, place_id)
	if place.is_empty() or rec.is_empty():
		return base_empty.duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = GreatProjects.kind_def(gd, kind)
	var access_class: String = str(kd.get("access_class", "passive"))
	var has_active: bool = access_class != "passive"
	var cadence: String = str(kd.get("access_cadence", ""))
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var perk_active: bool = GreatProjects.is_perk_active(gd, rec)
	var chk: Dictionary = GreatProjects.access_check(gd, db, c, place)
	var holder_id: String = str(chk.get("holder_id", ""))
	var hkind: String = str(chk.get("holder_kind", GreatProjects.holder_kind(holder_id)))
	var holder_name: String = _gp_holder_name(db, holder_id, hkind)
	var o_dial: int = int(chk.get("open_dial", 0))
	var player_st: float = float(chk.get("standing", 0.0))
	var fee: int = int(chk.get("fee", 0))
	var tier: String = str(chk.get("access_tier", "none"))
	var chk_ok: bool = bool(chk.get("ok", false))
	var chk_reason: String = str(chk.get("reason", ""))
	var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))

	var access_status: String = ""
	if perk_active:
		match tier:
			"member", "own_ground":
				access_status = "free_member"
			"patron":
				access_status = "free_patron"
			"unheld", "passive":
				access_status = "free_unheld"
			"honored":
				access_status = "free_honored"
			"outsider":
				access_status = "outsider_fee"
			_:
				if chk_reason == "hostile_or_war":
					access_status = "refused_hostile"
				elif chk_reason == "sect_closed" or chk_reason == "not_owner":
					access_status = "refused_closed"
	else:
		if chk_reason == "hostile_or_war":
			access_status = "refused_hostile"
		elif chk_reason == "sect_closed":
			access_status = "refused_closed"

	var pass_enabled: bool = c != null and c.gp_access_toggles.has(place_id)
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var present: bool = c != null and GreatProjects.player_present_for_access(c, place_id, kind)
	var is_continuous: bool = cadence in ["per_season", "yearly_array", "seasonal"]

	var auto_paused: bool = false
	var auto_pause_reason: String = ""
	if pass_enabled and is_continuous:
		if not present:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key("away")
		elif not chk_ok:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key(chk_reason)
		elif fee > 0 and c != null and c.linh_thach < fee:
			auto_paused = true
			auto_pause_reason = GreatProjects.refusal_loc_key("insufficient_stones")

	var can_toggle: bool = false
	var toggle_refusal: String = ""
	if has_active and is_continuous:
		if look_locked:
			toggle_refusal = GreatProjects.refusal_loc_key("look_only_lock")
		elif pass_enabled:
			can_toggle = true
		elif not perk_active:
			toggle_refusal = GreatProjects.refusal_loc_key("monument_unpaid" if ss == GreatProjects.STANDING_UNPAID else "monument_incomplete")
		elif not chk_ok:
			toggle_refusal = GreatProjects.refusal_loc_key(chk_reason)
		elif not present:
			toggle_refusal = GreatProjects.refusal_loc_key("away")
		elif fee > 0 and c != null and c.linh_thach < fee:
			toggle_refusal = GreatProjects.refusal_loc_key("insufficient_stones")
		else:
			can_toggle = true

	var out := {
		"has_active_perk": has_active,
		"place_id": place_id,
		"kind": kind,
		"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
		"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
		"perk_cadence": cadence,
		"standing_state": ss,
		"perk_active": perk_active,
		"access_status": access_status,
		"access_status_key": ("gp.access." + access_status) if access_status != "" else "",
		"access_tier": tier,
		"access_fee": fee,
		"holder_id": holder_id,
		"holder_kind": hkind,
		"holder_name": holder_name,
		"holder_openness": o_dial,
		"player_st": player_st,
		"is_patron": is_patron,
		"fee_breakdown": GreatProjects.fee_breakdown_for(gd, c, kind, chk),
		"perk_breakdown": GreatProjects.perk_breakdown_for(gd, kind, rec, not perk_active),
		"pass_enabled": pass_enabled,
		"auto_paused": auto_paused,
		"auto_pause_reason": auto_pause_reason,
		"can_toggle": can_toggle,
		"toggle_refusal_reason": toggle_refusal,
	}
	return out.duplicate(true)


## Pure-peek Phase-2 Own-Ground Monument view for `AbodeScreen` (`abode-screen.md`, `UX R6`).
## Shares `_gp_project_record()` identically with [method province_great_projects] so `record`
## matches the canonical 33+-key DTO 1-to-1 while enabling own-ground controls when at home.
## Deep-copied, zero `WorldDB` or `rng` writes.
static func abode_great_project(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"error": "no_session",
			"has_home": false,
			"home_kind": "",
			"here": false,
			"away_locked": false,
			"look_only_locked": false,
			"unlocked": false,
			"lock_reason_key": "",
			"is_founded_sect_seat": false,
			"abode_grade": 0,
			"active_density": 0.0,
			"req": {"grade": 0, "grade_min": 4, "density": 0.0, "density_min": 1.5, "grade_ok": false, "density_ok": false, "raise_grade_enabled": false, "raise_grade_reason_key": ""},
			"grade_drop_parity_active": false,
			"free_lvl": 0,
			"free_lvl_source": "abode_grade",
			"province_project_busy": false,
			"busy_place_name": "",
			"tho_cut": 0.0,
			"candidate_kinds": [],
			"record": null,
			"tu_linh_upkeep_cut": null,
		}

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var consts: Dictionary = GreatProjects.constants(gd)
	var min_grade: int = int(consts.get("abode_min_grade", 4))
	var min_density: float = float(consts.get("abode_min_density", 1.5))
	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var tho_purity: float = c.linh_can.purity("tho") if c.linh_can != null else 0.0
	var tho_cut: float = GreatProjects.tho_upkeep_cut(gd, tho_purity)

	var home: Dictionary = db.peek_record("places", c.home_id) if c.home_id != "" else {}
	var qi: Dictionary = Dictionary(home.get("qi", {})) if not home.is_empty() else {}
	var ab_rec: Dictionary = CaveAbode.home_rec(qi, c.id) if not qi.is_empty() else {}
	var has_home: bool = not home.is_empty() and not ab_rec.is_empty()
	if not has_home:
		return {
			"ok": true,
			"error": "",
			"has_home": false,
			"home_kind": "",
			"here": false,
			"away_locked": false,
			"look_only_locked": look_locked,
			"unlocked": false,
			"lock_reason_key": "",
			"is_founded_sect_seat": false,
			"abode_grade": 0,
			"active_density": 0.0,
			"req": {"grade": 0, "grade_min": min_grade, "density": 0.0, "density_min": min_density, "grade_ok": false, "density_ok": false, "raise_grade_enabled": false, "raise_grade_reason_key": ""},
			"grade_drop_parity_active": false,
			"free_lvl": 0,
			"free_lvl_source": "abode_grade",
			"province_project_busy": false,
			"busy_place_name": "",
			"tho_cut": tho_cut,
			"candidate_kinds": [],
			"record": null,
			"tu_linh_upkeep_cut": null,
		}

	var is_ab: bool = CaveAbode.is_abode(ab_rec)
	var home_kind: String = "abode" if is_ab else ("starting_room" if bool(ab_rec.get("origin", false)) else "residence")
	var here: bool = c.location_id == c.home_id
	var prov_id: String = str(home.get("province_id", ""))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
	var sh: StatSheet = s.sheet()
	var elig_own: Dictionary = GreatProjects.check_own_ground_eligibility(gd, db, c, home, sh)
	var unlocked: bool = bool(elig_own.get("ok", false))
	var is_sect_seat: bool = bool(elig_own.get("is_sect_seat", false))
	var g: int = CaveAbode.grade_of(ab_rec) if is_ab else int(elig_own.get("grade", 0))
	var active_density: float = float(elig_own.get("density", 0.0))
	var grade_ok: bool = g >= min_grade
	var density_ok: bool = active_density + 1e-9 >= min_density

	var raise_enabled: bool = false
	var raise_reason_key: String = ""
	if home_kind != "abode":
		raise_reason_key = "ui.abode.monument.locked_residence"
	elif look_locked:
		raise_reason_key = GreatProjects.refusal_loc_key("look_only_lock")
	elif not here:
		raise_reason_key = GreatProjects.refusal_loc_key("away")
	elif g >= 5:
		raise_reason_key = ""
	elif int(ab_rec.get("pending", 0)) > 0:
		raise_reason_key = GreatProjects.refusal_loc_key("project_already_active")
	elif (g + 1) > CaveAbode.top_grade(gd, c.realm_index):
		raise_reason_key = GreatProjects.refusal_loc_key("grade_or_density_low")
	else:
		raise_enabled = true

	var lock_reason_key: String = ""
	if not unlocked:
		lock_reason_key = "ui.abode.monument.locked_residence" if (home_kind != "abode" and not is_sect_seat) else GreatProjects.refusal_loc_key("abode_requirements_not_met")

	var existing: Dictionary = GreatProjects.place_record(db, c.home_id)
	var has_standing: bool = not existing.is_empty() and int(existing.get("stage", 0)) >= 1
	var grade_drop_parity: bool = (home_kind == "abode") and not is_sect_seat and not unlocked and has_standing

	var free_lvl_source: String = "sect_institutions" if is_sect_seat else "abode_grade"
	var free_lvl: int = 0
	if is_sect_seat:
		var sect: Dictionary = db.peek_record("sects", c.sect_id)
		free_lvl = GreatProjects.free_level_from_institutions(GreatProjects.institutions_level(gd, db, sect))
	else:
		free_lvl = maxi(1, g) + int(consts.get("abode_free_level_offset", 2))

	var busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, c.home_id)
	var busy_place_name: String = ""
	if busy:
		for prec_v in GreatProjects.province_records(db, prov_id):
			if prec_v is Dictionary:
				var prec: Dictionary = prec_v as Dictionary
				var ppid: String = str(prec.get("place_id", prec.get("id", "")))
				if ppid != c.home_id and str(prec.get("work_phase", GreatProjects.PHASE_IDLE)) != GreatProjects.PHASE_IDLE:
					busy_place_name = str(db.peek_record("places", ppid).get("name", ppid))
					break

	var is_player_ground: bool = not is_sect_seat
	var candidates: Array[Dictionary] = _gp_candidate_kinds_for(s, home, prov, is_player_ground, free_lvl)
	var rec_view: Variant = null
	if not existing.is_empty():
		rec_view = _gp_project_record(s, home, prov, existing, false)

	var out := {
		"ok": true,
		"error": "",
		"has_home": true,
		"home_kind": home_kind,
		"here": here,
		"away_locked": not here,
		"look_only_locked": look_locked,
		"unlocked": unlocked,
		"lock_reason_key": lock_reason_key,
		"is_founded_sect_seat": is_sect_seat,
		"abode_grade": g,
		"active_density": active_density,
		"req": {
			"grade": g,
			"grade_min": min_grade,
			"density": active_density,
			"density_min": min_density,
			"grade_ok": grade_ok,
			"density_ok": density_ok,
			"raise_grade_enabled": raise_enabled,
			"raise_grade_reason_key": raise_reason_key,
		},
		"grade_drop_parity_active": grade_drop_parity,
		"free_lvl": free_lvl,
		"free_lvl_source": free_lvl_source,
		"province_project_busy": busy,
		"busy_place_name": busy_place_name,
		"tho_cut": tho_cut,
		"candidate_kinds": candidates,
		"record": rec_view,
		"tu_linh_upkeep_cut": _gp_tu_linh_upkeep_cut(s, c.home_id),
	}
	return out.duplicate(true)


## Pure-peek sparse continent-wide Great Project overlay list for `MapView` / `MapScreen` / `PlacesPanel`
## (`hud.md` Elements `36–37`, `UX R3`, `ADR-0006`, `ADR-0014`). Iterates strictly over `db.table("great_projects")`
## (never scanning all 1,494 places) and filters by `MapKnowledge.knows_place`. Deep-copied, zero writes.
static func map_great_projects(s: GameSession) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null:
		return out
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	if db.count(GreatProjects.TABLE) == 0:
		return out
	var c: Character = s.player
	var know: MapKnowledge = s.knowledge
	for rec_v in GreatProjects.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if pid == "":
			continue
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty() or bool(place.get("hidden", false)):
			continue
		if know != null and not know.knows_place(pid):
			continue
		var kind: String = str(rec.get("kind", ""))
		var kd: Dictionary = GreatProjects.kind_def(gd, kind)
		var prov_id: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
		var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
		var hkind: String = GreatProjects.holder_kind(holder_id)
		var holder_name: String = _gp_holder_name(db, holder_id, hkind)
		var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
		var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
		var sp_key: String = str(sp_info.get("stage_sprite_key", ""))
		var has_art: bool = bool(sp_info.get("has_custom_stage_art", false))
		var far_emblem: bool = GreatProjects.is_complete_active(gd, rec)
		var row := {
			"place_id": pid,
			"continent_id": int(rec.get("continent_id", place.get("continent_id", -1))),
			"province_id": prov_id,
			"place_name": str(place.get("name", pid)),
			"kind": kind,
			"name": str(kd.get("name_en", kind)),
			"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
			"name_han": str(kd.get("name_vi", "")),
			"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
			"stage": int(rec.get("stage", 0)),
			"max_stages": GreatProjects.stage_count(gd, kind),
			"refinement": int(rec.get("refinement", 0)),
			"effective_stage": GreatProjects.effective_stage(rec),
			"standing_state": str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT)),
			"work_phase": str(rec.get("work_phase", GreatProjects.PHASE_IDLE)),
			"work_mode": str(rec.get("work_mode", GreatProjects.MODE_NONE)),
			"seasons_left": int(rec.get("seasons_left", 0)),
			"unpaid_seasons": int(rec.get("unpaid_seasons", 0)),
			"holder_id": holder_id,
			"holder_kind": hkind,
			"holder_name": holder_name,
			"is_patron": is_patron,
			"stage_sprite_key": sp_key,
			"sprite_file": sp_key,
			"has_custom_stage_art": has_art,
			"has_custom_sprite": has_art,
			"far_map_emblem_active": far_emblem,
			"show_far_emblem": far_emblem,
			"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
			"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
			"tile": Array(sp_info.get("tile", [])).duplicate(),
			"size_tiles": float(sp_info.get("size_tiles", 0.0)),
		}
		out.append(row.duplicate(true))
	return out


## Shared canonical Great Project record projection helper (`UX R6`) feeding both
## [method province_great_projects] and [method abode_great_project].record with 100% key parity.
static func _gp_project_record(
		s: GameSession,
		place: Dictionary,
		prov: Dictionary,
		rec: Dictionary,
		for_province_window: bool) -> Dictionary:
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var consts: Dictionary = GreatProjects.constants(gd)

	var pid: String = str(rec.get("place_id", place.get("id", "")))
	var cid: int = int(rec.get("continent_id", place.get("continent_id", -1)))
	var prov_id: String = str(rec.get("province_id", prov.get("id", place.get("province_id", ""))))
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = GreatProjects.kind_def(gd, kind) if kind != "" else {}
	var max_st: int = GreatProjects.stage_count(gd, kind) if kind != "" else 0
	var maint: String = str(kd.get("maintenance", "")) if kind != "" else ""

	var holder_id: String = GreatProjects.gp_holder(db, place, prov, rec)
	var hkind: String = GreatProjects.holder_kind(holder_id)
	var holder_name: String = _gp_holder_name(db, holder_id, hkind)
	var holder_label_key: String = "ui.province.gp.holder_unheld"
	if hkind == "player":
		holder_label_key = "ui.abode.monument.holder_own_ground"
	elif hkind == "sect":
		holder_label_key = "ui.abode.monument.holder_sect_seat"
	var is_own_sect: bool = c != null and hkind == "sect" and c.sect_id == holder_id
	var prov_busy: bool = prov_id != "" and GreatProjects.has_active_work_in_province(db, prov_id, pid)

	var stage: int = int(rec.get("stage", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var eff_stage: int = GreatProjects.effective_stage(rec)
	var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
	var unpaid_s: int = int(rec.get("unpaid_seasons", 0))
	var ruin_s: int = int(consts.get("ruin_seasons", 4))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", GreatProjects.PHASE_IDLE))
	var wm: String = str(rec.get("work_mode", GreatProjects.MODE_NONE))
	var seas_left: int = int(rec.get("seasons_left", 0))
	var work_paused_unpaid: bool = (ss == GreatProjects.STANDING_UNPAID and wp == GreatProjects.PHASE_BUILDING)

	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt) if wp == GreatProjects.PHASE_FUNDING else 0
	var npc_alloc: int = GreatProjects.estimate_npc_allocation(gd, db, rec, holder_id)
	var est_seas_left: int = int(ceil(float(rem_lt) / float(npc_alloc))) if (npc_alloc > 0 and rem_lt > 0) else -1

	var pledges_map: Dictionary = Dictionary(rec.get("pledges_total", {}))
	var pledged_total: int = int(pledges_map.get(c.id, 0)) if c != null else 0
	var pledged_stage: int = int(rec.get("player_pledged_stage", 0))
	var patron_lt_abs: int = int(consts.get("patron_lt_abs", 10000))
	var patron_frac: float = float(consts.get("patron_threshold_frac", 0.25))
	var is_patron: bool = c != null and hkind != "player" and bool(Dictionary(rec.get("patron_ids", {})).get(c.id, false))
	var patron_needed: int = 0
	if hkind == "sect" and not is_patron:
		var need_abs: int = maxi(0, patron_lt_abs - pledged_total)
		if target_cost > 0:
			var stage_thr: int = int(ceil(patron_frac * float(target_cost) - 1e-9))
			var need_stage: int = maxi(0, stage_thr - pledged_stage)
			patron_needed = mini(need_abs, need_stage)
		else:
			patron_needed = need_abs

	var base_min_p: int = int(consts.get("min_pledge", 100))
	var min_pledge: int = mini(rem_lt, base_min_p) if rem_lt > 0 else base_min_p
	var player_lt: int = c.linh_thach if c != null else 0
	var max_pledge: int = mini(rem_lt, player_lt) if rem_lt > 0 else 0
	var player_st: float = GreatProjects.player_standing(db, holder_id, c) if (hkind == "sect" and c != null) else 0.0
	var cp_per_lt: float = float(consts.get("gp_cp_per_lt", 0.5))
	var st_lt_unit: int = int(consts.get("gp_st_lt_unit", 1000))
	var st_cap_season: int = int(consts.get("gp_st_cap_season", 10))
	var st_raw_used: int = 0
	if c != null and hkind == "sect" and c.gp_st_season == s.season_index():
		st_raw_used = int(c.gp_st_raw_used.get(holder_id, 0))

	var look_locked: bool = str(s.pending_blocker().get("kind", "none")) != "none"
	var hostile_or_war: bool = false
	var is_elder_plus: bool = false
	if hkind == "sect" and c != null:
		var sect: Dictionary = db.peek_record("sects", holder_id)
		var hostile_thr: float = float(consts.get("hostile_threshold", -30))
		hostile_or_war = (player_st <= hostile_thr) or GreatProjects.is_player_at_war_with(db, c, sect)
		is_elder_plus = (c.sect_id == holder_id) and (c.sect_rank in ["truong_lao", "tong_chu"] or str(sect.get("leader_id", "")) == c.id)

	var is_owner_player: bool = c != null and hkind == "player" and holder_id == "player:" + c.id
	var at_place: bool = c != null and c.location_id == pid

	var can_pledge: bool = false
	var pledge_refusal: String = ""
	if for_province_window and hkind == "player":
		can_pledge = false
		pledge_refusal = ""
	elif wp == GreatProjects.PHASE_FUNDING and rem_lt > 0:
		if look_locked:
			pledge_refusal = GreatProjects.refusal_loc_key("look_only_lock")
		elif hkind == "player" and not is_owner_player:
			pledge_refusal = GreatProjects.refusal_loc_key("not_owner")
		elif hkind == "player" and not at_place:
			pledge_refusal = GreatProjects.refusal_loc_key("away")
		elif hostile_or_war:
			pledge_refusal = GreatProjects.refusal_loc_key("hostile_or_war")
		elif player_lt < min_pledge:
			pledge_refusal = GreatProjects.refusal_loc_key("insufficient_stones")
		else:
			can_pledge = true

	var free_lvl: int = GreatProjects.free_level_for(gd, db, place, prov, rec)
	var is_pg: bool = (hkind == "player")
	var candidates: Array[Dictionary] = []
	if ss == GreatProjects.STANDING_UNBUILT and wp == GreatProjects.PHASE_IDLE:
		candidates = _gp_candidate_kinds_for(s, place, prov, is_pg, free_lvl)

	var work_auth_ok: bool = false
	var work_auth_refusal: String = ""
	if for_province_window and hkind == "player":
		work_auth_ok = false
		work_auth_refusal = ""
	elif look_locked:
		work_auth_refusal = GreatProjects.refusal_loc_key("look_only_lock")
	elif prov_busy:
		work_auth_refusal = GreatProjects.refusal_loc_key("province_project_busy")
	elif wp != GreatProjects.PHASE_IDLE:
		work_auth_refusal = GreatProjects.refusal_loc_key("project_already_active")
	elif hkind == "player":
		if not is_owner_player:
			work_auth_refusal = GreatProjects.refusal_loc_key("not_owner")
		elif not at_place:
			work_auth_refusal = GreatProjects.refusal_loc_key("away")
		else:
			work_auth_ok = true
	elif hkind == "sect":
		if hostile_or_war:
			work_auth_refusal = GreatProjects.refusal_loc_key("hostile_or_war")
		elif not is_elder_plus:
			work_auth_refusal = GreatProjects.refusal_loc_key("not_authorized")
		else:
			work_auth_ok = true
	else:
		# Unheld site (e.g., wild Sanctuary)
		work_auth_ok = true

	var start_modes: Array[Dictionary] = []
	if wp == GreatProjects.PHASE_IDLE:
		if ss == GreatProjects.STANDING_UNBUILT:
			if not candidates.is_empty():
				var first_c: Dictionary = candidates[0]
				var own_elig_ok: bool = true
				var own_elig_rk: String = ""
				if is_pg and c != null:
					var oe: Dictionary = GreatProjects.check_own_ground_eligibility(gd, db, c, place, s.sheet())
					if not bool(oe.get("ok", false)):
						own_elig_ok = false
						own_elig_rk = GreatProjects.refusal_loc_key("abode_requirements_not_met")
				start_modes.append({
					"work_mode": GreatProjects.MODE_STAGE,
					"target_step": 1,
					"target_cost": int(first_c.get("stage1_cost", 0)),
					"seasons": int(first_c.get("stage1_seasons", 1)),
					"cost_breakdown": Dictionary(first_c.get("cost_breakdown", {})).duplicate(true),
					"ok": work_auth_ok and own_elig_ok,
					"reason_key": work_auth_refusal if not work_auth_ok else own_elig_rk,
				})
		elif ss == GreatProjects.STANDING_DAMAGED and damaged_s >= 1 and kind != "":
			start_modes.append({
				"work_mode": GreatProjects.MODE_REPAIR,
				"target_step": damaged_s,
				"target_cost": GreatProjects.repair_cost(gd, kind, damaged_s, free_lvl),
				"seasons": GreatProjects.repair_seasons(gd, kind, damaged_s),
				"cost_breakdown": GreatProjects.repair_cost_breakdown(gd, kind, damaged_s, free_lvl),
				"ok": work_auth_ok,
				"reason_key": work_auth_refusal,
			})
		elif ss == GreatProjects.STANDING_INTACT and kind != "" and max_st > 0:
			if stage < max_st:
				var next_s: int = stage + 1
				start_modes.append({
					"work_mode": GreatProjects.MODE_STAGE,
					"target_step": next_s,
					"target_cost": GreatProjects.stage_cost(gd, kind, next_s, free_lvl),
					"seasons": GreatProjects.build_seasons(gd, kind, next_s),
					"cost_breakdown": GreatProjects.cost_breakdown(gd, kind, next_s, free_lvl),
					"ok": work_auth_ok,
					"reason_key": work_auth_refusal,
				})
			else:
				var next_r: int = refinement + 1
				var e_next: int = max_st + next_r
				start_modes.append({
					"work_mode": GreatProjects.MODE_REFINEMENT,
					"target_step": next_r,
					"target_cost": GreatProjects.stage_cost(gd, kind, e_next, free_lvl),
					"seasons": GreatProjects.build_seasons(gd, kind, e_next),
					"cost_breakdown": GreatProjects.cost_breakdown(gd, kind, e_next, free_lvl),
					"ok": work_auth_ok,
					"reason_key": work_auth_refusal,
				})

	var can_start_work: bool = false
	var start_work_refusal: String = work_auth_refusal
	if for_province_window and hkind == "player":
		can_start_work = false
		start_work_refusal = ""
	elif not start_modes.is_empty():
		can_start_work = bool((start_modes[0] as Dictionary).get("ok", false))
		start_work_refusal = "" if can_start_work else str((start_modes[0] as Dictionary).get("reason_key", work_auth_refusal))

	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	var up_season: int = 0
	var up_cash: int = 0
	var up_kind: int = 0
	if kind != "" and stage >= 1 and GreatProjects.is_upkept(gd, kind):
		if is_pg:
			up_season = GreatProjects.upkeep_player_ground(gd, kind, stage, refinement, tho_purity)
			up_cash = up_season
			up_kind = 0
		else:
			up_season = GreatProjects.upkeep_season(gd, kind, stage, refinement)
			var spl: Dictionary = GreatProjects.split_cash_kind(up_season, 0.5)
			up_cash = int(spl.get("cash", 0))
			up_kind = int(spl.get("kind", 0))

	var perk_unlocked: bool = GreatProjects.is_perk_active(gd, rec)
	var perk_status: String = "locked"
	if perk_unlocked:
		perk_status = "active"
	elif ss == GreatProjects.STANDING_UNPAID and max_st > 0 and stage >= max_st:
		perk_status = "paused_unpaid"
	elif ss == GreatProjects.STANDING_DAMAGED and max_st > 0 and stage >= max_st:
		perk_status = "paused_damaged"

	var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
	var sp_key: String = str(sp_info.get("stage_sprite_key", ""))
	var has_art: bool = bool(sp_info.get("has_custom_stage_art", false))
	var far_emblem: bool = GreatProjects.is_complete_active(gd, rec)

	var dto := {
		"place_id": pid,
		"continent_id": cid,
		"place_name": str(place.get("name", pid)),
		"place_name_key": ("place.%d" % cid) if cid >= 0 else "",
		"province_id": prov_id,
		"kind": kind,
		"name": str(kd.get("name_en", kind)) if kind != "" else "",
		"name_key": ("gp.kind.%s.name" % kind) if kind != "" else "",
		"name_han": str(kd.get("name_vi", "")) if kind != "" else "",
		"name_han_key": ("gp.kind.%s.name_han" % kind) if kind != "" else "",
		"maintenance": maint,
		"candidate_kinds": candidates,
		"holder_id": holder_id,
		"holder_kind": hkind,
		"holder_name": holder_name,
		"holder_label_key": holder_label_key,
		"is_own_sect_holder": is_own_sect,
		"province_project_busy": prov_busy,
		"stage": stage,
		"max_stages": max_st,
		"refinement": refinement,
		"effective_stage": eff_stage,
		"standing_state": ss,
		"unpaid_seasons": unpaid_s,
		"ruin_seasons": ruin_s,
		"damaged_stage": damaged_s,
		"work_phase": wp,
		"work_mode": wm,
		"seasons_left": seas_left,
		"work_paused_unpaid": work_paused_unpaid,
		"target_cost": target_cost,
		"pool_lt": pool_lt,
		"rem_lt": rem_lt,
		"npc_alloc": npc_alloc,
		"est_seasons_left": est_seas_left,
		"player_pledged_total": pledged_total,
		"player_pledged_stage": pledged_stage,
		"is_patron": is_patron,
		"patron_needed_lt": patron_needed,
		"patron_lt_abs": patron_lt_abs,
		"patron_threshold_frac": patron_frac,
		"min_pledge": min_pledge,
		"max_pledge": max_pledge,
		"player_linh_thach": player_lt,
		"player_st": player_st,
		"gp_cp_per_lt": cp_per_lt,
		"gp_st_lt_unit": st_lt_unit,
		"gp_st_cap_season": st_cap_season,
		"gp_st_raw_used": st_raw_used,
		"look_only_locked": look_locked,
		"can_pledge": can_pledge,
		"pledge_refusal_reason": pledge_refusal,
		"can_start_work": can_start_work,
		"start_work_modes": start_modes,
		"next_work": start_modes[0] if not start_modes.is_empty() else null,
		"start_work_refusal_reason": start_work_refusal,
		"lever_breakdowns": GreatProjects.lever_breakdowns_for(gd, db, place, rec),
		"perk_unlocked": perk_unlocked,
		"perk_status": perk_status,
		"perk_name": ("gp.kind.%s.perk_name" % kind) if kind != "" else "",
		"perk_desc": ("gp.kind.%s.perk_desc" % kind) if kind != "" else "",
		"perk_access_class": "passive" if str(kd.get("access_class", "passive")) == "passive" else "active",
		"perk_breakdown": GreatProjects.perk_breakdown_for(gd, kind, rec, not perk_unlocked),
		"upkeep_season": up_season,
		"upkeep_cash": up_cash,
		"upkeep_kind": up_kind,
		"upkeep_breakdown": GreatProjects.upkeep_breakdown(gd, kind, stage, refinement, is_pg, tho_purity),
		"setback_breakdown": GreatProjects.setback_breakdown_for(gd, db, prov_id),
		"stage_sprite_key": sp_key,
		"has_custom_stage_art": has_art,
		"far_map_emblem_active": far_emblem,
		"tile": Array(sp_info.get("tile", [])).duplicate(),
		"size_tiles": float(sp_info.get("size_tiles", 0.0)),
	}
	return dto.duplicate(true)


static func _gp_candidate_kinds_for(
		s: GameSession,
		place: Dictionary,
		prov: Dictionary,
		is_player_ground: bool,
		free_lvl: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s == null or s.gd == null or s.db == null or place.is_empty():
		return out
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var tho_purity: float = c.linh_can.purity("tho") if (c != null and c.linh_can != null) else 0.0
	var opts: Dictionary = {"phase2_own_ground": true} if is_player_ground else {}
	var elig: Array[String] = GreatProjects.eligible_kinds(gd, db, place, prov, opts)
	for k in elig:
		var kd: Dictionary = GreatProjects.kind_def(gd, k)
		var up1: int = 0
		if GreatProjects.is_upkept(gd, k):
			up1 = GreatProjects.upkeep_player_ground(gd, k, 1, 0, tho_purity) if is_player_ground else GreatProjects.upkeep_season(gd, k, 1, 0)
		out.append({
			"kind": k,
			"name_key": "gp.kind.%s.name" % k,
			"name_han": str(kd.get("name_vi", "")),
			"name_han_key": "gp.kind.%s.name_han" % k,
			"max_stages": GreatProjects.stage_count(gd, k),
			"maintenance": str(kd.get("maintenance", "permanent")),
			"stage1_cost": GreatProjects.stage_cost(gd, k, 1, free_lvl),
			"stage1_seasons": GreatProjects.build_seasons(gd, k, 1),
			"cost_breakdown": GreatProjects.cost_breakdown(gd, k, 1, free_lvl),
			"stage1_upkeep": up1,
			"upkeep_breakdown": GreatProjects.upkeep_breakdown(gd, k, 1, 0, is_player_ground, tho_purity),
			"lever_summary_key": "gp.kind.%s.lever_summary" % k,
			"perk_name": "gp.kind.%s.perk_name" % k,
			"perk_desc": "gp.kind.%s.perk_desc" % k,
			"perk_breakdown": GreatProjects.perk_breakdown_for(gd, k, {}, true),
		})
	return out


static func _gp_tu_linh_upkeep_cut(s: GameSession, home_id: String) -> Variant:
	if s == null or s.gd == null or s.db == null or s.player == null or home_id == "":
		return null
	var rec: Dictionary = GreatProjects.place_record(s.db, home_id)
	if rec.is_empty() or str(rec.get("kind", "")) != "tu_linh_dai_tran" or not GreatProjects.is_perk_active(s.gd, rec):
		return null
	var acc: Dictionary = great_project_access(s, home_id)
	var mult_res: Dictionary = GreatProjects.layer1_array_upkeep_mult(s.gd, s.db, s.player, home_id)
	var r_eff: int = GreatProjects.effective_refinement(s.gd, rec)
	var pk: Dictionary = Dictionary(GreatProjects.kind_def(s.gd, "tu_linh_dai_tran").get("perk", {}))
	var preview_mult: float = GreatProjects.h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20)))
	var active: bool = bool(mult_res.get("active", false))
	var bd_v: Variant = mult_res.get("breakdown", null)
	var bd_dict: Dictionary
	if bd_v is Breakdown:
		bd_dict = (bd_v as Breakdown).to_dict()
	else:
		var prev_bd := Breakdown.new("Tụ Linh Trận Yearly Upkeep")
		prev_bd.base("Base upkeep multiplier", 1.0)
		prev_bd.mul("Qi Spiral Convergence", preview_mult)
		bd_dict = prev_bd.to_dict()

	var tier: String = str(acc.get("access_tier", "refused"))
	var access_kind: String = "refused"
	match tier:
		"own_ground":
			access_kind = "own_ground"
		"member":
			access_kind = "member"
		"patron":
			access_kind = "patron"
		"honored", "unheld":
			access_kind = "honored"
		"outsider":
			access_kind = "outsider_pass"
		_:
			access_kind = "refused"

	var cut := {
		"active": active,
		"multiplier": float(mult_res.get("mult", 1.0)) if active else preview_mult,
		"refinement": r_eff,
		"access_kind": access_kind,
		"access_status": str(acc.get("access_status", "")),
		"access_fee": int(acc.get("access_fee", 0)),
		"toggle_eligible": bool(acc.get("can_toggle", false)) or bool(acc.get("pass_enabled", false)),
		"toggle_enabled": bool(acc.get("pass_enabled", false)),
		"auto_paused": bool(acc.get("auto_paused", false)),
		"auto_paused_reason_key": str(acc.get("auto_pause_reason", "")),
		"breakdown": bd_dict,
		"breakdown_steps": Array(bd_dict.get("steps", [])).duplicate(true),
	}
	return cut.duplicate(true)


static func _gp_holder_name(db: WorldDB, holder_id: String, hkind: String) -> String:
	if db == null or holder_id == "" or hkind == "unheld":
		return ""
	if hkind == "player":
		var pid: String = holder_id.substr(7) if holder_id.begins_with("player:") else holder_id
		return str(db.peek_record("people", pid).get("name", pid))
	return str(db.peek_record("sects", holder_id).get("name", holder_id))


## Drains queued off-thread [WorldDB] cache evictions on the main thread via [GameSession]
## so `src/ui/` never imports [WorldDB] directly (ADR-0006, ADR-0012).
static func flush_pending_cache_evictions() -> void:
	GameSession.flush_pending_cache_evictions()
