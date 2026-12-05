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
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _QueryEconomy := preload("res://src/gameplay/session/query_economy.gd")
const _QueryRefining := preload("res://src/gameplay/session/query_refining.gd")
const _QueryCompanions := preload("res://src/gameplay/session/query_companions.gd")
const _QueryTalismans := preload("res://src/gameplay/session/query_talismans.gd")
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")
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
		var m_rec: Dictionary = s.db.peek_record("people", m_tid) if s.db != null and m_tid != "" else {}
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
	return _QueryMarket.market_lines(s, place_id)


## The market's goods at [param place_id] as structured item rows with PoE2-style [ItemCard] data.
## Strictly read-only (zero RNG draws, never calls ensure_stock / restock_raw); returns deep copies.
static func market_items(s: GameSession, place_id: String) -> Array:
	return _QueryMarket.market_items(s, place_id)


## Composite pure-peek read-only market & *Vạn Bảo Lâu* Pavilion view for [param place_id]
## (defaults to `s.player.location_id` when empty; ADR-0006, ADR-0013, market.md UI Requirements & AC-MK-14).
## Builds `s.sheet()` ONCE per call, performs zero DB/RNG mutations (leaves `s.to_dict()` and `s.rng.state`
## bit-identical), and returns complete deep copies (`duplicate(true)`) including `Breakdown.to_dict()` payloads.
static func market_view(s: GameSession, place_id: String = "") -> Dictionary:
	return _QueryMarket.market_view(s, place_id)


## Pure-peek read-only view of one Periodic Auction [param auction_id] (ADR-0006, market.md Rule 10 Ch. 2C).
## Leaves `WorldDB` and `rng` completely untouched; returns a complete deep copy.
static func auction_view(s: GameSession, auction_id: String) -> Dictionary:
	return _QueryMarket.auction_view(s, auction_id)


## Pure-peek read-only view of the player's non-decaying Place Claim Box at [param place_id]
## (`"claim:<place_id>:<player_id>"`; ADR-0006, market.md Rule 10 Ch. 2C, AC-MK-13e).
static func claim_box(s: GameSession, place_id: String = "") -> Dictionary:
	return _QueryMarket.claim_box(s, place_id)


## Pure-peek read-only Tier-2 Direct NPC Barter view for [param npc_id] (ADR-0006, market.md
## Rule 10 Ch. 2B, AC-MK-13b). Lists the NPC's unequipped Tier-2 surplus (strictly omitting
## equipped gear per `#30` Rule 9) and the player's Tier-2 inventory with outbound/provenance metadata.
## Leaves `s.to_dict()` and `s.rng` bit-identical; returns a complete deep copy (`duplicate(true)`).
static func barter_view(s: GameSession, npc_id: String) -> Dictionary:
	return _QueryMarket.barter_view(s, npc_id)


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
	return _QueryMarket.appraise_barter(s, npc_id, player_ids, npc_ids)


static func _equipped_named_ids(db: WorldDB, placed: Dictionary) -> Array:
	return _QCommon.equipped_named_ids(db, placed)


## A derived number with its Breakdown: [param what] is "rate" (cultivation per season here) or "lifespan".
## Returns {label, total, steps, lines} (plus structured `sealing_exhaustion` metadata when active),
## memoized inside [member GameSession._read_cache] keyed by `state_revision`; {} for an unknown name.
static func breakdown(s: GameSession, what: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_key: String = "breakdown:%s" % what
	var cached_v: Variant = s.cache_get(cache_key)
	if cached_v is Dictionary and int((cached_v as Dictionary).get("_rev", -1)) == s.state_revision:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)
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
	var out: Dictionary = b.to_dict()
	var steps_out: Array = Array(out.get("steps", []))
	var lines_out: Array = Array(b.lines())
	if what == "rate" and c.sealing_exhaustion_seasons > 0:
		var pb_cfg: Dictionary = s.gd.file(Talismans.CONFIG_FILE).get("phu_bao", {})
		var pen: int = int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30))
		steps_out.append({
			"step_kind": "sealing_exhaustion",
			"label": "sealing_exhaustion",
			"op": "note",
			"pct": pen,
			"seasons_left": c.sealing_exhaustion_seasons,
			"value": float(pen),
			"after": b.total,
		})
		out["sealing_exhaustion"] = {"pct": pen, "seasons_left": c.sealing_exhaustion_seasons}
		lines_out.append("%d%% Sealing Exhaustion (%d seasons left)" % [pen, c.sealing_exhaustion_seasons])
	out["steps"] = steps_out
	out["lines"] = lines_out
	s.cache_put(cache_key, {"_rev": s.state_revision, "data": out.duplicate(true)})
	return out


## The top bar's resource boxes beside StateSnapshot (design/ux/hud.md elements 8, 33-35): {rate_pct (progress per
## season if the player cultivates at the current place, as a % of the level's requirement), power (the shown power
## number, -1 when ratings are off), power_text, provisional (a world-generation rating), stale (build changed since last
## panel), in_sect, contribution (0 outside a sect), renown (-1: not tracked by the game yet), held (at the bottleneck or
## a realm cap: progress does not move)}. Reads only: an unrated player gets no rating record.
static func resources(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var c: Character = s.player
	var req: float = CultivationRules.level_requirement(c, s.gd)
	var rate: Dictionary = breakdown(s, "rate")
	var power_val: int = -1
	var power_text: String = ""
	var is_prov: bool = false
	var is_stale: bool = false
	if s.ratings != null and s.ratings_on():
		var pw: Dictionary = s.player_power()
		power_val = int(pw.get("value", -1))
		power_text = str(pw.get("text", ""))
		is_prov = bool(pw.get("provisional", false))
		is_stale = bool(pw.get("stale", false))
	var in_sect: bool = c.sect_id != ""
	var contrib: int = s.sect_members.contribution(c.sect_id, c.id) if (in_sect and s.sect_members != null) else 0
	return {
		"rate_pct": (100.0 * float(rate.get("total", 0.0)) / req) if req > 0.0 else 0.0,
		"power": power_val,
		"power_text": power_text,
		"provisional": is_prov,
		"stale": is_stale,
		"in_sect": in_sect,
		"contribution": contrib,
		"renown": -1,
		"held": CultivationRules.at_bottleneck(c, s.gd) or CultivationRules.is_capped(c, s.gd),
	}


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
	return _QueryEconomy.regions(s)


## The provinces' records (assets/data/world_provinces.json, branch provinces-v2: land, places, lore and the start
## record; design/ux/province-panel.md). Returns deep copies enriched with live stats and named main trade good
## metadata when live province records exist (or bake fallback icons otherwise).
static func provinces(s: GameSession) -> Array:
	return _QueryEconomy.provinces(s)


## The province window's view (design/ux/province-panel.md) for province [param province_id]: a copy of its record
## plus region_id, market_id, region_name, holder_name (the region's great sect), lord_name (a minor sect seated
## in the province, Provinces rule 2), place_ids ({continent id: session place id} for the places the player knows,
## the links), art_order (continent ids, seat first, to look for a painting), and rich named trade-good breakdowns
## (main_good_item, main_good_item_name, main_good_icon, production_goods, own_goods, goods_by_class,
## secondary_good_items). {} for an unknown id. A copy.
static func province(s: GameSession, province_id: int) -> Dictionary:
	return _QueryEconomy.province(s, province_id)


## Pure read-only snapshot of the Trade Goods & World Economy ledger (ADR-0006 deep copy, zero mutations,
## safe on null or uninitialized sessions). Returns summary KPIs, all 36 catalogued raw trade goods with
## global output/stock/pricing/top provinces/market prices/crafting uses, all active regional markets with
## specialties/top goods/class prices/trade links, and raw class aggregates (herb1..3, ore1..2, beast1..2,
## special1..2).
static func economy_view(s: GameSession) -> Dictionary:
	return _QueryEconomy.economy_view(s)


## Provinces Stage 8: what the player could fund in province [param province_id] for their sect now (its candidates
## there: kind, name, level, cost, repair, the player's purse against it). [] with no sect or nothing to order. A copy.
static func province_orders(s: GameSession, province_id: int) -> Array:
	return _QueryEconomy.province_orders(s, province_id)


static func _as_dict(v: Variant) -> Dictionary:
	return _QCommon.as_dict(v)


static func _abode_price(gd: GameData, id: String, level: int, g: int) -> Dictionary:
	return _QCommon.abode_price(gd, id, level, g)


## Authored look, lore, and history for [param place_id] (`world_place_lore.json`), or `{}` if absent.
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
	var p: Dictionary = s.db.peek_record("people", person_id)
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
		var prec: Dictionary = s.db.peek_record("people", partner)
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
	return _QCommon.season_focus_yield(s)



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
	var npc: Dictionary = s.db.peek_record("people", person_id)
	if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
		return empty_out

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
		"npc_stones": maxi(0, int(floorf(s.db.peek_purse(person_id)))),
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
		var p: Dictionary = s.db.peek_record("people", str(sid))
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
		var rec0: Dictionary = s.db.peek_record("people", person_id)
		if rec0.is_empty():   # a history entry about someone no longer in the world: the window says so
			return {"gone": true, "id": person_id, "is_player": false}
		if s.builds == null:
			return {}
		c = Character.from_dict(rec0.duplicate(true))
		sh = s.builds.sheet_of(c)
	var gd: GameData = s.gd
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)
	var bd := func(b: Breakdown) -> Dictionary:
		var d: Dictionary = b.to_dict()
		d["lines"] = Array(b.lines())
		return d
	var life: Breakdown = CultivationRules.lifespan(c, gd, sh)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	var pw: Dictionary = {} if is_me else s.power_of_person(c.id)
	var res: Dictionary = resources(s) if is_me else {
		"power": int(pw.get("value", -1)),
		"power_text": str(pw.get("text", "")),
		"provisional": bool(pw.get("provisional", false)),
		"stale": bool(pw.get("stale", false)),
		"held": false,
	}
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
		"portrait": portrait_of(s, c.to_dict().merged({"cast_key": str(s.db.peek_record("people", c.id).get("cast_key", ""))}, true)),
		"gender": c.gender, "traits": traits_view(gd, c.npc_traits, icon_cache),
		"sect": str(sect.get("name", "")), "rank": s.sect_members.rank_name(c.sect_rank) if s.sect_members != null and c.sect_rank != "" else "",
		"age": c.age, "lifespan": life.total, "power": int(res.get("power", -1)), "power_text": str(res.get("power_text", "")), "provisional": bool(res.get("provisional", false)), "stale": bool(res.get("stale", false)),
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
		var p: Dictionary = db.peek_record("people", id)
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
		row["favour"] = str(db.peek_record("people", str(rec.get("favour", ""))).get("name", "")) if str(rec.get("favour", "")) != "" else ""
		if row.favour != "":
			# rule 15c's favour block; the call-in's state (awaiting, presented, accepted) is not stored in the record yet
			var sib: Dictionary = db.peek_record("people", other)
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
		next_evict = {"partner_id": o0, "partner": str(db.peek_record("people", o0).get("name", o0)),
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
	var gd: GameData = s.gd
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_realm: int = r_cnt - 1
	var top_realms: Array = RatingService.top_realms(gd)
	var which_s: String = str(which)
	var is_top: bool = which_s == "top"
	var target_realm: int = -1 if is_top else clampi(int(which), 0, max_realm)
	var db: WorldDB = s.db
	var b: Dictionary = s.last_rating_batch
	var ratings_svc: RatingService = s.ratings
	var cache_slot: String = "rankings:" + which_s
	var cache_key: Array = [
		s.state_revision,
		ratings_svc.table_version if ratings_svc != null else 0,
		which_s,
		s.season_index(),
		c.realm_index,
		c.level,
		c.stage,
		db.count(RatingService.TABLE),
		int(b.get("panels", 0)),
		int(b.get("pair_fights", 0)),
	]
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var realms: Array = top_realms.duplicate() if is_top else [target_realm]
	var title: String = "Vấn Đỉnh Bảng" if is_top else str(gd.realm(target_realm).get("name", ""))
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
	realm_names.resize(r_cnt)
	realm_lifespans.resize(r_cnt)
	for ri_i in r_cnt:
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
			if not top_realms.has(ri):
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
		var ri_c: int = clampi(ri, 0, max_realm)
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
				"realm": ri, "age": int(age_v),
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
			var in_r: bool = top_realms.has(pr) if is_top else (pr == target_realm)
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
			var in_r: bool = top_realms.has(pr) if is_top else (pr == target_realm)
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
static func sect(s: GameSession, sect_id: String = "", notables_limit: int = 4) -> Dictionary:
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
		var head: Dictionary = db.peek_record("people", str(rec.get("leader_id", "")))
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
			"seat_art": int(seat.get("continent_id", -1)), "notables": _sect_notables(s, rec, notables_limit),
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
		var p: Dictionary = db.peek_record("people", str(pid))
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
## The Đạo Đồ view (design/ux/dao-do-screen.md): open nodes, points, starts (for a choice before any non-start node
## opens), Chaos Gate status, frontier, points hint, side trees, and Cluster Mastery summary.
static func dao_do(s: GameSession, loc: Variant = null) -> Dictionary:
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
		var gname: String = _mastery_l10n_text(s, "group:" + gid, "name", {"name": str(gdef.get("name", gid))}, loc)
		var chosen_mid: String = str(norm_masteries.get(str(mcid), ""))
		var chosen_name: String = ""
		if chosen_mid != "":
			var opt_def: Dictionary = DaoDoMastery.option(s.gd, chosen_mid)
			chosen_name = _mastery_l10n_text(s, chosen_mid, "name", opt_def if not opt_def.is_empty() else {"name": chosen_mid}, loc)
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


## Resolves a localized string for a `dao_do_masteries` entry strictly through an injected [Loc]-compatible
## object (`resolve_data`), falling back to [param base_rec] (zero `FileAccess` l10n reads and zero
## session-language fallback; ADR-0006, ADR-0010, ADR-0012).
static func _mastery_l10n_text(
	_s: GameSession,
	record_id: String,
	field: String,
	base_rec: Dictionary,
	loc: Variant = null
) -> String:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		var resolved: String = str((loc as Object).call(&"resolve_data", DaoDoMastery.DATA_FILE, record_id, field, base_rec, "en"))
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			return resolved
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
	var p: Dictionary = s.db.peek_record("people", person_id)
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
	var icon_cache: Dictionary = _icon_cache(s)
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
						var aicon: String = art_icon(aid, icon_cache)
						if aicon != "":
							einfo["art_icon"] = aicon
						else:
							einfo.erase("art_icon")
						effect_info[eid] = einfo
		var dnames: Dictionary = {}
		for x in arts:
			dnames[str(x.id)] = {"name": str(x.name), "icon": art_icon(str(x.id), icon_cache)}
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
			"portrait": portrait_of(s, {"id": c.id, "cast_key": str(s.db.peek_record("people", c.id).get("cast_key", "")), "gender": c.gender,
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

static func _icon_cache(s: GameSession) -> Dictionary:
	return _QCommon.icon_cache(s)


static func _res_exists(path: String, icon_cache: Dictionary, check_file: bool = false) -> bool:
	return _QCommon.res_exists(path, icon_cache, check_file)


## The painted icon of combat art [param art_id] (assets/icons/arts/art_<slug>.png), or "" when none is installed.
static func art_icon(art_id: String, icon_cache: Dictionary = {}) -> String:
	return _QCommon.art_icon(art_id, icon_cache)


## The Effect a fight record id belongs to (combat_effects.json): a record id is "eff:<Effect name>" with an optional
## suffix (" phase 2", " (closes)", " closes"), so the longest Effect name it starts with is its Effect. Returns {name,
## rule} plus art_id and art_icon (when non-empty) for inline art effects; an unknown id comes back as its own name
## with no rule.
static func effect_of(gd: GameData, record_id: String) -> Dictionary:
	return _QCommon.effect_of(gd, record_id)


## A sect's notable members for its window (the round-3 mock-up): the head, then the elders and the highest ranks after,
## up to [param notables_limit] (default 4), each with rank, realm and portrait fields.
static func _sect_notables(s: GameSession, rec: Dictionary, notables_limit: int = 4) -> Array:
	var n: int = notables_limit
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
		var p: Dictionary = db.peek_record("people", str(pid))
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
	return _QCommon.tech_icon(d, icon_cache)


## The painted icon of item record [param it] (tools/asset-pipeline/icons/gen_item_icons.py): res:// path of
## assets/icons/items/<kind>_<template>.png (an artifact by its base, or a named legendary one by its own
## named_<id>.png; a công pháp manual by its first element), or "" when the template has none yet.
static func item_icon(it: Dictionary, icon_cache: Dictionary = {}) -> String:
	return _QCommon.item_icon(it, icon_cache)


## Resolves the painted portrait path for a Spirit Beast record [param rec]: returns an explicit
## [code]portrait_path[/code] when set and present, else the authored cast portrait
## [code]res://assets/portraits/cast/<cast_key>.webp[/code] (from [code]cast_key[/code] or
## [code]key[/code]). Returns [code]""[/code] for unpainted/wild beasts so callers preserve
## [PlaceholderArt] stripes.
static func beast_portrait_path(rec: Dictionary, icon_cache: Dictionary = {}) -> String:
	return _QCommon.beast_portrait_path(rec, icon_cache)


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
		"look": look, "dress": dress, "tier": "high" if ri >= 2 else "low", "alive": bool(p.get("alive", true)),
		"realm": ri, "age": int(p.get("age", 16))}


static func _shown(s: GameSession, p: Dictionary) -> bool:
	return _QCommon.shown(s, p)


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
		var prec: Dictionary = s.db.peek_record("people", str(hc.get("id", ""))) if s.db != null else {}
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

## Pure-peek Refining Window workbench snapshot (design/ux/refining-window.md Section 8, ADR-0006).
## Memoized ephemerally in [member GameSession._read_cache] by [member GameSession.state_revision] and returned
## as a deep copy ([method Dictionary.duplicate](true)). Never mutates WorldDB, Character, or RNG.
static func refining_view(s: GameSession) -> Dictionary:
	return _QueryRefining.refining_view(s)


## Pure-peek live Refining preview for any RefiningWindow configuration [param cfg]
## (design/ux/refining-window.md Section 8, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_preview(s: GameSession, cfg: Dictionary) -> Dictionary:
	return _QueryRefining.refining_preview(s, cfg)


## Pure-peek two-stage minimal-overshoot knapsack auto-fill helper for RefiningWindow
## (design/ux/refining-window.md Section 9, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_autofill(s: GameSession, cfg: Dictionary) -> Dictionary:
	return _QueryRefining.refining_autofill(s, cfg)


# --- Spirit Beasts & Spirit Insects (#19, ADR-0006 Pure-Peek Facade; beasts-window.md §8) ---

## Pure-peek Beasts & Spirit Insects window snapshot (design/ux/beasts-window.md §8, ADR-0006, AC-BW-01/04/10).
## Memoized ephemerally in [member GameSession._read_cache] keyed by [member GameSession.state_revision]
## and returned as a fresh deep copy ([method Dictionary.duplicate](true)). Pre-computes all 7 structured
## `Breakdown.to_dict()` payloads once per refresh so hover frames perform 0 `StatSheet`/`Breakdown` rebuilds.
## When [param subject_id] is non-empty and refers to a dead or S11-compacted beast, resolves safely to
## `{dead: true, id, name, codex_key}` without null dereference (beasts-window.md Open Question 4).
static func beasts(s: GameSession, subject_id: String = "") -> Dictionary:
	return _QueryCompanions.beasts(s, subject_id)


## Pure-peek resolution for a single beast ID (living owned or dead/S11-compacted; beasts-window.md Open Question 4).
## Returns `{dead: false, ...}` for a living owned beast or `{dead: true, id, name, codex_key}` for a dead/compacted ID.
static func beast_subject(s: GameSession, beast_id: String) -> Dictionary:
	return _QueryCompanions.beast_subject(s, beast_id)


## Pure-peek material picker pool for Beast Advancement (`target_kind == "beast"`) or
## Devouring Evolution (`target_kind == "colony"`), memoized ephemerally in
## [member GameSession._read_cache] keyed by [member GameSession.state_revision] (beasts-window.md §8, AC-BW-04/08).
## Returns a deep copy (`duplicate(true)`), leaves `to_dict()` and `rng` byte-identical,
## computes exact `herb_credit`, `preview_success_count`/`preview_fail_count`, `p_sovereign`,
## and per-item `eligible` / `ineligible_reason`.
static func companion_materials(s: GameSession, target_kind: String, target_id: String) -> Dictionary:
	return _QueryCompanions.companion_materials(s, target_kind, target_id)


static func _beasts_mount_view(gd: GameData, db: WorldDB, c: Character) -> Dictionary:
	return _QueryCompanions.beasts_mount_view(gd, db, c)


# ─────────────────────────────────────────────────────────────────────────────
# Talismans (Phù Lục / Phù Đạo) — Story m1-tl-007 pure-peek GameQuery reads
# ─────────────────────────────────────────────────────────────────────────────

## Pure-peek Talisman Workshop root snapshot (`design/ux/talisman-screen.md §2–§6`, AC-1).
## Deep-copied via `duplicate(true)`, memoized only in non-serialized `GameSession._read_cache`,
## leaves `to_dict()` and `rng.state` byte-identical.
static func talismans(s: GameSession) -> Dictionary:
	return _QueryTalismans.talismans(s)


## Pure-peek live preview for drawing a normal talisman slip batch (`design/ux/talisman-screen.md §2–§3`, AC-1).
## Returns deep-copied Breakdown dicts (`to_dict()`), smart-default vs manual inputs, surplus/Origin/R4/focus
## warnings, XP gains, and purse `before -> after`. Zero WorldDB/Character/RNG mutation.
static func talisman_preview(s: GameSession, req: Dictionary) -> Dictionary:
	return _QueryTalismans.talisman_preview(s, req)


## Pure-peek preview for Tab 3 Phù Bảo sealing & Z7 `Confirm Seal` modal (`design/ux/talisman-screen.md §4–§5`, AC-1).
## Evaluates all 3 unlock gates, partitions known arts via `Talismans.is_sealable_art()`, computes `c_pb`, `M_pb`,
## `sealed_l4_pts`, `gap = 0..2` risk rows, lifespan `before -> after`, and all 7 stop triggers.
static func phu_bao_seal_preview(s: GameSession, req: Dictionary = {}) -> Dictionary:
	return _QueryTalismans.phu_bao_seal_preview(s, req)


## Pure-peek active Phù Bảo sealing job snapshot (`null` when idle, or enriched 8-field Dict).
## Deep-copied; leaves `to_dict()` and `rng.state` byte-identical.
static func sealing_job(s: GameSession) -> Variant:
	return _QueryTalismans.sealing_job(s)


## Pure-peek table of the 8 R2–R4 prerequisite crafting materials with live owned quantities
## and biome/market sourcing hints (`design/ux/talisman-screen.md §3.3`, AC-1).
static func talisman_material_hints(s: GameSession) -> Array:
	return _QueryTalismans.talisman_material_hints(s)


## Pure-peek snapshot of the player's combat talisman pouch, Phù Bảo slot, held fight-prep and
## utility slips, and active transient toggles (`design/ux/talisman-screen.md §3.6`, AC-1).
static func talisman_pouch(s: GameSession) -> Dictionary:
	return _QueryTalismans.talisman_pouch(s, Callable(GameQuery, "prep_choices"))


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
	return _QueryGreatProjects.province_great_projects(s, province_id)


## Pure-peek Formula F5 active Signature Landmark Perk access evaluation at [param place_id]
## (`province-panel.md`, `UX R6`). Covers all 7 F5 access statuses, cadence, structured
## `fee_breakdown` & `perk_breakdown` (`Breakdown.to_dict()`), pass toggle state, and auto-pause
## detection. Deep-copied, zero `WorldDB` or `rng` writes.
static func great_project_access(s: GameSession, place_id: String) -> Dictionary:
	return _QueryGreatProjects.great_project_access(s, place_id)


## Pure-peek Phase-2 Own-Ground Monument view for `AbodeScreen` (`abode-screen.md`, `UX R6`).
## Shares `_gp_project_record()` identically with [method province_great_projects] so `record`
## matches the canonical 33+-key DTO 1-to-1 while enabling own-ground controls when at home.
## Deep-copied, zero `WorldDB` or `rng` writes.
static func abode_great_project(s: GameSession) -> Dictionary:
	return _QueryGreatProjects.abode_great_project(s)


## Pure-peek sparse continent-wide Great Project overlay list for `MapView` / `MapScreen` / `PlacesPanel`
## (`hud.md` Elements `36–37`, `UX R3`, `ADR-0006`, `ADR-0014`). Iterates strictly over `db.table("great_projects")`
## (never scanning all 1,494 places) and filters by `MapKnowledge.knows_place`. Deep-copied, zero writes.
static func map_great_projects(s: GameSession) -> Array[Dictionary]:
	return _QueryGreatProjects.map_great_projects(s)


static func _gp_tu_linh_upkeep_cut(s: GameSession, home_id: String) -> Variant:
	return _QueryGreatProjects.gp_tu_linh_upkeep_cut(s, home_id)


## Drains queued off-thread [WorldDB] cache evictions on the main thread via [GameSession]
## so `src/ui/` never imports [WorldDB] directly (ADR-0006, ADR-0012).
static func flush_pending_cache_evictions() -> void:
	GameSession.flush_pending_cache_evictions()
