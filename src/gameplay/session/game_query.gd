class_name GameQuery
extends RefCounted

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _EventEngine := preload("res://src/gameplay/events/event_engine.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _QueryEconomy := preload("res://src/gameplay/session/query_economy.gd")
const _QueryRefining := preload("res://src/gameplay/session/query_refining.gd")
const _QueryCompanions := preload("res://src/gameplay/session/query_companions.gd")
const _QueryTalismans := preload("res://src/gameplay/session/query_talismans.gd")
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")
const _QueryChronicle := preload("res://src/gameplay/session/query_chronicle.gd")
const _QueryGrandSim := preload("res://src/gameplay/session/query_grand_sim.gd")
const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")
const _AdvisorFocus := preload("res://src/gameplay/session/advisor_focus.gd")
const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")
const _NpcTravelCostMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _NpcTravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
## The read-only queries a shipped frontend uses beside GameSession's read methods, StateSnapshot and Advisor
## (ADR-0006 decision 3). Static functions that take the session and return deep copies built for the purpose, never a
## World DB record or a live service object, and never change the world (tests/unit/session/session_reads_test.gd).
## A frontend calls them only while no session job runs (decision 6). They grow screen by screen.
## Holds zero `static var` mutable caches (ADR-0006, AC-GL-30); ephemeral memoization lives strictly in
## bounded non-serialized [member GameSession._read_cache].


static func _is_observer_mode(s: GameSession) -> bool:
	if s == null:
		return false
	if s.player == null:
		return true
	if s.has_method(&"is_observer_mode"):
		return bool(s.call(&"is_observer_mode"))
	return false


static func _is_sandbox_mode(s: GameSession) -> bool:
	if s == null:
		return false
	if s.has_method(&"is_sandbox_mode"):
		return bool(s.call(&"is_sandbox_mode"))
	return false


static func _fmt_mod_line(gd: GameData, stat: String, val: float, scope: Array, sep: String = ",") -> String:
	var line: String = gd.format_mod(stat, val)
	if not scope.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for sc in scope:
			parts.append(str(sc))
		line += " [%s]" % sep.join(parts)
	return line


static func _open_loans_for(db: WorldDB, player_id: String, person_id: String, season_now: int) -> Array:
	var out: Array = []
	for loan in InteractionService.loans_of(db, player_id, person_id):
		if str(loan.get("status", "")) in ["open", "overdue"]:
			var lc: Dictionary = loan.duplicate(true)
			lc["seasons_left"] = int(loan.get("due_season", season_now)) - season_now
			out.append(lc)
	return out


static func _build_item_card(
	s: GameSession,
	c: Character,
	it: Dictionary,
	icon_path: String,
	equipped_named_ids: Array,
	art_icon_fn: Callable,
	equipped: bool,
	slot: String,
	is_unslotted: bool,
	is_natal: bool,
	nat_eff: int,
	nurture_yrs: int,
	extra: Dictionary = {}
) -> Dictionary:
	var ctx: Dictionary = {
		"linh_can": c.linh_can if c != null else null,
		"equipped": equipped,
		"slot": "" if is_unslotted else slot,
		"unslotted": is_unslotted,
		"is_natal": is_natal,
		"natal_seasons": nat_eff if is_natal else 0,
		"natal_paused": (c.natal_paused if c != null else false) if is_natal else false,
		"nurtured_years": nurture_yrs if is_natal else 0,
		"equipped_named_ids": equipped_named_ids,
		"value": s.items.value_of(it) if (s != null and s.items != null) else int(it.get("value", 0)),
		"icon": icon_path,
		"art_icon_fn": art_icon_fn,
	}
	for k in extra:
		ctx[k] = extra[k]
	if ctx.get("compare_against", null) is Dictionary and not (ctx["compare_against"] as Dictionary).is_empty():
		if not ctx.has("player"):
			ctx["player"] = c
		if not ctx.has("db"):
			ctx["db"] = s.db if s != null else null
		if not ctx.has("tree"):
			ctx["tree"] = s.tree if s != null else null
		if not ctx.has("sheet"):
			ctx["sheet"] = s.sheet() if (s != null and s.player != null) else null
		if not ctx.has("session"):
			ctx["session"] = s
	var card: Dictionary = ItemCard.build(s.gd, it, ctx)
	if s != null and s.gd != null and not it.is_empty():
		var audit: Dictionary = ItemFactory.audit_item_effects(s.gd, it)
		var nr: Array = Array(audit.get("not_run", [])).duplicate()
		var lo: Array = Array(audit.get("lore_only", [])).duplicate()
		card["effect_audit"] = audit
		card["not_run_effects"] = nr
		card["lore_only_effects"] = lo
		card["has_not_run_effects"] = not nr.is_empty()
	return card


## The clock: {year, season, index, abs_season, start_abs_season, elapsed_seasons, label, season_name}.
static func clock(s: GameSession) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	var names: Array = s.gd.world_gen().get("season_names", [])
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_s: int = s.season_index()
	var w_meta: Dictionary = s.db.peek_record("world", "w_meta") if s.db != null else {}
	var start_abs: int = -1
	if w_meta.has("start_abs_season"):
		start_abs = int(w_meta.get("start_abs_season", 0))
	elif w_meta.has("start_year"):
		start_abs = int(w_meta.get("start_year", 0)) * spy
	elif (
		s.gd != null
		and s.gd.registry != null
		and s.gd.registry.has_file(WorldBuilder.HISTORY_FILE)
		and s.gd.registry.has_file(ContinentData.DATA_FILE)
	):
		start_abs = int(s.gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200)) * spy
	else:
		start_abs = int(s.gd.world_gen().get("history", {}).get("years", 0)) * spy
	if start_abs < 0:
		start_abs = 0
	var elapsed: int = maxi(0, abs_s - start_abs)
	return {
		"year": s.year,
		"season": s.season,
		"index": abs_s,
		"abs_season": abs_s,
		"start_abs_season": start_abs,
		"elapsed_seasons": elapsed,
		"label": s.clock_label(),
		"season_name": str(names[s.season]) if s.season < names.size() else ""
	}


## The world seed (world-generation.md: shown in the game menu so a world can be shared).
static func world_seed(s: GameSession) -> int:
	return s.seed_value if s != null else 0


static func _portrait_for_character(s: GameSession, c: Character) -> Dictionary:
	var db_rec: Dictionary = s.db.peek_record("people", c.id) if (s.db != null and c.id != "") else {}
	var pdict: Dictionary = {
		"id": c.id,
		"cast_key": str(db_rec.get("cast_key", "")),
		"gender": c.gender,
		"age": c.age,
		"aged_old": c.aged_old,
		"alive": c.alive,
		"realm_index": c.realm_index,
		"sect_id": c.sect_id,
	}
	if db_rec.has("born_year"):
		pdict["born_year"] = db_rec["born_year"]
	if db_rec.has("visual_age_band"):
		pdict["visual_age_band"] = db_rec["visual_age_band"]
	return portrait_of(s, pdict)


## The player's essentials a screen needs beside StateSnapshot: {id, name, location_id, home_id, realm_index, realm_label}.
static func player(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {}
	var c: Character = s.player
	return {
		"id": c.id,
		"name": c.name,
		"location_id": str(c.location_id),
		"home_id": str(c.home_id),
		"realm_index": c.realm_index,
		"realm_label": s.gd.realm_label(c.realm_index, c.stage),
		"death_cause": str(c.death_cause),
		"ascended": str(c.death_cause) == "ascended",
		"portrait": _portrait_for_character(s, c)
	}


## A known place as a copy, with what screens show: the record's fields plus region_name, holder_name, land_match
## (how well its qi suits the player), here (the player is there), known. {} for a hidden or unknown place.
static func place(s: GameSession, place_id: String) -> Dictionary:
	if s == null or s.db == null or place_id == "":
		return {}
	var p: Dictionary = s.db.get_record("places", place_id)
	return {} if (p.is_empty() or not _shown(s, p)) else _place_view(s, p)


## The player's own place (always known).
static func here(s: GameSession) -> Dictionary:
	if s == null or s.db == null or s.player == null:
		return {}
	var p: Dictionary = s.db.get_record("places", str(s.player.location_id))
	return {} if p.is_empty() else _place_view(s, p)


## Every place the player knows (not hidden, on the map), as [method place] copies.
## Memoized ephemerally in [member GameSession._read_cache] keyed by `(state_revision, location_id)` (ADR-0006);
## always returns fresh deep copies so callers cannot mutate cached dicts.
static func known_places(s: GameSession) -> Array:
	if s == null or s.db == null or s.gd == null:
		return []
	var c: Character = s.player
	var loc_id: String = str(c.location_id) if c != null else ""
	var provider: Object = _active_l10n_provider(null)
	var active_loc_code: String = (
		str(provider.call(&"active_locale"))
		if (provider != null and provider.has_method(&"active_locale"))
		else ""
	)
	var cache_key: Array = [
		s.state_revision,
		loc_id,
		s.db.count("places"),
		s.knowledge.places.size() if s.knowledge != null else -1,
		active_loc_code,
		_is_observer_mode(s),
	]
	var cached_v: Variant = s._read_cache.get("known_places", null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return ((cached_v as Dictionary)["data"] as Array).duplicate(true)
	var reg_names: Dictionary = {}
	var reg_cids: Dictionary = {}
	for reg in s.db.all("regions"):
		reg_names[str(reg.id)] = str(reg.get("name", ""))
		reg_cids[str(reg.id)] = int(reg.get("continent_id", -1))
	var sect_names: Dictionary = {}
	for sec in s.db.all("sects"):
		sect_names[str(sec.id)] = str(sec.get("name", ""))
	var bm_by_cid: Dictionary = _black_markets_index(s.gd, provider)
	var feat_idx: Dictionary = _continent_features_index(s.gd, provider)
	var route_idx: Dictionary = _named_routes_index(s, provider)
	var routes_by_pair: Dictionary = route_idx.get("by_pair", {}) as Dictionary
	var here_rec: Dictionary = s.db.get_record("places", loc_id) if loc_id != "" else {}
	var here_cid: int = int(here_rec.get("continent_id", -1))
	var mctx: Dictionary = LandQi.prepare_match_context(c, s.gd) if c != null else {}
	var is_en_places: bool = active_loc_code.to_lower().begins_with("en")
	var out: Array = []
	for p in s.db.all("places"):
		if p.has("tile") and _shown(s, p):
			var v: Dictionary = p.duplicate(true)
			if is_en_places and v.has("name"):
				v["name"] = ProseComposer.localize_dynamic_place_name(str(v.get("name", "")), true)
			var holder: String = str(p.get("holder", ""))
			var qi: Dictionary = p.get("qi", {})
			var rid_s: String = str(p.get("region_id", ""))
			var p_cid: int = int(p.get("continent_id", -1))
			var density_base: float = float(p.get("density", float(qi.get("land_density", 1.0))))
			v["density_base"] = density_base
			v["density"] = LandQi.effective_base_density(p)
			v["qi_mult_divine"] = LandQi.divine_mult(p)
			v["region_name"] = str(reg_names.get(rid_s, ""))
			v["holder_name"] = str(sect_names.get(holder, holder)) if holder != "" else ""
			v["land_match"] = (
				LandQi.land_match_total_ctx(mctx, c, s.gd, qi) if (not qi.is_empty() and c != null) else 0.0
			)
			v["here"] = str(p.id) == loc_id
			v["known"] = true
			var bm: Dictionary = (bm_by_cid.get(p_cid, {}) as Dictionary).duplicate(true) if p_cid >= 0 else {}
			v["black_market"] = bm
			v["black_market_name"] = str(bm.get("name", ""))
			v["black_market_lore"] = str(bm.get("lore", ""))
			v["black_market_opening"] = str(bm.get("opening_condition", ""))
			v["features"] = _features_for_place_from_index(feat_idx, p_cid, int(reg_cids.get(rid_s, -1)))
			var direct_rt: Dictionary = (
				(routes_by_pair.get(_route_pair_key(here_cid, p_cid), {}) as Dictionary).duplicate(true)
				if (p_cid >= 0 and here_cid >= 0 and p_cid != here_cid)
				else {}
			)
			v["direct_route"] = direct_rt
			v["named_routes"] = _named_routes_for_place(route_idx, p_cid, direct_rt, 2)
			v["all_named_routes"] = _named_routes_for_place(route_idx, p_cid, direct_rt, 0)
			out.append(v)
	s.cache_put("known_places", {"key": cache_key, "data": out})
	return out.duplicate(true)


## People the player has met who are at [param place_id] now: [{id, name, realm_label, line}] (line: one display line).
## In detached Observer Mode (`s.player == null`), returns all living non-beast cultivators at [param place_id].
static func people_met_at(s: GameSession, place_id: String) -> Array:
	if s == null or s.db == null or s.gd == null:
		return []
	var obs: bool = _is_observer_mode(s)
	var out: Array = []
	for x in s.db.living_raw():
		if (
			bool(x.get("alive", true))
			and not bool(x.get("is_player", false))
			and (obs or bool(x.get("met_player", false)))
			and str(x.get("location_id", "")) == place_id
		):
			if obs and bool(x.get("is_beast", false)):
				continue
			out.append(
				{
					"id": str(x.id),
					"name": str(x.get("name", "")),
					"realm_label": s.gd.realm_label(int(x.get("realm_index", 0)), int(x.get("stage", 0))),
					"line": _person_summary_line(s, x)
				}
			)
	return out


## Pure read-only one-line person summary (ADR-0006 Decision 4: zero debug-terminal dependency).
static func _person_summary_line(s: GameSession, p: Dictionary) -> String:
	var sect: Dictionary = s.db.get_record("sects", str(p.get("sect_id", "")))
	var tags: PackedStringArray = []
	var arch: String = str(p.get("archetype", ""))
	tags.append("yêu thú" if bool(p.get("is_beast", false)) else str(s.gd.archetype(arch).get("name", arch)))
	if not sect.is_empty():
		tags.append(str(sect.get("name", "")))
	if not bool(p.get("alive", true)):
		tags.append("đã mất (%s)" % str(p.get("death_cause", "")))
	var pid: String = str(p.get("id", ""))
	return (
		"%-6s %-20s %-22s %s | %s | attitude %d"
		% [
			pid,
			str(p.get("name", "")),
			s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
			", ".join(tags),
			str(s.power_of_person(pid).get("text", "")),
			int(p.get("attitude", 0)),
		]
	)


## Everyone alive at [param place_id] except the player, met or not (the player sees everyone, design/ux/person.md):
## [{id, name, realm_index, realm_label, met, attitude}], strongest realm first.
static func people_at(s: GameSession, place_id: String) -> Array:
	if s == null or s.db == null or s.gd == null:
		return []
	var out: Array = []
	for x in s.db.living_raw():
		if (
			bool(x.get("alive", true))
			and not bool(x.get("is_player", false))
			and not bool(x.get("is_beast", false))
			and str(x.get("location_id", "")) == place_id
		):
			out.append(
				{
					"id": str(x.id),
					"name": str(x.get("name", "")),
					"realm_index": int(x.get("realm_index", 0)),
					"realm_label": s.gd.realm_label(int(x.get("realm_index", 0)), int(x.get("stage", 0))),
					"met": bool(x.get("met_player", false)),
					"attitude": int(x.get("attitude", 0)),
				}
			)
	out.sort_custom(func(a, b): return int(a.realm_index) > int(b.realm_index))
	return out


## The travel time in seasons from the player's place to [param dest_id] by the game's own route (TravelGrid.trip on
## the terrain, the road network when there is none), at the player's travel speed; -1 when there is no route.
static func route_seasons(s: GameSession, dest_id: String) -> float:
	if s == null or s.db == null or s.gd == null or s.player == null:
		return -1.0
	var here_p: Dictionary = s.db.get_record("places", str(s.player.location_id))
	var dest: Dictionary = s.db.get_record("places", dest_id)
	if here_p.is_empty() or dest.is_empty():
		return -1.0
	var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
	var tg: TravelGrid = TravelGrid.of(s.gd)
	if tg.errors.is_empty() and here_p.has("tile") and dest.has("tile"):
		var trip: Dictionary = tg.trip(
			Vector2i(int(here_p.tile[0]), int(here_p.tile[1])),
			Vector2i(int(dest.tile[0]), int(dest.tile[1])),
			"ground",
			f
		)
		if not trip.is_empty():
			return float(trip.seasons)
	var route: Dictionary = Travel.quickest(s.db, str(here_p.id), dest_id, f)
	return float(route.seasons) if not route.is_empty() else -1.0


## True when the player has clue search areas to show (Places panel).
static func has_clues(s: GameSession) -> bool:
	return s != null and s.knowledge != null and not s.knowledge.clues.is_empty()


## Enriched deep copy of the pending event (or pending Mercy decision), preserving all base keys
## (title, text, choices, source, ...) and adding Event Engine (#23) choice previews, badges,
## check breakdowns, fight odds, and story/follow-up metadata. Strictly read-only (never mutates DB or RNG).
static func pending_event(s: GameSession, preset_override: Dictionary = {}) -> Dictionary:
	if s == null or (s.pending_event.is_empty() and not s.has_pending_mercy()):
		return {}
	if s.pending_event.is_empty() and s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_rec: Dictionary = s.db.peek_record("people", m_tid) if s.db != null and m_tid != "" else {}
		var m_name: String = str(m_rec.get("name", m_tid))
		var t_sect_id: String = str(m_rec.get("sect_id", ""))
		var t_sect_name: String = (
			str(s.db.peek_record("sects", t_sect_id).get("name", ""))
			if (s.db != null and t_sect_id != "")
			else ""
		)
		var close_ties: int = 0
		if s.db != null and m_tid != "":
			for raw_t in s.db.ties_of(m_tid):
				if raw_t is Dictionary:
					var tk: String = str((raw_t as Dictionary).get("kind", ""))
					if tk in ["kin", "master", "disciple", "dao_lu", "ket_nghia"]:
						close_ties += 1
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
			"mercy_consequences":
			{
				"target_id": m_tid,
				"target_name": m_name,
				"target_sect_id": t_sect_id,
				"target_sect_name": t_sect_name,
				"target_close_ties": close_ties,
				"kill_feud_risk": t_sect_name != "" or close_ties > 0,
			},
			"choices": [],
		}
	var ev: Dictionary = s.pending_event.duplicate(true)
	ev["kind"] = str(ev.get("kind", "pulse"))
	var sinst: String = str(ev.get("story_instance_id", ""))
	var sname: String = str(ev.get("story_name", ""))
	if sname == "" and sinst != "" and s.db != null:
		sname = str(_EventStore.get_story(s.db, sinst).get("name", ""))
	ev["story_name"] = sname
	ev["story_stage"] = str(ev.get("story_stage", ""))
	ev["followup_of"] = str(ev.get("followup_of", ""))
	ev["illustration"] = str(ev.get("illustration", ""))
	ev["mercy_pending"] = s.has_pending_mercy()
	ev["mercy_target_id"] = str(s.pending_mercy.get("target_id", ""))
	var provider: Object = _active_l10n_provider(null)
	var pl_vit: float = float(s.player.vitality) if s.player != null else 1.0
	var cap5_rescue: bool = (
		s.player != null
		and s.player.has_capability(5)
		and not s.player.cap_used.has("5")
	)
	var kh_dies: bool = (
		bool(s.gd.session().death.khi_huyet_zero_dies)
		if (s.gd != null and s.gd.session().has("death"))
		else true
	)
	ev["player_vitality"] = pl_vit
	ev["player_vitality_pct"] = pl_vit * 100.0
	ev["cap5_rescue_ready"] = cap5_rescue
	var choices_in: Array = Array(ev.get("choices", []))
	var enriched: Array = []
	for i in choices_in.size():
		if not (choices_in[i] is Dictionary):
			enriched.append(choices_in[i])
			continue
		var ch: Dictionary = (choices_in[i] as Dictionary).duplicate(true)
		var prev: Dictionary = Advisor.event_choice_preview(s, ev, i, preset_override)
		var is_hidden: bool = bool(ch.get("hidden", false))
		var vit_loss_pct: float = choice_vitality_loss_pct(ch)
		var vit_lethal: bool = (
			kh_dies
			and not cap5_rescue
			and vit_loss_pct > 0.0
			and (pl_vit - vit_loss_pct / 100.0) <= 0.0001
		)
		ch["affordable"] = bool(prev.get("ok", true))
		ch["disable_reason"] = str(prev.get("reason", ""))
		ch["trait_badge"] = str(ch.get("trait_badge", ch.get("trait", "")))
		ch["always_costs"] = Array(ch.get("always", [])).duplicate(true)
		ch["hidden"] = is_hidden
		ch["deadly"] = bool(ch.get("deadly", false)) or vit_lethal
		ch["vitality_loss_pct"] = vit_loss_pct
		ch["player_vitality_pct"] = pl_vit * 100.0
		ch["cap5_rescue_ready"] = cap5_rescue
		ch["vitality_lethal_risk"] = vit_lethal
		ch["situation"] = str(Dictionary(ch.get("check", {})).get("situation", ev.get("situation", "foreseen")))
		ch["preview"] = prev.duplicate(true)
		ch["check_breakdown"] = Dictionary(prev.get("check_breakdown", {})).duplicate(true)
		ch["fight_odds"] = Dictionary(prev.get("fight_odds", {})).duplicate(true)
		ch["outcome_summary"] = (
			"" if (is_hidden or bool(ch.get("locked", false))) else summarize_choice_outcomes(ch, provider)
		)
		enriched.append(ch)
	ev["choices"] = enriched
	return ev


## Story/flag bookkeeping effects that are not player-facing outcomes (hidden from the outcome summary).
const _INTERNAL_CONTROL_EFFECTS: Array[String] = [
	"story_stage",
	"story_end",
	"story_start",
	"set_flag",
	"clear_flag",
	"var_add",
	"var_set",
	"set_world_flag",
	"clear_world_flag",
	"world_flag",
	"world_var",
	"schedule_followup",
	"followup",
	"queue_event",
	"chronicle",
	"add_tag",
	"remove_tag",
	"trait_trigger",
	"npc_dao_awaken",
]


static func _l10n_t(provider: Object, key: String, fallback: String, params: Dictionary = {}) -> String:
	if provider != null and provider.has_method(&"t"):
		if not provider.has_method(&"has_key") or bool(provider.call(&"has_key", key)):
			var hit: String = str(provider.call(&"t", key, params))
			if not hit.is_empty() and hit != key and not hit.begins_with("[MISSING:"):
				return hit
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


static func _sum_vitality_loss_pct(effects: Array) -> float:
	var total: float = 0.0
	for fx in effects:
		if fx is Dictionary and str((fx as Dictionary).get("type", "")) == "khi_huyet_loss_pct":
			total += maxf(0.0, float((fx as Dictionary).get("amount", 0.0)))
	return total


## Worst-case vitality loss percentage (`always` + max of reachable `success`/`failure`) for event choice [param ch].
static func choice_vitality_loss_pct(ch: Dictionary) -> float:
	var always_loss: float = _sum_vitality_loss_pct(Array(ch.get("always", ch.get("always_costs", []))))
	var suc_loss: float = _sum_vitality_loss_pct(Array(Dictionary(ch.get("success", {})).get("effects", [])))
	var chk_type: String = str(Dictionary(ch.get("check", {})).get("type", "none")).strip_edges().to_lower()
	var has_check: bool = chk_type != "" and chk_type != "none"
	var fail_loss: float = (
		_sum_vitality_loss_pct(Array(Dictionary(ch.get("failure", {})).get("effects", []))) if has_check else 0.0
	)
	return always_loss + maxf(suc_loss, fail_loss)


## Formats one event effect dictionary [param d] as a concise, signed, localized summary tag
## (e.g. `"-8% Vitality"`, `"+3 Heart Demon"`, `"-5 Sect Standing"`). Returns `""` for internal control effects.
static func format_effect_tag(d: Dictionary, provider: Object = null) -> String:
	var t: String = str(d.get("type", "")).strip_edges()
	if t == "" or _INTERNAL_CONTROL_EFFECTS.has(t):
		return ""
	match t:
		"linh_thach":
			var s_lt: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.linh_thach", "{p0} Spirit Stones", {"p0": s_lt})
		"tu_vi":
			var s_tv: String = "%+.0f" % float(d.get("amount", 0.0))
			return _l10n_t(provider, "ui.centre.cost.tu_vi", "{p0} Cultivation", {"p0": s_tv})
		"khi_huyet_loss_pct":
			var pct: int = int(roundf(absf(float(d.get("amount", 0.0)))))
			return _l10n_t(provider, "ui.centre.cost.khi_huyet_loss_pct", "-{p0}% Vitality", {"p0": pct})
		"tam_ma":
			var s_tm: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.tam_ma", "{p0} Heart Demon", {"p0": s_tm})
		"dan_doc":
			var s_dd: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.dan_doc", "{p0} Pill Toxicity", {"p0": s_dd})
		"relationship":
			var s_rel: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.relationship", "Attitude {p0}", {"p0": s_rel})
		"sect_standing":
			var s_ss: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.sect_standing", "Sect Standing {p0}", {"p0": s_ss})
		"sect_loyalty":
			var s_sl: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.sect_loyalty", "Sect Loyalty {p0}", {"p0": s_sl})
		"sect_attitude":
			var s_sa: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.sect_attitude", "Sect Relations {p0}", {"p0": s_sa})
		"tree_points", "dao_do_points":
			var s_dp: String = "%+d" % int(roundf(float(d.get("amount", 0.0))))
			return _l10n_t(provider, "ui.centre.cost.dao_points", "{p0} Đạo Đồ", {"p0": s_dp})
		"lifespan":
			var s_ls: String = "%+.0f" % float(d.get("amount", 0.0))
			return _l10n_t(provider, "ui.centre.cost.lifespan", "{p0} yrs Lifespan", {"p0": s_ls})
		"herb":
			return _l10n_t(provider, "ui.centre.fx.herb", "Spirit Herb")
		"material":
			return _l10n_t(provider, "ui.centre.fx.material", "Refining Material")
		"artifact":
			return _l10n_t(provider, "ui.centre.fx.artifact", "Spirit Artifact")
		"cong_phap":
			return _l10n_t(provider, "ui.centre.fx.cong_phap", "Cultivation Manual")
		"pill":
			return _l10n_t(provider, "ui.centre.fx.pill", "Spirit Pill")
		"talisman":
			return _l10n_t(provider, "ui.centre.fx.talisman", "Talisman")
		"treasure":
			return _l10n_t(provider, "ui.centre.fx.treasure", "Treasure")
		"clue":
			return _l10n_t(provider, "ui.centre.fx.clue", "Clue")
		"market_shock":
			return _l10n_t(provider, "ui.centre.fx.market_shock", "Market Shift")
		"beast_egg":
			return _l10n_t(provider, "ui.centre.fx.beast_egg", "Spirit Beast Egg")
		"dao_glimpse":
			return _l10n_t(provider, "ui.centre.fx.dao_glimpse", "Dao Insight")
		"grant_trait":
			return _l10n_t(provider, "ui.centre.fx.grant_trait", "Trait Gained")
		"remove_trait":
			return _l10n_t(provider, "ui.centre.fx.remove_trait", "Trait Removed")
		_:
			var amt_v: Variant = d.get("amount", null)
			if amt_v is int or amt_v is float:
				return "%s %+.0f" % [t.replace("_", " "), float(amt_v)]
			return t.replace("_", " ")


## Formats signed, localized effect summaries for event choice [param ch].
## Suppresses the failure section on guaranteed (`check == "none"`) choices so effects are never duplicated.
static func summarize_choice_outcomes(ch: Dictionary, provider: Object = null) -> String:
	var chk_type: String = str(Dictionary(ch.get("check", {})).get("type", "none")).strip_edges().to_lower()
	var has_check: bool = chk_type != "" and chk_type != "none"
	var sections: Array = [
		["ui.centre.summary.cost", "Cost: {p0}", Array(ch.get("always", []))],
		[
			"ui.centre.summary.success" if has_check else "ui.centre.summary.outcome",
			"Success: {p0}" if has_check else "Outcome: {p0}",
			Array(Dictionary(ch.get("success", {})).get("effects", [])),
		],
	]
	if has_check:
		sections.append(
			["ui.centre.summary.failure", "Failure: {p0}", Array(Dictionary(ch.get("failure", {})).get("effects", []))]
		)
	var parts: Array = []
	for sec in sections:
		var tags: Array = []
		for fx in sec[2] as Array:
			if fx is Dictionary:
				var tag: String = format_effect_tag(fx as Dictionary, provider)
				if tag != "":
					tags.append(tag)
		if not tags.is_empty():
			parts.append(_l10n_t(provider, str(sec[0]), str(sec[1]), {"p0": ", ".join(tags)}))
	return " | ".join(parts)


static func _summarize_choice_outcomes(ch: Dictionary) -> String:
	return summarize_choice_outcomes(ch, _active_l10n_provider(null))


## The market's goods at [param place_id] as display lines (a stand-in until the trade window is designed).
static func market_lines(s: GameSession, place_id: String) -> Array:
	if s == null or s.market == null or s.db == null:
		return []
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


## Pure-peek continent-wide calendar of ALL announced & open Periodic / Grand Auctions (`Council P0-6`, ADR-0006).
static func continental_auctions_view(s: GameSession, loc: Variant = null) -> Dictionary:
	return _QueryMarket.continental_auctions_view(s, loc)


## Pure-peek Realized Net Arbitrage across regional markets (`Council P0-6`, `Opus P1-05`, ADR-0006).
static func net_arbitrage_view(s: GameSession, max_routes: int = 25) -> Dictionary:
	return _QueryMarket.net_arbitrage_view(s, max_routes)


## Pure-peek read-only view of the player's non-decaying Place Claim Box at [param place_id]
## (`"claim:<place_id>:<player_id>"`; ADR-0006, market.md Rule 10 Ch. 2C, AC-MK-13e).
static func claim_box(s: GameSession, place_id: String = "") -> Dictionary:
	return _QueryMarket.claim_box(s, place_id)


## Pure-peek read-only Tier-2 Direct NPC Barter view for [param npc_id] (ADR-0006, market.md
## Rule 10 Ch. 2B, AC-MK-13b). Lists the NPC's unequipped Tier-2 surplus (strictly omitting
## equipped gear per `#30` Rule 9) and the player's Tier-2 inventory with outbound/provenance metadata.
## Leaves `s.to_dict()` and `s.rng` bit-identical; returns a complete deep copy (`duplicate(true)`).
static func barter_view(s: GameSession, npc_id: String) -> Dictionary:
	var v: Dictionary = _QueryMarket.barter_view(s, npc_id)
	if v.is_empty() or not bool(v.get("ok", false)):
		return v
	var icon_cache: Dictionary = _icon_cache(s)
	for list_key in ["npc_items", "npc_locked", "player_items"]:
		var rows: Array = Array(v.get(list_key, []))
		for i in rows.size():
			if not (rows[i] is Dictionary):
				continue
			var row: Dictionary = rows[i] as Dictionary
			var raw_it: Dictionary = row.get("item", {}) as Dictionary if row.get("item") is Dictionary else {}
			var src_it: Dictionary = raw_it if not raw_it.is_empty() else row
			if str(row.get("kind", "")) == "":
				row["kind"] = str(src_it.get("kind", ""))
			if str(row.get("icon", "")) == "":
				row["icon"] = item_icon(src_it, icon_cache)
			var src_named: String = str(src_it.get("named", "")).strip_edges()
			if src_named != "":
				if str(row.get("named", "")) == "":
					row["named"] = src_named
				if str(row.get("icon", "")) == "":
					row["expected_art_missing"] = true
	return v


## Pure-peek off-thread-safe Tier-2 Direct NPC Barter appraisal (`ADR-0006`, `AC-MK-13a`).
## Evaluates [param player_ids] and [param npc_ids] via `MarketEval` (running Stage-2A mirror duels
## on immutable clones or Stage-2B domain dispatch) with structured `Breakdown.to_dict()` payloads.
## Memoizes strictly inside non-serialized `s._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`
## (never in a `static var`, never serialized in `s.to_dict()`), leaving `s.to_dict()` and `s.rng`
## bit-identical before and after every call. Safe to run off the main thread via `BackgroundCall`
## under `ADR-0006`'s one-job guard.
static func appraise_barter(s: GameSession, npc_id: String, player_ids: Array, npc_ids: Array) -> Dictionary:
	return _QueryMarket.appraise_barter(s, npc_id, player_ids, npc_ids)


## Pure-peek read-only *Hắc Thị* Shadow Desk view for [param place_id] (defaults to `s.player.location_id`,
## ADR-0006). Leaves `WorldDB` and `rng` untouched; returns a complete deep copy.
static func shadow_desk_view(s: GameSession, place_id: String = "") -> Dictionary:
	return _QueryMarket.shadow_desk_view(s, place_id)


## Pure-peek 3-indicator feasibility projection for the active Evergreen Great Sect Tournament (ADR-0006).
## Leaves `WorldDB` and `rng` untouched; returns a complete deep copy.
static func evergreen_tournament_view(s: GameSession) -> Dictionary:
	return _QueryMarket.evergreen_tournament_view(s)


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
			b = CultivationRules.rate_per_season(
				c,
				s.gd,
				s.db,
				s.sheet(),
				LandQi.effective_base_density(p),
				false,
				p.get("qi", {}),
				str(c.location_id),
				LandQi.divine_mult(p)
			)
		"lifespan":
			b = CultivationRules.lifespan(c, s.gd, s.sheet())
	if b == null:
		return {}
	var out: Dictionary = b.to_dict()
	var steps_out: Array = Array(out.get("steps", []))
	var lines_out: Array = Array(b.lines())
	if what == "rate" and c.sealing_exhaustion_seasons > 0:
		var pen: int = int(
			s.gd.file(Talismans.CONFIG_FILE).get("phu_bao", {}).get("exhaustion_cultivation_speed_pct", -30)
		)
		(
			steps_out
			. append(
				{
					"step_kind": "sealing_exhaustion",
					"label": "sealing_exhaustion",
					"op": "note",
					"pct": pen,
					"seasons_left": c.sealing_exhaustion_seasons,
					"value": float(pen),
					"after": b.total,
				}
			)
		)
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
	var pw: Dictionary = s.player_power() if (s.ratings != null and s.ratings_on()) else {}
	var in_sect: bool = c.sect_id != ""
	return {
		"rate_pct": (100.0 * float(rate.get("total", 0.0)) / req) if req > 0.0 else 0.0,
		"power": int(pw.get("value", -1)),
		"power_text": str(pw.get("text", "")),
		"provisional": bool(pw.get("provisional", false)),
		"stale": bool(pw.get("stale", false)),
		"in_sect": in_sect,
		"contribution": s.sect_members.contribution(c.sect_id, c.id) if (in_sect and s.sect_members != null) else 0,
		"renown": -1,
		"held": CultivationRules.at_bottleneck(c, s.gd) or CultivationRules.is_capped(c, s.gd),
	}


## The cultivation requirement of the player's current level (the bar's full mark).
static func level_requirement(s: GameSession) -> float:
	if s == null or s.player == null or s.gd == null:
		return 0.0
	return CultivationRules.level_requirement(s.player, s.gd)


## The player's travel speed factor (Travel.speed_factor of the sheet's travel_speed_pct).
static func travel_factor(s: GameSession) -> float:
	if s == null or s.gd == null:
		return 1.0
	var sh: StatSheet = s.sheet() if s.player != null else null
	return Travel.speed_factor(s.gd, sh.total("travel_speed_pct") if sh != null else 0.0)


## Display lines for a place's stand-in details panel (ADR-0006 Decision 4: pure read-only gameplay
## formatting with zero debug-terminal dependency; parsed by TextPanel._parse_place_lines).
static func place_lines(s: GameSession, place_id: String) -> Array:
	if s == null or s.db == null or s.gd == null:
		return []
	var p: Dictionary = s.db.get_record("places", place_id)
	var qi: Dictionary = Dictionary(p.get("qi", {}))
	if p.is_empty() or qi.is_empty():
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
	var p_dens: float = LandQi.effective_base_density(p)
	(
		out
		. append(
			(
				"  Land: %s (tile %d,%d), land density %.2f, shares %s%s"
				% [
					str(qi.get("part_biome", "")).replace("_", " "),
					int(tile[0]) if tile.size() >= 1 else 0,
					int(tile[1]) if tile.size() >= 2 else 0,
					LandQi.effective_base_density(p, true),
					", ".join(shares),
					(", variants " + ", ".join(var_text)) if not var_text.is_empty() else "",
				]
			)
		)
	)
	if p.has("temp_c"):
		out.append("  Climate: %.1f C, %d mm a year" % [float(p.get("temp_c", 0.0)), int(p.get("rain_mm", 0))])
	for item in LandQi.active_layer3(qi):
		var push_d: Dictionary = Dictionary(item.get("push", {}))
		out.append(
			(
				"  Layer 3: %s, density +%.2f%s"
				% [
					str(item.get("name", "")),
					float(item.get("dD", 0.0)),
					(", pushes " + str(push_d)) if not push_d.is_empty() else ""
				]
			)
		)
	var sh: StatSheet = s.sheet() if s.player != null else null
	var st: Dictionary = LandQi.stacked_density(
		s.gd,
		s.player,
		qi,
		p_dens,
		sh.total("density_bonus") if sh != null else 0.0,
		sh.total("home_array_density") if sh != null else 0.0,
		sh.total("formation_power_pct") if sh != null else 0.0,
		s.db,
		place_id,
		LandQi.divine_mult(p)
	)
	var st_lines: Array = Array(st.get("lines", []))
	var lm_val: float = LandQi.land_match_total(s.player, s.gd, qi) if s.player != null else 1.0
	(
		out
		. append(
			(
				"  Density for you: %.2f (place %.2f%s); land match for you: x%.3f"
				% [
					float(st.get("total", p_dens)),
					p_dens,
					(", " + ", ".join(PackedStringArray(st_lines))) if not st_lines.is_empty() else "",
					lm_val,
				]
			)
		)
	)
	var site: Dictionary = Dictionary(p.get("site", {}))
	if not site.is_empty():
		(
			out
			. append(
				(
					"  Site: %s (%s), reserve %d%%, last season %d units"
					% [
						str(site.get("resource", "")),
						str(site.get("grade", "")),
						int(
							round(
								100.0 * float(site.get("reserve", 0.0)) / maxf(1.0, float(site.get("reserve_max", 1.0)))
							)
						),
						int(site.get("last_output", 0)),
					]
				)
			)
		)
	return out


## Pure read-only structured Land & Qi payload for Place Details (`TextPanel`, ADR-0006 deep copy, zero mutations).
## Returns `{shares_map, variants_map, density_base, density_breakdown, land_match, land_match_lines, player_elements,
## layer3_items, site_data, great_project}`. Returns `{}` when [param place_id] is unknown.
static func place_land_details(s: GameSession, place_id: String) -> Dictionary:
	if s == null or s.db == null or s.gd == null or place_id == "":
		return {}
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty():
		return {}
	var qi: Dictionary = Dictionary(p.get("qi", {}))
	var shares_map: Dictionary = Dictionary(qi.get("shares", {})).duplicate(true)
	var variants_map: Dictionary = {}
	for vk in Dictionary(qi.get("variants", {})):
		var vv: float = float(qi["variants"][vk])
		if vv > 0.0:
			variants_map[str(vk)] = vv
	var density_base: float = float(p.get("density", float(qi.get("land_density", 1.0))))
	var qi_mult_divine: float = LandQi.divine_mult(p)
	var p_dens: float = LandQi.effective_base_density(p)
	var st: Dictionary = {"base": density_base, "total": p_dens, "lines": [], "cap": INF, "cap_lift": 0.0}
	var land_match_val: float = 0.0
	var land_match_lines: Array = []
	var player_elements := PackedStringArray()
	if s.player != null:
		var lc: LinhCan = s.player.linh_can
		if lc != null:
			for el in lc.elements:
				var es: String = str(el)
				if es != "" and not player_elements.has(es):
					player_elements.append(es)
			for vl in lc.variants:
				var vs: String = str(vl)
				if vs != "" and not player_elements.has(vs):
					player_elements.append(vs)
		var sh: StatSheet = s.sheet()
		st = LandQi.stacked_density(
			s.gd,
			s.player,
			qi,
			p_dens,
			sh.total("density_bonus") if sh != null else 0.0,
			sh.total("home_array_density") if sh != null else 0.0,
			sh.total("formation_power_pct") if sh != null else 0.0,
			s.db,
			place_id,
			qi_mult_divine
		)
		if not qi.is_empty():
			var lm: Breakdown = LandQi.land_match(s.player, s.gd, qi, s.db, place_id)
			land_match_val = float(lm.total)
			var raw_lm: PackedStringArray = lm.lines()
			for idx in range(1, raw_lm.size()):
				var ln: String = str(raw_lm[idx]).strip_edges()
				if ln != "":
					land_match_lines.append(ln)
	else:
		st = LandQi.stacked_density(s.gd, null, qi, p_dens, 0.0, 0.0, 0.0, s.db, place_id, qi_mult_divine)
	var density_breakdown: Dictionary = st.duplicate(true)
	density_breakdown["base"] = density_base
	if not is_equal_approx(qi_mult_divine, 1.0):
		var bd_lines: Array = Array(density_breakdown.get("lines", [])).duplicate()
		bd_lines.push_front("divine qi x%.2f (%.2f -> %.2f)" % [qi_mult_divine, density_base, p_dens])
		density_breakdown["lines"] = bd_lines
	var layer3_items: Array = []
	for item in LandQi.active_layer3(qi):
		if item is Dictionary:
			var it: Dictionary = item as Dictionary
			layer3_items.append(
				{
					"name": str(it.get("name", "")),
					"dD": float(it.get("dD", 0.0)),
					"push": Dictionary(it.get("push", {})).duplicate(true),
				}
			)
	var site_data: Dictionary = Dictionary(p.get("site", {})).duplicate(true)
	var great_project: Dictionary = {}
	for raw_gp in map_great_projects(s):
		if raw_gp is Dictionary and str((raw_gp as Dictionary).get("place_id", "")) == place_id:
			var gp: Dictionary = raw_gp as Dictionary
			great_project = {
				"id": place_id,
				"continent_id": int(gp.get("continent_id", p.get("continent_id", -1))),
				"kind": str(gp.get("kind", "")),
				"name": str(gp.get("name", "")),
				"name_key": str(gp.get("name_key", "")),
				"name_han": str(gp.get("name_han", "")),
				"custom_name_en": str(gp.get("custom_name_en", "")),
				"custom_name_vi": str(gp.get("custom_name_vi", "")),
				"has_custom_name": bool(gp.get("has_custom_name", false)),
				"lore": str(gp.get("lore", "")),
				"lore_en": str(gp.get("lore_en", "")),
				"lore_vi": str(gp.get("lore_vi", "")),
				"has_custom_lore": bool(gp.get("has_custom_lore", false)),
				"stage": int(gp.get("stage", 0)),
				"max_stage": int(gp.get("max_stages", 0)),
				"standing_state": str(gp.get("standing_state", "")),
			}
			break
	return {
		"shares_map": shares_map,
		"variants_map": variants_map,
		"density_base": density_base,
		"density": p_dens,
		"qi_mult_divine": qi_mult_divine,
		"density_breakdown": density_breakdown,
		"land_match": land_match_val,
		"land_match_lines": land_match_lines,
		"player_elements": player_elements,
		"layer3_items": layer3_items,
		"site_data": site_data,
		"great_project": great_project,
	}


## Read-only province art/context stats (`development`, `coast`, `main_good`) for [method tile_land_details].
## Reads `world_provinces.json` and any live `WorldDB` province row directly without calling `flush_values`
## or mutating session state (ADR-0006).
static func _tile_province_art_stats(s: GameSession, province_id: int) -> Dictionary:
	if s == null or s.gd == null or province_id <= 0:
		return {}
	var shapes_v: Variant = s.gd.file("world_provinces").get("provinces", [])
	var shape: Dictionary = {}
	if shapes_v is Array:
		var shapes: Array = shapes_v as Array
		if (
			province_id >= 1
			and province_id <= shapes.size()
			and shapes[province_id - 1] is Dictionary
			and int((shapes[province_id - 1] as Dictionary).get("id", -1)) == province_id
		):
			shape = shapes[province_id - 1] as Dictionary
		else:
			for r in shapes:
				if r is Dictionary and int((r as Dictionary).get("id", -1)) == province_id:
					shape = r as Dictionary
					break
	var live: Dictionary = (
		s.db.get_record(Provinces.TABLE, Provinces.rid(province_id)) if s.db != null else {}
	)
	if shape.is_empty() and live.is_empty():
		return {}
	var stats: Dictionary = Dictionary(shape.get("stats", {}))
	var dev: int = int(stats.get("development", 0))
	var coast: bool = bool(shape.get("coast", false))
	var mg_v: Variant = stats.get("main_good", null)
	var main_good: String = "" if mg_v == null else str(mg_v)
	if not live.is_empty():
		if live.has("buildings") or live.has("population"):
			var levels: int = 0
			for b in Array(live.get("buildings", [])):
				if b is Dictionary and str((b as Dictionary).get("state", "")) != "cancelled":
					levels += int((b as Dictionary).get("level", 0))
			dev = int(round(float(levels) + float(live.get("population", 0.0))))
		elif live.has("development"):
			dev = int(live.get("development", dev))
		if live.has("coast"):
			coast = bool(live.get("coast", coast))
		if live.has("main_good"):
			var lmg_v: Variant = live.get("main_good", null)
			main_good = "" if lmg_v == null else str(lmg_v)
	return {
		"development": dev,
		"coast": coast,
		"main_good": main_good,
	}


## Pure read-only tile terrain, region, province context, and land-qi payload for Tile Details (ADR-0006 deep copy,
## zero mutations, safe on null or out-of-bounds coordinates). Reuses [param grid_override] or the session's ephemeral
## `_read_cache["continent_grid"]` to avoid redundant disk I/O. When [param province_id] > 0, enriches the payload
## and `art_context` with read-only province development, coast, and trade-good hints for [PortraitPicker].
## Returns `{}` when the grid is unavailable or `([param tx], [param ty])` is out of bounds.
static func tile_land_details(
	s: GameSession, tx: int, ty: int, grid_override: ContinentGrid = null, province_id: int = 0
) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	var grid: ContinentGrid = grid_override
	if grid == null:
		var cached_g: Variant = s.cache_get("continent_grid", null)
		if cached_g is ContinentGrid and (cached_g as ContinentGrid).errors.is_empty():
			grid = cached_g as ContinentGrid
		else:
			var loaded_g: ContinentGrid = ContinentGrid.from_continent(s.gd)
			if loaded_g != null and loaded_g.errors.is_empty():
				grid = loaded_g
				s.cache_put("continent_grid", grid)
	if grid == null or not grid.errors.is_empty():
		return {}
	if tx < 0 or ty < 0 or tx >= grid.width or ty >= grid.height:
		return {}

	var main_biome_id: int = grid.main_biome(tx, ty)
	var biome_key: String = grid.biome_name(main_biome_id).strip_edges().to_lower().replace(" ", "_")
	var biome_mix: Array = []
	for part in grid.biome_mix(tx, ty):
		if part is Array and (part as Array).size() >= 2:
			var b_id: int = int((part as Array)[0])
			var share_pct: int = int((part as Array)[1])
			biome_mix.append(
				{
					"id": b_id,
					"key": grid.biome_name(b_id).strip_edges().to_lower().replace(" ", "_"),
					"share": share_pct,
				}
			)
	var is_water: bool = main_biome_id == ContinentGrid.SEA_ID or main_biome_id == ContinentGrid.LAKE_ID
	var elevation_m: int = grid.elevation_m(tx, ty)
	var temp_c: float = grid.temperature_c(tx, ty)
	var rain_mm: int = grid.rainfall_mm(tx, ty)
	var road_v: int = grid.road(tx, ty)
	var feature_bits: int = grid.features(tx, ty)
	var features := PackedStringArray()
	if feature_bits != 0:
		var legend_v: Variant = s.gd.file(ContinentData.DATA_FILE).get("legend", {})
		var fb_map: Dictionary = Dictionary(legend_v.get("feature_bits", {})) if legend_v is Dictionary else {}
		var matched_pairs: Array = []
		for fk in fb_map:
			var bit: int = int(fb_map[fk])
			if bit > 0 and (feature_bits & bit) != 0:
				matched_pairs.append([bit, str(fk)])
		matched_pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
		for pair in matched_pairs:
			features.append(str((pair as Array)[1]))

	var climate_band: String = "cold" if temp_c < 6.0 else ("warm" if temp_c > 17.0 else "mild")
	var elevation_band: String = "low" if elevation_m < 350 else ("high" if elevation_m >= 1400 else "mid")
	var has_river: bool = (feature_bits & 8) != 0 or features.has("river")
	var has_road: bool = road_v > 0

	var province_development: int = 0
	var province_coast: bool = false
	var province_main_good: String = ""
	if province_id > 0:
		var pstats: Dictionary = _tile_province_art_stats(s, province_id)
		province_development = int(pstats.get("development", 0))
		province_coast = bool(pstats.get("coast", false))
		province_main_good = str(pstats.get("main_good", ""))

	var is_coastal: bool = false
	for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = tx + (off as Vector2i).x
		var ny: int = ty + (off as Vector2i).y
		if nx >= 0 and ny >= 0 and nx < grid.width and ny < grid.height:
			if grid.main_biome(nx, ny) == ContinentGrid.SEA_ID:
				is_coastal = true
				break
	if not is_coastal and not is_water and elevation_m < 250 and province_coast:
		is_coastal = true

	var dev_tier: String = "wild"
	if not is_water:
		if province_id > 0:
			if province_development >= 7 or has_road:
				dev_tier = "settled"
			elif province_development >= 3:
				dev_tier = "rural"
			else:
				dev_tier = "wild"
		else:
			dev_tier = "settled" if has_road else "wild"

	var good_hint: String = ""
	if province_id > 0:
		var mg_norm: String = province_main_good.strip_edges().to_lower()
		if mg_norm.begins_with("herb"):
			good_hint = "herb"
		elif mg_norm.begins_with("ore"):
			good_hint = "ore"
		elif mg_norm.begins_with("beast"):
			good_hint = "beast"

	var art_context: Dictionary = {
		"tile": [tx, ty],
		"tx": tx,
		"ty": ty,
		"biome": biome_key,
		"climate_band": climate_band,
		"elevation_band": elevation_band,
		"has_river": has_river,
		"has_road": has_road,
		"is_coastal": is_coastal,
		"dev_tier": dev_tier,
		"features": Array(features),
		"good_hint": good_hint,
	}

	var region_grid_id: int = grid.region(tx, ty)
	var region_id: String = ""
	var region_name: String = ""
	var region_name_han: String = ""
	var holder_id: String = ""
	var holder_name: String = ""
	if region_grid_id > 0 and s.db != null:
		for rg in regions(s):
			if rg is Dictionary and int((rg as Dictionary).get("grid_id", 0)) == region_grid_id:
				var rgd: Dictionary = rg as Dictionary
				region_id = str(rgd.get("id", ""))
				region_name = str(rgd.get("name", ""))
				region_name_han = str(rgd.get("name_han", ""))
				holder_id = str(rgd.get("holder_id", ""))
				holder_name = str(rgd.get("holder_name", ""))
				break

	var tile_qi: Dictionary = grid.tile_qi(tx, ty)
	var density: float = float(tile_qi.get("density", 0.0))
	var danger: int = int(tile_qi.get("danger", 0))
	var shares_map: Dictionary = Dictionary(tile_qi.get("shares", {})).duplicate(true)
	var variants_map: Dictionary = {}
	for vk in Dictionary(tile_qi.get("variants", {})):
		var vv: float = float(tile_qi["variants"][vk])
		if vv > 0.0:
			variants_map[str(vk)] = vv

	var density_breakdown: Dictionary = {"base": density, "total": density, "lines": [], "cap": INF, "cap_lift": 0.0}
	var land_match_val: float = 0.0
	var land_match_lines: Array = []
	var player_elements := PackedStringArray()
	if s.player != null:
		var lc: LinhCan = s.player.linh_can
		if lc != null:
			for el in lc.elements:
				var es: String = str(el)
				if es != "" and not player_elements.has(es):
					player_elements.append(es)
			for vl in lc.variants:
				var vs: String = str(vl)
				if vs != "" and not player_elements.has(vs):
					player_elements.append(vs)
		if not tile_qi.is_empty():
			var lm: Breakdown = LandQi.land_match(s.player, s.gd, tile_qi)
			land_match_val = float(lm.total)
			var raw_lm: PackedStringArray = lm.lines()
			for idx in range(1, raw_lm.size()):
				var ln: String = str(raw_lm[idx]).strip_edges()
				if ln != "":
					land_match_lines.append(ln)

	var known_places_here: Array = []
	if s.db != null:
		for kp in known_places(s):
			if kp is Dictionary:
				var kpd: Dictionary = kp as Dictionary
				var pt: Array = Array(kpd.get("tile", []))
				if pt.size() >= 2 and int(pt[0]) == tx and int(pt[1]) == ty:
					known_places_here.append({"id": str(kpd.get("id", "")), "name": str(kpd.get("name", ""))})

	return {
		"tile": [tx, ty],
		"main_biome_id": main_biome_id,
		"biome": biome_key,
		"biome_mix": biome_mix,
		"is_water": is_water,
		"elevation_m": elevation_m,
		"temp_c": temp_c,
		"rain_mm": rain_mm,
		"road": road_v,
		"feature_bits": feature_bits,
		"features": features,
		"climate_band": climate_band,
		"elevation_band": elevation_band,
		"has_river": has_river,
		"has_road": has_road,
		"is_coastal": is_coastal,
		"province_id": province_id,
		"province_development": province_development,
		"province_coast": province_coast,
		"province_main_good": province_main_good,
		"dev_tier": dev_tier,
		"good_hint": good_hint,
		"art_context": art_context,
		"region_grid_id": region_grid_id,
		"region_id": region_id,
		"region_name": region_name,
		"region_name_han": region_name_han,
		"holder_id": holder_id,
		"holder_name": holder_name,
		"tile_qi": tile_qi.duplicate(true),
		"density": density,
		"danger": danger,
		"shares_map": shares_map,
		"variants_map": variants_map,
		"density_breakdown": density_breakdown,
		"land_match": land_match_val,
		"land_match_lines": land_match_lines,
		"player_elements": player_elements,
		"known_places_here": known_places_here,
	}


## The regions for the map's names and the political map (art bible 7.14; hud.md Map zoom and the political map):
## [{id, name, name_han, centre: [x, y] tile, grid_id (the grid's REGN value), holder_id, holder_key, and holder_name
## (the holding great sect, "" when none)}], every region: names and great sects' holdings are common knowledge
## (travel-map.md rule 14).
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


## Pure read-only, cached Economy & Trade Map Lens DTO (ADR-0006, `< 8 ms`, zero `net_arbitrage_view()`,
## zero DB writes, zero RNG). Delegates to [_QueryEconomy.economy_trade_lens].
static func economy_trade_lens(s: GameSession) -> Dictionary:
	return _QueryEconomy.economy_trade_lens(s)


## Provinces Stage 8: what the player could fund in province [param province_id] for their sect now (its candidates
## there: kind, name, level, cost, repair, the player's purse against it). [] with no sect or nothing to order. A copy.
static func province_orders(s: GameSession, province_id: int) -> Array:
	return _QueryEconomy.province_orders(s, province_id)


static func _as_dict(v: Variant) -> Dictionary:
	return _QCommon.as_dict(v)


static func _abode_price(gd: GameData, id: String, level: int, g: int) -> Dictionary:
	return _QCommon.abode_price(gd, id, level, g)


const _L10N_PROVIDER_META: StringName = &"_game_query_l10n_provider"


## Registers a UI [Loc]-compatible object ([code]resolve_data[/code] / [code]load_overlay_document[/code])
## via weak reference so pure-read queries such as [method place_lore] can apply active-locale Tier-2
## overlays without gameplay importing UI or touching [FileAccess] (ADR-0006, ADR-0010, ADR-0012).
static func register_l10n_provider(loc: Object) -> void:
	if loc != null:
		Engine.set_meta(_L10N_PROVIDER_META, weakref(loc))
	elif Engine.has_meta(_L10N_PROVIDER_META):
		Engine.remove_meta(_L10N_PROVIDER_META)


static func _active_l10n_provider(loc: Variant) -> Object:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		return loc as Object
	if not Engine.has_meta(_L10N_PROVIDER_META):
		return null
	var ref_v: Variant = Engine.get_meta(_L10N_PROVIDER_META, null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"resolve_data"):
			return inst as Object
	return null


static func _famous_site_slug(raw: String) -> String:
	var folded: String = TextNorm.fold(raw.strip_edges())
	var out: String = ""
	var prev_us: bool = false
	for i in folded.length():
		var ch: String = folded.substr(i, 1)
		var is_alnum: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if is_alnum:
			out += ch
			prev_us = false
		elif not prev_us and out != "":
			out += "_"
			prev_us = true
	return out.trim_suffix("_")


class _SafeChronicleL10nProxy extends RefCounted:
	var _inner: Object = null

	func _init(inner: Object) -> void:
		_inner = inner

	func t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
		return GameQuery._resolve_event_text_key_ro(_inner, key, params, ctx)


static func _substitute_l10n_tokens_ro(provider: Object, tpl: String, params: Dictionary) -> String:
	if tpl == "":
		return ""
	var out: String = tpl
	if not params.is_empty():
		if provider != null and provider.has_method(&"substitute_tokens"):
			out = str(provider.call(&"substitute_tokens", tpl, params))
		else:
			for pk in params:
				out = out.replace("{%s}" % str(pk), str(params[pk]))
	out = out.strip_edges()
	if out.contains("{") or out.contains("}"):
		return ""
	return out


## Quietly resolves a chronicle or ripple event [param key] without emitting `[MISSING:...]`
## warnings: checks Tier-1 `.po` via `has_key()` first, then Tier-2 3-part `<domain>.<id>.<field>`
## overlays (e.g. `npc_emergent_arcs.<stage_id>.headline`) and `world_generation` overlays via
## `resolve_optional_data()`.
static func _storyteller_preset_label_ro(provider: Object, preset_id: String, is_en: bool) -> String:
	var pid: String = preset_id.strip_edges().to_lower()
	if pid == "":
		return ""
	var hit: String = _resolve_provider_opt_field(provider, "observer_mode", "preset_" + pid, "name")
	if hit != "":
		return hit
	const PRESET_FB := {
		"standard": {"en": "Standard", "vi": "Chuẩn Mực"},
		"peaceful_dao": {"en": "Peaceful Dao", "vi": "Thái Bình Đạo"},
		"turbulent_jianghu": {"en": "Turbulent Jianghu", "vi": "Giang Hồ Loạn Thế"},
		"cataclysmic_chaos": {"en": "Cataclysmic Chaos", "vi": "Đại Kiếp Hỗn Loạn"},
		"custom": {"en": "Custom", "vi": "Tùy Chỉnh"},
	}
	var entry: Variant = PRESET_FB.get(pid, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", pid))
	return preset_id


static func _localize_tie_end_reason_ro(provider: Object, raw_reason: String, is_en: bool) -> String:
	var clean: String = raw_reason.strip_edges().to_lower()
	if clean == "":
		return ""
	var rkey: String = "history.tie_end_reason." + clean
	if provider != null and provider.has_method(&"t"):
		var has_k: bool = bool(provider.call(&"has_key", rkey)) if provider.has_method(&"has_key") else true
		if has_k:
			var hit: String = str(provider.call(&"t", rkey)).strip_edges()
			if hit != "" and hit != rkey and not hit.begins_with("[MISSING:"):
				return hit
	const FB := {
		"avenged": {"en": "vengeance fulfilled", "vi": "đại thù được báo"},
		"slain": {"en": "slain in battle", "vi": "bị sát hại"},
		"target_died": {"en": "rival passed away", "vi": "đối phương qua đời"},
		"holder_died": {"en": "grudge-bearer passed away", "vi": "người giữ oán qua đời"},
		"partner_died": {"en": "partner passed away", "vi": "một bên qua đời"},
		"died": {"en": "passed away", "vi": "qua đời"},
		"natural_death": {"en": "natural passing", "vi": "thọ chung chính tẩm"},
		"faded": {"en": "faded with time", "vi": "phai nhạt theo năm tháng"},
		"replaced": {"en": "superseded by a new bond", "vi": "được thay thế bằng duyên mới"},
		"cancelled": {"en": "cancelled", "vi": "đã hủy bỏ"},
		"evicted": {"en": "drifted apart", "vi": "dần xa cách"},
		"betrayed": {"en": "severed by betrayal", "vi": "tan vỡ vì phản bội"},
		"repaid": {"en": "repaid in full", "vi": "đã hoàn trả"},
		"called_in": {"en": "favour settled", "vi": "ân tình đã thanh toán"},
		"parted": {"en": "parted ways", "vi": "đôi bên chia lìa"},
		"divine_clear": {"en": "dissolved by heavenly decree", "vi": "thiên đạo xóa bỏ"},
		"expelled": {"en": "expelled from the sect", "vi": "bị trục xuất khỏi tông môn"},
		"dissolved": {"en": "dissolved", "vi": "đã giải tán"},
	}
	var entry: Variant = FB.get(clean, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", clean))
	return clean.replace("_", " ")


static func _localize_tie_part_ro(provider: Object, raw_part: String, is_en: bool) -> String:
	var clean: String = raw_part.strip_edges().to_lower()
	var colon: int = clean.find(":")
	if colon >= 0:
		clean = clean.substr(0, colon)
	if clean == "":
		return ""
	var pkey: String = "history.tie_part." + clean
	if provider != null and provider.has_method(&"t"):
		var has_k: bool = bool(provider.call(&"has_key", pkey)) if provider.has_method(&"has_key") else true
		if has_k:
			var hit: String = str(provider.call(&"t", pkey)).strip_edges()
			if hit != "" and hit != pkey and not hit.begins_with("[MISSING:"):
				return hit
	const FB := {
		"kin": {"en": "kinship", "vi": "huyết thân"},
		"su_do": {"en": "master and disciple", "vi": "sư đồ"},
		"ket_nghia": {"en": "sworn kinship", "vi": "kết nghĩa"},
		"dao_lu": {"en": "Dao companionship", "vi": "đạo lữ"},
		"companion": {"en": "companionship", "vi": "đồng hành"},
		"friend": {"en": "friendship", "vi": "bằng hữu"},
		"rival": {"en": "rivalry", "vi": "kình địch"},
		"enmity": {"en": "enmity", "vi": "hiềm khích"},
		"debt": {"en": "debt of gratitude", "vi": "ân nợ"},
		"feud": {"en": "blood feud", "vi": "huyết thù"},
	}
	var entry: Variant = FB.get(clean, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", clean))
	return clean.replace("_", " ")


static func _resolve_event_text_key_ro(
	provider: Object, key: String, params: Dictionary = {}, ctx: String = ""
) -> String:
	if provider == null or key == "":
		return ""
	var eff_key: String = key
	var eff_params: Dictionary = params
	var is_en_p: bool = _is_god_l10n_en(provider, {})
	var loc_code_p: String = "en" if is_en_p else "vi"
	if params.has("item") and str(params.get("item", "")).strip_edges() != "":
		var raw_it_p: String = str(params.get("item", "")).strip_edges()
		var nk_p: String = str(params.get("named_key", "")).strip_edges()
		var loc_it_p: String = ItemFactory.localize_item_name(raw_it_p, provider, loc_code_p, nk_p)
		if loc_it_p != "" and loc_it_p != raw_it_p:
			eff_params = params.duplicate()
			eff_params["item"] = loc_it_p
	if key == "history.sect_war_compact_enforce" or key == "history.sect_war_declared":
		var s1_ce: String = str(eff_params.get("s1", "")).strip_edges()
		var s2_ce: String = str(eff_params.get("s2", "")).strip_edges()
		if s1_ce != "" and s2_ce != "":
			var war_k_ce: String = "compact_enforce" if key == "history.sect_war_compact_enforce" else "default"
			var ce_eid: String = "sect_war_%s:%s:%s:%s" % [war_k_ce, s1_ce, s2_ce, str(eff_params.get("war_ordinal", 1))]
			var ce_composed: String = ProseComposer.compose_for_locale(
				provider, "war_declared", {"kind": war_k_ce, "sect": s1_ce, "other_sect": s2_ce}, ce_eid, loc_code_p
			)
			if ce_composed != "":
				return ce_composed
	if key == "history.era_dao_congress":
		var cong_s: String = str(eff_params.get("sect", "")).strip_edges()
		var cong_p: String = str(eff_params.get("place", "")).strip_edges()
		if cong_s != "" and (cong_p == "" or TextNorm.fold(cong_p) == TextNorm.fold(cong_s)):
			eff_key = "history.era_dao_congress_seat"
			eff_params = eff_params.duplicate()
			eff_params["place"] = "its mountain gate" if is_en_p else "sơn môn"
	if is_en_p and eff_params.has("place"):
		var raw_pl_p: String = str(eff_params.get("place", "")).strip_edges()
		var loc_pl_p: String = ProseComposer.localize_dynamic_place_name(raw_pl_p, true)
		if loc_pl_p != "" and loc_pl_p != raw_pl_p:
			eff_params = eff_params.duplicate()
			eff_params["place"] = loc_pl_p
	if is_en_p and eff_params.has("realm"):
		var raw_rlm_p: String = str(eff_params.get("realm", "")).strip_edges()
		var loc_rlm_p: String = _QueryChronicle.localize_realm_string(raw_rlm_p, true)
		if loc_rlm_p != "" and loc_rlm_p != raw_rlm_p:
			eff_params = eff_params.duplicate()
			eff_params["realm"] = loc_rlm_p
	if key == "history.npc_event":
		var npc_slots: Dictionary = {
			"actor": str(eff_params.get("actor_name", eff_params.get("actor", ""))).strip_edges(),
			"target": str(eff_params.get("target_name", eff_params.get("target", ""))).strip_edges(),
			"place": str(eff_params.get("place_name", eff_params.get("place", ""))).strip_edges(),
			"title": str(eff_params.get("title", "")).strip_edges(),
			"outcome": "success" if bool(eff_params.get("success", true)) else "setback",
		}
		var npc_eid: String = "npc_ev:%s:%s:%s" % [
			str(eff_params.get("actor_id", "")),
			str(eff_params.get("template_id", "")),
			str(eff_params.get("year", 0)),
		]
		var npc_composed: String = ProseComposer.compose_for_locale(provider, "npc_event", npc_slots, npc_eid, loc_code_p)
		if npc_composed != "":
			return npc_composed
	if key == "history.divine_set_storyteller_rules" and params.has("preset"):
		var raw_p: String = str(params.get("preset", "")).strip_edges()
		if raw_p != "":
			var loc_p: String = _storyteller_preset_label_ro(provider, raw_p, is_en_p)
			if loc_p != "" and loc_p != raw_p:
				eff_params = params.duplicate()
				eff_params["preset"] = loc_p
	elif key == "history.tie_end" or key == "history.tie_end_part":
		eff_params = params.duplicate()
		if eff_params.has("reason"):
			var raw_r: String = str(eff_params.get("reason", "")).strip_edges()
			if raw_r != "":
				if key == "history.tie_end":
					var spec_k: String = "history.tie_end." + raw_r.to_lower()
					if provider.has_method(&"has_key") and bool(provider.call(&"has_key", spec_k)):
						eff_key = spec_k
				eff_params["reason"] = _localize_tie_end_reason_ro(provider, raw_r, is_en_p)
		if eff_params.has("part"):
			var raw_pt: String = str(eff_params.get("part", "")).strip_edges()
			if raw_pt != "":
				eff_params["part"] = _localize_tie_part_ro(provider, raw_pt, is_en_p)
	if provider.has_method(&"has_key"):
		var has_t1: bool = bool(provider.call(&"has_key", eff_key)) if ctx == "" else bool(provider.call(&"has_key", eff_key, ctx))
		if has_t1 and provider.has_method(&"t"):
			var hit: String = str(provider.call(&"t", eff_key, eff_params) if ctx == "" else provider.call(&"t", eff_key, eff_params, ctx))
			if not hit.is_empty() and hit != eff_key and not hit.begins_with("[MISSING:"):
				return ProseComposer.localize_inline_vi_places_en(_QueryChronicle.localize_inline_vi_realms_en(hit)) if is_en_p else hit
	else:
		var parts_chk: PackedStringArray = eff_key.split(".")
		if parts_chk.size() != 3 and provider.has_method(&"t"):
			var hit_m: String = str(provider.call(&"t", eff_key, eff_params))
			if not hit_m.is_empty() and hit_m != eff_key and not hit_m.begins_with("[MISSING:"):
				return ProseComposer.localize_inline_vi_places_en(_QueryChronicle.localize_inline_vi_realms_en(hit_m)) if is_en_p else hit_m
	var parts: PackedStringArray = eff_key.split(".")
	if parts.size() == 3 and parts[0] != "" and parts[1] != "" and parts[2] != "":
		var tpl_t2: String = _resolve_provider_opt_field(provider, parts[0], parts[1], parts[2])
		if tpl_t2 != "":
			var rendered_t2: String = _substitute_l10n_tokens_ro(provider, tpl_t2, eff_params)
			if rendered_t2 != "":
				return rendered_t2
	var tpl_wg: String = _resolve_provider_opt_field(provider, "world_generation", eff_key, "text")
	if tpl_wg != "":
		var rendered_wg: String = _substitute_l10n_tokens_ro(provider, tpl_wg, eff_params)
		if rendered_wg != "":
			return rendered_wg
	return ""


static func _resolve_provider_opt_field(provider: Object, domain: String, rec_key: String, field: String) -> String:
	if provider == null or domain == "" or rec_key == "" or field == "":
		return ""
	if provider.has_method(&"resolve_optional_data"):
		var hit: String = str(provider.call(&"resolve_optional_data", domain, rec_key, field)).strip_edges()
		if hit != "" and not hit.begins_with("[MISSING:"):
			return hit
	elif provider.has_method(&"resolve_data"):
		var hit2: String = str(provider.call(&"resolve_data", domain, rec_key, field, {}, "en")).strip_edges()
		if hit2 != "" and not hit2.begins_with("[MISSING:"):
			return hit2
	return ""


static func _famous_site_lore(gd: GameData, p: Dictionary, provider: Object) -> Dictionary:
	if gd == null or p.is_empty():
		return {}
	var raw_key: String = str(p.get("famous_site_key", "")).strip_edges()
	var clean_key: String = raw_key.substr(5) if raw_key.begins_with("site.") else raw_key
	var clean_key_slug: String = _famous_site_slug(clean_key) if clean_key != "" else ""
	var pname: String = str(p.get("name", "")).strip_edges()
	var pname_slug: String = _famous_site_slug(pname) if pname != "" else ""
	var site_rec: Dictionary = {}
	var wh: Dictionary = (
		gd.file("world_history")
		if (gd.registry != null and gd.registry.has_file("world_history"))
		else {}
	)
	var sites_v: Variant = wh.get("famous_sites", [])
	if sites_v is Array:
		for raw_f in sites_v as Array:
			if not (raw_f is Dictionary):
				continue
			var f: Dictionary = raw_f as Dictionary
			var fname: String = str(f.get("name", "")).strip_edges()
			var fkey: String = str(f.get("key", f.get("id", ""))).strip_edges()
			var fslug: String = _famous_site_slug(fname) if fname != "" else ""
			if clean_key != "":
				if (
					fkey == raw_key
					or fkey == clean_key
					or fname == clean_key
					or (clean_key_slug != "" and fslug == clean_key_slug)
				):
					site_rec = f
					break
			if site_rec.is_empty() and pname != "" and (fname == pname or (pname_slug != "" and fslug == pname_slug)):
				site_rec = f
				if clean_key == "":
					break
	var name_s: String = str(site_rec.get("name", pname)).strip_edges()
	var name_han_s: String = str(site_rec.get("name_han", p.get("name_han", ""))).strip_edges()
	var gloss_s: String = str(site_rec.get("gloss", p.get("gloss", ""))).strip_edges()
	var look_s: String = str(site_rec.get("note", p.get("look", ""))).strip_edges()
	var lore_s: String = str(site_rec.get("lore", "")).strip_edges()
	if lore_s == "":
		lore_s = str(p.get("lore", "")).strip_edges()
	var history_s: String = str(site_rec.get("history", p.get("history", ""))).strip_edges()

	if provider != null:
		var cand_keys: Array[String] = []
		for ck in [
			("site." + name_s) if name_s != "" else "",
			raw_key,
			("site." + clean_key) if clean_key != "" else "",
			clean_key,
			name_s,
		]:
			if ck != "" and not cand_keys.has(ck):
				cand_keys.append(ck)
		for dom in ["world_history", "famous_sites"]:
			var matched_key: String = ""
			for ck in cand_keys:
				var probe_lore: String = _resolve_provider_opt_field(provider, dom, ck, "lore")
				var probe_note: String = _resolve_provider_opt_field(provider, dom, ck, "note")
				var probe_look: String = _resolve_provider_opt_field(provider, dom, ck, "look")
				if probe_lore != "" or probe_note != "" or probe_look != "":
					matched_key = ck
					break
			if matched_key == "":
				continue
			var ov_name: String = _resolve_provider_opt_field(provider, dom, matched_key, "name")
			if ov_name != "":
				name_s = ov_name
			var ov_han: String = _resolve_provider_opt_field(provider, dom, matched_key, "name_han")
			if ov_han != "":
				name_han_s = ov_han
			var ov_gloss: String = _resolve_provider_opt_field(provider, dom, matched_key, "gloss")
			if ov_gloss != "":
				gloss_s = ov_gloss
			var ov_look: String = _resolve_provider_opt_field(provider, dom, matched_key, "look")
			if ov_look == "":
				ov_look = _resolve_provider_opt_field(provider, dom, matched_key, "note")
			if ov_look != "":
				look_s = ov_look
			var ov_lore: String = _resolve_provider_opt_field(provider, dom, matched_key, "lore")
			if ov_lore != "":
				lore_s = ov_lore
			var ov_hist: String = _resolve_provider_opt_field(provider, dom, matched_key, "history")
			if ov_hist != "":
				history_s = ov_hist
			break

	if name_s == "" and look_s == "" and lore_s == "" and history_s == "":
		return {}
	return {
		"look": look_s,
		"lore": lore_s,
		"history": history_s,
		"name": name_s,
		"name_han": name_han_s,
		"gloss": gloss_s,
	}


## Authored look, lore, and history for [param place_id] (`world_place_lore.json` or `world_history.json["famous_sites"]`),
## or `{}` if absent. Applies the active [Loc] Tier-2 overlay (`world_history` for famous sites; `world_place_lore` for
## continent places), falling back to the base JSON when absent or when no localization provider is active.
static func place_lore(s: GameSession, place_id: String, loc: Variant = null) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {}
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty():
		return {}
	var provider: Object = _active_l10n_provider(loc)
	if bool(p.get("famous", false)):
		var famous_out: Dictionary = _famous_site_lore(s.gd, p, provider)
		if not famous_out.is_empty():
			return famous_out
	if not p.has("continent_id"):
		return {}
	var cid: String = str(int(p.continent_id))
	var base: Dictionary = s.gd.file("world_place_lore").get("places", {}).get(cid, {}).duplicate(true)
	var cid_int: int = int(p.continent_id)
	var bm: Dictionary = _black_market_by_continent_id(s.gd, cid_int, provider)
	var feats: Array = _continent_features_for_place(s.gd, s.db, p, provider)
	if provider == null:
		if not bm.is_empty():
			base["black_market"] = bm
			base["black_market_name"] = str(bm.get("name", ""))
			base["black_market_lore"] = str(bm.get("lore", ""))
			base["black_market_opening"] = str(bm.get("opening_condition", ""))
		if not feats.is_empty():
			base["features"] = feats
		return base
	if base.is_empty():
		var ov_doc: Variant = (
			provider.call(&"load_overlay_document", "world_place_lore")
			if provider.has_method(&"load_overlay_document")
			else {}
		)
		if not (ov_doc is Dictionary) or not Dictionary((ov_doc as Dictionary).get("records", {})).has(cid):
			if bm.is_empty() and feats.is_empty():
				return {}
	for field in ["look", "lore", "history"]:
		var resolved: String = str(provider.call(&"resolve_data", "world_place_lore", cid, field, base, "en"))
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			base[field] = resolved
	if not bm.is_empty():
		base["black_market"] = bm
		base["black_market_name"] = str(bm.get("name", ""))
		base["black_market_lore"] = str(bm.get("lore", ""))
		base["black_market_opening"] = str(bm.get("opening_condition", ""))
	if not feats.is_empty():
		base["features"] = feats
	return base


## Pure read-only lookup of any continental Black Market (`Hắc Thị`) hub at [param place_id]
## from `economy.json["black_markets"]["hubs"]` (`#42 Thu Trì Thành`, `#35 Trường Vân Thành`,
## `#1064 Phù Kiều Trấn`), returning `{}` when the place has no black market.
static func black_market_for_place(s: GameSession, place_id: String, loc: Variant = null) -> Dictionary:
	if s == null or s.db == null or s.gd == null or place_id == "":
		return {}
	var p: Dictionary = s.db.get_record("places", place_id)
	if p.is_empty() or not p.has("continent_id"):
		return {}
	return _black_market_by_continent_id(s.gd, int(p.get("continent_id", -1)), _active_l10n_provider(loc))


## Pure read-only list of canonical continental landmarks & spirit-vein features from
## `world_continent.json["features"]` (localized via `l10n/{en,vi}/world_continent.json` when
## a localization provider is active). Pass [param region_continent_id] `>= 0` to filter by region.
static func continent_features(s: GameSession, region_continent_id: int = -1, loc: Variant = null) -> Array:
	if s == null or s.gd == null:
		return []
	var provider: Object = _active_l10n_provider(loc)
	var idx: Dictionary = _continent_features_index(s.gd, provider)
	if region_continent_id < 0:
		return (idx.get("all", []) as Array).duplicate(true)
	var out: Array = []
	for raw_f in Array(idx.get("all", [])):
		if raw_f is Dictionary and int((raw_f as Dictionary).get("region", -1)) == region_continent_id:
			out.append((raw_f as Dictionary).duplicate(true))
	return out


static func _black_markets_index(gd: GameData, provider: Object) -> Dictionary:
	return _QueryMarket.black_markets_index(gd, provider)


static func _black_market_by_continent_id(gd: GameData, continent_id: int, provider: Object) -> Dictionary:
	return _QueryMarket.black_market_by_continent_id(gd, continent_id, provider)


static func _continent_features_index(gd: GameData, provider: Object) -> Dictionary:
	return _QueryMarket.continent_features_index(gd, provider)


static func _features_for_place_from_index(idx: Dictionary, place_cid: int, region_cid: int) -> Array:
	return _QueryMarket.features_for_place_from_index(idx, place_cid, region_cid)


static func _continent_features_for_place(gd: GameData, db: WorldDB, p: Dictionary, provider: Object) -> Array:
	return _QueryMarket.continent_features_for_place(gd, db, p, provider)


## Undirected pair key for two continent place IDs (used to look up named trunk highways, mountain passes,
## and sea lanes in `world_continent.json["routes"]`).
static func _route_pair_key(cid_a: int, cid_b: int) -> String:
	return "%d:%d" % [mini(cid_a, cid_b), maxi(cid_a, cid_b)]


static func _route_kind_priority(kind: String) -> int:
	match kind:
		"trunk":
			return 0
		"lane":
			return 1
		"road":
			return 2
		_:
			return 3


## Ephemerally cached (inside `s._read_cache`, zero `static var` state per ADR-0006 / AC-GL-30) index of all
## named routes from `world_continent.json["routes"]`, localized via `Loc.resolve_optional_data("world_continent", "route.<id>", ...)`.
static func _named_routes_index(s: GameSession, provider: Object) -> Dictionary:
	var empty := {"by_pair": {}, "by_cid": {}, "all": []}
	if s == null or s.gd == null:
		return empty
	var active_loc_code: String = (
		str(provider.call(&"active_locale"))
		if (provider != null and provider.has_method(&"active_locale"))
		else ""
	)
	var routes_v: Variant = s.gd.file("world_continent").get("routes", [])
	if not (routes_v is Array):
		return empty
	var routes_arr: Array = routes_v as Array
	var cache_key: Array = [active_loc_code, int(s.gd.get_instance_id()), routes_arr.size()]
	var cached_v: Variant = s._read_cache.get("named_routes_index", null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return (cached_v as Dictionary)["data"] as Dictionary
	var by_pair := {}
	var by_cid := {}
	var all_routes: Array = []
	var can_opt: bool = provider != null and provider.has_method(&"resolve_optional_data")
	for raw_rt in routes_arr:
		if not (raw_rt is Dictionary):
			continue
		var rt: Dictionary = raw_rt as Dictionary
		var rid: String = str(rt.get("id", "")).strip_edges()
		if rid == "":
			continue
		var a_cid: int = int(rt.get("a", -1))
		var b_cid: int = int(rt.get("b", -1))
		if a_cid < 0 or b_cid < 0:
			continue
		var rec_key: String = "route." + rid
		var nm: String = str(rt.get("name", ""))
		var gloss: String = str(rt.get("gloss", ""))
		var lore: String = str(rt.get("lore", ""))
		if can_opt:
			var ov_nm: String = str(provider.call(&"resolve_optional_data", "world_continent", rec_key, "name"))
			if not ov_nm.is_empty():
				nm = ov_nm
			var ov_gl: String = str(provider.call(&"resolve_optional_data", "world_continent", rec_key, "gloss"))
			if not ov_gl.is_empty():
				gloss = ov_gl
			var ov_lr: String = str(provider.call(&"resolve_optional_data", "world_continent", rec_key, "lore"))
			if not ov_lr.is_empty():
				lore = ov_lr
		var entry := {
			"id": rid,
			"name": nm,
			"name_han": str(rt.get("name_han", "")),
			"gloss": gloss,
			"lore": lore,
			"kind": str(rt.get("kind", "")),
			"a": a_cid,
			"b": b_cid,
			"km": float(rt.get("km", 0.0)),
		}
		by_pair[_route_pair_key(a_cid, b_cid)] = entry
		for cid in [a_cid, b_cid]:
			if not by_cid.has(cid):
				by_cid[cid] = []
			(by_cid[cid] as Array).append(entry)
		all_routes.append(entry)
	for cid in by_cid:
		var lst: Array = by_cid[cid] as Array
		lst.sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				var px: int = _route_kind_priority(str(x.get("kind", "")))
				var py: int = _route_kind_priority(str(y.get("kind", "")))
				if px != py:
					return px < py
				return str(x.get("id", "")) < str(y.get("id", ""))
		)
	var idx := {"by_pair": by_pair, "by_cid": by_cid, "all": all_routes}
	s.cache_put("named_routes_index", {"key": cache_key, "data": idx})
	return idx


static func _named_routes_for_place(idx: Dictionary, place_cid: int, direct_rt: Dictionary, limit: int = 2) -> Array:
	var out: Array = []
	if place_cid < 0:
		return out
	var seen := {}
	var dr_id: String = str(direct_rt.get("id", "")).strip_edges()
	if dr_id != "":
		seen[dr_id] = true
		out.append(direct_rt.duplicate(true))
	var by_cid: Dictionary = idx.get("by_cid", {}) as Dictionary
	if by_cid.has(place_cid):
		for raw_rt in by_cid[place_cid] as Array:
			if limit > 0 and out.size() >= limit:
				break
			if not (raw_rt is Dictionary):
				continue
			var rt: Dictionary = raw_rt as Dictionary
			var rid: String = str(rt.get("id", "")).strip_edges()
			if rid == "" or seen.has(rid):
				continue
			seen[rid] = true
			out.append(rt.duplicate(true))
	return out


## Pure read-only list of all canonical named trunk highways, mountain passes, and sea lanes from
## `world_continent.json["routes"]` (localized via `l10n/{en,vi}/world_continent.json` `"route.<id>"`).
static func named_routes(s: GameSession, loc: Variant = null) -> Array:
	if s == null or s.gd == null:
		return []
	var idx: Dictionary = _named_routes_index(s, _active_l10n_provider(loc))
	return (idx.get("all", []) as Array).duplicate(true)


## Pure read-only lookup of the localized named route directly connecting continent place IDs
## [param cid_a] and [param cid_b], or `{}` if no named route connects them directly.
static func named_route_between(s: GameSession, cid_a: int, cid_b: int, loc: Variant = null) -> Dictionary:
	if s == null or s.gd == null or cid_a < 0 or cid_b < 0 or cid_a == cid_b:
		return {}
	var idx: Dictionary = _named_routes_index(s, _active_l10n_provider(loc))
	var by_pair: Dictionary = idx.get("by_pair", {}) as Dictionary
	var key: String = _route_pair_key(cid_a, cid_b)
	return (by_pair[key] as Dictionary).duplicate(true) if by_pair.has(key) else {}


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
	var sect: Dictionary = s.db.get_record("sects", c.sect_id) if s.db != null else {}
	var layer: int = Ladder.layer_of_level(gd, c.level)
	lines.append(
		(
			"%s — %s L%d%s%s"
			% [
				c.name,
				gd.realm_label(c.realm_index, c.stage),
				c.level,
				" (tầng %d)" % layer if layer > 0 else "",
				"" if c.alive else " (đã mất)"
			]
		)
	)
	var rank_txt: String = (
		(" (%s)" % s.sect_members.rank_name(c.sect_rank)) if (s.sect_members != null and c.sect_rank != "") else ""
	)
	(
		lines
		. append(
			(
				" Tuổi %d / %d · Xuất thân %s · Tông môn %s%s · %s"
				% [
					int(c.age),
					int(life),
					str(gd.origin(c.origin).get("name", c.origin)),
					str(sect.get("name", "—")),
					rank_txt,
					"Thiên Định (achievements on)" if c.birth_mode == "thien_dinh" else "Tự Định (casual)",
				]
			)
		)
	)
	lines.append(
		(
			" ROOT [linh căn]  %s — curve row %d, now x%.2f vs a single root"
			% [c.linh_can.tier_name(gd), c.linh_can.n_eff(gd), CultivationRules.curve_factor(c, gd)]
		)
	)
	for e in gd.element_cycle():
		var p: float = c.linh_can.purity(e)
		lines.append(
			"   %-4s %s" % [gd.element_name(e), ("%s %s" % [LinhCan.fmt(p), gd.grade_name(p)]) if p > 0.0 else "—"]
		)
	for def in gd.variant_defs():
		if c.linh_can.variants.has(def.id):
			var line_txt: PackedStringArray = []
			for l in c.linh_can.variant_lines(gd, str(def.id)):
				line_txt.append(gd.format_mod(str(l.stat), float(l.value)))
			lines.append(
				(
					"   %s %s (%s) %s"
					% [
						gd.element_label(str(def.id)),
						LinhCan.fmt(c.linh_can.purity(str(def.id))),
						str(def.get("origin", "")),
						", ".join(line_txt)
					]
				)
			)
	var tp_parts: PackedStringArray = []
	for def in gd.thien_phu_defs():
		var v: float = sh.effective(def.id, c)
		tp_parts.append("%s %d (%s)" % [str(def.name), int(v), gd.grade_name(v)])
	lines.append(" THIÊN PHÚ  " + " · ".join(tp_parts))
	var kh: float = CharacterRules.khi_huyet_max(c, gd, sh).total
	lines.append(
		(
			" TRẠNG THÁI  Linh lực %.0f · Thần thức %.0f · Khí huyết %.0f/%.0f"
			% [CharacterRules.linh_luc(c, gd, sh).total, CharacterRules.than_thuc(c, gd, sh).total, kh * c.vitality, kh]
		)
	)
	lines.append(
		(
			"             Đan độc %.0f (pills -%d%%) · Tâm ma %.0f (backlash %.0f%%) · Linh thạch %d"
			% [c.dan_doc, int(c.dan_doc), c.tam_ma, CultivationRules.backlash_chance(c, gd, sh).total, c.linh_thach]
		)
	)
	var loc: Dictionary = s.db.get_record("places", c.location_id) if s.db != null else {}
	lines.append(
		(
			" CÔNG PHÁP   %s · tu vi %.1f per season here"
			% [
				str(CongPhap.speed_factor(c, gd).label),
				(
					CultivationRules
					. rate_per_season(
						c,
						gd,
						s.db,
						sh,
						LandQi.effective_base_density(loc),
						false,
						loc.get("qi", {}),
						c.location_id,
						LandQi.divine_mult(loc)
					)
					. total
				)
			]
		)
	)
	var skills: PackedStringArray = []
	for k in c.skills.keys():
		skills.append("%s level %d" % [str(k), int(Dictionary(c.skills[k]).get("level", 0))])
	lines.append(" ĐẠO NGHỆ    %s" % (", ".join(skills) if not skills.is_empty() else "none yet"))
	var power: Dictionary = CombatPower.compute(c, gd, s.db, sh)
	lines.append(
		(
			" CHIẾN LỰC   %.0f = offense %.0f + defense %.0f · extra slots %d/%d"
			% [
				float(power.total),
				float(power.offense),
				float(power.defense),
				int(power.extra_used),
				int(power.extra_limit)
			]
		)
	)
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
	if s == null or s.db == null or s.gd == null or person_id == "":
		return {}
	var p: Dictionary = s.db.peek_record("people", person_id)
	if p.is_empty():
		return {}
	var gd: GameData = s.gd
	var c := Character.from_dict(p.duplicate(true))
	var sh: StatSheet = s.builds.sheet_of(c) if s.builds != null else null
	var sect: Dictionary = s.db.get_record("sects", str(p.get("sect_id", "")))
	var at: Dictionary = s.db.get_record("places", str(p.get("location_id", "")))
	var att: int = int(p.get("attitude", 0))
	var out := {
		"id": person_id,
		"name": str(p.get("name", "")),
		"gender": str(p.get("gender", "")),
		"age": float(p.get("age", 0.0)),
		"portrait": portrait_of(s, p),
		"alive": bool(p.get("alive", true)),
		"death_cause": str(p.get("death_cause", "")),
		"is_beast": bool(p.get("is_beast", false)),
		"is_player": bool(p.get("is_player", false)),
		"met": bool(p.get("met_player", false)),
		"realm_index": int(p.get("realm_index", 0)),
		"realm_label": gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
		"level": int(p.get("level", 1)),
		"archetype": str(gd.archetype(str(p.get("archetype", ""))).get("name", p.get("archetype", ""))),
		"sect": str(sect.get("name", "")),
		"sect_id": str(p.get("sect_id", "")),
		"sect_rank": str(p.get("sect_rank", "")),
		"authored_rank": str(p.get("authored_rank", "")).strip_edges(),
		"rank_key": SectMembers.effective_rank_key(p, sect),
		"rank":
		(
			SectMembers.display_rank_for(gd, p, sect)
			if SectMembers.effective_rank_key(p, sect) != ""
			else ""
		),
		"attitude": att,
		"band": attitude_band(gd, att),
		"power": str(s.power_of_person(person_id).get("text", "")),
		"linh_can": c.linh_can.describe(gd) if c.linh_can != null else "",
		"place_id": str(p.get("location_id", "")),
		"place": str(at.get("name", "")),
		"here": s.player != null and str(p.get("location_id", "")) == str(s.player.location_id),
		"home": str(s.db.get_record("places", str(p.get("home_id", ""))).get("name", "")),
		"stats": [],
		"techniques": [],
		"traits": traits_view(gd, p.get("npc_traits", {})),
		"ties": [],
		"history": [],
		"talents": [],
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
		var slot: String = (
			"main"
			if str(key) == str(p.get("main_tech", ""))
			else (
				"second"
				if str(key) == str(p.get("second_tech", ""))
				else ("art" if Array(p.get("aux_tech", [])).has(key) else "")
			)
		)
		out.techniques.append(
			{
				"name": str((e.get("def", {}) as Dictionary).get("name", key)),
				"slot": slot,
				"layer": int(e.get("layer", 0)),
				"layers": int((e.get("def", {}) as Dictionary).get("layers", 0))
			}
		)
	out.techniques.sort_custom(
		func(a, b): return ["main", "second", "art", ""].find(a.slot) < ["main", "second", "art", ""].find(b.slot)
	)
	var mine: Array = []
	var other: Array = []
	var player_id: String = str(s.player.id) if s.player != null else ""
	for raw_t in s.db.ties_of_any(person_id):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		if str(t.a) != person_id and str(t.b) != person_id:
			continue
		var partner: String = str(t.b) if str(t.a) == person_id else str(t.a)
		var kinds: Array = []
		for k in t.get("pin", {}) as Dictionary:
			kinds.append(
				"master" if k == "su_do" and str(t.pin.su_do) == partner else ("disciple" if k == "su_do" else str(k))
			)
		if not (t.get("feud", {}) as Dictionary).is_empty():
			kinds.append("feud")
		if not (t.get("soft", {}) as Dictionary).is_empty():
			kinds.append(str(t.soft.get("kind", "")))
		if not (t.get("debt", {}) as Dictionary).is_empty():
			kinds.append("debt")
		if kinds.is_empty():
			continue
		var prec: Dictionary = s.db.peek_record("people", partner)
		var row := {
			"partner_id": partner,
			"partner": str(prec.get("name", partner)),
			"kinds": kinds,
			"portrait": portrait_of(s, prec) if not prec.is_empty() else {}
		}
		(mine if (player_id != "" and partner == player_id) else other).append(row)
	out.ties = mine + other
	for e in s.db.events_of(person_id):
		out.history.append(str(e.get("text", "")))
	if s.player != null and s.interactions != null and not bool(out.is_player) and bool(out.alive) and not bool(out.is_beast):
		var pv: Dictionary = person_verbs(s, person_id)
		out["verbs"] = pv
		out["loans"] = Array(pv.get("open_loans", [])).duplicate(true)
		out["flags"] = Array(pv.get("flags", [])).duplicate(true)
	else:
		out["verbs"] = {}
		out["loans"] = []
		out["flags"] = []
	out["agency_readout"] = _build_agency_readout(s, p)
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
	var max_int: int = (
		int(InteractionRules.knobs(s.gd).get("interactions_per_person_per_season", 2))
		if s != null and s.gd != null
		else 2
	)
	var empty_out := {
		"groups":
		[
			{"id": "social", "label": "Social", "verbs": []},
			{"id": "favour", "label": "Favours", "verbs": []},
			{"id": "conflict", "label": "Conflict", "verbs": []},
			{"id": "bond", "label": "Bonds", "verbs": []},
		],
		"interactions_used": 0,
		"interactions_max": max_int,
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
	if (
		npc.is_empty()
		or not bool(npc.get("alive", false))
		or bool(npc.get("is_player", false))
		or bool(npc.get("is_beast", false))
	):
		return empty_out

	var sh: StatSheet = s.sheet()
	var season_now: int = s.season_index()
	var year_now: int = s.year
	var by_group := {"social": [], "favour": [], "conflict": [], "bond": []}
	for raw_v in s.interactions.list_verbs(
		s.player, sh, person_id, season_now, year_now, s.season_time_used, s.has_pending_event(), s.knowledge
	):
		if raw_v is Dictionary:
			var vc: Dictionary = (raw_v as Dictionary).duplicate(true)
			var gkey: String = str(vc.get("group", "social"))
			(by_group[gkey if by_group.has(gkey) else "social"] as Array).append(vc)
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
	var icon_cache: Dictionary = _icon_cache(s)
	var mkt: Market = s.market if s.market != null else Market.new(s.gd, s.db, s.items)
	for it in s.db.items_of(s.player.id):
		var iid: String = str(it.get("id", ""))
		var vchk: Dictionary = mkt.validate_npc_outbound(s.player, s.player.location_id, iid)
		if not bool(vchk.ok):
			continue
		var val: int = maxi(0, s.items.value_of(it)) if s.items != null else int(it.get("value", 0))
		var rar: int = ItemRarity.of(s.gd, it)
		var is_nat: bool = bool(vchk.get("is_natal", false))
		var it_kind: String = str(it.get("kind", ""))
		var it_icon: String = item_icon(it, icon_cache)
		var it_named: String = str(it.get("named", "")).strip_edges()
		var it_art_missing: bool = it_named != "" and it_icon == ""
		giftable.append(
			{
				"id": iid,
				"name": str(it.get("name", iid)),
				"kind": it_kind,
				"icon": it_icon,
				"named": it_named,
				"expected_art_missing": it_art_missing,
				"value": val,
				"rarity": rar,
				"is_natal": is_nat,
				"predicted_delta": InteractionRules.gift_delta(s.gd, val, npc, pr, n_gift)
			}
		)
		if s.market != null:
			var hp: Dictionary = InteractionRules.haggle_prices(
				s.gd,
				s.market.buy_price(s.player, sh, it, s.player.location_id),
				s.market.sell_price(s.player, sh, it, s.player.location_id),
				haggled
			)
			sellable.append(
				{
					"id": iid,
					"name": str(it.get("name", iid)),
					"kind": it_kind,
					"icon": it_icon,
					"named": it_named,
					"expected_art_missing": it_art_missing,
					"sell_price": int(hp.sell),
					"rarity": rar,
					"is_natal": is_nat
				}
			)

	var gift_presets: Array = [50, 100, 300].map(
		func(amt): return {"stones": amt, "delta": InteractionRules.gift_delta(s.gd, amt, npc, pr, n_gift)}
	)
	var manuals: Array = InteractionRules.teachable_manuals(s.gd, npc, s.player).map(
		func(m): return {"tech_id": str(m.tech_id), "name": str(m.name), "layer": int(m.layer)}
	)
	var tr_raw: Dictionary = Market.filter_npc_trade_offer(npc, InteractionRules.trade_items_for(s.gd, s.db, npc))
	var tr_shown: Array = []
	for it in Array(tr_raw.get("shown", [])):
		var price: int = int(it.get("value", 1))
		if s.market != null:
			price = int(
				(
					InteractionRules
					. haggle_prices(
						s.gd,
						s.market.buy_price(s.player, sh, it, s.player.location_id),
						s.market.sell_price(s.player, sh, it, s.player.location_id),
						haggled
					)
					. buy
				)
			)
		var tr_icon: String = item_icon(it, icon_cache)
		var tr_named: String = str(it.get("named", "")).strip_edges()
		tr_shown.append(
			{
				"id": str(it.get("id", "")),
				"name": str(it.get("name", "")),
				"kind": str(it.get("kind", "")),
				"icon": tr_icon,
				"named": tr_named,
				"expected_art_missing": tr_named != "" and tr_icon == "",
				"price": price,
				"rarity": ItemRarity.of(s.gd, it)
			}
		)
	var tr_locked: Array = []
	for lk in Array(tr_raw.get("locked", [])):
		var lit: Dictionary = lk.item
		var lk_icon: String = item_icon(lit, icon_cache)
		var lk_named: String = str(lit.get("named", "")).strip_edges()
		tr_locked.append(
			{
				"id": str(lit.get("id", "")),
				"name": str(lit.get("name", "")),
				"kind": str(lit.get("kind", "")),
				"icon": lk_icon,
				"named": lk_named,
				"expected_art_missing": lk_named != "" and lk_icon == "",
				"band_needed": str(lk.band_needed),
				"rarity": ItemRarity.of(s.gd, lit)
			}
		)
	var next_evict: Dictionary = {}
	if Ties.enabled(s.gd):
		var rel: Dictionary = relationships(s)
		if rel.get("next_evict") is Dictionary:
			next_evict = (rel.next_evict as Dictionary).duplicate(true)

	return {
		"groups": groups,
		"interactions_used": s.interactions.interactions_used_this_season(person_id, season_now),
		"interactions_max": max_int,
		"season_time_used": float(fy.used),
		"season_time_left": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"player_stones": s.player.linh_thach,
		"npc_stones": maxi(0, int(floorf(s.db.peek_purse(person_id)))),
		"giftable_items": giftable,
		"gift_presets": gift_presets,
		"teachable_manuals": manuals,
		"player_sellable": sellable,
		"open_loans": _open_loans_for(s.db, s.player.id, person_id, season_now),
		"flags": _interaction_flag_rows(flags_dict, season_now),
		"trade_preview":
		{"shown": tr_shown, "locked": tr_locked, "band": str(tr_raw.get("band", "neutral")), "haggled": haggled},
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
		var sid: String = str(rec.get("id", ""))
		if (
			bool(rec.get("alive", true))
			and sid != ""
			and sid != s.player.id
			and not seen.has(sid)
			and not bool(rec.get("is_player", false))
			and not bool(rec.get("is_beast", false))
			and bool(rec.get("met_player", false))
		):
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
		(
			out
			. append(
				{
					"id": str(sid),
					"name": str(p.get("name", sid)),
					"alive": bool(p.get("alive", true)),
					"realm_index": int(p.get("realm_index", 0)),
					"realm_label": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
					"attitude": att,
					"band": InteractionRules.attitude_band(s.gd, att),
					"place_id": pid_place,
					"place": str(s.db.get_record("places", pid_place).get("name", "")),
					"here": pid_place == here_id,
					"open_loans": _open_loans_for(s.db, s.player.id, str(sid), season_now),
					"flags": _interaction_flag_rows(InteractionRules.npc_flags(p), season_now),
				}
			)
		)
	out.sort_custom(
		func(a, b):
			if bool(a.alive) != bool(b.alive):
				return bool(a.alive)
			if bool(a.here) != bool(b.here):
				return bool(a.here)
			return int(a.attitude) > int(b.attitude) if int(a.attitude) != int(b.attitude) else str(a.id) < str(b.id)
	)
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
		if (
			(typeof(v) == TYPE_BOOL and not bool(v))
			or (ks == "clan_invoked" and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and int(v) <= season_now)
			or (ks == "haggled_season" and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and int(v) != season_now)
		):
			continue
		out.append({"key": ks, "value": v, "label": str(LABELS.get(ks, ks.replace("_", " ").capitalize()))})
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
	if s == null or s.db == null or s.gd == null:
		return {}
	var is_me: bool = person_id == "" or (s.player != null and person_id == s.player.id)
	if is_me and s.player == null:
		return {}
	var target_pid: String = s.player.id if is_me else person_id
	var char_cache_slot: String = "character:" + target_pid
	var char_cache_key: Array = []
	var c: Character = s.player
	var sh: StatSheet = null
	var rec0: Dictionary = {}
	if is_me:
		char_cache_key = [
			s.state_revision,
			target_pid,
			true,
			s.season_index(),
			s.has_pending_event(),
			c.realm_index,
			c.level,
			c.stage,
			c.tu_vi,
			c.linh_thach,
			c.location_id,
			c.sect_id,
			c.sect_rank,
			c.vitality,
			c.dan_doc,
			c.tam_ma,
			c.equipped.size(),
			c.techniques.size(),
			c.tree_points,
			c.alive,
		]
	else:
		rec0 = s.db.peek_record("people", person_id)
		if rec0.is_empty():  # a history entry about someone no longer in the world: the window says so
			return {"gone": true, "id": person_id, "is_player": false}
		if s.builds == null:
			return {}
		char_cache_key = [
			s.state_revision,
			target_pid,
			false,
			s.season_index(),
			s.has_pending_event(),
			int(rec0.get("realm_index", 0)),
			int(rec0.get("level", 0)),
			int(rec0.get("stage", 0)),
			bool(rec0.get("alive", true)),
			str(rec0.get("location_id", "")),
			str(rec0.get("sect_id", "")),
			int(rec0.get("attitude", 0)),
		]
	var char_hit: Variant = s.cache_get(char_cache_slot, null)
	if char_hit is Dictionary and (char_hit as Dictionary).get("key", null) == char_cache_key:
		return ((char_hit as Dictionary)["data"] as Dictionary).duplicate(true)
	if is_me:
		sh = s.sheet()
	else:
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
	var res: Dictionary = (
		resources(s)
		if is_me
		else {
			"power": int(pw.get("value", -1)),
			"power_text": str(pw.get("text", "")),
			"provisional": bool(pw.get("provisional", false)),
			"stale": bool(pw.get("stale", false)),
			"held": false,
		}
	)
	var req: float = CultivationRules.level_requirement(c, gd)
	var rate: Dictionary = breakdown(s, "rate") if is_me else {}
	var edge_on: bool = is_me and s.edge
	var has_next_gate: bool = edge_on and c.realm_index >= 0 and c.realm_index < gd.realms().size() - 1
	var cd_limit: int = ProgressionEdges.co_duyen_limit(gd, c.realm_index) if has_next_gate else 0
	var c_db_rec: Dictionary = s.db.peek_record("people", c.id) if (s.db != null and c.id != "") else {}
	var c_db_matches: bool = (
		not c_db_rec.is_empty()
		and str(c_db_rec.get("sect_id", "")) == c.sect_id
		and str(c_db_rec.get("sect_rank", "")) == c.sect_rank
	)
	var c_authored_rank: String = str(c_db_rec.get("authored_rank", "")).strip_edges() if c_db_matches else ""
	var c_eff_rank_key: String = (
		SectMembers.effective_rank_key(c_db_rec, sect)
		if c_db_matches
		else c.sect_rank
	)
	var c_rank_disp: String = (
		SectMembers.display_rank_for(gd, c_db_rec, sect)
		if c_authored_rank != ""
		else (
			s.sect_members.rank_name(c.sect_rank)
			if s.sect_members != null and c.sect_rank != ""
			else ""
		)
	)
	var out := {
		"id": c.id,
		"name": c.name,
		"alive": c.alive,
		"death_cause": c.death_cause,
		"is_player": is_me,
		"realm_index": int(c.realm_index),
		"realm_label": gd.realm_label(c.realm_index, c.stage),
		"level": c.level,
		"layer": Ladder.layer_of_level(gd, c.level),
		# the record's cast_key and born_year (Character.to_dict drops them): a named character wears their own
		# painting and starting life-stage, never a type face (fixed 2026-11-26, world-depth Stage 7 screenshots)
		"portrait": _portrait_for_character(s, c),
		"gender": c.gender,
		"traits": traits_view(gd, c.npc_traits, icon_cache),
		"sect": str(sect.get("name", "")),
		"sect_rank": c.sect_rank,
		"authored_rank": c_authored_rank,
		"rank_key": c_eff_rank_key,
		"rank": c_rank_disp,
		"age": c.age,
		"lifespan": life.total,
		"power": int(res.get("power", -1)),
		"power_text": str(res.get("power_text", "")),
		"provisional": bool(res.get("provisional", false)),
		"stale": bool(res.get("stale", false)),
		"event_waiting": s.has_pending_event(),
		"cultivation":
		{
			"tu_vi": c.tu_vi,
			"requirement": req,
			"rate": float(rate.get("total", 0.0)),
			"seasons_to_next":
			ceili((req - c.tu_vi) / float(rate.total)) if float(rate.get("total", 0.0)) > 0.0 and req > c.tu_vi else -1,
			"held": bool(res.get("held", false)),
			"top": c.realm_index >= gd.realms().size() - 1 and CultivationRules.is_capped(c, gd),
			"bottleneck": {}
		},
		"roots":
		{
			"tier": c.linh_can.tier_name(gd),
			"speed": CultivationRules.curve_factor(c, gd),
			"elements": [],
			"variants": []
		},
		"talents": [],
		"vitals": [],
		"combat": [],
		"slots": [],
		"known": [],
		"speed_label": "",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": c.tree_nodes.size(), "unspent": c.tree_points},
		"fate":
		{
			"origin": str(gd.origin(c.origin).get("name", c.origin)),
			"background": c.background,
			"birth_mode": c.birth_mode,
			"perks": [],
			"edge_on": edge_on,
			"gate_bonus_pp": ProgressionEdges.protagonist_gate_bonus(gd, c.realm_index) if has_next_gate else 0.0,
			"co_duyen_left": maxi(0, cd_limit - int(s.co_duyen_used.get(c.realm_index, 0))) if has_next_gate else 0,
			"co_duyen_limit": cd_limit,
		},
		"breakdowns": {"rate": rate, "lifespan": bd.call(life)},
	}
	var c_agency_rec: Dictionary = c_db_rec if not c_db_rec.is_empty() else {"id": c.id, "is_player": is_me}
	out["agency_readout"] = _build_agency_readout(s, c_agency_rec)
	if not is_me:
		out["person"] = person(s, c.id)
	for e in gd.element_cycle():
		var p: float = c.linh_can.purity(e)
		out.roots.elements.append(
			{
				"id": str(e),
				"name": gd.element_name(e),
				"purity": p,
				"grade": gd.grade_name(p) if p > 0.0 else "",
				"role": str(gd.element(e).get("role_desc", ""))
			}
		)
	for def in gd.variant_defs():
		if c.linh_can.variants.has(def.id):
			var parts: Array = c.linh_can.variant_lines(gd, str(def.id)).map(
				func(l): return gd.format_mod(str(l.stat), float(l.value))
			)
			out.roots.variants.append(
				{
					"id": str(def.id),
					"name": gd.element_label(str(def.id)),
					"purity": c.linh_can.purity(str(def.id)),
					"origin": str(def.get("origin", "")),
					"lines": parts
				}
			)
	for def in gd.thien_phu_defs():
		var base_v: int = c.base_stat(def.id)
		var base_g: String = gd.grade_name(float(base_v))
		var eff_v: float = sh.effective(def.id, c)
		var eff_g: String = gd.grade_name(eff_v)
		var tiers: Array = NpcTraits.talent_tier_sources(gd, {"npc_traits": c.npc_traits}, str(def.id))
		(
			out
			. talents
			. append(
				{
					"id": str(def.id),
					"name": str(def.name),
					"value": eff_v,
					"base": base_v,
					"grade": eff_g,
					"base_grade": base_g,
					"grade_display": format_talent_grade(eff_g, base_g, tiers),
					"talent_tiers": tiers,
					"bonus": int(roundf(eff_v)) - base_v,
				}
			)
		)
		out.breakdowns["talent:" + str(def.id)] = bd.call(sh.explain_thien_phu(def.id, c, def.name))
	var kh: Breakdown = CharacterRules.khi_huyet_max(c, gd, sh)
	var ll: Breakdown = CharacterRules.linh_luc(c, gd, sh)
	var tt: Breakdown = CharacterRules.than_thuc(c, gd, sh)
	var bl_db: WorldDB = null
	if is_me and s.db != null:
		var gp_bt_bl: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, s.db, c, c.location_id)
		var gp_bl_fee: int = int(gp_bt_bl.get("fee", 0)) if bool(gp_bt_bl.get("active", false)) else 0
		if bool(gp_bt_bl.get("active", false)) and (gp_bl_fee <= 0 or c.linh_thach >= gp_bl_fee):
			bl_db = s.db
	var bl: Breakdown = CultivationRules.backlash_chance(c, gd, sh, bl_db, c.location_id)
	var dd: Breakdown = CharacterRules.dan_doc_decay(c, gd, sh)
	out.breakdowns.merge(
		{
			"health": bd.call(kh),
			"linh_luc": bd.call(ll),
			"than_thuc": bd.call(tt),
			"backlash": bd.call(bl),
			"dan_doc": bd.call(dd)
		},
		true
	)
	var derived_cfg: Dictionary = Dictionary(gd.attributes().get("derived", {}))
	var vit_rec_rate: float = maxf(0.01, float(derived_cfg.get("injury_recovery_frac_per_season", 0.25)))
	var vit_rec_seasons: int = int(ceil((1.0 - c.vitality) / vit_rec_rate)) if c.vitality < 0.995 else 0
	var dd_decay_rate: float = maxf(0.1, float(dd.total))
	var dd_rec_seasons: int = int(ceil(c.dan_doc / dd_decay_rate)) if c.dan_doc > 0.05 else 0
	var tm_calm_rate: float = maxf(0.05, float(derived_cfg.get("tam_ma_natural_decay", 0.25)))
	var tm_rec_seasons: int = int(ceil(c.tam_ma / tm_calm_rate)) if c.tam_ma > 0.05 else 0
	var pill_cfg: Dictionary = Dictionary(gd.session().get("pill", {}))
	var tox_div: float = maxf(1.0, float(pill_cfg.get("toxicity_effect_divisor", 100.0)))
	var cleanse_floor: float = float(derived_cfg.get("cleanse_potency_floor", 0.3))
	var dd_immune: bool = sh.has_flag("dan_doc_no_penalty")
	var dd_potency_mult: float = 1.0 if dd_immune else maxf(0.0, 1.0 - c.dan_doc / tox_div)
	var dd_cleanse_mult: float = 1.0 if dd_immune else maxf(cleanse_floor, 1.0 - c.dan_doc / tox_div)
	var dd_penalty_pct: int = 0 if dd_immune else int(roundf((1.0 - dd_potency_mult) * 100.0))
	var dd_note: String = "immune (0% pill penalty)" if dd_immune else ("pills −%d %%" % dd_penalty_pct)
	out.vitals = [
		{"key": "health", "label": "Health (khí huyết)", "value": kh.total * c.vitality, "max": kh.total},
		{"key": "linh_luc", "label": "Linh lực", "value": ll.total},
		{"key": "than_thuc", "label": "Thần thức", "value": tt.total},
		{
			"key": "vitality",
			"label": "Vitality",
			"value": c.vitality * 100.0,
			"unit": "%",
			"recovery_seasons": vit_rec_seasons,
		},
		{
			"key": "dan_doc",
			"label": "Pill toxicity (đan độc)",
			"value": c.dan_doc,
			"note": dd_note,
			"dan_doc_immune": dd_immune,
			"pill_penalty_pct": dd_penalty_pct,
			"pill_potency_mult": snappedf(dd_potency_mult, 0.01),
			"cleanse_potency_floor": snappedf(cleanse_floor, 0.01),
			"cleanse_potency_mult": snappedf(dd_cleanse_mult, 0.01),
			"recovery_seasons": dd_rec_seasons,
		},
		{
			"key": "backlash",
			"label": "Heart demon (tâm ma)",
			"value": c.tam_ma,
			"note": "backlash %.0f %%" % bl.total,
			"recovery_seasons": tm_rec_seasons,
		},
	]
	if is_me:
		var q_pills: Array = []
		var seen_vk: Dictionary = {}
		if c.vitality < 0.99 or c.dan_doc > 0.05 or c.tam_ma > 0.05:
			for it in s.db.items_of(c.id):
				if str(it.get("kind", "")) != "pill" or bool(it.get("reserved", false)) or int(it.get("qty", 1)) <= 0:
					continue
				var tpl_p: String = str(it.get("template", ""))
				var rec_p: Dictionary = gd.recipe(tpl_p)
				var eff_p: Dictionary = Dictionary(rec_p.get("effect", {}))
				var etype_p: String = str(eff_p.get("type", ""))
				var match_vk: String = ""
				if c.vitality < 0.99 and etype_p == "heal_pct" and not seen_vk.has("vitality"):
					match_vk = "vitality"
				elif c.dan_doc > 0.05 and etype_p in ["dan_doc", "dual_cleanse"] and not seen_vk.has("dan_doc"):
					match_vk = "dan_doc"
				elif c.tam_ma > 0.05 and etype_p in ["tam_ma", "dual_cleanse"] and not seen_vk.has("backlash"):
					match_vk = "backlash"
				if match_vk != "":
					seen_vk[match_vk] = true
					q_pills.append(
						{
							"item_id": str(it.get("id", "")),
							"name": str(it.get("name", rec_p.get("name", tpl_p))),
							"vital_key": match_vk,
							"effect_type": etype_p,
							"qty": int(it.get("qty", 1)),
						}
					)
		out["quick_heal_pills"] = q_pills
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	if prof != null:
		Diagrams.compile_read(gd, s.db, c, prof, sh)  # the sheet's fighter carries its formation (reservation, arts)
		out.combat = [
			{"key": "ward_pts", "label": "Ward points", "value": prof.ward_pts},
			{"key": "ward_layer", "label": "Ward layer", "value": prof.ward_layer},
			{"key": "body_shield", "label": "Body shield share", "value": prof.body_shield},
			{"key": "block", "label": "Block", "value": prof.block},
			{"key": "evade", "label": "Evade", "value": prof.evade},
			{"key": "crit", "label": "Critical chance", "value": prof.crit},
			{"key": "crit_mult", "label": "Critical multiplier", "value": prof.crit_mult},
			{"key": "soul_res", "label": "Soul resistance", "value": prof.soul_res},
			{"key": "hregen", "label": "Health regeneration", "value": prof.hregen},
		]
		for k in prof.resist:
			out.combat.append(
				{"key": "resist:" + str(k), "label": "Resistance: " + str(k), "value": float(prof.resist[k])}
			)
	# Công pháp slots (Realms rule 14; CongPhap.set_slot): main, second (with the capability), two arts.
	var slot_rows: Array = [["main", 0, c.main_tech]]
	if c.has_capability(int(gd.cong_phap_file().second_main_capability)):
		slot_rows.append(["second", 0, c.second_tech])
	for i in c.aux_tech.size():
		slot_rows.append(["aux", i, str(c.aux_tech[i])])
	var tech_view := func(key: String) -> Dictionary:
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty():
			return {}
		var d: Dictionary = e.def
		var nxt: int = int(e.layer) + 1
		var max_l: int = int(d.get("layers", 0))
		return {
			"key": key,
			"name": str(d.get("name", key)),
			"kind": str(d.get("tech_kind", "")),
			"layer": int(e.layer),
			"layers": max_l,
			"mastery": float(e.get("mastery", 0.0)),
			"next_cost": CongPhap.layer_cost(gd, d, nxt, c.realm_index) if nxt <= max_l else -1.0,
			"gated": nxt <= max_l and CongPhap.gated(c, nxt),
			"usable": CongPhap.usable(c, d),
			"elements": Array(d.get("elements", d.get("names", []))).duplicate(),
			"id": str(d.get("tech_id", d.get("id", ""))),
			"icon": tech_icon(d, icon_cache)
		}
	for row in slot_rows:
		out.slots.append({"slot": row[0], "index": row[1], "tech": tech_view.call(str(row[2]))})
	for key in c.techniques:
		var tv: Dictionary = tech_view.call(str(key))
		tv["slotted"] = c.main_tech == key or c.second_tech == key or c.aux_tech.has(key)
		out.known.append(tv)
	var sf: Dictionary = CongPhap.speed_factor(c, gd)
	out.speed_label = "%s = x%.2f" % [sf.label, float(sf.mult)]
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
		var nat_eff: int = (
			(
				c.natal_seasons
				if c.is_player
				else (c.natal_base_seasons if c.natal_paused else BuildGenerator.natal_seasons_eff(c, now_s))
			)
			if is_natal
			else 0
		)
		var icon_path: String = item_icon(it, icon_cache)
		(
			out
			. gear
			. append(
				{
					"id": str(iid),
					"name": str(it.get("name", iid)),
					"slot": slot,
					"rarity": ItemRarity.of(gd, it),
					"text": s.items.describe(it),
					"icon": icon_path,
					"card":
					_build_item_card(
						s,
						c,
						it,
						icon_path,
						equipped_named_ids,
						art_icon_fn,
						true,
						slot,
						is_unslotted,
						is_natal,
						nat_eff,
						int(nat_eff / spy)
					),
				}
			)
		)
	for k in c.skills:
		out.crafts.append({"id": str(k), "level": int(c.skills[k].get("level", 0))})
	for pid in c.perks:
		var pk: Dictionary = ProgressionEdges.perk(gd, str(pid))
		out.fate.perks.append({"id": str(pid), "name": str(pk.get("name", pid)), "text": str(pk.get("desc", ""))})
	# The bottleneck block (canh-gioi.md UI Requirements; unified quote T1-07 / Codex P1-04 / P1-06), only at great perfection, and only the player's.
	if is_me and CultivationRules.at_great_perfection(c, gd) and c.realm_index < gd.realms().size() - 1:
		var quote: Dictionary = breakthrough_attempt_quote(s)
		var cond: Dictionary = Dictionary(quote.get("condition", {}))
		var pill_d: Dictionary = Dictionary(quote.get("pill", {}))
		var quote_copy: Dictionary = quote.duplicate(true)
		quote_copy.erase("breakdown")
		out.cultivation.bottleneck = {
			"tu_vi": c.tu_vi,
			"bar_cost": Ladder.bar_cost(gd, c.realm_index),
			"full": CultivationRules.at_bottleneck(c, gd),
			"condition": str(cond.get("text", "")),
			"condition_met": bool(cond.get("met", true)),
			"pill": str(pill_d.get("name", "")) if not pill_d.is_empty() else "",
			"pill_id": str(quote.get("pill_id", "")),
			"pill_quality": int(pill_d.get("quality", 0)) if not pill_d.is_empty() else -1,
			"talisman": "used" if c.talisman_used else ("held" if s.talisman_available() else "none"),
			"use_talisman": bool(quote.get("use_talisman", false)),
			"talisman_applied": bool(quote.get("talisman_applied", false)),
			"chance": float(quote.get("chance", 0.0)),
			"backlash": float(quote.get("backlash_after_fail", bl.total)),
			"backlash_pre_fail": float(quote.get("backlash_pre_fail", bl.total)),
			"backlash_after_fail": float(quote.get("backlash_after_fail", bl.total)),
			"projected_fail_tam_ma": float(quote.get("projected_fail_tam_ma", c.tam_ma)),
			"projected_fail_tu_vi_loss": float(quote.get("projected_fail_tu_vi_loss", 0.0)),
			"projected_fail_vitality": float(quote.get("projected_fail_vitality", c.vitality)),
			"failure_is_lethal": bool(quote.get("failure_is_lethal", false)),
			"lethal_chance": float(quote.get("lethal_chance", 0.0)),
			"gp_pavilion_active": bool(quote.get("gp_pavilion_active", false)),
			"gp_fee": int(quote.get("gp_fee", 0)),
			"protector": Dictionary(quote.get("protector", {})).duplicate(true),
			"overflow_pp": float(quote.get("overflow_pp", 0.0)),
			"backlash_mitigation_frac": float(quote.get("backlash_mitigation_frac", 0.0)),
			"burn_life_available": bool(quote.get("burn_life_available", false)),
			"burn_life_age_cost": float(quote.get("burn_life_age_cost", 0.0)),
			"lifespan_remaining_after": float(quote.get("lifespan_remaining_after", 0.0)),
			"retry_chance": float(quote.get("retry_chance", 0.0)),
			"combined_chance": float(quote.get("combined_chance", float(quote.get("chance", 0.0)))),
			"burn_life_combined_chance": float(quote.get("burn_life_combined_chance", float(quote.get("chance", 0.0)))),
			"bare_attempts": c.bare_attempts,
			"bare_cap": int(gd.ladder().get("bare_attempt_cap", 0)),
			"tribulation": tribulation_preview(s),
			"attempt_quote": quote_copy,
		}
		if quote.get("breakdown") != null:
			out.breakdowns["breakthrough"] = bd.call(quote.breakdown)
	if is_me:  # the Combat tab's formation editor (design/ux/diagram-editor.md)
		out["formations"] = formations(s)
	s.cache_put(char_cache_slot, {"key": char_cache_key, "data": out})
	return out.duplicate(true)


## The inventory window's view (design/ux/inventory.md): every item the player owns (planted herbs excepted) with its
## kind, rarity, text, equipped slot, the slots it fits and what it would displace, a comparison with the equipped
## piece, and its verbs (the session's item commands: equip, unequip, nurture, use_item, learn). A copy; reads only.
static func inventory(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var placed: Dictionary = EquipSlots.assign(c, gd, s.db, sh)
	var equipped_named_ids: Array = _equipped_named_ids(s.db, placed)
	var base_total: int = 0
	var holders: Dictionary = {}  # base slot -> [item ids in it]
	for slot in EquipSlots.base_slot_names(gd):
		base_total += EquipSlots.base_slot_size(gd, str(slot))
		holders[str(slot)] = []
	for iid in placed.slot_of:
		var sl: String = str(placed.slot_of[iid])
		if holders.has(sl):
			holders[sl].append(str(iid))
	var icon_cache: Dictionary = _icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return GameQuery.art_icon(aid, icon_cache)
	var active_art_tags: Array = _QueryMarket._active_art_tag_sets(gd, c, s.db, sh)
	var out := {
		"stones": c.linh_thach,
		"items": [],
		"gear":
		{
			"base_used": Array(placed.base).size(),
			"base_total": base_total,
			"extra_used": Array(placed.extra).size(),
			"extra_limit": int(placed.limit),
			"unslotted": Array(placed.unslotted).size()
		}
	}
	for it in s.db.items_of(c.id):
		var kind: String = str(it.get("kind", ""))
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		var iid: String = str(it.id)
		var equipped: bool = c.equipped.has(iid)
		var is_unslotted: bool = equipped and Array(placed.unslotted).has(iid)
		var compare_other: Dictionary = {}
		var compare_slot: String = ""
		var row := {
			"id": iid,
			"kind": kind,
			"name": str(it.get("name", iid)),
			"rarity": ItemRarity.of(gd, it),
			"text": s.items.describe(it),
			"qty": int(it.get("qty", 1)),
			"equipped": equipped,
			"slot": "",
			"known": false,
			"fact": "",
			"fits": [],
			"displaces": {},
			"compare": [],
			"verbs": [],
			"icon": item_icon(it, icon_cache)
		}
		match kind:
			"artifact":
				row.fact = "ATK %d · DEF %d" % [int(float(it.get("attack", 0.0))), int(float(it.get("defense", 0.0)))]
				if equipped:
					row.slot = "unslotted" if is_unslotted else str(placed.slot_of.get(iid, ""))
					row.verbs = [
						{"id": "unequip", "label": "Unequip", "reason": ""},
						{"id": "nurture", "label": "Nurture", "reason": ""}
					]
				else:
					for slot in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
						var sl_s: String = str(slot)
						if not EquipSlots.fits(gd, it, sl_s):
							continue
						row.fits.append(sl_s)
						if (
							holders.has(sl_s)
							and Array(holders[sl_s]).size() >= EquipSlots.base_slot_size(gd, sl_s)
							and not Array(holders[sl_s]).is_empty()
						):
							row.displaces[sl_s] = str(s.db.peek_record("items", str(holders[sl_s][0])).get("name", ""))
					row.verbs = [
						{
							"id": "equip",
							"label": "Equip…",
							"reason": "" if not Array(row.fits).is_empty() else "it fits no slot"
						}
					]
					# comparison (Item tooltip pattern): the piece in the first fitting base slot that is taken
					for slot in row.fits:
						if holders.has(slot) and not Array(holders[slot]).is_empty():
							compare_other = s.db.peek_record("items", str(holders[slot][0]))
							compare_slot = str(slot)
							row.compare = [
								{
									"label": "ATK",
									"mine": float(it.get("attack", 0.0)),
									"equipped": float(compare_other.get("attack", 0.0)),
									"against": str(compare_other.get("name", ""))
								},
								{
									"label": "DEF",
									"mine": float(it.get("defense", 0.0)),
									"equipped": float(compare_other.get("defense", 0.0)),
									"against": str(compare_other.get("name", ""))
								},
							]
							break
			"diagram_manual":  # a formation manual: reading it teaches the formation (Formations rule 8)
				var drec: Dictionary = Diagrams.record_of(gd, str(it.get("diagram_id", "")))
				row.known = c.known_diagrams.any(func(k): return str(k.id) == str(it.get("diagram_id", "")))
				row.fact = (
					"formation · grade %d · %d nodes" % [int(drec.get("grade", 0)), Array(drec.get("nodes", [])).size()]
					+ (" · known" if row.known else "")
				)
				row.text = str(drec.get("idea", ""))
				row.verbs = [{"id": "learn", "label": "Read", "reason": "you already know it" if row.known else ""}]
			"cong_phap":
				row.known = c.techniques.has(str(it.get("tech_id", "")))
				row.fact = (
					"%s · %d layers" % [str(it.get("tech_kind", "")), int(it.get("layers", 0))]
					+ (" · known" if row.known else "")
				)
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
		var extra_ctx: Dictionary = {
			"known": bool(row.known),
			"active_art_tags": active_art_tags,
		}
		if not compare_other.is_empty():
			extra_ctx["compare_against"] = compare_other
			extra_ctx["compare_slot"] = compare_slot
			extra_ctx["player"] = c
			extra_ctx["db"] = s.db
			extra_ctx["tree"] = s.tree
			extra_ctx["sheet"] = sh
			extra_ctx["session"] = s
		row["card"] = _build_item_card(
			s,
			c,
			it,
			str(row.icon),
			equipped_named_ids,
			art_icon_fn,
			equipped,
			str(row.slot),
			is_unslotted,
			is_natal_row,
			c.natal_seasons,
			int(c.natal_seasons / 4),
			extra_ctx
		)
		out.items.append(row)
	# Projected read-only Consigned Auction rows (0 carried weight, market.md Rule 10 Ch. 2C & AC-MK-11c).
	var consigned_lots: Array = _MarketAuctions.consigned_lots_of(s.db, c.id)
	out["consigned_count"] = consigned_lots.size()
	for cl in consigned_lots:
		var cit: Dictionary = cl.item
		var ciid: String = str(cl.item_id)
		var cicon: String = item_icon(cit, icon_cache)
		(
			out
			. items
			. append(
				{
					"id": ciid,
					"kind": str(cit.get("kind", "")),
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
					"card":
					_build_item_card(
						s,
						c,
						cit,
						cicon,
						equipped_named_ids,
						art_icon_fn,
						false,
						"",
						false,
						false,
						0,
						0,
						{"known": false}
					),
				}
			)
		)
	# the equipment panel (weak-point review 2026-11-24: "no equipment shown"): each base slot with its size and what
	# sits in it, then the extra slots
	out["slots"] = []
	for slot in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
		var sl_s: String = str(slot)
		var size: int = int(placed.limit) if sl_s == EquipSlots.EXTRA else EquipSlots.base_slot_size(gd, sl_s)
		var held: Array = []
		for iid in placed.slot_of:
			if str(placed.slot_of[iid]) == sl_s:
				var it2: Dictionary = s.db.get_record("items", str(iid))
				var is_unslotted2: bool = Array(placed.unslotted).has(iid)
				var icon2: String = item_icon(it2, icon_cache)
				var is_natal2: bool = str(iid) == c.natal_item_id
				(
					held
					. append(
						{
							"id": str(iid),
							"name": str(it2.get("name", iid)),
							"icon": icon2,
							"rarity": ItemRarity.of(gd, it2),
							"text": s.items.describe(it2),
							"card":
							_build_item_card(
								s,
								c,
								it2,
								icon2,
								equipped_named_ids,
								art_icon_fn,
								true,
								sl_s,
								is_unslotted2,
								is_natal2,
								c.natal_seasons,
								int(c.natal_seasons / 4)
							),
						}
					)
				)
		out.slots.append({"slot": sl_s, "size": size, "items": held})
	return out


## The relationships page's view (design/ux/relationships-page.md; npc-relationships.md UI Requirements): every tie
## record of the player with its kinds, strengths (0-100), bands, directions, causes and inherited marks; the cap, the
## held and outside-cap counts, the room left and the record rule 7 would evict next; then the people met with no tie.
## Built from Ties' read functions (they never write, GDD rule 3). A copy.
static func relationships(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var c: Character = s.player
	if not Ties.enabled(s.gd):
		return {
			"cap": 0, "held": 0, "outside_cap": 0, "room": 0, "next_evict": {}, "ties": [], "met": [], "off": true
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var pid: String = c.id
	var cfgd: Dictionary = Ties.cfg(gd)
	var now: int = Ties.now(db)
	var band := func(st: int) -> String:
		var v: int = int(ceil(float(st) / 100.0))
		return "" if v <= 0 else ("faint" if v <= 33 else ("firm" if v <= 66 else "deep"))
	var person_row := func(id: String) -> Dictionary:
		var p: Dictionary = db.peek_record("people", id)
		var at: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		return {
			"partner_id": id,
			"partner": str(p.get("name", id)),
			"alive": bool(p.get("alive", true)),
			"realm": gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))) if not p.is_empty() else "",
			"place": str(at.get("name", "")),
			"attitude": int(p.get("attitude", 0)),
			"band_word": attitude_band(gd, int(p.get("attitude", 0))),
			"sect": str(db.get_record("sects", str(p.get("sect_id", ""))).get("name", "")),
			"portrait": portrait_of(s, p) if not p.is_empty() else {}
		}
	var ties: Array = []
	var outside: int = 0
	var partners: Dictionary = {}
	for rec in db.ties_of(pid):
		var other: String = str(rec.b) if str(rec.a) == pid else str(rec.a)
		partners[other] = true
		if str(rec.get("outside_cap", "")) == pid:
			outside += 1
		var row: Dictionary = person_row.call(other)
		var kinds: Array = []
		for k in rec.get("pin", {}) as Dictionary:
			var kk: String = ("master" if str(rec.pin.su_do) == other else "disciple") if str(k) == "su_do" else str(k)
			kinds.append({"kind": kk, "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""})
		for holder in rec.get("feud", {}) as Dictionary:
			var f: Dictionary = rec.feud[holder]
			kinds.append(
				{
					"kind": "feud",
					"strength": -1,
					"band": "",
					"direction": "toward_them" if str(holder) == pid else "toward_you",
					"inherited": bool(f.get("inherited", false)),
					"cause": str(f.get("cause", ""))
				}
			)
		var soft: Dictionary = rec.get("soft", {})
		if not soft.is_empty():
			if str(soft.get("kind", "")) == "enmity":
				for holder in soft.get("dir", {}) as Dictionary:
					var sv: int = Ties.soft_s(cfgd, rec, str(holder), now)
					kinds.append(
						{
							"kind": "enmity",
							"strength": int(ceil(sv / 100.0)),
							"band": band.call(sv),
							"direction": "toward_them" if str(holder) == pid else "toward_you",
							"inherited": bool(soft.dir[holder].get("inherited", false)),
							"cause": str(soft.dir[holder].get("cause", ""))
						}
					)
			else:
				var sv2: int = Ties.soft_s(cfgd, rec, pid, now)
				kinds.append(
					{
						"kind": str(soft.kind),
						"strength": int(ceil(sv2 / 100.0)),
						"band": band.call(sv2),
						"direction": "",
						"inherited": false,
						"cause": str(soft.get("cause", ""))
					}
				)
		var debt: Dictionary = rec.get("debt", {})
		if not debt.is_empty():
			var dv: int = Ties.debt_s(cfgd, rec, now)
			kinds.append(
				{
					"kind": "debt",
					"strength": int(ceil(dv / 100.0)),
					"band": band.call(dv),
					"direction": "you_owe" if str(debt.get("debtor", "")) == pid else "they_owe",
					"inherited": bool(debt.get("inherited", false)),
					"cause": str(debt.get("cause", ""))
				}
			)
		row["kinds"] = kinds
		row["group"] = (
			"pinned"
			if not (rec.get("pin", {}) as Dictionary).is_empty()
			else ("feud" if not (rec.get("feud", {}) as Dictionary).is_empty() else "soft")
		)
		row["favour"] = (
			str(db.peek_record("people", str(rec.get("favour", ""))).get("name", ""))
			if str(rec.get("favour", "")) != ""
			else ""
		)
		if row.favour != "":
			# rule 15c's favour block; the call-in's state (awaiting, presented, accepted) is not stored in the record yet
			var sib: Dictionary = db.peek_record("people", other)
			row["favour_info"] = {
				"state": "awaiting",
				"recorded": false,
				"refuse_delta": int(cfgd.get("delta", {}).get("refuse_delta", 30)),
				"cost": Ties.favour_cost(gd, int(sib.get("realm_index", 0))),
				"call_seasons": int(cfgd.get("favour_call_seasons", 4))
			}
		row["strength"] = int(Ties.evict_s(cfgd, rec, now) / 100.0)
		ties.append(row)
	var room: Variant = Ties.room(gd, db, pid, 1 << 30, now)
	var next_evict: Dictionary = {}
	if room is Array and not (room as Array).is_empty():
		var r0: Dictionary = room[0]
		var o0: String = str(r0.b) if str(r0.a) == pid else str(r0.a)
		var soft0: Dictionary = r0.get("soft", {})
		next_evict = {
			"partner_id": o0,
			"partner": str(db.peek_record("people", o0).get("name", o0)),
			"kind": str(soft0.get("kind", "debt")) if not soft0.is_empty() else "debt",
			"band": band.call(Ties.evict_s(cfgd, r0, now))
		}
	var met: Array = []
	for p in db.find(
		"people", func(q): return bool(q.get("met_player", false)) and not bool(q.get("is_player", false))
	):
		if not partners.has(str(p.id)):
			var m: Dictionary = person_row.call(str(p.id))
			met.append(
				{
					"id": str(p.id),
					"name": m.partner,
					"realm": m.realm,
					"place": m.place,
					"attitude": m.attitude,
					"band_word": m.band_word,
					"alive": m.alive,
					"sect": m.sect,
					"portrait": m.portrait
				}
			)
	var soft_used: int = Ties.soft_only(db, pid).size()
	var soft_limit: int = Ties.soft_limit(gd, db, pid)
	return {
		"cap": Ties.cap(gd, db, pid),
		"held": db.ties_of(pid).size() - outside,
		"outside_cap": outside,
		"soft_used": soft_used,
		"soft_limit": soft_limit,
		"room": maxi(0, soft_limit - soft_used),
		"next_evict": next_evict if soft_used >= soft_limit else {},
		"ties": ties,
		"met": met
	}


static func _rank_tuple_less(x: Array, y: Array) -> bool:
	if x[0] != y[0]:
		return x[0] > y[0]
	if x[1] != y[1]:
		return x[1] > y[1]
	if x[2] != y[2]:
		return x[2] > y[2]
	if x[3] != y[3]:
		return x[3] < y[3]
	return x[4] < y[4]


static func _has_champion_flags(rec: Dictionary) -> bool:
	if (
		bool(rec.get("tournament_champion", false))
		or int(rec.get("tournament_wins", 0)) > 0
		or int(rec.get("tournament_renown", 0)) > 0
	):
		return true
	var f_v: Variant = rec.get("interaction_flags", null)
	if f_v is Dictionary:
		var fd: Dictionary = f_v as Dictionary
		if (
			bool(fd.get("tournament_champion", false))
			or int(fd.get("tournament_wins", 0)) > 0
			or int(fd.get("tournament_renown", 0)) > 0
		):
			return true
	var m_v: Variant = rec.get("player_milestones", null)
	if m_v is Dictionary and bool((m_v as Dictionary).get("evergreen_tournament_champion", false)):
		return true
	return false


static func _preindex_tournament_champions(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var cyc: Dictionary = db.peek_record("world", "w_evergreen_cycles")
	for list_k in ["history", "completed", "champions", "active"]:
		var lv: Variant = cyc.get(list_k, null)
		if lv is Array:
			for raw_e in lv as Array:
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					var cpid: String = str(ed.get("champion_id", ed.get("winner_id", ""))).strip_edges()
					if cpid != "" and not out.has(cpid):
						out[cpid] = EvergreenWorldCycles.tournament_champion_summary(db, cpid)
	return out


## The rankings window's view (design/ux/rankings.md; power-rankings.md rule 9): [param which] a realm index 0-4, or
## "top" for the Vấn Đỉnh Bảng (Nguyên Anh and Hóa Thần together). Rows are ordered as rule 9 orders them (rating,
## rated fights, age, id; Provisional mixed in by their estimate, user 2026-11-24) but each person is read with RatingService.peek_person, which never
## writes: no panel runs, nobody is marked Stale, no record is created (ADR-0006 decision 1). {on: false} when Power
## Rankings is off.
static func rankings(s: GameSession, which: Variant) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {}
	var c: Character = s.player
	if not s.ratings_on():
		return {
			"on": false,
			"realm": c.realm_index if c != null else 0,
			"player_realm": c.realm_index if c != null else -1,
		}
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
	var _rk_prov: Object = _active_l10n_provider(null)
	var _rk_loc: String = _active_locale_code(_rk_prov)
	var cache_key: Array = [s.state_revision, ratings_svc.table_version if ratings_svc != null else 0, which_s, s.season_index(), c.realm_index if c != null else -1, c.level if c != null else -1, c.stage if c != null else -1, db.count(RatingService.TABLE), int(b.get("panels", 0)), int(b.get("pair_fights", 0)), _rk_loc]
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == cache_key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var ladder: RatingLadder = ratings_svc.ladder
	var sect_name_map: Dictionary = {}
	var sect_map: Dictionary = {}
	for sec in db.all("sects"):
		var sid: String = str(sec.id)
		sect_name_map[sid] = str(sec.get("name", ""))
		sect_map[sid] = sec
	var realm_names: PackedStringArray = PackedStringArray()
	realm_names.resize(r_cnt)
	for ri_i in r_cnt:
		var rd: Dictionary = gd.realm(ri_i)
		realm_names[ri_i] = Loc.en_realm(str(rd.get("name", "")), _rk_prov)
	var stage_labels: Dictionary = {}
	var prov_cache: Dictionary = {}  # ri * 16 + stage -> [base, power]
	var get_prov := func(ri: int, st_i: int) -> Array:
		var pk: int = ri * 16 + st_i
		if not prov_cache.has(pk):
			var bv: float = snappedf(ladder.provisional(ri, st_i, gd), 0.1)
			prov_cache[pk] = [bv, ladder.power_number(bv)]
		return prov_cache[pk] as Array

	var me: Dictionary = c.to_dict() if c != null else {}
	var cid: String = c.id if c != null else ""
	var champ_by_pid: Dictionary = _preindex_tournament_champions(db)
	var empty_champ: Dictionary = {
		"is_champion": false,
		"renown": 0,
		"wins": 0,
		"title": "",
		"last_year": 0,
		"host_sect_id": "",
		"relic_id": "",
	}
	var sort_tuples: Array = []  # [rating, n, age, id_len, id_str, row_dict, p_src, sect_id]
	var any_prev: bool = false
	var any_prev_diff: bool = false
	for p in db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.id)
		var is_me: bool = cid != "" and pid == cid
		if bool(p.get("is_player", false)) and not is_me:
			continue
		var src: Dictionary = me if is_me else p  # the player as they are now (GameSession.power_of_person)
		var ri: int = int(src.get("realm_index", 0))
		if (is_top and not top_realms.has(ri)) or (not is_top and ri != target_realm):
			continue
		var stored: Dictionary = db.get_record(RatingService.TABLE, pid)
		var st_i: int = int(src.get("stage", 0))
		var r: float
		var base_v: float
		var off_v: float
		var pwr_v: int
		var state_s: String
		if stored.is_empty():
			var pc: Array = get_prov.call(ri, st_i)
			base_v = float(pc[0])
			pwr_v = int(pc[1])
			off_v = 0.0
			r = base_v
			state_s = RatingService.PROVISIONAL
		else:
			var st_raw: String = str(stored.state)
			if st_raw == RatingService.GONE:
				continue
			if st_raw == RatingService.PROVISIONAL or int(stored.realm) != ri:
				var pc2: Array = get_prov.call(ri, st_i)
				base_v = float(pc2[0])
				off_v = float(stored.offset)
				state_s = RatingService.PROVISIONAL
				if is_me:
					r = float(stored.base) + off_v
					pwr_v = ladder.power_number(r)
				elif off_v == 0.0:
					r = base_v
					pwr_v = int(pc2[1])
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
		if not stage_labels.has(stage_k):
			stage_labels[stage_k] = Loc.en_realm(gd.realm_label(ri, st_i), _rk_prov)
		var ri_c: int = clampi(ri, 0, max_realm)
		var age_v: float = float(src.get("age", 0.0))
		var n_v: int = int(stored.get("n", 0)) if not stored.is_empty() else 0
		var has_p: bool = (not stored.is_empty()) and stored.has("prev")
		if has_p:
			any_prev = true
		var prev_v: float = float(stored["prev"]) if has_p else r
		if prev_v != r:
			any_prev_diff = true
		var p_src: Dictionary = src
		if is_me:
			p_src = me.duplicate(false)
			if p.has("cast_key"):
				p_src["cast_key"] = p["cast_key"]
			if p.has("born_year"):
				p_src["born_year"] = p["born_year"]
			if p.has("visual_age_band"):
				p_src["visual_age_band"] = p["visual_age_band"]
		var champ_d: Dictionary = empty_champ
		if champ_by_pid.has(pid):
			champ_d = champ_by_pid[pid] as Dictionary
		elif _has_champion_flags(src):
			champ_d = EvergreenWorldCycles.tournament_champion_summary(db, pid)
			champ_by_pid[pid] = champ_d
		var row: Dictionary = {
			"id": pid,
			"name": str(src.get("name", pid)),
			"sect": str(sect_name_map.get(sect_id, "")),
			"stage": str(stage_labels[stage_k]),
			"rating": r,
			"realm": realm_names[ri_c],
			"realm_index": ri_c,
			"base": base_v,
			"offset": off_v,
			"power": pwr_v,
			"state": state_s,
			"n": n_v,
			"age": age_v,
			"you": is_me,
			"prev": prev_v,
			"prev_realm": int(stored.get("prev_realm", -1)) if not stored.is_empty() else -1,
			"has_prev": has_p,
			"portrait": {},
			"tournament_champion": champ_d,
		}
		sort_tuples.append([r, n_v, age_v, pid.length(), pid, row, p_src, sect_id])

	sort_tuples.sort_custom(_rank_tuple_less)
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
	# Materialize full portrait dictionaries only for the sorted top slice and player neighborhood.
	var portrait_top_cap: int = mini(n_rows, 100)
	for i in n_rows:
		var need_portrait: bool = (
			i < portrait_top_cap
			or (mine > 0 and absi((i + 1) - mine) <= 20)
			or bool((rows[i] as Dictionary).you)
		)
		if need_portrait:
			var t_i: Array = sort_tuples[i]
			var sid_i: String = str(t_i[7])
			var srec_i: Dictionary = (sect_map[sid_i] as Dictionary) if (sid_i != "" and sect_map.has(sid_i)) else {}
			(rows[i] as Dictionary)["portrait"] = _QCommon.portrait_fields(gd, t_i[6] as Dictionary, srec_i)

	if not any_prev:
		for i in n_rows:
			rows[i]["new"] = false
			rows[i]["move"] = 0
	elif not any_prev_diff:
		for i in n_rows:
			var x: Dictionary = rows[i]
			var pr: int = int(x.prev_realm)
			x["new"] = bool(x.has_prev) and not (top_realms.has(pr) if is_top else (pr == target_realm))
			x["move"] = 0
	else:
		var before_tuples: Array = []
		before_tuples.resize(n_rows)
		for i in n_rows:
			var t: Array = sort_tuples[i]
			var row: Dictionary = t[5]
			before_tuples[i] = [float(row.prev), t[1], t[2], t[3], t[4], row]
		before_tuples.sort_custom(_rank_tuple_less)
		for i in n_rows:
			var x: Dictionary = before_tuples[i][5]
			var pr: int = int(x.prev_realm)
			var is_new: bool = bool(x.has_prev) and not (top_realms.has(pr) if is_top else (pr == target_realm))
			x["new"] = is_new
			x["move"] = 0 if is_new else (i + 1) - int(x.rank)

	var out: Dictionary = {
		"on": true,
		"which": which_s,
		"title": "Vấn Đỉnh Bảng" if is_top else Loc.en_realm(str(gd.realm(target_realm).get("name", "")), _rk_prov),
		"realms": top_realms.duplicate() if is_top else [target_realm],
		"player_realm": c.realm_index if c != null else -1,
		"total": n_rows,
		"player_rank": mine,
		"rows": rows,
		"last_batch":
		(
			{}
			if b.is_empty()
			else {
				"panels": int(b.get("panels", 0)),
				"queued": int(b.get("queued", 0)),
				"panel_fights": int(b.get("panel_fights", 0)),
				"pair_fights": int(b.get("pair_fights", 0))
			}
		),
	}
	s.cache_put(cache_slot, {"key": cache_key, "data": out})
	return out.duplicate(true)


## Pure read-only check for whether [param sid] currently has any active war in [SectPolitics].
static func _sect_is_at_war(db: WorldDB, sid: String, srec: Dictionary) -> bool:
	if sid == "" or srec.is_empty():
		return false
	var sw: Variant = srec.get("wars", null)
	if sw is Array and not (sw as Array).is_empty():
		return true
	if db == null:
		return false
	var wrec: Dictionary = db.get_record("world", SectPolitics.WARS)
	if wrec.is_empty():
		return false
	for wv in Array(wrec.get("wars", [])):
		if wv is Dictionary:
			var wd: Dictionary = wv as Dictionary
			if str(wd.get("a", "")) == sid or str(wd.get("d", "")) == sid:
				return true
	return false


## Pure read-only diplomacy snapshot for sect [param sid] (`wars`, `allies`, `truces`, `rivals`)
## sourced from [SectPolitics] without mutating [param db].
static func _sect_diplomacy(db: WorldDB, gd: GameData, sid: String, srec: Dictionary) -> Dictionary:
	var out := {"wars": [], "allies": [], "truces": [], "rivals": []}
	if db == null or sid == "" or srec.is_empty():
		return out
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var seen_war_opps := {}
	var wrec: Dictionary = db.peek_record("world", SectPolitics.WARS)
	if not wrec.is_empty():
		for wv in Array(wrec.get("wars", [])):
			if not (wv is Dictionary):
				continue
			var wd: Dictionary = wv as Dictionary
			var a_id: String = str(wd.get("a", ""))
			var d_id: String = str(wd.get("d", ""))
			if a_id != sid and d_id != sid:
				continue
			var is_att: bool = a_id == sid
			var opp_id: String = d_id if is_att else a_id
			if opp_id == "":
				continue
			seen_war_opps[opp_id] = true
			var opp: Dictionary = db.peek_record("sects", opp_id)
			var goal: Dictionary = Dictionary(wd.get("goal", {}))
			var raw_ws: int = int(wd.get("ws", 0))
			var rel_ws: int = raw_ws if is_att else -raw_ws
			var thr: int = maxi(1, int(goal.get("threshold", 30)))
			var began_arr: Array = Array(wd.get("began", []))
			var began_y: int = int(began_arr[0]) if not began_arr.is_empty() else 0
			var seasons_n: int = int(wd.get("seasons", 0))
			(out["wars"] as Array).append(
				{
					"id": str(wd.get("id", "")),
					"opponent_id": opp_id,
					"opponent_name": str(opp.get("name", opp_id)),
					"role": "attacker" if is_att else "defender",
					"warscore": rel_ws,
					"threshold": thr,
					"goal_kind": str(goal.get("kind", "")),
					"goal_name": str(goal.get("name", "")),
					"began_year": began_y,
					"seasons": seasons_n,
					"years": int(seasons_n / spy),
				}
			)
	var sw: Variant = srec.get("wars", null)
	if sw is Array:
		for raw_oid in sw as Array:
			var opp_id: String = str(raw_oid)
			if opp_id == "" or seen_war_opps.has(opp_id):
				continue
			seen_war_opps[opp_id] = true
			var opp: Dictionary = db.peek_record("sects", opp_id)
			(out["wars"] as Array).append(
				{
					"id": "",
					"opponent_id": opp_id,
					"opponent_name": str(opp.get("name", opp_id)),
					"role": "attacker",
					"warscore": 0,
					"threshold": 30,
					"goal_kind": "",
					"goal_name": "",
					"began_year": 0,
					"seasons": 0,
					"years": 0,
				}
			)
	var rels: Dictionary = Dictionary(srec.get("relation", {}))
	var att_d: Dictionary = Dictionary(srec.get("attitude", {}))
	var truce_d: Dictionary = Dictionary(srec.get("truce", {}))
	var seen_truces := {}
	for raw_oid in rels.keys():
		var oid: String = str(raw_oid)
		if oid == "" or oid == sid:
			continue
		var rel: String = str(rels[raw_oid])
		var orec: Dictionary = db.peek_record("sects", oid)
		if orec.is_empty() or str(orec.get("status", "active")) == "fallen":
			continue
		var oname: String = str(orec.get("name", oid))
		var att_val: int = int(roundf(float(att_d.get(oid, 0.0))))
		if rel == "pact":
			(out["allies"] as Array).append({"id": oid, "name": oname, "attitude": att_val})
		elif rel == "feud":
			(out["rivals"] as Array).append({"id": oid, "name": oname, "attitude": att_val})
		elif rel == "truce":
			var left: int = maxi(0, int(truce_d.get(oid, 0)))
			seen_truces[oid] = true
			(out["truces"] as Array).append(
				{
					"id": oid,
					"name": oname,
					"seasons_left": left,
					"years_left": int(ceili(float(left) / float(spy))) if left > 0 else 0,
				}
			)
	for raw_oid in truce_d.keys():
		var oid: String = str(raw_oid)
		if oid == "" or oid == sid or seen_truces.has(oid) or seen_war_opps.has(oid):
			continue
		var left: int = int(truce_d[raw_oid])
		if left <= 0:
			continue
		var orec: Dictionary = db.peek_record("sects", oid)
		if orec.is_empty() or str(orec.get("status", "active")) == "fallen":
			continue
		(out["truces"] as Array).append(
			{
				"id": oid,
				"name": str(orec.get("name", oid)),
				"seasons_left": left,
				"years_left": int(ceili(float(left) / float(spy))),
			}
		)
	(out["wars"] as Array).sort_custom(func(a, b): return str(a.opponent_name) < str(b.opponent_name))
	(out["allies"] as Array).sort_custom(func(a, b): return str(a.name) < str(b.name))
	(out["truces"] as Array).sort_custom(func(a, b): return str(a.name) < str(b.name))
	(out["rivals"] as Array).sort_custom(func(a, b): return str(a.name) < str(b.name))
	return out


## Pure read-only check for whether a continental calamity or major world crisis is currently active
## (System #38 Audio / MP-05). Reads `"world"`-scope [EventStore] flags without mutating state.
## Permanent scripted-era crisis flags are bounded to a finite year window (`[year, year + 3]`) so
## Calamity music never permanently locks out Great Sect or overworld themes in later decades.
static func in_calamity(s: GameSession) -> bool:
	if s == null or s.db == null:
		return false
	var db: WorldDB = s.db
	var now_s: int = s.season_index()
	var yr: int = s.year
	for cf in ["calamity_active", "world_calamity", "in_calamity"]:
		if _EventStore.has_flag(db, "world", cf, now_s):
			return true
	# Scripted continental crises (world_scripted_events.json sets permanent world flags; bound to active crisis window).
	for era_spec in [
		["geo_23_tribute_crisis", 1240, 1243, ""],
		["arc_solar_eclipse_1242", 1242, 1245, "arc_eclipse_compact_held"],
		["ov_act7_era_1303_iron_frost_famine", 1303, 1306, ""],
		["ov_act7_era_1315_thunder_ridge_rift", 1315, 1318, ""],
		["ov_cr_1325_eclipse_stalemate", 1325, 1328, ""],
		["ov_cr_1325_demonic_tide_surged", 1325, 1328, "ov_cr_1325_demonic_truce_held"],
	]:
		var flag_id: String = str(era_spec[0])
		var y_lo: int = int(era_spec[1])
		var y_hi: int = int(era_spec[2])
		var clear_flag: String = str(era_spec[3])
		if yr >= y_lo and yr <= y_hi and _EventStore.has_flag(db, "world", flag_id, now_s):
			if clear_flag == "" or not _EventStore.has_flag(db, "world", clear_flag, now_s):
				return true
	var flag_recs: Array = []
	if WorldDB.TABLES.has(_EventStore.TABLE_FLAGS):
		flag_recs = db.all(_EventStore.TABLE_FLAGS)
	else:
		var bucket: Dictionary = db.get_record("world", "w_" + _EventStore.TABLE_FLAGS)
		if not bucket.is_empty():
			flag_recs = Dictionary(bucket.get("rows", {})).values()
	for raw_rec in flag_recs:
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		if str(rec.get("scope_id", "")) != "world" or str(rec.get("kind", "")) != "flag":
			continue
		var exp_s: int = int(rec.get("expires_season", -1))
		if exp_s >= 0 and now_s >= exp_s:
			continue
		var val: Variant = rec.get("value", true)
		var is_set: bool = bool(val) if typeof(val) == TYPE_BOOL else (val != null and str(val) != "")
		if not is_set:
			continue
		var fname: String = str(rec.get("name", "")).strip_edges().to_lower()
		if fname == "":
			continue
		if fname.ends_with("_resolved") or fname.ends_with("_ended") or fname.ends_with("_cleared"):
			continue
		if fname.contains("calamity") or fname.contains("cataclysm"):
			return true
	return false


## The sect window's view (design/ux/sect-window.md; sects.md rules 19-22): [param sect_id] "" for the player's sect,
## or the sect seated at the player's place when they have none. mode: member (the player's own), loose (no sect),
## other (another sect). Built with SectMembers' pure reads (standing, contribution, promotion_needs, can_join), never
## record(), which creates a record. A copy.
static func sect(s: GameSession, sect_id: String = "", notables_limit: int = 4, loc: Variant = null) -> Dictionary:
	if s == null or s.db == null or s.gd == null or s.sect_members == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sm: SectMembers = s.sect_members
	var here_sect: String = str(db.get_record("places", c.location_id).get("sect_id", "")) if c != null else ""
	var sid: String = sect_id if sect_id != "" else ((c.sect_id if c.sect_id != "" else here_sect) if c != null else "")
	var mode: String = (
		"other"
		if c == null
		else ("member" if sid != "" and sid == c.sect_id else ("loose" if c.sect_id == "" and sect_id == "" else "other"))
	)
	var srec: Dictionary = db.get_record("sects", sid)
	var sect_view: Dictionary = {}
	if not srec.is_empty():
		var seat: Dictionary = db.get_record("places", str(srec.get("hq_place_id", "")))
		var head: Dictionary = db.peek_record("people", str(srec.get("leader_id", "")))
		var liege: Dictionary = db.get_record("sects", str(srec.get("lord_id", "")))
		var held: Array = []
		for r in db.all("regions"):
			if str(r.get("holder", "")) == str(srec.id):
				held.append(str(r.get("name", "")))
		var spec_s: String = str(srec.get("specialty", ""))
		var sect_at_war: bool = _sect_is_at_war(db, str(srec.id), srec)
		var diplomacy_view: Dictionary = _sect_diplomacy(db, gd, str(srec.id), srec)
		diplomacy_view["actions"] = (
			SectPolitics.player_diplomacy_actions(gd, db, sm, c, str(srec.id), s.year, s.season)
			if (mode == "member" and c != null)
			else []
		)
		var live_wonders_res: Dictionary = _sect_live_wonders(s, srec, loc)
		sect_view = {
			"id": str(srec.id),
			"key": str(srec.get("key", "")),
			"name": str(srec.get("name", "")),
			"at_war": sect_at_war,
			"diplomacy": diplomacy_view,
			"name_han": str(srec.get("name_han", "")),
			"gloss": str(srec.get("gloss", "")),
			"kind": str(srec.get("kind", "")),
			"alignment_name": str(srec.get("alignment_name", "")),
			"specialty": spec_s,
			"specialty_name": str(gd.archetype(spec_s).get("name", spec_s)),
			"status": str(srec.get("status", "active")),
			"founded_year": int(srec.get("founded_year", 0)),
			"fell_year": int(srec.get("fell_year", 0)),
			"cause": str(srec.get("cause", "")),
			"seat": {"id": str(seat.get("id", "")), "name": str(seat.get("name", ""))},
			"region": str(db.get_record("regions", str(srec.get("region_id", ""))).get("name", "")),
			"head":
			{
				"id": str(head.get("id", "")),
				"name": str(head.get("name", "")),
				"gender": str(head.get("gender", "")),
				"realm_index": int(head.get("realm_index", 0)) if not head.is_empty() else -1,
				"realm_label":
				(
					gd.realm_label(int(head.get("realm_index", 0)), int(head.get("stage", 0)))
					if not head.is_empty()
					else ""
				),
				"portrait": portrait_of(s, head) if not head.is_empty() else {}
			},
			"seat_art": int(seat.get("continent_id", -1)),
			"notables": _sect_notables(s, srec, notables_limit),
			"lore": str(place_lore(s, str(seat.get("id", "")), loc).get("look", "")),
			"members": Array(srec.get("members", [])).size(),
			"treasury": int(srec.get("treasury", 0)),
			"levels": Dictionary(srec.get("levels", {})).duplicate(true),
			"regions": held,
			"liege": {"id": str(liege.get("id", "")), "name": str(liege.get("name", ""))},
			"wonders": Array(live_wonders_res.get("wonders", [])),
			"founded_wonders": Array(live_wonders_res.get("founded_wonders", [])),
		}
	var out := {
		"mode": mode,
		"sect": sect_view,
		"in_sect": c != null and c.sect_id != "",
		"at_war": bool(sect_view.get("at_war", false)),
		"diplomacy": (
			Dictionary(sect_view.get("diplomacy", {"wars": [], "allies": [], "truces": [], "rivals": [], "actions": []}))
			if not sect_view.is_empty()
			else {"wars": [], "allies": [], "truces": [], "rivals": [], "actions": []}
		),
		"event_waiting": s.has_pending_event(),
		"you": {},
		"ladder": [],
		"next": {},
		"join": {},
		"others": [],
		"great": [],
		"teaching": [],
		"teaching_manuals": []
	}
	# what the sect teaches (Formations rule 8, sects_teaching.json; user 2026-11-24)
	var sect_sh: StatSheet = s.sheet() if c != null else null
	for t in Diagrams.taught_at(gd, str(srec.get("key", ""))):
		var drec: Dictionary = Diagrams.record_of(gd, str(t.id))
		if drec.is_empty():
			continue
		var chk: Dictionary = (
			s.sect_teach_check(str(t.id))
			if (mode == "member" and c != null)
			else {
				"ok": false,
				"cost": Diagrams.learn_cost(gd, int(drec.get("grade", 0))),
				"reason": "Join %s to learn it (from the %s)." % [str(srec.get("name", "")), sm.rank_name(str(t.rank))]
			}
		)
		var max_lv: int = int(drec.get("max_level", 1))
		out.teaching.append(
			{
				"id": str(t.id),
				"name": str(drec.name),
				"name_vi": str(drec.get("name_vi", "")),
				"grade": int(drec.get("grade", 0)),
				"rank": str(t.rank),
				"rank_name": sm.rank_name(str(t.rank)),
				"cost": int(chk.cost),
				"ok": bool(chk.ok),
				"reason": str(chk.reason),
				"known": c != null and c.known_diagrams.any(func(k): return str(k.id) == str(t.id)),
				"idea": str(drec.get("idea", "")),
				"view": diagram_view(gd, c, drec, max_lv, [], {}, max_lv, sect_sh)
			}
		)
	out.teaching_manuals = _sect_teaching_manuals(s, srec, mode, loc)
	var stip: Dictionary = (
		_projected_sect_stipend(s, c, mode == "member")
		if c != null
		else {"yearly_stipend_lt": 0, "yearly_stipend_cp": 0, "stipend_rank_mult": 1.0}
	)
	out["yearly_stipend_lt"] = int(stip.yearly_stipend_lt)
	out["yearly_stipend_cp"] = int(stip.yearly_stipend_cp)
	out["stipend_rank_mult"] = float(stip.stipend_rank_mult)
	if mode == "member" and c != null:
		var st0: float = sm.standing(sid, c.id)
		var contrib: int = sm.contribution(sid, c.id)
		out.you = {
			"rank": c.sect_rank,
			"rank_name": sm.rank_name(c.sect_rank),
			"contribution": contrib,
			"standing": st0,
			"hostile": sm.hostile(sid, c.id),
			"yearly_stipend_lt": int(stip.yearly_stipend_lt),
			"yearly_stipend_cp": int(stip.yearly_stipend_cp),
			"stipend_rank_mult": float(stip.stipend_rank_mult),
		}
		for r in Array(gd.world_gen().sects.rank_ladder):
			out.ladder.append({"rank": str(r), "name": sm.rank_name(str(r)), "current": str(r) == c.sect_rank})
		var need: Dictionary = sm.promotion_needs(c)
		var gate: Dictionary = need.get("gate", {})
		var g: Array = []
		if not gate.is_empty():
			g = [
				{
					"label": "realm",
					"have": gd.realm(c.realm_index).name,
					"need": gd.realm(int(gate.realm)).name,
					"met": c.realm_index >= int(gate.realm)
				},
				{
					"label": "contribution",
					"have": contrib,
					"need": int(gate.contribution),
					"met": contrib >= int(gate.contribution)
				},
				{
					"label": "standing",
					"have": int(st0),
					"need": int(float(gate.standing)),
					"met": st0 >= float(gate.standing)
				},
			]
		var dcfg: Dictionary = sm.config().get("desertion", {})
		var hth: float = float(sm.config().get("hostile_threshold", -30))
		var after: float = minf(
			st0 + SectMembers.standing_step(st0, float(dcfg.get("fall", -40))), float(dcfg.get("ceiling", -30))
		)
		out["leave_preview"] = {
			"standing_now": st0, "desert_standing": after, "desert_hostile": after <= hth, "hostile_threshold": hth
		}
		var nrank: String = str(need.get("rank", ""))
		out.next = {
			"rank": nrank,
			"rank_name": sm.rank_name(nrank) if nrank != "" else "",
			"gate": g,
			"reachable": not gate.is_empty(),
			"top": nrank == "",
			"missing": Array(need.get("missing", [])),
			"cost": int(gate.get("contribution", 0))
		}
	if c != null and c.sect_id == "" and not srec.is_empty():
		var cj: Dictionary = sm.can_join(c, srec)
		out.join = {
			"here": str(srec.get("hq_place_id", "")) == c.location_id,
			"ok": bool(cj.ok),
			"reasons": Array(cj.reasons),
			"standing": sm.standing(sid, c.id)
		}
	if c != null:
		for rec in db.all(SectMembers.TABLE):
			if str(rec.person) == c.id and str(rec.sect) != c.sect_id and float(rec.standing) != 0.0:
				out.others.append(
					{
						"id": str(rec.sect),
						"name": str(db.get_record("sects", str(rec.sect)).get("name", rec.sect)),
						"standing": float(rec.standing),
						"hostile": sm.hostile(str(rec.sect), c.id)
					}
				)
	if c == null or c.sect_id == "":
		for rec in db.all("sects"):
			if str(rec.get("kind", "")) == "great" and str(rec.get("status", "active")) == "active":
				var seat: Dictionary = db.get_record("places", str(rec.get("hq_place_id", "")))
				var seat_id: String = str(seat.get("id", ""))
				var spec: String = str(rec.get("specialty", ""))
				(
					out
					. great
					. append(
						{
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
							"here": c != null and seat_id == c.location_id,
						}
					)
				)
	return out


## The abode screen's view (design/ux/abode-screen.md; cave-abode.md rule 13 and UI Requirements): the player's home
## (cave abode or residence) with grade, slots, upkeep, the next grade, each work's level, effective level, gain and
## state, the clamp lines, the home-work catalogue with costs and the ceiling at this grade; residences for rent at the
## current place and a claimable abode here. Built with CaveAbode and MapWorks reads, which never write. A copy.
static func abode(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var home: Dictionary = db.get_record("places", c.home_id)
	var qi: Dictionary = home.get("qi", {})
	var rec: Dictionary = CaveAbode.home_rec(qi, c.id) if not qi.is_empty() else {}
	var here_p: Dictionary = db.get_record("places", c.location_id)
	var out := {
		"has_home": not rec.is_empty(),
		"here": c.location_id == c.home_id and not rec.is_empty(),
		"home_place":
		{"id": str(home.get("id", "")), "name": str(home.get("name", "")), "art": int(home.get("continent_id", -1))},
		"at": str(here_p.get("name", "")),
		"event_waiting": s.has_pending_event(),
		"works": [],
		"clamps": [],
		"catalogue": [],
		"rent": [],
		"claim": {},
		"density": {},
		"alchemy_brew_count": int(s.alchemy_brew_count),
		"alchemy_brew_completed": int(s.alchemy_brew_count) > 0 and int(s.last_alchemy_brew_season) == s.season_index(),
		"alchemy_brew_crit": bool(s.last_alchemy_brew_crit),
	}
	if not rec.is_empty():
		var g: int = CaveAbode.grade_of(rec)
		var is_ab: bool = CaveAbode.is_abode(rec)
		var free_lv: int = CaveAbode.free_level(gd, g)
		(
			out
			. merge(
				{
					"kind": "abode" if is_ab else "residence",
					"grade": g,
					"slots": CaveAbode.slots(gd, g),
					"used": CaveAbode.used(qi, c),
					"upkeep": CaveAbode.grade_upkeep(gd, g, c.realm_index, c.linh_can.purity("tho")) if is_ab else 0,
					"rent_paid":
					(
						int(rec.get("rent", 0))
						if not is_ab and not bool(rec.get("own", false)) and not bool(rec.get("origin", false))
						else 0
					),
					"origin": bool(rec.get("origin", false)),
					"pending": int(rec.get("pending", 0)),
					"unpaid": int(rec.get("unpaid", 0)),
					"next":
					(
						{}
						if not is_ab or g >= 5
						else {
							"grade": g + 1,
							"cost": CaveAbode.grade_cost(gd, g + 1, c.realm_index),
							"slots": CaveAbode.slots(gd, g + 1),
							"realm_ok": g + 1 <= CaveAbode.top_grade(gd, c.realm_index)
						}
					),
				},
				true
			)
		)
		var dormant: Array = rec.get("dormant", [])
		var my_l1: Dictionary = qi.get("layer1", {}).get(c.id, {})
		for k in rec.get("order", []):
			var id: String = str(k).substr(2)
			var is_w: bool = str(k).begins_with("w:")
			var lv: int = int(my_l1.get(id, {}).get("level", 0)) if is_w else int(c.formations.get(id, 0))
			var d: Dictionary = MapWorks.work(gd, id) if is_w else CaveAbode._formation_def(gd, id)
			var wmax: int = int(d.get("max", 0)) if is_w else s.formations.max_level(c, id)
			var eff: int = CaveAbode.eff_level(gd, qi, c.id, str(k), lv, wmax)
			var stat: String = str(d.get("stat", ""))
			var w_next_cost: Dictionary = {}
			if is_w:
				w_next_cost = _abode_price(gd, id, lv + 1, g)
			else:
				w_next_cost = s.formations.build_cost(id, lv + 1)
				w_next_cost["lt"] = int(roundf(float(w_next_cost.get("lt", 0)) * CaveAbode.price_mult(gd, g, lv + 1)))
				w_next_cost["seasons"] = 1
			var w_upkeep: int = (
				(int(d.get("upkeep", 0)) if str(d.get("kind", "")) == "upkept" else 0)
				if is_w
				else int(d.get("upkeep_lt_per_level", 0)) * eff
			)
			(
				out
				. works
				. append(
					{
						"key": str(k),
						"id": id,
						"kind": "work" if is_w else "array",
						"name": str(d.get("name", id)),
						"desc": str(d.get("desc", "")),
						"applies": str(d.get("applies", "home")),
						"level": lv,
						"max": wmax,
						"eff": eff,
						"dormant": dormant.has(k),
						"stat": stat,
						"share": stat == "share",
						"gain":
						(
							gd.format_mod(
								"density_bonus" if stat == "density" else stat, float(d.get("per_level", 0.0)) * eff
							)
							if eff > 0 and stat != ""
							else ""
						),
						"upkeep": w_upkeep,
						"upkeep_unit": "season" if is_w else "year",
						"element": str(my_l1.get(id, {}).get("element", "")),
						"free_level": free_lv,
						"surcharge": CaveAbode.price_mult(gd, g, lv + 1),
						"next_cost": w_next_cost,
						"gp_upkeep_cut":
						_gp_tu_linh_upkeep_cut(s, c.home_id) if (not is_w and id == "tu_linh") else null,
					}
				)
			)
		var dens: Dictionary = MapWorks.density(
			gd, qi, c, 0, sh.total("home_array_density"), sh.total("formation_power_pct")
		)
		out.density = {
			"total": s.place_density(c.home_id),
			"works": float(dens.get("total", 0.0)),
			"lines": Array(dens.get("lines", [])).map(func(l): return str(l))
		}
		for l in out.density.lines:
			if str(l).contains("clamped"):
				out.clamps.append(str(l))
		var held: Array = CaveAbode.held(qi, c)
		for id in MapWorks.cfg(gd).works:
			var w: Dictionary = MapWorks.work(gd, str(id))
			if int(w.get("layer", 0)) != 1 or held.has("w:%s" % id):
				continue
			var ok: Dictionary = CaveAbode.can_raise(gd, qi, c, "w:%s" % id, 1, 0)
			out.catalogue.append(
				{
					"id": str(id),
					"name": str(w.get("name", id)),
					"desc": str(w.get("desc", "")),
					"stat": str(w.stat),
					"per_level": float(w.per_level),
					"gain":
					gd.format_mod("density_bonus" if str(w.stat) == "density" else str(w.stat), float(w.per_level)),
					"next_cost": MapWorks.cost(gd, str(id), 1),
					"upkeep": int(w.get("upkeep", 0)) if str(w.kind) == "upkept" else 0,
					"upkeep_unit": "season",
					"kind": str(w.kind),
					"max": 0,
					"ceiling": free_lv,
					"free_level": free_lv,
					"ok": bool(ok.ok),
					"reason": str(ok.reason),
					"share": str(w.stat) == "share"
				}
			)
		for raw_f in Array(s.formations.config().get("formations", [])):
			if not (raw_f is Dictionary):
				continue
			var f: Dictionary = raw_f as Dictionary
			var fid: String = str(f.get("id", ""))
			if fid == "" or held.has("f:%s" % fid):
				continue
			var f_ok: Dictionary = s.formations.can_build(c, fid)
			var f_cost: Dictionary = s.formations.build_cost(fid, 1)
			f_cost["lt"] = int(roundf(float(f_cost.get("lt", 0)) * CaveAbode.price_mult(gd, g, 1)))
			f_cost["seasons"] = 1
			var f_stat: String = str(f.get("stat", ""))
			var f_per: float = float(f.get("per_level", 0.0))
			out.catalogue.append(
				{
					"id": fid,
					"name": str(f.get("name", fid)),
					"desc": str(f.get("desc", "")),
					"applies": str(f.get("applies", "home")),
					"stat": f_stat,
					"per_level": f_per,
					"gain": gd.format_mod(f_stat, f_per) if f_stat != "" else "",
					"next_cost": f_cost,
					"upkeep": int(f.get("upkeep_lt_per_level", 0)),
					"upkeep_unit": "year",
					"kind": "array",
					"max": s.formations.max_level(c, fid),
					"ceiling": free_lv,
					"free_level": free_lv,
					"ok": bool(f_ok.ok),
					"reason": str(f_ok.reason),
					"share": false,
				}
			)
	# residences for rent here (Travel & Map rule 34) and a claimable abode here (rule 11)
	var cfgw: Dictionary = MapWorks.cfg(gd)
	if (
		not here_p.get("qi", {}).is_empty()
		and MapWorks.settled(gd, here_p)
		and not (c.sect_id != "" and str(here_p.get("sect_id", "")) == c.sect_id)
	):
		var base_d: float = float(
			LandQi.stacked_density(
				gd,
				c,
				here_p.qi,
				LandQi.effective_base_density(here_p),
				0.0,
				0.0,
				0.0,
				s.db,
				str(here_p.get("id", "")),
				LandQi.divine_mult(here_p)
			).total
		)
		for gr in range(1, int(cfgw.max_grade.get(str(here_p.get("kind", "")), 1)) + 1):
			var rent: int = MapWorks.rent(gd, c.realm_index, base_d + float(cfgw.furnish_per_grade) * gr)
			var need: int = int(cfgw.grade_realm_min.get(str(gr), 0))
			out.rent.append(
				{
					"grade": gr,
					"rent": rent,
					"price": rent * int(cfgw.buy_seasons),
					"realm_ok": c.realm_index >= need,
					"realm_need": str(gd.realm(need).get("name", "")),
					"slots": CaveAbode.slots(gd, gr)
				}
			)
	if CaveAbode.claimable(here_p, c):
		var ab: Dictionary = here_p.qi.abode
		var kept: Array = []  # rule 11: the permanent works and any upkept one not yet faded pass to the claimant
		var old: Dictionary = here_p.qi.get("layer1", {}).get(str(ab.get("owner", "")), {})
		for wid in old:
			var wd: Dictionary = MapWorks.work(gd, str(wid))
			kept.append(
				{
					"name": str(wd.get("name", wid)),
					"level": int(old[wid].get("level", 0)),
					"upkept": str(wd.get("kind", "")) == "upkept"
				}
			)
		out.claim = {
			"grade": int(ab.get("grade", 1)),
			"after": CaveAbode.grade_after(gd, int(ab.get("grade", 1)), c.realm_index),
			"fee": CaveAbode.claim_fee(gd, c.realm_index),
			"state": str(ab.get("state", "")),
			"works": kept
		}
	return out


## Pure read-only Spirit Field (Linh điền) snapshot for [AbodeScreen] (`MP-02`, ADR-0006):
## active & frozen plot cards, ripe count, plantable seed catalog for the current realm, and
## unplanted inventory herbs available for transplanting. Never mutates session or WorldDB.
static func field_plots(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.field == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var home: Dictionary = db.peek_record("places", c.home_id) if c.home_id != "" else {}
	var n_plots: int = maxi(0, s.field.plot_count(c, sh))
	var growth_mult: float = maxf(0.0, CharacterRules.herb_growth(c, gd, sh).total)
	var must_home: bool = bool(gd.session().field.must_be_home)
	var can_work: bool = (not must_home) or c.location_id == c.home_id or c.has_capability(14)
	var planted_map: Dictionary = s.field.planted(c)
	var max_idx: int = n_plots
	for pk in planted_map.keys():
		max_idx = maxi(max_idx, int(pk) + 1)
	var plots: Array = []
	var ripe_count: int = 0
	var occupied_active: int = 0
	for idx in max_idx:
		var frozen: bool = idx >= n_plots
		if planted_map.has(idx):
			var it: Dictionary = planted_map[idx] as Dictionary
			var tpl: String = str(it.get("template", ""))
			var hdef: Dictionary = gd.herb(tpl)
			var age_y: float = float(it.get("age", 0.0))
			var mat_y: float = float(hdef.get("mature_years", 1.0))
			var ripe: bool = age_y >= mat_y - 1e-9
			var hf: Dictionary = HerbFit.fit(gd, hdef, home, db) if not home.is_empty() else {"fit": 1.0, "growth": 1.0, "label": "normal", "plantable": true}
			var fg: float = maxf(0.0, float(hf.get("growth", 0.0)))
			if ripe:
				ripe_count += 1
			if not frozen:
				occupied_active += 1
			plots.append(
				{
					"index": idx,
					"occupied": true,
					"frozen": frozen,
					"item_id": str(it.get("id", "")),
					"template": tpl,
					"name": str(it.get("name", hdef.get("name", tpl))),
					"age": age_y,
					"mature_years": mat_y,
					"ripe": ripe,
					"fit": float(hf.get("fit", 0.0)),
					"fit_label": str(hf.get("label", "")),
					"growth_per_year": 0.0 if frozen else growth_mult * fg,
					"elements": ItemFactory.herb_elements(hdef).duplicate(),
				}
			)
		elif not frozen:
			plots.append(
				{
					"index": idx,
					"occupied": false,
					"frozen": false,
					"item_id": "",
					"template": "",
					"name": "",
					"age": 0.0,
					"mature_years": 0.0,
					"ripe": false,
					"fit": 0.0,
					"fit_label": "",
					"growth_per_year": 0.0,
					"elements": [],
				}
			)
	var free_plots: int = maxi(0, n_plots - occupied_active)
	var seeds: Array = []
	for raw_h in s.field.seed_catalog(c.realm_index):
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var hid: String = str(h.get("id", ""))
		var price: int = int(h.get("seed_price", 0))
		var hf_s: Dictionary = HerbFit.fit(gd, h, home, db) if not home.is_empty() else {"fit": 1.0, "growth": 1.0, "label": "normal", "plantable": true}
		var plantable: bool = bool(hf_s.get("plantable", false))
		var affordable: bool = c.linh_thach >= price
		var why: String = ""
		if not can_work:
			why = "must_be_home"
		elif free_plots <= 0:
			why = "no_free_plot"
		elif not plantable:
			why = "unsuitable_land"
		elif not affordable:
			why = "insufficient_stones"
		seeds.append(
			{
				"id": hid,
				"name": str(h.get("name", hid)),
				"rarity": int(h.get("rarity", 1)),
				"seed_price": price,
				"mature_years": float(h.get("mature_years", 1.0)),
				"elements": ItemFactory.herb_elements(h).duplicate(),
				"fit": float(hf_s.get("fit", 0.0)),
				"fit_label": str(hf_s.get("label", "")),
				"plantable": plantable,
				"affordable": affordable,
				"can_plant": why == "",
				"reason": why,
			}
		)
	var bag_herbs: Array = []
	for it in db.items_of(c.id):
		if (
			str(it.get("kind", "")) != "herb"
			or int(it.get("plot", -1)) >= 0
			or bool(it.get("reserved", false))
			or int(it.get("qty", 1)) <= 0
		):
			continue
		var tpl_b: String = str(it.get("template", ""))
		var hb: Dictionary = gd.herb(tpl_b)
		var hf_b: Dictionary = HerbFit.fit(gd, hb, home, db) if not home.is_empty() else {"fit": 1.0, "growth": 1.0, "label": "normal", "plantable": true}
		bag_herbs.append(
			{
				"item_id": str(it.get("id", "")),
				"template": tpl_b,
				"name": str(it.get("name", hb.get("name", tpl_b))),
				"age": float(it.get("age", 0.0)),
				"mature_years": float(hb.get("mature_years", 1.0)),
				"elements": ItemFactory.herb_elements(hb).duplicate(),
				"fit": float(hf_b.get("fit", 0.0)),
				"fit_label": str(hf_b.get("label", "")),
				"plantable": bool(hf_b.get("plantable", false)),
				"can_transplant": can_work and free_plots > 0 and bool(hf_b.get("plantable", false)),
			}
		)
	bag_herbs.sort_custom(func(a, b): return float(a.age) > float(b.age))
	return {
		"plot_count": n_plots,
		"occupied_count": occupied_active,
		"free_plots": free_plots,
		"ripe_count": ripe_count,
		"growth_mult": growth_mult,
		"can_work_here": can_work,
		"linh_thach": c.linh_thach,
		"plots": plots,
		"seed_catalog": seeds,
		"bag_herbs": bag_herbs,
	}


static func _recipe_category(rec: Dictionary) -> String:
	if Alchemy.is_breakthrough(rec):
		return "breakthrough"
	var eff: Dictionary = Dictionary(rec.get("effect", {}))
	var kind_s: String = str(eff.get("type", eff.get("kind", ""))).to_lower()
	if kind_s.contains("tu_vi") or kind_s.contains("cultiv") or eff.has("tu_vi"):
		return "cultivation"
	if (
		kind_s.contains("heal")
		or kind_s.contains("vital")
		or kind_s.contains("cleanse")
		or kind_s.contains("dan_doc")
		or kind_s.contains("tam_ma")
		or kind_s.contains("lifespan")
		or eff.has("heal")
		or eff.has("vitality")
		or eff.has("dan_doc")
		or eff.has("tam_ma")
		or eff.has("lifespan")
	):
		return "recovery"
	return "utility"


## Pure read-only Alchemy Cauldron (Luyện Đan) snapshot for [AbodeScreen] (`MP-02`, ADR-0006):
## all 34 recipes with ingredient readiness, fuel cost, success breakdown, and Capability #10
## dual-furnace eligibility. Never mutates session or WorldDB.
static func alchemy_view(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.alchemy == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var skill_lv: int = c.skill_level(Alchemy.SKILL)
	var recipes_out: Array = []
	var ready_count: int = 0
	for raw_r in gd.recipes():
		if not (raw_r is Dictionary):
			continue
		var rec: Dictionary = raw_r as Dictionary
		var rid: String = str(rec.get("id", ""))
		if rid == "":
			continue
		var min_lv: int = int(rec.get("min_level", 1))
		var skill_ok: bool = skill_lv + 1 >= min_lv
		var fuel_lt: int = s.alchemy.fuel(rec, c)
		var fuel_ok: bool = c.linh_thach >= fuel_lt
		var plan: Dictionary = s.alchemy.find_ingredients(c, rec)
		var ing_ok: bool = bool(plan.get("ok", false))
		var can_craft: bool = skill_ok and fuel_ok and ing_ok
		var max_craftable: int = 0
		if can_craft:
			ready_count += 1
			var max_by_fuel: int = 20 if fuel_lt <= 0 else mini(20, int(floor(float(c.linh_thach) / float(fuel_lt))))
			if max_by_fuel >= 1:
				max_craftable = 1
				var remaining_qty: Dictionary = {}
				for it in s.db.items_of(c.id):
					if (
						it is Dictionary
						and str((it as Dictionary).get("kind", "")) == "herb"
						and int((it as Dictionary).get("plot", -1)) < 0
					):
						remaining_qty[str((it as Dictionary).get("id", ""))] = maxi(
							1, int((it as Dictionary).get("qty", 1))
						)
				var reserved_herbs: Dictionary = {}
				for raw_hid in Array(plan.get("items", [])):
					var hid: String = str(raw_hid)
					var rem: int = int(remaining_qty.get(hid, 1)) - 1
					remaining_qty[hid] = rem
					if rem <= 0:
						reserved_herbs[hid] = true
				while max_craftable < max_by_fuel:
					var next_plan: Dictionary = s.alchemy.find_ingredients(c, rec, reserved_herbs)
					if not bool(next_plan.get("ok", false)):
						break
					var picked_herbs: Array = Array(next_plan.get("items", []))
					if picked_herbs.is_empty():
						break
					for raw_hid in picked_herbs:
						var hid: String = str(raw_hid)
						var rem: int = int(remaining_qty.get(hid, 1)) - 1
						remaining_qty[hid] = rem
						if rem <= 0:
							reserved_herbs[hid] = true
					max_craftable += 1
		var ch_bd: Breakdown = s.alchemy.success_chance(c, sh, rec)
		var ing_labels: Array = []
		for ing in Array(rec.get("ingredients", [])):
			if ing is Dictionary:
				ing_labels.append(Alchemy.entry_label(gd, ing as Dictionary))
		var codex_lv: String = ""
		if s.codex_store != null:
			codex_lv = s.codex_store.level_of(Codex.BOOK_RECIPES, rid)
		var why: String = ""
		if not skill_ok:
			why = "Đan Đạo Lv.%d required (have %d)" % [min_lv, skill_lv]
		elif not ing_ok:
			why = "Missing: %s" % ", ".join(PackedStringArray(Array(plan.get("missing", []))))
		elif not fuel_ok:
			why = "Needs %d LT fuel (have %d)" % [fuel_lt, c.linh_thach]
		recipes_out.append(
			{
				"id": rid,
				"name": str(rec.get("name", rid)),
				"category": _recipe_category(rec),
				"is_breakthrough": Alchemy.is_breakthrough(rec),
				"min_level": min_lv,
				"difficulty": int(rec.get("difficulty", 50)),
				"yield": int(rec.get("yield", 1)) + int(sh.total("alchemy_yield")),
				"fuel": fuel_lt,
				"success_pct": float(ch_bd.total),
				"success_breakdown": ch_bd.to_dict(),
				"skill_ok": skill_ok,
				"fuel_ok": fuel_ok,
				"ingredients_ok": ing_ok,
				"can_craft": can_craft,
				"max_craftable": max_craftable,
				"missing": Array(plan.get("missing", [])).duplicate(),
				"ingredients_summary": ing_labels,
				"desc": str(rec.get("desc", rec.get("note", ""))),
				"codex_level": codex_lv,
				"reason": why,
			}
		)
	return {
		"skill_level": skill_lv,
		"linh_thach": c.linh_thach,
		"dual_furnace_unlocked": c.has_capability(10),
		"ready_count": ready_count,
		"total_count": recipes_out.size(),
		"alchemy_brew_count": int(s.alchemy_brew_count),
		"alchemy_brew_crit": bool(s.last_alchemy_brew_crit),
		"recipes": recipes_out,
	}


## Pure read-only Blink Mark (Đạo Đồ Capability #21) status for [param dest_id] (MP-18, ADR-0006).
static func blink_status(s: GameSession, dest_id: String = "") -> Dictionary:
	if s == null or s.player == null:
		return {"unlocked": false, "ready": false, "visited": false, "can_blink": false, "reason": "no_game"}
	var c: Character = s.player
	var unlocked: bool = c.has_capability(21)
	var ready: bool = unlocked and c.blink_year != s.year
	var visited: bool = dest_id != "" and dest_id != c.location_id and c.visited.has(dest_id)
	var why: String = ""
	if not unlocked:
		why = "no_capability"
	elif not ready:
		why = "used_this_year"
	elif dest_id != "" and not visited:
		why = "not_visited"
	return {
		"unlocked": unlocked,
		"ready": ready,
		"visited": visited,
		"can_blink": unlocked and ready and (dest_id == "" or visited),
		"reason": why,
	}


## Pure read-only preview of opening a Cave Abode on wilderness tile ([param x], [param y]) (MP-18, ADR-0006).
static func open_abode_preview(s: GameSession, x: int, y: int) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "cost": 0, "affordable": false, "reason": "no_game"}
	var c: Character = s.player
	var here: Dictionary = s.db.peek_record("places", c.location_id)
	var tg: TravelGrid = TravelGrid.of(s.gd)
	if s.knowledge == null or not here.has("tile") or not tg.errors.is_empty():
		return {"ok": false, "cost": 0, "affordable": false, "reason": "no_continent"}
	var t := Vector2i(x, y)
	var passable: bool = tg.passable(t)
	var has_place: bool = (
		s.db.find("places", func(p): return p.has("tile") and int(p.tile[0]) == x and int(p.tile[1]) == y).size() > 0
	)
	var cost: int = int(
		round(
			float(s.gd.realm_budget(c.realm_index).get("linh_thach_max", 0))
			* float(MapWorks.cfg(s.gd).get("abode_cost_frac", 0.05))
		)
	)
	var affordable: bool = c.linh_thach >= cost
	var why: String = ""
	if not passable or has_place:
		why = "not_wilderness"
	elif not affordable:
		why = "insufficient_stones"
	return {
		"ok": passable and not has_place,
		"passable": passable,
		"has_place": has_place,
		"cost": cost,
		"affordable": affordable,
		"reason": why,
	}


## Pure read-only check whether the player holds at least one active (unfound, non-debunked) clue in their current region (MP-18, Council P1-8).
static func has_clues_in_current_region(s: GameSession) -> bool:
	if s == null or s.player == null or s.db == null or s.knowledge == null:
		return false
	var here: Dictionary = s.db.peek_record("places", s.player.location_id)
	var rid: String = str(here.get("region_id", ""))
	if rid == "":
		return false
	return Discovery.has_searchable_clues_in_region(s.db, s.knowledge, rid)


## The outliner's view (design/ux/outliner.md; hud.md element 6) for the pinned person ids [param pins]: each pinned
## person's current place (or travelling, died) and attitude band; the home and the sect seat with "here" or the
## travel time; the event waiting. A copy; reads only.
static func outliner(s: GameSession, pins: Array) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {}
	var c: Character = s.player
	var db: WorldDB = s.db
	var out := {"people": [], "home": {}, "seat": {}, "event": {}}
	for pid in pins:
		var p: Dictionary = db.peek_record("people", str(pid))
		if p.is_empty():
			continue
		var at: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		out.people.append(
			{
				"id": str(pid),
				"name": str(p.get("name", pid)),
				"alive": bool(p.get("alive", true)),
				"place": str(at.get("name", "")),
				"travelling": false,
				"attitude": int(p.get("attitude", 0)),
				"band": attitude_band(s.gd, int(p.get("attitude", 0))),
				"realm": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0)))
			}
		)
	if c == null:
		out["quests"] = []
		out["stories"] = []
		return out
	var place_row := func(id: String) -> Dictionary:
		var pl: Dictionary = db.get_record("places", id)
		if pl.is_empty():
			return {}
		var is_here: bool = id == c.location_id
		return {
			"id": id,
			"name": str(pl.get("name", "")),
			"here": is_here,
			"seasons": 0.0 if is_here else route_seasons(s, id)
		}
	out.home = place_row.call(c.home_id)
	if c.sect_id != "":
		out.seat = place_row.call(str(db.get_record("sects", c.sect_id).get("hq_place_id", "")))
	if s.has_pending_event():
		out.event = {"title": str(s.pending_event.get("title", ""))}
	if s.has_pending_mercy():
		out["mercy"] = {
			"title": str(s.pending_mercy.get("title", "")), "target_id": str(s.pending_mercy.get("target_id", ""))
		}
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
	if s == null or s.player == null or s.tree == null or s.gd == null:
		return {}
	var c: Character = s.player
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
			st_d["node"] = sid
			st_d["land"] = str(s.tree.node(sid).get("area", "el:" + str(st_d.get("key", ""))))
			st_d["preview_9pt"] = s.tree.start_preview_9pt(sid, c.linh_can, s.gd, 9)
			starts_out.append(st_d)
	var sh: StatSheet = s.sheet()
	var caps_out: Array = []
	for raw_cid in c.capabilities:
		var cid: int = int(raw_cid)
		var cdef: Dictionary = s.gd.capability(cid)
		var sup_reason: String = DaoDoTree.capability_suppression_reason(c, s.gd, cid, sh, s.tree)
		(
			caps_out
			. append(
				{
					"id": cid,
					"name": str(cdef.get("name", "#%d" % cid)),
					"name_en": str(cdef.get("name_en", cdef.get("name", "#%d" % cid))),
					"rule_text": str(cdef.get("desc", "")),
					"suppressed": DaoDoTree.is_capability_suppressed(c, s.gd, cid, sh, s.tree) or sup_reason != "",
					"reason": sup_reason,
				}
			)
		)
	var mastery_budget: int = DaoDoMastery.points_total(c, s.gd)
	var mastery_spent: int = DaoDoMastery.points_spent(c)
	var mastery_remaining: int = DaoDoMastery.points_unspent(c, s.gd)
	var norm_masteries: Dictionary = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	var unlocked_cids: Array = []
	var cluster_set: Dictionary = {}
	for u_cid in DaoDoMastery.unlocked_clusters(c, s.tree):
		unlocked_cids.append(u_cid)
		cluster_set[u_cid] = true
	for mk in norm_masteries:
		var mk_s: String = str(mk)
		if mk_s.is_valid_int() and mk_s.to_int() >= 0:
			cluster_set[mk_s.to_int()] = true
	var summary_cids: Array = cluster_set.keys()
	summary_cids.sort()
	var mastery_clusters_out: Array = []
	for raw_mcid in summary_cids:
		var mcid: int = int(raw_mcid)
		var gid: String = DaoDoMastery.cluster_group(s.tree, mcid)
		if gid == "":
			continue
		var gdef: Dictionary = DaoDoMastery.group(s.gd, gid)
		var chosen_mid: String = str(norm_masteries.get(str(mcid), ""))
		var chosen_name: String = ""
		if chosen_mid != "":
			var opt_def: Dictionary = DaoDoMastery.option(s.gd, chosen_mid)
			chosen_name = _mastery_l10n_text(
				s, chosen_mid, "name", opt_def if not opt_def.is_empty() else {"name": chosen_mid}, loc
			)
		(
			mastery_clusters_out
			. append(
				{
					"cluster_id": mcid,
					"group_id": gid,
					"group_name":
					_mastery_l10n_text(s, "group:" + gid, "name", {"name": str(gdef.get("name", gid))}, loc),
					"accent": str(gdef.get("accent", "")),
					"unlocked": unlocked_cids.has(mcid),
					"mastery_id": chosen_mid,
					"mastery_name": chosen_name,
				}
			)
		)
	return (
		{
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
			"bt_tree_summary":
			{
				"raw_sum": sh.tree_breakthrough_raw(),
				"curved_bt_tree": sh.tree_breakthrough(),
				"k": float(s.gd.dao_do_config().tree_breakthrough_k)
			},
			"capabilities": caps_out,
			"realm": c.realm_index,
			"respec_pills": _respec_pill_count(s),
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
			"mastery_budget_by_realm": DaoDoMastery.budget_by_realm(s.gd).map(func(v): return int(v)),
			"mastery_allow_reallocate": DaoDoMastery.allow_reallocate(s.gd),
			"mastery_clusters": mastery_clusters_out,
		}
		. duplicate(true)
	)


## Resolves a localized string for a `dao_do_masteries` entry strictly through an injected [Loc]-compatible
## object (`resolve_data`), falling back to [param base_rec] (zero `FileAccess` l10n reads and zero
## session-language fallback; ADR-0006, ADR-0010, ADR-0012).
static func _mastery_l10n_text(
	_s: GameSession, record_id: String, field: String, base_rec: Dictionary, loc: Variant = null
) -> String:
	if loc != null and loc is Object and (loc as Object).has_method(&"resolve_data"):
		var resolved: String = str(
			(loc as Object).call(&"resolve_data", DaoDoMastery.DATA_FILE, record_id, field, base_rec, "en")
		)
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			return resolved
	return str(base_rec.get(field, ""))


static func _empty_cluster_mastery(
	cluster_id: int,
	ev_waiting: bool,
	allow_realloc: bool = false,
	budget: int = 0,
	spent: int = 0,
	remaining: int = 0,
	pending_new: int = 0,
	rem_after: int = 0
) -> Dictionary:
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
		"remaining_after_plan": rem_after,
		"event_waiting": ev_waiting,
		"options": [],
	}


## Pure-peek Cluster Mastery popover DTO for [param cluster_id] (ADR-0006, Expansion 3 Lane M3).
## Optional [param pending_nodes] and [param pending_masteries] support Plan -> Apply staging previews;
## optional [param loc] accepts a UI [Loc] instance (`resolve_data`) while defaulting to the session's
## `dao_do_masteries` Tier-2 L10n overlay. Leaves `s.to_dict()` and `s.rng` bit-identical.
static func dao_do_cluster_mastery(
	s: GameSession, cluster_id: int, pending_nodes: Array = [], pending_masteries: Dictionary = {}, loc: Variant = null
) -> Dictionary:
	var ev_waiting: bool = s != null and (s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse())
	if s == null or s.player == null or s.gd == null or s.tree == null:
		return _empty_cluster_mastery(cluster_id, ev_waiting)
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
		return _empty_cluster_mastery(
			cluster_id, ev_waiting, allow_realloc, budget, spent, remaining, pending_new, rem_after_plan
		)

	var gdef: Dictionary = DaoDoMastery.group(gd, gid)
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
		if str(pk) != ckey:
			sim_for_check[str(pk)] = str(norm_pending[pk])

	var options_out: Array = []
	for raw_opt in DaoDoMastery.group_options(gd, gid):
		if not (raw_opt is Dictionary):
			continue
		var opt: Dictionary = raw_opt as Dictionary
		var opt_id: String = str(opt.get("id", "")).strip_edges()
		if opt_id == "":
			continue
		var opt_summary: String = _mastery_l10n_text(s, opt_id, "desc", opt, loc)
		var mods_out: Array = []
		var mod_lines: Array = []
		if opt.get("mods", null) is Array:
			for raw_m in opt["mods"] as Array:
				if raw_m is Dictionary:
					var m: Dictionary = raw_m as Dictionary
					var st: String = str(m.get("stat", ""))
					var val: float = float(m.get("value", 0.0))
					var sc: Array = Array(m.get("scope", [])).duplicate()
					mods_out.append({"stat": st, "value": val, "scope": sc})
					if st != "" and not is_zero_approx(val):
						mod_lines.append(_fmt_mod_line(gd, st, val, sc))
		var is_selected: bool = eff_mid == opt_id
		var is_taken_elsewhere: bool = taken_other.has(opt_id)
		var chk: Dictionary = DaoDoMastery.can_allocate(c, gd, tr0, cluster_id, opt_id, sim_for_check, pending_nodes)
		var is_sel: bool = bool(chk.get("ok", false))
		(
			options_out
			. append(
				{
					"id": opt_id,
					"name": _mastery_l10n_text(s, opt_id, "name", opt, loc),
					"summary": opt_summary,
					"desc": opt_summary,
					"mods": mods_out,
					"mod_lines": mod_lines,
					"cluster_amp_pct": float(opt.get("cluster_amp_pct", 0.0)),
					"effect": str(opt.get("effect", "")),
					"taken_by_cluster_id":
					int(taken_other[opt_id]) if is_taken_elsewhere else (cluster_id if is_selected else -1),
					"taken_elsewhere": is_taken_elsewhere,
					"selectable": is_sel,
					"selected": is_selected,
					"committed": committed_mid == opt_id,
					"planned": planned_mid == opt_id,
					"disable_reason": "" if is_sel else str(chk.get("reason", "")),
					"reason_code": "" if is_sel else str(chk.get("reason_code", "")),
				}
			)
		)
	return (
		{
			"cluster_id": cluster_id,
			"valid": true,
			"group_id": gid,
			"group_name": _mastery_l10n_text(s, "group:" + gid, "name", {"name": str(gdef.get("name", gid))}, loc),
			"accent": str(gdef.get("accent", "")),
			"unlocked": DaoDoMastery.is_cluster_unlocked(c, tr0, cluster_id, pending_nodes),
			"unlocked_committed": DaoDoMastery.is_cluster_unlocked(c, tr0, cluster_id),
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
		. duplicate(true)
	)


## Aggregated net stat deltas and purity grants for a list of pending Đạo Đồ node IDs (`D1 Points` tooltip).
## Pure-peek read: never mutates the session or RNG.
static func dao_do_plan_summary(s: GameSession, pending: Array) -> Array:
	if s == null or s.player == null or s.tree == null or pending.is_empty():
		return []
	return _aggregate_dao_do_nodes(s.player, s.gd, s.tree, pending)


static func _aggregate_dao_do_nodes(c: Character, gd: GameData, tr0: DaoDoTree, node_ids: Array) -> Array:
	var sums: Dictionary = {}
	var order: Array[String] = []
	var purities: Dictionary = {}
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
		for e in Dictionary(nd.get("grants", {})):
			purities[str(e)] = float(purities.get(str(e), 0.0)) + float(nd.grants[e]) * rp
	var out: Array = []
	for key in order:
		var rec: Dictionary = sums[key] as Dictionary
		if not is_zero_approx(float(rec.value)):
			out.append(_fmt_mod_line(gd, str(rec.stat), float(rec.value), Array(rec.scope)))
	var pkeys: Array = purities.keys()
	pkeys.sort()
	for e in pkeys:
		out.append("+%s %s purity" % [LinhCan.fmt(float(purities[e])), gd.element_label(str(e))])
	return out


## Pure-peek read of all cultivation-technique and tree-bearing item Side-Trees for the player (`m2-gd-007`).
## Returns a deep copy leaving `session.to_dict()` and `session.rng.state` bitwise identical (ADR-0006).
## Counts unreserved respec pills owned by [param s].player matching `DaoDoTree._consume_respec_pill`.
static func _respec_pill_count(s: GameSession) -> int:
	if s == null or s.player == null or s.db == null or s.player.id == "":
		return 0
	var total: int = 0
	for raw_it in s.db.items_of(s.player.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("reserved", false)):
			continue
		var tpl: String = str(it.get("template", ""))
		var q: int = int(it.get("qty", 0))
		if str(it.get("kind", "")) == "pill" and DaoDoTree.RESPEC_PILL_IDS.has(tpl) and q >= 1:
			total += q
	return total


static func _format_side_tree_descriptor(gd: GameData, raw_td: Dictionary) -> Dictionary:
	var td: Dictionary = raw_td.duplicate(true)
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
			per_rank_lines.append(_fmt_mod_line(gd, st, val, sc))
			if rk > 0:
				active_lines.append(_fmt_mod_line(gd, st, val * float(rk), sc))
		nd["mod_lines_per_rank"] = per_rank_lines
		nd["mod_lines_active"] = active_lines
		nodes_formatted.append(nd)
	td["nodes"] = nodes_formatted
	return td


static func side_trees(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var budget: Dictionary = SideTree.shared_point_budget(c, s.tree, gd)
	var trees_out: Array = []
	for raw_td in SideTree.trees_for(c, gd, s.db, sh):
		trees_out.append(_format_side_tree_descriptor(gd, raw_td as Dictionary))
	return (
		{
			"points": int(budget.unspent),
			"open_dao_marks": int(budget.open_dao_marks),
			"side_tree_points_spent": int(budget.side_tree_points_spent),
			"way_points_spent": int(budget.way_points_spent),
			"points_total": int(budget.points_total),
			"respec_pills": _respec_pill_count(s),
			"next_points": DaoDoTree.next_points_line(gd, c),
			"event_waiting": s.has_pending_event() or s.has_pending_mercy() or s.has_pending_way_glimpse(),
			"trees": trees_out,
		}
		. duplicate(true)
	)


## Pure-peek lookup of a single Side-Tree [param tree_id] using the built player [StatSheet]
## so extra-slot controlled treasures never report falsely dormant (`Opus P1-03`, ADR-0006).
static func side_tree(s: GameSession, tree_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or tree_id == "":
		return {}
	var raw_td: Dictionary = SideTree.tree_for(s.player, s.gd, s.db, tree_id, s.sheet())
	if raw_td.is_empty():
		return {}
	return _format_side_tree_descriptor(s.gd, raw_td).duplicate(true)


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
	var affordable: bool = c.tree_points >= cost_per

	var ways_out: Array = []
	for raw_wid in c.ways_unlocked:
		var wid: String = str(raw_wid)
		var w: Dictionary = DaoWay.way(gd, wid)
		if w.is_empty():
			continue
		var start_id: int = int(w.get("start_id", 0))
		var open_set: Dictionary = {start_id: true}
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
		var nodes_out: Array = []
		nodes_out.resize(raw_nodes.size())
		for n_idx in raw_nodes.size():
			var nd: Dictionary = (raw_nodes[n_idx] as Dictionary).duplicate(true)
			var nid: int = int(nd.get("id", -1))
			var is_open: bool = open_set.has(nid)
			var is_adj: bool = false
			if not is_open:
				for nb in DaoWay.neighbors(gd, wid, nid):
					if open_set.has(nb):
						is_adj = true
						break
			var rival_info: Dictionary = (
				DaoWay._rival_conflict_with(wid, nd, cap_by_ref, cap_by_eff)
				if (not is_open and str(nd.get("kind", "")) == "capstone")
				else {}
			)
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
				lock_reason = (
					"Rival to %s (%s)."
					% [
						str(rival_info.get("node_name", rival_info.get("ref", ""))),
						str(rival_info.get("way_name", rival_info.get("way_id", "")))
					]
				)
			elif is_dead_end:
				lock_code = "duplicate_shared_minor"
				lock_reason = "Shared minor Effect '%s' is already held through %s." % [eff_s, sm_src_name]
			elif not is_adj:
				lock_code = "not_adjacent"
				near_open = int(nearest_map.get(nid, -1))
				if near_open >= 0 and not near_name_cache.has(near_open):
					near_name_cache[near_open] = str(DaoWay.node(gd, wid, near_open).get("name", "#%d" % near_open))
				lock_reason = (
					"Not connected to an open node (nearest bought: #%d %s)."
					% [near_open, str(near_name_cache.get(near_open, "#%d" % near_open))]
				)
			elif not affordable:
				lock_code = "insufficient_points"
				lock_reason = "Needs %d points (shortfall: %d)." % [cost_per, shortfall]

			var mod_lines: Array = []
			for raw_m in mods_arr:
				var m: Dictionary = raw_m as Dictionary
				mod_lines.append(
					_fmt_mod_line(
						gd, str(m.get("stat", "")), float(m.get("value", 0.0)) * w_scale, Array(m.get("scope", []))
					)
				)
			var preview: Dictionary = {}
			if not mods_arr.is_empty() or (eff_s != "" and eff_tier == "minor"):
				nd["way_id"] = wid
				preview = Advisor.dao_node_preview(s, nd, sh)
				nd.erase("way_id")
			(
				nd
				. merge(
					{
						"open": is_open,
						"cost": 0 if (is_open or nid == start_id) else cost_per,
						"adjacent": is_adj,
						"buyable":
						(not is_open) and is_adj and (not is_rival_locked) and (not is_dead_end) and affordable,
						"affordable": affordable,
						"shortfall": shortfall,
						"nearest_open_id": near_open,
						"lock_reason_code": lock_code,
						"lock_reason": lock_reason,
						"rival_locked": is_rival_locked,
						"rival_by": str(rival_info.get("ref", "")) if is_rival_locked else "",
						"shared_minor_duplicate": sm_dup,
						"shared_minor_source_way": sm_src_way,
						"dead_end": is_dead_end,
						"mod_lines": mod_lines,
						"marginal_gains": Array(preview.get("marginal_gains", [])),
						"cap_warning": bool(preview.get("cap_warning", false)),
						"advisor_warning_id": str(preview.get("warning_id", "")),
						"advisor_text": str(preview.get("text", "")),
					},
					true
				)
			)
			nodes_out[n_idx] = nd

		(
			ways_out
			. append(
				{
					"id": wid,
					"name": str(w.get("name", wid)),
					"title": str(w.get("title", "")),
					"gloss": str(w.get("gloss", "")),
					"summary": str(w.get("summary", "")),
					"category": str(w.get("category", "")),
					"accent": str(w.get("accent", "")),
					"start_id": start_id,
					"state": DaoWay.way_state(c, gd, wid),
					"is_avatar_dao": c.avatar_way_id != "" and wid == c.avatar_way_id,
					"stat_scale": w_scale,
					"points_spent": DaoWay.points_spent_in(c, gd, wid),
					"open_nodes": open_arr,
					"facets": Array(w.get("facets", [])).duplicate(true),
					"theme_stats": Array(w.get("theme_stats", [])).duplicate(true),
					"nodes": nodes_out,
					"edges": DaoWay.way_edges(gd, wid).duplicate(true),
				}
			)
		)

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
				if str((onv as Dictionary).get("kind", "")) == "capstone":
					cap_names.append(str((onv as Dictionary).get("name", "")))
			(
				cards
				. append(
					{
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
					}
				)
			)
		pending_out["offer_cards"] = cards
		pending_out["is_avatar"] = (str(pending_out.get("slot_key", "")) == DaoWay.AVATAR_GLIMPSE_KEY)

	return (
		{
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
		. duplicate(true)
	)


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
			"max_guards_per_art": 1
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var active_map: Dictionary = s.effective_prep_choices(sit)
	var rec_map: Dictionary = Advisor.recommend_prep_choices(c, gd, s.db, sit)
	var enriched: Array = []
	for raw_sp in DaoWay.available_prep_choices(c, gd, sit):
		var sp: Dictionary = (raw_sp as Dictionary).duplicate(true)
		var sid: String = str(sp.get("id", ""))
		sp["current_value"] = active_map.get(sid, sp.get("default"))
		sp["preset_value"] = c.prep_choice_presets.get(sid, null)
		sp["recommended_value"] = rec_map.get(sid, sp.get("default"))
		enriched.append(sp)
	return (
		{
			"situation": sit,
			"choices": enriched,
			"presets": c.prep_choice_presets.duplicate(true),
			"active": active_map,
			"recommended": rec_map,
			"si_chosen_tag": c.si_chosen_tag,
			"stored_jade_art": c.stored_jade_art,
			"max_guards_per_art": DaoWay.max_guards_per_art(c, gd),
		}
		. duplicate(true)
	)


## The next Đạo Đồ point sources from the character's level peak (AC-KMD-56 / AC-GL-04).
## Delegates directly to pure gameplay helper [method DaoDoTree.next_points_line].
static func next_points_line(gd: GameData, c: Character) -> String:
	return DaoDoTree.next_points_line(gd, c)


## One Đạo Đồ node for the inspector and the route preview: its fields, its lines at the player's root (describe_mods),
## the shortest route to it from the open set plus the pending plan [param pending] (DaoDoTree.path_to on a copy), the
## route's cost and purity gains, whether it can be planned and why not. Reads only: the player is never changed.
static func dao_do_node(s: GameSession, node_id: int, pending: Array = []) -> Dictionary:
	if s == null or s.player == null or s.tree == null or s.gd == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var tr0: DaoDoTree = s.tree
	var nd: Dictionary = tr0.node(node_id)
	if nd.is_empty():
		return {}
	var ghost := Character.new()  # the player with the plan opened, for the route (path_to reads nodes, root and realm)
	ghost.id = c.id
	ghost.linh_can = c.linh_can
	ghost.realm_index = c.realm_index
	ghost.tree_nodes = c.tree_nodes.duplicate() + pending.duplicate()
	var open: bool = c.tree_nodes.has(node_id)
	var planned: bool = pending.has(node_id)
	var route: Array = [] if open or planned else tr0.path_to(ghost, gd, node_id)
	var rp: float = float(gd.tree_config().road_purity)
	var gains: Dictionary = {}
	for nid in route:
		var g: Dictionary = tr0.node(int(nid)).get("grants", {})
		for e in g:
			gains[str(e)] = float(gains.get(str(e), 0.0)) + float(g[e]) * rp
	var cap: int = int(nd.get("cap", 0))
	var pending_caps: Array = []
	for pid in pending:
		var pc: int = int(tr0.node(int(pid)).get("cap", 0))
		if pc > 0 and not pending_caps.has(pc):
			pending_caps.append(pc)
	var cap_sup_reason: String = (
		DaoDoTree.capability_suppression_reason(c, gd, cap, null, tr0, pending_caps) if cap > 0 else ""
	)
	var rival_conflict: int = DaoDoTree.rival_capability_conflict(c, gd, cap, pending_caps) if cap > 0 else 0
	var cap_suppressed: bool = (
		cap > 0 and (DaoDoTree.is_capability_suppressed(c, gd, cap, null, tr0) or rival_conflict > 0)
	)
	var reason: String = ""
	if open:
		reason = "already open"
	elif planned:
		reason = "already in the plan"
	elif not tr0.accessible(c, node_id, gd):
		reason = (
			"the Chaos land opens only to Primordial Chaos or five elements above %s"
			% LinhCan.fmt(float(gd.tree_config().chaos_gate_purity))
		)
	elif tr0.realm_min(node_id, gd) >= 0 and c.realm_index < tr0.realm_min(node_id, gd):
		reason = "a capability notable needs %s" % str(gd.realm(tr0.realm_min(node_id, gd)).get("name", "?"))
	elif rival_conflict > 0:
		reason = cap_sup_reason
	elif route.is_empty():
		reason = "no route from your open marks"
	var scale: float = tr0.node_scale(node_id, c.linh_can, gd)
	var stats: Array = []
	for m in nd.get("mods", []):
		stats.append(_fmt_mod_line(gd, str(m.stat), float(m.value) * scale, Array(m.get("scope", []))))
	for e in Dictionary(nd.get("grants", {})):
		stats.append("+%s %s purity" % [LinhCan.fmt(float(nd.grants[e]) * rp), gd.element_label(str(e))])
	for p in nd.get("pending", []):
		stats.append("(pending: %s)" % str(p.stat))
	var now_p: Dictionary = {}  # each granted element's purity now, for "Hỏa 34 → 36" (dao-do.md UI Requirements)
	for e in gains:
		now_p[e] = c.linh_can.purity(str(e))
	var eff_s: String = str(nd.get("effect", ""))
	return (
		{
			"id": node_id,
			"name": str(nd.get("name", "")),
			"kind": str(nd.get("kind", "")),
			"area": str(nd.get("area", "")),
			"gated": bool(nd.get("gated", false)),
			"cap": cap,
			"cap_name": str(gd.capability(cap).get("name", "")) if cap > 0 else "",
			"cap_suppressed": cap_suppressed,
			"cap_reason": cap_sup_reason,
			"lines": tr0.describe_mods(node_id, c.linh_can, gd),
			"open": open,
			"planned": planned,
			"route": route,
			"cost": route.size(),
			"route_net_stats": _aggregate_dao_do_nodes(c, gd, tr0, route) if route.size() > 1 else [],
			"gains": gains,
			"purity_now": now_p,
			"route_lines":
			route.slice(0, 12).map(
				func(n):
					return (
						"%s: %s"
						% [
							(
								str(tr0.node(int(n)).get("name", "#%d" % int(n)))
								if str(tr0.node(int(n)).get("name", "")) != ""
								else str(tr0.node(int(n)).get("kind", ""))
							),
							tr0.describe_mods(int(n), c.linh_can, gd)
						]
					)),
			"stats": stats,
			"scale": scale,
			"effect": eff_s,
			"effect_rule": str(effect_of(gd, "eff:" + eff_s).get("rule", "")) if eff_s != "" else "",
			"cap_desc": str(gd.capability(cap).get("desc", "")) if cap > 0 else "",
			"closes": str(nd.get("closes", "")),
			"ok": reason == "",
			"reason": reason,
		}
		. duplicate(true)
	)


## The attitude band word for [param attitude] (npc-interaction-dialogue.md rule 13; thresholds in ui_hud.json).
static func attitude_band(gd: GameData, attitude: int) -> String:
	var word: String = "neutral"
	for b in Array(gd.file("ui_hud").get("attitude_bands", [])):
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
	var parsed: Variant = DataRegistry.new().load_json_file("res://assets/data/combat_engine.json")
	return _extract_combat_engine_rules(parsed as Dictionary) if parsed is Dictionary else {}


static func _extract_combat_engine_rules(ce_file: Dictionary) -> Dictionary:
	if ce_file.is_empty():
		return {}
	var out: Dictionary = {}
	for k in ["K", "BUFF", "DEBUFF", "STATUS", "TICK_TYPE"]:
		out[k] = _as_dict(ce_file.get(k, {})).duplicate(true)
	return out


## A practice fight between the player and [param person_id] for the fight screen: keyed on the two ids and the season,
## so it is the same every time and draws nothing from the session stream; it changes nothing (a read, ADR-0006). Returns
## {ok, rows: [{kind, t_ms, side, art, values}], a/b: {name, realm, arts}, winner, ending, seconds, engine_rules} or {ok: false, reason}.
static func practice_fight(s: GameSession, person_id: String, fight_prep: Dictionary = {}) -> Dictionary:
	if s == null or s.gd == null or s.db == null or s.player == null:
		return {"ok": false, "reason": "Session unavailable."}
	if not bool(s.gd.combat().get("fight_engine", {}).get("enabled", false)):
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
	if a == null or b == null:
		return {
			"ok": false,
			"reason": compile_errs[0] if not compile_errs.is_empty() else "A fighter could not be compiled."
		}
	var req := FightRequest.new()
	req.a = a
	req.b = b
	req.fight_seed = RngUtils.stable_hash("practice:%s:%s:%d" % [s.player.id, person_id, s.season_index()])
	req.log_enabled = true
	var r: FightResult = CombatService.new(CombatConstants.from_game_data(s.gd)).resolve(req)
	if r == null:
		return {"ok": false, "reason": "The fight did not run."}
	return serialize_fight_view(s, s.player, foe, a, b, player_sheet, foe_sheet, r, fight_prep)


static func _serialize_fighter_end(fe: FighterEnd, r: FightResult, side_label: String) -> Dictionary:
	if fe == null:
		return {
			"health": 0.0,
			"health_max": 0.0,
			"health_pct": 0.0,
			"linh_luc": 0.0,
			"linh_luc_base": 0.0,
			"qi_pct": 0.0,
			"wound": "none",
			"down": false,
			"crossed": false,
			"spent": 0.0,
			"dealt": 0.0,
			"fatigue": 0.0,
			"healed": 0.0,
			"ward_paid": 0.0,
			"dry_at_ms": -1,
			"fired": [],
			"meters": {},
			"end_cause": "unknown",
		}
	var sl_low: String = side_label.to_lower()
	var other_low: String = "b" if sl_low == "a" else "a"
	var end_cause: String = "standing"
	if r != null:
		if r.timed_out:
			end_cause = "timed_out"
		elif r.ending == FightResult.Ending.FLIGHT:
			if r.fled_side == sl_low or r.fled_side == "both":
				end_cause = "fled"
			elif r.fled_side == other_low:
				end_cause = "foe_fled"
			else:
				end_cause = "flight"
		elif fe.down:
			end_cause = "knockout_down"
		elif r.ending == FightResult.Ending.DRAW:
			end_cause = "draw"
		elif (sl_low == "a" and r.winner == FightResult.Winner.A) or (sl_low == "b" and r.winner == FightResult.Winner.B):
			end_cause = "knockout_win"
	var w_keys: PackedStringArray = FighterEnd.Wound.keys()
	var w_idx: int = clampi(int(fe.wound), 0, maxi(0, w_keys.size() - 1))
	return {
		"health": fe.health,
		"health_max": fe.health_max,
		"health_pct": (fe.health / maxf(1.0, fe.health_max)) if fe.health_max > 0.0 else 0.0,
		"linh_luc": fe.linh_luc,
		"linh_luc_base": fe.linh_luc_base,
		"qi_pct": (fe.linh_luc / maxf(1.0, fe.linh_luc_base)) if fe.linh_luc_base > 0.0 else 0.0,
		"wound": str(w_keys[w_idx]).to_lower(),
		"down": bool(fe.down),
		"crossed": bool(fe.crossed),
		"spent": fe.spent,
		"dealt": fe.dealt,
		"fatigue": fe.fatigue,
		"healed": fe.healed,
		"ward_paid": fe.ward_paid,
		"dry_at_ms": int(fe.dry_at_ms),
		"fired": Array(fe.fired),
		"meters": Dictionary(fe.meters).duplicate(true),
		"end_cause": end_cause,
	}


static func _first_missed_enabler(
	side_misses: Dictionary, rows: Array, side_upper: String, lib: Dictionary
) -> Dictionary:
	var best_art: String = ""
	var best_t: int = 2147483647
	var best_reason: String = ""
	var best_count: int = 0
	for raw_aid in side_misses:
		var aid: String = str(raw_aid)
		var entry_v: Variant = side_misses[raw_aid]
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var ft: int = int(entry.get("first_t_ms", 2147483647))
		if ft < best_t or (ft == best_t and (best_art == "" or aid < best_art)):
			best_t = ft
			best_art = aid
			best_reason = str(entry.get("first_reason", ""))
			var tot_c: int = 0
			for rk in Dictionary(entry.get("by_reason", {})):
				tot_c += int(Dictionary(entry.get("by_reason", {}))[rk])
			best_count = maxi(1, tot_c)
	if best_art == "":
		for raw_row in rows:
			if not (raw_row is Dictionary):
				continue
			var rd: Dictionary = raw_row as Dictionary
			if str(rd.get("kind", "")) == "miss" and str(rd.get("side", "")).to_upper() == side_upper:
				best_art = str(rd.get("art", ""))
				best_t = int(rd.get("t_ms", 0))
				best_reason = str(rd.get("hit_kind", ""))
				var vals: Array = Array(rd.get("values", []))
				best_count = maxi(1, int(vals[0])) if not vals.is_empty() else 1
				break
	if best_art == "":
		return {}
	var rec: Dictionary = Dictionary(lib.get(best_art, {}))
	return {
		"art_id": best_art,
		"art_name": str(rec.get("name", best_art)),
		"t_ms": best_t,
		"reason": best_reason,
		"count": best_count,
	}


static func _build_autopsy_summary(r: FightResult, rows: Array, lib: Dictionary) -> Dictionary:
	var stats := {
		"A":
		{
			"fatigue": 0.0,
			"evades": 0,
			"evade_rolled": 0,
			"evade_decoy": 0,
			"evade_untargetable": 0,
			"ward_absorbed": 0.0,
			"body_absorbed": 0.0,
			"ward_drain": 0.0,
			"crits": 0,
			"hits": 0,
		},
		"B":
		{
			"fatigue": 0.0,
			"evades": 0,
			"evade_rolled": 0,
			"evade_decoy": 0,
			"evade_untargetable": 0,
			"ward_absorbed": 0.0,
			"body_absorbed": 0.0,
			"ward_drain": 0.0,
			"crits": 0,
			"hits": 0,
		},
	}
	for raw_r in rows:
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		var kind_s: String = str(rd.get("kind", ""))
		var side_u: String = str(rd.get("side", "")).to_upper()
		if side_u != "A" and side_u != "B":
			continue
		var other_u: String = "B" if side_u == "A" else "A"
		var vals: Array = Array(rd.get("values", []))
		match kind_s:
			"hit":
				var att_d: Dictionary = stats[side_u] as Dictionary
				var dfn_d: Dictionary = stats[other_u] as Dictionary
				att_d["hits"] = int(att_d["hits"]) + 1
				if bool(rd.get("is_crit", false)):
					att_d["crits"] = int(att_d["crits"]) + 1
				dfn_d["ward_absorbed"] = float(dfn_d["ward_absorbed"]) + float(rd.get("ward_sh", 0.0))
				dfn_d["body_absorbed"] = float(dfn_d["body_absorbed"]) + float(rd.get("body_sh", 0.0))
				dfn_d["ward_drain"] = float(dfn_d["ward_drain"]) + float(rd.get("ward_drain", 0.0))
			"fatigue":
				if not vals.is_empty():
					var fd: Dictionary = stats[side_u] as Dictionary
					fd["fatigue"] = float(fd["fatigue"]) + float(vals[0])
			"evade":
				# FightCore emits LK_EVADE with side = defender and other = "".
				# Credit the defender (`side_u`) by default; only honor `other` when explicitly "A" or "B".
				var ev_side: String = str(rd.get("other", "")).to_upper()
				if ev_side != "A" and ev_side != "B":
					ev_side = side_u
				var ed: Dictionary = stats[ev_side] as Dictionary
				ed["evades"] = int(ed["evades"]) + 1
				var hk_ev: String = str(rd.get("hit_kind", "")).strip_edges().to_lower()
				if hk_ev == "decoy":
					ed["evade_decoy"] = int(ed["evade_decoy"]) + 1
				elif hk_ev == "untargetable":
					ed["evade_untargetable"] = int(ed["evade_untargetable"]) + 1
				else:
					ed["evade_rolled"] = int(ed["evade_rolled"]) + 1
	var build_side := func(side_u: String, fe: FighterEnd) -> Dictionary:
		var st: Dictionary = stats[side_u] as Dictionary
		var fat: float = fe.fatigue if (fe != null and fe.fatigue > 0.0) else float(st["fatigue"])
		var dry_ms: int = int(fe.dry_at_ms) if fe != null else -1
		var w_paid: float = fe.ward_paid if fe != null else 0.0
		var misses_v: Variant = r.art_miss_summary.get(side_u, null) if r != null else null
		var misses: Dictionary = misses_v as Dictionary if misses_v is Dictionary else {}
		var nf_v: Variant = r.talisman_non_fire_reasons.get(side_u, null) if r != null else null
		var nf_out: Variant = (
			(nf_v as Dictionary).duplicate(true)
			if nf_v is Dictionary
			else ((nf_v as Array).duplicate(true) if nf_v is Array else {})
		)
		return {
			"dry_at_ms": dry_ms,
			"went_dry": dry_ms >= 0,
			"total_fatigue_damage": fat,
			"evade_count": int(st["evades"]),
			"evade_rolled_count": int(st["evade_rolled"]),
			"evade_decoy_count": int(st["evade_decoy"]),
			"evade_untargetable_count": int(st["evade_untargetable"]),
			"first_missed_art": _first_missed_enabler(misses, rows, side_u, lib),
			"ward_qi_absorbed": float(st["ward_absorbed"]),
			"ward_drain": float(st["ward_drain"]),
			"ward_paid": w_paid,
			"body_shield_absorbed": float(st["body_absorbed"]),
			"crit_count": int(st["crits"]),
			"hit_count": int(st["hits"]),
			"life_cost_years": float(r.life_costs.get(side_u, 0.0)) if r != null else 0.0,
			"talisman_non_fire_reasons": nf_out,
		}
	var sum_a: Dictionary = build_side.call("A", r.a_end if r != null else null)
	var sum_b: Dictionary = build_side.call("B", r.b_end if r != null else null)
	return {
		"dry_at_ms": int(sum_a["dry_at_ms"]),
		"went_dry": bool(sum_a["went_dry"]),
		"total_fatigue_damage": float(sum_a["total_fatigue_damage"]),
		"evade_count": int(sum_a["evade_count"]),
		"evade_rolled_count": int(sum_a["evade_rolled_count"]),
		"evade_decoy_count": int(sum_a["evade_decoy_count"]),
		"evade_untargetable_count": int(sum_a["evade_untargetable_count"]),
		"foe_evade_count": int(sum_b["evade_count"]),
		"foe_evade_rolled_count": int(sum_b["evade_rolled_count"]),
		"foe_evade_decoy_count": int(sum_b["evade_decoy_count"]),
		"foe_evade_untargetable_count": int(sum_b["evade_untargetable_count"]),
		"first_missed_art": Dictionary(sum_a["first_missed_art"]).duplicate(true),
		"ward_qi_absorbed": float(sum_a["ward_qi_absorbed"]),
		"ward_paid": float(sum_a["ward_paid"]),
		"body_shield_absorbed": float(sum_a["body_shield_absorbed"]),
		"deciding_layer": int(r.deciding_layer) if r != null else -1,
		"a": sum_a,
		"b": sum_b,
	}


static func _parse_fight_situation_enum(sit_s: String) -> int:
	match sit_s.strip_edges().to_lower():
		"ambush":
			return FightRequest.Situation.AMBUSH
		"blind":
			return FightRequest.Situation.BLIND
		_:
			return FightRequest.Situation.FORESEEN


static func _clone_profile_for_diagram_read(prof: FighterProfile) -> FighterProfile:
	var cp := FighterProfile.new()
	cp.id = prof.id
	cp.realm = prof.realm
	cp.reserved = prof.reserved
	cp.diagram_always = prof.diagram_always
	cp.formation_standing = prof.formation_standing
	cp.phu_bao = prof.phu_bao.duplicate(true)
	cp.phu_bao_guards = prof.phu_bao_guards.duplicate()
	cp.phu_bao_gate_conds = prof.phu_bao_gate_conds.duplicate()
	cp.feeds = prof.feeds.duplicate(true)
	var cloned_arts: Array[ArtDef] = []
	for a in prof.arts:
		if a == null:
			continue
		var ca := ArtDef.new()
		for prop in a.get_property_list():
			if (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
				var nm: String = str(prop.name)
				ca.set(nm, a.get(nm))
		if a.has_meta(&"has_user_guard"):
			ca.set_meta(&"has_user_guard", a.get_meta(&"has_user_guard"))
		cloned_arts.append(ca)
	cp.arts = cloned_arts
	return cp


static func _read_diagram_info_non_mutating(
	gd: GameData,
	db: WorldDB,
	c: Character,
	prof: FighterProfile,
	sheet: StatSheet,
	sit_enum: int,
	supplied: Dictionary = {},
	already_applied: bool = false
) -> Dictionary:
	if not supplied.is_empty():
		return supplied.duplicate(true)
	var clone_p: FighterProfile = _clone_profile_for_diagram_read(prof)
	if already_applied:
		# Already-compiled snapshot profiles already include their applied diagram's reservation.
		var eff: float = sheet.total("reserve_eff_pct") if sheet != null else 0.0
		for cand in Diagrams.resolve_preset_candidates(c, db, sit_enum, clone_p.diagram_always, {}):
			var cset: Dictionary = cand[0] as Dictionary
			if not Diagrams.is_preset_owned(db, c, cset):
				continue
			var rec_c: Dictionary = Dictionary(cset.get("record", {}))
			if rec_c.is_empty() and str(cset.get("id", "")) != "":
				rec_c = Diagrams.record_of(gd, str(cset.id))
			if not rec_c.is_empty():
				clone_p.reserved = maxf(0.0, clone_p.reserved - Diagrams.reserved(rec_c, eff))
				break
	return Diagrams.compile_for_info(gd, db, c, clone_p, sheet, sit_enum, -1, [])


static func _resolve_display_diagram_preset(
	db: WorldDB, c: Character, prof: FighterProfile, sit_enum: int, applied_id: String
) -> Dictionary:
	if c == null:
		return {}
	if not Diagrams.is_player_character(db, c):
		return c.diagram
	var cands: Array = Diagrams.resolve_preset_candidates(c, db, sit_enum, prof.diagram_always if prof != null else false, {})
	if applied_id != "":
		for cand in cands:
			var cset: Dictionary = cand[0] as Dictionary
			if str(cset.get("id", "")) == applied_id:
				return cset
	if not cands.is_empty():
		return (cands[0] as Array)[0] as Dictionary
	return Diagrams.player_foreseen_preset(c) if sit_enum == FightRequest.Situation.FORESEEN else Diagrams.player_ambush_preset(c)


## Pure read-only serializer building the canonical [FightScreen] DTO from any resolved [FightResult]
## (shared by [method practice_fight] and live Event/Quest combat via [method fight_view_from_snapshot]; MP-01).
static func serialize_fight_view(
	s: GameSession,
	a_char: Character,
	b_char: Character,
	a: FighterProfile,
	b: FighterProfile,
	player_sheet: StatSheet,
	foe_sheet: StatSheet,
	r: FightResult,
	fight_prep: Dictionary = {},
	extra: Dictionary = {}
) -> Dictionary:
	if s == null or s.gd == null or s.db == null or a_char == null or b_char == null or a == null or b == null or r == null:
		return {"ok": false, "reason": "Fight snapshot incomplete."}
	var sit_s: String = str(extra.get("situation", fight_prep.get("situation", "foreseen"))).strip_edges().to_lower()
	if sit_s == "":
		sit_s = "foreseen"
	var sit_enum: int = _parse_fight_situation_enum(sit_s)
	var is_snap: bool = bool(extra.get("is_live_fight", false)) or bool(extra.get("from_snapshot", false))
	var sup_da: Dictionary = Dictionary(extra.get("diagram_a", {})) if extra.get("diagram_a") is Dictionary else {}
	var sup_db: Dictionary = Dictionary(extra.get("diagram_b", {})) if extra.get("diagram_b") is Dictionary else {}
	# Pure non-mutating diagram metadata read: NEVER mutates `a` or `b` (Council WB-P1-03).
	var dinfo := {
		"a": _read_diagram_info_non_mutating(s.gd, s.db, a_char, a, player_sheet, sit_enum, sup_da, is_snap),
		"b": _read_diagram_info_non_mutating(s.gd, s.db, b_char, b, foe_sheet, FightRequest.Situation.FORESEEN, sup_db, is_snap),
	}
	var cinfo := {
		"a": FighterCompiler.compile_companions(a_char, s.gd, s.db, player_sheet, fight_prep),
		"b": FighterCompiler.compile_companions(b_char, s.gd, s.db, foe_sheet)
	}
	var rows: Array = []
	for row in r.log_rows:
		var vals: Array = Array(row.values)
		var rdict := {
			"kind": FightLogRow.Kind.keys()[row.kind].to_lower(),
			"t_ms": row.t_ms,
			"side": row.side,
			"other": row.other,
			"art": str(row.art_id),
			"hit_kind": str(row.hit_kind),
			"values": vals
		}
		if row.kind == FightLogRow.Kind.HIT:
			var hit_crit: bool = row.is_crit or (vals.size() > 6 and float(vals[6]) > 0.5)
			var hit_ward_sh: float = (
				row.ward_sh if not is_zero_approx(row.ward_sh) else (float(vals[7]) if vals.size() > 7 else 0.0)
			)
			var hit_body_sh: float = (
				row.body_sh if not is_zero_approx(row.body_sh) else (float(vals[8]) if vals.size() > 8 else 0.0)
			)
			var hit_ward_dr: float = (
				row.ward_drain if not is_zero_approx(row.ward_drain) else (float(vals[9]) if vals.size() > 9 else 0.0)
			)
			rdict["is_crit"] = hit_crit
			rdict["ward_sh"] = hit_ward_sh
			rdict["body_sh"] = hit_body_sh
			rdict["ward_drain"] = hit_ward_dr
		rows.append(rdict)
	var ce_file: Dictionary = s.gd.file("combat_engine") if s.gd.registry.has_file("combat_engine") else {}
	var scope_el: Dictionary = _as_dict(_as_dict(ce_file.get("CHARACTER_MODS", null)).get("scope_element", null))
	var icon_cache: Dictionary = _icon_cache(s)
	var lib: Dictionary = s.gd.file("combat_library").get("arts", {})
	var side_info := func(c: Character, prof: FighterProfile) -> Dictionary:
		var is_a: bool = c == a_char
		var side_k: String = "a" if is_a else "b"
		var side_sh: StatSheet = player_sheet if is_a else foe_sheet
		var arts: Array = []
		var effect_info := {}
		for e in prof.effects:
			effect_info[str(e.id)] = effect_of(s.gd, str(e.id))
		var dnames: Dictionary = {}
		for x in prof.arts:
			var aid: String = str(x.id)
			var rec: Dictionary = lib.get(aid, {})
			var aname: String = str(rec.get("name", ""))
			var aicon: String = art_icon(aid, icon_cache)
			arts.append(
				{
					"id": aid,
					"name": aname,
					"rule": str(rec.get("rule", "")),
					"cd": x.cd,
					"cost": x.cost,
					"element": str(x.element),
					"dtype": str(x.dtype),
					"charges": x.charges,
					"steps": x.steps.size(),
					"empower": x.empower.size(),
					"heal": x.heal,
					"pool": str(x.pool),
					"statuses": x.statuses.map(func(st): return st.id)
				}
			)
			dnames[aid] = {
				"name": aname,
				"icon": aicon,
				"tags": Array(x.tags_s).duplicate(),
				"is_talisman": x.is_talisman,
				"talisman_free_slot": x.talisman_free_slot,
				"free_slot_kind": str(x.free_slot_kind),
			}
			for ef in Array(rec.get("effects", [])):
				if ef is Dictionary and str((ef as Dictionary).get("id", "")) != "":
					var eid: String = str((ef as Dictionary).get("id", ""))
					var einfo: Dictionary = effect_info.get(eid, effect_of(s.gd, eid))
					einfo["art_id"] = aid
					if aicon != "":
						einfo["art_icon"] = aicon
					else:
						einfo.erase("art_icon")
					effect_info[eid] = einfo
		var wards: Array = prof.wards.map(
			func(w):
				return {
					"id": w.id,
					"model": ExtraWardDef.Model.keys()[w.model].to_lower(),
					"cost": w.cost,
					"drain": w.drain,
					"cooldown": w.cooldown,
					"up": w.up,
					"shield": w.shield,
					"block": w.block,
					"evade": w.evade
				}
		)
		var shields: Array = prof.shields.map(
			func(sh): return {"size": sh.size, "body": sh.body, "standing": sh.standing, "pieces": sh.pieces}
		)
		var di: Dictionary = dinfo.get(side_k, {})
		var applied_did: String = str(di.get("id", "")) if bool(di.get("applied", false)) else ""
		var drec: Dictionary = Diagrams.record_of(s.gd, applied_did) if applied_did != "" else {}
		var side_sit_enum: int = sit_enum if is_a else FightRequest.Situation.FORESEEN
		var c_preset: Dictionary = _resolve_display_diagram_preset(s.db, c, prof, side_sit_enum, applied_did)
		var dview: Dictionary = diagram_view(
			s.gd, c, drec, int(c_preset.get("level", 1)), Array(c_preset.get("placement", [])), dnames, 0, side_sh
		)
		if not dview.is_empty():
			dview["share"] = float(di.get("share", 1.0))
			dview["laid"] = bool(di.get("laid", false))
			dview["situation"] = sit_s if is_a else "foreseen"
		var ci: Dictionary = cinfo.get(side_k, {})
		var roots_grade: String = ""
		var roots_list: Array = []
		if c.linh_can != null:
			const GRADE_LABELS := {
				1: "Single Root", 2: "Dual Root", 3: "Triple Root", 4: "Quad Root", 5: "Five-Element Root"
			}
			var bc: int = c.linh_can.base_count()
			if GRADE_LABELS.has(bc):
				roots_grade = str(GRADE_LABELS[bc])
			else:
				var tn: String = c.linh_can.tier_name(s.gd)
				if tn != "" and tn != "Mortal":
					roots_grade = tn
			for e in s.gd.element_cycle():
				if c.linh_can.elements.has(e):
					roots_list.append(
						{
							"id": str(e),
							"label": s.gd.element_label(str(e)),
							"purity": c.linh_can.purity(str(e)),
							"variant": false
						}
					)
			for def in s.gd.variant_defs():
				if c.linh_can.variants.has(str(def.id)):
					roots_list.append(
						{
							"id": str(def.id),
							"label": s.gd.element_label(str(def.id)),
							"purity": c.linh_can.purity(str(def.id)),
							"variant": true
						}
					)
		var techniques: Array = []
		var seen_tech: Dictionary = {}
		for tk_raw in [c.main_tech, c.second_tech] + c.aux_tech + c.techniques.keys():
			var tkey: String = str(tk_raw)
			if tkey == "" or seen_tech.has(tkey):
				continue
			seen_tech[tkey] = true
			var te: Variant = c.techniques.get(tkey, null)
			if te is Dictionary:
				var tdef: Variant = (te as Dictionary).get("def", {})
				var tname: String = str((tdef as Dictionary).get("name", tkey)) if tdef is Dictionary else tkey
				if tname != "":
					techniques.append(tname)
		var side_prep: Dictionary = fight_prep if is_a else {}
		var skip_cons: bool = (
			bool(side_prep.get("exclude_consumables", false)) or bool(side_prep.get("for_ranking", false))
		)
		var stock_cap: int = Talismans.fight_stock_cap(side_sh, s.gd)
		var slotted_combat: Array = []
		var slotted_phu_bao: Dictionary = {}
		if not skip_cons:
			for raw_st in c.slotted_talismans:
				if not (raw_st is Dictionary):
					continue
				var st: Dictionary = (raw_st as Dictionary).duplicate(true)
				var tpl: String = str(st.get("template", ""))
				var tdef: Dictionary = Talismans.def_of(s.gd, tpl) if tpl != "" else {}
				if tdef.is_empty():
					continue
				var qty: int = Talismans.owned_talisman_qty(s.db, c.id, tpl, int(st.get("tier", 0)))
				var uses: int = mini(maxi(0, qty), stock_cap)
				var raw_el: String = str(tdef.get("element", "")).to_lower()
				st.merge(
					{
						"name": str(tdef.get("name", tpl)),
						"owned_qty": qty,
						"uses_per_fight": uses,
						"uses": uses,
						"remaining": uses,
						"category": str(tdef.get("category", "slotted_combat")),
						"element": str(scope_el.get(raw_el, raw_el)).to_lower()
					},
					true
				)
				slotted_combat.append(st)
			if c.slotted_phu_bao is Dictionary and not c.slotted_phu_bao.is_empty():
				var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
				var pb_rec: Dictionary = s.db.get_record("items", pb_id) if pb_id != "" else {}
				var pb_charges: int = int(pb_rec.get("charges", 0))
				if not pb_rec.is_empty() and bool(pb_rec.get("is_phu_bao", false)) and pb_charges > 0:
					var pb_tier: int = int(pb_rec.get("tier", 2))
					var pb_blind_auto: bool = bool(
						c.slotted_phu_bao.get("blind_auto_arm", pb_rec.get("blind_auto_arm", true))
					)
					var pb_armed: bool = (
						pb_blind_auto
						if str(side_prep.get("situation", "foreseen")).to_lower() == "blind"
						else bool(side_prep.get("phu_bao_armed", false))
					)
					var pb_raw_el: String = str(pb_rec.get("sealed_element", "")).to_lower()
					slotted_phu_bao = {
						"item_id": pb_id,
						"name": str(pb_rec.get("name", "Talisman Treasure")),
						"tier": pb_tier,
						"owner_realm": c.realm_index,
						"charges": pb_charges,
						"start_charges": pb_charges,
						"max_charges": int(pb_rec.get("max_charges", 3)),
						"sealed_art_id": str(pb_rec.get("sealed_art_id", "")),
						"sealed_element": str(scope_el.get(pb_raw_el, pb_raw_el)).to_lower(),
						"gap": maxi(0, pb_tier - c.realm_index),
						"armed": pb_armed,
						"blind_auto_arm": pb_blind_auto,
						"safety_latch_armed": pb_armed,
						"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])).duplicate(true),
					}
		return {
			"name": c.name,
			"realm": s.gd.realm_label(c.realm_index, c.stage),
			"roots": c.linh_can.describe(s.gd),
			"roots_grade": roots_grade,
			"roots_list": roots_list,
			"sect_name": str(s.db.get_record("sects", c.sect_id).get("name", "")) if c.sect_id != "" else "",
			"techniques": techniques,
			"portrait": _portrait_for_character(s, c),
			"diagram": dview,
			"diagram_lines": Array(di.get("lines", [])),
			"arts": arts,
			"companions": Array(ci.get("side_info_companions", [])).duplicate(true),
			"overload_notes": Array(ci.get("overload_notes", [])).duplicate(),
			"wards": wards,
			"shields": shields,
			"body_shield": prof.body_shield,
			"block": prof.block,
			"evade": prof.evade,
			"crit": prof.crit,
			"reserved": prof.reserved,
			"feeds": prof.feeds.duplicate(true),
			"effects": prof.effects.map(func(e): return e.id),
			"effect_info": effect_info,
			"items": [],
			"slotted_combat": slotted_combat,
			"slotted_phu_bao": slotted_phu_bao,
			"sheet":
			{
				"ward_pts": prof.ward_pts,
				"ward_layer": prof.ward_layer,
				"drain": prof.drain,
				"resist": prof.resist.duplicate(),
				"soul_res": prof.soul_res,
				"divine_sense": prof.divine_sense,
				"crit_mult": prof.crit_mult,
				"hregen": prof.hregen,
				"healing": prof.healing,
				"power": (
					str(s.power_of_person(c.id).get("text", ""))
					if (
						c != null
						and str(c.id) != ""
						and not str(c.id).begins_with("ref_dummy:")
						and not s.db.peek_record("people", c.id).is_empty()
					)
					else ""
				)
			}
		}
	var loc_id_fight: String = ""
	if s != null and s.player != null and str(s.player.location_id) != "":
		loc_id_fight = str(s.player.location_id)
	elif a_char != null and str(a_char.location_id) != "":
		loc_id_fight = str(a_char.location_id)
	var loc_place: Dictionary = (
		s.db.peek_record("places", loc_id_fight)
		if (s != null and s.db != null and loc_id_fight != "")
		else {}
	)
	var place_cid: int = int(loc_place.get("continent_id", -1)) if not loc_place.is_empty() else -1
	var place_reg: String = str(loc_place.get("region_id", "")) if not loc_place.is_empty() else ""
	var out := {
		"ok": true,
		"rows": rows,
		"a": side_info.call(a_char, a),
		"b": side_info.call(b_char, b),
		"winner": r.win_code(),
		"ending": FightResult.Ending.keys()[r.ending].to_lower(),
		"t_ms": int(r.t_ms),
		"seconds": r.seconds,
		"fled_side": str(r.fled_side),
		"timed_out": bool(r.timed_out),
		"deciding_layer": int(r.deciding_layer),
		"notes": Array(r.notes),
		"talisman_usages": Dictionary(r.talisman_usages).duplicate(true),
		"talisman_non_fire_reasons": Dictionary(r.talisman_non_fire_reasons).duplicate(true),
		"phu_bao_charges_used": Dictionary(r.phu_bao_charges_used).duplicate(true),
		"blood_essence_hp_paid": Dictionary(r.blood_essence_hp_paid).duplicate(true),
		"life_costs": Dictionary(r.life_costs).duplicate(true),
		"art_miss_summary": Dictionary(r.art_miss_summary).duplicate(true),
		"last_seen_foe_art_id": Dictionary(r.last_seen_foe_art_id).duplicate(true),
		"a_end": _serialize_fighter_end(r.a_end, r, "A"),
		"b_end": _serialize_fighter_end(r.b_end, r, "B"),
		"autopsy_summary": _build_autopsy_summary(r, rows, lib),
		"engine_rules": _extract_combat_engine_rules(ce_file),
		"place_continent_id": place_cid,
		"region_id": place_reg,
		"is_tribulation": false,
	}
	if not extra.is_empty():
		out.merge(extra, true)
	return out


## Builds a live-fight [FightScreen] DTO from [method EventResolver.last_fight_snapshot] with zero recomputation (MP-01).
static func fight_view_from_snapshot(s: GameSession, snap: Dictionary) -> Dictionary:
	if s == null or snap.is_empty():
		return {"ok": false, "reason": "No fight snapshot."}
	var r: FightResult = snap.get("result", null) as FightResult
	var a_char: Character = snap.get("a_char", null) as Character
	var b_char: Character = snap.get("b_char", null) as Character
	var a_prof: FighterProfile = snap.get("a_profile", null) as FighterProfile
	var b_prof: FighterProfile = snap.get("b_profile", null) as FighterProfile
	var a_sheet: StatSheet = snap.get("a_sheet", null) as StatSheet
	var b_sheet: StatSheet = snap.get("b_sheet", null) as StatSheet
	if r == null or a_char == null or b_char == null or a_prof == null or b_prof == null:
		return {"ok": false, "reason": "Incomplete fight snapshot."}
	if a_sheet == null:
		a_sheet = (
			s.sheet()
			if (s.player != null and a_char == s.player)
			else (s.builds.sheet_of(a_char) if s.builds != null else null)
		)
	if b_sheet == null:
		b_sheet = s.builds.sheet_of(b_char) if s.builds != null else null
	var extra := {
		"is_live_fight": true,
		"from_snapshot": true,
		"auto_play": true,
		"situation": str(snap.get("situation", "foreseen")),
		"situation_raw": str(snap.get("situation_raw", snap.get("situation", "foreseen"))),
		"blind": bool(snap.get("blind", false)),
		"belt_pill_used": Dictionary(snap.get("belt_pill_used", {})).duplicate(true),
	}
	if snap.get("diagram_a") is Dictionary and not (snap["diagram_a"] as Dictionary).is_empty():
		extra["diagram_a"] = (snap["diagram_a"] as Dictionary).duplicate(true)
	if snap.get("diagram_b") is Dictionary and not (snap["diagram_b"] as Dictionary).is_empty():
		extra["diagram_b"] = (snap["diagram_b"] as Dictionary).duplicate(true)
	return serialize_fight_view(
		s, a_char, b_char, a_prof, b_prof, a_sheet, b_sheet, r, Dictionary(snap.get("fight_prep_a", {})), extra
	)


## Pure read-only inspection of whether pending-event choice [param index] triggers a combat check
## and whether FightPrepOverlay should be shown (MP-01, ADR-0006).
static func inspect_event_combat_choice(s: GameSession, index: int) -> Dictionary:
	if s == null or s.player == null or not s.has_pending_event() or s.resolver == null:
		return {"is_combat": false, "skip_prep": true}
	if s.resolver.has_method(&"inspect_combat_choice"):
		var res: Variant = s.resolver.call(&"inspect_combat_choice", s.player, s.pending_event, index)
		if res is Dictionary:
			return (res as Dictionary).duplicate(true)
	var choices: Array = Array(s.pending_event.get("choices", []))
	if index < 0 or index >= choices.size() or not (choices[index] is Dictionary):
		return {"is_combat": false, "skip_prep": true}
	var chk: Dictionary = Dictionary((choices[index] as Dictionary).get("check", {}))
	if str(chk.get("type", "")) != "combat":
		return {"is_combat": false, "skip_prep": true}
	var sit: String = str(chk.get("situation", "foreseen")).strip_edges().to_lower()
	return {
		"is_combat": true,
		"enemy_id": str(chk.get("enemy", "")),
		"situation": sit,
		"situation_raw": sit,
		"ground_tags": Array(chk.get("ground_tags", [])).duplicate(),
		"no_heal": bool(chk.get("no_heal", false)),
		"skip_prep": sit == "blind",
		"alarm_stepped": false,
	}


static func _is_secret_enemy(
	s: GameSession, enemy_id: String, ci: Dictionary, check_pending_event: bool = true
) -> bool:
	if (
		bool(ci.get("is_tribulation", false))
		or bool(ci.get("hidden_enemy", false))
		or (check_pending_event and s != null and bool(s.pending_event.get("is_tribulation", false)))
		or (check_pending_event and s != null and bool(s.pending_event.get("hidden_enemy", false)))
		or enemy_id.begins_with("tk_")
		or enemy_id == "tribulation"
	):
		return true
	if enemy_id != "" and s != null and s.db != null:
		var prec: Dictionary = s.db.peek_record("people", enemy_id)
		if (
			not prec.is_empty()
			and (
				bool(prec.get("hidden_boss", false))
				or bool(prec.get("boss_secret", false))
				or bool(prec.get("is_tribulation_boss", false))
			)
		):
			return true
	return false


static func _is_safe_pct_display(sv: String) -> bool:
	var t: String = sv.strip_edges()
	if t == "" or t.length() > 16:
		return false
	for idx in t.length():
		var ch: String = t.substr(idx, 1)
		if not ("0123456789%<>.+- ".contains(ch)):
			return false
	return true


static func _is_safe_key_token(sv: String) -> bool:
	var t: String = sv.strip_edges()
	if t == "" or t.length() > 64:
		return false
	for idx in t.length():
		var ch: String = t.substr(idx, 1)
		if not ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-".contains(ch)):
			return false
	return true


static func _situation_prep_rank(sit: String) -> int:
	match sit.strip_edges().to_lower():
		"foreseen":
			return 2
		"ambush":
			return 1
		"blind":
			return 0
		_:
			return -1


static func _sanitize_odds_preview(odds_preview: Dictionary, is_secret: bool) -> Dictionary:
	var src: Dictionary = Dictionary(odds_preview.get("fight_odds", odds_preview))
	const SAFE_NUM_KEYS := [
		"chance",
		"p_hat",
		"win_chance",
		"win_pct",
		"draw_chance",
		"draw_pct",
		"loss_chance",
		"loss_pct",
		"wins",
		"draws",
		"losses",
		"samples",
		"n_trials",
		"ci_lo",
		"ci_hi",
		"ci_half",
		"ci_half_width",
		"ci_95",
		"ci_pct",
		"wilson_floor_pct",
		"wilson_ceil_pct",
		"wilson_lo",
		"e_qual",
		"estimated_win_hint",
		"rating_gap",
		"lethal_chance",
		"flee_chance",
		"median_s",
		"band_rank",
		"sit_a",
		"sit_b",
	]
	const SAFE_BOOL_KEYS := ["estimated", "ok", "ran", "alarm_stepped"]
	const SAFE_MODE_VALUES := ["trial_fights", "qualitative_band", "stat", "none", "locked", "unavailable"]
	const SAFE_SIT_VALUES := ["foreseen", "ambush", "blind"]
	const SAFE_BAND_VALUES := [
		"none", "low", "medium", "high", "can_kill",
		"overwhelming", "favored", "even", "risky", "deadly", "unknown", "veiled",
	]
	const SAFE_BAND_LABELS := ["Overwhelming", "Favored", "Even", "Risky", "Deadly", "Unknown", "Veiled"]
	var clean: Dictionary = {}
	for k in SAFE_NUM_KEYS:
		if src.has(k):
			var v: Variant = src[k]
			if v is float or v is int:
				clean[k] = v
	for k in SAFE_BOOL_KEYS:
		if src.has(k) and src[k] is bool:
			clean[k] = bool(src[k])
	if not is_secret and src.has("enemy_talisman_caution") and src["enemy_talisman_caution"] is bool:
		clean["enemy_talisman_caution"] = bool(src["enemy_talisman_caution"])
	if src.has("mode") and src["mode"] is String:
		var mv: String = str(src["mode"]).strip_edges().to_lower()
		if SAFE_MODE_VALUES.has(mv):
			clean["mode"] = mv
	if src.has("situation") and src["situation"] is String:
		var sitv: String = str(src["situation"]).strip_edges().to_lower()
		if SAFE_SIT_VALUES.has(sitv):
			clean["situation"] = sitv
	for bk in ["band", "band_key", "confidence", "tier"]:
		if src.has(bk) and src[bk] is String:
			var sv: String = str(src[bk]).strip_edges().to_lower()
			if not is_secret or SAFE_BAND_VALUES.has(sv):
				if SAFE_BAND_VALUES.has(sv) or sv in ["low", "medium", "high", "rough", "exact", "qualitative"]:
					clean[bk] = sv
	if not is_secret:
		if src.has("band_label") and src["band_label"] is String:
			var blv: String = str(src["band_label"]).strip_edges()
			if SAFE_BAND_LABELS.has(blv):
				clean["band_label"] = blv
		if src.has("display_pct") and src["display_pct"] is String:
			var dp: String = str(src["display_pct"]).strip_edges()
			if _is_safe_pct_display(dp):
				clean["display_pct"] = dp
		for kk in ["display_key", "enemy_caution_key"]:
			if src.has(kk) and src[kk] is String:
				var kv: String = str(src[kk]).strip_edges()
				if _is_safe_key_token(kv):
					clean[kk] = kv
	return clean


static func _enemy_intel_summary(
	s: GameSession, enemy_id: String, ci: Dictionary, sit: String = "foreseen", is_secret_override: Variant = null
) -> Dictionary:
	var sit_l: String = sit.strip_edges().to_lower()
	if sit_l == "":
		sit_l = "foreseen"
	var hidden_ev: bool = (
		bool(is_secret_override)
		if is_secret_override is bool
		else _is_secret_enemy(s, enemy_id, ci)
	)
	var secret_out := {
		"available": false,
		"boss_secrecy_preserved": true,
		"hidden": true,
		"veiled": true,
		"intel_level": "secret",
		"enemy_id": "",
		"name": "",
		"realm_index": -1,
		"stage": -1,
		"realm_label": "",
		"offense_layers": {"body_pct": 0.0, "qi_pct": 0.0, "soul_pct": 0.0},
		"dominant_elements": [],
		"ward_intent": "veiled",
		"ward_pts": 0.0,
		"body_shield_pct": 0.0,
		"ward_shield_count": 0,
		"extra_ward_count": 0,
		"curse_tags": [],
	}
	if hidden_ev:
		return secret_out
	if sit_l == "blind":
		return {
			"available": false,
			"boss_secrecy_preserved": false,
			"hidden": true,
			"veiled": true,
			"intel_level": "blind",
			"enemy_id": "",
			"name": "",
			"realm_index": -1,
			"stage": -1,
			"realm_label": "",
			"offense_layers": {"body_pct": 0.0, "qi_pct": 0.0, "soul_pct": 0.0},
			"dominant_elements": [],
			"ward_intent": "veiled",
			"ward_pts": 0.0,
			"body_shield_pct": 0.0,
			"ward_shield_count": 0,
			"extra_ward_count": 0,
			"curse_tags": [],
		}
	if enemy_id == "" or s == null or s.db == null or s.gd == null:
		return {
			"available": false,
			"boss_secrecy_preserved": false,
			"hidden": false,
			"veiled": false,
			"intel_level": sit_l,
			"enemy_id": enemy_id,
			"name": "",
			"realm_index": -1,
			"stage": -1,
			"realm_label": "",
			"offense_layers": {"body_pct": 0.0, "qi_pct": 0.0, "soul_pct": 0.0},
			"dominant_elements": [],
			"ward_intent": "none",
			"ward_pts": 0.0,
			"body_shield_pct": 0.0,
			"ward_shield_count": 0,
			"extra_ward_count": 0,
			"curse_tags": [],
		}
	var prec: Dictionary = s.db.peek_record("people", enemy_id)
	if prec.is_empty():
		return {
			"available": false,
			"boss_secrecy_preserved": false,
			"hidden": false,
			"veiled": false,
			"intel_level": sit_l,
			"enemy_id": enemy_id,
			"name": "",
			"realm_index": -1,
			"stage": -1,
			"realm_label": "",
			"offense_layers": {"body_pct": 0.0, "qi_pct": 0.0, "soul_pct": 0.0},
			"dominant_elements": [],
			"ward_intent": "none",
			"ward_pts": 0.0,
			"body_shield_pct": 0.0,
			"ward_shield_count": 0,
			"extra_ward_count": 0,
			"curse_tags": [],
		}
	if bool(prec.get("hidden_boss", false)) or bool(prec.get("boss_secret", false)) or bool(prec.get("is_tribulation_boss", false)):
		return secret_out
	if sit_l == "ambush":
		var r_idx_a: int = int(prec.get("realm_index", 0))
		var st_a: int = int(prec.get("stage", 0))
		return {
			"available": false,
			"boss_secrecy_preserved": false,
			"hidden": false,
			"veiled": true,
			"intel_level": "ambush",
			"enemy_id": enemy_id,
			"name": str(prec.get("name", "")),
			"realm_index": r_idx_a,
			"stage": st_a,
			"realm_label": s.gd.realm_label(r_idx_a, st_a),
			"offense_layers": {"body_pct": 0.0, "qi_pct": 0.0, "soul_pct": 0.0},
			"dominant_elements": [],
			"ward_intent": "veiled",
			"ward_pts": 0.0,
			"body_shield_pct": 0.0,
			"ward_shield_count": 0,
			"extra_ward_count": 0,
			"curse_tags": [],
		}
	var foe_c: Character = Character.from_dict(prec)
	var foe_sh: StatSheet = StatSheet.build(foe_c, s.gd, s.db, s.tree)
	var foe_prof: FighterProfile = FighterCompiler.compile(foe_c, s.gd, s.db, foe_sh)
	var w_body: float = 0.0
	var w_qi: float = 0.0
	var w_soul: float = 0.0
	var el_weights: Dictionary = {}
	var curse_set: Dictionary = {}
	var ce_file: Dictionary = s.gd.file("combat_engine") if s.gd.registry.has_file("combat_engine") else {}
	var status_cat: Dictionary = Dictionary(ce_file.get("STATUS", {}))
	if foe_prof != null:
		for a in foe_prof.arts:
			var wt: float = maxf(0.25, a.c) / maxf(0.5, a.cd)
			var dt: String = str(a.dtype).to_lower()
			var sp: float = clampf(a.soul_part, 0.0, 1.0)
			if dt == "soul" or a.soul_pct > 0.0:
				w_soul += wt
			elif sp > 0.0:
				w_soul += wt * sp
				if dt == "phys" or a.pool == &"hp" or a.tags_s.has("body"):
					w_body += wt * (1.0 - sp)
				else:
					w_qi += wt * (1.0 - sp)
			elif dt == "phys" or a.pool == &"hp" or a.tags_s.has("body"):
				w_body += wt
			else:
				w_qi += wt
			var el_s: String = str(a.element).to_lower()
			if el_s != "":
				el_weights[el_s] = float(el_weights.get(el_s, 0.0)) + wt
			for st in a.statuses:
				var sid: String = str(st.id)
				if sid != "":
					var sdef: Dictionary = Dictionary(status_cat.get(sid, {}))
					if sdef.is_empty() or str(sdef.get("kind", "curse")) == "curse":
						curse_set[sid] = true
		for comp in foe_prof.companions:
			var cwt: float = maxf(0.1, comp.c) / maxf(0.5, comp.cd)
			if str(comp.dtype).to_lower() == "phys":
				w_body += cwt
			elif str(comp.dtype).to_lower() == "soul":
				w_soul += cwt
			else:
				w_qi += cwt
	var w_tot: float = w_body + w_qi + w_soul
	var body_pct: float = snappedf(w_body / w_tot * 100.0, 0.1) if w_tot > 1e-6 else 50.0
	var qi_pct: float = snappedf(w_qi / w_tot * 100.0, 0.1) if w_tot > 1e-6 else 50.0
	var soul_pct: float = snappedf(maxf(0.0, 100.0 - body_pct - qi_pct), 0.1) if w_tot > 1e-6 else 0.0
	if el_weights.is_empty() and foe_c.linh_can != null:
		for ek in foe_c.linh_can.elements:
			var pval: float = foe_c.linh_can.purity(str(ek))
			if pval > 0.0:
				el_weights[str(ek)] = pval
	var el_pairs: Array = []
	for ek in el_weights:
		el_pairs.append([str(ek), float(el_weights[ek])])
	el_pairs.sort_custom(
		func(x: Array, y: Array) -> bool:
			return float(x[1]) > float(y[1]) if not is_equal_approx(float(x[1]), float(y[1])) else str(x[0]) < str(y[0])
	)
	var dom_els: Array = []
	for i in mini(3, el_pairs.size()):
		var eid: String = str((el_pairs[i] as Array)[0])
		dom_els.append({"id": eid, "label": s.gd.element_label(eid)})
	var ward_intent: String = "none"
	var w_pts: float = foe_prof.ward_pts if foe_prof != null else 0.0
	var bs_pct: float = (foe_prof.body_shield * 100.0) if foe_prof != null else 0.0
	if foe_prof != null:
		if foe_prof.cleanse_pulse > 0:
			ward_intent = "cleanse_ward"
		elif not foe_prof.wards.is_empty():
			ward_intent = "extra_wards"
		elif foe_prof.body_shield >= 0.15:
			ward_intent = "body_shield"
		elif foe_prof.ward_pts >= 400.0 or not foe_prof.shields.is_empty():
			ward_intent = "heavy_ward"
		elif foe_prof.ward_pts > 0.0:
			ward_intent = "light_ward"
	var curse_tags: Array = curse_set.keys()
	curse_tags.sort()
	return {
		"available": true,
		"boss_secrecy_preserved": false,
		"hidden": false,
		"veiled": false,
		"intel_level": "foreseen",
		"enemy_id": enemy_id,
		"name": foe_c.name,
		"realm_index": foe_c.realm_index,
		"stage": foe_c.stage,
		"realm_label": s.gd.realm_label(foe_c.realm_index, foe_c.stage),
		"offense_layers": {"body_pct": body_pct, "qi_pct": qi_pct, "soul_pct": soul_pct},
		"dominant_elements": dom_els,
		"ward_intent": ward_intent,
		"ward_pts": snappedf(w_pts, 0.1),
		"body_shield_pct": snappedf(bs_pct, 0.1),
		"ward_shield_count": foe_prof.shields.size() if foe_prof != null else 0,
		"extra_ward_count": foe_prof.wards.size() if foe_prof != null else 0,
		"curse_tags": curse_tags,
	}


static func _fight_prep_companions(
	s: GameSession, sh: StatSheet, fp_dict: Dictionary, sit: String, encounter_kind: String = "combat"
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var is_blind: bool = sit == "blind"
	var is_foreseen: bool = sit == "" or sit == "foreseen"
	var eff_kind: String = encounter_kind.strip_edges().to_lower()
	if eff_kind == "":
		eff_kind = "combat"
	var is_spar: bool = eff_kind == "spar"
	var beast_cfg: Dictionary = gd.file("creatures_linh_thu") if gd.registry.has_file("creatures_linh_thu") else {}
	var insect_cfg: Dictionary = gd.file("creatures_linh_trung") if gd.registry.has_file("creatures_linh_trung") else {}
	var comp_hp_pct: float = sh.total("companion_health_pct") if sh != null else 0.0
	var f6_loss: Dictionary = CombatService.compute_f6_rates(
		"none" if is_spar else "loss", comp_hp_pct, beast_cfg, insect_cfg
	)
	var f6_narrow: Dictionary = CombatService.compute_f6_rates(
		"none" if is_spar else "narrow_win", comp_hp_pct, beast_cfg, insect_cfg
	)
	var f6_flee: Dictionary = CombatService.compute_f6_rates(
		"none" if is_spar else "flee", comp_hp_pct, beast_cfg, insect_cfg
	)

	var beast_ov: Dictionary = Dictionary(fp_dict.get("beast_active", {})) if not is_blind else {}
	var deploy_ov: Dictionary = Dictionary(fp_dict.get("deploy_overrides", {})) if not is_blind else {}
	var comp_prep: Dictionary = fp_dict.duplicate(true)
	comp_prep["situation"] = sit
	var compiled: Dictionary = FighterCompiler.compile_companions(c, gd, db, sh, comp_prep)
	var active_ids_set: Dictionary = {}
	for raw_aid in Array(compiled.get("active_beast_ids", [])):
		active_ids_set[str(raw_aid)] = true
	var n_eff_by_id: Dictionary = Dictionary(compiled.get("n_eff_by_id", {}))
	var sw_metrics: Dictionary = Dictionary(compiled.get("swarm_metrics", {}))
	var trim: Dictionary = Dictionary(sw_metrics.get("trim", {}))

	var beasts_out: Array = []
	var beast_active_map: Dictionary = {}
	var seen_b: Dictionary = {}
	for raw_bid in c.beasts:
		var bid: String = str(raw_bid)
		if bid == "" or seen_b.has(bid):
			continue
		seen_b[bid] = true
		var rec: Dictionary = db.peek_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
			continue
		var min_loy: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, rec)
		var loy: int = int(rec.get("loyalty", 0))
		var loyal: bool = loy >= min_loy
		var is_act: bool = bool(beast_ov[bid]) if beast_ov.has(bid) else bool(rec.get("active_in_combat", true))
		beast_active_map[bid] = is_act
		var bname: String = str(rec.get("nickname", ""))
		if bname == "":
			bname = str(rec.get("name", bid))
		beasts_out.append(
			{
				"id": bid,
				"name": bname,
				"realm_index": int(rec.get("realm_index", 0)),
				"realm_label": gd.realm_label(int(rec.get("realm_index", 0)), int(rec.get("stage", 0))),
				"is_natal": bool(rec.get("is_natal", false)),
				"loyalty": loy,
				"loyalty_min": min_loy,
				"loyal": loyal,
				"injured_seasons": int(rec.get("injured_seasons", 0)),
				"active": is_act,
				"effective_in_fight": active_ids_set.has(bid),
				"can_toggle": is_foreseen and loyal,
				"exempt_from_attrition": is_spar,
				"f6_loss_risk_pct": 0.0 if is_spar else snappedf(float(f6_loss.p_injure) * 100.0, 0.1),
				"f6_narrow_win_risk_pct": 0.0 if is_spar else snappedf(float(f6_narrow.p_injure) * 100.0, 0.1),
				"expected_lost": 0,
			}
		)

	var swarms_out: Array = []
	var deploy_map: Dictionary = {}
	var sp_map: Dictionary = Dictionary(insect_cfg.get("species", {}))
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var sid: String = str(col.get("species_id", col.get("species", ""))).strip_edges()
		if sid == "":
			sid = cid
		var sdef: Dictionary = Dictionary(sp_map.get(sid, {}))
		var mode_s: String = str(col.get("mode", "maintain"))
		var dormant: bool = mode_s == "dormant"
		var cnt: int = int(col.get("count", 0))
		var tier_i: int = int(col.get("tier", 0))
		var heirloom_locked: bool = bool(col.get("heirloom_locked", false)) or tier_i > c.realm_index + 1
		var deploy_locked_reason: String = ""
		var deploy_locked_reason_key: String = ""
		if not is_foreseen:
			deploy_locked_reason = "not_foreseen_prep"
			deploy_locked_reason_key = "ui.fight.prep.colony_locked_not_foreseen"
		elif cnt <= 0:
			deploy_locked_reason = "empty_colony"
			deploy_locked_reason_key = "ui.fight.prep.colony_locked_empty"
		elif heirloom_locked:
			deploy_locked_reason = "heirloom_locked"
			deploy_locked_reason_key = "ui.fight.prep.colony_locked_heirloom"
		elif dormant:
			deploy_locked_reason = "colony_dormant"
			deploy_locked_reason_key = "ui.fight.prep.colony_locked_dormant"
		var can_dep: bool = deploy_locked_reason == ""
		var dep_cur: int = int(deploy_ov[cid]) if deploy_ov.has(cid) else int(col.get("deploy_count", 0))
		if dormant or heirloom_locked or cnt <= 0:
			dep_cur = 0
		deploy_map[cid] = dep_cur
		var n_eff: int = int(n_eff_by_id.get(cid, 0))
		var sw_attr_pct: float = 0.0 if is_spar else snappedf(float(f6_loss.loss_rate) * 100.0, 0.1)
		var sw_est_defeat: int = (
			0 if is_spar else CombatService.swarm_attrition_loss(cnt, n_eff, float(f6_loss.loss_rate))
		)
		var sw_est_narrow: int = (
			0 if is_spar else CombatService.swarm_attrition_loss(cnt, n_eff, float(f6_narrow.loss_rate))
		)
		swarms_out.append(
			{
				"id": cid,
				"species_id": sid,
				"name": str(sdef.get("name", sdef.get("name_vi", sid))),
				"name_vi": str(sdef.get("name_vi", sdef.get("name", sid))),
				"tier": tier_i,
				"count": cnt,
				"mode": mode_s,
				"dormant": dormant,
				"heirloom_locked": heirloom_locked,
				"deploy_count": dep_cur,
				"n_eff": n_eff,
				"can_deploy": can_dep,
				"deploy_locked_reason": deploy_locked_reason,
				"deploy_locked_reason_key": deploy_locked_reason_key,
				"exempt_from_attrition": is_spar,
				"f6_loss_risk_pct": sw_attr_pct,
				"attrition_risk_pct": sw_attr_pct,
				"expected_lost": sw_est_defeat,
				"est_loss_on_defeat": sw_est_defeat,
				"est_loss_on_narrow_win": sw_est_narrow,
			}
		)
	return {
		"beasts": beasts_out,
		"swarms": swarms_out,
		"beast_active": beast_active_map,
		"deploy_overrides": deploy_map,
		"overload_notes": Array(compiled.get("overload_notes", [])).duplicate(),
		"swarm_budget": int(trim.get("budget", 0)),
		"swarm_raw_load": int(trim.get("raw_total_load", 0)),
		"encounter_kind": eff_kind,
		"exempt_from_attrition": is_spar,
		"f6_rates": {"loss": f6_loss, "narrow_win": f6_narrow, "flee": f6_flee},
	}


static func _saved_diagram_layouts(c: Character) -> Dictionary:
	var out: Dictionary = {}
	if c == null:
		return out
	var prop_v: Variant = c.get("diagram_layouts")
	if prop_v is Dictionary:
		for k in prop_v as Dictionary:
			var pv: Variant = (prop_v as Dictionary)[k]
			if pv is Array:
				out[str(k)] = (pv as Array).duplicate(true)
	if c.interaction_flags is Dictionary:
		var fl_v: Variant = c.interaction_flags.get("diagram_layouts", null)
		if fl_v is Dictionary:
			for k2 in fl_v as Dictionary:
				var ks: String = str(k2)
				var pv2: Variant = (fl_v as Dictionary)[k2]
				if pv2 is Array and not out.has(ks):
					out[ks] = (pv2 as Array).duplicate(true)
	for raw_k in c.known_diagrams:
		if raw_k is Dictionary:
			var kd: Dictionary = raw_k as Dictionary
			var did: String = str(kd.get("id", ""))
			if did == "" or out.has(did):
				continue
			var kpl: Variant = kd.get("saved_placement", null)
			if not (kpl is Array) or (kpl as Array).is_empty():
				var by_slot: Variant = kd.get("saved_placements", null)
				if by_slot is Dictionary:
					var bs: Dictionary = by_slot as Dictionary
					if bs.has("foreseen") and bs["foreseen"] is Array and not (bs["foreseen"] as Array).is_empty():
						kpl = bs["foreseen"]
					elif bs.has("ambush") and bs["ambush"] is Array and not (bs["ambush"] as Array).is_empty():
						kpl = bs["ambush"]
			if not (kpl is Array) or (kpl as Array).is_empty():
				kpl = kd.get("placement", null)
			if kpl is Array and not (kpl as Array).is_empty():
				out[did] = (kpl as Array).duplicate(true)
	return out


static func _saved_diagram_placement(
	c: Character,
	did: String,
	active_p: Dictionary,
	foreseen_p: Dictionary,
	ambush_p: Dictionary,
	saved_layouts: Dictionary = {}
) -> Array:
	if did == "":
		return []
	if str(active_p.get("id", "")) == did and active_p.get("placement", null) is Array:
		return Array(active_p.get("placement", [])).duplicate()
	if str(foreseen_p.get("id", "")) == did and foreseen_p.get("placement", null) is Array:
		return Array(foreseen_p.get("placement", [])).duplicate()
	if str(ambush_p.get("id", "")) == did and ambush_p.get("placement", null) is Array:
		return Array(ambush_p.get("placement", [])).duplicate()
	if saved_layouts.has(did) and saved_layouts[did] is Array:
		return Array(saved_layouts[did]).duplicate()
	return []


static func _diagram_auto_pool(prof: FighterProfile) -> Array:
	if prof == null:
		return []
	var out: Array = []
	for a in prof.arts:
		if a == null or a.talisman_free_slot or str(a.free_slot_kind) != "":
			continue
		if a.is_talisman and a.talisman_stock == 0:
			continue
		out.append({"id": str(a.id), "tags": Array(a.tags_s)})
	return out


static func _fight_prep_formation_presets(s: GameSession, sh: StatSheet, sit: String = "foreseen") -> Array:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return []
	var c: Character = s.player
	var gd: GameData = s.gd
	var sit_l: String = sit.strip_edges().to_lower()
	var is_foreseen: bool = sit_l == "" or sit_l == "foreseen"
	var can_switch: bool = is_foreseen
	var foreseen_p: Dictionary = Diagrams.player_foreseen_preset(c)
	var ambush_p: Dictionary = Diagrams.player_ambush_preset(c)
	var active_p: Dictionary = foreseen_p if is_foreseen else ambush_p
	var foreseen_id: String = str(foreseen_p.get("id", ""))
	var ambush_id: String = str(ambush_p.get("id", ""))
	var active_id: String = str(active_p.get("id", ""))
	var fp_pct: float = sh.total("formation_power_pct") if sh != null else 0.0
	var eff_pct: float = sh.total("reserve_eff_pct") if sh != null else 0.0
	var prof_chk: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	var auto_pool: Array = _diagram_auto_pool(prof_chk)
	var saved_layouts: Dictionary = _saved_diagram_layouts(c)
	var presets: Array = [
		{
			"id": "",
			"diagram_id": "",
			"preset_id": "",
			"name": "Plain Row",
			"name_vi": "Nhất Tự Trận",
			"grade": 0,
			"level": 1,
			"level_eff": 1,
			"strength": 1.0,
			"open_nodes": 0,
			"placed_arts_count": 0,
			"fuel": 0,
			"affordable": true,
			"reserved": 0.0,
			"lay": false,
			"is_active": active_id == "",
			"is_foreseen_preset": foreseen_id == "",
			"is_ambush_preset": ambush_id == "",
			"can_switch": can_switch,
			"can_select": can_switch,
			"reason": "" if can_switch else "formation_locked_in_%s" % sit_l,
			"placement": [],
			"saved_placement": [],
		}
	]
	for raw_k in c.known_diagrams:
		if not (raw_k is Dictionary):
			continue
		var k: Dictionary = raw_k as Dictionary
		var did: String = str(k.get("id", ""))
		var rec: Dictionary = Diagrams.record_of(gd, did)
		if rec.is_empty():
			continue
		var lv: int = maxi(1, int(k.get("level", 1)))
		var l_eff: int = Diagrams.level_eff(
			gd, lv, c.skill_level("tran_phap"), c.has_capability(15), int(rec.get("max_level", 99))
		)
		var open_n: int = Diagrams.open_count(rec, l_eff)
		var fuel_n: int = Diagrams.fuel(gd, open_n, int(rec.get("grade", 0)), l_eff, c.realm_index)
		var is_act: bool = active_id == did
		var pl: Array = _saved_diagram_placement(c, did, active_p, foreseen_p, ambush_p, saved_layouts)
		var eval_pl: Array = pl if not pl.is_empty() else Array(Diagrams.place(rec, auto_pool, l_eff).get("placement", []))
		var placed_n: int = Diagrams.placed_count(rec, eval_pl, l_eff, prof_chk)
		var chk: Dictionary = s.diagram_check(rec, lv, placed_n)
		var lay_flag: bool = (bool(active_p.get("lay", true)) if is_act else true) if is_foreseen else false
		var sel_ok: bool = can_switch and bool(chk.get("ok", false))
		var sel_reason: String = (
			str(chk.get("reason", "")) if can_switch else "formation_locked_in_%s" % sit_l
		)
		presets.append(
			{
				"id": did,
				"diagram_id": did,
				"preset_id": did,
				"name": str(rec.get("name", did)),
				"name_vi": str(rec.get("name_vi", "")),
				"grade": int(rec.get("grade", 0)),
				"level": lv,
				"level_eff": l_eff,
				"strength": Diagrams.strength(gd, int(rec.get("grade", 0)), l_eff, fp_pct),
				"open_nodes": open_n,
				"placed_arts_count": placed_n,
				"fuel": fuel_n,
				"affordable": c.linh_thach >= fuel_n,
				"reserved": Diagrams.reserved(rec, eff_pct),
				"lay": lay_flag,
				"is_active": is_act,
				"is_foreseen_preset": foreseen_id == did,
				"is_ambush_preset": ambush_id == did,
				"can_switch": can_switch,
				"can_select": sel_ok,
				"reason": sel_reason,
				"placement": pl,
				"saved_placement": Array(saved_layouts.get(did, pl)).duplicate(),
			}
		)
	return presets


## Pure read-only Fight Preparation overlay payload for [method FightScreen.open_fight_prep]
## including talismans, Phù Bảo Safety Latch, R8 Dao Prep choices, Combat Belt Pills, enemy intel
## (respecting boss secrecy and ambush/blind gating), companion toggles/swarms, and selectable
## Foreseen formation presets (MP-01, MP-30, Council P0-2, ADR-0006).
static func fight_prep_context(
	s: GameSession,
	choice_index: int = -1,
	situation_override: String = "",
	odds_preview: Dictionary = {},
	enemy_id_override: String = "",
	encounter_kind: String = "combat"
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var ci: Dictionary = inspect_event_combat_choice(s, choice_index) if choice_index >= 0 else {}
	var ov_sit: String = situation_override.strip_edges().to_lower()
	var sit: String = ov_sit
	if choice_index >= 0 and bool(ci.get("is_combat", false)):
		var ci_sit: String = str(ci.get("situation", "foreseen")).strip_edges().to_lower()
		var ci_raw: String = str(ci.get("situation_raw", ci_sit)).strip_edges().to_lower()
		var stepped: bool = bool(ci.get("alarm_stepped", false))
		if ov_sit == "":
			sit = ci_sit
		elif stepped and (ov_sit == ci_raw or _situation_prep_rank(ci_sit) > _situation_prep_rank(ov_sit)):
			sit = ci_sit
	elif sit == "":
		sit = str(ci.get("situation", "foreseen")).strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var sh: StatSheet = s.sheet()
	var pouch: Dictionary = talisman_pouch(s)
	var held_belt: Array = FighterCompiler.held_combat_belt_pills(s.player, s.gd, s.db).duplicate(true)
	var belt_cap: int = maxi(1, FighterCompiler.combat_belt_slot_cap(s.player, s.gd, s.db, sh))
	var fp_dict: Dictionary = Dictionary(pouch.get("fight_prep", {})).duplicate(true)
	var armed_pills: Array = []
	var raw_pills: Variant = fp_dict.get("combat_belt_pills", null)
	if raw_pills is Array and not (raw_pills as Array).is_empty():
		for bp_v in raw_pills as Array:
			if bp_v is Dictionary and not (bp_v as Dictionary).is_empty():
				armed_pills.append((bp_v as Dictionary).duplicate(true))
	else:
		var raw_single: Variant = fp_dict.get("combat_belt_pill", null)
		if raw_single is Dictionary and not (raw_single as Dictionary).is_empty():
			armed_pills.append((raw_single as Dictionary).duplicate(true))
	if armed_pills.size() > belt_cap:
		armed_pills = armed_pills.slice(0, belt_cap)
	fp_dict["combat_belt_pills"] = armed_pills.duplicate(true)
	fp_dict["combat_belt_pill"] = (armed_pills[0] as Dictionary).duplicate(true) if not armed_pills.is_empty() else {}
	var has_explicit_enemy: bool = enemy_id_override.strip_edges() != ""
	var raw_enemy_id: String = enemy_id_override.strip_edges()
	if raw_enemy_id == "":
		raw_enemy_id = str(ci.get("enemy_id", ""))
	if raw_enemy_id == "" and s.has_pending_event():
		raw_enemy_id = str(s.pending_event.get("npc_id", ""))
	var is_secret: bool = _is_secret_enemy(s, raw_enemy_id, ci, choice_index >= 0 or not has_explicit_enemy)
	var safe_enemy_id: String = "" if (is_secret or sit == "blind") else raw_enemy_id
	var eff_enc_kind: String = encounter_kind.strip_edges().to_lower()
	if eff_enc_kind == "":
		eff_enc_kind = "combat"
	var out := {
		"situation": sit,
		"situation_raw": str(ci.get("situation_raw", sit)),
		"encounter_kind": eff_enc_kind,
		"exempt_from_attrition": eff_enc_kind == "spar",
		"realm_index": s.player.realm_index,
		"choice_index": choice_index,
		"enemy_id": safe_enemy_id,
		"boss_secrecy_preserved": is_secret,
		"alarm_stepped": bool(ci.get("alarm_stepped", false)),
		"held_prep": Array(pouch.get("held_prep", [])).duplicate(true),
		"held_belt_pills": held_belt,
		"combat_belt_slot_cap": belt_cap,
		"combat_belt_pills": armed_pills,
		"slotted_phu_bao": Dictionary(pouch.get("slotted_phu_bao", {})).duplicate(true),
		"has_slotted_shield_ward": bool(pouch.get("has_slotted_shield_ward", false)),
		"fight_prep": fp_dict,
		"dao_prep_choices": prep_choices(s, sit),
		"enemy_intel": _enemy_intel_summary(s, raw_enemy_id, ci, sit, is_secret),
		"companions": _fight_prep_companions(s, sh, fp_dict, sit, eff_enc_kind),
		"formation_presets": _fight_prep_formation_presets(s, sh, sit),
	}
	if not odds_preview.is_empty():
		var clean_odds: Dictionary = _sanitize_odds_preview(odds_preview, is_secret or sit == "blind")
		if not clean_odds.is_empty():
			out["odds_preview"] = clean_odds
	return out


## A combat diagram for drawing (the Combat tab editor, its thumbnails, the fight screen; Formations rules 1-7):
## [param rec] at stored level [param level] for [param c], [param placement] the art per node, [param names] art id ->
## {name, icon, tags?}. Uses real `sheet.total("formation_power_pct")` (`Council P1-1`) and emits art / Phù Bảo
## node compatibility warnings (`node_warnings`). A copy.
static func diagram_view(
	gd: GameData,
	c: Character,
	rec: Dictionary,
	level: int,
	placement: Array,
	names: Dictionary,
	at_level: int = 0,
	sheet: StatSheet = null
) -> Dictionary:
	if rec.is_empty():
		return {}
	var l_eff: int = (
		at_level
		if at_level > 0
		else Diagrams.level_eff(
			gd,
			level,
			c.skill_level("tran_phap") if c != null else 0,
			c.has_capability(15) if c != null else false,
			int(rec.get("max_level", 99))
		)
	)
	var eff_sheet: StatSheet = (
		sheet if sheet != null else (StatSheet.build(c, gd, null, null) if (c != null and gd != null) else null)
	)
	var fp_pct: float = eff_sheet.total("formation_power_pct") if eff_sheet != null else 0.0
	var s_now: float = Diagrams.strength(gd, int(rec.get("grade", 0)), l_eff, fp_pct)
	var arts_lib: Dictionary = (
		Dictionary(gd.file("combat_library").get("arts", {}))
		if (gd != null and gd.registry != null and gd.registry.has_file("combat_library"))
		else {}
	)
	var pb_slot: Dictionary = c.slotted_phu_bao if (c != null and c.slotted_phu_bao is Dictionary) else {}
	var pb_item_id: String = str(pb_slot.get("item_id", ""))
	var raw_nodes: Array = Array(rec.get("nodes", []))
	var raw_links: Array = Array(rec.get("links", []))
	var adj_map: Dictionary = {}
	var feed_nodes: Dictionary = {}
	for raw_l in raw_links:
		if not (raw_l is Dictionary):
			continue
		var l: Dictionary = raw_l as Dictionary
		if not Diagrams.is_open(l, l_eff):
			continue
		var lkind: String = str(l.get("kind", ""))
		if lkind == "adj":
			var ia: int = int(l.get("a", l.get("from", 0))) - 1
			var ib: int = int(l.get("b", l.get("to", 0))) - 1
			if ia >= 0 and ib >= 0:
				if not adj_map.has(ia):
					adj_map[ia] = []
				(adj_map[ia] as Array).append(ib)
				if not adj_map.has(ib):
					adj_map[ib] = []
				(adj_map[ib] as Array).append(ia)
		elif lkind == "feed":
			var fi: int = int(l.get("from", l.get("a", 0))) - 1
			var ti: int = int(l.get("to", l.get("b", 0))) - 1
			if fi >= 0:
				feed_nodes[fi] = true
			if ti >= 0:
				feed_nodes[ti] = true

	var placed_arts: Array[String] = []
	var placed_is_pb: Array[bool] = []
	var placed_tags: Array = []
	for i in raw_nodes.size():
		var nd: Dictionary = raw_nodes[i] as Dictionary
		var open: bool = Diagrams.is_open(nd, l_eff)
		var raw_a: String = str(placement[i]) if i < placement.size() and placement[i] != null and open else ""
		var is_pb: bool = raw_a != "" and (raw_a == "phu_bao" or (pb_item_id != "" and raw_a == pb_item_id))
		var art: String = raw_a
		if art != "" and not is_pb and not names.has(art):
			art = ""
		placed_arts.append(art)
		placed_is_pb.append(is_pb)
		var tags_arr: Array = []
		if art != "" and not is_pb:
			var ninfo: Dictionary = Dictionary(names.get(art, {}))
			if ninfo.get("tags", null) is Array and not (ninfo["tags"] as Array).is_empty():
				tags_arr = Array(ninfo["tags"]).duplicate()
			elif arts_lib.has(art):
				tags_arr = Array(Dictionary(arts_lib[art]).get("tags", [])).duplicate()
		placed_tags.append(tags_arr)

	var nodes: Array = []
	var node_warnings: Array = []
	var slot: int = 0
	for i in raw_nodes.size():
		var nd: Dictionary = raw_nodes[i] as Dictionary
		var open: bool = Diagrams.is_open(nd, l_eff)
		var art: String = placed_arts[i]
		var is_pb: bool = placed_is_pb[i]
		var rule: Dictionary = Dictionary(nd.get("rule", {}))
		var rtype: String = str(rule.get("type", ""))
		var rkey: String = str(rule.get("key", ""))
		var pol: String = str(nd.get("polarity", "+"))
		var n_warns: Array = []
		if open and art != "":
			if is_pb:
				if pb_item_id == "":
					n_warns.append(
						{
							"node": i + 1,
							"node_idx": i,
							"art": art,
							"art_id": art,
							"art_name": "Phù Bảo",
							"code": "phu_bao_unslotted",
							"message": "Node %d: no Phù Bảo is currently slotted." % (i + 1),
						}
					)
				if rtype == "mod" or rtype == "adj_mod":
					var sv: float = Diagrams.scaled(float(rule.get("value", 0.0)), pol, s_now, 1.0)
					var pb_applies: bool = (rkey == "art_cost_pct" and sv > 0.0) or (rkey == "damage_pct" and sv < 0.0)
					if not pb_applies:
						n_warns.append(
							{
								"node": i + 1,
								"node_idx": i,
								"art": art,
								"art_id": art,
								"art_name": "Phù Bảo",
								"rule_key": rkey,
								"code": "phu_bao_ignores_mod",
								"message":
								"Node %d: Phù Bảo ignores %s bonuses (only drawback penalties & gate conditions apply)."
								% [i + 1, rkey],
							}
						)
				if feed_nodes.has(i):
					n_warns.append(
						{
							"node": i + 1,
							"node_idx": i,
							"art": art,
							"art_id": art,
							"art_name": "Phù Bảo",
							"code": "phu_bao_feed_ignored",
							"message": "Node %d: cooldown feed links do not trigger on a Phù Bảo." % (i + 1),
						}
					)
			else:
				var ninfo: Dictionary = Dictionary(names.get(art, {}))
				var art_display_name: String = str(ninfo.get("name", art))
				if bool(ninfo.get("talisman_free_slot", false)) or str(ninfo.get("free_slot_kind", "")) != "":
					n_warns.append(
						{
							"node": i + 1,
							"node_idx": i,
							"art": art,
							"art_id": art,
							"art_name": art_display_name,
							"code": "free_slot_art_ignored",
							"message": "Node %d: free-slot talisman/art cannot occupy a formation node." % (i + 1),
						}
					)
				var atags: Array = placed_tags[i] as Array
				if rtype == "mod":
					var req_scope: Array = Array(rule.get("scope", []))
					if not req_scope.is_empty():
						var missing_tags: PackedStringArray = []
						for raw_req in req_scope:
							var rt: String = str(raw_req)
							if not atags.has(rt):
								missing_tags.append(rt)
						if not missing_tags.is_empty():
							n_warns.append(
								{
									"node": i + 1,
									"node_idx": i,
									"art": art,
									"art_id": art,
									"art_name": art_display_name,
									"code": "scope_mismatch",
									"missing_tags": Array(missing_tags),
									"message":
									"Node %d: '%s' lacks required tag(s) [%s]; node modifier will not apply."
									% [i + 1, art_display_name, ", ".join(missing_tags)],
								}
							)
				elif rtype == "adj_mod":
					var req_adj: String = str(rule.get("tag", ""))
					if req_adj != "":
						var adj_hit: bool = false
						for nb_idx in Array(adj_map.get(i, [])):
							if Array(placed_tags[int(nb_idx)]).has(req_adj):
								adj_hit = true
								break
						if not adj_hit:
							n_warns.append(
								{
									"node": i + 1,
									"node_idx": i,
									"art": art,
									"art_id": art,
									"art_name": art_display_name,
									"code": "adj_tag_unmet",
									"required_tag": req_adj,
									"message":
									"Node %d: no adjacent open node holds a '%s' art; adjacency bonus inactive."
									% [i + 1, req_adj],
								}
							)
		for nw in n_warns:
			node_warnings.append(nw)
		var art_meta: Dictionary = Dictionary(names.get(art, {})) if (art != "" and not is_pb) else {}
		var art_is_tal: bool = bool(art_meta.get("is_talisman", false))
		var art_is_free: bool = (
			bool(art_meta.get("is_free_slot", false))
			or bool(art_meta.get("talisman_free_slot", false))
			or str(art_meta.get("free_slot_kind", "")) != ""
		)
		nodes.append(
			{
				"n": i + 1,
				"polarity": pol,
				"words": Diagrams.rule_words(rule, pol, s_now),
				"pos": Array(nd.get("pos", [0, 0])),
				"open": open,
				"unlock": int(nd.get("unlock", 1)),
				"art": art,
				"art_name": "Phù Bảo" if is_pb else str(art_meta.get("name", "")),
				"icon": str(art_meta.get("icon", "")),
				"is_phu_bao": is_pb,
				"is_talisman": art_is_tal,
				"is_free_slot": art_is_free,
				"slot": slot if (art != "" and not is_pb) else -1,
				"warnings": n_warns,
			}
		)
		if art != "" and not is_pb:
			slot += 1
	var links: Array = []
	for l in raw_links:
		links.append(
			{
				"kind": str(l.kind),
				"a": int(l.get("from", l.get("a", 0))),
				"b": int(l.get("to", l.get("b", 0))),
				"seconds":
				Diagrams.scaled(float(l.get("seconds", 0.0)), "+", s_now, 1.0) if str(l.kind) == "feed" else 0.0,
				"bend": float(l.get("bend", 0.0)),
				"open": Diagrams.is_open(l, l_eff),
				"unlock": int(l.get("unlock", 1))
			}
		)
	return {
		"id": str(rec.id),
		"name": str(rec.get("name", "")),
		"name_vi": str(rec.get("name_vi", "")),
		"grade": int(rec.get("grade", 0)),
		"level": level,
		"level_eff": l_eff,
		"max_level": int(rec.get("max_level", 5)),
		"strength": s_now,
		"formation_power_pct": fp_pct,
		"nodes": nodes,
		"node_warnings": node_warnings,
		"links": links,
		"figure": Array(rec.get("figure", [])).duplicate(true),
		"open_nodes": Diagrams.open_count(rec, l_eff),
		"total_nodes": raw_nodes.size(),
		"reserve_share": float(rec.get("reserve_share", 0.0)),
		"idea": str(rec.get("idea", "")),
		"origin": str(rec.get("origin", "")),
		"taught_by": str(rec.get("taught_by", ""))
	}


## Every catalogue formation drawn at its highest level (the catalogue gallery screenshot; a wiki page later). Read-only.
static func formation_catalogue(s: GameSession) -> Array:
	if s == null or s.gd == null:
		return []
	var sh: StatSheet = s.sheet() if s.player != null else null
	return Array(Diagrams.cfg(s.gd).get("diagrams", [])).map(
		func(rec):
			var ml: int = int(rec.get("max_level", 5))
			return diagram_view(s.gd, s.player, rec, ml, [], {}, ml, sh)
	)


## The Combat tab's formation view (the diagram collection and editor; Formations UI Requirements): the Plain Row and
## every known diagram ({view, set, can, reason}), the Set one drawn with the player's arts in its nodes, the art pool
## ({id, name, icon, node}), the art slots, the lay preference, the lay fuel against the stones held, the reservation
## against the cap, and the share by situation. A copy; it never writes (ADR-0006).
static func formations(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	var lib: Dictionary = gd.file("combat_library").get("arts", {})
	var names: Dictionary = {}
	var pool: Array = []
	if prof != null:
		for a in prof.arts:
			var aid: String = str(a.id)
			var is_free_slot: bool = a.talisman_free_slot or str(a.free_slot_kind) != ""
			var lib_art: Dictionary = Dictionary(lib.get(aid, {}))
			var innate_guards: Array = Array(lib_art.get("guards", [])).duplicate(true)
			var has_innate: bool = not innate_guards.is_empty()
			names[aid] = {
				"name": str(lib_art.get("name", aid)),
				"icon": art_icon(aid),
				"tags": Array(a.tags_s).duplicate(),
				"is_talisman": a.is_talisman,
				"is_free_slot": is_free_slot,
				"talisman_free_slot": a.talisman_free_slot,
				"free_slot_kind": str(a.free_slot_kind),
				"innate_guards": innate_guards,
				"has_innate_guard": has_innate,
			}
			pool.append(
				{
					"id": aid,
					"name": names[aid].name,
					"icon": names[aid].icon,
					"tags": Array(a.tags_s),
					"node": 0,
					"is_talisman": a.is_talisman,
					"is_free_slot": is_free_slot,
					"talisman_free_slot": a.talisman_free_slot,
					"free_slot_kind": str(a.free_slot_kind),
					"innate_guards": innate_guards.duplicate(true),
					"has_innate_guard": has_innate,
					"diagram_guard": "",
					"node_gate": "",
				}
			)
	var foreseen_p: Dictionary = Diagrams.player_foreseen_preset(c)
	var ambush_p: Dictionary = Diagrams.player_ambush_preset(c)
	var set_id: String = str(foreseen_p.get("id", ""))
	var ambush_id: String = str(ambush_p.get("id", ""))
	var placement: Array = Array(foreseen_p.get("placement", []))
	var ambush_placement: Array = Array(ambush_p.get("placement", []))
	var build_gate_map := func(preset_d: Dictionary) -> Dictionary:
		var gm: Dictionary = {}
		var pid_g: String = str(preset_d.get("id", ""))
		if pid_g == "":
			return gm
		var rec_gate: Dictionary = Diagrams.record_of(gd, pid_g)
		if rec_gate.is_empty():
			return gm
		var lv_g: int = maxi(1, int(preset_d.get("level", 1)))
		var leff_g: int = Diagrams.level_eff(
			gd, lv_g, c.skill_level("tran_phap"), c.has_capability(15), int(rec_gate.get("max_level", 99))
		)
		var s_g: float = Diagrams.strength(gd, int(rec_gate.get("grade", 0)), leff_g, sh.total("formation_power_pct"))
		var rnodes_g: Array = Array(rec_gate.get("nodes", []))
		for ni in rnodes_g.size():
			var nd_g: Dictionary = rnodes_g[ni] as Dictionary
			if not Diagrams.is_open(nd_g, leff_g):
				continue
			var rl_g: Dictionary = Dictionary(nd_g.get("rule", {}))
			if str(rl_g.get("type", "")) == "gate":
				gm[ni + 1] = Diagrams.rule_words(rl_g, str(nd_g.get("polarity", "+")), s_g)
		return gm
	var set_gate_by_node: Dictionary = build_gate_map.call(foreseen_p)
	var ambush_gate_by_node: Dictionary = build_gate_map.call(ambush_p)
	for p in pool:
		var p_node: int = placement.find(p.id) + 1
		var a_node: int = ambush_placement.find(p.id) + 1
		p["node"] = p_node
		p["ambush_node"] = a_node
		var f_gate: String = str(set_gate_by_node.get(p_node, ""))
		var a_gate: String = str(ambush_gate_by_node.get(a_node, ""))
		p["diagram_guard"] = f_gate
		p["node_gate"] = f_gate
		p["diagram_guard_by_preset"] = {"foreseen": f_gate, "ambush": a_gate}
		p["node_gate_by_preset"] = {"foreseen": f_gate, "ambush": a_gate}
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) + int(sh.total("bonus_slots"))
	var known: Array = [
		{
			"id": "",
			"name": "Plain Row",
			"name_vi": "Nhất Tự Trận",
			"set": set_id == "",
			"ambush_set": ambush_id == "",
			"can": true,
			"reason": "",
			"view":
			{
				"id": "",
				"name": "Plain Row",
				"nodes": [],
				"links": [],
				"figure": [],
				"open_nodes": 0,
				"total_nodes": 0,
				"level": 1,
				"max_level": 1,
				"idea": "Your arts in plain slots, in your order: no rules, no reservation, no fuel. Everyone knows it.",
				"origin": ""
			}
		}
	]
	var auto_pool: Array = _diagram_auto_pool(prof)
	var saved_layouts: Dictionary = _saved_diagram_layouts(c)
	for k in c.known_diagrams:
		var rec: Dictionary = Diagrams.record_of(gd, str(k.id))
		if rec.is_empty():
			continue
		var did_k: String = str(k.id)
		var lv_k: int = maxi(1, int(k.get("level", 1)))
		var l_eff_k: int = Diagrams.level_eff(
			gd, lv_k, c.skill_level("tran_phap"), c.has_capability(15), int(rec.get("max_level", 99))
		)
		var saved_pl: Array = _saved_diagram_placement(c, did_k, foreseen_p, foreseen_p, ambush_p, saved_layouts)
		var eval_pl: Array = (
			saved_pl
			if not saved_pl.is_empty()
			else Array(Diagrams.place(rec, auto_pool, l_eff_k).get("placement", []))
		)
		var placed_n: int = Diagrams.placed_count(rec, eval_pl, l_eff_k, prof)
		var chk: Dictionary = s.diagram_check(rec, lv_k, placed_n)
		known.append(
			{
				"id": did_k,
				"name": str(rec.name),
				"name_vi": str(rec.get("name_vi", "")),
				"set": set_id == did_k,
				"ambush_set": ambush_id == did_k,
				"can": bool(chk.ok),
				"reason": str(chk.reason),
				"placed_arts_count": placed_n,
				"saved_placement": saved_pl.duplicate(),
				"view":
				diagram_view(
					gd,
					c,
					rec,
					lv_k,
					placement if set_id == did_k else saved_pl,
					names,
					0,
					sh
				)
			}
		)
	var current: Dictionary = {}
	var fuel: int = 0
	var reserved: float = 0.0
	if set_id != "":
		var rec2: Dictionary = Diagrams.record_of(gd, set_id)
		current = diagram_view(gd, c, rec2, int(foreseen_p.get("level", 1)), placement, names, 0, sh)
		if not current.is_empty():
			fuel = Diagrams.fuel(
				gd, int(current.open_nodes), int(rec2.get("grade", 0)), int(current.level_eff), c.realm_index
			)
			reserved = Diagrams.reserved(rec2, sh.total("reserve_eff_pct"))
	var ambush_current: Dictionary = {}
	var ambush_reserved: float = 0.0
	if ambush_id != "":
		var rec_a: Dictionary = Diagrams.record_of(gd, ambush_id)
		ambush_current = diagram_view(gd, c, rec_a, int(ambush_p.get("level", 1)), ambush_placement, names, 0, sh)
		if not ambush_current.is_empty():
			ambush_reserved = Diagrams.reserved(rec_a, sh.total("reserve_eff_pct"))
	var sh_cfg: Dictionary = Diagrams.cfg(gd).share
	var lay_foreseen: bool = bool(foreseen_p.get("lay", true))
	return {
		"slots": slots,
		"set": set_id,
		"lay": lay_foreseen,
		"known": known,
		"current": current,
		"pool": pool,
		"raise": s.diagram_raise_check(set_id) if set_id != "" else {},
		"fuel": fuel,
		"stones": c.linh_thach,
		"reserved": reserved,
		"reserve_cap": CombatConstants.from_game_data(gd).reserve_cap,
		"shares": {"laid": float(sh_cfg.laid), "carried": float(sh_cfg.carried), "blind": float(sh_cfg.blind)},
		"event_waiting": s.has_pending_event(),
		"foreseen_set": set_id,
		"ambush_set": ambush_id,
		"ambush_current": ambush_current,
		"ambush_reserved": ambush_reserved,
		"saved_layouts": saved_layouts.duplicate(true),
		"presets":
		{
			"foreseen":
			{
				"id": set_id,
				"lay": lay_foreseen,
				"fuel": fuel,
				"reserved": reserved,
				"current": current.duplicate(true),
				"placement": placement.duplicate()
			},
			"ambush":
			{
				"id": ambush_id,
				"lay": false,
				"fuel": 0,
				"reserved": ambush_reserved,
				"current": ambush_current.duplicate(true),
				"placement": ambush_placement.duplicate()
			},
		},
	}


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
	if notables_limit <= 0:
		return []
	var top_p: Array = []
	var top_k: PackedInt32Array = PackedInt32Array()
	for pid in Array(rec.get("members", [])):
		var p: Dictionary = s.db.peek_record("people", str(pid))
		if p.is_empty() or not bool(p.get("alive", true)):
			continue
		var eff_rk: String = SectMembers.effective_rank_key(p, rec)
		var key: int = (
			(SectMembers.rank_sort_order(eff_rk) + 1) * 16 + clampi(int(p.get("realm_index", 0)), 0, 15)
		)
		var cur_sz: int = top_p.size()
		if cur_sz >= notables_limit and key <= top_k[notables_limit - 1]:
			continue
		var pos: int = cur_sz
		while pos > 0 and key > top_k[pos - 1]:
			pos -= 1
		top_p.insert(pos, p)
		top_k.insert(pos, key)
		if cur_sz >= notables_limit:
			top_p.resize(notables_limit)
			top_k.resize(notables_limit)
	return top_p.map(
		func(p):
			var eff_rk: String = SectMembers.effective_rank_key(p, rec)
			var auth_rk: String = str(p.get("authored_rank", "")).strip_edges()
			return {
				"id": str(p.id),
				"name": str(p.get("name", "")),
				"gender": str(p.get("gender", "")),
				"rank": (
					SectMembers.display_rank_for(s.gd, p, rec)
					if s.gd != null
					else (s.sect_members.display_rank_name(p, rec) if s.sect_members != null else "")
				),
				"sect_rank": str(p.get("sect_rank", "")),
				"authored_rank": auth_rk,
				"rank_key": eff_rk,
				"rank_index": SectMembers.rank_sort_order(eff_rk),
				"realm_index": int(p.get("realm_index", 0)),
				"realm_label": s.gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
				"portrait": portrait_of(s, p),
			}
	)


static func _sect_live_wonders(s: GameSession, srec: Dictionary, loc: Variant = null) -> Dictionary:
	var live_wonders: Array[Dictionary] = []
	var founded_wonders: Array[Dictionary] = []
	if s == null or s.db == null or s.gd == null or srec.is_empty():
		return {"wonders": live_wonders, "founded_wonders": founded_wonders}
	var sid: String = str(srec.get("id", ""))
	var skey: String = str(srec.get("key", "")).strip_edges()
	var provider: Object = _active_l10n_provider(loc)
	for rec_v in GreatProjects.sorted_records(s.db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var kind: String = str(rec.get("kind", "")).strip_edges()
		var stg: int = int(rec.get("stage", 0))
		var ss: String = str(rec.get("standing_state", GreatProjects.STANDING_UNBUILT))
		if kind == "" or (stg <= 0 and ss == GreatProjects.STANDING_UNBUILT):
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var place: Dictionary = s.db.peek_record("places", pid) if pid != "" else {}
		var prov_id: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = s.db.peek_record(Provinces.TABLE, prov_id) if prov_id != "" else {}
		var holder_id: String = GreatProjects.gp_holder(s.db, place, prov, rec)
		var hkind: String = GreatProjects.holder_kind(holder_id)
		var f_sid: String = str(rec.get("founder_sect_id", "")).strip_edges()
		var f_key: String = str(rec.get("founder_sect_key", "")).strip_edges()
		var is_held: bool = sid != "" and holder_id == sid
		var is_founded: bool = (
			(sid != "" and f_sid == sid)
			or (f_sid == "" and skey != "" and f_key == skey)
		)
		if not is_held and not is_founded:
			continue
		var wid: Dictionary = _QueryGreatProjects.resolve_wonder_identity(s.gd, rec, provider)
		var entry := {
			"place_id": pid,
			"place_name": str(place.get("name", pid)),
			"continent_id": int(rec.get("continent_id", place.get("continent_id", -1))),
			"province_id": prov_id,
			"kind": kind,
			"stage": stg,
			"max_stages": GreatProjects.stage_count(s.gd, kind),
			"refinement": int(rec.get("refinement", 0)),
			"standing_state": ss,
			"work_phase": str(rec.get("work_phase", GreatProjects.PHASE_IDLE)),
			"holder_id": holder_id,
			"holder_kind": hkind,
			"holder_name": _QueryGreatProjects._gp_holder_name(s.db, holder_id, hkind),
			"founder_sect_id": f_sid,
			"founder_sect_key": f_key,
			"currently_held": is_held,
			"name": str(wid["name"]),
			"name_en": str(wid["name_en"]),
			"name_vi": str(wid["name_vi"]),
			"custom_name_en": str(wid["custom_name_en"]),
			"custom_name_vi": str(wid["custom_name_vi"]),
			"has_custom_name": bool(wid["has_custom_name"]),
			"lore": str(wid["lore"]),
			"lore_en": str(wid["lore_en"]),
			"lore_vi": str(wid["lore_vi"]),
			"has_custom_lore": bool(wid["has_custom_lore"]),
			"kind_desc": str(wid["kind_desc"]),
		}
		if is_held:
			live_wonders.append(entry.duplicate(true))
		if is_founded:
			founded_wonders.append(entry.duplicate(true))
	return {"wonders": live_wonders, "founded_wonders": founded_wonders}


static func _sect_teaching_manuals(
	s: GameSession, srec: Dictionary, mode: String, loc: Variant = null
) -> Array:
	var out: Array = []
	if s == null or s.gd == null or srec.is_empty():
		return out
	var gd: GameData = s.gd
	var c: Character = s.player
	var sm: SectMembers = s.sect_members
	var skey: String = str(srec.get("key", "")).strip_edges()
	if skey == "":
		return out
	var entries: Array = SectMembers.taught_cong_phap(gd, skey)
	if entries.is_empty():
		return out
	var tpl_by_id: Dictionary = {}
	for raw_t in Array(gd.cong_phap_file().get("templates", [])):
		if raw_t is Dictionary:
			var td: Dictionary = raw_t as Dictionary
			var tid: String = str(td.get("id", "")).strip_edges()
			if tid != "":
				tpl_by_id[tid] = td
	var learned_ids: Dictionary = {}
	var owned_ids: Dictionary = {}
	var player_rank_key: String = ""
	if c != null:
		for raw_k in c.techniques.keys():
			learned_ids[str(raw_k)] = true
			var tv: Variant = c.techniques[raw_k]
			if tv is Dictionary:
				var def_id: String = str(Dictionary((tv as Dictionary).get("def", {})).get("id", "")).strip_edges()
				if def_id != "":
					learned_ids[def_id] = true
		if s.db != null:
			for raw_it in s.db.items_of(c.id):
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				if str(it.get("kind", "")) == "cong_phap":
					var tech_id: String = str(it.get("tech_id", "")).strip_edges()
					if tech_id != "":
						owned_ids[tech_id] = true
		var player_rec: Dictionary = s.db.peek_record("people", c.id) if (s.db != null and c.id != "") else {}
		player_rank_key = c.sect_rank
		if (
			not player_rec.is_empty()
			and str(player_rec.get("sect_id", "")) == c.sect_id
			and str(player_rec.get("sect_rank", "")) == c.sect_rank
		):
			var eff_pr: String = SectMembers.effective_rank_key(player_rec, srec)
			if eff_pr != "":
				player_rank_key = eff_pr
	var provider: Object = _active_l10n_provider(loc)
	var icon_cache: Dictionary = _icon_cache(s)
	var sname: String = str(srec.get("name", ""))
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var mid: String = str(ed.get("id", "")).strip_edges()
		if mid == "" or not tpl_by_id.has(mid):
			continue
		var tpl: Dictionary = tpl_by_id[mid] as Dictionary
		var tier_i: int = int(tpl.get("tier", 0))
		var tier_d: Dictionary = gd.cong_phap_tier(tier_i)
		var need_rank: String = str(ed.get("rank", "ngoai_mon")).strip_edges()
		var is_sig: bool = (
			str(tpl.get("signature_sect", "")).strip_edges() == skey
			or bool(ed.get("signature", false))
		)
		var eligible: bool = mode == "member" and Diagrams.rank_reaches(player_rank_key, need_rank)
		var learned: bool = learned_ids.has(mid)
		var owned: bool = owned_ids.has(mid)
		var m_name: String = str(tpl.get("name", mid))
		var m_lore: String = str(tpl.get("lore", "")).strip_edges()
		var m_prov: String = str(tpl.get("provenance", "")).strip_edges()
		if provider != null:
			var ov_nm: String = _resolve_provider_opt_field(provider, "items_cong_phap", mid, "name")
			if ov_nm != "":
				m_name = ov_nm
			var ov_lr: String = _resolve_provider_opt_field(provider, "items_cong_phap", mid, "lore")
			if ov_lr != "":
				m_lore = ov_lr
			var ov_pr: String = _resolve_provider_opt_field(provider, "items_cong_phap", mid, "provenance")
			if ov_pr != "":
				m_prov = ov_pr
		var rank_disp: String = (
			sm.rank_name(need_rank) if sm != null else SectMembers.rank_title(gd, need_rank, sname)
		)
		var source_s: String = (
			m_prov
			if m_prov != ""
			else ("%s · Scripture Pavilion (Tàng Kinh Các)" % sname if sname != "" else "Scripture Pavilion (Tàng Kinh Các)")
		)
		out.append(
			{
				"id": mid,
				"name": m_name,
				"grade": tier_i,
				"grade_id": str(tier_d.get("id", "")),
				"grade_name": str(tier_d.get("name", "")),
				"tech_kind": str(tpl.get("tech_kind", "main")),
				"elements": Array(tpl.get("names", [])).duplicate(),
				"layers": int(tpl.get("layers", 0)),
				"is_signature": is_sig,
				"rank": need_rank,
				"rank_name": rank_disp,
				"eligible": eligible,
				"known": learned or owned,
				"learned": learned,
				"owned": owned,
				"source": source_s,
				"summary": m_lore,
				"icon": tech_icon(tpl, icon_cache),
			}
		)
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
	for group in [
		"personality", "calling", "upbringing", "talent", "path", "lifestyle", "health", "coping", "fate", "gained"
	]:
		var raw: Variant = nt.get(group)
		var entries: Array = (
			raw
			if raw is Array
			else (
				[raw]
				if (
					(
						raw is Dictionary
						and not (raw as Dictionary).is_empty()
						and str((raw as Dictionary).get("id", "")) != ""
					)
					or (not (raw is Dictionary) and raw != null and str(raw) != "")
				)
				else []
			)
		)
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
				tier_val = clampi(
					int((entry as Dictionary).get("tier", 1)) if entry is Dictionary else 1, 1, maxi(tiers.size(), 1)
				)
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
						lines.append(
							_fmt_mod_line(
								gd, str(m.get("stat", "")), float(m.get("value", 0.0)), Array(m.get("scope", [])), ", "
							)
						)
			else:
				if group == "coping" and entry is Dictionary and bool((entry as Dictionary).get("hardened", false)):
					name_str += " (hardened)"
				for key in ["boon", "rows", "cost"]:
					for m in Array(rec.get(key, [])):
						lines.append(
							_fmt_mod_line(
								gd, str(m.get("stat", "")), float(m.get("value", 0.0)), Array(m.get("scope", [])), ", "
							)
						)
			var icon: String = "res://assets/icons/traits/%s.png" % tid
			var more: Array = []
			var less: Array = []
			var tags: Dictionary = rec.get("tags", {})
			for tag in tags:
				(more if float(tags[tag]) >= 1.0 else less).append(str(tag).replace("_", " "))
			var leans: String = ("Leans to: " + ", ".join(more)) if not more.is_empty() else ""
			if not less.is_empty():
				leans += ("; " if leans != "" else "") + "less: " + ", ".join(less)
			out.append(
				{
					"group": group,
					"id": tid,
					"name": name_str,
					"name_vi": name_vi_str,
					"tier": tier_val,
					"icon": icon if _res_exists(icon, icon_cache) else "",
					"lines": lines,
					"leans": leans
				}
			)
	return out


## Read-only deep copy of the traits data table from [GameData] (ADR-0006 & ADR-0012: frontends
## read trait metadata through GameQuery rather than bypassing GameData via FileAccess).
static func traits_data(s: GameSession) -> Dictionary:
	return {} if (s == null or s.gd == null) else s.gd.file("traits").duplicate(true)


## Precomputed talent tier lookup map ({trait_id: {tier_name_lower: tier_int}}) from [param s]'s
## [GameData] (for [method CharacterWindow.configure_talent_tiers], ADR-0012). Returns a fresh copy.
static func talent_tier_map(s: GameSession) -> Dictionary:
	return {} if (s == null or s.gd == null) else talent_tier_map_from_data(s.gd)


## Precomputed talent tier lookup map ({trait_id: {tier_name_lower: tier_int}}) from [param gd].
static func talent_tier_map_from_data(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var out: Dictionary = {}
	for rec in Array(gd.file("traits").get("talent", [])):
		if not (rec is Dictionary):
			continue
		var tid: String = str((rec as Dictionary).get("id", ""))
		if tid == "":
			continue
		var by_name: Dictionary = {}
		for key in ["tier_names", "tier_names_vi"]:
			var arr: Array = Array((rec as Dictionary).get(key, []))
			for i in arr.size():
				by_name[str(arr[i]).to_lower()] = i + 1
		out[tid] = by_name
	return out


## What a portrait is chosen from (PortraitPicker, user decision 2026-11-24 "Set + special characters"), for a person
## record (or the player's to_dict): the cast key when the person is one of the fixed cast; else sex, how old they look
## (age over the realm's lifespan: a cultivator ages slowly), the dress (a great sect's own, a minor sect's alignment, or
## loose) and the tier (Kết Đan and up wear rich robes). A copy.
static func portrait_of(s: GameSession, p: Dictionary) -> Dictionary:
	return _QCommon.portrait_of(s, p)


## [method portrait_of] from the data alone: [param p] a person record, [param sect] their sect record ({} when loose).
static func portrait_fields(gd: GameData, p: Dictionary, sect: Dictionary) -> Dictionary:
	return _QCommon.portrait_fields(gd, p, sect)


static func _shown(s: GameSession, p: Dictionary) -> bool:
	if s == null or bool(p.get("hidden", false)):
		return false
	if _is_observer_mode(s) or s.knowledge == null:
		return true
	return _QCommon.shown(s, p)


static func _place_view(s: GameSession, p: Dictionary) -> Dictionary:
	var v: Dictionary = p.duplicate(true)
	var holder: String = str(p.get("holder", ""))
	var qi: Dictionary = p.get("qi", {})
	var provider: Object = _active_l10n_provider(null)
	var active_loc_pv: String = (
		str(provider.call(&"active_locale")).to_lower()
		if (provider != null and provider.has_method(&"active_locale"))
		else ""
	)
	if active_loc_pv.begins_with("en") and v.has("name"):
		v["name"] = ProseComposer.localize_dynamic_place_name(str(v.get("name", "")), true)
	var p_cid: int = int(p.get("continent_id", -1))
	var density_base: float = float(p.get("density", float(qi.get("land_density", 1.0))))
	v["density_base"] = density_base
	v["density"] = LandQi.effective_base_density(p)
	v["qi_mult_divine"] = LandQi.divine_mult(p)
	v["region_name"] = str(s.db.get_record("regions", str(p.get("region_id", ""))).get("name", ""))
	v["holder_name"] = str(s.db.get_record("sects", holder).get("name", holder)) if holder != "" else ""
	v["land_match"] = (
		LandQi.land_match_total(s.player, s.gd, qi)
		if (s.player != null and not qi.is_empty())
		else 0.0
	)
	v["here"] = s.player != null and str(p.id) == str(s.player.location_id)
	v["known"] = true
	var bm: Dictionary = _black_market_by_continent_id(s.gd, p_cid, provider)
	v["black_market"] = bm
	v["black_market_name"] = str(bm.get("name", ""))
	v["black_market_lore"] = str(bm.get("lore", ""))
	v["black_market_opening"] = str(bm.get("opening_condition", ""))
	v["features"] = _continent_features_for_place(s.gd, s.db, p, provider)
	var route_idx: Dictionary = _named_routes_index(s, provider)
	var routes_by_pair: Dictionary = route_idx.get("by_pair", {}) as Dictionary
	var loc_id: String = str(s.player.location_id) if s.player != null else ""
	var here_rec: Dictionary = s.db.get_record("places", loc_id) if loc_id != "" else {}
	var here_cid: int = int(here_rec.get("continent_id", -1))
	var direct_rt: Dictionary = (
		(routes_by_pair.get(_route_pair_key(here_cid, p_cid), {}) as Dictionary).duplicate(true)
		if (p_cid >= 0 and here_cid >= 0 and p_cid != here_cid)
		else {}
	)
	v["direct_route"] = direct_rt
	v["named_routes"] = _named_routes_for_place(route_idx, p_cid, direct_rt, 2)
	v["all_named_routes"] = _named_routes_for_place(route_idx, p_cid, direct_rt, 0)
	return v


# --- Heavenly Tribulation (#22) & Codex / Succession (#12) Read-Only Views -----------


static func _trib_l10n_opt(provider: Object, domain: String, rec_id: String, field: String, fallback: String) -> String:
	if provider == null or rec_id == "" or not provider.has_method(&"resolve_optional_data"):
		return fallback
	var hit: String = str(provider.call(&"resolve_optional_data", domain, rec_id, field))
	return hit if not hit.is_empty() else fallback


## Read-only. Previews the active Heavenly Tribulation step, boss pool with draw weights, player setup,
## and escape-art warning as a deep copy. Applies optional Tier-2 L10n overlays (`tribulation_rules` /
## `tribulation_bosses`) when a localization provider is active. Never calls the wave draw or mutates
## session state (AC-TK-80, 81).
static func tribulation_preview(s: GameSession, loc: Variant = null) -> Dictionary:
	if s == null or s.player == null:
		return {}
	var out: Dictionary = s.tribulation_preview().duplicate(true)
	var provider: Object = _active_l10n_provider(loc)
	if provider == null:
		return out
	var sid: String = str(out.get("step_id", ""))
	if sid != "":
		out["step_name"] = _trib_l10n_opt(provider, "tribulation_rules", sid, "name", str(out.get("step_name", "")))
		out["step_lore"] = _trib_l10n_opt(provider, "tribulation_rules", sid, "lore", str(out.get("step_lore", "")))
	for raw_b in Array(out.get("pool", [])):
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var bid: String = str(b.get("id", ""))
		if bid == "":
			continue
		b["name"] = _trib_l10n_opt(provider, "tribulation_bosses", bid, "name", str(b.get("name", bid)))
		b["lore"] = _trib_l10n_opt(provider, "tribulation_bosses", bid, "lore", str(b.get("lore", "")))
		b["tactical_note"] = _trib_l10n_opt(
			provider, "tribulation_bosses", bid, "tactical_note", str(b.get("tactical_note", ""))
		)
		b["reward_label"] = _trib_l10n_opt(
			provider, "tribulation_bosses", bid, "reward_label", str(b.get("reward_label", ""))
		)
	return out


static func _quote_ascension_sanctuary_pure(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"eligible": false, "mult": 1.0, "fee_lt": 0.0, "affordable": true, "source": ""}
	return GameSession.quote_ascension_sanctuary(s).duplicate(true)


static func _live_sanctuary_prep_mult(s: GameSession) -> float:
	return float(_quote_ascension_sanctuary_pure(s).get("mult", 1.0))


## Pure-peek Lv 110 Ascension Crucible preview (`Council P1-8`, `Opus P1-05`, `Codex #08`, ADR-0006):
## uses the shared pure Sanctuary quote (`1.0 + reduction`, respecting affordability), preserves boss
## secrecy (`boss_secrecy_preserved: true`), and includes full `no_heal` loadout warnings & omen
## checklist. Zero mutation to WorldDB, Character, or RNG.
static func ascension_preview(s: GameSession, loc: Variant = null) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"eligible": false, "boss_secrecy_preserved": true}
	var sanc_quote: Dictionary = _quote_ascension_sanctuary_pure(s)
	var sanc_mult: float = float(sanc_quote.get("mult", 1.0))
	var sh: StatSheet = s.sheet()
	var prep: Dictionary = s.tribulation_prep.duplicate(true) if s.tribulation_prep is Dictionary else {}
	var out: Dictionary = TribulationRules.ascension_preview(
		s.player, s.db, s.gd, s.tribulation_enabled, sh, prep, sanc_mult
	).duplicate(true)
	out["sanctuary_quote"] = sanc_quote
	out["sanctuary_fee_lt"] = float(sanc_quote.get("fee_lt", 0.0))
	out["sanctuary_affordable"] = bool(sanc_quote.get("affordable", true))
	var provider: Object = _active_l10n_provider(loc)
	if provider != null:
		var sid: String = str(out.get("step_id", ""))
		if sid != "":
			out["step_name"] = _trib_l10n_opt(provider, "tribulation_rules", sid, "name", str(out.get("step_name", "")))
			out["step_lore"] = _trib_l10n_opt(provider, "tribulation_rules", sid, "lore", str(out.get("step_lore", "")))
	return out


## Pure-peek Heavenly Tribulation pre-flight loadout warnings & omen checklist (`Council P1-8`, ADR-0006).
## Passes live Great Project Sanctuary `sanctuary_prep_mult` and preserves boss secrecy.
static func tribulation_loadout_warnings(s: GameSession, step_key: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"has_suppressed_heals": false, "suppressed_heal_sources": [], "boss_secrecy_preserved": true}
	var sanc_mult: float = _live_sanctuary_prep_mult(s)
	var sh: StatSheet = s.sheet()
	var prep: Dictionary = s.tribulation_prep.duplicate(true) if s.tribulation_prep is Dictionary else {}
	return TribulationRules.inspect_loadout_warnings(
		s.player, s.db, s.gd, step_key, sh, prep, null, s.tribulation_enabled, sanc_mult
	).duplicate(true)


## Read-only. Deep copy of the last tribulation result (per-wave summaries, FightLogRows, tempered buff,
## and pending reward choices). Applies optional Tier-2 L10n overlays when a localization provider is active.
## Never mutates session state (AC-TK-58, 59, 82, 83).
static func tribulation_result(s: GameSession, loc: Variant = null) -> Dictionary:
	if s == null:
		return {}
	var out: Dictionary = s.last_tribulation.duplicate(true) if not s.last_tribulation.is_empty() else {}
	out["pending_reward"] = s.pending_tribulation_reward.duplicate(true)
	var provider: Object = _active_l10n_provider(loc)
	if provider == null:
		return out
	var sid: String = str(out.get("step_id", ""))
	if sid != "":
		out["step_name"] = _trib_l10n_opt(provider, "tribulation_rules", sid, "name", str(out.get("step_name", "")))
	for raw_w in Array(out.get("waves", [])):
		if raw_w is Dictionary:
			var w: Dictionary = raw_w as Dictionary
			var bid: String = str(w.get("boss_id", ""))
			if bid != "":
				w["boss_name"] = _trib_l10n_opt(
					provider, "tribulation_bosses", bid, "name", str(w.get("boss_name", bid))
				)
	if out.get("fatal_boss") is Dictionary and not (out["fatal_boss"] as Dictionary).is_empty():
		var fb: Dictionary = out["fatal_boss"] as Dictionary
		var fbid: String = str(fb.get("id", ""))
		if fbid != "":
			fb["name"] = _trib_l10n_opt(provider, "tribulation_bosses", fbid, "name", str(fb.get("name", fbid)))
	if out.get("tempered_buff") is Dictionary and not (out["tempered_buff"] as Dictionary).is_empty():
		var tb: Dictionary = out["tempered_buff"] as Dictionary
		var tb_sid: String = str(tb.get("step_id", sid))
		if tb_sid != "":
			tb["label"] = _trib_l10n_opt(
				provider, "tribulation_rules", tb_sid, "tempered_buff_label", str(tb.get("label", ""))
			)
	var pend: Dictionary = out.get("pending_reward", {}) as Dictionary
	if pend.get("buff") is Dictionary and not (pend["buff"] as Dictionary).is_empty():
		var pb: Dictionary = pend["buff"] as Dictionary
		var pb_sid: String = str(pb.get("step_id", pend.get("step_id", sid)))
		if pb_sid != "":
			pb["label"] = _trib_l10n_opt(
				provider, "tribulation_rules", pb_sid, "tempered_buff_label", str(pb.get("label", ""))
			)
	for ch_list in [Array(out.get("reward_choices", [])), Array(pend.get("choices", []))]:
		for raw_ch in ch_list:
			if raw_ch is Dictionary:
				var ch: Dictionary = raw_ch as Dictionary
				var cbid: String = str(ch.get("boss_id", ""))
				if cbid != "":
					ch["label"] = _trib_l10n_opt(
						provider, "tribulation_bosses", cbid, "reward_label", str(ch.get("label", ""))
					)
	return out


## Read-only. Playthrough mode, lifecycle status, id, karma, generation / lives_completed, and death_reloaded metadata.
static func playthrough_meta(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	var death_cause: String = str(s.player.death_cause) if s.player != null else ""
	var gen_done: int = maxi(0, int(s.continue_generation) - 1)
	var codex_done: int = s.codex_store.lives.size() if s.codex_store != null else 0
	var lives_completed: int = maxi(gen_done, codex_done)
	if s.is_heir_life and lives_completed < 1:
		lives_completed = 1
	return {
		"playthrough_mode": s.playthrough_mode,
		"playthrough_status": s.playthrough_status,
		"playthrough_id": s.playthrough_id,
		"tribulation_enabled": s.tribulation_enabled,
		"karma": s.karma,
		"death_reloaded": s.death_reloaded,
		"is_heir_life": s.is_heir_life,
		"continue_generation": int(s.continue_generation),
		"lives_completed": lives_completed,
		"k_new_this_life": s.k_new_this_life,
		"recognition_used": s.recognition_used,
		"recognition_max": KarmicRules.recognition_max(s.gd) if s.gd != null else 2,
		"death_cause": death_cause,
		"ascended": death_cause == "ascended",
	}


## Read-only. Overview of all 10 Codex books with seen/known/total counts and metadata (AC-CK-19).
static func codex_overview(s: GameSession) -> Dictionary:
	if s == null or s.codex == null or s.codex_store == null:
		return {"books": [], "total_entries": 0, "lives_count": 0, "notice": ""}
	var books_out: Array = []
	for bm in s.codex.books_meta():
		var bid: String = str(bm.get("id", ""))
		var counts: Dictionary = s.codex_store.count_book(bid)
		(
			books_out
			. append(
				{
					"id": bid,
					"name": str(bm.get("name", bid)),
					"effect": str(bm.get("effect", "")),
					"counts_for_karma": bool(bm.get("counts_for_karma", true)),
					"has_known_tier": bool(bm.get("has_known_tier", true)),
					"seen": int(counts.get("seen", 0)),
					"known": int(counts.get("known", 0)),
					"total": int(counts.get("total", 0)),
				}
			)
		)
	return {
		"books": books_out,
		"total_entries": s.codex_store.total_entries(),
		"lives_count": s.codex_store.lives.size(),
		"notice": s.codex_store.load_notice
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
	var active_book: _Achievements = book if book != null else (s.achievements if s != null else null)
	var elig: Dictionary = _achievements_eligibility(s)
	if active_book == null or active_book.store == null:
		var empty_tiers: Array[int] = []
		return (
			{
				"total": 0,
				"earned_count": 0,
				"pct": 0.0,
				"categories": [],
				"eligibility": elig,
				"hoa_than_root_tiers": empty_tiers,
				"notice_key": "",
				"notice_params": {},
				"notice": ""
			}
			. duplicate(true)
		)

	var hoa_than_tiers: Array[int] = []
	var seen_tiers: Dictionary = {}
	var raw_tiers: Variant = active_book.store.meta.get("hoa_than_root_tiers", [])
	if raw_tiers is Array:
		for raw_t in raw_tiers as Array:
			var ti: int = int(raw_t)
			if ti >= 1 and ti <= 5 and not seen_tiers.has(ti):
				seen_tiers[ti] = true
				hoa_than_tiers.append(ti)
	hoa_than_tiers.sort()

	var cat_order: Array = []
	var cat_map: Dictionary = {}
	for raw_c in active_book.categories():
		if raw_c is Dictionary:
			var cid: String = str((raw_c as Dictionary).get("id", ""))
			if cid != "" and not cat_map.has(cid):
				var cat_obj: Dictionary = {
					"id": cid,
					"name_key": "ui.achievements.cat." + cid,
					"name": str((raw_c as Dictionary).get("name", cid)),
					"earned_count": 0,
					"total": 0,
					"entries": []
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
		var rec: Dictionary = (
			active_book.store.earned.get(aid, {})
			if (is_earned and active_book.store.earned.get(aid, {}) is Dictionary)
			else {}
		)
		var cond: Variant = a.get("condition", {})
		var prog: Dictionary = (
			_root_tier_mastery_progress(cond as Dictionary, seen_tiers)
			if (cond is Dictionary and str((cond as Dictionary).get("type", "")) == "root_tier_mastery")
			else {}
		)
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
			"progress_key": str(prog.get("progress_key", "")),
			"progress_params": Dictionary(prog.get("progress_params", {})),
			"progress_text": str(prog.get("progress_text", "")),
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
		cat_order.append(
			{
				"id": "_other",
				"name_key": "ui.achievements.cat._other",
				"name": "Other",
				"earned_count": uncategorized_earned,
				"total": uncategorized.size(),
				"entries": uncategorized
			}
		)
	var raw_notice: String = str(active_book.store.load_notice)
	return (
		{
			"total": total,
			"earned_count": earned_count,
			"pct": 0.0 if total == 0 else (100.0 * float(earned_count) / float(total)),
			"categories": cat_order,
			"eligibility": elig,
			"hoa_than_root_tiers": hoa_than_tiers,
			"notice_key": "ui.achievements.notice.store" if raw_notice != "" else "",
			"notice_params": {"message": raw_notice} if raw_notice != "" else {},
			"notice": raw_notice,
		}
		. duplicate(true)
	)


static func _achievements_eligibility(s: GameSession) -> Dictionary:
	var reason_entries: Array = []
	var reasons: Array[String] = []
	var add_reason := func(key: String, msg: String, params: Dictionary = {}) -> void:
		reason_entries.append({"reason_key": "ui.achievements.eligibility." + key, "params": params})
		reasons.append(msg)
	if s == null or s.player == null:
		add_reason.call("no_active_life", "No active life in progress (start a Fated life to earn achievements).")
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
			"reasons": reasons
		}
	var c: Character = s.player
	var birth_mode: String = str(c.birth_mode)
	var cheated: bool = bool(s.cheated)
	var mode: String = str(s.playthrough_mode)
	var death_reloaded: bool = bool(s.death_reloaded)
	var trib_on: bool = bool(s.tribulation_enabled)
	var enabled: bool = _Achievements.enabled_for(c)
	var can_normal: bool = enabled and not cheated
	if not enabled:
		add_reason.call("self_made", "Self-made (Tự Định) life: achievements are disabled.", {"birth_mode": birth_mode})
	if cheated:
		add_reason.call(
			"cheated",
			"Debug commands, buildgen, or --set overrides were used in this playthrough: achievements are disabled."
		)
	if mode == KarmicRules.MODE_CONTINUE:
		add_reason.call(
			"continue_mode",
			"Continue mode playthrough: [One Life] prestige achievements are unavailable.",
			{"playthrough_mode": mode}
		)
	elif mode == KarmicRules.MODE_ONE_LIFE:
		if death_reloaded:
			(
				add_reason
				. call(
					"death_reloaded",
					"One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked."
				)
			)
		elif str(s.playthrough_id) == "":
			add_reason.call(
				"missing_playthrough_id",
				"Missing playthrough identifier (playthrough_id): [One Life] prestige achievements are blocked."
			)
	if not trib_on:
		add_reason.call(
			"tribulation_off",
			"Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked."
		)
	return {
		"can_earn_normal": can_normal,
		"can_earn_one_life": can_normal and _Achievements.one_life_eligible(s),
		"can_earn_tribulation": can_normal and trib_on,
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
		for raw_t in raw_req as Array:
			var ti: int = int(raw_t)
			if not seen_req.has(ti):
				seen_req[ti] = true
				req_tiers.append(ti)
	req_tiers.sort()
	var completed: Array[int] = []
	var remaining: Array[int] = []
	var comp_s: PackedStringArray = PackedStringArray()
	var rem_s: PackedStringArray = PackedStringArray()
	for ti in req_tiers:
		if seen_tiers.has(ti):
			completed.append(ti)
			comp_s.append(str(ti))
		else:
			remaining.append(ti)
			rem_s.append(str(ti))
	var text: String
	if completed.is_empty():
		text = "%d / %d root tiers (remaining: %s)" % [0, req_tiers.size(), ", ".join(rem_s)]
	elif remaining.is_empty():
		text = "%d / %d root tiers (completed: %s)" % [completed.size(), req_tiers.size(), ", ".join(comp_s)]
	else:
		text = (
			"%d / %d root tiers (completed: %s; remaining: %s)"
			% [completed.size(), req_tiers.size(), ", ".join(comp_s), ", ".join(rem_s)]
		)
	return {
		"progress_key": "ui.achievements.progress.root_tier_mastery",
		"progress_params":
		{
			"earned": completed.size(),
			"total": req_tiers.size(),
			"earned_tiers": completed,
			"remaining_tiers": remaining,
			"required_tiers": req_tiers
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
	books.append(
		{
			"id": "achievements",
			"name_key": "ui.codex.book.achievements",
			"name": "Achievements (Thành Tựu)",
			"effect": "",
			"counts_for_karma": false,
			"has_known_tier": false,
			"earned": int(av.get("earned_count", 0)),
			"total": int(av.get("total", 0))
		}
	)
	ov["books"] = books
	ov["by_book"] = by_book
	ov["achievements"] = av
	if s != null and s.gd != null:
		ov["playthrough_mode"] = s.playthrough_mode
		ov["karma"] = s.karma
		ov["k_new_this_life"] = s.k_new_this_life
		ov["known_per_karma"] = maxi(1, int(KarmicRules.config(s.gd).get("known_per_karma", 6)))
		ov["accrued_karma_this_life"] = (
			KarmicRules.karma_earned(
				s.gd,
				s.playthrough_mode,
				s.player.birth_mode,
				s.cheated,
				s.player.realm_index,
				s.is_heir_life,
				s.start_realm_this_life,
				s.k_new_this_life
			)
			if (s.player != null and not _is_observer_mode(s) and not _is_sandbox_mode(s))
			else 0
		)
	return ov.duplicate(true)


## Read-only. Succession screen view (epitaph, karma, heirs with portraits & costs, lineage survival,
## rebirth origins, perk-extra bounds). Never mutates session state or RNG (AC-CK-18).
static func succession_view(s: GameSession) -> Dictionary:
	if s == null or (s.player == null and str(s.playthrough_status) != KarmicRules.STATUS_SUCCESSION):
		return {}
	var opts: Dictionary = s.succession_options().duplicate(true)
	var heirs_out: Array = []
	for h in Array(opts.get("heirs", [])):
		var hc: Dictionary = Dictionary(h).duplicate(true)
		var prec: Dictionary = s.db.peek_record("people", str(hc.get("id", ""))) if s.db != null else {}
		hc["portrait"] = portrait_of(s, prec) if not prec.is_empty() else {}
		heirs_out.append(hc)
	opts["heirs"] = heirs_out
	var d_name: String = str(opts.get("deceased_name", "")).strip_edges()
	var d_ri: int = int(opts.get("deceased_realm_index", -1)) if opts.has("deceased_realm_index") else -1
	var d_realm_label: String = str(opts.get("deceased_realm_label", "")).strip_edges()
	var d_age: int = int(opts.get("deceased_age", -1)) if opts.has("deceased_age") else -1
	var p_inputs_v: Variant = opts.get("deceased_portrait_inputs", null)
	var p_inputs: Dictionary = (p_inputs_v as Dictionary).duplicate(true) if p_inputs_v is Dictionary else {}
	var d_portrait: Dictionary = {}
	var d_id: String = str(opts.get("deceased_id", "")).strip_edges()
	var drec: Dictionary = s.db.peek_record("people", d_id) if (d_id != "" and s.db != null) else {}
	if not p_inputs.is_empty():
		d_portrait = portrait_of(s, p_inputs)
	elif not drec.is_empty():
		d_portrait = portrait_of(s, drec)
	opts["deceased_name"] = d_name
	opts["deceased_realm_index"] = d_ri
	opts["deceased_realm_label"] = d_realm_label
	opts["deceased_age"] = d_age
	opts["deceased_portrait"] = d_portrait

	# Populate starter watch candidates metadata (former sect leader + living close ties)
	# so SuccessionScreen._init_starter_watch_candidates() offers former sect leader, heirs, and close ties.
	var sl_id: String = ""
	var sl_name: String = ""
	var lin_d: Dictionary = opts.get("lineage", {}) as Dictionary if opts.get("lineage") is Dictionary else {}
	var d_sect_id: String = str(lin_d.get("sect_id", "")).strip_edges()
	if d_sect_id == "" and not drec.is_empty():
		d_sect_id = str(drec.get("sect_id", "")).strip_edges()
	if d_sect_id != "" and s.db != null:
		var srec: Dictionary = s.db.peek_record("sects", d_sect_id)
		var cand_sl: String = str(srec.get("leader_id", "")).strip_edges()
		if cand_sl != "" and cand_sl != d_id:
			var sl_rec: Dictionary = s.db.peek_record("people", cand_sl)
			if not sl_rec.is_empty() and bool(sl_rec.get("alive", true)) and not bool(sl_rec.get("is_beast", false)):
				sl_id = cand_sl
				sl_name = str(sl_rec.get("name", cand_sl)).strip_edges()
	opts["sect_leader_id"] = sl_id
	opts["sect_leader_name"] = sl_name
	if opts.get("lineage") is Dictionary:
		(opts["lineage"] as Dictionary)["sect_leader_id"] = sl_id
		(opts["lineage"] as Dictionary)["sect_leader_name"] = sl_name
	opts["notable_ties"] = _succession_notable_ties(s, d_id, drec)
	return opts.duplicate(true)


static func _succession_notable_ties(s: GameSession, dead_id: String, dead_rec: Dictionary) -> Array:
	if s == null or s.db == null or dead_id == "":
		return []
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var by_partner: Dictionary = {}

	var register_tie := func(partner_id: String, kind_tag: String, priority: int, strength: float, pinned: bool) -> void:
		var pid: String = partner_id.strip_edges()
		if pid == "" or pid == dead_id:
			return
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty() or not bool(prec.get("alive", false)) or bool(prec.get("is_beast", false)):
			return
		var ridx: int = int(prec.get("realm_index", 0))
		var stg: int = int(prec.get("stage", 0))
		if not by_partner.has(pid):
			var pnm: String = str(prec.get("name", pid)).strip_edges()
			by_partner[pid] = {
				"pid": pid,
				"id": pid,
				"partner_id": pid,
				"name": pnm if pnm != "" else pid,
				"partner": pnm if pnm != "" else pid,
				"relation": kind_tag,
				"kinds": [kind_tag],
				"realm_index": ridx,
				"realm_label": gd.realm_label(ridx, stg) if gd != null else "Realm %d" % ridx,
				"is_pinned": pinned,
				"strength": strength,
				"_prio": priority,
			}
		else:
			var cur: Dictionary = by_partner[pid] as Dictionary
			var ks: Array = cur["kinds"] as Array
			if not ks.has(kind_tag):
				ks.append(kind_tag)
			if priority < int(cur.get("_prio", 99)):
				cur["_prio"] = priority
				cur["relation"] = kind_tag
			if pinned:
				cur["is_pinned"] = true
			if strength > float(cur.get("strength", 0.0)):
				cur["strength"] = strength

	for raw_t in db.ties_of_any(dead_id):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var ta: String = str(t.get("a", "")).strip_edges()
		var tb: String = str(t.get("b", "")).strip_edges()
		if ta != dead_id and tb != dead_id:
			continue
		var partner: String = tb if ta == dead_id else ta
		var pin_d: Dictionary = t.get("pin", {}) as Dictionary if t.get("pin") is Dictionary else {}
		for k in pin_d:
			var ks: String = str(k)
			if ks == "su_do":
				var master_id: String = str(pin_d.get("su_do", "")).strip_edges()
				if master_id == partner:
					register_tie.call(partner, "master", 2, 100.0, true)
				else:
					register_tie.call(partner, "disciple", 3, 95.0, true)
			elif bool(pin_d[k]) or str(pin_d[k]) != "":
				var prio: int = 0 if (ks == "dao_lu" or ks == "spouse") else (1 if ks == "ket_nghia" else 4)
				register_tie.call(partner, ks, prio, 100.0, true)
		var feud_d: Dictionary = t.get("feud", {}) as Dictionary if t.get("feud") is Dictionary else {}
		if not feud_d.is_empty():
			register_tie.call(partner, "feud", 4, 85.0, true)
		var soft_d: Dictionary = t.get("soft", {}) as Dictionary if t.get("soft") is Dictionary else {}
		if not soft_d.is_empty():
			var sk: String = str(soft_d.get("kind", "")).strip_edges()
			var sv: float = float(soft_d.get("s", soft_d.get("strength", 0.0)))
			if sk != "":
				var sprio: int = 5 if sk == "rival" else (6 if sk == "friend" else 7)
				register_tie.call(partner, sk, sprio, sv, false)
		var debt_d: Dictionary = t.get("debt", {}) as Dictionary if t.get("debt") is Dictionary else {}
		if not debt_d.is_empty():
			register_tie.call(partner, "debt", 8, 25.0, false)

	# Include explicit master_id and pre-death disciples snapshot if not already linked via ties.
	var explicit_master: String = str(dead_rec.get("master_id", "")).strip_edges()
	if explicit_master != "":
		register_tie.call(explicit_master, "master", 2, 100.0, true)
	var pre_discs_v: Variant = s.get("_last_death_disciples")
	if pre_discs_v is Array:
		for raw_d in pre_discs_v as Array:
			register_tie.call(str(raw_d), "disciple", 3, 95.0, true)

	var rows: Array = by_partner.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("_prio", 99))
		var pb: int = int(b.get("_prio", 99))
		if pa != pb:
			return pa < pb
		var sa: float = float(a.get("strength", 0.0))
		var sb: float = float(b.get("strength", 0.0))
		if not is_equal_approx(sa, sb):
			return sa > sb
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		return str(a.get("pid", "")) < str(b.get("pid", ""))
	)
	var out: Array = []
	for i in mini(12, rows.size()):
		var r: Dictionary = (rows[i] as Dictionary).duplicate(true)
		r.erase("_prio")
		out.append(r)
	return out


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
		var req_lv: int = int(r.get("min_level", 0))
		var level_ok: bool = dan_lv >= req_lv
		var has_ing: bool = bool(s.alchemy.find_ingredients(c, r).get("ok", false)) if s.alchemy != null else false
		(
			out
			. append(
				{
					"id": rid,
					"name": str(r.get("name", rid)),
					"desc": str(r.get("desc", "")),
					"min_level": req_lv,
					"difficulty": int(r.get("difficulty", 50)),
					"price": int(r.get("price", 0)),
					"remembered": s.codex != null and s.codex.is_recipe_known(rid),
					"level_ok": level_ok,
					"has_ingredients": has_ing,
					"usable": level_ok and has_ing,
					"chance": s.alchemy.success_chance(c, sh, r).total if s.alchemy != null else 0.0,
				}
			)
		)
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
			for sd in Array(s.templates.get_story(sid_def).get("stages", [])):
				if sd is Dictionary and str((sd as Dictionary).get("id", "")) == stage_id:
					stage_label = str((sd as Dictionary).get("label", (sd as Dictionary).get("name", stage_id)))
					break
		var ch_id: String = str(st.get("chain_id", ""))
		var cb: Dictionary = _EventStore.get_chain_budget(s.db, ch_id) if ch_id != "" else {}
		(
			out
			. append(
				{
					"id": str(st.get("id", "")),
					"story_id": sid_def,
					"name": str(st.get("name", sid_def)),
					"stage": stage_id,
					"stage_label": stage_label,
					"last_event": str(st.get("last_event", "")),
					"budget_left":
					(
						int(roundf(float(Dictionary(cb.get("left", {})).get("linh_thach", 0.0))))
						if not cb.is_empty()
						else 0
					),
					"items_left":
					maxi(0, int(cb.get("items_max", 0)) - int(cb.get("items_used", 0))) if not cb.is_empty() else 0,
					"timeout_left":
					maxi(0, int(st.get("started_season", now_s)) + int(st.get("timeout_seasons", 24)) - now_s),
				}
			)
		)
	return out


static func _news_gp_id(ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	for k in ["gp_id", "project_id", "great_project_id"]:
		var v: String = str(data.get(k, "")).strip_edges()
		if v != "":
			return v
	var ev_type: String = str(ev.get("type", "")).to_lower()
	var tkey: String = str(data.get("text_key", "")).to_lower()
	if ev_type.begins_with("great_project_") or tkey.begins_with("history.great_project_"):
		var pl_d: String = str(data.get("place_id", "")).strip_edges()
		if pl_d != "":
			return pl_d
		var pls: Array = Array(ev.get("places", []))
		if not pls.is_empty():
			return str(pls[0]).strip_edges()
	return ""


static func _classify_news_category(s: GameSession, ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var explicit: String = str(data.get("category", "")).strip_edges().to_lower()
	if explicit in ["world", "sects", "cast", "personal"]:
		return explicit
	var ev_type: String = str(ev.get("type", "")).to_lower()
	var tkey: String = str(data.get("text_key", "")).to_lower()
	var gp_id: String = _news_gp_id(ev)
	var is_swe: bool = str(data.get("scripted_event_id", "")).strip_edges() != "" or ev_type == "scripted_world_event"
	if gp_id != "" or is_swe:
		return "world"
	var player_id: String = s.player.id if (s != null and s.player != null) else ""
	var people_arr: Array = Array(ev.get("people", []))
	var involves_player: bool = player_id != "" and people_arr.has(player_id)
	var is_divine: bool = bool(data.get("divine", false)) or ev_type == "divine_intervention"
	if involves_player or (not bool(data.get("newsworthy", false)) and not is_divine):
		return "personal"
	if bool(data.get("cast_life", false)) or ev_type == "cast_life":
		return "cast"
	if (
		str(data.get("sect_id", "")).strip_edges() != ""
		or str(data.get("sect_key", "")).strip_edges() != ""
		or str(data.get("war_id", "")).strip_edges() != ""
		or ev_type.contains("sect")
		or ev_type.contains("war")
		or ev_type.contains("truce")
		or ev_type.contains("auction")
		or tkey.contains("sect")
		or tkey.contains("war")
		or tkey.contains("truce")
		or tkey.contains("auction")
	):
		return "sects"
	var folded: String = TextNorm.fold(
		"%s %s %s" % [ev_type, str(ev.get("text", "")), str(data.get("narration", ""))]
	)
	if (
		folded.contains("tong mon")
		or folded.contains("tong phai")
		or folded.contains("truong lao")
		or folded.contains("chuong mon")
		or folded.contains("mon chu")
		or folded.contains("dau gia")
		or folded.contains("sect")
		or folded.contains("war")
		or folded.contains("truce")
		or folded.contains("treaty")
		or folded.contains("alliance")
		or folded.contains("auction")
		or folded.contains("宗门")
		or folded.contains("宗派")
		or folded.contains("长老")
		or folded.contains("掌门")
		or folded.contains("门主")
		or folded.contains("拍卖")
		or folded.contains("开战")
		or folded.contains("停战")
		or folded.contains("和约")
		or folded.contains("结盟")
		or folded.contains("同盟")
		or folded.contains("战争")
	):
		return "sects"
	if str(data.get("cast_key", "")).strip_edges() != "":
		return "cast"
	if s != null and s.db != null:
		for raw_pid in people_arr:
			var pid: String = str(raw_pid).strip_edges()
			if pid == "" or pid == player_id:
				continue
			var p_rec: Dictionary = s.db.peek_record("people", pid)
			if str(p_rec.get("cast_key", "")).strip_edges() != "":
				return "cast"
	return "world"


static func _enrich_news_event(s: GameSession, ev: Dictionary) -> Dictionary:
	var copy: Dictionary = ev.duplicate(true)
	var data: Dictionary = Dictionary(copy.get("data", {}))
	var active_prov: Object = _active_l10n_provider(null)
	var ev_type_n: String = str(copy.get("type", "")).strip_edges().to_lower()
	if ProseComposer.has_composer_payload(copy):
		var composed_news: String = ProseComposer.compose_event(
			active_prov, copy, s.db if s != null else null
		)
		if composed_news != "":
			copy["text"] = composed_news
			copy.erase("text_key")
			if copy.get("data") is Dictionary:
				(copy["data"] as Dictionary).erase("text_key")
	elif ev_type_n == "npc_event" or str(data.get("text_key", "")) == "history.npc_event":
		var loc_c: String = _QueryChronicle._resolve_locale({"loc": active_prov})
		var tp_n: Dictionary = data.get("text_params", {}) as Dictionary if data.get("text_params") is Dictionary else {}
		var expanded_n: String = _QueryChronicle._expand_npc_event_stub(
			s.db if s != null else null, copy, data, tp_n, {"loc": active_prov}, loc_c
		)
		if expanded_n != "":
			copy["text"] = expanded_n
			copy.erase("text_key")
			if copy.get("data") is Dictionary:
				(copy["data"] as Dictionary).erase("text_key")
	elif (
		ev_type_n.begins_with("artifact_")
		or ev_type_n in [
			"era_dao_congress",
			"era_apex_cultivator",
			"sect_war",
			"sect_schism",
			"tick_breakthrough",
			"tick_duel",
			"tick_duel_kill",
			"tick_death",
			"sect_succession",
		]
	):
		var loc_a: String = _QueryChronicle._resolve_locale({"loc": active_prov})
		var rendered_a: String = _QueryChronicle._render_event_display_text(
			s.db if s != null else null, copy, {"loc": active_prov}, loc_a, loc_a.begins_with("en")
		)
		if rendered_a != "":
			copy["text"] = rendered_a
			if ev_type_n in ["sect_war", "sect_schism", "era_dao_congress", "era_apex_cultivator", "tick_duel_kill", "sect_succession"]:
				copy.erase("text_key")
				if copy.get("data") is Dictionary:
					(copy["data"] as Dictionary).erase("text_key")
	copy["importance_tier"] = _QueryChronicle.event_importance_tier(copy, s.db if s != null else null)
	var loc_news_code: String = _QueryChronicle._resolve_locale({"loc": active_prov})
	var is_en_news: bool = loc_news_code.begins_with("en")
	var player_id: String = s.player.id if (s != null and s.player != null) else ""
	var cat: String = _classify_news_category(s, copy)
	var gp_id: String = _news_gp_id(copy)

	var person_ids: Array[String] = []
	var person_chips: Array = []
	var seen_p: Dictionary = {}
	var raw_people: Array = Array(copy.get("people", [])).duplicate()
	var data_pid: String = str(data.get("person_id", "")).strip_edges()
	if data_pid != "":
		raw_people.append(data_pid)
	for raw_pid in raw_people:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "" or pid == player_id or seen_p.has(pid):
			continue
		seen_p[pid] = true
		person_ids.append(pid)
		if person_chips.size() < 3 and s != null and s.db != null:
			var prec: Dictionary = s.db.peek_record("people", pid)
			var pname: String = str(prec.get("name", "")).strip_edges()
			if pname != "":
				person_chips.append({"id": pid, "name": pname})

	var place_ids: Array[String] = []
	var place_chips: Array = []
	var seen_pl: Dictionary = {}
	var raw_places: Array = Array(copy.get("places", [])).duplicate()
	var data_plid: String = str(data.get("place_id", "")).strip_edges()
	if data_plid != "":
		raw_places.append(data_plid)
	for raw_plid in raw_places:
		var plid: String = str(raw_plid).strip_edges()
		if plid == "" or seen_pl.has(plid):
			continue
		seen_pl[plid] = true
		place_ids.append(plid)
		if place_chips.size() < 2 and s != null and s.db != null:
			var plrec: Dictionary = s.db.peek_record("places", plid)
			var plname: String = str(plrec.get("name", "")).strip_edges()
			if plname != "":
				if is_en_news:
					plname = ProseComposer.localize_dynamic_place_name(plname, true)
				place_chips.append({"id": plid, "name": plname})

	copy["category"] = cat
	copy["person_ids"] = person_ids
	copy["person_chips"] = person_chips
	copy["place_ids"] = place_ids
	copy["place_chips"] = place_chips
	copy["gp_id"] = gp_id
	return copy


## Read-only. Player-relevant news and uncovered chronicles with pagination, category filtering,
## and structured metadata ({news, annals_uncovered, total_count, annals_total_count, page, limit,
## total_pages, category, category_counts, latest_event_id}).
## Strictly excludes hidden chronicles where [method EventEngine.is_hidden_chronicle] is true (AC-WG-56).
## Backward-compatible default signature: callers passing `(session)` receive up to 250 items on page 0.
static func event_news(
	s: GameSession, limit: int = 250, page: int = 0, category: String = "all", sort_mode: String = "newest"
) -> Dictionary:
	var cat_norm: String = category.strip_edges().to_lower()
	if not (cat_norm in ["all", "world", "sects", "cast", "personal"]):
		cat_norm = "all"
	var sort_norm: String = sort_mode.strip_edges().to_lower()
	var eff_page: int = maxi(0, page)
	var empty_counts: Dictionary = {"all": 0, "world": 0, "sects": 0, "cast": 0, "personal": 0}
	if s == null or s.db == null:
		return {
			"news": [],
			"annals_uncovered": [],
			"total_count": 0,
			"annals_total_count": 0,
			"page": eff_page,
			"limit": limit,
			"total_pages": 1,
			"category": cat_norm,
			"category_counts": empty_counts,
			"latest_event_id": "",
		}
	var player_id: String = s.player.id if s.player != null else ""
	var is_obs: bool = _is_observer_mode(s)
	var news_idx_key: Array = [s.state_revision, s.db.count("events"), player_id, is_obs]
	var news_idx: Dictionary = {}
	var cached_idx: Variant = s.cache_get("event_news_index", null)
	if cached_idx is Dictionary and (cached_idx as Dictionary).get("key", null) == news_idx_key:
		news_idx = (cached_idx as Dictionary)["data"] as Dictionary
	else:
		var by_cat: Dictionary = {"all": [], "world": [], "sects": [], "cast": [], "personal": []}
		var all_annals: Array = []
		var cat_counts_b: Dictionary = empty_counts.duplicate()
		var latest_id_b: String = ""
		var all_ev: Array = s.db.all("events")
		for i in range(all_ev.size() - 1, -1, -1):
			var ev: Dictionary = all_ev[i]
			if _EventEngine.is_hidden_chronicle(ev):
				continue
			var ev_data: Dictionary = Dictionary(ev.get("data", {}))
			if bool(ev_data.get("uncovered", false)):
				all_annals.append(ev)
			var is_divine_ev: bool = bool(ev_data.get("divine", false)) or str(ev.get("type", "")) == "divine_intervention"
			var is_macro_ev: bool = _QueryChronicle.event_importance_tier(ev) >= 4
			if _EventEngine.is_news_for_player(s.db, ev, player_id) or (is_obs and is_divine_ev) or is_macro_ev:
				if latest_id_b == "":
					latest_id_b = str(ev.get("id", ""))
				var ev_cat: String = _classify_news_category(s, ev)
				cat_counts_b["all"] = int(cat_counts_b["all"]) + 1
				cat_counts_b[ev_cat] = int(cat_counts_b.get(ev_cat, 0)) + 1
				(by_cat["all"] as Array).append(ev)
				if by_cat.has(ev_cat):
					(by_cat[ev_cat] as Array).append(ev)
		news_idx = {
			"by_cat": by_cat,
			"annals": all_annals,
			"cat_counts": cat_counts_b,
			"latest_id": latest_id_b,
		}
		s.cache_put("event_news_index", {"key": news_idx_key, "data": news_idx})
	var matched_news: Array = (news_idx["by_cat"] as Dictionary).get(cat_norm, []) as Array
	if sort_norm == "importance" and limit > 0:
		var rank_cap: int = maxi(limit * (eff_page + 1), limit)
		matched_news = _QueryChronicle.rank_chronicle_events(matched_news, rank_cap, {"order": "importance"})
	var all_annals_ref: Array = news_idx["annals"] as Array
	var cat_counts: Dictionary = (news_idx["cat_counts"] as Dictionary).duplicate()
	var latest_id: String = str(news_idx["latest_id"])
	var total_news: int = matched_news.size()
	var total_annals: int = all_annals_ref.size()
	var sliced_news: Array = []
	var total_pages: int = 1
	if limit < 0:
		for raw_ev in matched_news:
			sliced_news.append(_enrich_news_event(s, raw_ev as Dictionary))
	elif limit > 0:
		total_pages = maxi(1, int(ceili(float(total_news) / float(limit))))
		var start_idx: int = eff_page * limit
		var end_idx: int = mini(total_news, start_idx + limit)
		for idx in range(start_idx, end_idx):
			sliced_news.append(_enrich_news_event(s, matched_news[idx] as Dictionary))
	var sliced_annals: Array = []
	var annal_end: int = total_annals if limit < 0 else mini(total_annals, maxi(0, limit))
	for ai in annal_end:
		sliced_annals.append((all_annals_ref[ai] as Dictionary).duplicate(true))
	return {
		"news": sliced_news,
		"annals_uncovered": sliced_annals,
		"total_count": total_news,
		"annals_total_count": total_annals,
		"page": eff_page,
		"limit": limit,
		"total_pages": total_pages,
		"category": cat_norm,
		"category_counts": cat_counts,
		"latest_event_id": latest_id,
	}


static func _later_stages(s: GameSession, stages: Array, from_idx: int) -> Array:
	var later: Array = []
	for i in range(from_idx, stages.size()):
		var st_i: Dictionary = Dictionary(stages[i])
		var pi: String = str(st_i.get("place_id", ""))
		later.append(
			{
				"stage": i + 1,
				"kind": str(st_i.get("kind", "")),
				"place_id": pi,
				"place_name": str(s.db.get_record("places", pi).get("name", "")) if pi != "" else ""
			}
		)
	return later


static func _offer_text_arr(q: Dictionary) -> Array:
	var ot_raw: Variant = q.get("offer_text", [])
	return (ot_raw as Array).duplicate(true) if ot_raw is Array else ([str(ot_raw)] if str(ot_raw) != "" else [])


## Read-only. Full Template Quests (#31) journal view:
## {active_cap, active, offers, board, completed, stories, gain_total_w, gain_cap_w, can_gain_boon}.
## Never mutates WorldDB, QuestBoard, or RNG.
static func quests_journal(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.quests == null:
		return {
			"player_place_id": "",
			"active_cap": 3,
			"active": [],
			"offers": [],
			"board": [],
			"completed": [],
			"stories": [],
			"gain_total_w": 0.0,
			"gain_cap_w": 48.0,
			"can_gain_boon": false
		}
	var c: Character = s.player
	var cfg: Dictionary = _QuestRules.config(s.gd)
	var room: Dictionary = _QuestRules.lasting_gain_room(
		s.gd, float(c.quest_gain_total_w), int(c.quest_tree_points_used)
	)
	var map_q := func(arr: Array) -> Array: return arr.map(func(q): return _quest_entry_view(s, q))
	return {
		"player_place_id": c.location_id,
		"active_cap": int(cfg.get("active_cap", 3)),
		"active": map_q.call(s.quests.active_quests(c.id)),
		"offers": map_q.call(s.quests.offered_quests(c.id)),
		"board":
		(
			map_q.call(s.quest_board.list_board(c.location_id))
			if (s.quest_board != null and s.quest_board.has_board(c.location_id))
			else []
		),
		"board_rumor_leads": board_rumor_leads(s),
		"completed": map_q.call(s.quests.ended_quests(c.id)),
		"stories": event_stories(s),
		"gain_total_w": float(c.quest_gain_total_w),
		"gain_cap_w": float(cfg.get("quest_gain_cap_w", 48.0)),
		"can_gain_boon": float(room.get("allowed_w", 0.0)) > 0.0,
	}


## Pure-peek regional Major rumor leads posted on Quest Boards (`Council WB-P2-07`, ADR-0006):
## delegates strictly read-only (`refresh = false`) to [method QuestService.board_rumor_leads].
## Pass `region_id == ""` to read leads at the player's current board (or sibling boards in the
## current region when standing outside a board town), or pass a specific `region_id` / `place_id`.
static func board_rumor_leads(s: GameSession, region_id: String = "") -> Array:
	if s == null or s.player == null or s.db == null or s.quests == null:
		return []
	var place_ids: Array[String] = []
	var clean_reg: String = region_id.strip_edges()
	if clean_reg != "":
		if s.db.has_record("places", clean_reg):
			place_ids.append(clean_reg)
		else:
			var reg: Dictionary = s.db.peek_record("regions", clean_reg)
			for raw_pid in Array(reg.get("places", [])):
				var pid: String = str(raw_pid)
				if pid != "":
					place_ids.append(pid)
	else:
		var here_id: String = str(s.player.location_id)
		if here_id != "":
			if s.quest_board != null and s.quest_board.has_board(here_id):
				place_ids.append(here_id)
			else:
				var here_p: Dictionary = s.db.peek_record("places", here_id)
				var here_reg: String = str(here_p.get("region_id", ""))
				if here_reg != "":
					var reg_rec: Dictionary = s.db.peek_record("regions", here_reg)
					for raw_pid in Array(reg_rec.get("places", [])):
						var pid: String = str(raw_pid)
						if pid != "":
							place_ids.append(pid)
	var out: Array = []
	var seen: Dictionary = {}
	for pid in place_ids:
		var raw_leads: Array = s.quests.board_rumor_leads(pid, null, null, 0, 0, false)
		var p_rec: Dictionary = s.db.peek_record("places", pid)
		var p_name: String = str(p_rec.get("name", pid))
		var p_reg: String = str(p_rec.get("region_id", ""))
		for raw_l in raw_leads:
			if not (raw_l is Dictionary):
				continue
			var lead: Dictionary = (raw_l as Dictionary).duplicate(true)
			var lid: String = str(lead.get("id", "%s:%s" % [pid, str(lead.get("template_id", lead.get("quest_id", "")))]))
			if seen.has(lid):
				continue
			seen[lid] = true
			if not lead.has("board_place_id"):
				lead["board_place_id"] = pid
			if not lead.has("board_place_name"):
				lead["board_place_name"] = p_name
			if not lead.has("region_id") and p_reg != "":
				lead["region_id"] = p_reg
			out.append(lead)
	return out


static func _quest_travel_plan_fn(s: GameSession) -> Callable:
	var c: Character = s.player if s != null else null
	var gd: GameData = s.gd if s != null else null
	var db: WorldDB = s.db if s != null else null
	var sh_q: StatSheet = s.sheet() if (s != null and c != null) else null
	var now_s: int = s.season_index() if s != null else 0
	return func(from_id: String, to_id: String) -> Dictionary:
		if from_id == to_id:
			return {"ok": true, "seasons": 0.0}
		if db == null or from_id == "" or to_id == "":
			return {"ok": false, "code": "no_origin"}
		var tp: Dictionary = db.peek_record("places", to_id)
		if tp.is_empty():
			return {"ok": false, "code": "missing_place"}
		if tp.has("cycle"):
			var seed_str: String = str(db.peek_record("world", "w_meta").get("seed", ""))
			if not bool(MapChange.realm_state(tp, now_s, seed_str).get("open", false)):
				return {"ok": false, "code": "place_closed"}
		if (
			s != null
			and s.knowledge != null
			and not s.knowledge.places.is_empty()
			and (c == null or to_id != c.location_id)
			and not s.knowledge.knows_place(to_id)
		):
			return {"ok": false, "code": "destination_unknown"}
		var leg_used: float = float(s.season_time_used) if (s != null and c != null and from_id == c.location_id) else 0.0
		var qr_res: Dictionary = _QuestRules.estimate_travel_seasons_to(
			from_id, to_id, gd, db, s.knowledge if s != null else null, leg_used, now_s, c, sh_q
		)
		if bool(qr_res.get("reachable", false)):
			return {"ok": true, "seasons": float(qr_res.get("total_time", float(qr_res.get("seasons", 0))))}
		return {"ok": false, "code": str(qr_res.get("reason", "unreachable"))}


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
	var stages: Array = Array(Dictionary(q.get("plan", q)).get("stages", q.get("stages", [])))
	var stage_1: Dictionary = Dictionary(stages[0]).duplicate(true) if not stages.is_empty() else {}
	if not stage_1.is_empty():
		var p1: String = str(stage_1.get("place_id", ""))
		stage_1["place_name"] = str(s.db.peek_record("places", p1).get("name", "")) if p1 != "" else ""
	var off_id: String = str(q.get("offerer_id", ""))
	var off_name: String = str(s.db.lookup(off_id).get("name", off_id)) if off_id != "" else ""
	var adv_id: String = str(q.get("adversary_id", ""))
	var pl_id: String = str(q.get("place_id", ""))
	var now_s: int = s.season_index()
	var est: Dictionary = _QuestRules.estimate_remaining_seasons(
		s.db, s.player, q, _quest_travel_plan_fn(s), s.gd, {}, now_s
	)
	var dl_val: int = int(q.get("deadline", 0))
	var state_s: String = str(q.get("state", "offered"))
	var has_dl_s: bool = (state_s in ["active", "orphaned"]) and q.has("deadline_season")
	var slack_s: int = int(est.slack_seasons) if has_dl_s else (dl_val - int(est.total_seasons))
	var can_meet: bool = (
		bool(est.can_meet_deadline)
		if has_dl_s
		else ((not bool(est.has_inaccessible)) and dl_val >= int(est.total_seasons))
	)
	var out: Dictionary = s.quests.offer_summary(s.player, q).duplicate(true)
	(
		out
		. merge(
			{
				"id": str(q.get("id", quest_id)),
				"template_id": str(q.get("template_id", "")),
				"name": str(q.get("name", quest_id)),
				"name_key": str(q.get("name_key", Dictionary(q.get("plan", {})).get("name_key", ""))),
				"name_params": Dictionary(q.get("name_params", Dictionary(q.get("plan", {})).get("name_params", {}))).duplicate(true),
				"tier": str(q.get("tier", "minor")),
				"offer_kind": str(q.get("offer_kind", "person")),
				"state": state_s,
				"offerer_id": off_id,
				"offerer_name": off_name,
				"offerer_sect_name": _quest_offerer_sect_name(s, q, off_id, off_name),
				"adversary_id": adv_id,
				"adversary_name": str(s.db.lookup(adv_id).get("name", adv_id)) if adv_id != "" else "",
				"place_id": pl_id,
				"place_name": str(s.db.peek_record("places", pl_id).get("name", pl_id)) if pl_id != "" else "",
				"source_fact": Dictionary(q.get("source_fact", {})).duplicate(true),
				"stake_text": str(q.get("stake_text", "")),
				"stake_text_key": str(q.get("stake_text_key", Dictionary(q.get("plan", {})).get("stake_text_key", ""))),
				"stake_text_params": Dictionary(q.get("stake_text_params", Dictionary(q.get("plan", {})).get("stake_text_params", {}))).duplicate(true),
				"offer_text": _offer_text_arr(q),
				"offer_text_key": str(q.get("offer_text_key", Dictionary(q.get("plan", {})).get("offer_text_key", ""))),
				"offer_text_params": Dictionary(q.get("offer_text_params", Dictionary(q.get("plan", {})).get("offer_text_params", {}))).duplicate(true),
				"text_key": str(q.get("text_key", Dictionary(q.get("plan", {})).get("text_key", ""))),
				"text_params": Dictionary(q.get("text_params", Dictionary(q.get("plan", {})).get("text_params", {}))).duplicate(true),
				"params": Dictionary(q.get("params", Dictionary(q.get("plan", {})).get("params", {}))).duplicate(true),
				"outcomes": Array(q.get("outcomes", [])).duplicate(true),
				"budget": Dictionary(q.get("budget", {})).duplicate(true),
				"deadline": dl_val,
				"travel_seasons": float(est.travel_seasons),
				"travel_seasons_ceil": int(est.travel_seasons_ceil),
				"total_seasons": int(est.total_seasons),
				"slack_seasons": slack_s,
				"can_meet_deadline": can_meet,
				"has_inaccessible": bool(est.has_inaccessible),
				"inaccessible_stops": Array(est.inaccessible_stops).duplicate(true),
				"stage_1": stage_1,
				"later_stages": _later_stages(s, stages, 1),
			},
			true
		)
	)
	return out


static func _quest_offerer_sect_name(s: GameSession, q: Dictionary, off_id: String, off_name: String) -> String:
	if str(q.get("offer_kind", "person")) == "sect":
		return off_name
	if off_id != "" and s != null and s.db != null:
		var off_rec: Dictionary = s.db.lookup(off_id)
		var sid: String = str(off_rec.get("sect_id", ""))
		if sid != "":
			return str(s.db.peek_record("sects", sid).get("name", sid))
	return ""


static func _quest_entry_view(s: GameSession, q: Dictionary) -> Dictionary:
	var now_s: int = s.season_index()
	var stages: Array = Array(Dictionary(q.get("plan", q)).get("stages", q.get("stages", [])))
	var stage_num: int = int(q.get("stage", 1))
	var st_idx: int = clampi(stage_num - 1, 0, maxi(0, stages.size() - 1))
	var cur_stage: Dictionary = Dictionary(stages[st_idx]).duplicate(true) if not stages.is_empty() else {}
	if not cur_stage.is_empty():
		var cp: String = str(cur_stage.get("place_id", ""))
		cur_stage["place_name"] = str(s.db.peek_record("places", cp).get("name", "")) if cp != "" else ""
		cur_stage["at_stage_place"] = cp == "" or (s.player != null and cp == s.player.location_id)
	var est: Dictionary = _QuestRules.estimate_remaining_seasons(
		s.db, s.player, q, _quest_travel_plan_fn(s), s.gd, {}, now_s
	)
	var rem_s: int = int(est.stage_seasons)
	var state_s: String = str(q.get("state", ""))
	var is_live: bool = state_s in ["active", "orphaned"]
	var seasons_left: int = (
		maxi(0, int(q.get("deadline_season", now_s)) - now_s)
		if is_live
		else int(q.get("deadline", 0))
	)
	var has_dl_s: bool = is_live and q.has("deadline_season")
	var slack_s: int = int(est.slack_seasons) if has_dl_s else (seasons_left - int(est.total_seasons))
	var can_meet: bool = (
		bool(est.can_meet_deadline)
		if has_dl_s
		else ((not bool(est.has_inaccessible)) and seasons_left >= int(est.total_seasons))
	)
	var off_id: String = str(q.get("offerer_id", ""))
	var off_name: String = str(s.db.lookup(off_id).get("name", off_id)) if off_id != "" else ""
	var adv_id: String = str(q.get("adversary_id", ""))
	var pl_id: String = str(q.get("place_id", ""))
	return {
		"id": str(q.get("id", "")),
		"template_id": str(q.get("template_id", "")),
		"name": str(q.get("name", "")),
		"name_key": str(q.get("name_key", Dictionary(q.get("plan", {})).get("name_key", ""))),
		"name_params": Dictionary(q.get("name_params", Dictionary(q.get("plan", {})).get("name_params", {}))).duplicate(true),
		"tier": str(q.get("tier", "minor")),
		"offer_kind": str(q.get("offer_kind", "person")),
		"state": state_s,
		"stage": stage_num,
		"stage_count": stages.size(),
		"offerer_id": off_id,
		"offerer_name": off_name,
		"offerer_sect_name": _quest_offerer_sect_name(s, q, off_id, off_name),
		"adversary_id": adv_id,
		"adversary_name": str(s.db.lookup(adv_id).get("name", adv_id)) if adv_id != "" else "",
		"place_id": pl_id,
		"place_name": str(s.db.peek_record("places", pl_id).get("name", pl_id)) if pl_id != "" else "",
		"seasons_left": seasons_left,
		"remaining_s_i": rem_s,
		"travel_seasons": float(est.travel_seasons),
		"travel_seasons_ceil": int(est.travel_seasons_ceil),
		"total_seasons": int(est.total_seasons),
		"slack_seasons": slack_s,
		"can_meet_deadline": can_meet,
		"has_inaccessible": bool(est.has_inaccessible),
		"inaccessible_stops": Array(est.inaccessible_stops).duplicate(true),
		"tight_deadline_warn": is_live and (not can_meet or int(est.total_seasons) > seasons_left),
		"current_stage": cur_stage,
		"later_stages": _later_stages(s, stages, st_idx + 1),
		"outcomes": Array(q.get("outcomes", [])).duplicate(true),
		"budget": Dictionary(q.get("budget", {})).duplicate(true),
		"paid_total": int(q.get("paid_total", 0)),
		"story_id": str(q.get("story_id", "")),
		"stake_text": str(q.get("stake_text", "")),
		"stake_text_key": str(q.get("stake_text_key", Dictionary(q.get("plan", {})).get("stake_text_key", ""))),
		"stake_text_params": Dictionary(q.get("stake_text_params", Dictionary(q.get("plan", {})).get("stake_text_params", {}))).duplicate(true),
		"offer_text": _offer_text_arr(q),
		"offer_text_key": str(q.get("offer_text_key", Dictionary(q.get("plan", {})).get("offer_text_key", ""))),
		"offer_text_params": Dictionary(q.get("offer_text_params", Dictionary(q.get("plan", {})).get("offer_text_params", {}))).duplicate(true),
		"text_key": str(q.get("text_key", Dictionary(q.get("plan", {})).get("text_key", ""))),
		"text_params": Dictionary(q.get("text_params", Dictionary(q.get("plan", {})).get("text_params", {}))).duplicate(true),
		"params": Dictionary(q.get("params", Dictionary(q.get("plan", {})).get("params", {}))).duplicate(true),
	}


static func _outliner_quests(s: GameSession) -> Array:
	if s == null or s.player == null or s.quests == null:
		return []
	var out: Array = []
	for q in s.quests.active_quests(s.player.id):
		var v: Dictionary = _quest_entry_view(s, q)
		var cur: Dictionary = Dictionary(v.get("current_stage", {}))
		(
			out
			. append(
				{
					"id": str(v.id),
					"name": str(v.name),
					"tier": str(v.tier),
					"state": str(v.state),
					"stage": int(v.stage),
					"stage_count": int(v.stage_count),
					"current_kind": str(cur.get("kind", "")),
					"target_place": str(cur.get("place_name", "")),
					"seasons_left": int(v.seasons_left),
					"travel_seasons": float(v.travel_seasons),
					"slack_seasons": int(v.slack_seasons),
					"can_meet_deadline": bool(v.can_meet_deadline),
					"has_inaccessible": bool(v.has_inaccessible),
					"tight_deadline_warn": bool(v.tight_deadline_warn),
				}
			)
		)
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
	var op_s: String = str(cfg.get("op", "")).strip_edges().to_lower()
	if op_s in [Refinery.OP_REATTUNE_ART, "reattune_masterwork_art"]:
		if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
			return {"ok": false, "code": "unavailable", "reason": "session unavailable"}
		var item_id: String = str(cfg.get("item_id", "")).strip_edges()
		var c: Character = s.player
		var sh: StatSheet = s.sheet()
		var check_opts: Dictionary = {
			"event_waiting": s.has_pending_event(),
			"pending_mercy": s.has_pending_mercy(),
			"season_time_used": s.season_time_used,
			"furnace_level_eff": Refinery.furnace_level_eff(s.gd, s.db, c),
			"refine_grade_chance": sh.total("refine_grade_chance"),
			"forge_scarred": s.refinery.has_forge_scarred(c),
		}
		var mats_norm: Variant = _QueryRefining._normalize_query_mats(cfg)
		if mats_norm is Array and not (mats_norm as Array).is_empty():
			check_opts["materials"] = mats_norm
		var ck: Dictionary = s.refinery.check_reattune_art(c, item_id, sh, check_opts)
		var cur_art: String = str(ck.get("current_art", ""))
		if cur_art == "" and item_id != "":
			var rec: Dictionary = s.db.peek_record("items", item_id)
			var arts_a: Array = Array(rec.get("arts", []))
			if not arts_a.is_empty():
				cur_art = str(arts_a[0])
		return {
			"ok": bool(ck.get("ok", false)),
			"code": str(ck.get("code", "")),
			"reason": str(ck.get("reason", "")),
			"item_id": item_id,
			"current_art": cur_art,
			"candidate_arts": Array(ck.get("candidate_arts", [])).duplicate(true),
			"fuel": int(ck.get("fuel", 0)),
			"gp_fee": int(ck.get("gp_fee", 0)),
			"use_gp_kiln": bool(ck.get("use_gp_kiln", false)),
			"chance": float(ck.get("chance", 0.0)),
		}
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


# --- Talismans (Phù Lục / Phù Đạo) — Story m1-tl-007 pure-peek GameQuery reads --------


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
		return {
			"ok": false, "code": "no_game", "reason": "no_game", "seasons_spent": 0, "lines": ["No game in progress."]
		}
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
		var r_s: String = str(pv.get("reason", ""))
		return {"ok": bool(pv.get("ok", false)), "reason": r_s, "reason_key": "focus.reason." + r_s, "params": {}}
	var cd: Dictionary = Dictionary(Advisor.focus_preview(s, focus, params).get("can_do", {}))
	var rk: String = str(cd.get("reason_key", ""))
	return {
		"ok": bool(cd.get("ok", false)),
		"reason": rk,
		"reason_key": rk,
		"params": Dictionary(cd.get("params", {})).duplicate(true)
	}


## Pure read-only preview for a season focus (`time-and-turn.md` Rules 8 & 16, `guidance-layer.md` Rule 7).
static func preview(s: GameSession, focus: String, params: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "reason": "no_game"}
	return (
		retreat_until_ripe_preview(s, str(params.get("recipe_id", "")))
		if focus == "retreat_until_ripe"
		else Advisor.focus_preview(s, focus, params)
	)


## Deterministic, `_read_cache`-memoized, O(1) Focus Previews for all 10 legal Season Focuses
## (`Cultivate`, `Explore`, `Mission`, `Travel`, `ClosedDoor`, `Brew`, `Refine`, `Talisman`,
## `Breakthrough`, `RetreatUntilRipe`) scaled by `focus_yield_share` with 5-tier Risk Bands
## (guidance-layer.md Rule 7, Formula F4, AC-GL-22, AC-GL-23).
## Strictly read-only: < 1 ms, 0 WorldDB writes, 0 session.rng draws, 0 trial fights, 0 secret-tile leaks.
static func focus_previews(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"state_revision": 0, "focus_yield_share": 0.0, "focuses": {}}
	var cache_key: String = "%d|focus_previews|%s" % [s.state_revision, Advisor._focus_params_hash(opts)]
	var cached: Variant = s._read_cache.get(cache_key, null)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var shared: Dictionary = Advisor._build_focus_shared_ctx(s)
	var focuses: Dictionary = {}
	for spec in [
		["Cultivate", Dictionary(opts.get("Cultivate", {}))],
		["Explore", Dictionary(opts.get("Explore", {}))],
		["Mission", Dictionary(opts.get("Mission", {}))],
		["Travel", Dictionary(opts.get("Travel", {"dest_id": str(opts.get("travel_dest_id", ""))}))],
		["ClosedDoor", Dictionary(opts.get("ClosedDoor", {"years": int(opts.get("closed_door_years", 5))}))],
		["Brew", Dictionary(opts.get("Brew", {"recipe_id": str(opts.get("brew_recipe_id", ""))}))],
		["Refine", Dictionary(opts.get("Refine", {}))],
		["Talisman", Dictionary(opts.get("Talisman", {}))],
		["Breakthrough", Dictionary(opts.get("Breakthrough", {}))],
		[
			"RetreatUntilRipe",
			Dictionary(opts.get("RetreatUntilRipe", {"recipe_id": str(opts.get("retreat_recipe_id", ""))}))
		],
	]:
		focuses[str(spec[0])] = Advisor._focus_preview_impl(s, str(spec[0]), spec[1] as Dictionary, shared)
	var out := {
		"state_revision": s.state_revision,
		"focus_yield_share": InteractionRules.focus_yield_share(s.season_time_used),
		"focuses": focuses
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


## Pure-peek continent-wide Great Wonders Ledger (`Council P1-8`, ADR-0006, ADR-0014).
static func great_wonders_ledger(s: GameSession, loc: Variant = null) -> Dictionary:
	return _QueryGreatProjects.great_wonders_ledger(s, loc)


## Shared localized Wonder name & lore resolver keyed strictly by `(continent_id, kind)`. Pure read-only.
static func resolve_wonder_identity(gd: GameData, rec: Dictionary, loc: Variant = null) -> Dictionary:
	return _QueryGreatProjects.resolve_wonder_identity(gd, rec, loc)


static func _gp_tu_linh_upkeep_cut(s: GameSession, home_id: String) -> Variant:
	return _QueryGreatProjects.gp_tu_linh_upkeep_cut(s, home_id)


## Drains queued off-thread [WorldDB] cache evictions on the main thread via [GameSession]
## so `src/ui/` never imports [WorldDB] directly (ADR-0006, ADR-0012).
static func flush_pending_cache_evictions() -> void:
	GameSession.flush_pending_cache_evictions()


## Returns a deep copy of the last resolved event's localization metadata, or `{}` when absent (ADR-0006).
static func last_event_resolve_meta(s: GameSession) -> Dictionary:
	if s != null and s.resolver != null and not s.resolver.last_resolve_meta.is_empty():
		return s.resolver.last_resolve_meta.duplicate(true)
	return {}


## Returns the configured cultivation realm count (at least 5) for read-only UI localization snapshots (ADR-0006).
static func realm_count(s: GameSession) -> int:
	if s != null and s.gd != null:
		return maxi(5, s.gd.realms().size())
	return 5


## Returns a deep copy of the most recent recorded event for [param person_id], or `{}` when absent (ADR-0006).
static func person_last_event(s: GameSession, person_id: String) -> Dictionary:
	if s == null or s.db == null or person_id == "":
		return {}
	var evs: Array = s.db.events_of(person_id)
	if evs.is_empty() or not (evs[-1] is Dictionary):
		return {}
	var copy: Dictionary = (evs[-1] as Dictionary).duplicate(true)
	if ProseComposer.has_composer_payload(copy):
		var composed_last: String = ProseComposer.compose_event(_active_l10n_provider(null), copy, s.db)
		if composed_last != "":
			copy["text"] = composed_last
			copy.erase("text_key")
			if copy.get("data") is Dictionary:
				(copy["data"] as Dictionary).erase("text_key")
	return copy


# --- Wave B2: Combat Sustain Telemetry, Pre-Commit Build Delta, 24-Fight Realm Benchmark,
#              Sect Pavilion/Treasury/Politics Detail & Evergreen Cycles (ADR-0006 Pure-Peek) ---


const _ALWAYS_FILTER_KEYS := [
	"for",
	"dtype",
	"element",
	"tags",
	"kind",
	"stack",
	"status",
	"art_id",
	"not_tags",
	"not_art_id",
	"is_crit",
	"source",
	"group",
]


static func _eval_opening_read(prof: FighterProfile, rd: EffectDef.ReadDef) -> Dictionary:
	if prof == null or rd == null:
		return {"known": false, "value": 0.0}
	if rd.side == 1:
		return {"known": false, "value": 0.0}
	if rd.side == 2:
		return {"known": true, "value": 0.0} if rd.key == "time" else {"known": false, "value": 0.0}
	match rd.key:
		"hp_share", "qi_share", "composed":
			return {"known": true, "value": 1.0}
		"hp_missing_share", "qi_missing_share", "pressing", "curses", "distinct_statuses", "wounded", "broken", "fired", "cleansable", "ward_paid":
			return {"known": true, "value": 0.0}
		"weapon_count":
			return {"known": true, "value": float(prof.weapon_count)}
		"sword_count":
			return {"known": true, "value": float(prof.sword_count)}
		"active_art_count":
			var ac: int = 0
			for a in prof.arts:
				if a != null and not a.is_talisman:
					ac += 1
			return {"known": true, "value": float(ac)}
		"incomplete_sets":
			return {"known": true, "value": float(prof.incomplete_sets)}
		"qi_max_bonus_pct":
			return {"known": true, "value": prof.qi_max_bonus_pct}
		"untaught_variant":
			return {"known": true, "value": 1.0 if prof.untaught_variant_elem != "" else 0.0}
		"evade":
			return {"known": true, "value": prof.evade}
		"tam_ma":
			return {"known": true, "value": prof.tam_ma}
		"boss":
			return {"known": true, "value": 1.0 if prof.boss else 0.0}
		"field_up":
			return {"known": true, "value": 1.0 if prof.formation_standing else 0.0}
		"body_shield_share":
			return {"known": true, "value": 1.0 if prof.body_shield > 0.0 else 0.0}
		"life":
			return {"known": true, "value": float(prof.life.get(rd.param, 0.0))}
		"tech_layer":
			return {"known": true, "value": float(prof.tech_layers.get(rd.param, 0.0))}
		"has_tag":
			return {"known": true, "value": 1.0 if prof.tags.has(rd.param) else 0.0}
		"purity":
			return {"known": true, "value": float(prof.purity.get(rd.param, 0.0))}
		_:
			return {"known": false, "value": 0.0}


static func _eval_opening_cond(prof: FighterProfile, cd: EffectDef.CondDef) -> bool:
	if cd == null:
		return true
	if cd.is_any:
		for sub in cd.any:
			if sub is EffectDef.CondDef and _eval_opening_cond(prof, sub as EffectDef.CondDef):
				return true
		return false
	var rv: Dictionary = _eval_opening_read(prof, cd.read)
	if not bool(rv.known):
		return false
	var lhs: float = float(rv.value)
	var rhs: float = cd.value
	match cd.op:
		">=":
			return lhs >= rhs - 1e-9
		"<=":
			return lhs <= rhs + 1e-9
		">":
			return lhs > rhs + 1e-9
		"<":
			return lhs < rhs - 1e-9
		"==":
			return absf(lhs - rhs) <= 1e-9
		_:
			return false


static func _always_str_match(actual: String, expected: Variant) -> bool:
	var a_l: String = actual.to_lower()
	if expected is Array:
		for item in expected as Array:
			if str(item).to_lower() == a_l:
				return true
		return false
	return str(expected).to_lower() == a_l


static func _always_filter_matches(filt: Dictionary, art: ArtDef) -> bool:
	if filt.is_empty():
		return true
	for fk in _ALWAYS_FILTER_KEYS:
		if not filt.has(fk):
			continue
		var fv: Variant = filt[fk]
		if fv == null:
			continue
		if fv is String and (fv as String) == "":
			continue
		if fv is Array and (fv as Array).is_empty():
			continue
		if art == null:
			return false
		match fk:
			"kind":
				var expected_art: bool = _always_str_match("talisman" if art.is_talisman else "art", fv)
				if not expected_art:
					return false
			"element":
				if not _always_str_match(str(art.element), fv):
					return false
			"dtype":
				if not _always_str_match(str(art.dtype), fv):
					return false
			"art_id":
				if not _always_str_match(str(art.id), fv):
					return false
			"not_art_id":
				if _always_str_match(str(art.id), fv):
					return false
			"group":
				if not _always_str_match(str(art.group), fv):
					return false
			"tags":
				var req_tags: Array = fv as Array if fv is Array else [fv]
				for rt in req_tags:
					if not art.tags_s.has(str(rt)):
						return false
			"not_tags":
				var ban_tags: Array = fv as Array if fv is Array else [fv]
				for bt in ban_tags:
					if art.tags_s.has(str(bt)):
						return false
			"for":
				if not _always_str_match("talisman" if art.is_talisman else "art", fv):
					return false
			_:
				return false
	return true


static func _profile_always_mod_sum(prof: FighterProfile, mod_key: String, art: ArtDef = null) -> float:
	if prof == null or not prof.always_by_key.has(mod_key):
		return 0.0
	var total: float = 0.0
	var entries: Variant = prof.always_by_key[mod_key]
	if entries is Array:
		for raw_e in entries as Array:
			if raw_e is Array:
				var arr: Array = raw_e as Array
				if arr.size() < 2:
					continue
				var eff: EffectDef = arr[0] as EffectDef
				var val: float = float(arr[1])
				var arg: Dictionary = arr[2] as Dictionary if (arr.size() >= 3 and arr[2] is Dictionary) else {}
				if eff != null:
					if not _always_filter_matches(eff.filter, art):
						continue
					var conds_ok: bool = true
					for cd in eff.conds:
						if not _eval_opening_cond(prof, cd):
							conds_ok = false
							break
					if not conds_ok:
						continue
					if eff.scale != null:
						var sv: Dictionary = _eval_opening_read(prof, eff.scale.read)
						if not bool(sv.known):
							continue
						var mult: float = float(sv.value) / maxf(1e-9, eff.scale.per)
						if eff.scale.do_floor:
							mult = floor(mult)
						if eff.scale.has_cap:
							mult = minf(mult, eff.scale.cap)
						mult = maxf(0.0, mult)
						val *= mult
				if not _always_filter_matches(arg, art):
					continue
				total += val
			elif raw_e is Dictionary:
				var ed: Dictionary = raw_e as Dictionary
				var flt: Variant = ed.get("filter", null)
				if flt == null or (flt is Dictionary and _always_filter_matches(flt as Dictionary, art)):
					total += float(ed.get("value", 0.0))
			elif raw_e is Object:
				var obj: Object = raw_e as Object
				var v: Variant = obj.get("value")
				if v is float or v is int:
					total += float(v)
	return total


static func _ward_avg_payload_pts(w: ExtraWardDef) -> float:
	if w == null or w.payload.is_empty():
		return 0.0
	if w.payload.has(&"all"):
		return maxf(0.0, float(w.payload[&"all"]))
	if w.payload.has("all"):
		return maxf(0.0, float(w.payload["all"]))
	var total: float = 0.0
	var cnt: int = 0
	for k in w.payload:
		total += maxf(0.0, float(w.payload[k]))
		cnt += 1
	return (total / float(cnt)) if cnt > 0 else 0.0


static func _art_guard_duty_factor(a: ArtDef) -> float:
	if a == null:
		return 1.0
	var has_guard: bool = (
		not a.guards.is_empty()
		or a.has_user_guard
		or (a.has_meta(&"has_user_guard") and bool(a.get_meta(&"has_user_guard")))
	)
	if a.escape > 0.0:
		return 0.25 if has_guard else 0.35
	if not has_guard:
		return 1.0
	# Emergency heals / guarded finishers fire conditionally rather than blindly on cooldown.
	if a.heal > 0.0 or a.cleanse > 0:
		return 0.35
	return 0.50


## Pure-peek combat sustain & cap telemetry for `CharacterWindow` and [method build_delta]
## (`Opus GP-01`, `Council P1-7`, `WB-P1-04`, `Codex #05`, `T2-02`, ADR-0006): evaluates compiled `always_by_key`
## Array entries (opening conditions, scaling, per-art filters), preserves negative `cost_red` Closes,
## includes `prof.feeds` cooldown haste, guarded emergency/finisher duty reduction, `model == DRAIN` ward drain,
## effect-granted `art_speed`, `evade`, `crit`, and `L1..L5` caps, and reports Qi regen vs burn/s and estimated
## OOM time matching `FightCore`. Zero mutations.
static func combat_sustain_telemetry(
	s: GameSession,
	char_override: Character = null,
	sheet_override: StatSheet = null,
	prof_override: FighterProfile = null
) -> Dictionary:
	var c: Character = char_override if char_override != null else (s.player if s != null else null)
	if s == null or s.gd == null or c == null:
		return {"ok": false}
	var gd: GameData = s.gd
	var sh: StatSheet = (
		sheet_override
		if sheet_override != null
		else (s.sheet() if char_override == null else StatSheet.build(c, gd, s.db, s.tree))
	)
	var prof: FighterProfile = prof_override
	if prof == null:
		prof = FighterCompiler.compile(c, gd, s.db, sh)
		if prof != null and s.db != null:
			Diagrams.compile_read(gd, s.db, c, prof, sh)
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	if prof == null or not k.errors.is_empty():
		return {"ok": false}
	var ce_file: Dictionary = gd.file("combat_engine") if gd.registry.has_file("combat_engine") else {}
	var u_table: Array = Array(ce_file.get("U", [6.31, 15.85, 39.81, 100.0, 1758.33]))
	var r_idx: int = clampi(prof.realm, 0, maxi(0, u_table.size() - 1))
	var u_r: float = float(u_table[r_idx]) if not u_table.is_empty() else 1.0
	var d_r: float = (
		float(k.realm_def[clampi(prof.realm, 0, k.realm_def.size() - 1)]) if not k.realm_def.is_empty() else 1.0
	)
	var hp_max: float = k.health_units * u_r * prof.n_body * k.health_mult * d_r
	var qi_base: float = k.qi_units * u_r * prof.n_qi
	var qi_max: float = qi_base * maxf(0.1, 1.0 + prof.qi_max_bonus_pct / 100.0)
	var res_share: float = clampf(prof.reserved, 0.0, k.reserve_cap)
	var qi_usable: float = qi_max * maxf(0.0, 1.0 - res_share)
	var no_regen: bool = _profile_always_mod_sum(prof, "no_regen") > 0.0
	var pulse_s: float = maxf(0.1, k.pulse)
	var regen_bonus_eff: float = maxf(0.0, prof.regen_bonus + _profile_always_mod_sum(prof, "regen"))
	var regen_per_pulse: float = (
		0.0
		if no_regen
		else qi_max * (k.regen_base + k.regen_k * log(1.0 + regen_bonus_eff / maxf(1e-9, k.regen_k)))
	)
	var passive_qi_regen_s: float = regen_per_pulse / pulse_s
	var art_qi_restore_s: float = 0.0
	var art_qi_burn_s: float = 0.0
	var guarded_burn_saved_s: float = 0.0
	var guarded_art_count: int = 0
	var speed_locked: bool = _profile_always_mod_sum(prof, "speed_locked") > 0.0
	var global_cost_red_eff: float = minf(prof.cost_red + _profile_always_mod_sum(prof, "cost_red"), k.cost_red_cap)

	# Pass 1: base per-slot effective cooldowns so diagram `prof.feeds` haste can be resolved cleanly.
	var base_slot_cds: Dictionary = {}
	var active_arts: Array[ArtDef] = []
	var active_slot_indices: Array[int] = []
	var cost_red_sum: float = 0.0
	var art_speed_mod_sum: float = 0.0
	for slot_i in prof.arts.size():
		var a: ArtDef = prof.arts[slot_i]
		if a == null or a.is_talisman:
			continue
		var art_spd_m: float = _profile_always_mod_sum(prof, "art_speed", a)
		art_speed_mod_sum += art_spd_m
		var speed_mult: float = (
			1.0
			if speed_locked
			else maxf(0.1, 1.0 + (prof.art_speed_pct + art_spd_m + a.node_speed_pct) / 100.0)
		)
		base_slot_cds[slot_i] = maxf(k.cooldown_min, a.cd / speed_mult)
		active_arts.append(a)
		active_slot_indices.append(slot_i)

	# Pass 2: aggregate diagram `prof.feeds` ([from_slot, to_slot, ms]) steady-state cooldown haste.
	var feed_haste_by_slot: Dictionary = {}
	var feed_haste_applied: bool = false
	for raw_fd in prof.feeds:
		var from_i: int = -1
		var to_i: int = -1
		var ms_v: float = 0.0
		if raw_fd is Array and (raw_fd as Array).size() >= 3:
			var fda: Array = raw_fd as Array
			from_i = int(fda[0])
			to_i = int(fda[1])
			ms_v = float(fda[2])
		elif raw_fd is Dictionary:
			var fdd: Dictionary = raw_fd as Dictionary
			from_i = int(fdd.get("from", fdd.get("from_slot", -1)))
			to_i = int(fdd.get("to", fdd.get("to_slot", -1)))
			ms_v = float(fdd.get("ms", 0.0))
		if ms_v > 0.0 and base_slot_cds.has(from_i) and base_slot_cds.has(to_i):
			var src_cd: float = maxf(k.cooldown_min, float(base_slot_cds[from_i]))
			var src_duty: float = _art_guard_duty_factor(prof.arts[from_i])
			var haste_ratio: float = (ms_v / 1000.0) * src_duty / src_cd
			feed_haste_by_slot[to_i] = float(feed_haste_by_slot.get(to_i, 0.0)) + haste_ratio
			feed_haste_applied = true

	var base_cd_total: float = 0.0
	var fed_cd_total: float = 0.0
	for idx_k in active_arts.size():
		var a: ArtDef = active_arts[idx_k]
		var slot_i: int = active_slot_indices[idx_k]
		var base_cd: float = float(base_slot_cds.get(slot_i, maxf(k.cooldown_min, a.cd)))
		var haste_f: float = float(feed_haste_by_slot.get(slot_i, 0.0))
		var eff_cd: float = maxf(k.cooldown_min, base_cd / (1.0 + maxf(0.0, haste_f)))
		base_cd_total += base_cd
		fed_cd_total += eff_cd
		var duty: float = _art_guard_duty_factor(a)
		if duty < 0.999:
			guarded_art_count += 1
		var art_cr_eff: float = minf(prof.cost_red + _profile_always_mod_sum(prof, "cost_red", a), k.cost_red_cap)
		cost_red_sum += art_cr_eff
		var pool_s: String = str(a.pool).to_lower()
		if pool_s == "" or pool_s == "qi":
			var a_cost: float = (
				a.cost
				* k.cost_scale
				* maxf(0.0, 1.0 - art_cr_eff)
				* qi_base
				* maxf(0.0, 1.0 + a.node_cost_pct / 100.0)
			)
			var unguarded_burn: float = maxf(0.0, a_cost) / eff_cd
			var eff_burn: float = unguarded_burn * duty
			art_qi_burn_s += eff_burn
			guarded_burn_saved_s += maxf(0.0, unguarded_burn - eff_burn)
		if a.qi_restore > 0.0:
			art_qi_restore_s += ((a.qi_restore * qi_base) / eff_cd) * duty
	var feed_cd_saved_pct: float = (
		((base_cd_total - fed_cd_total) / base_cd_total) * 100.0 if base_cd_total > 1e-6 else 0.0
	)
	var cost_red_eff: float = (
		cost_red_sum / float(active_arts.size()) if not active_arts.is_empty() else global_cost_red_eff
	)
	var avg_art_speed_mod_pct: float = (
		art_speed_mod_sum / float(active_arts.size())
		if not active_arts.is_empty()
		else _profile_always_mod_sum(prof, "art_speed")
	)

	# Ward Qi burn: cast wards, per-hit wards, and extra `model == DRAIN` wards (matching defence_path.hpp proportional billing).
	var ward_qi_burn_s: float = 0.0
	var drain_ward_burn_s: float = 0.0
	var bill_up: float = maxf(0.0, 1.0 + (prof.ward_bill_pct + _profile_always_mod_sum(prof, "ward_bill")) / 100.0)
	var extra_drain_pts_sum: float = 0.0
	for w0 in prof.wards:
		if w0 != null and w0.model == ExtraWardDef.Model.DRAIN and w0.drain > 0.0:
			extra_drain_pts_sum += _ward_avg_payload_pts(w0)
	var r_raw_est: float = maxf(0.0, prof.ward_pts) + extra_drain_pts_sum
	var basic_cd_s: float = maxf(0.2, k.basic_cooldown)
	var basic_c_val: float = maxf(0.1, float(ce_file.get("basic_coef", 0.55)))
	var ref_in_dps: float = u_r * maxf(0.5, basic_c_val / basic_cd_s)
	var ward_layer_eff: float = maxf(0.1, prof.ward_layer)
	var g_eff: float = maxf(0.1, d_r)
	for w in prof.wards:
		if w == null:
			continue
		if w.model == ExtraWardDef.Model.DRAIN and w.drain > 0.0:
			var w_pts: float = _ward_avg_payload_pts(w)
			var share_dps: float = 0.0
			if r_raw_est > 0.0 and w_pts > 0.0:
				var prevented_dps: float = ref_in_dps * (r_raw_est / (100.0 + r_raw_est))
				share_dps = prevented_dps * (w_pts / r_raw_est)
			else:
				share_dps = ref_in_dps * 0.20
			var d_bill_s: float = share_dps * w.drain * k.drain_scale / ward_layer_eff / g_eff * bill_up
			drain_ward_burn_s += maxf(0.0, d_bill_s)
			ward_qi_burn_s += maxf(0.0, d_bill_s)
		elif w.model == ExtraWardDef.Model.PER_HIT and w.cost > 0.0:
			ward_qi_burn_s += (w.cost * qi_max) / maxf(pulse_s, basic_cd_s)
		elif w.cost > 0.0 and w.cooldown > 0.0:
			ward_qi_burn_s += (w.cost * qi_base) / maxf(pulse_s, w.cooldown)
	var qi_regen_per_s: float = passive_qi_regen_s + art_qi_restore_s
	var qi_burn_per_s: float = art_qi_burn_s + ward_qi_burn_s
	var net_qi_per_s: float = qi_regen_per_s - qi_burn_per_s
	var est_oom_s: float = (qi_usable / (-net_qi_per_s)) if (net_qi_per_s < -1e-6 and qi_usable > 0.0) else -1.0

	var layers_out: Array = []
	var l1_soft_pt: float = float(k.l1_soft[0]) if k.l1_soft.size() >= 1 else 200.0
	for li in 5:
		var lkey: String = "L%d" % (li + 1)
		var l_mod: float = 0.0
		if not active_arts.is_empty():
			for aa in active_arts:
				l_mod += _profile_always_mod_sum(prof, lkey, aa)
			l_mod /= float(active_arts.size())
		else:
			l_mod = _profile_always_mod_sum(prof, lkey)
		var lval: float = (float(prof.layers[li]) if li < prof.layers.size() else 0.0) + l_mod
		var lcap: float = float(k.layer_caps[li]) if li < k.layer_caps.size() else 100.0
		var entry := {
			"layer": lkey,
			"value": snappedf(lval, 0.1),
			"cap": lcap,
			"pct_of_cap": snappedf(clampf(lval / maxf(1.0, lcap), -2.0, 2.0) * 100.0, 0.1),
			"capped": lval >= lcap - 1e-6,
		}
		if li == 0:
			entry["soft_cap"] = l1_soft_pt
			entry["past_soft_cap"] = lval > l1_soft_pt + 1e-6
		layers_out.append(entry)

	var pierce_val: float = maxf(
		0.0,
		(sh.total("pierce_pct") / 100.0 if sh != null else 0.0) + _profile_always_mod_sum(prof, "pierce") / 100.0
	)
	var no_evade: bool = _profile_always_mod_sum(prof, "no_evade") > 0.0
	var evade_val: float = (
		0.0
		if no_evade
		else maxf(0.0, prof.evade + _profile_always_mod_sum(prof, "evade") / 100.0)
	)
	var crit_mod_avg: float = 0.0
	if not active_arts.is_empty():
		for aa in active_arts:
			crit_mod_avg += _profile_always_mod_sum(prof, "crit", aa)
		crit_mod_avg /= float(active_arts.size())
	else:
		crit_mod_avg = _profile_always_mod_sum(prof, "crit")
	var crit_val: float = maxf(0.0, prof.crit + crit_mod_avg / 100.0)
	var crit_cap_to: float = _profile_always_mod_sum(prof, "crit_cap_to")
	var crit_cap_eff: float = minf(k.crit_cap, crit_cap_to) if crit_cap_to > 0.0 else k.crit_cap
	var cap_entry := func(val: float, cap_v: float) -> Dictionary:
		return {
			"value": snappedf(val, 0.0001),
			"value_pct": snappedf(val * 100.0, 0.1),
			"cap": cap_v,
			"cap_pct": snappedf(cap_v * 100.0, 0.1),
			"pct_of_cap": snappedf(clampf(val / maxf(1e-6, cap_v), -2.0, 2.0) * 100.0, 0.1),
			"capped": val >= cap_v - 1e-6,
		}
	return (
		{
			"ok": true,
			"realm_index": prof.realm,
			"hp_max": snappedf(hp_max, 0.1),
			"qi_base": snappedf(qi_base, 0.1),
			"qi_max": snappedf(qi_max, 0.1),
			"qi_usable": snappedf(qi_usable, 0.1),
			"no_regen": no_regen,
			"art_speed_eff_pct": snappedf(prof.art_speed_pct + avg_art_speed_mod_pct, 0.1),
			"passive_qi_regen_per_s": snappedf(passive_qi_regen_s, 0.01),
			"art_qi_restore_per_s": snappedf(art_qi_restore_s, 0.01),
			"qi_regen_per_s": snappedf(qi_regen_per_s, 0.01),
			"art_qi_burn_per_s": snappedf(art_qi_burn_s, 0.01),
			"ward_qi_burn_per_s": snappedf(ward_qi_burn_s, 0.01),
			"drain_ward_qi_burn_per_s": snappedf(drain_ward_burn_s, 0.01),
			"qi_burn_per_s": snappedf(qi_burn_per_s, 0.01),
			"feed_haste_applied": feed_haste_applied,
			"feed_cd_saved_pct": snappedf(feed_cd_saved_pct, 0.1),
			"guarded_art_count": guarded_art_count,
			"guarded_burn_saved_per_s": snappedf(guarded_burn_saved_s, 0.01),
			"net_qi_per_s": snappedf(net_qi_per_s, 0.01),
			"est_oom_s": snappedf(est_oom_s, 0.1) if est_oom_s >= 0.0 else -1.0,
			"sustainable": est_oom_s < 0.0,
			"layers": layers_out,
			"caps":
			{
				"evade": cap_entry.call(evade_val, k.evade_cap),
				"pierce": cap_entry.call(pierce_val, k.pierce_cap),
				"crit": cap_entry.call(crit_val, crit_cap_eff),
				"cost_red": cap_entry.call(cost_red_eff, k.cost_red_cap),
				"reserved": cap_entry.call(prof.reserved, k.reserve_cap),
			},
		}
		. duplicate(true)
	)


static func _normalize_pending_way_nodes(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary:
		for wid_k in raw as Dictionary:
			var wid: String = str(wid_k).strip_edges()
			if wid == "":
				continue
			var nv: Variant = (raw as Dictionary)[wid_k]
			var arr: Array = []
			if nv is Array:
				for x in nv as Array:
					var ni: int = int(x)
					if ni >= 0 and not arr.has(ni):
						arr.append(ni)
			elif nv is int:
				if int(nv) >= 0:
					arr.append(int(nv))
			if not arr.is_empty():
				out[wid] = arr
	elif raw is Array:
		for raw_e in raw as Array:
			if raw_e is Dictionary:
				var ed: Dictionary = raw_e as Dictionary
				var wid: String = str(ed.get("way_id", ed.get("way", ""))).strip_edges()
				if wid == "":
					continue
				if not out.has(wid):
					out[wid] = []
				if ed.has("node_id"):
					var ni: int = int(ed.get("node_id", -1))
					if ni >= 0 and not (out[wid] as Array).has(ni):
						(out[wid] as Array).append(ni)
				for x in Array(ed.get("nodes", [])):
					var ni2: int = int(x)
					if ni2 >= 0 and not (out[wid] as Array).has(ni2):
						(out[wid] as Array).append(ni2)
	return out


static func _build_delta_mod_matches(
	gd: GameData,
	tr0: DaoDoTree,
	db: WorldDB,
	pending_nodes: Array,
	equip_item_id: String,
	after_pf: Dictionary,
	pending_masteries: Dictionary = {},
	pending_way_nodes: Dictionary = {},
	pending_side_ranks: Dictionary = {},
	clone_c: Character = null
) -> Dictionary:
	var arts_lib: Dictionary = (
		Dictionary(gd.file("combat_library").get("arts", {}))
		if (gd != null and gd.registry != null and gd.registry.has_file("combat_library"))
		else {}
	)
	var active_art_tags: Array = []
	for aid_v in Array(after_pf.get("active_art_ids", [])):
		var aid: String = str(aid_v)
		var rec: Dictionary = Dictionary(arts_lib.get(aid, {}))
		var tset: Dictionary = {}
		for raw_t in Array(rec.get("tags", [])):
			var ct: String = BuildPreflightAnalyzer.canon_tag(str(raw_t))
			if ct != "":
				tset[ct] = true
		var el_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("element", "")))
		if el_s != "":
			tset[el_s] = true
		var dt_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("damage_type", rec.get("dtype", ""))))
		if dt_s != "":
			tset[dt_s] = true
		active_art_tags.append(BuildPreflightAnalyzer.expand_aliased_tags(tset, float(rec.get("cooldown", 0.0))))

	var raw_mods: Array = []
	if tr0 != null:
		for raw_nid in pending_nodes:
			var nid: int = int(raw_nid)
			var nd: Dictionary = tr0.node(nid)
			if nd.is_empty():
				continue
			var nname: String = str(nd.get("name", "Node %d" % nid))
			for raw_m in Array(nd.get("mods", [])):
				if raw_m is Dictionary:
					var m: Dictionary = raw_m as Dictionary
					raw_mods.append(
						{
							"source_kind": "node",
							"source_id": "tree:%d" % nid,
							"source_name": nname,
							"stat": str(m.get("stat", m.get("key", ""))),
							"value": float(m.get("value", 0.0)),
							"scope": Array(m.get("scope", [])).duplicate(),
						}
					)
	if gd != null and not pending_masteries.is_empty():
		for mk in pending_masteries:
			var mid_s: String = str(pending_masteries[mk])
			if mid_s == "":
				continue
			var mopt: Dictionary = DaoDoMastery.option(gd, mid_s)
			if mopt.is_empty():
				continue
			var mname: String = str(mopt.get("name", mid_s))
			for raw_m in Array(mopt.get("mods", [])):
				if raw_m is Dictionary:
					var m: Dictionary = raw_m as Dictionary
					raw_mods.append(
						{
							"source_kind": "mastery",
							"source_id": "mastery:%s" % mid_s,
							"source_name": mname,
							"stat": str(m.get("stat", m.get("key", ""))),
							"value": float(m.get("value", 0.0)),
							"scope": Array(m.get("scope", [])).duplicate(),
						}
					)
	if equip_item_id != "" and db != null:
		var it: Dictionary = db.peek_record("items", equip_item_id)
		if not it.is_empty():
			var iname: String = str(it.get("name", equip_item_id))
			var mods_arr: Array = Array(it.get("modifiers", []))
			var nid_s: String = str(it.get("named", ""))
			if mods_arr.is_empty() and nid_s != "" and gd != null:
				mods_arr = Array(gd.named_item(nid_s).get("modifiers", []))
			for raw_a in Array(it.get("affixes", [])) + mods_arr:
				if raw_a is Dictionary:
					var m: Dictionary = raw_a as Dictionary
					raw_mods.append(
						{
							"source_kind": "item",
							"source_id": equip_item_id,
							"source_name": iname,
							"stat": str(m.get("stat", m.get("key", ""))),
							"value": float(m.get("value", 0.0)),
							"scope": Array(m.get("scope", [])).duplicate(),
						}
					)

	if gd != null and not pending_way_nodes.is_empty():
		for wid_s in pending_way_nodes:
			var wid: String = str(wid_s)
			for raw_wnid in Array(pending_way_nodes[wid_s]):
				var wnid: int = int(raw_wnid)
				var wnd: Dictionary = DaoWay.node(gd, wid, wnid)
				if wnd.is_empty():
					continue
				var wnname: String = str(wnd.get("name", "%s:%d" % [wid, wnid]))
				for raw_m in Array(wnd.get("mods", [])):
					if raw_m is Dictionary:
						var m: Dictionary = raw_m as Dictionary
						raw_mods.append(
							{
								"source_kind": "way_node",
								"source_id": "way:%s:%d" % [wid, wnid],
								"source_name": wnname,
								"stat": str(m.get("stat", m.get("key", ""))),
								"value": float(m.get("value", 0.0)),
								"scope": Array(m.get("scope", [])).duplicate(),
							}
						)
	if gd != null and not pending_side_ranks.is_empty() and clone_c != null:
		for raw_tid in pending_side_ranks:
			var tid: String = str(raw_tid)
			var rmap_v: Variant = pending_side_ranks[raw_tid]
			if not (rmap_v is Dictionary):
				continue
			var rmap: Dictionary = rmap_v as Dictionary
			var tmpl_id: String = ""
			var tname: String = tid
			if tid.begins_with(SideTree.TREE_PREFIX_TECH):
				var tkey: String = tid.substr(SideTree.TREE_PREFIX_TECH.length())
				var tent: Variant = clone_c.techniques.get(tkey, null)
				if tent is Dictionary:
					var tdef: Dictionary = Dictionary((tent as Dictionary).get("def", {}))
					tname = str(tdef.get("name", tkey))
					tmpl_id = SideTree.resolve_tech_template_id(gd, tkey, tdef)
			elif tid.begins_with(SideTree.TREE_PREFIX_ITEM) and db != null:
				var iid_s: String = tid.substr(SideTree.TREE_PREFIX_ITEM.length())
				var irec: Dictionary = db.peek_record("items", iid_s)
				if not irec.is_empty():
					tname = str(irec.get("name", iid_s))
					tmpl_id = SideTree.resolve_item_template_id(gd, irec)
			var tmpl: Dictionary = SideTree.template(gd, tmpl_id)
			if tmpl.is_empty():
				continue
			for raw_sn in Array(tmpl.get("nodes", [])):
				if not (raw_sn is Dictionary):
					continue
				var snd: Dictionary = raw_sn as Dictionary
				var snid: String = str(snd.get("id", ""))
				if not rmap.has(snid):
					continue
				var rk_v: int = clampi(int(rmap[snid]), 0, maxi(1, int(snd.get("max_rank", 1))))
				if rk_v <= 0:
					continue
				var snname: String = "%s · %s" % [tname, str(snd.get("name", snid))]
				for raw_m in Array(snd.get("mods", [])):
					if raw_m is Dictionary:
						var m: Dictionary = raw_m as Dictionary
						raw_mods.append(
							{
								"source_kind": "side_tree",
								"source_id": "side:%s:%s" % [tid, snid],
								"source_name": snname,
								"stat": str(m.get("stat", m.get("key", ""))),
								"value": float(m.get("value", 0.0)) * float(rk_v),
								"scope": Array(m.get("scope", [])).duplicate(),
							}
						)

	var matched_mods: Array = []
	var active_mod_count: int = 0
	var inactive_mod_count: int = 0
	for rm in raw_mods:
		var md: Dictionary = rm as Dictionary
		var sc: Array = Array(md.get("scope", []))
		var hits: int = 0
		if sc.is_empty():
			hits = active_art_tags.size()
		else:
			for raw_set in active_art_tags:
				var tset: Dictionary = raw_set as Dictionary
				var ok_all: bool = true
				for raw_tok in sc:
					var ct: String = BuildPreflightAnalyzer.canon_tag(str(raw_tok))
					if ct == "" or not tset.has(ct):
						ok_all = false
						break
				if ok_all:
					hits += 1
		var is_inactive: bool = (not sc.is_empty()) and hits == 0
		if is_inactive:
			inactive_mod_count += 1
		else:
			active_mod_count += 1
		md["matched_art_count"] = hits
		md["inactive"] = is_inactive
		matched_mods.append(md)
	return {
		"matched_mods": matched_mods,
		"matched_mod_count": active_mod_count,
		"inactive_mod_count": inactive_mod_count,
	}


static func _build_delta_overlay_db(db: WorldDB, c: Character, extra_items: Dictionary) -> WorldDB:
	var ov := WorldDB.new()
	if db != null and c != null:
		for raw_it in db.items_of(c.id):
			if raw_it is Dictionary:
				ov.put("items", (raw_it as Dictionary).duplicate(true))
		for raw_eid in c.equipped:
			var eid: String = str(raw_eid)
			if eid != "" and not ov.has_record("items", eid):
				var er: Dictionary = db.peek_record("items", eid)
				if not er.is_empty():
					ov.put("items", er.duplicate(true))
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		if pb_id != "" and not ov.has_record("items", pb_id):
			var pbr: Dictionary = db.peek_record("items", pb_id)
			if not pbr.is_empty():
				ov.put("items", pbr.duplicate(true))
		var p_self: Dictionary = db.peek_record("people", c.id)
		if not p_self.is_empty():
			ov.put("people", p_self.duplicate(true))
		for raw_bid in c.beasts:
			var bid: String = str(raw_bid)
			var br: Dictionary = db.peek_record("people", bid)
			if not br.is_empty():
				ov.put("people", br.duplicate(true))
		for raw_cid in c.insect_colonies:
			var cid: String = str(raw_cid)
			var cr: Dictionary = db.peek_record("insect_colonies", cid)
			if not cr.is_empty():
				ov.put("insect_colonies", cr.duplicate(true))
		if c.sect_id != "":
			var sr: Dictionary = db.peek_record("sects", c.sect_id)
			if not sr.is_empty():
				ov.put("sects", sr.duplicate(true))
		for pid in [c.location_id, c.home_id]:
			if str(pid) != "" and not ov.has_record("places", str(pid)):
				var plr: Dictionary = db.peek_record("places", str(pid))
				if not plr.is_empty():
					ov.put("places", plr.duplicate(true))
		for raw_t in db.ties_of(c.id):
			if raw_t is Dictionary:
				var td: Dictionary = (raw_t as Dictionary).duplicate(true)
				ov.put(Ties.TABLE, td)
				for tid in [str(td.get("a", "")), str(td.get("b", ""))]:
					if tid != "" and not ov.has_record("people", tid):
						var pr: Dictionary = db.peek_record("people", tid)
						if not pr.is_empty():
							ov.put("people", pr.duplicate(true))
		var wclk: Dictionary = db.peek_record("world", "w_clock")
		if not wclk.is_empty():
			ov.put("world", wclk.duplicate(true))
	for k in extra_items:
		var rec_v: Variant = extra_items[k]
		if rec_v is Dictionary:
			var d: Dictionary = (rec_v as Dictionary).duplicate(true)
			d["id"] = str(k)
			ov.put("items", d)
	return ov


## Pure-peek pre-commit delta preview (`Opus GP-01`, `Council P1-7`, `WB-P2-02`, ADR-0006):
## safely clones `s.player` via `Character.from_dict(p.to_dict())`, applies hypothetical
## `{pending_nodes: Array, pending_masteries: Dictionary}` (Đạo Đồ plan), `{pending_way_nodes}`,
## `{pending_side_ranks}`, `{equip: item_id, slot, replace_item_id}` (item swap),
## `{named_id, tier}` (Refining Tab 2 Blueprint preview), and/or `{item_id, sub_mode}`
## (`tier_raise` / `temper_b` / `elevate` Refining Tab 3 upgrade preview) on a detached overlay DB,
## and computes before/after `CombatPower`, per-mod `matched_art_count` (reusing [BuildPreflightAnalyzer]),
## and Qi sustain & cap telemetry. ZERO mutation to `session`, `player`, `WorldDB`, or `rng`.
static func build_delta(s: GameSession, change: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"ok": false, "reason": "no_session"}
	var p: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var tr0: DaoDoTree = s.tree

	var before_sh: StatSheet = s.sheet()
	var before_prof: FighterProfile = FighterCompiler.compile(p, gd, db, before_sh)
	if before_prof != null and db != null:
		Diagrams.compile_read(gd, db, p, before_prof, before_sh)
	var before_cp: Dictionary = CombatPower.compute(p, gd, db, before_sh)
	var before_pf: Dictionary = BuildPreflightAnalyzer.analyze(p, gd, db, before_sh)
	var before_sus: Dictionary = combat_sustain_telemetry(s, p, before_sh, before_prof)

	var clone_c: Character = Character.from_dict(p.to_dict())
	clone_c.is_player = p.is_player
	var pending_nodes: Array = Array(change.get("pending_nodes", []))
	var pending_masteries: Dictionary = Dictionary(change.get("pending_masteries", {}))
	var pending_way_nodes: Dictionary = _normalize_pending_way_nodes(change.get("pending_way_nodes", {}))
	var pending_side_ranks: Dictionary = (
		Dictionary(change.get("pending_side_ranks", {}))
		if change.get("pending_side_ranks", null) is Dictionary
		else {}
	)
	var named_id: String = str(change.get("named_id", "")).strip_edges()
	var sub_mode: String = str(change.get("sub_mode", change.get("op", ""))).strip_edges().to_lower()
	if sub_mode in ["temper_a", "reroll", "reattune_art"]:
		return {
			"ok": false,
			"suppressed": true,
			"reason": "random_reroll",
			"change_kind": "refining_random_reroll",
		}
	var equip_id: String = str(change.get("equip", change.get("item_id", ""))).strip_edges()
	var replace_item_id: String = str(change.get("replace_item_id", "")).strip_edges()
	var slot_s: String = str(change.get("slot", "")).strip_edges()
	var has_nodes: bool = not pending_nodes.is_empty() or not pending_masteries.is_empty()
	var has_ways: bool = not pending_way_nodes.is_empty()
	var has_side: bool = not pending_side_ranks.is_empty()
	var has_named_bp: bool = false
	var has_refining_upgrade: bool = false
	var is_grade_elevation: bool = false
	var overlay_items: Dictionary = {}
	var eval_db: WorldDB = db

	# Tab 2 Blueprint preview: build a detached virtual named artifact at `tier` and simulate equipping it.
	if named_id != "":
		var items_f := ItemFactory.new(gd)
		var max_t: int = maxi(0, Array(gd.file("crafting_refining").get("difficulty", [0, 0, 0, 0, 0])).size() - 1)
		var bp_tier: int = clampi(int(change.get("tier", p.realm_index)), 0, max_t)
		var virt_named: Dictionary = items_f.named_artifact(named_id, bp_tier, null, s.year)
		if not virt_named.is_empty():
			var synth_id: String = "__bd_named:%s:%d" % [named_id, bp_tier]
			virt_named["id"] = synth_id
			virt_named["owner_id"] = clone_c.id
			overlay_items[synth_id] = virt_named
			equip_id = synth_id
			has_named_bp = true
	# Tab 3 Refining Upgrade preview (`tier_raise` / `temper_b` / `elevate`): simulate cloned tier+1 or grade+1 item.
	elif equip_id != "" and sub_mode in ["tier_raise", "temper_b", "elevate"] and db != null:
		var orig_it: Dictionary = db.peek_record("items", equip_id)
		if not orig_it.is_empty() and str(orig_it.get("kind", "")) == "artifact":
			var sim_it: Dictionary = orig_it.duplicate(true)
			var items_f := ItemFactory.new(gd)
			if sub_mode == "tier_raise":
				var max_t2: int = maxi(0, Array(gd.file("crafting_refining").get("difficulty", [0, 0, 0, 0, 0])).size() - 1)
				var next_t: int = mini(max_t2, int(sim_it.get("tier", 0)) + 1)
				if next_t > int(sim_it.get("tier", 0)):
					items_f.apply_tier_raise(sim_it, next_t)
					overlay_items[equip_id] = sim_it
					has_refining_upgrade = true
			else:
				var max_g: int = maxi(0, Array(gd.artifacts_file().get("grades", [])).size() - 1)
				var next_g: int = mini(max_g, int(sim_it.get("grade", 0)) + 1)
				if next_g > int(sim_it.get("grade", 0)):
					sim_it["grade"] = next_g
					sim_it["bound"] = true
					items_f.recompute_artifact_stats(sim_it)
					overlay_items[equip_id] = sim_it
					has_refining_upgrade = true
					is_grade_elevation = true

	if not overlay_items.is_empty():
		eval_db = _build_delta_overlay_db(db, clone_c, overlay_items)

	var has_equip: bool = equip_id != ""
	var displaced_id: String = ""

	if has_nodes and tr0 != null:
		var rp: float = float(gd.tree_config().road_purity)
		for raw_nid in pending_nodes:
			var nid: int = int(raw_nid)
			if clone_c.tree_nodes.has(nid):
				continue
			var nd: Dictionary = tr0.node(nid)
			if nd.is_empty():
				continue
			clone_c.tree_nodes.append(nid)
			if nd.has("grants") and clone_c.linh_can != null:
				for gid in Dictionary(nd.grants):
					clone_c.linh_can.add_road_purity(gd, str(gid), float(nd.grants[gid]) * rp)
			var cap: int = int(nd.get("cap", 0))
			if cap > 0:
				clone_c.grant_capability(cap)
		for mk in pending_masteries:
			clone_c.dao_do_masteries[str(mk)] = str(pending_masteries[mk])

	if has_ways:
		for wid_s in pending_way_nodes:
			var wid: String = str(wid_s)
			if not clone_c.ways_unlocked.has(wid):
				clone_c.ways_unlocked.append(wid)
			var open_arr: Array = Array(clone_c.way_nodes_open.get(wid, [])).duplicate()
			if open_arr.is_empty():
				open_arr.append(0)
			for raw_wnid in Array(pending_way_nodes[wid_s]):
				var wnid: int = int(raw_wnid)
				if wnid >= 0 and not open_arr.has(wnid):
					open_arr.append(wnid)
			clone_c.way_nodes_open[wid] = open_arr

	if has_side:
		for raw_tid in pending_side_ranks:
			var tid: String = str(raw_tid)
			var rmap_v: Variant = pending_side_ranks[raw_tid]
			if not (rmap_v is Dictionary):
				continue
			var merged_r: Dictionary = (
				Dictionary(clone_c.side_tree_ranks.get(tid, {})).duplicate(true)
				if clone_c.side_tree_ranks.has(tid)
				else {}
			)
			for snk in rmap_v as Dictionary:
				var snid: String = str(snk)
				if snid.begins_with("__"):
					continue
				var rk_v: int = maxi(0, int((rmap_v as Dictionary)[snk]))
				if rk_v > 0:
					merged_r[snid] = rk_v
				else:
					merged_r.erase(snid)
			if merged_r.is_empty():
				clone_c.side_tree_ranks.erase(tid)
			else:
				clone_c.side_tree_ranks[tid] = merged_r

	if has_equip and eval_db != null:
		var it_rec: Dictionary = eval_db.peek_record("items", equip_id)
		if not it_rec.is_empty():
			var eff_slot: String = slot_s
			if eff_slot == "" and str(it_rec.get("kind", "")) == "artifact":
				for bslot in EquipSlots.base_slot_names(gd):
					if EquipSlots.fits(gd, it_rec, str(bslot)):
						eff_slot = str(bslot)
						break
			if replace_item_id != "" and replace_item_id != equip_id and clone_c.equipped.has(replace_item_id):
				displaced_id = replace_item_id
				clone_c.equipped.erase(displaced_id)
				clone_c.equip_slots.erase(displaced_id)
			elif eff_slot != "" and eff_slot != EquipSlots.EXTRA:
				var placed: Dictionary = EquipSlots.assign(clone_c, gd, eval_db, before_sh)
				var slot_of: Dictionary = Dictionary(placed.get("slot_of", {}))
				var cap_sl: int = int(Dictionary(gd.artifacts_file().get("equip", {}).get("base_slots", {})).get(eff_slot, 1))
				var holders: Array = []
				for iid in slot_of:
					if str(slot_of[iid]) == eff_slot and str(iid) != equip_id:
						holders.append(str(iid))
				if holders.size() >= cap_sl and not holders.is_empty():
					displaced_id = str(holders[0])
					clone_c.equipped.erase(displaced_id)
					clone_c.equip_slots.erase(displaced_id)
			if not clone_c.equipped.has(equip_id):
				clone_c.equipped.append(equip_id)
			if eff_slot != "":
				clone_c.equip_slots[equip_id] = eff_slot

	var after_sh: StatSheet = StatSheet.build(clone_c, gd, eval_db, tr0)
	var after_prof: FighterProfile = FighterCompiler.compile(clone_c, gd, eval_db, after_sh)
	if after_prof != null and eval_db != null:
		Diagrams.compile_read(gd, eval_db, clone_c, after_prof, after_sh)
	var after_cp: Dictionary = CombatPower.compute(clone_c, gd, eval_db, after_sh)
	var after_pf: Dictionary = BuildPreflightAnalyzer.analyze(clone_c, gd, eval_db, after_sh)
	var after_sus: Dictionary = combat_sustain_telemetry(s, clone_c, after_sh, after_prof)
	var mod_info: Dictionary = _build_delta_mod_matches(
		gd, tr0, eval_db, pending_nodes, equip_id, after_pf, pending_masteries, pending_way_nodes, pending_side_ranks, clone_c
	)

	var active_change_kinds: int = (
		(1 if has_nodes else 0) + (1 if has_ways else 0) + (1 if has_side else 0) + (1 if has_equip else 0)
	)
	var equip_kind_label: String = (
		"blueprint_forge"
		if has_named_bp
		else ("refining_upgrade" if has_refining_upgrade else "equip_swap")
	)
	var change_kind: String = (
		"combined"
		if active_change_kinds > 1
		else (
			"dao_do_plan"
			if has_nodes
			else ("way_plan" if has_ways else ("side_tree_plan" if has_side else (equip_kind_label if has_equip else "none")))
		)
	)
	var b_pwr: float = float(before_cp.get("total", 0.0))
	var a_pwr: float = float(after_cp.get("total", 0.0))
	return (
		{
			"ok": true,
			"suppressed": false,
			"base_stat_projection_only": is_grade_elevation,
			"random_bonus_excluded": is_grade_elevation,
			"change_kind": change_kind,
			"before_power": b_pwr,
			"after_power": a_pwr,
			"delta_power": a_pwr - b_pwr,
			"delta_offense": float(after_cp.get("offense", 0.0)) - float(before_cp.get("offense", 0.0)),
			"delta_defense": float(after_cp.get("defense", 0.0)) - float(before_cp.get("defense", 0.0)),
			"displaced_item_id": displaced_id,
			"matched_mods": Array(mod_info.matched_mods),
			"matched_mod_count": int(mod_info.matched_mod_count),
			"inactive_mod_count": int(mod_info.inactive_mod_count),
			"before_sustain": before_sus,
			"after_sustain": after_sus,
			"sustain_delta":
			{
				"qi_regen_per_s": snappedf(float(after_sus.get("qi_regen_per_s", 0.0)) - float(before_sus.get("qi_regen_per_s", 0.0)), 0.01),
				"qi_burn_per_s": snappedf(float(after_sus.get("qi_burn_per_s", 0.0)) - float(before_sus.get("qi_burn_per_s", 0.0)), 0.01),
				"net_qi_per_s": snappedf(float(after_sus.get("net_qi_per_s", 0.0)) - float(before_sus.get("net_qi_per_s", 0.0)), 0.01),
				"est_oom_s_before": float(before_sus.get("est_oom_s", -1.0)),
				"est_oom_s_after": float(after_sus.get("est_oom_s", -1.0)),
				"hp_max_delta": snappedf(float(after_sus.get("hp_max", 0.0)) - float(before_sus.get("hp_max", 0.0)), 0.1),
				"qi_usable_delta": snappedf(float(after_sus.get("qi_usable", 0.0)) - float(before_sus.get("qi_usable", 0.0)), 0.1),
			},
			"before_preflight_errors": int(before_pf.get("error_count", 0)),
			"after_preflight_errors": int(after_pf.get("error_count", 0)),
			"before_preflight_warnings": int(before_pf.get("warning_count", 0)),
			"after_preflight_warnings": int(after_pf.get("warning_count", 0)),
		}
		. duplicate(true)
	)


static func _run_reference_benchmark_bucket(
	svc: CombatService,
	prof_a: FighterProfile,
	prof_b: FighterProfile,
	seed_prefix: String,
	samples: int
) -> Dictionary:
	if svc == null or prof_a == null or prof_b == null or samples <= 0:
		return {
			"ok": false,
			"samples": 0,
			"win_pct": 0.0,
			"draw_pct": 0.0,
			"score_pct": 0.0,
			"ci_half": 0.0,
			"median_s": 0.0,
			"oom_pct": 0.0,
			"wins": 0,
			"draws": 0,
			"losses": 0,
		}
	var wins: int = 0
	var draws: int = 0
	var losses: int = 0
	var oom_cnt: int = 0
	var secs: Array[float] = []
	for i in samples:
		var req := FightRequest.new()
		req.a = prof_a
		req.b = prof_b
		req.fight_seed = int(RngUtils.stable_hash("%s:%d" % [seed_prefix, i]))
		req.log_enabled = false
		var res: FightResult = svc.resolve(req)
		if res == null:
			continue
		secs.append(res.seconds)
		if res.a_end != null:
			var went_dry: bool = (
				res.a_end.dry_at_ms >= 0
				or (res.a_end.linh_luc_base > 0.0 and (res.a_end.linh_luc / res.a_end.linh_luc_base) < 0.05)
			)
			if went_dry:
				oom_cnt += 1
		if res.ending == FightResult.Ending.KNOCKOUT and res.winner == FightResult.Winner.A:
			wins += 1
		elif res.ending == FightResult.Ending.KNOCKOUT and res.winner == FightResult.Winner.B:
			losses += 1
		elif res.ending == FightResult.Ending.FLIGHT:
			if res.fled_side == "b":
				wins += 1
			elif res.fled_side == "a":
				losses += 1
			else:
				draws += 1
		else:
			draws += 1
	var n: int = secs.size()
	if n == 0:
		return {
			"ok": false,
			"samples": 0,
			"win_pct": 0.0,
			"draw_pct": 0.0,
			"score_pct": 0.0,
			"ci_half": 0.0,
			"median_s": 0.0,
			"oom_pct": 0.0,
			"wins": 0,
			"draws": 0,
			"losses": 0,
		}
	secs.sort()
	var mid: int = n / 2
	var med_s: float = secs[mid] if (n % 2 == 1) else ((secs[mid - 1] + secs[mid]) * 0.5)
	var win_p: float = float(wins) / float(n)
	var draw_p: float = float(draws) / float(n)
	var score_p: float = (float(wins) + 0.5 * float(draws)) / float(n)
	# 95% Wilson score interval half-width (never falsely reports 0.0 at 24/24 or 0/24).
	const Z := 1.96
	var z2: float = Z * Z
	var denom: float = 1.0 + z2 / float(n)
	var ci_half_p: float = (Z * sqrt((score_p * (1.0 - score_p) + z2 / (4.0 * float(n))) / float(n))) / denom
	return {
		"ok": true,
		"samples": n,
		"win_pct": snappedf(win_p * 100.0, 0.1),
		"draw_pct": snappedf(draw_p * 100.0, 0.1),
		"score_pct": snappedf(score_p * 100.0, 0.1),
		"ci_half": snappedf(ci_half_p * 100.0, 0.1),
		"median_s": snappedf(med_s, 0.1),
		"oom_pct": snappedf((float(oom_cnt) / float(n)) * 100.0, 0.1),
		"wins": wins,
		"draws": draws,
		"losses": losses,
	}


## On-demand pure-peek 24-fight realm benchmark against `typical` and `top_end` reference fighters
## from `combat_reference_fighters.json` (`Opus GP-01`, `Council P1-7`, `WB-P2-01`, `Opus P3-5`, ADR-0006):
## compiles with `exclude_consumables: true` (matching Power Rankings), runs 24 keyed fights per
## reference archetype on a deterministic keyed stream (zero session RNG mutation!), cached strictly
## in non-serialized [member GameSession._read_cache] by `(build_hash, season)`.
static func benchmark_vs_reference(s: GameSession, samples: int = 24) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"ok": false, "cached": false, "exclude_consumables": true, "typical": {}, "top_end": {}}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var realm: int = clampi(c.realm_index, 0, maxi(0, gd.realms().size() - 1))
	var season_i: int = s.season_index()
	var bench_prep := {"exclude_consumables": true}
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, s.db, sh, [], bench_prep)
	var preset_f: Dictionary = Diagrams.player_foreseen_preset(c)
	var art_guards: Dictionary = (
		Dictionary(c.interaction_flags.get("art_guards", {}))
		if c.interaction_flags is Dictionary and c.interaction_flags.get("art_guards", null) is Dictionary
		else {}
	)
	var plain_order: Array = (
		Array(c.interaction_flags.get("plain_order", []))
		if c.interaction_flags is Dictionary and c.interaction_flags.get("plain_order", null) is Array
		else []
	)
	var hash_input: String = "%d|%d|%d|%s|%s|%s|%s" % [
		realm,
		c.stage,
		c.skill_level("tran_phap"),
		JSON.stringify(bf, "", false, true),
		JSON.stringify(preset_f, "", false, true),
		JSON.stringify(art_guards, "", true),
		JSON.stringify(plain_order, "", true),
	]
	var build_hash: String = "%08x" % int(RngUtils.stable_hash(hash_input) & 0xFFFFFFFF)
	var eff_samples: int = maxi(1, samples)
	var cache_key: String = "%s|%d|%d" % [build_hash, season_i, eff_samples]
	var cached_v: Variant = s._read_cache.get("benchmark_vs_reference", null)
	if cached_v is Dictionary and str((cached_v as Dictionary).get("key", "")) == cache_key:
		var hit: Dictionary = Dictionary((cached_v as Dictionary).get("data", {})).duplicate(true)
		hit["cached"] = true
		return hit
	var prof_a: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh, [], [], bench_prep)
	if prof_a == null:
		return {
			"ok": false,
			"cached": false,
			"exclude_consumables": true,
			"reason": "compile_failed",
			"typical": {},
			"top_end": {},
		}
	if s.db != null:
		Diagrams.compile_read(gd, s.db, c, prof_a, sh)
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var svc := CombatService.new(k)
	var ref_typ: FighterProfile = FighterCompiler.from_data("typical", realm, gd)
	var ref_top: FighterProfile = FighterCompiler.from_data("top_end", realm, gd)
	var typ_res: Dictionary = _run_reference_benchmark_bucket(
		svc, prof_a, ref_typ, "bench:%s:typical:%d:%d:%s" % [c.id, realm, season_i, build_hash], eff_samples
	)
	var top_res: Dictionary = _run_reference_benchmark_bucket(
		svc, prof_a, ref_top, "bench:%s:top_end:%d:%d:%s" % [c.id, realm, season_i, build_hash], eff_samples
	)
	var out := {
		"ok": bool(typ_res.get("ok", false)) and bool(top_res.get("ok", false)),
		"realm_index": realm,
		"realm_label": gd.realm_label(c.realm_index, c.stage),
		"season": season_i,
		"samples": eff_samples,
		"exclude_consumables": true,
		"build_hash": build_hash,
		"typical": typ_res,
		"top_end": top_res,
		"cached": false,
	}
	s.cache_put("benchmark_vs_reference", {"key": cache_key, "data": out.duplicate(true)})
	return out.duplicate(true)


static func _projected_sect_stipend(s: GameSession, c: Character, is_member: bool) -> Dictionary:
	if not is_member or s == null or s.gd == null or c == null or c.sect_id == "":
		return {"yearly_stipend_lt": 0, "yearly_stipend_cp": 0, "base_stipend_lt": 0, "stipend_rank_mult": 0.0}
	var sect_cfg: Dictionary = Dictionary(s.gd.session().get("sect", {}))
	var realm_id: String = str(s.gd.realm(c.realm_index).get("id", ""))
	var base_stipend: int = int(Dictionary(sect_cfg.get("stipend_per_year_by_realm", {})).get(realm_id, 0))
	var canon_rank: String = SectMembers.canonical_ladder_rank(c.sect_rank)
	var rank_mult_map: Dictionary = Dictionary(sect_cfg.get("stipend_rank_mult", {}))
	var rank_mult: float = maxf(0.0, float(rank_mult_map.get(canon_rank, 1.0)))
	var yearly_lt: int = int(roundi(float(base_stipend) * rank_mult))
	var contrib_map: Dictionary = Dictionary(sect_cfg.get("stipend_contribution_per_year_by_rank", {}))
	var yearly_cp: int = maxi(0, int(contrib_map.get(canon_rank, 0)))
	return {
		"yearly_stipend_lt": yearly_lt,
		"yearly_stipend_cp": yearly_cp,
		"base_stipend_lt": base_stipend,
		"stipend_rank_mult": rank_mult,
	}


## Pure-peek Sect Scripture Pavilion & rotating Seasonal Treasury catalog (`Council P1-8`, `WB-P1-09`,
## `Codex #17`, ADR-0006): delegates to [method SectMembers.pavilion_manuals_for] and
## [method SectEconomy.treasury_stock_for], surfacing full per-slot eligibility (`rank_ok`,
## `already_purchased`, `hostile_or_expelled`, `at_sect_location`, `can_purchase`, `reason`) and
## projected yearly sect stipend (`yearly_stipend_lt`, `yearly_stipend_cp`).
static func sect_pavilion_and_treasury(s: GameSession, sect_id: String = "") -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {"ok": false, "pavilion_manuals": [], "treasury_stock": []}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var loc_rec: Dictionary = db.peek_record("places", c.location_id) if (c != null and c.location_id != "") else {}
	var here_sect: String = str(loc_rec.get("sect_id", ""))
	var sid: String = sect_id if sect_id != "" else ((c.sect_id if c.sect_id != "" else here_sect) if c != null else "")
	var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
	if srec.is_empty():
		return {"ok": false, "sect_id": sid, "pavilion_manuals": [], "treasury_stock": []}
	var s_idx: int = s.season_index()
	var is_member: bool = c != null and c.sect_id == sid
	var mrec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [sid, c.id]) if c != null else {}
	var have_st: float = float(mrec.get("standing", 0.0))
	var have_cp: int = int(mrec.get("contribution", 0))
	var sm_cfg: Dictionary = (
		s.sect_members.config()
		if s.sect_members != null
		else (Dictionary(gd.file("sects_members")) if gd.registry.has_file("sects_members") else {})
	)
	var hostile_thr: float = float(sm_cfg.get("hostile_threshold", -30.0))
	var hostile_or_expelled: bool = (
		c != null and (bool(mrec.get("expelled_from_sect", false)) or have_st <= hostile_thr)
	)
	var at_sect_location: bool = (
		c != null
		and c.location_id != ""
		and (
			here_sect == sid
			or str(loc_rec.get("holder", "")) == sid
			or c.location_id == str(srec.get("hq_place_id", ""))
		)
	)
	var canon_rank: String = SectMembers.canonical_ladder_rank(c.sect_rank) if is_member else ""
	var bought_slots: Array = (
		Array(mrec.get("treasury_bought_slots", []))
		if (is_member and int(mrec.get("treasury_bought_season", -1)) == s_idx)
		else []
	)
	var manuals: Array = SectMembers.pavilion_manuals_for(c, srec, gd, db) if c != null else []
	var stock_raw: Array = SectEconomy.treasury_stock_for(srec, s_idx, gd, db)
	var c_stones: int = c.linh_thach if c != null else 0
	var treasury_out: Array = []
	for idx in stock_raw.size():
		var raw_e: Variant = stock_raw[idx]
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = (raw_e as Dictionary).duplicate(true)
		var slot_id: String = str(entry.get("slot_id", "%s:%d:%d" % [sid, s_idx, idx]))
		var min_rank: String = str(entry.get("min_rank", "ngoai_mon"))
		var rank_ok: bool = is_member and Diagrams.rank_reaches(canon_rank, min_rank)
		var already_purchased: bool = is_member and bought_slots.has(slot_id)
		var cp_cost: int = maxi(0, int(entry.get("contrib_cost", entry.get("contribution_cost", 0))))
		var st_cost: int = maxi(0, int(entry.get("stone_cost", entry.get("lt_cost", 0))))
		var affordable: bool = is_member and have_cp >= cp_cost and c_stones >= st_cost
		var reason: String = ""
		if not is_member:
			reason = "not_in_sect"
		elif not at_sect_location:
			reason = "not_at_sect_location"
		elif hostile_or_expelled:
			reason = "hostile_or_expelled"
		elif not rank_ok:
			reason = "rank_too_low"
		elif already_purchased:
			reason = "already_purchased"
		elif have_cp < cp_cost:
			reason = "insufficient_contribution"
		elif c_stones < st_cost:
			reason = "insufficient_stones"
		entry["slot_idx"] = idx
		entry["slot_id"] = slot_id
		entry["rank_ok"] = rank_ok
		entry["already_purchased"] = already_purchased
		entry["hostile_or_expelled"] = hostile_or_expelled
		entry["at_sect_location"] = at_sect_location
		entry["affordable"] = affordable
		entry["can_purchase"] = reason == ""
		entry["reason"] = reason
		treasury_out.append(entry)
	var stip: Dictionary = (
		_projected_sect_stipend(s, c, is_member)
		if c != null
		else {"yearly_stipend_lt": 0, "yearly_stipend_cp": 0, "stipend_rank_mult": 1.0}
	)
	return (
		{
			"ok": true,
			"sect_id": sid,
			"sect_name": str(srec.get("name", sid)),
			"season": s_idx,
			"is_member": is_member,
			"at_sect_location": at_sect_location,
			"hostile_or_expelled": hostile_or_expelled,
			"rank": c.sect_rank if is_member else "",
			"standing": have_st,
			"contribution": have_cp,
			"player_stones": c_stones,
			"yearly_stipend_lt": int(stip.yearly_stipend_lt),
			"yearly_stipend_cp": int(stip.yearly_stipend_cp),
			"stipend_rank_mult": float(stip.stipend_rank_mult),
			"pavilion_manuals": manuals,
			"treasury_stock": treasury_out,
		}
		. duplicate(true)
	)


## Pure-peek Sect Politics Detail (`Council P1-8`, `WB-P1-09`, `Codex #17`, ADR-0006): dials, vassals,
## war weariness, `compact_breach`, Top 5 [method SectWorks.candidates], `pending_head_succession`,
## filtered Thiên Xu petition targets (excluding active war/truce), and independent per-mode
## availability/cost/reason for `lever_vassal_decree` (`press` free at `0 LT / 0 CP`, `soothe` priced).
static func sect_politics_detail(s: GameSession, sect_id: String = "") -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {"ok": false}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var here_sect: String = str(db.peek_record("places", c.location_id).get("sect_id", "")) if c != null else ""
	var sid: String = sect_id if sect_id != "" else ((c.sect_id if c.sect_id != "" else here_sect) if c != null else "")
	var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
	if srec.is_empty():
		return {"ok": false, "sect_id": sid}

	var dials_raw: Variant = srec.get("dials", null)
	var dials: Dictionary = (
		(dials_raw as Dictionary).duplicate(true)
		if (dials_raw is Dictionary and not (dials_raw as Dictionary).is_empty())
		else SectMembers.starting_dials_for_sect(gd, srec)
	)
	var pol_cfg: Dictionary = (
		Dictionary(gd.file("sects_members").get("politics", {}))
		if gd.registry.has_file("sects_members")
		else {}
	)
	var loyal_line: float = float(pol_cfg.get("loyal_line", 60.0))
	var break_line: float = float(pol_cfg.get("break_line", 30.0))
	var intervene_thr: float = float(Dictionary(pol_cfg.get("compact_keeper", {})).get("compact_intervene_breach", 2.0))
	var pd_cfg: Dictionary = Dictionary(pol_cfg.get("player_diplomacy", {}))
	var levers_cfg: Dictionary = Dictionary(pd_cfg.get("levers", {}))
	var min_pet_breach: float = float(Dictionary(levers_cfg.get("petition_thien_xu", {})).get("min_target_breach", 1.5))

	var vassals_out: Array = []
	for raw_v in SectEconomy.vassals(db, srec):
		if not (raw_v is Dictionary):
			continue
		var v: Dictionary = raw_v as Dictionary
		var loy: float = float(v.get("loyalty", 50.0))
		var lstate: String = "loyal" if loy >= loyal_line else ("restless" if loy >= break_line else "defiant")
		var vreg: Dictionary = db.peek_record("regions", str(v.get("region_id", "")))
		vassals_out.append(
			{
				"id": str(v.get("id", "")),
				"key": str(v.get("key", "")),
				"name": str(v.get("name", "")),
				"loyalty": snappedf(loy, 0.1),
				"loyalty_state": lstate,
				"treasury": int(v.get("treasury", 0)),
				"members": Array(v.get("members", [])).size(),
				"region_name": str(vreg.get("name", "")),
			}
		)
	vassals_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name) < str(b.name))

	var lord_id: String = str(srec.get("lord_id", ""))
	var lord_rec: Dictionary = db.peek_record("sects", lord_id) if lord_id != "" else {}
	var lord_info: Dictionary = (
		{"id": lord_id, "name": str(lord_rec.get("name", lord_id)), "loyalty": float(srec.get("loyalty", 50.0))}
		if not lord_rec.is_empty()
		else {}
	)

	var raw_cands: Array = SectWorks.candidates(gd, db, srec)
	var top_works: Array = []
	for i in mini(5, raw_cands.size()):
		if raw_cands[i] is Dictionary:
			var cand: Dictionary = (raw_cands[i] as Dictionary).duplicate(true)
			var pvid: String = str(cand.get("province", ""))
			if pvid != "":
				var pv: Dictionary = db.peek_record(Provinces.TABLE, pvid)
				cand["province_name"] = str(pv.get("name", pvid))
			top_works.append(cand)

	var pend_succ_v: Variant = srec.get("pending_head_succession", null)
	var pend_succ: Dictionary = (
		(pend_succ_v as Dictionary).duplicate(true) if pend_succ_v is Dictionary else {}
	)

	var is_member: bool = c != null and c.sect_id == sid
	var canon_rank: String = SectMembers.canonical_ladder_rank(c.sect_rank) if is_member else ""
	var is_elder: bool = is_member and (canon_rank == "truong_lao" or canon_rank == "tong_chu")
	var mrec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [sid, c.id]) if c != null else {}
	var have_st: float = float(mrec.get("standing", 0.0))
	var have_cp: int = int(mrec.get("contribution", 0))
	var hostile_thr: float = float(Dictionary(gd.file("sects_members")).get("hostile_threshold", -30.0)) if gd.registry.has_file("sects_members") else -30.0
	var is_hostile: bool = c != null and (bool(mrec.get("expelled_from_sect", false)) or have_st <= hostile_thr)
	var now_abs: int = s.season_index()
	var cd_map: Dictionary = Dictionary(srec.get("player_diplo_cd", {}))

	# Locate active Compact Keeper (Thiên Xu Tông) first so war/truce relations are filtered cleanly.
	var keeper_rec: Dictionary = {}
	var all_sects: Array = db.all("sects")
	for raw_os in all_sects:
		if not (raw_os is Dictionary):
			continue
		var os: Dictionary = raw_os as Dictionary
		if str(os.get("status", "active")) != "active":
			continue
		if str(os.get("key", "")) == "thien_xu" or bool(os.get("compact_keeper", false)):
			keeper_rec = os
			break
	var keeper_active: bool = not keeper_rec.is_empty()
	var kid: String = str(keeper_rec.get("id", ""))
	var k_rel_map: Dictionary = Dictionary(keeper_rec.get("relation", {})) if keeper_active else {}
	var k_wars: Array = Array(keeper_rec.get("wars", [])) if keeper_active else []
	var k_truce_map: Dictionary = Dictionary(keeper_rec.get("truce", {})) if keeper_active else {}

	# Eligible petition targets: active non-self Great Sects (not Compact Keeper) with compact_breach >= min_pet_breach
	# and NOT already at "war" or under "truce" with Thiên Xu Tông (matching SectPolitics.lever_petition_thien_xu).
	var petition_targets: Array = []
	for raw_os in all_sects:
		if not (raw_os is Dictionary):
			continue
		var os: Dictionary = raw_os as Dictionary
		if str(os.get("status", "active")) != "active":
			continue
		if str(os.get("key", "")) == "thien_xu" or bool(os.get("compact_keeper", false)):
			continue
		var oid: String = str(os.get("id", ""))
		if oid == sid or str(os.get("kind", "")) != "great":
			continue
		if keeper_active:
			var k_rel: String = str(k_rel_map.get(oid, "peace"))
			var t_rel: String = str(Dictionary(os.get("relation", {})).get(kid, "peace"))
			var t_wars: Array = Array(os.get("wars", []))
			if k_rel == "war" or t_rel == "war" or k_wars.has(oid) or t_wars.has(kid):
				continue
			if (
				k_rel == "truce"
				or t_rel == "truce"
				or int(k_truce_map.get(oid, 0)) > 0
				or int(Dictionary(os.get("truce", {})).get(kid, 0)) > 0
			):
				continue
		var obr: float = float(os.get("compact_breach", 0.0))
		if obr + 1e-9 >= min_pet_breach:
			petition_targets.append(
				{
					"id": oid,
					"key": str(os.get("key", "")),
					"name": str(os.get("name", oid)),
					"compact_breach": snappedf(obr, 0.01),
				}
			)

	var c_stones: int = c.linh_thach if c != null else 0
	var build_lever := func(lid: String, extra_ok: bool, extra_reason: String, extra_fields: Dictionary) -> Dictionary:
		var costs: Dictionary = SectPolitics.diplomacy_costs(gd, lid, c) if c != null else {}
		var cp_c: int = int(costs.get("contrib_cost", 0))
		var st_c: int = int(costs.get("stone_cost", 0))
		var cd_left: int = maxi(0, int(cd_map.get(lid, -999999)) - now_abs)
		var cp_aff: Dictionary = (
			SectPolitics.can_afford_with_copay(db, sid, c, st_c, gd, now_abs)
			if c != null
			else {"ok": false, "player_share": st_c, "treasury_share": 0, "eligible": false}
		)
		var can_aff: bool = c != null and have_cp >= cp_c and c_stones >= st_c
		var can_aff_cp: bool = c != null and have_cp >= cp_c and bool(cp_aff.get("ok", false))
		var avail: bool = false
		var reason: String = ""
		var avail_cp: bool = false
		var reason_cp: String = ""
		if not is_member:
			reason = "not_in_sect"
			reason_cp = "not_in_sect"
		elif not is_elder:
			reason = "rank_required"
			reason_cp = "rank_required"
		elif is_hostile:
			reason = "hostile_standing"
			reason_cp = "hostile_standing"
		elif cd_left > 0:
			reason = "cooldown"
			reason_cp = "cooldown"
		elif not extra_ok:
			reason = extra_reason
			reason_cp = extra_reason
		else:
			if not can_aff:
				reason = "insufficient_contribution" if have_cp < cp_c else "insufficient_stones"
			else:
				avail = true
			if not can_aff_cp:
				reason_cp = "insufficient_contribution" if have_cp < cp_c else "insufficient_stones"
			else:
				avail_cp = true
		var out_l := {
			"id": lid,
			"available": avail,
			"ok_with_copay": avail_cp,
			"available_with_copay": avail_cp,
			"rank_ok": is_elder,
			"cooldown_left": cd_left,
			"contrib_cost": cp_c,
			"stone_cost": st_c,
			"can_afford": can_aff,
			"can_afford_with_copay": can_aff_cp,
			"player_share_with_copay": int(cp_aff.get("player_share", st_c)),
			"treasury_share_with_copay": int(cp_aff.get("treasury_share", 0)),
			"copay_eligible": bool(cp_aff.get("eligible", false)),
			"reason": reason,
			"reason_with_copay": reason_cp,
		}
		out_l.merge(extra_fields, true)
		return out_l

	# Independent per-mode evaluation for LEVER_VASSAL_DECREE: "press" is free (0 LT / 0 CP), "soothe" is priced.
	var vd_costs: Dictionary = SectPolitics.diplomacy_costs(gd, SectPolitics.LEVER_VASSAL_DECREE, c) if c != null else {}
	var vd_soothe_cp: int = int(vd_costs.get("contrib_cost", 0))
	var vd_soothe_st: int = int(vd_costs.get("stone_cost", 0))
	var vd_cd_left: int = maxi(0, int(cd_map.get(SectPolitics.LEVER_VASSAL_DECREE, -999999)) - now_abs)
	var vd_common_reason: String = ""
	if not is_member:
		vd_common_reason = "not_in_sect"
	elif not is_elder:
		vd_common_reason = "rank_required"
	elif is_hostile:
		vd_common_reason = "hostile_standing"
	elif vd_cd_left > 0:
		vd_common_reason = "cooldown"
	elif vassals_out.is_empty():
		vd_common_reason = "no_vassals"
	var vd_copay: Dictionary = (
		SectPolitics.can_afford_with_copay(db, sid, c, vd_soothe_st, gd, now_abs)
		if c != null
		else {"ok": false, "player_share": vd_soothe_st, "treasury_share": 0, "eligible": false}
	)
	var soothe_can_aff: bool = c != null and have_cp >= vd_soothe_cp and c_stones >= vd_soothe_st
	var soothe_can_aff_cp: bool = c != null and have_cp >= vd_soothe_cp and bool(vd_copay.get("ok", false))
	var soothe_reason: String = vd_common_reason
	if soothe_reason == "" and not soothe_can_aff:
		soothe_reason = "insufficient_contribution" if have_cp < vd_soothe_cp else "insufficient_stones"
	var soothe_avail: bool = soothe_reason == ""
	var soothe_reason_cp: String = vd_common_reason
	if soothe_reason_cp == "" and not soothe_can_aff_cp:
		soothe_reason_cp = "insufficient_contribution" if have_cp < vd_soothe_cp else "insufficient_stones"
	var soothe_avail_cp: bool = soothe_reason_cp == ""
	var press_reason: String = vd_common_reason
	var press_avail: bool = press_reason == ""
	var vd_mode_details := {
		"soothe":
		{
			"mode": "soothe",
			"available": soothe_avail,
			"ok_with_copay": soothe_avail_cp,
			"available_with_copay": soothe_avail_cp,
			"can_afford": soothe_can_aff,
			"can_afford_with_copay": soothe_can_aff_cp,
			"contrib_cost": vd_soothe_cp,
			"stone_cost": vd_soothe_st,
			"player_share_with_copay": int(vd_copay.get("player_share", vd_soothe_st)),
			"treasury_share_with_copay": int(vd_copay.get("treasury_share", 0)),
			"copay_eligible": bool(vd_copay.get("eligible", false)),
			"reason": soothe_reason,
			"reason_with_copay": soothe_reason_cp,
		},
		"press":
		{
			"mode": "press",
			"available": press_avail,
			"ok_with_copay": press_avail,
			"available_with_copay": press_avail,
			"can_afford": true,
			"can_afford_with_copay": true,
			"contrib_cost": 0,
			"stone_cost": 0,
			"player_share_with_copay": 0,
			"treasury_share_with_copay": 0,
			"copay_eligible": false,
			"reason": press_reason,
			"reason_with_copay": press_reason,
		},
	}
	var vd_any_avail: bool = press_avail or soothe_avail
	var vd_any_avail_cp: bool = press_avail or soothe_avail_cp
	var vd_lever := {
		"id": SectPolitics.LEVER_VASSAL_DECREE,
		"available": vd_any_avail,
		"ok_with_copay": vd_any_avail_cp,
		"available_with_copay": vd_any_avail_cp,
		"rank_ok": is_elder,
		"cooldown_left": vd_cd_left,
		"contrib_cost": vd_soothe_cp,
		"stone_cost": vd_soothe_st,
		"can_afford": soothe_can_aff,
		"can_afford_with_copay": soothe_can_aff_cp,
		"player_share_with_copay": int(vd_copay.get("player_share", vd_soothe_st)),
		"treasury_share_with_copay": int(vd_copay.get("treasury_share", 0)),
		"copay_eligible": bool(vd_copay.get("eligible", false)),
		"reason": "" if vd_any_avail else vd_common_reason,
		"reason_with_copay": "" if vd_any_avail_cp else vd_common_reason,
		"vassal_count": vassals_out.size(),
		"modes": ["soothe", "press"],
		"mode_details": vd_mode_details,
	}

	var levers: Dictionary = {
		SectPolitics.LEVER_VASSAL_DECREE: vd_lever,
		SectPolitics.LEVER_NUDGE_DIAL: build_lever.call(
			SectPolitics.LEVER_NUDGE_DIAL,
			true,
			"",
			{"allowed_dials": ["tax", "expansion", "openness", "war_readiness", "recruitment"]},
		),
		SectPolitics.LEVER_PETITION_THIEN_XU: build_lever.call(
			SectPolitics.LEVER_PETITION_THIEN_XU,
			keeper_active and not petition_targets.is_empty(),
			"no_compact_keeper" if not keeper_active else "no_eligible_target",
			{"min_target_breach": min_pet_breach, "eligible_targets": petition_targets},
		),
	}

	# Pure Rule 28 Head Succession eligibility (challenge incumbent/contender vs uncontested vacancy claim)
	var head_chal_chk: Dictionary = (
		SectMembers.can_challenge_for_head(c, srec, gd, db, now_abs, {"allow_challenge_incumbent": true})
		if c != null
		else {"ok": false, "reasons": ["not_in_sect"]}
	)
	var can_challenge_head: bool = bool(head_chal_chk.get("ok", false))
	var head_challenge_reasons: Array = Array(head_chal_chk.get("reasons", [])).duplicate()

	var head_claim_chk: Dictionary = (
		SectMembers.can_challenge_for_head(c, srec, gd, db, now_abs, {})
		if c != null
		else {"ok": false, "reasons": ["not_in_sect"]}
	)
	var head_claim_reasons: Array = Array(head_claim_chk.get("reasons", [])).duplicate()
	var lid_s: String = str(srec.get("leader_id", "")).strip_edges()
	var c_id_s: String = c.id if c != null else ""
	var living_leader_id: String = ""
	if lid_s != "" and lid_s != c_id_s:
		var lrec: Dictionary = db.peek_record("people", lid_s)
		if not lrec.is_empty() and bool(lrec.get("alive", false)):
			living_leader_id = lid_s
	var pend_cid: String = str(pend_succ.get("contender_id", "")).strip_edges()
	var living_contender_id: String = ""
	if pend_cid != "" and pend_cid != c_id_s:
		var crec: Dictionary = db.peek_record("people", pend_cid)
		if not crec.is_empty() and bool(crec.get("alive", false)):
			living_contender_id = pend_cid
	var seat_contested: bool = living_leader_id != "" or living_contender_id != ""
	if seat_contested:
		var contested_msg: String = "the Sect Head seat is contested by a living contender"
		if not head_claim_reasons.has(contested_msg):
			head_claim_reasons.push_front(contested_msg)
	var can_claim_head: bool = (not seat_contested) and bool(head_claim_chk.get("ok", false))
	if not pend_succ.is_empty():
		pend_succ["can_claim"] = can_claim_head
		pend_succ["can_claim_head"] = can_claim_head
		pend_succ["head_claim_reasons"] = head_claim_reasons.duplicate()
		pend_succ["can_challenge"] = can_challenge_head
		pend_succ["can_challenge_head"] = can_challenge_head
		pend_succ["head_challenge_reasons"] = head_challenge_reasons.duplicate()
		pend_succ["reasons"] = head_challenge_reasons.duplicate() if seat_contested else head_claim_reasons.duplicate()

	return (
		{
			"ok": true,
			"sect_id": sid,
			"sect_key": str(srec.get("key", "")),
			"sect_name": str(srec.get("name", sid)),
			"kind": str(srec.get("kind", "")),
			"is_member": is_member,
			"is_elder_or_head": is_elder,
			"dials": dials,
			"vassals": vassals_out,
			"lord": lord_info,
			"weariness": snappedf(float(srec.get("weariness", 0.0)), 0.01),
			"compact_breach": snappedf(float(srec.get("compact_breach", 0.0)), 0.01),
			"compact_intervene_threshold": intervene_thr,
			"is_compact_keeper": str(srec.get("key", "")) == "thien_xu" or bool(srec.get("compact_keeper", false)),
			"works_candidates": top_works,
			"pending_head_succession": pend_succ,
			"has_pending_head_succession": not pend_succ.is_empty(),
			"can_claim_head": can_claim_head,
			"head_claim_reasons": head_claim_reasons,
			"can_challenge_head": can_challenge_head,
			"head_challenge_reasons": head_challenge_reasons,
			"levers": levers,
		}
		. duplicate(true)
	)


## Pure-peek list of currently active Evergreen World Cycles (`Council P0-7`, `Council P1-8`, ADR-0006):
## delegates to [method EvergreenWorldCycles.get_active_cycles] and enriches with `seasons_left`,
## `region_name`, `place_name`, and `travel_seasons`. Zero mutation to WorldDB, Character, or RNG.
static func active_evergreen_cycles(s: GameSession, cycle_filter: String = "") -> Array:
	if s == null or s.db == null:
		return []
	var now_s: int = s.season_index()
	var raw: Array = EvergreenWorldCycles.get_active_cycles(s.db, now_s, cycle_filter)
	var out: Array = []
	for raw_e in raw:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = (raw_e as Dictionary).duplicate(true)
		var exp_s: int = int(entry.get("expires_season", -1))
		entry["seasons_left"] = maxi(0, exp_s - now_s) if exp_s >= 0 else -1
		var rid: String = str(entry.get("region_id", ""))
		if rid != "":
			entry["region_name"] = str(s.db.peek_record("regions", rid).get("name", rid))
		var pid: String = str(entry.get("place_id", ""))
		if pid != "":
			entry["place_name"] = str(s.db.peek_record("places", pid).get("name", pid))
			entry["travel_seasons"] = (
				0.0
				if (s.player != null and pid == s.player.location_id)
				else (route_seasons(s, pid) if s.player != null else -1.0)
			)
		else:
			entry["travel_seasons"] = -1.0
		out.append(entry)
	return out


## Pure-peek wrapper delegating to [method SessionSuccession.preview_heir_estate] (`Council WB-P2-07`, ADR-0006):
## previews Continue-mode heir estate transfer (Formula D) with optional [param priority_item_ids]
## and [param opts] (`inherit_abode_escrow`, `reattune_abode_escrow`). Zero mutations.
static func preview_heir_estate(
	s: GameSession, heir_id: String, priority_item_ids: Array = [], opts: Dictionary = {}
) -> Dictionary:
	if s == null or s.db == null or heir_id == "":
		return {"ok": false, "reason": "invalid_args"}
	return _SessionSuccession.preview_heir_estate(s, heir_id, priority_item_ids, opts).duplicate(true)


## Pure-peek pre-flight duration, conflict, and upkeep guard for Wave C modal `⏳ N Seasons` badges
## (`Council WB-P2-07`, `WC-P1-04`, `WC-P2-03`, `Codex #15/#18/#19`, ADR-0006): returns
## `{ok, action_id, seasons, has_errors, warnings, threatened_quests, watched_auctions, upkeep_shortfall,
## projected_upkeep_lt, shortfall_lt, upkeep_breakdown}`. Every warning carries structured
## `{code, severity ("error"|"warning"), text_key, params, text}` deduplicated by `code`. Zero mutations.
static func modal_action_preflight(s: GameSession, action_id: String, opts: Dictionary = {}) -> Dictionary:
	var aid: String = action_id.strip_edges()
	var aid_l: String = aid.to_lower()
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"action_id": aid,
			"seasons": 0,
			"has_errors": false,
			"warnings": [],
			"threatened_quests": [],
			"watched_auctions": [],
			"upkeep_shortfall": false,
			"projected_upkeep_lt": 0,
			"shortfall_lt": 0,
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var now_s: int = s.season_index()
	var warnings: Array = []
	var warn_idx_by_code: Dictionary = {}
	var add_warning := func(
		code: String,
		severity: String,
		text_key: String,
		params: Dictionary,
		fallback_text: String,
		extra: Dictionary = {}
	) -> void:
		var eff_sev: String = "error" if severity.strip_edges().to_lower() == "error" else "warning"
		var entry: Dictionary = {
			"code": code,
			"severity": eff_sev,
			"text_key": text_key,
			"params": params.duplicate(true),
			"text": fallback_text,
		}
		for ek in extra:
			entry[ek] = extra[ek]
		if warn_idx_by_code.has(code):
			var prev_i: int = int(warn_idx_by_code[code])
			var prev: Dictionary = warnings[prev_i] as Dictionary
			if eff_sev == "error" and str(prev.get("severity", "warning")) != "error":
				warnings[prev_i] = entry
			return
		warn_idx_by_code[code] = warnings.size()
		warnings.append(entry)

	var seasons_n: int = 1
	if opts.has("seasons") and int(opts.get("seasons", -1)) >= 0:
		seasons_n = int(opts.get("seasons", 0))
	else:
		match aid_l:
			"quest_deliver", "market_buy", "market_sell", "equip", "unequip", "watch_auction", "retire_peacefully", "buy_sect_treasury_item", "learn_sect_cong_phap":
				seasons_n = 0
			"closed_door", "closeddoor":
				var max_y: int = maxi(1, int(gd.session().closed_door.max_years))
				var req_y: int = clampi(
					int(opts.get("years", gd.file("session_advisor").get("menu", {}).get("closed_door_years", 5))),
					1,
					max_y
				)
				seasons_n = clampi(req_y * spy, 1, max_y * spy)
			"retreat_until_ripe", "retreatuntilripe":
				var r_id: String = str(opts.get("recipe_id", ""))
				var rpv: Dictionary = retreat_until_ripe_preview(s, r_id)
				if bool(rpv.get("ok", false)):
					var proj_s: int = int(rpv.get("projected_seasons_total", rpv.get("seasons", 1)))
					var cap_s: int = int(
						rpv.get("cap_seasons", maxi(1, int(gd.session().closed_door.max_years)) * spy)
					)
					seasons_n = maxi(1, mini(proj_s, cap_s))
				else:
					seasons_n = 0
					var r_code: String = str(rpv.get("code", "retreat_unavailable"))
					if r_code == "":
						r_code = "retreat_unavailable"
					var r_lines: Array = Array(rpv.get("lines", []))
					var r_msg: String = str(r_lines[0]) if not r_lines.is_empty() else "Cannot retreat until ripe."
					add_warning.call(
						r_code,
						"error",
						"ui.preflight.warn." + r_code,
						{"recipe_id": r_id},
						r_msg
					)
			"travel":
				var dest_id: String = str(opts.get("dest_id", opts.get("place_id", "")))
				var how: String = str(opts.get("how", "ground"))
				if dest_id != "" and dest_id != c.location_id:
					var t_toggles: Dictionary = s._travel_talisman_toggles if s._travel_talisman_toggles is Dictionary else {}
					var want_sd: bool = bool(opts.get("use_suc_dia", t_toggles.get("use_suc_dia", false)))
					var want_at: bool = bool(opts.get("use_an_than", t_toggles.get("use_an_than", false)))
					var use_sd: bool = (
						want_sd
						and how != "teleport"
						and (opts.has("use_suc_dia") or Talismans.owned_talisman_qty(db, c.id, "suc_dia") > 0)
					)
					var use_at: bool = (
						want_at
						and how != "teleport"
						and (opts.has("use_an_than") or Talismans.owned_talisman_qty(db, c.id, "an_than") > 0)
					)
					var tr_opts: Dictionary = {
						"safe_roads": bool(opts.get("safe_roads", false)),
						"use_suc_dia": use_sd,
						"use_an_than": use_at,
						"current_abs_season": now_s,
					}
					var est_tr: Dictionary = Travel.estimate_journey_risk(
						db, c, c.location_id, dest_id, how, tr_opts, gd, sh, s.knowledge, s.season_time_used
					)
					if bool(est_tr.get("ok", false)):
						seasons_n = maxi(1, int(est_tr.get("arrival_seasons", 1)))
					else:
						seasons_n = 0
						add_warning.call(
							"travel_unreachable",
							"error",
							"ui.preflight.warn.travel_unreachable",
							{"dest_id": dest_id},
							"Destination is currently unreachable."
						)
				else:
					seasons_n = 0
			_:
				if opts.has("years") and int(opts.get("years", 0)) > 0:
					seasons_n = int(opts.get("years", 1)) * spy
				else:
					seasons_n = 1

	var threatened_quests: Array = []
	if seasons_n > 0 and s.quests != null:
		var plan_fn: Callable = _quest_travel_plan_fn(s)
		for raw_q in s.quests.active_quests(c.id):
			if not (raw_q is Dictionary) or not (raw_q as Dictionary).has("deadline_season"):
				continue
			var qd: Dictionary = raw_q as Dictionary
			var dl_s: int = int(qd.get("deadline_season", now_s))
			var s_left: int = dl_s - now_s
			var est_q: Dictionary = _QuestRules.estimate_remaining_seasons(db, c, qd, plan_fn, gd, {}, now_s)
			var rem_s: int = int(est_q.get("total_seasons", 0))
			var expires_during: bool = dl_s <= now_s + seasons_n
			var loses_slack: bool = (s_left - seasons_n) < rem_s
			if expires_during or loses_slack:
				threatened_quests.append(
					{
						"id": str(qd.get("id", "")),
						"name": str(qd.get("name", qd.get("id", ""))),
						"deadline_season": dl_s,
						"seasons_left": maxi(0, s_left),
						"remaining_seasons": rem_s,
						"expires_during_action": expires_during,
						"loses_required_slack": loses_slack,
					}
				)
		if not threatened_quests.is_empty():
			add_warning.call(
				"quest_deadline_threatened",
				"warning",
				"ui.preflight.warn.quest_deadline_threatened",
				{"count": threatened_quests.size(), "seasons": seasons_n},
				"%d active quest deadline(s) threatened by this %d-season action." % [threatened_quests.size(), seasons_n],
				{"count": threatened_quests.size()}
			)

	var watched_auctions: Array = []
	if seasons_n > 0 and db.count(_MarketAuctions.TABLE) > 0:
		var cal: Dictionary = _QueryMarket.continental_auctions_view(s)
		for raw_a in Array(cal.get("auctions", [])):
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			if not bool(auc.get("watched", false)):
				continue
			var until_open: int = int(auc.get("seasons_until_open", 0))
			var arr_s: int = maxi(0, int(auc.get("arrival_seasons", 0)))
			if str(auc.get("status", "")) == "open" or until_open <= seasons_n + arr_s:
				watched_auctions.append(
					{
						"id": str(auc.get("id", "")),
						"place_id": str(auc.get("place_id", "")),
						"venue": str(auc.get("venue", auc.get("place_name", ""))),
						"status": str(auc.get("status", "")),
						"seasons_until_open": until_open,
						"arrival_seasons": arr_s,
					}
				)
		if not watched_auctions.is_empty():
			add_warning.call(
				"watched_auction_conflict",
				"warning",
				"ui.preflight.warn.watched_auction_conflict",
				{"count": watched_auctions.size(), "seasons": seasons_n},
				"%d watched auction(s) occur during or before arrival after this %d-season action."
				% [watched_auctions.size(), seasons_n],
				{"count": watched_auctions.size()}
			)

	var upkeep_info: Dictionary = (
		_AdvisorFocus._projected_seclusion_upkeep(s, c, gd, db, seasons_n, spy, {})
		if seasons_n > 0
		else {"total": 0}
	)
	var proj_upkeep: int = int(upkeep_info.get("total", 0))
	var shortfall_lt: int = maxi(0, proj_upkeep - c.linh_thach)
	var upkeep_shortfall: bool = shortfall_lt > 0
	if upkeep_shortfall:
		add_warning.call(
			"upkeep_shortfall",
			"warning",
			"ui.preflight.warn.upkeep_shortfall",
			{"projected": proj_upkeep, "stones": c.linh_thach, "shortfall": shortfall_lt},
			"Projected upkeep (%d LT) exceeds current Spirit Stones (%d LT)." % [proj_upkeep, c.linh_thach],
			{"projected_upkeep_lt": proj_upkeep, "shortfall_lt": shortfall_lt}
		)

	var is_partial_aware_action: bool = aid_l in [
		"cultivate",
		"explore",
		"mission",
		"travel",
		"closed_door",
		"closeddoor",
		"retreat_until_ripe",
		"retreatuntilripe"
	]
	if seasons_n > 0 and not is_partial_aware_action and float(s.season_time_used) > 1e-6:
		var used_pct: int = roundi(clampf(float(s.season_time_used), 0.0, 1.0) * 100.0)
		var rem_pct: int = maxi(0, 100 - used_pct)
		add_warning.call(
			"partial_season_lost",
			"warning",
			"ui.preflight.warn.partial_season_lost",
			{"time_used_pct": used_pct, "remaining_pct": rem_pct},
			"%d%% of the current season is already used and will be forfeited by this full-season action." % used_pct,
			{"time_used_pct": used_pct}
		)

	if aid_l == "closed_door" or aid_l == "closeddoor":
		if s.has_method(&"is_safe_seclusion_location") and not bool(s.call(&"is_safe_seclusion_location")):
			add_warning.call(
				"unsafe_seclusion_location",
				"error",
				"ui.preflight.warn.unsafe_seclusion_location",
				{},
				"Closed-door seclusion requires a safe location."
			)
		var fshare: float = maxf(0.0, 1.0 - float(s.season_time_used))
		if fshare < 0.50 - 1e-9:
			add_warning.call(
				"insufficient_focus_time",
				"error",
				"ui.preflight.warn.insufficient_focus_time",
				{"remaining_pct": roundi(fshare * 100.0)},
				"Less than half the season remains for seclusion."
			)
		if CultivationRules.at_bottleneck(c, gd):
			add_warning.call(
				"at_bottleneck",
				"warning",
				"ui.preflight.warn.at_bottleneck",
				{},
				"Already at a realm bottleneck; cultivation progress will not advance until breakthrough."
			)

	var has_errors: bool = false
	for w_entry in warnings:
		if str((w_entry as Dictionary).get("severity", "")) == "error":
			has_errors = true
			break

	return (
		{
			"ok": true,
			"action_id": aid,
			"seasons": seasons_n,
			"has_errors": has_errors,
			"warnings": warnings,
			"threatened_quests": threatened_quests,
			"watched_auctions": watched_auctions,
			"upkeep_shortfall": upkeep_shortfall,
			"projected_upkeep_lt": proj_upkeep,
			"shortfall_lt": shortfall_lt,
			"upkeep_breakdown": upkeep_info,
		}
		. duplicate(true)
	)


const _HAPPENING_BATTLE_TYPES := {
	"sect_war": true,
	"sect_war_won": true,
	"sect_war_failed": true,
	"sect_war_rally": true,
	"war_start": true,
	"battle": true,
	"siege": true,
	"raid": true,
	"skirmish": true,
	"war_battle": true,
	"sect_battle": true,
	"border_raid": true,
	"border_clash": true,
}

const _HAPPENING_DEATH_TYPES := {
	"death": true,
	"died": true,
	"tribulation_death": true,
	"tick_death": true,
	"tick_duel_kill": true,
	"duel_death": true,
	"npc_death": true,
	"execution": true,
	"slain": true,
	"fallen": true,
	"divine_death": true,
	"legend_death": true,
	"killed": true,
}

const _HAPPENING_BREAKTHROUGH_TYPES := {
	"breakthrough": true,
	"tick_breakthrough": true,
	"tribulation_breakthrough": true,
	"tribulation_survived": true,
	"ascension": true,
	"realm_breakthrough": true,
	"npc_breakthrough": true,
}

const _HAPPENING_RELIC_TYPES := {
	"relic": true,
	"relic_found": true,
	"relic_claimed": true,
	"relic_stolen": true,
	"relic_lost": true,
	"artifact": true,
	"artifact_found": true,
	"artifact_forged": true,
	"item_found": true,
	"item_taken": true,
	"item_made": true,
	"treasure": true,
}

const _DECREE_SECT_ACTION_FALLBACKS := {
	"set_relation": {"en": "Diplomatic Shift", "vi": "Đổi Quan Hệ"},
	"force_succession": {"en": "Forced Succession", "vi": "Thay Đổi Chưởng Môn"},
	"force_rebellion": {"en": "Incited Rebellion", "vi": "Khơi Mào Phản Loạn"},
	"set_vassal_loyalty": {"en": "Vassal Loyalty Decree", "vi": "Điều Chỉnh Trung Thành"},
}


static func _active_locale_code(provider: Object) -> String:
	if provider != null and provider.has_method(&"active_locale"):
		var aloc: String = str(provider.call(&"active_locale")).strip_edges()
		if aloc != "":
			return aloc
	return TranslationServer.get_locale().strip_edges()


static func _localized_decree_action_label(provider: Object, raw_action: String, is_en: bool) -> String:
	var norm: String = raw_action.strip_edges().to_lower()
	if norm == "":
		return ""
	if _DECREE_SECT_ACTION_FALLBACKS.has(norm):
		var key: String = "ui.god_mode.action." + norm
		var entry: Dictionary = _DECREE_SECT_ACTION_FALLBACKS[norm] as Dictionary
		var fb: String = str(entry.get("en" if is_en else "vi", norm))
		return _l10n_t(provider, key, fb)
	return raw_action.strip_edges()


static func _recent_events_ro(db: WorldDB, spy: int, min_abs: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if db == null:
		return out
	var events_tbl: Dictionary = db.table_view("events")
	if events_tbl.is_empty():
		return out
	var next_n: int = db.next_id_of("events")
	if next_n > 0 and events_tbl.size() > 256 and events_tbl.has("e" + str(next_n - 1)):
		var misses: int = 0
		var seen_any: bool = false
		for idx in range(next_n - 1, -1, -1):
			var ev_v: Variant = events_tbl.get("e" + str(idx), null)
			if not (ev_v is Dictionary):
				misses += 1
				if seen_any and misses >= 64:
					break
				continue
			misses = 0
			var ev: Dictionary = ev_v as Dictionary
			var ev_abs: int = int(ev.get("year", 0)) * spy + int(ev.get("season", 0))
			if ev_abs < min_abs:
				break
			seen_any = true
			out.append(ev)
		return out
	for eid_k in events_tbl:
		var ev_v2: Variant = events_tbl[eid_k]
		if not (ev_v2 is Dictionary):
			continue
		var ev2: Dictionary = ev_v2 as Dictionary
		var ev_abs2: int = int(ev2.get("year", 0)) * spy + int(ev2.get("season", 0))
		if ev_abs2 >= min_abs:
			out.append(ev2)
	out.reverse()
	return out


static func _extract_war_ordinal_ro(db: WorldDB, ev: Dictionary, edata: Dictionary) -> int:
	for raw_v in [
		edata.get("war_ordinal", null),
		ev.get("war_ordinal", null),
		edata.get("war_num", null),
		ev.get("war_num", null),
	]:
		if raw_v != null and str(raw_v).strip_edges().is_valid_int():
			var n: int = int(raw_v)
			if n > 0:
				return n
	var wid: String = str(edata.get("war", edata.get("war_id", ev.get("war_id", "")))).strip_edges()
	if wid != "" and db != null:
		var wars_rec: Dictionary = db.peek_record("world", "w_wars")
		for list_key in ["active", "history", "ended"]:
			for raw_w in Array(wars_rec.get(list_key, [])):
				if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")).strip_edges() == wid:
					var wn: int = int((raw_w as Dictionary).get("war_ordinal", 0))
					if wn > 0:
						return wn
	return 0


static func _hydrate_event_text_params_ro(
	db: WorldDB, ev: Dictionary, edata: Dictionary, tkey: String, tp: Dictionary
) -> void:
	var ev_type: String = str(ev.get("type", "")).strip_edges().to_lower()
	var tkey_low: String = tkey.strip_edges().to_lower()
	var is_war_ev: bool = tkey_low.contains("war") or ev_type.contains("war")
	if not tp.has("war_ordinal") or str(tp.get("war_ordinal", "")).strip_edges() == "":
		var ord_n: int = _extract_war_ordinal_ro(db, ev, edata)
		if ord_n <= 0 and is_war_ev:
			ord_n = 1
		if ord_n > 0:
			tp["war_ordinal"] = ord_n
	if not tp.has("war_ordinal_label") or str(tp.get("war_ordinal_label", "")).strip_edges() == "":
		var ord_lbl: String = str(edata.get("war_ordinal_label", ev.get("war_ordinal_label", ""))).strip_edges()
		if ord_lbl != "":
			tp["war_ordinal_label"] = ord_lbl
	if not tp.has("goal") or str(tp.get("goal", "")).strip_edges() == "":
		var raw_goal: Variant = edata.get("goal", ev.get("goal", null))
		if raw_goal is Dictionary:
			var gname: String = str((raw_goal as Dictionary).get("name", "")).strip_edges()
			if gname != "":
				tp["goal"] = gname
		elif raw_goal != null and str(raw_goal).strip_edges() != "":
			tp["goal"] = str(raw_goal).strip_edges()
	if not tp.has("amount") and edata.has("amount") and edata.get("amount") != null:
		tp["amount"] = edata.get("amount")
	if (not tp.has("s1") or not tp.has("s2")) and db != null:
		var sects_tbl: Dictionary = db.table_view("sects")
		var sids: Array[String] = []
		for raw_list in [edata.get("sects", []), ev.get("sects", []), ev.get("people", [])]:
			if raw_list is Array:
				for raw_id in raw_list as Array:
					var sid_s: String = str(raw_id).strip_edges()
					if sid_s != "" and sects_tbl.has(sid_s) and not sids.has(sid_s):
						sids.append(sid_s)
		if (not tp.has("s1") or str(tp.get("s1", "")).strip_edges() == "") and sids.size() >= 1:
			tp["s1"] = str((sects_tbl[sids[0]] as Dictionary).get("name", sids[0]))
		if (not tp.has("s2") or str(tp.get("s2", "")).strip_edges() == "") and sids.size() >= 2:
			tp["s2"] = str((sects_tbl[sids[1]] as Dictionary).get("name", sids[1]))


static func _token_fallback_value_ro(tok: String, ev_data: Dictionary, ev: Dictionary, tp: Dictionary) -> String:
	for src in [tp, ev_data, ev]:
		if src.has(tok) and src[tok] != null:
			var v: Variant = src[tok]
			if v is Dictionary:
				var dn: String = str((v as Dictionary).get("name", (v as Dictionary).get("title", ""))).strip_edges()
				if dn != "":
					return dn
			else:
				var vs: String = str(v).strip_edges()
				if vs != "" and vs != "<null>":
					return vs
	if tok == "war_ordinal":
		return "1"
	return ""


static func _sanitize_unresolved_placeholders_ro(
	text: String, ev_data: Dictionary, ev: Dictionary, tp: Dictionary
) -> String:
	if not text.contains("{") or not text.contains("}"):
		return text
	var out: String = text
	var guard: int = 0
	var search_from: int = 0
	while guard < 16:
		guard += 1
		var open_i: int = out.find("{", search_from)
		if open_i < 0:
			break
		var close_i: int = out.find("}", open_i + 1)
		if close_i < 0:
			break
		var tok: String = out.substr(open_i + 1, close_i - open_i - 1)
		var is_tok: bool = tok.length() > 0 and tok.length() <= 40
		if is_tok:
			for ci in tok.length():
				var ch: int = tok.unicode_at(ci)
				var ok_c: bool = (
					(ch >= 65 and ch <= 90)
					or (ch >= 97 and ch <= 122)
					or (ch >= 48 and ch <= 57)
					or ch == 95
				)
				if not ok_c:
					is_tok = false
					break
		if not is_tok:
			search_from = open_i + 1
			continue
		var repl: String = _token_fallback_value_ro(tok, ev_data, ev, tp)
		if repl != "":
			out = out.substr(0, open_i) + repl + out.substr(close_i + 1)
			search_from = open_i + repl.length()
			continue
		# Strip parenthetical wrapping an unresolved placeholder (e.g. " (War #{foo})") or strip token cleanly.
		var p_open: int = out.rfind("(", open_i)
		var p_close: int = out.find(")", close_i)
		if p_open >= 0 and p_close > close_i and (p_close - p_open) <= 48 and out.find(")", p_open) == p_close:
			var cut_start: int = p_open - 1 if (p_open > 0 and out.substr(p_open - 1, 1) == " ") else p_open
			out = out.substr(0, cut_start) + out.substr(p_close + 1)
			search_from = maxi(0, cut_start)
		else:
			out = out.substr(0, open_i) + out.substr(close_i + 1)
			search_from = open_i
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.replace(" ,", ",").replace(" .", ".").replace("()", "").strip_edges()
	return out


static func _localize_happening_event_text_ro(
	db: WorldDB, ev: Dictionary, edata: Dictionary, provider: Object, is_en: bool
) -> String:
	var tkey: String = str(edata.get("text_key", edata.get("text_id", ev.get("text_key", "")))).strip_edges()
	var raw_tp: Variant = edata.get("text_params", ev.get("text_params", null))
	var tp: Dictionary = (raw_tp as Dictionary).duplicate(true) if raw_tp is Dictionary else {}
	_hydrate_event_text_params_ro(db, ev, edata, tkey, tp)
	var ev_op: String = str(edata.get("op", "")).strip_edges().to_lower()
	if ev_op == "edit_sect_politics" or tkey == "history.divine_edit_sect_politics" or tp.has("action_id"):
		var raw_act: String = str(tp.get("action_id", tp.get("action", edata.get("action", "")))).strip_edges()
		if _DECREE_SECT_ACTION_FALLBACKS.has(raw_act.to_lower()):
			tp["action"] = _localized_decree_action_label(provider, raw_act, is_en)
	if (ev_op == "trigger_arc" or tkey == "history.divine_trigger_arc") and tp.has("family"):
		var raw_fam: String = str(tp.get("family_id", tp.get("family", ""))).strip_edges().to_lower()
		if raw_fam != "" and _ARC_FAMILY_KEYS.has(raw_fam):
			tp["family"] = _arc_family_display_label(provider, raw_fam)
	var patched_data: Dictionary = edata
	if not tp.is_empty():
		patched_data = edata.duplicate(false)
		patched_data["text_params"] = tp
	if tkey != "":
		var resolved_direct: String = _sanitize_unresolved_placeholders_ro(
			_localize_ripple_title_ro(db, ev, patched_data, provider, is_en), patched_data, ev, tp
		)
		var raw_fallback: String = str(ev.get("text", "")).strip_edges()
		if resolved_direct != "" and resolved_direct != raw_fallback:
			return resolved_direct
		if not is_en and resolved_direct != "":
			return resolved_direct
	var ev_t_low: String = str(ev.get("type", "")).strip_edges().to_lower()
	var op_key: String = ev_op if ev_op != "" else ("shatter_sect" if tkey == "history.sect_fallen" else "")
	if ev_t_low == "divine_intervention" or (bool(edata.get("divine", false)) and op_key != ""):
		var op_lbl: String = _god_op_label_fallback(op_key, is_en)
		var tname: String = str(edata.get("target_name", tp.get("name", tp.get("person", tp.get("sect", ""))))).strip_edges()
		var pname: String = str(tp.get("place", "")).strip_edges()
		var sname: String = str(tp.get("sect", "")).strip_edges()
		var div_fb: String = _format_divine_summary_fallback(op_key, op_lbl, tp, tname, pname, sname, edata, is_en)
		if div_fb != "":
			return _sanitize_unresolved_placeholders_ro(div_fb, patched_data, ev, tp)
	return _sanitize_unresolved_placeholders_ro(
		_localize_ripple_title_ro(db, ev, patched_data, provider, is_en), patched_data, ev, tp
	)


static func _tile_vec2i(arr_v: Variant) -> Vector2i:
	if arr_v is Vector2i:
		return arr_v as Vector2i
	if arr_v is Array and (arr_v as Array).size() >= 2:
		var a: Array = arr_v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return Vector2i.ZERO


static func _parse_prov_num(v_rec: Dictionary) -> int:
	var vid: String = str(v_rec.get("id", ""))
	if vid.begins_with("v") and vid.substr(1).is_valid_int():
		return int(vid.substr(1))
	return int(v_rec.get("province_id", v_rec.get("id", 0))) if str(v_rec.get("province_id", "")).is_valid_int() else 0


static func _build_place_to_prov_index(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var prov_tbl: Dictionary = db.table_view(Provinces.TABLE)
	for raw_v in prov_tbl.values():
		if not (raw_v is Dictionary):
			continue
		var v: Dictionary = raw_v as Dictionary
		var pnum: int = _parse_prov_num(v)
		if pnum <= 0:
			continue
		var sp: String = str(v.get("seat_place", ""))
		if sp != "":
			out[sp] = pnum
		for raw_pl in Array(v.get("places", [])):
			var pls: String = str(raw_pl)
			if pls != "":
				out[pls] = pnum
	return out


static func _sect_hq_tile(
	srec: Dictionary, places_tbl: Dictionary, reg_by_holder: Dictionary
) -> Vector2i:
	var hq_id: String = str(srec.get("hq_place_id", srec.get("seat_place_id", "")))
	if hq_id != "" and places_tbl.get(hq_id) is Dictionary:
		var tv: Vector2i = _tile_vec2i((places_tbl[hq_id] as Dictionary).get("tile", null))
		if tv != Vector2i.ZERO:
			return tv
	var sid: String = str(srec.get("id", ""))
	if sid != "" and reg_by_holder.has(sid):
		var rg: Dictionary = reg_by_holder[sid] as Dictionary
		return _tile_vec2i(rg.get("centre_tile", rg.get("centre", null)))
	return Vector2i.ZERO


## Pure-peek Diplomatic / War map lens projection (`Codex #05`, `WC-P1-09`, `Codex #16`, ADR-0006):
## reads `world:w_wars` via `peek_record`, skips ended/non-active wars, projects signed live `ws`
## (`+ws` attacker, `-ws` defender), belligerent HQ markers, war-goal/border/battle contested
## provinces, and visibility-filtered sect territory ownership per place and province. Zero DB writes
## and zero RNG draws.
static func diplo_war_lens(s: GameSession) -> Dictionary:
	if s == null or s.db == null:
		return {
			"active_wars": [],
			"war_sects": {},
			"belligerent_hqs": [],
			"sect_names": {},
			"regions": [],
			"regions_by_grid": {},
			"place_ownership": {},
			"province_ownership": {},
			"compact_breach_by_sect": {},
			"contested_provinces": {},
			"war_fronts": [],
			"recent_battles": [],
		}
	var db: WorldDB = s.db
	var is_obs: bool = _is_observer_mode(s)
	var omniscient: bool = is_obs or _is_sandbox_mode(s)
	var provider: Object = _active_l10n_provider(null)
	var locale_code: String = _active_locale_code(provider)
	var is_en: bool = _is_god_l10n_en(provider, {})
	var cur_abs: int = s.season_index()
	var diplo_cache_key: Array = [
		s.state_revision,
		cur_abs,
		is_obs,
		omniscient,
		locale_code,
		db.count("sects"),
		db.count("events"),
		db.count("regions"),
	]
	var diplo_hit: Variant = s.cache_get("diplo_war_lens", null)
	if diplo_hit is Dictionary and (diplo_hit as Dictionary).get("key", null) == diplo_cache_key:
		return ((diplo_hit as Dictionary)["data"] as Dictionary).duplicate(true)

	var places_tbl: Dictionary = db.table_view("places")
	var regions_tbl: Dictionary = db.table_view("regions")
	var place_to_prov: Dictionary = _build_place_to_prov_index(db)
	var sect_names: Dictionary = {}
	var sect_by_id: Dictionary = {}
	var compact_breach_by_sect: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary:
			var sd_rec: Dictionary = raw_s as Dictionary
			var sid: String = str(sd_rec.get("id", ""))
			if sid != "":
				sect_names[sid] = str(sd_rec.get("name", sid))
				sect_by_id[sid] = sd_rec
				var br: float = float(sd_rec.get("compact_breach", 0.0))
				if br > 0.0:
					compact_breach_by_sect[sid] = snappedf(br, 0.01)

	var reg_by_holder: Dictionary = {}
	for raw_r0 in regions_tbl.values():
		if raw_r0 is Dictionary:
			var r0: Dictionary = raw_r0 as Dictionary
			var h0: String = str(r0.get("holder", ""))
			if h0 != "" and not reg_by_holder.has(h0):
				reg_by_holder[h0] = r0

	var wars_rec: Dictionary = db.peek_record("world", SectPolitics.WARS) if db.has_record("world", SectPolitics.WARS) else {}
	var active_wars: Array = []
	var war_sects: Dictionary = {}  # sect_id -> Array[{war_id, foe_id, foe_name, ws, score, role, goal}]
	var war_fronts: Array = []
	for raw_w in Array(wars_rec.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		if bool(wd.get("ended", false)) or str(wd.get("status", "active")).strip_edges().to_lower() != "active":
			continue
		var sa: String = str(wd.get("a", ""))
		var sd: String = str(wd.get("d", ""))
		if sa == "" and sd == "":
			continue
		var ws_val: int = int(wd["ws"]) if wd.has("ws") else int(wd.get("score", 0))
		var na: String = str(sect_names.get(sa, sa))
		var nd: String = str(sect_names.get(sd, sd))
		var wid: String = str(wd.get("id", ""))
		var seasons_i: int = int(wd.get("seasons", 0))
		var goal_d: Dictionary = Dictionary(wd.get("goal", {})).duplicate(true) if wd.get("goal", null) is Dictionary else {}
		var goal_str: String = str(goal_d.get("name", goal_d.get("kind", "")))
		var srec_a: Dictionary = sect_by_id.get(sa, {}) as Dictionary if sect_by_id.has(sa) else {}
		var srec_d: Dictionary = sect_by_id.get(sd, {}) as Dictionary if sect_by_id.has(sd) else {}
		var a_tile: Vector2i = _sect_hq_tile(srec_a, places_tbl, reg_by_holder)
		var d_tile: Vector2i = _sect_hq_tile(srec_d, places_tbl, reg_by_holder)
		war_fronts.append({
			"war_id": wid,
			"a_id": sa,
			"d_id": sd,
			"a_name": na,
			"d_name": nd,
			"a_tile": a_tile,
			"d_tile": d_tile,
			"ws": float(ws_val),
			"seasons": seasons_i,
			"goal": goal_str,
		})
		active_wars.append(
			{
				"id": wid,
				"a": sa,
				"d": sd,
				"a_name": na,
				"d_name": nd,
				"ws": ws_val,
				"attacker_score": ws_val,
				"defender_score": -ws_val,
				"seasons": seasons_i,
				"goal": goal_d,
			}
		)
		if sa != "":
			var arr_a: Array = Array(war_sects.get(sa, []))
			arr_a.append(
				{
					"war_id": wid,
					"foe_id": sd,
					"foe_name": nd,
					"ws": ws_val,
					"score": ws_val,
					"role": "attacker",
					"goal": goal_d,
				}
			)
			war_sects[sa] = arr_a
		if sd != "":
			var arr_d: Array = Array(war_sects.get(sd, []))
			arr_d.append(
				{
					"war_id": wid,
					"foe_id": sa,
					"foe_name": na,
					"ws": -ws_val,
					"score": -ws_val,
					"role": "defender",
					"goal": goal_d,
				}
			)
			war_sects[sd] = arr_d

	# Scan recent war/battle/raid/siege events within the last 8 seasons (zero full-table copy).
	var recent_battles: Array = []
	var battle_provs: Dictionary = {}
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4))) if s.gd != null else 4
	var min_abs_b: int = cur_abs - 8
	for ev in _recent_events_ro(db, spy, min_abs_b):
		var etype: String = str(ev.get("type", "")).strip_edges().to_lower()
		if not _HAPPENING_BATTLE_TYPES.has(etype):
			continue
		var ey: int = int(ev.get("year", 0))
		var es: int = int(ev.get("season", 0))
		var edata: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
		var s_arr: Array = []
		for raw_sv in Array(ev.get("sects", [])):
			var s_id_s: String = str(raw_sv).strip_edges()
			if s_id_s != "" and not s_arr.has(s_id_s):
				s_arr.append(s_id_s)
		for raw_sv2 in Array(edata.get("sects", [])):
			var s_id_s2: String = str(raw_sv2).strip_edges()
			if s_id_s2 != "" and not s_arr.has(s_id_s2):
				s_arr.append(s_id_s2)
		if s_arr.is_empty():
			for raw_pv in Array(ev.get("people", [])):
				var p_or_s: String = str(raw_pv).strip_edges()
				if p_or_s != "" and sect_by_id.has(p_or_s) and not s_arr.has(p_or_s):
					s_arr.append(p_or_s)
		var sa_b: String = str(s_arr[0]) if s_arr.size() >= 1 else str(edata.get("attacker_id", edata.get("a", edata.get("sect_id", "")))).strip_edges()
		var sd_b: String = str(s_arr[1]) if s_arr.size() >= 2 else str(edata.get("defender_id", edata.get("d", ""))).strip_edges()
		var pl_arr: Array = Array(ev.get("places", []))
		var b_pid: String = str(pl_arr[0]).strip_edges() if not pl_arr.is_empty() else str(edata.get("place_id", "")).strip_edges()
		if b_pid == "":
			for cand_sid in [sa_b, sd_b]:
				if cand_sid != "" and sect_by_id.has(cand_sid):
					var csrec: Dictionary = sect_by_id[cand_sid] as Dictionary
					var hq_cand: String = str(csrec.get("hq_place_id", csrec.get("seat_place_id", ""))).strip_edges()
					if hq_cand != "":
						b_pid = hq_cand
						break
		var b_pname: String = ""
		var b_tile := Vector2i.ZERO
		if b_pid != "" and places_tbl.get(b_pid) is Dictionary:
			var bp: Dictionary = places_tbl[b_pid] as Dictionary
			b_pname = str(bp.get("name", b_pid))
			b_tile = _tile_vec2i(bp.get("tile", null))
		if b_tile == Vector2i.ZERO:
			for cand_sid2 in [sa_b, sd_b]:
				if cand_sid2 != "" and sect_by_id.has(cand_sid2):
					var ct_v: Vector2i = _sect_hq_tile(sect_by_id[cand_sid2] as Dictionary, places_tbl, reg_by_holder)
					if ct_v != Vector2i.ZERO:
						b_tile = ct_v
						if b_pname == "" and reg_by_holder.has(cand_sid2):
							b_pname = str((reg_by_holder[cand_sid2] as Dictionary).get("name", ""))
						break
		var b_pnum: int = int(place_to_prov.get(b_pid, 0)) if b_pid != "" else 0
		if b_pnum > 0:
			battle_provs[b_pnum] = true
		recent_battles.append({
			"event_id": str(ev.get("id", "")),
			"tile": b_tile,
			"place_id": b_pid,
			"place_name": b_pname,
			"year": ey,
			"season": es,
			"a_name": str(sect_names.get(sa_b, sa_b)),
			"d_name": str(sect_names.get(sd_b, sd_b)),
			"casualties": int(edata.get("casualties", edata.get("deaths", 0))),
			"summary": _localize_happening_event_text_ro(db, ev, edata, provider, is_en),
		})
		if recent_battles.size() >= 24:
			break

	var regs_list: Array = regions(s)
	var reg_by_grid: Dictionary = {}
	var reg_by_id: Dictionary = {}
	for raw_rg in regs_list:
		if not (raw_rg is Dictionary):
			continue
		var rgd: Dictionary = (raw_rg as Dictionary).duplicate(true)
		var hid: String = str(rgd.get("holder_id", ""))
		rgd["at_war"] = hid != "" and war_sects.has(hid)
		rgd["wars"] = Array(war_sects.get(hid, [])).duplicate(true) if hid != "" else []
		reg_by_grid[int(rgd.get("grid_id", 0))] = rgd
		var rid: String = str(rgd.get("id", ""))
		if rid != "":
			reg_by_id[rid] = rgd

	var place_ownership: Dictionary = {}
	for raw_p in known_places(s):
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		if pid == "":
			continue
		var p_rec: Dictionary = db.peek_record("places", pid)
		var rid_p: String = str(p_rec.get("region_id", pd.get("region_id", "")))
		var rg_p: Dictionary = Dictionary(reg_by_id.get(rid_p, {}))
		var holder_id: String = str(p_rec.get("sect_id", p_rec.get("holder", "")))
		if holder_id == "":
			holder_id = str(rg_p.get("holder_id", ""))
		var holder_name: String = str(sect_names.get(holder_id, rg_p.get("holder_name", "")))
		var at_war_p: bool = holder_id != "" and war_sects.has(holder_id)
		place_ownership[pid] = {
			"place_id": pid,
			"name": str(pd.get("name", pid)),
			"region_id": rid_p,
			"sect_id": holder_id,
			"sect_name": holder_name,
			"holder_id": holder_id,
			"holder_name": holder_name,
			"at_war": at_war_p,
			"wars": Array(war_sects.get(holder_id, [])).duplicate(true) if at_war_p else [],
		}

	var provs_list: Array = provinces(s)
	var province_ownership: Dictionary = {}
	var prov_holder_by_key: Dictionary = {}
	var prov_meta_rows: Array = []
	for raw_pr in provs_list:
		if not (raw_pr is Dictionary):
			continue
		var pr: Dictionary = raw_pr as Dictionary
		var prid: int = int(pr.get("id", 0))
		var grid_id: int = int(pr.get("region", 0))
		var rg_pr: Dictionary = Dictionary(reg_by_grid.get(grid_id, {}))
		var rid_pr: String = str(rg_pr.get("id", ""))
		var hid_pr: String = str(rg_pr.get("holder_id", ""))
		var hname_pr: String = str(rg_pr.get("holder_name", ""))
		var at_war_pr: bool = hid_pr != "" and war_sects.has(hid_pr)
		var pr_wars: Array = Array(war_sects.get(hid_pr, [])).duplicate(true) if at_war_pr else []
		var pkey: String = str(pr.get("key", "")).strip_edges()
		if pkey != "":
			prov_holder_by_key[pkey] = hid_pr
		province_ownership[prid] = {
			"province_id": prid,
			"name": str(pr.get("name", "")),
			"grid_id": grid_id,
			"region_id": rid_pr,
			"holder_id": hid_pr,
			"holder_name": hname_pr,
			"at_war": at_war_pr,
			"wars": pr_wars,
		}
		if at_war_pr and not pr_wars.is_empty():
			prov_meta_rows.append({
				"pr": pr,
				"prid": prid,
				"rid_pr": rid_pr,
				"pkey": pkey,
				"hid_pr": hid_pr,
				"pr_wars": pr_wars,
			})

	var contested_provinces: Dictionary = {}
	for row_v in prov_meta_rows:
		var row_d: Dictionary = row_v as Dictionary
		var pr: Dictionary = row_d["pr"] as Dictionary
		var prid: int = int(row_d["prid"])
		var rid_pr: String = str(row_d["rid_pr"])
		var pkey: String = str(row_d["pkey"])
		var hid_pr: String = str(row_d["hid_pr"])
		var pr_wars: Array = row_d["pr_wars"] as Array
		var matched_war: Dictionary = {}
		var contest_reason: String = ""
		for raw_we in pr_wars:
			if not (raw_we is Dictionary):
				continue
			var we: Dictionary = raw_we as Dictionary
			var foe_id: String = str(we.get("foe_id", "")).strip_edges()
			var g_d: Dictionary = Dictionary(we.get("goal", {})) if we.get("goal") is Dictionary else {}
			var gkind: String = str(g_d.get("kind", "")).strip_edges().to_lower()
			var gid_s: String = str(g_d.get("id", "")).strip_edges()
			var is_goal_hit: bool = false
			if gid_s != "":
				if gkind == "region" and gid_s == rid_pr:
					is_goal_hit = true
				elif (gkind == "site" or gkind == "place") and int(place_to_prov.get(gid_s, 0)) == prid:
					is_goal_hit = true
				elif gkind == "vassal" and sect_by_id.has(gid_s):
					var vrec: Dictionary = sect_by_id[gid_s] as Dictionary
					var vhq: String = str(vrec.get("hq_place_id", vrec.get("seat_place_id", ""))).strip_edges()
					if (vhq != "" and int(place_to_prov.get(vhq, 0)) == prid) or str(vrec.get("region_id", "")) == rid_pr:
						is_goal_hit = true
				elif gkind == "province" and (gid_s == str(prid) or gid_s == "v" + str(prid) or (pkey != "" and gid_s == pkey)):
					is_goal_hit = true
			if is_goal_hit:
				matched_war = we
				contest_reason = "war_goal"
				break
			if foe_id != "":
				var is_border: bool = false
				for raw_nb in Array(pr.get("neighbours", [])):
					var nb_k: String = (
						str((raw_nb as Dictionary).get("province", (raw_nb as Dictionary).get("key", ""))).strip_edges()
						if raw_nb is Dictionary
						else str(raw_nb).strip_edges()
					)
					if nb_k != "" and str(prov_holder_by_key.get(nb_k, "")) == foe_id:
						is_border = true
						break
				if not is_border:
					for raw_pass in Array(pr.get("passes_to", [])):
						var pass_k: String = (
							str((raw_pass as Dictionary).get("province", (raw_pass as Dictionary).get("key", ""))).strip_edges()
							if raw_pass is Dictionary
							else str(raw_pass).strip_edges()
						)
						if pass_k != "" and str(prov_holder_by_key.get(pass_k, "")) == foe_id:
							is_border = true
							break
				if is_border:
					matched_war = we
					contest_reason = "border"
					break
		if matched_war.is_empty() and battle_provs.has(prid):
			matched_war = pr_wars[0] as Dictionary
			contest_reason = "battle"
		if not matched_war.is_empty():
			var g0: Dictionary = Dictionary(matched_war.get("goal", {})) if matched_war.get("goal") is Dictionary else {}
			contested_provinces[prid] = {
				"war_id": str(matched_war.get("war_id", "")),
				"holder_id": hid_pr,
				"foe_id": str(matched_war.get("foe_id", "")),
				"ws": float(matched_war.get("ws", 0)),
				"goal": str(g0.get("name", g0.get("kind", ""))),
				"reason": contest_reason,
			}

	var belligerent_hqs: Array = []
	for sid_w in war_sects:
		var srec: Dictionary = Dictionary(sect_by_id.get(str(sid_w), {}))
		var hq_id: String = str(srec.get("hq_place_id", srec.get("seat_place_id", "")))
		if hq_id == "":
			continue
		var hq_p: Dictionary = db.peek_record("places", hq_id)
		var t_arr: Array = Array(hq_p.get("tile", []))
		if t_arr.size() >= 2:
			belligerent_hqs.append(
				{
					"sect_id": str(sid_w),
					"sect_name": str(srec.get("name", sid_w)),
					"hq_place_id": hq_id,
					"tile": [int(t_arr[0]), int(t_arr[1])],
					"known": omniscient or s.knowledge == null or s.knowledge.places.has(hq_id),
				}
			)

	var out_diplo := {
		"active_wars": active_wars,
		"war_sects": war_sects,
		"belligerent_hqs": belligerent_hqs,
		"sect_names": sect_names,
		"regions": regs_list,
		"regions_by_grid": reg_by_grid,
		"place_ownership": place_ownership,
		"province_ownership": province_ownership,
		"compact_breach_by_sect": compact_breach_by_sect,
		"contested_provinces": contested_provinces,
		"war_fronts": war_fronts,
		"recent_battles": recent_battles,
	}
	s.cache_put("diplo_war_lens", {"key": diplo_cache_key, "data": out_diplo})
	return out_diplo.duplicate(true)


## Pure read-only, cached World Happenings Map Lens DTO (ADR-0006, zero DB writes, zero RNG).
## Aggregates imminent/active arcs, battles/wars, high-realm breakthroughs (Kết Đan+), legend/cast deaths,
## grand auctions, relic events, and divine interventions into map hotspots, province heat, and a live feed.
## Enforces Mortal Fog-of-War (`AC-NA-16`) when neither Observer Mode nor Sandbox Mode is active.
static func world_happenings_lens(s: GameSession, lookback_seasons: int = 4) -> Dictionary:
	var lb: int = maxi(1, lookback_seasons)
	var empty := {
		"hotspots": [],
		"prov_heat": {},
		"feed_items": [],
		"counts": {
			"total": 0,
			"arcs": 0,
			"climaxes": 0,
			"battles": 0,
			"breakthroughs": 0,
			"deaths": 0,
			"auctions": 0,
			"relics": 0,
			"divine": 0,
		},
	}
	if s == null or s.db == null:
		return empty
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var is_obs: bool = _is_observer_mode(s)
	var is_sb: bool = _is_sandbox_mode(s)
	var omniscient: bool = is_obs or is_sb
	var provider: Object = _active_l10n_provider(null)
	var locale_code: String = _active_locale_code(provider)
	var is_en: bool = _is_god_l10n_en(provider, {})
	var cur_abs: int = s.season_index()
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var raw_active_arcs: Array = Array(arcs_rec.get("active", []))
	var mortal_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""
	var mortal_known_n: int = s.knowledge.places.size() if (not omniscient and s.knowledge != null) else 0
	var cache_slot: String = "world_happenings_lens:" + str(lb)
	var cache_key: Array = [
		s.state_revision,
		cur_abs,
		lb,
		is_obs,
		omniscient,
		locale_code,
		mortal_loc,
		mortal_known_n,
		db.count("events"),
		db.count("auctions"),
		db.count("sects"),
		raw_active_arcs.size(),
	]
	var hit: Variant = s.cache_get(cache_slot, null)
	if hit is Dictionary and (hit as Dictionary).get("key", null) == cache_key:
		return ((hit as Dictionary)["data"] as Dictionary).duplicate(true)

	var places_tbl: Dictionary = db.table_view("places")
	var people_tbl: Dictionary = db.table_view("people")
	var sects_tbl: Dictionary = db.table_view("sects")
	var regions_tbl: Dictionary = db.table_view("regions")
	var events_tbl: Dictionary = db.table_view("events")
	var place_to_prov: Dictionary = _build_place_to_prov_index(db)
	var reg_by_holder: Dictionary = {}
	for raw_rg in regions_tbl.values():
		if raw_rg is Dictionary:
			var rg: Dictionary = raw_rg as Dictionary
			var hid: String = str(rg.get("holder", ""))
			if hid != "" and not reg_by_holder.has(hid):
				reg_by_holder[hid] = rg

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var min_abs: int = cur_abs - lb
	var hotspots: Array = []
	var seen_ids: Dictionary = {}
	var counts := {
		"total": 0,
		"arcs": 0,
		"climaxes": 0,
		"battles": 0,
		"breakthroughs": 0,
		"deaths": 0,
		"auctions": 0,
		"relics": 0,
		"divine": 0,
	}

	var build_actor_portraits := func(actor_ids: Array) -> Array:
		var ps: Array = []
		if gd == null:
			return ps
		for raw_aid in actor_ids:
			if ps.size() >= 2:
				break
			var aid: String = str(raw_aid).strip_edges()
			if aid == "" or not (people_tbl.get(aid) is Dictionary):
				continue
			var prec: Dictionary = people_tbl[aid] as Dictionary
			var psid: String = str(prec.get("sect_id", ""))
			var srec: Dictionary = sects_tbl.get(psid, {}) as Dictionary if (psid != "" and sects_tbl.get(psid) is Dictionary) else {}
			ps.append(_QCommon.portrait_fields(gd, prec, srec))
		return ps

	var resolve_place := func(pid_in: String, actor_ids: Array, sect_ids: Array) -> Dictionary:
		var pl_id: String = pid_in.strip_edges()
		if pl_id == "" and not actor_ids.is_empty():
			for raw_aid in actor_ids:
				var aid: String = str(raw_aid).strip_edges()
				if aid != "" and people_tbl.get(aid) is Dictionary:
					var lp: String = str((people_tbl[aid] as Dictionary).get("location_id", "")).strip_edges()
					if lp != "":
						pl_id = lp
						break
		if pl_id == "" and not sect_ids.is_empty():
			for raw_sid in sect_ids:
				var sid0: String = str(raw_sid).strip_edges()
				if sid0 != "" and sects_tbl.get(sid0) is Dictionary:
					var srec0: Dictionary = sects_tbl[sid0] as Dictionary
					var hq0: String = str(srec0.get("hq_place_id", srec0.get("seat_place_id", ""))).strip_edges()
					if hq0 != "":
						pl_id = hq0
						break
		var pl_name: String = ""
		var tile_v := Vector2i.ZERO
		var prov_i: int = 0
		if pl_id != "" and places_tbl.get(pl_id) is Dictionary:
			var p_rec: Dictionary = places_tbl[pl_id] as Dictionary
			pl_name = str(p_rec.get("name", pl_id))
			tile_v = _tile_vec2i(p_rec.get("tile", null))
			prov_i = int(place_to_prov.get(pl_id, 0))
		if tile_v == Vector2i.ZERO and not sect_ids.is_empty():
			for raw_sid1 in sect_ids:
				var sid1: String = str(raw_sid1).strip_edges()
				if sid1 != "" and sects_tbl.get(sid1) is Dictionary:
					var st_v: Vector2i = _sect_hq_tile(sects_tbl[sid1] as Dictionary, places_tbl, reg_by_holder)
					if st_v != Vector2i.ZERO:
						tile_v = st_v
						if pl_name == "" and reg_by_holder.has(sid1):
							pl_name = str((reg_by_holder[sid1] as Dictionary).get("name", ""))
						break
		return {"place_id": pl_id, "place_name": pl_name, "tile": tile_v, "province_id": prov_i}

	var is_place_visible_mortal := func(pl_id: String) -> bool:
		if omniscient or pl_id == "":
			return true
		var pl_v: Variant = places_tbl.get(pl_id, null)
		return pl_v is Dictionary and _QCommon.shown(s, pl_v as Dictionary)

	# 1. Active emergent NPC arcs (Stage 3-4 imminent climaxes + active arcs).
	var cfg_idx: Dictionary = _arc_config_indexes(gd)
	var variants_by_id: Dictionary = cfg_idx["variants_by_id"] as Dictionary
	var default_var_by_fam: Dictionary = cfg_idx["default_variant_by_family"] as Dictionary
	var unknown_cult_lbl: String = _l10n_t(provider, "ui.arcs.unknown_cultivator", "Unknown Cultivator")
	for raw_arc in raw_active_arcs:
		if not (raw_arc is Dictionary):
			continue
		var arc_d: Dictionary = raw_arc as Dictionary
		var arc_id: String = str(arc_d.get("arc_id", arc_d.get("id", ""))).strip_edges()
		var fam_id: String = str(arc_d.get("family", "")).strip_edges().to_lower()
		var fam_lbl: String = _arc_family_display_label(provider, fam_id)
		var vid: String = str(arc_d.get("variant_id", "")).strip_edges()
		if vid == "" and fam_id != "" and default_var_by_fam.has(fam_id):
			vid = str(default_var_by_fam[fam_id])
		var max_stg: int = 4
		if vid != "" and variants_by_id.has(vid):
			max_stg = maxi(1, int((variants_by_id[vid] as Dictionary).get("max_stage", 4)))
		var stg_i: int = clampi(int(arc_d.get("stage", 1)), 1, max_stg)
		var dedupe_k: String = ("%s:%d" % [arc_id, stg_i]) if arc_id != "" else ("idx_%d:%d" % [hotspots.size(), stg_i])
		var hid: String = "arc:" + dedupe_k
		if seen_ids.has(hid):
			continue

		var role_pairs: Array = _extract_arc_role_pairs(arc_d.get("roles", null))
		var actors: Array = []
		var redacted_pids: Dictionary = {}
		var any_visible: bool = omniscient
		var lead_a_name: String = ""
		var lead_b_name: String = ""
		var fallback_arc_pid: String = ""
		for rp_v in role_pairs:
			var rp: Dictionary = rp_v as Dictionary
			var apid: String = str(rp.get("pid", "")).strip_edges()
			var rkey: String = str(rp.get("role", "lead"))
			var prec_v: Variant = people_tbl.get(apid, null)
			var prec: Dictionary = prec_v as Dictionary if prec_v is Dictionary else {"id": apid}
			var p_visible: bool = omniscient or bool(can_see_npc_agency(s, prec).get("visible", false))
			var disp_name: String = unknown_cult_lbl
			if p_visible:
				any_visible = true
				if apid != "" and not actors.has(apid):
					actors.append(apid)
				disp_name = str(prec.get("name", apid)).strip_edges()
				if disp_name == "":
					disp_name = apid
				var pl_c: String = str(prec.get("location_id", "")).strip_edges()
				if fallback_arc_pid == "" and pl_c != "":
					fallback_arc_pid = pl_c
			elif apid != "":
				redacted_pids[apid] = true
			if rkey == "lead_a" and lead_a_name == "":
				lead_a_name = disp_name
			elif rkey == "lead_b" and lead_b_name == "":
				lead_b_name = disp_name
			elif lead_a_name == "":
				lead_a_name = disp_name
			elif lead_b_name == "":
				lead_b_name = disp_name

		if not omniscient and not any_visible:
			continue
		seen_ids[hid] = true

		var raw_arc_pl: String = str(arc_d.get("place_id", "")).strip_edges()
		if raw_arc_pl == "":
			raw_arc_pl = fallback_arc_pid
		var loc_info: Dictionary = resolve_place.call(raw_arc_pl, actors, [])
		if not omniscient and not bool(is_place_visible_mortal.call(str(loc_info["place_id"]))):
			loc_info = {"place_id": "", "place_name": "", "tile": Vector2i.ZERO, "province_id": 0}

		var is_climax: bool = stg_i >= 3
		counts["arcs"] = int(counts["arcs"]) + 1
		if is_climax:
			counts["climaxes"] = int(counts["climaxes"]) + 1

		var arc_title: String = ""
		if vid != "":
			arc_title = _resolve_provider_opt_field(provider, "npc_emergent_arcs", vid, "title")
		if arc_title == "":
			arc_title = str(arc_d.get("title", "")).strip_edges()
		if arc_title == "":
			arc_title = fam_lbl if fam_lbl != "" else arc_id

		var arc_summary: String = _resolve_arc_headline(
			provider, vid, fam_id, stg_i, max_stg, variants_by_id, lead_a_name, lead_b_name, str(loc_info["place_name"])
		)
		if arc_summary == "":
			arc_summary = str(arc_d.get("summary", "")).strip_edges()
		if arc_summary == "":
			arc_summary = _l10n_t(
				provider,
				"ui.happenings.arc_stage_summary",
				"{family} · Stage {stage}/{max}",
				{"family": fam_lbl, "stage": stg_i, "max": max_stg}
			)

		var entered_abs: int = int(arc_d.get("stage_entered_season", arc_d.get("seeded_season", -1)))
		var arc_year: int = int(arc_d.get("last_year", s.year))
		var arc_season: int = int(arc_d.get("last_season", s.season))
		if entered_abs >= 0:
			arc_year = int(entered_abs / spy)
			arc_season = posmod(entered_abs, spy)

		var arc_last_eid: String = str(arc_d.get("last_event_id", "")).strip_edges()
		if not omniscient and arc_last_eid != "" and not redacted_pids.is_empty():
			var last_ev_v: Variant = events_tbl.get(arc_last_eid, null)
			if last_ev_v is Dictionary and _event_references_any_pid(last_ev_v as Dictionary, redacted_pids):
				arc_last_eid = ""

		hotspots.append({
			"id": hid,
			"event_id": arc_last_eid,
			"dedupe_key": dedupe_k,
			"kind": "arc_climax" if is_climax else "arc_active",
			"tile": loc_info["tile"],
			"place_id": str(loc_info["place_id"]),
			"place_name": str(loc_info["place_name"]),
			"province_id": int(loc_info["province_id"]),
			"title": arc_title,
			"summary": arc_summary,
			"actor_ids": actors,
			"actor_portraits": build_actor_portraits.call(actors),
			"arc_id": arc_id,
			"arc_family": fam_id,
			"stage": stg_i,
			"weight": 100.0 if stg_i >= 4 else (85.0 if stg_i == 3 else 45.0),
			"year": arc_year,
			"season": arc_season,
			"medallion": "medallion_drama_climax" if is_climax else "medallion_world_happenings",
		})

	# 2. Active & upcoming grand auctions.
	var default_auc_title: String = _l10n_t(provider, "ui.happenings.grand_auction", "Grand Auction")
	for raw_a in db.table_view("auctions").values():
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var st_a: String = str(auc.get("status", "")).strip_edges().to_lower()
		if st_a != "open" and st_a != "active" and st_a != "bidding" and st_a != "announced":
			continue
		var aid_s: String = str(auc.get("id", "")).strip_edges()
		var hid_a: String = "auc:" + (aid_s if aid_s != "" else str(hotspots.size()))
		if seen_ids.has(hid_a):
			continue
		var loc_a: Dictionary = resolve_place.call(str(auc.get("place_id", "")), [], [str(auc.get("sect_id", ""))])
		if not omniscient and str(loc_a["place_id"]) != "" and not bool(is_place_visible_mortal.call(str(loc_a["place_id"]))):
			continue
		seen_ids[hid_a] = true
		counts["auctions"] = int(counts["auctions"]) + 1
		var auc_title: String = str(auc.get("name", auc.get("title", ""))).strip_edges()
		if auc_title == "":
			auc_title = default_auc_title
		var auc_pl_name: String = str(loc_a["place_name"]).strip_edges()
		hotspots.append({
			"id": hid_a,
			"event_id": "",
			"dedupe_key": hid_a,
			"kind": "auction",
			"tile": loc_a["tile"],
			"place_id": str(loc_a["place_id"]),
			"place_name": auc_pl_name,
			"province_id": int(loc_a["province_id"]),
			"title": auc_title,
			"summary": ("%s (%s)" % [auc_title, auc_pl_name]) if auc_pl_name != "" else auc_title,
			"actor_ids": [],
			"actor_portraits": [],
			"arc_id": "",
			"arc_family": "",
			"stage": 0,
			"weight": 68.0 if (st_a == "open" or st_a == "active" or st_a == "bidding") else 48.0,
			"year": s.year,
			"season": s.season,
			"medallion": "medallion_auction_bell",
		})

	# 3. Recent world events within lookback_seasons (zero-copy scan, explicit type sets).
	var ev_seq: int = 0
	for ev in _recent_events_ro(db, spy, min_abs):
		ev_seq += 1
		if _EventEngine.is_hidden_chronicle(ev):
			continue
		var ey: int = int(ev.get("year", 0))
		var es: int = int(ev.get("season", 0))
		var eid: String = str(ev.get("id", "")).strip_edges()
		var etype: String = str(ev.get("type", "")).strip_edges().to_lower()
		var edata: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}

		# Extract sect IDs cleanly (including sect_war events that store sect IDs inside `people`).
		var sects_e: Array = []
		for raw_s in Array(ev.get("sects", [])):
			var ss: String = str(raw_s).strip_edges()
			if ss != "" and not sects_e.has(ss):
				sects_e.append(ss)
		for raw_sd in Array(edata.get("sects", [])):
			var ssd: String = str(raw_sd).strip_edges()
			if ssd != "" and not sects_e.has(ssd):
				sects_e.append(ssd)
		var actors_e: Array = []
		for raw_p in Array(ev.get("people", [])):
			var ps: String = str(raw_p).strip_edges()
			if ps == "":
				continue
			if sects_tbl.has(ps):
				if not sects_e.has(ps):
					sects_e.append(ps)
			elif not actors_e.has(ps):
				actors_e.append(ps)
		if sects_e.is_empty():
			for sk in ["sect_id", "attacker_id", "a", "defender_id", "d"]:
				var cand_s: String = str(edata.get(sk, "")).strip_edges()
				if cand_s != "" and sects_tbl.has(cand_s) and not sects_e.has(cand_s):
					sects_e.append(cand_s)
		var pl_e: Array = Array(ev.get("places", []))
		var pl_id_e: String = str(pl_e[0]).strip_edges() if not pl_e.is_empty() else str(edata.get("place_id", "")).strip_edges()

		# Classify with explicit type sets; check deaths BEFORE breakthroughs so tribulation_death is never a breakthrough.
		var h_kind: String = ""
		var h_medallion: String = "medallion_world_happenings"
		var h_weight: float = 0.0
		var is_divine: bool = bool(edata.get("divine", false)) or etype == "divine_intervention"
		if is_divine:
			h_kind = "divine"
			h_medallion = "medallion_divine_decree"
			h_weight = 92.0
		elif _HAPPENING_BATTLE_TYPES.has(etype):
			h_kind = "battle"
			h_medallion = "medallion_battle_clash"
			h_weight = 82.0
		elif _HAPPENING_DEATH_TYPES.has(etype):
			var is_legend: bool = bool(edata.get("legend", false)) or bool(edata.get("cast", false)) or int(edata.get("realm_index", 0)) >= 2
			if not is_legend and not actors_e.is_empty() and people_tbl.get(actors_e[0]) is Dictionary:
				var dp: Dictionary = people_tbl[actors_e[0]] as Dictionary
				is_legend = (
					int(dp.get("realm_index", 0)) >= 2
					or str(dp.get("cast_key", "")).strip_edges() != ""
					or str(dp.get("sect_rank", "")) == "tong_chu"
				)
			if is_legend:
				h_kind = "legend_death"
				h_medallion = "medallion_legend_death"
				h_weight = 72.0
		elif _HAPPENING_BREAKTHROUGH_TYPES.has(etype):
			var r_idx: int = int(edata.get("realm_index", edata.get("new_realm", -1)))
			if r_idx < 0 and not actors_e.is_empty() and people_tbl.get(actors_e[0]) is Dictionary:
				r_idx = int((people_tbl[actors_e[0]] as Dictionary).get("realm_index", 0))
			if r_idx >= 2:
				h_kind = "breakthrough"
				h_medallion = "medallion_breakthrough"
				h_weight = 74.0 + float(r_idx) * 4.0
		elif _HAPPENING_RELIC_TYPES.has(etype) or str(edata.get("artifact_id", "")).strip_edges() != "" or str(edata.get("relic_id", "")).strip_edges() != "":
			h_kind = "relic"
			h_medallion = "medallion_relic_spark"
			h_weight = 66.0

		if h_kind == "":
			continue

		var loc_e: Dictionary = resolve_place.call(pl_id_e, actors_e, sects_e)
		if not omniscient:
			var pl_vis_e: bool = str(loc_e["place_id"]) != "" and bool(is_place_visible_mortal.call(str(loc_e["place_id"])))
			if h_kind in ["breakthrough", "legend_death", "relic"]:
				var any_actor_vis: bool = false
				for aid_chk in actors_e:
					var pv_chk: Variant = people_tbl.get(str(aid_chk), null)
					if pv_chk is Dictionary and bool(can_see_npc_agency(s, pv_chk as Dictionary).get("visible", false)):
						any_actor_vis = true
						break
				if not any_actor_vis and not (pl_vis_e and bool(edata.get("newsworthy", false))):
					continue
			if str(loc_e["place_id"]) != "" and not pl_vis_e:
				loc_e = {"place_id": "", "place_name": "", "tile": Vector2i.ZERO, "province_id": 0}

		var hid_e: String = eid if eid != "" else ("ev:" + str(ev_seq))
		if seen_ids.has(hid_e):
			continue
		seen_ids[hid_e] = true

		match h_kind:
			"divine":
				counts["divine"] = int(counts["divine"]) + 1
			"battle":
				counts["battles"] = int(counts["battles"]) + 1
			"breakthrough":
				counts["breakthroughs"] = int(counts["breakthroughs"]) + 1
			"legend_death":
				counts["deaths"] = int(counts["deaths"]) + 1
			"relic":
				counts["relics"] = int(counts["relics"]) + 1

		var ev_txt: String = _localize_happening_event_text_ro(db, ev, edata, provider, is_en).strip_edges()
		var ev_title: String = str(edata.get("title", edata.get("name", ""))).strip_edges()
		if ev_title == "":
			if h_kind == "battle" and sects_e.size() >= 2:
				var s1_nm: String = str((sects_tbl.get(sects_e[0], {}) as Dictionary).get("name", sects_e[0])).strip_edges()
				var s2_nm: String = str((sects_tbl.get(sects_e[1], {}) as Dictionary).get("name", sects_e[1])).strip_edges()
				if s1_nm != "" and s2_nm != "":
					ev_title = "%s vs %s" % [s1_nm, s2_nm]
			elif h_kind == "divine":
				var d_op: String = str(edata.get("op", "")).strip_edges().to_lower()
				if d_op == "" and str(edata.get("text_key", "")) == "history.sect_fallen": d_op = "shatter_sect"
				if d_op != "": ev_title = _l10n_t(provider, "ui.god.op." + d_op, _god_op_label_fallback(d_op, is_en))
				elif etype != "" and etype != "divine_intervention":
					const DIV_EV_FB := {"great_power_shift": ["Great Power Shift", "Biến Động Bá Quyền"], "ruin_formed": ["Ruin Formed", "Di Tích Hình Thành"], "sect_succession": ["Sect Succession", "Kế Vị Tông Chủ"], "sect_fallen": ["Sect Fallen", "Tông Môn Sụp Đổ"]}
					ev_title = _l10n_t(provider, "ui.happenings.ev_" + etype, str(DIV_EV_FB[etype][0 if is_en else 1]) if DIV_EV_FB.has(etype) else etype.replace("_", " ").capitalize())
			if ev_title == "":
				const KIND_FB := {
					"divine": "Divine Decree",
					"battle": "Sect Clash",
					"breakthrough": "Realm Breakthrough",
					"legend_death": "Passing of a Legend",
					"relic": "Relic Uncovered",
				}
				ev_title = _l10n_t(provider, "ui.happenings.kind_" + h_kind, str(KIND_FB.get(h_kind, h_kind.capitalize())))
		hotspots.append({
			"id": hid_e,
			"event_id": eid,
			"dedupe_key": hid_e,
			"kind": h_kind,
			"tile": loc_e["tile"],
			"place_id": str(loc_e["place_id"]),
			"place_name": str(loc_e["place_name"]),
			"province_id": int(loc_e["province_id"]),
			"title": ev_title,
			"summary": ev_txt,
			"actor_ids": actors_e,
			"actor_portraits": build_actor_portraits.call(actors_e),
			"arc_id": str(edata.get("arc_id", "")), "arc_family": str(edata.get("arc_family", "")), "stage": int(edata.get("stage", 0)),
			"event_type": etype, "sect_ids": sects_e.duplicate(), "text_key": str(edata.get("text_key", "")), "op": str(edata.get("op", "")),
			"weight": h_weight, "year": ey, "season": es, "medallion": h_medallion,
		})

	hotspots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: float = float(a.get("weight", 0.0))
		var wb: float = float(b.get("weight", 0.0))
		if absf(wa - wb) > 1e-6:
			return wa > wb
		var ta: int = int(a.get("year", 0)) * spy + int(a.get("season", 0))
		var tb: int = int(b.get("year", 0)) * spy + int(b.get("season", 0))
		if ta != tb:
			return ta > tb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	if hotspots.size() > 60:
		hotspots = hotspots.slice(0, 60)

	var prov_heat: Dictionary = {}
	for h_v in hotspots:
		var hd: Dictionary = h_v as Dictionary
		var hpid: int = int(hd.get("province_id", 0))
		if hpid > 0:
			prov_heat[hpid] = snappedf(float(prov_heat.get(hpid, 0.0)) + float(hd.get("weight", 0.0)), 0.1)

	counts["total"] = hotspots.size()
	var feed_items: Array = hotspots.slice(0, mini(30, hotspots.size()))
	var out_wh := {
		"hotspots": hotspots,
		"prov_heat": prov_heat,
		"feed_items": feed_items,
		"counts": counts,
	}
	s.cache_put(cache_slot, {"key": cache_key, "data": out_wh})
	return out_wh.duplicate(true)


## Deterministic distinct heraldic palette for sect influence mapping (high contrast + colorblind-friendly hue separation).
const _SECT_HERALDIC_PALETTE: Array[Color] = [
	Color("#C83E3B"),  # Cinnabar Crimson
	Color("#2C6E91"),  # Cerulean Ink
	Color("#D49B2A"),  # Imperial Ochre
	Color("#2F7D57"),  # Jade Pine
	Color("#7B4EA3"),  # Xuan Violet
	Color("#C86D2D"),  # Persimmon Bronze
	Color("#2F8E9B"),  # Peacock Teal
	Color("#9E3B68"),  # Plum Lacquer
	Color("#5B7F2E"),  # Bamboo Olive
	Color("#4B5DB5"),  # Indigo Slate
	Color("#B0533C"),  # Terracotta Seal
	Color("#3C8D7B"),  # Celadon Glaze
	Color("#A67C37"),  # Antique Brass
	Color("#7A4988"),  # Wisteria Silk
	Color("#2A5C6A"),  # Deep Abyss
	Color("#9C6B4E"),  # Sandalwood Umber
]


## Pure read-only, cached Sect Influence Map Lens DTO (ADR-0006, zero DB writes, zero RNG).
## Assigns deterministic heraldic colors per active sect and projects per-province territory, sect seats,
## and inter-sect diplomatic links (`"ally"`, `"rival"`, `"war"`, `"vassal"`).
static func sect_influence_lens(s: GameSession) -> Dictionary:
	var empty := {"prov_sect": {}, "seats": [], "diplo_links": []}
	if s == null or s.db == null:
		return empty
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var is_obs: bool = _is_observer_mode(s)
	var omniscient: bool = is_obs or _is_sandbox_mode(s)
	var locale_code: String = _active_locale_code(_active_l10n_provider(null))
	var cache_key: Array = [
		s.state_revision,
		is_obs,
		omniscient,
		locale_code,
		db.count("sects"),
		db.count(Provinces.TABLE),
		db.count("regions"),
	]
	var hit: Variant = s.cache_get("sect_influence_lens", null)
	if hit is Dictionary and (hit as Dictionary).get("key", null) == cache_key:
		return ((hit as Dictionary)["data"] as Dictionary).duplicate(true)

	var places_tbl: Dictionary = db.table_view("places")
	var regions_tbl: Dictionary = db.table_view("regions")
	var sects_tbl: Dictionary = db.table_view("sects")
	var prov_tbl: Dictionary = db.table_view(Provinces.TABLE)

	var active_sects: Array[Dictionary] = []
	var sect_by_id: Dictionary = {}
	for raw_s in sects_tbl.values():
		if not (raw_s is Dictionary):
			continue
		var sr: Dictionary = raw_s as Dictionary
		var sid: String = str(sr.get("id", "")).strip_edges()
		if sid == "" or str(sr.get("status", "active")) == "fallen":
			continue
		active_sects.append(sr)
		sect_by_id[sid] = sr

	var reg_by_holder: Dictionary = {}
	var region_holder_by_id: Dictionary = {}
	for raw_rg in regions_tbl.values():
		if not (raw_rg is Dictionary):
			continue
		var rg: Dictionary = raw_rg as Dictionary
		var rid: String = str(rg.get("id", ""))
		var hid: String = str(rg.get("holder", ""))
		if rid != "":
			region_holder_by_id[rid] = hid
		if hid != "" and not reg_by_holder.has(hid):
			reg_by_holder[hid] = rg

	# Deterministic color assignment by sorted sect_id.
	var sorted_sids: Array = sect_by_id.keys()
	sorted_sids.sort()
	var color_by_sect: Dictionary = {}
	var pal_n: int = _SECT_HERALDIC_PALETTE.size()
	for idx in sorted_sids.size():
		var sid_c: String = str(sorted_sids[idx])
		if idx < pal_n:
			color_by_sect[sid_c] = _SECT_HERALDIC_PALETTE[idx]
		else:
			var h_val: float = fmod(float(idx) * 0.61803398875, 1.0)
			color_by_sect[sid_c] = Color.from_hsv(h_val, 0.58, 0.72, 1.0)

	# Strength & rank computation.
	var str_map: Dictionary = {}
	if gd != null and not active_sects.is_empty():
		str_map = SectPolitics.strengths(gd, db, active_sects)
	var seat_entries: Array = []
	var tile_by_sect: Dictionary = {}
	for sr in active_sects:
		var sid: String = str(sr.get("id", ""))
		var st_v: float = float(str_map.get(sid, float(Array(sr.get("members", [])).size()) * 10.0 + float(sr.get("treasury", 0.0)) * 0.01))
		var hq_id: String = str(sr.get("hq_place_id", sr.get("seat_place_id", "")))
		var s_tile: Vector2i = _sect_hq_tile(sr, places_tbl, reg_by_holder)
		tile_by_sect[sid] = s_tile
		seat_entries.append({
			"sect_id": sid,
			"name": str(sr.get("name", sid)),
			"place_id": hq_id,
			"tile": s_tile,
			"rank": 0,
			"strength": snappedf(st_v, 0.1),
			"alignment": str(sr.get("alignment", sr.get("doctrine", "neutral"))),
			"member_count": Array(sr.get("members", [])).size(),
			"color": color_by_sect.get(sid, Color("#9C6B4E")),
		})
	seat_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["strength"]) - float(b["strength"])) > 1e-6:
			return float(a["strength"]) > float(b["strength"])
		return str(a["sect_id"]) < str(b["sect_id"])
	)
	var rank_by_sect: Dictionary = {}
	for i in seat_entries.size():
		(seat_entries[i] as Dictionary)["rank"] = i + 1
		rank_by_sect[str((seat_entries[i] as Dictionary)["sect_id"])] = i + 1

	# Map provinces -> holding sect.
	var prov_sect: Dictionary = {}
	for raw_v in prov_tbl.values():
		if not (raw_v is Dictionary):
			continue
		var v: Dictionary = raw_v as Dictionary
		var pnum: int = _parse_prov_num(v)
		if pnum <= 0:
			continue
		var sid_p: String = str(v.get("sect_id", v.get("holder", "")))
		if sid_p == "":
			var sp_id: String = str(v.get("seat_place", ""))
			if sp_id != "" and places_tbl.get(sp_id) is Dictionary:
				sid_p = str((places_tbl[sp_id] as Dictionary).get("sect_id", ""))
		if sid_p == "":
			var rid_p: String = str(v.get("region_id", ""))
			sid_p = str(region_holder_by_id.get(rid_p, ""))
		if sid_p == "" or not sect_by_id.has(sid_p):
			continue
		var sr_p: Dictionary = sect_by_id[sid_p] as Dictionary
		var lord_id: String = str(sr_p.get("lord_id", "")).strip_edges()
		prov_sect[pnum] = {
			"sect_id": sid_p,
			"sect_name": str(sr_p.get("name", sid_p)),
			"color": color_by_sect.get(sid_p, Color("#9C6B4E")),
			"is_vassal": lord_id != "",
			"lord_id": lord_id,
			"strength_rank": int(rank_by_sect.get(sid_p, 0)),
			"member_count": Array(sr_p.get("members", [])).size(),
		}

	# Diplomatic links (ally, rival, war, vassal).
	var diplo_links: Array = []
	var seen_links: Dictionary = {}
	for sr in active_sects:
		var sid: String = str(sr.get("id", ""))
		var sname: String = str(sr.get("name", sid))
		var stile: Vector2i = tile_by_sect.get(sid, Vector2i.ZERO)
		# Vassal link (lord -> vassal)
		var lord_id: String = str(sr.get("lord_id", "")).strip_edges()
		if lord_id != "" and sect_by_id.has(lord_id):
			var lk_v: String = "vassal|%s|%s" % [lord_id, sid]
			if not seen_links.has(lk_v):
				seen_links[lk_v] = true
				var lrec: Dictionary = sect_by_id[lord_id] as Dictionary
				diplo_links.append({
					"from_id": lord_id,
					"to_id": sid,
					"from_name": str(lrec.get("name", lord_id)),
					"to_name": sname,
					"from_tile": tile_by_sect.get(lord_id, Vector2i.ZERO),
					"to_tile": stile,
					"kind": "vassal",
				})
		# Wars
		for raw_w in Array(sr.get("wars", [])):
			var wid_s: String = str(raw_w).strip_edges()
			if wid_s == "" or wid_s == sid or not sect_by_id.has(wid_s):
				continue
			var pk_w: String = "war|%s|%s" % ([sid, wid_s] if sid < wid_s else [wid_s, sid])
			if not seen_links.has(pk_w):
				seen_links[pk_w] = true
				var wrec: Dictionary = sect_by_id[wid_s] as Dictionary
				diplo_links.append({
					"from_id": sid,
					"to_id": wid_s,
					"from_name": sname,
					"to_name": str(wrec.get("name", wid_s)),
					"from_tile": stile,
					"to_tile": tile_by_sect.get(wid_s, Vector2i.ZERO),
					"kind": "war",
				})
		# Allies & Rivals (from `relation` dict and/or `allies`/`rivals` arrays)
		var rel_v: Variant = sr.get("relation", null)
		if rel_v is Dictionary:
			for oid_k in (rel_v as Dictionary):
				var oid_s: String = str(oid_k).strip_edges()
				if oid_s == "" or oid_s == sid or not sect_by_id.has(oid_s):
					continue
				var rval: String = str((rel_v as Dictionary)[oid_k]).strip_edges().to_lower()
				var kind_r: String = "ally" if (rval == "ally" or rval == "allied" or rval == "pact") else ("rival" if (rval == "rival" or rval == "feud" or rval == "hostile") else "")
				if kind_r == "":
					continue
				var pk_r: String = "%s|%s|%s" % [kind_r, sid if sid < oid_s else oid_s, oid_s if sid < oid_s else sid]
				if not seen_links.has(pk_r):
					seen_links[pk_r] = true
					var orec: Dictionary = sect_by_id[oid_s] as Dictionary
					diplo_links.append({
						"from_id": sid,
						"to_id": oid_s,
						"from_name": sname,
						"to_name": str(orec.get("name", oid_s)),
						"from_tile": stile,
						"to_tile": tile_by_sect.get(oid_s, Vector2i.ZERO),
						"kind": kind_r,
					})
		for list_spec in [["allies", "ally"], ["rivals", "rival"]]:
			var lkey: String = str(list_spec[0])
			var lkind: String = str(list_spec[1])
			for raw_o in Array(sr.get(lkey, [])):
				var oid_s2: String = str(raw_o).strip_edges()
				if oid_s2 == "" or oid_s2 == sid or not sect_by_id.has(oid_s2):
					continue
				var pk_r2: String = "%s|%s|%s" % [lkind, sid if sid < oid_s2 else oid_s2, oid_s2 if sid < oid_s2 else sid]
				if not seen_links.has(pk_r2):
					seen_links[pk_r2] = true
					var orec2: Dictionary = sect_by_id[oid_s2] as Dictionary
					diplo_links.append({
						"from_id": sid,
						"to_id": oid_s2,
						"from_name": sname,
						"to_name": str(orec2.get("name", oid_s2)),
						"from_tile": stile,
						"to_tile": tile_by_sect.get(oid_s2, Vector2i.ZERO),
						"kind": lkind,
					})

	var out_si := {
		"prov_sect": prov_sect,
		"seats": seat_entries,
		"diplo_links": diplo_links,
	}
	s.cache_put("sect_influence_lens", {"key": cache_key, "data": out_si})
	return out_si.duplicate(true)


## Pure read-only, cached Realm Power Distribution Map Lens DTO (ADR-0006, single O(living) pass `< 3 ms`,
## zero DB writes, zero RNG). Projects per-province and per-seat Hóa Thần / Nguyên Anh / Kết Đan densities
## and top resident masters across the continent. Enforces Mortal Fog-of-War (`AC-NA-16`) when neither
## Observer Mode nor Sandbox Mode is active so unrevealed apex masters' locations are never leaked.
static func realm_power_lens(s: GameSession) -> Dictionary:
	var empty := {
		"provinces": {},
		"seats": [],
		"totals": {"hoa_than": 0, "nguyen_anh": 0, "ket_dan": 0, "living": 0},
	}
	if s == null or s.db == null:
		return empty
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var is_obs: bool = _is_observer_mode(s)
	var omniscient: bool = is_obs or _is_sandbox_mode(s)
	var locale_code: String = _active_locale_code(_active_l10n_provider(null))
	var mortal_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""
	var mortal_known_n: int = s.knowledge.places.size() if (not omniscient and s.knowledge != null) else 0
	var cache_key: Array = [
		s.state_revision,
		s.season_index(),
		is_obs,
		omniscient,
		locale_code,
		mortal_loc,
		mortal_known_n,
		db.count("people"),
		db.count("places"),
		db.count(Provinces.TABLE),
	]
	var hit: Variant = s.cache_get("realm_power_lens", null)
	if hit is Dictionary and (hit as Dictionary).get("key", null) == cache_key:
		return ((hit as Dictionary)["data"] as Dictionary).duplicate(true)

	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var place_to_prov: Dictionary = _build_place_to_prov_index(db)
	var realm_lbl_cache: Dictionary = {}

	var prov_acc: Dictionary = {}  # pid_int -> {hoa_than_n, nguyen_anh_n, ket_dan_n, total_cultivators, power_index, top_masters}
	var seat_acc: Dictionary = {}  # place_id -> {place_id, place_name, tile, hoa_than_n, nguyen_anh_n, ket_dan_n, power_index, top_masters}
	var tot_ht: int = 0
	var tot_na: int = 0
	var tot_kd: int = 0
	var tot_living: int = 0

	var insert_top_master := func(list: Array, entry: Dictionary) -> void:
		var score_new: int = int(entry["realm_index"]) * 16 + int(entry.get("stage", 0))
		var sz: int = list.size()
		if sz >= 3:
			var last_d: Dictionary = list[sz - 1] as Dictionary
			var score_last: int = int(last_d["realm_index"]) * 16 + int(last_d.get("stage", 0))
			if score_new <= score_last:
				return
		var pos: int = sz
		while pos > 0:
			var prev_d: Dictionary = list[pos - 1] as Dictionary
			var score_prev: int = int(prev_d["realm_index"]) * 16 + int(prev_d.get("stage", 0))
			if score_new > score_prev:
				pos -= 1
			else:
				break
		list.insert(pos, entry)
		if list.size() > 3:
			list.resize(3)

	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var loc_id: String = str(p.get("location_id", "")).strip_edges()
		if not omniscient:
			if loc_id == "":
				continue
			var pl_vis_v: Variant = places_tbl.get(loc_id, null)
			if not (pl_vis_v is Dictionary) or not _QCommon.shown(s, pl_vis_v as Dictionary):
				continue
			var at_player_loc: bool = mortal_loc != "" and loc_id == mortal_loc
			if not at_player_loc and not bool(can_see_npc_agency(s, p).get("visible", false)):
				continue
		tot_living += 1
		var ri: int = int(p.get("realm_index", 0))
		var stg: int = int(p.get("stage", 0))
		var w_pwr: float = 50.0 if ri >= 4 else (16.0 if ri == 3 else (5.0 if ri == 2 else (1.5 if ri == 1 else 0.25)))
		if ri >= 4:
			tot_ht += 1
		elif ri == 3:
			tot_na += 1
		elif ri == 2:
			tot_kd += 1

		if loc_id == "":
			continue
		var pnum: int = int(place_to_prov.get(loc_id, 0))
		var master_entry: Dictionary = {}
		if ri >= 2:
			var rlk: int = ri * 16 + stg
			var rlbl: String
			if realm_lbl_cache.has(rlk):
				rlbl = str(realm_lbl_cache[rlk])
			else:
				rlbl = gd.realm_label(ri, stg) if gd != null else ("Realm %d" % ri)
				realm_lbl_cache[rlk] = rlbl
			var psid: String = str(p.get("sect_id", ""))
			var psname: String = str((sects_tbl[psid] as Dictionary).get("name", "")) if (psid != "" and sects_tbl.get(psid) is Dictionary) else ""
			master_entry = {
				"id": str(p.get("id", "")),
				"name": str(p.get("name", "")),
				"realm_index": ri,
				"stage": stg,
				"realm_label": rlbl,
				"sect_name": psname,
			}

		if pnum > 0:
			if not prov_acc.has(pnum):
				prov_acc[pnum] = {
					"hoa_than_n": 0,
					"nguyen_anh_n": 0,
					"ket_dan_n": 0,
					"total_cultivators": 0,
					"power_index": 0.0,
					"top_masters": [],
				}
			var pa: Dictionary = prov_acc[pnum] as Dictionary
			pa["total_cultivators"] = int(pa["total_cultivators"]) + 1
			pa["power_index"] = float(pa["power_index"]) + w_pwr
			if ri >= 4:
				pa["hoa_than_n"] = int(pa["hoa_than_n"]) + 1
			elif ri == 3:
				pa["nguyen_anh_n"] = int(pa["nguyen_anh_n"]) + 1
			elif ri == 2:
				pa["ket_dan_n"] = int(pa["ket_dan_n"]) + 1
			if not master_entry.is_empty():
				insert_top_master.call(pa["top_masters"] as Array, master_entry)

		if ri >= 2 and places_tbl.get(loc_id) is Dictionary:
			if not seat_acc.has(loc_id):
				var pl_r: Dictionary = places_tbl[loc_id] as Dictionary
				seat_acc[loc_id] = {
					"place_id": loc_id,
					"place_name": str(pl_r.get("name", loc_id)),
					"tile": _tile_vec2i(pl_r.get("tile", null)),
					"hoa_than_n": 0,
					"nguyen_anh_n": 0,
					"ket_dan_n": 0,
					"_power": 0.0,
					"top_masters": [],
				}
			var sa: Dictionary = seat_acc[loc_id] as Dictionary
			sa["_power"] = float(sa["_power"]) + w_pwr
			if ri >= 4:
				sa["hoa_than_n"] = int(sa["hoa_than_n"]) + 1
			elif ri == 3:
				sa["nguyen_anh_n"] = int(sa["nguyen_anh_n"]) + 1
			elif ri == 2:
				sa["ket_dan_n"] = int(sa["ket_dan_n"]) + 1
			insert_top_master.call(sa["top_masters"] as Array, master_entry)

	for pk in prov_acc:
		(prov_acc[pk] as Dictionary)["power_index"] = snappedf(float((prov_acc[pk] as Dictionary)["power_index"]), 0.1)

	var seats_out: Array = seat_acc.values()
	seats_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa_v: float = float(a.get("_power", 0.0))
		var pb_v: float = float(b.get("_power", 0.0))
		if absf(pa_v - pb_v) > 1e-6:
			return pa_v > pb_v
		return str(a.get("place_id", "")) < str(b.get("place_id", ""))
	)
	for s_item in seats_out:
		(s_item as Dictionary).erase("_power")

	var out_rp := {
		"provinces": prov_acc,
		"seats": seats_out,
		"totals": {
			"hoa_than": tot_ht,
			"nguyen_anh": tot_na,
			"ket_dan": tot_kd,
			"living": tot_living,
		},
	}
	s.cache_put("realm_power_lens", {"key": cache_key, "data": out_rp})
	return out_rp.duplicate(true)


## Pure read-only, cached Observer World Pulse dashboard DTO (ADR-0006, `< 8 ms`, zero DB writes, zero RNG).
## Unifies live continent KPIs, curated highlights, live feed, and top 4 auto-suggested spotlights so the
## Observer World Pulse Dock and [ObserverSpotlightStrip] are rich and never empty on start.
static func observer_world_pulse(s: GameSession) -> Dictionary:
	var empty := {
		"year": 0,
		"season": 0,
		"living_count": 0,
		"active_wars_n": 0,
		"active_arcs_n": 0,
		"climax_arcs_n": 0,
		"active_auctions_n": 0,
		"trade_volume_lt": 0.0,
		"recent_breakthroughs_n": 0,
		"recent_deaths_n": 0,
		"highlights": [],
		"feed": [],
		"suggested_spotlights": [],
	}
	if s == null or s.db == null:
		return empty
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var is_obs: bool = _is_observer_mode(s)
	var omniscient: bool = is_obs or _is_sandbox_mode(s)
	var provider: Object = _active_l10n_provider(null)
	var locale_code: String = _active_locale_code(provider)
	var mortal_loc: String = str(s.player.location_id) if (not omniscient and s.player != null) else ""
	var mortal_known_n: int = s.knowledge.places.size() if (not omniscient and s.knowledge != null) else 0
	var cache_key: Array = [
		s.state_revision,
		s.season_index(),
		is_obs,
		omniscient,
		locale_code,
		mortal_loc,
		mortal_known_n,
		db.count("people"),
		db.count("events"),
		db.count("auctions"),
		db.count("sects"),
	]
	var hit: Variant = s.cache_get("observer_world_pulse", null)
	if hit is Dictionary and (hit as Dictionary).get("key", null) == cache_key:
		return ((hit as Dictionary)["data"] as Dictionary).duplicate(true)

	var wh: Dictionary = world_happenings_lens(s, 4)
	var et: Dictionary = economy_trade_lens(s)
	var dw: Dictionary = diplo_war_lens(s)
	var rp: Dictionary = realm_power_lens(s)

	var wh_counts: Dictionary = Dictionary(wh.get("counts", {}))
	var et_sum: Dictionary = Dictionary(et.get("summary", {}))
	var rp_tot: Dictionary = Dictionary(rp.get("totals", {}))
	var hotspots: Array = Array(wh.get("hotspots", []))
	var highlights: Array = hotspots.slice(0, mini(8, hotspots.size()))
	var feed: Array = _coalesce_world_feed_cascade(Array(wh.get("feed_items", [])))

	# Index active arc title & stage hook per participating cultivator for rich spotlight cards.
	var arc_title_by_pid: Dictionary = {}
	var arc_hook_by_pid: Dictionary = {}
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var people_tbl: Dictionary = db.table_view("people")
	var cfg_idx_p: Dictionary = _arc_config_indexes(gd)
	var variants_by_id_p: Dictionary = cfg_idx_p["variants_by_id"] as Dictionary
	var default_var_by_fam_p: Dictionary = cfg_idx_p["default_variant_by_family"] as Dictionary
	for raw_arc in Array(arcs_rec.get("active", [])):
		if not (raw_arc is Dictionary):
			continue
		var ad: Dictionary = raw_arc as Dictionary
		var aid_p: String = str(ad.get("arc_id", ad.get("id", ""))).strip_edges()
		var fam_s: String = str(ad.get("family", "")).strip_edges().to_lower()
		var vid_p: String = str(ad.get("variant_id", "")).strip_edges()
		if vid_p == "" and fam_s != "" and default_var_by_fam_p.has(fam_s):
			vid_p = str(default_var_by_fam_p[fam_s])
		var max_stg_p: int = 4
		if vid_p != "" and variants_by_id_p.has(vid_p):
			max_stg_p = maxi(1, int((variants_by_id_p[vid_p] as Dictionary).get("max_stage", 4)))
		var stg_p: int = clampi(int(ad.get("stage", 1)), 1, max_stg_p)
		var atitle: String = ""
		if vid_p != "":
			atitle = _resolve_provider_opt_field(provider, "npc_emergent_arcs", vid_p, "title")
		if atitle == "":
			atitle = str(ad.get("title", "")).strip_edges()
		if atitle == "":
			atitle = _arc_family_display_label(provider, fam_s)
		if atitle == "":
			atitle = aid_p
		var ahook: String = (
			_l10n_t(provider, "ui.arcs.travel_goal_climax_fmt", "{title} — Climax", {"title": atitle})
			if stg_p >= 3
			else _l10n_t(provider, "ui.arcs.travel_goal_fmt", "{title} (Stage {stage}/4)", {"title": atitle, "stage": stg_p})
		)
		for rp_v in _extract_arc_role_pairs(ad.get("roles", null)):
			var apid: String = str((rp_v as Dictionary).get("pid", "")).strip_edges()
			if apid == "" or arc_title_by_pid.has(apid):
				continue
			if not omniscient:
				var prec_a: Variant = people_tbl.get(apid, null)
				if not (prec_a is Dictionary) or not bool(can_see_npc_agency(s, prec_a as Dictionary).get("visible", false)):
					continue
			arc_title_by_pid[apid] = atitle
			arc_hook_by_pid[apid] = ahook

	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var suggested: Array = []
	var seen_spot: Dictionary = {}

	var make_spotlight := func(prec: Dictionary, fallback_reason: String = "") -> Dictionary:
		var pid_s: String = str(prec.get("id", "")).strip_edges()
		var ri: int = int(prec.get("realm_index", 0))
		var stg: int = int(prec.get("stage", 0))
		var rname: String = gd.realm_label(ri, stg) if gd != null else ("Realm %d" % ri)
		var sid_s: String = str(prec.get("sect_id", "")).strip_edges()
		var srec: Dictionary = sects_tbl.get(sid_s, {}) as Dictionary if (sid_s != "" and sects_tbl.get(sid_s) is Dictionary) else {}
		var sname: String = str(srec.get("name", ""))
		var loc_id: String = str(prec.get("location_id", "")).strip_edges()
		var pl_name: String = str((places_tbl[loc_id] as Dictionary).get("name", loc_id)) if (loc_id != "" and places_tbl.get(loc_id) is Dictionary) else ""
		var atitle_s: String = str(arc_title_by_pid.get(pid_s, ""))
		var ahook_s: String = str(arc_hook_by_pid.get(pid_s, ""))
		var goal_lbl: String = ""
		var ag_d: Dictionary = _build_agency_readout(s, prec)
		if not ag_d.is_empty():
			goal_lbl = str(ag_d.get("goal_label", ag_d.get("goal_title", ag_d.get("short_label", "")))).strip_edges()
			if goal_lbl == "":
				var tr_v: Variant = ag_d.get("travel", null)
				if tr_v is Dictionary and bool((tr_v as Dictionary).get("active", false)):
					var dest_nm: String = str((tr_v as Dictionary).get("dest_name", "")).strip_edges()
					if dest_nm != "":
						goal_lbl = _l10n_t(provider, "ui.spotlight.traveling_to", "Traveling to {place}", {"place": dest_nm})
		if goal_lbl == "" and ahook_s != "":
			goal_lbl = ahook_s
		if goal_lbl == "" and fallback_reason.strip_edges() != "":
			goal_lbl = fallback_reason.strip_edges()
		if goal_lbl == "":
			goal_lbl = str(prec.get("goal", "")).strip_edges()
		if goal_lbl == "":
			if str(prec.get("sect_rank", "")) == "tong_chu" and sname != "":
				goal_lbl = _l10n_t(provider, "ui.spotlight.hook_sect_leader", "Leading {sect}", {"sect": sname})
			elif ri >= 3:
				goal_lbl = _l10n_t(provider, "ui.spotlight.hook_apex_cultivation", "Secluded Cultivation")
			else:
				goal_lbl = _l10n_t(provider, "ui.spotlight.hook_wandering_dao", "Seeking the Dao")
		var is_live_pl: bool = s.player != null and pid_s == str(s.player.id)
		var pwr_d: Dictionary = _person_rating_and_power_ro(s, prec, is_live_pl)
		var pwr_v: float = float(pwr_d.get("power", prec.get("power", 0.0)))
		if pwr_v <= 0.0:
			pwr_v = float(prec.get("power", (ri + 1) * 1000.0 + stg * 150.0))
		return {
			"id": pid_s,
			"pid": pid_s,
			"name": str(prec.get("name", pid_s)),
			"realm_name": rname,
			"realm_label": rname,
			"realm_index": ri,
			"sect_name": sname,
			"place_id": loc_id,
			"place_name": pl_name,
			"goal_label": goal_lbl,
			"drama_status": ahook_s,
			"arc_title": atitle_s,
			"age": int(float(prec.get("age", 0.0))),
			"power": snappedf(pwr_v, 0.1),
			"alive": true,
			"portrait": _QCommon.portrait_fields(gd, prec, srec) if gd != null else {},
		}

	# Prefer ones_to_watch candidates first (already ranked across prodigies, arc_leads, relics, successors).
	for raw_otw in ones_to_watch(s, 12):
		if suggested.size() >= 4:
			break
		if not (raw_otw is Dictionary):
			continue
		var od: Dictionary = raw_otw as Dictionary
		var opid: String = str(od.get("pid", od.get("id", ""))).strip_edges()
		if opid == "" or seen_spot.has(opid):
			continue
		var prec: Dictionary = db.peek_record("people", opid)
		if prec.is_empty() or not bool(prec.get("alive", true)) or bool(prec.get("is_beast", false)):
			continue
		seen_spot[opid] = true
		suggested.append(make_spotlight.call(prec, str(od.get("reason", ""))))

	# Fallback to highest-realm living cultivators if fewer than 4 spotlights were found.
	if suggested.size() < 4:
		var top_liv: Array = []
		for raw_p in db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			var pid_f: String = str(p.get("id", "")).strip_edges()
			if pid_f == "" or seen_spot.has(pid_f) or not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
				continue
			top_liv.append(p)
		top_liv.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra: int = int(a.get("realm_index", 0))
			var rb: int = int(b.get("realm_index", 0))
			if ra != rb:
				return ra > rb
			var sa: int = int(a.get("stage", 0))
			var sb: int = int(b.get("stage", 0))
			if sa != sb:
				return sa > sb
			return str(a.get("id", "")) < str(b.get("id", ""))
		)
		for p_f in top_liv:
			if suggested.size() >= 4:
				break
			var pid_f2: String = str((p_f as Dictionary).get("id", ""))
			seen_spot[pid_f2] = true
			suggested.append(make_spotlight.call(p_f as Dictionary, ""))

	var out_pulse := {
		"year": s.year,
		"season": s.season,
		"living_count": int(rp_tot.get("living", 0)),
		"active_wars_n": Array(dw.get("active_wars", [])).size(),
		"active_arcs_n": int(wh_counts.get("arcs", 0)),
		"climax_arcs_n": int(wh_counts.get("climaxes", 0)),
		"active_auctions_n": int(wh_counts.get("auctions", 0)),
		"trade_volume_lt": float(et_sum.get("total_flow_lt", 0.0)),
		"recent_breakthroughs_n": int(wh_counts.get("breakthroughs", 0)),
		"recent_deaths_n": int(wh_counts.get("deaths", 0)),
		"highlights": highlights,
		"feed": feed,
		"suggested_spotlights": suggested,
	}
	s.cache_put("observer_world_pulse", {"key": cache_key, "data": out_pulse})
	return out_pulse.duplicate(true)


static func _is_sect_fall_cascade_item(item: Dictionary) -> bool:
	var ev_type: String = str(item.get("event_type", "")).strip_edges().to_lower()
	if ev_type in ["sect_fallen", "ruin_formed", "great_power_shift"] or (ev_type == "divine_intervention" and str(item.get("op", "")).strip_edges().to_lower() == "shatter_sect") or str(item.get("text_key", "")).strip_edges().to_lower() == "history.sect_fallen": return true
	var sum_f: String = TextNorm.fold(str(item.get("summary", "")))
	return sum_f.contains("shattered into permanent ruin") or sum_f.contains("collapsed and fell into ruin") or sum_f.contains("vanished from active politics") or sum_f.contains("cham dut ton tai") or sum_f.contains("di tich the luong") or sum_f.contains("diet vong")

static func _coalesce_world_feed_cascade(raw_feed: Array) -> Array:
	var out: Array = []; var group_idx: Dictionary = {}
	for raw in raw_feed:
		if not (raw is Dictionary): continue
		var item: Dictionary = (raw as Dictionary).duplicate(true)
		if _is_sect_fall_cascade_item(item):
			var yr: int = int(item.get("year", 0)); var sn: int = int(item.get("season", 0)); var g_key: String = ""; var sids: Array = Array(item.get("sect_ids", []))
			if not sids.is_empty() and str(sids[0]).strip_edges() != "": g_key = "%d:%d:sect:%s" % [yr, sn, str(sids[0]).strip_edges()]
			elif str(item.get("place_id", "")).strip_edges() != "": g_key = "%d:%d:place:%s" % [yr, sn, str(item.get("place_id", "")).strip_edges()]
			elif str(item.get("place_name", "")).strip_edges() != "": g_key = "%d:%d:pn:%s" % [yr, sn, TextNorm.fold(str(item.get("place_name", "")))]
			if g_key != "":
				if group_idx.has(g_key): var kept: Dictionary = out[int(group_idx[g_key])] as Dictionary; kept["ripple_count"] = int(kept.get("ripple_count", 0)) + 1; continue
				group_idx[g_key] = out.size(); item["ripple_count"] = int(item.get("ripple_count", 0))
		out.append(item)
	return out


## Pure-peek Qi Density / Danger map lens projection (`Codex #05`, ADR-0006): returns ambient Qi,
## danger tiers, and active Beast Tide modifiers per visible place and region cleanly without UI
## touching `session.db` or `session.knowledge`. Zero DB writes and zero RNG draws.
static func qi_danger_lens(s: GameSession) -> Dictionary:
	if s == null or s.db == null:
		return {
			"season": 0,
			"regions": [],
			"regions_by_grid": {},
			"beast_tides_by_grid": {},
			"beast_tides_by_region": {},
			"places": [],
			"qi_by_continent_place": {},
			"danger_by_continent_place": {},
		}
	var db: WorldDB = s.db
	var now_s: int = s.season_index()
	var reg_rows: Array = []
	var reg_by_grid: Dictionary = {}
	var bt_by_grid: Dictionary = {}
	var bt_by_region: Dictionary = {}
	for raw_rg in regions(s):
		if not (raw_rg is Dictionary):
			continue
		var rgd: Dictionary = (raw_rg as Dictionary).duplicate(true)
		var gid: int = int(rgd.get("grid_id", 0))
		var rid: String = str(rgd.get("id", ""))
		var bt: Dictionary = (
			EvergreenWorldCycles.beast_tide_modifiers_for_region(db, rid, now_s).duplicate(true)
			if rid != ""
			else {"active": false}
		)
		var bt_on: bool = bool(bt.get("active", false))
		rgd["beast_tide_active"] = bt_on
		rgd["beast_tide"] = bt
		reg_rows.append(rgd)
		reg_by_grid[gid] = rgd
		if bt_on:
			var bt_entry: Dictionary = bt.duplicate(true)
			bt_entry["region_id"] = rid
			bt_entry["region_name"] = str(rgd.get("name", rid))
			bt_entry["grid_id"] = gid
			bt_entry["centre"] = Array(rgd.get("centre", [])).duplicate()
			bt_by_grid[gid] = bt_entry
			bt_by_region[rid] = bt_entry

	var places_out: Array = []
	var qi_by_cid: Dictionary = {}
	var danger_by_cid: Dictionary = {}
	for raw_p in known_places(s):
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		var cid: int = int(pd.get("continent_id", -1))
		var p_rec: Dictionary = db.peek_record("places", pid) if pid != "" else {}
		var qi_v: float = (
			LandQi.effective_base_density(p_rec)
			if not p_rec.is_empty()
			else float(pd.get("land_match", 1.0))
		)
		var base_d: int = int(pd.get("danger", 1))
		var rid_p: String = str(p_rec.get("region_id", pd.get("region_id", "")))
		var bt_p: Dictionary = Dictionary(bt_by_region.get(rid_p, {}))
		var has_bt: bool = bool(bt_p.get("active", false))
		var eff_d: int = base_d + (int(bt_p.get("danger_bonus", 1)) if has_bt else 0)
		if cid >= 0:
			qi_by_cid[cid] = qi_v
			danger_by_cid[cid] = base_d
		places_out.append(
			{
				"id": pid,
				"name": str(pd.get("name", pid)),
				"continent_id": cid,
				"region_id": rid_p,
				"tile": pd.get("tile", []),
				"qi_density": qi_v,
				"density": qi_v,
				"density_base": float(pd.get("density_base", qi_v)),
				"qi_mult_divine": LandQi.divine_mult(p_rec) if not p_rec.is_empty() else float(pd.get("qi_mult_divine", 1.0)),
				"danger": base_d,
				"effective_danger": eff_d,
				"beast_tide_active": has_bt,
				"beast_tide_hazard_mult": float(bt_p.get("hazard_mult", 1.0)) if has_bt else 1.0,
			}
		)

	return (
		{
			"season": now_s,
			"regions": reg_rows,
			"regions_by_grid": reg_by_grid,
			"beast_tides_by_grid": bt_by_grid,
			"beast_tides_by_region": bt_by_region,
			"places": places_out,
			"qi_by_continent_place": qi_by_cid,
			"danger_by_continent_place": danger_by_cid,
		}
		. duplicate(true)
	)


## Pure-peek regional Discovery Clues view for `PlacesPanel` (`Codex #05`, ADR-0006): returns active
## and debunked regional clues, local contacts, corroborate/discard eligibility, and
## `has_searchable_clues_in_region` without UI touching `session.db`, `session.knowledge`, or `session.player`.
static func discovery_clues_view(s: GameSession) -> Dictionary:
	if s == null or s.db == null or s.player == null:
		return {
			"here_id": "",
			"here_region_id": "",
			"clues": [],
			"active_clues": [],
			"debunked_clues": [],
			"contacts": [],
			"has_searchable_clues_in_region": false,
		}
	var db: WorldDB = s.db
	var c: Character = s.player
	var gd: GameData = s.gd
	var here_id: String = c.location_id
	var here_rec: Dictionary = db.peek_record("places", here_id) if here_id != "" else {}
	var here_reg: String = str(here_rec.get("region_id", ""))
	var scfg: Dictionary = Dictionary(gd.session().get("discovery", {})) if gd != null else {}
	var hostile_thresh: int = int(scfg.get("corroborate_hostile_threshold", Discovery.CORROBORATE_HOSTILE_THRESHOLD))
	var friendly_thresh: int = int(scfg.get("corroborate_friendly_threshold", Discovery.CORROBORATE_FRIENDLY_THRESHOLD))
	var default_lt_cost: int = int(scfg.get("corroborate_lt_cost", Discovery.CORROBORATE_LT_COST))
	var season_cost: float = maxf(0.0, float(scfg.get("corroborate_season_cost", Discovery.CORROBORATE_SEASON_COST)))
	var certain_witnesses: int = maxi(1, int(scfg.get("corroborate_certain_witnesses", Discovery.CORROBORATE_CERTAIN_WITNESSES)))

	var contacts: Array = []
	var seen_contacts: Dictionary = {}
	if here_id != "":
		for raw_p in people_at(s, here_id):
			if not (raw_p is Dictionary):
				continue
			var pd: Dictionary = raw_p as Dictionary
			var pid: String = str(pd.get("id", ""))
			if pid == "" or seen_contacts.has(pid):
				continue
			seen_contacts[pid] = true
			var npc_rec: Dictionary = db.peek_record("people", pid)
			var att_i: int = int(pd.get("attitude", npc_rec.get("attitude", 0)))
			var acc_info: Dictionary = Discovery.corroborate_accuracy(db, c, npc_rec, scfg)
			var p_acc: float = float(acc_info.get("p_acc", Discovery.CORROBORATE_ACCURACY_MIN))
			var is_certain_tie: bool = bool(acc_info.get("is_certain_tie", false))
			var pin_kinds: Array = Array(acc_info.get("pin_kinds", [])).duplicate()
			var favor_free: bool = att_i >= friendly_thresh
			var quoted_lt: int = 0 if favor_free else default_lt_cost
			var is_hostile: bool = att_i <= hostile_thresh
			var affordable: bool = favor_free or c.linh_thach >= quoted_lt
			var unavail_r: String = (
				"contact_hostile"
				if is_hostile
				else ("insufficient_stones" if not affordable else "")
			)
			var can_ask_contact: bool = unavail_r == ""
			contacts.append(
				{
					"id": pid,
					"name": str(pd.get("name", pid)),
					"attitude": att_i,
					"region_id": here_reg,
					"at_here": true,
					"favor_free": favor_free,
					"quoted_cost_lt": quoted_lt,
					"corroborate_cost_lt": quoted_lt,
					"season_cost": season_cost,
					"accuracy": p_acc,
					"accuracy_pct": snappedf(p_acc * 100.0, 0.1),
					"is_certain_tie": is_certain_tie,
					"pin_kinds": pin_kinds,
					"unavailable_reason": unavail_r,
					"can_corroborate": can_ask_contact,
				}
			)
	contacts.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.can_corroborate) != bool(b.can_corroborate):
				return bool(a.can_corroborate)
			if bool(a.is_certain_tie) != bool(b.is_certain_tie):
				return bool(a.is_certain_tie)
			if bool(a.favor_free) != bool(b.favor_free):
				return bool(a.favor_free)
			if int(a.attitude) != int(b.attitude):
				return int(a.attitude) > int(b.attitude)
			return str(a.id) < str(b.id)
	)

	var entries: Array = []
	var active_clues: Array = []
	var debunked_clues: Array = []
	if s.knowledge != null and not s.knowledge.clues.is_empty():
		var meta_rec: Dictionary = db.peek_record("world", "w_meta")
		var led: Dictionary = Dictionary(meta_rec.get("ledger", {})) if meta_rec.get("ledger", null) is Dictionary else {}
		for raw_c in s.knowledge.clues:
			if not (raw_c is Dictionary):
				continue
			var cl: Dictionary = raw_c as Dictionary
			var slot_s: String = str(cl.get("slot", ""))
			var reg_id: String = str(cl.get("region", ""))
			var cid: String = str(cl.get("id", ""))
			if cid == "":
				cid = "%s|%s" % [slot_s, reg_id]
			var roll: Dictionary = Dictionary(led.get(slot_s, {})) if led.get(slot_s, null) is Dictionary else {}
			var reg_rec: Dictionary = db.peek_record("regions", reg_id) if reg_id != "" else {}
			var is_debunked: bool = bool(cl.get("debunked", false))
			var is_certain: bool = bool(cl.get("corroborated_certain", false))
			var is_hard_debunked: bool = (
				is_debunked
				and (
					is_certain
					or str(cl.get("debunked_reason", "")) == "search_exhausted"
					or str(cl.get("debunked_reason", "")) == "corroborated_false"
				)
			)
			var is_found: bool = s.knowledge.found.has(slot_s)
			var corrob_state: String = str(cl.get("corroborated", ""))
			var already_verified: bool = corrob_state == "verified" and is_certain
			var by_ids: Array = []
			for raw_bid in Array(cl.get("corroborated_by_ids", [])):
				var bs: String = str(raw_bid)
				if bs != "" and not by_ids.has(bs):
					by_ids.append(bs)
			var legacy_by: String = str(cl.get("corroborated_by", ""))
			if legacy_by != "" and not by_ids.has(legacy_by):
				by_ids.append(legacy_by)
			var in_clue_reg: bool = (here_reg != "" and reg_id == here_reg) or (reg_id == "" and here_id != "")
			var rem_season_time: float = maxf(0.0, 1.0 - float(s.season_time_used))
			var has_season_time: bool = season_cost <= 1e-9 or rem_season_time + 1e-9 >= season_cost
			var clue_block_reason: String = ""
			if is_hard_debunked:
				clue_block_reason = "already_debunked"
			elif is_found:
				clue_block_reason = "already_found"
			elif already_verified:
				clue_block_reason = "already_verified"
			elif not in_clue_reg:
				clue_block_reason = "not_in_clue_region"
			elif not has_season_time:
				clue_block_reason = "insufficient_season_time"
			var elig_contacts: Array = []
			var contact_quotes: Array = []
			var first_contact_unavail: String = ""
			var best_quote: Dictionary = {}
			for raw_ct in contacts:
				var ct: Dictionary = raw_ct as Dictionary
				var ctid: String = str(ct.get("id", ""))
				var ct_unavail: String = clue_block_reason
				if ct_unavail == "":
					if by_ids.has(ctid):
						ct_unavail = "repeat_witness"
					elif str(ct.get("unavailable_reason", "")) != "":
						ct_unavail = str(ct.get("unavailable_reason", ""))
				var cert_reason: String = ""
				var ct_acc_pct: float = float(ct.get("accuracy_pct", 62.0))
				if bool(ct.get("is_certain_tie", false)):
					var pks: PackedStringArray = PackedStringArray()
					for pk in Array(ct.get("pin_kinds", [])):
						pks.append(str(pk))
					cert_reason = "trusted_tie:%s" % ",".join(pks) if not pks.is_empty() else "trusted_tie"
					ct_acc_pct = 100.0
				elif by_ids.size() + 1 >= certain_witnesses and not by_ids.has(ctid):
					cert_reason = "second_local_witness"
					ct_acc_pct = 100.0
				var is_elig: bool = ct_unavail == ""
				var cq := {
					"id": ctid,
					"name": str(ct.get("name", ctid)),
					"attitude": int(ct.get("attitude", 0)),
					"favor_free": bool(ct.get("favor_free", false)),
					"quoted_cost_lt": int(ct.get("quoted_cost_lt", default_lt_cost)),
					"season_cost": season_cost,
					"accuracy_pct": ct_acc_pct,
					"single_witness_accuracy_pct": float(ct.get("accuracy_pct", 62.0)),
					"is_certain_tie": bool(ct.get("is_certain_tie", false)),
					"certainty_reason": cert_reason,
					"eligible": is_elig,
					"unavailable_reason": ct_unavail,
				}
				contact_quotes.append(cq)
				if is_elig:
					elig_contacts.append(ctid)
					if best_quote.is_empty():
						best_quote = cq
				elif first_contact_unavail == "":
					first_contact_unavail = ct_unavail
			var clue_unavail: String = ""
			if elig_contacts.is_empty():
				clue_unavail = (
					clue_block_reason
					if clue_block_reason != ""
					else ("no_contacts_here" if contacts.is_empty() else first_contact_unavail)
				)
			var row := {
				"id": cid,
				"slot": slot_s,
				"kind": str(cl.get("kind", "rumour")),
				"region_id": reg_id,
				"region_name": str(reg_rec.get("name", reg_id)),
				"target_words": Discovery._kind_words(str(roll.get("kind", ""))),
				"quality": float(cl.get("quality", 0.0)),
				"searches_done": int(cl.get("searches_done", 0)),
				"cumulative_coverage": float(cl.get("cumulative_coverage", 0.0)),
				"debunked": is_debunked,
				"hard_debunked": is_hard_debunked,
				"corroborated": corrob_state,
				"corroborated_certain": is_certain,
				"corroborated_by_ids": by_ids,
				"found": is_found,
				"active": not is_debunked and not is_found,
				"in_current_region": in_clue_reg,
				"can_corroborate": not elig_contacts.is_empty(),
				"eligible_contact_ids": elig_contacts,
				"contact_quotes": contact_quotes,
				"best_contact_id": str(best_quote.get("id", "")),
				"quoted_cost_lt": int(best_quote.get("quoted_cost_lt", default_lt_cost)) if not best_quote.is_empty() else default_lt_cost,
				"season_cost": season_cost,
				"accuracy_pct": float(best_quote.get("accuracy_pct", 0.0)) if not best_quote.is_empty() else 0.0,
				"certainty_reason": str(best_quote.get("certainty_reason", "")) if not best_quote.is_empty() else "",
				"unavailable_reason": clue_unavail,
				"can_discard": true,
			}
			entries.append(row)
			if is_debunked:
				debunked_clues.append(row.duplicate(true))
			elif not is_found:
				active_clues.append(row.duplicate(true))

	return (
		{
			"here_id": here_id,
			"here_region_id": here_reg,
			"clues": entries,
			"active_clues": active_clues,
			"debunked_clues": debunked_clues,
			"contacts": contacts,
			"has_searchable_clues_in_region": has_clues_in_current_region(s),
		}
		. duplicate(true)
	)


## Pure-peek Fastest vs Safest Roads travel comparison for `PlacesPanel` (`Codex #05`, ADR-0006):
## compares `Travel.estimate_journey_risk(...)` with `safe_roads = false` vs `true`, forwarding active
## session travel utility talismans (`suc_dia` / `an_than`) cleanly. Zero DB writes and zero RNG draws.
static func places_travel_comparison(s: GameSession, dest_id: String) -> Dictionary:
	if s == null or s.db == null or s.player == null or s.gd == null or dest_id == "":
		return {
			"ok": false,
			"from_id": "",
			"dest_id": dest_id,
			"fastest": {},
			"safest": {},
			"seasons_delta": 0.0,
			"risk_delta": 0.0,
			"active_talismans": {"use_suc_dia": false, "use_an_than": false},
			"held_talismans": {"suc_dia": 0, "an_than": 0},
			"talisman_effects": {},
		}
	var c: Character = s.player
	var from_id: String = c.location_id
	var held_sd: int = Talismans.owned_talisman_qty(s.db, c.id, "suc_dia")
	var held_at: int = Talismans.owned_talisman_qty(s.db, c.id, "an_than")
	var t_toggles: Dictionary = s._travel_talisman_toggles if s._travel_talisman_toggles is Dictionary else {}
	var use_sd: bool = bool(t_toggles.get("use_suc_dia", false)) and held_sd > 0
	var use_at: bool = bool(t_toggles.get("use_an_than", false)) and held_at > 0
	if from_id == "" or from_id == dest_id:
		return {
			"ok": false,
			"from_id": from_id,
			"dest_id": dest_id,
			"fastest": {},
			"safest": {},
			"seasons_delta": 0.0,
			"risk_delta": 0.0,
			"active_talismans": {"use_suc_dia": use_sd, "use_an_than": use_at},
			"held_talismans": {"suc_dia": held_sd, "an_than": held_at},
			"talisman_effects": {},
		}
	var sh: StatSheet = s.sheet()
	var now_s: int = s.season_index()
	var fast_opts := {
		"safe_roads": false,
		"use_suc_dia": use_sd,
		"use_an_than": use_at,
		"current_abs_season": now_s,
	}
	var safe_opts := {
		"safe_roads": true,
		"use_suc_dia": use_sd,
		"use_an_than": use_at,
		"current_abs_season": now_s,
	}
	var est_fast: Dictionary = Travel.estimate_journey_risk(
		s.db, c, from_id, dest_id, "ground", fast_opts, s.gd, sh, s.knowledge, s.season_time_used
	)
	var est_safe: Dictionary = Travel.estimate_journey_risk(
		s.db, c, from_id, dest_id, "ground", safe_opts, s.gd, sh, s.knowledge, s.season_time_used
	)
	var tal_effects := {
		"use_suc_dia": use_sd,
		"use_an_than": use_at,
		"fastest_seasons_saved": float(est_fast.get("seasons_saved", 0.0)),
		"safest_seasons_saved": float(est_safe.get("seasons_saved", 0.0)),
		"fastest_risk_reduction": 0.0,
		"safest_risk_reduction": 0.0,
	}
	if use_sd or use_at:
		var base_fast: Dictionary = Travel.estimate_journey_risk(
			s.db, c, from_id, dest_id, "ground", {"safe_roads": false, "current_abs_season": now_s}, s.gd, sh, s.knowledge, s.season_time_used
		)
		var base_safe: Dictionary = Travel.estimate_journey_risk(
			s.db, c, from_id, dest_id, "ground", {"safe_roads": true, "current_abs_season": now_s}, s.gd, sh, s.knowledge, s.season_time_used
		)
		if bool(base_fast.get("ok", false)) and bool(est_fast.get("ok", false)):
			tal_effects["fastest_risk_reduction"] = maxf(
				0.0, float(base_fast.get("encounter_chance", 0.0)) - float(est_fast.get("encounter_chance", 0.0))
			)
		if bool(base_safe.get("ok", false)) and bool(est_safe.get("ok", false)):
			tal_effects["safest_risk_reduction"] = maxf(
				0.0, float(base_safe.get("encounter_chance", 0.0)) - float(est_safe.get("encounter_chance", 0.0))
			)
	var fast_ok: bool = bool(est_fast.get("ok", false))
	var safe_ok: bool = bool(est_safe.get("ok", false))
	return (
		{
			"ok": fast_ok or safe_ok,
			"from_id": from_id,
			"dest_id": dest_id,
			"fastest": est_fast,
			"safest": est_safe,
			"seasons_delta": (float(est_safe.get("seasons", 0.0)) - float(est_fast.get("seasons", 0.0))) if (fast_ok and safe_ok) else 0.0,
			"risk_delta": (float(est_safe.get("encounter_chance", 0.0)) - float(est_fast.get("encounter_chance", 0.0))) if (fast_ok and safe_ok) else 0.0,
			"active_talismans": {"use_suc_dia": use_sd, "use_an_than": use_at},
			"held_talismans": {"suc_dia": held_sd, "an_than": held_at},
			"talisman_effects": tal_effects,
		}
		. duplicate(true)
	)


## Pure-peek copy of the effective stepped-retreat wake preferences (`Codex #05`, ADR-0006).
static func retreat_wake_prefs(s: GameSession) -> Dictionary:
	if s == null:
		return {}
	var out: Dictionary = GameSession.DEFAULT_RETREAT_WAKE_PREFS.duplicate(true)
	if s.retreat_wake_prefs is Dictionary:
		for k in s.retreat_wake_prefs:
			out[str(k)] = bool(s.retreat_wake_prefs[k])
	return out


## Pure-peek Sect Enforcement Hall warning / expulsion / atonement projection (`Codex #05`, ADR-0006),
## replacing direct `session.sect_members` & `session.db` reads in `MapWindowRouter`.
static func sect_enforcement_view(s: GameSession, sect_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.db == null:
		return {}
	var sid: String = sect_id.strip_edges()
	if sid == "":
		sid = s.player.sect_id
	if sid == "":
		return {}
	var mrec: Dictionary = s.db.peek_record(SectMembers.TABLE, "%s:%s" % [sid, s.player.id])
	var has_warn: bool = bool(mrec.get("enforcement_warning", false))
	var is_exp_rec: bool = bool(mrec.get("expelled_from_sect", false))
	if not is_exp_rec and not has_warn:
		return {}
	var enf: Dictionary = (
		s.sect_members.atonement_info(s.player, sid, s.season_index())
		if (s.sect_members != null and is_exp_rec)
		else {"expelled": false, "can_atone": false, "cooldown_left": 0, "stone_cost": 0}
	)
	var is_exp: bool = bool(enf.get("expelled", false)) or is_exp_rec
	var out: Dictionary = enf.duplicate(true)
	out["sect_id"] = sid
	out["expelled"] = is_exp
	out["warning"] = has_warn and not is_exp
	out["enforcement_warning"] = has_warn
	out["status"] = "expelled" if is_exp else "warning"
	return out


## Pure-peek Way effect `not_run` / `out_of_fight_live` lookup (`Codex #13`, `Opus P3-1`, ADR-0006):
## scans `combat_effects.json` via `s.gd` and returns `effect_name -> {not_run, out_of_fight_live}`,
## marking implemented out-of-combat Way effects from `DaoWay.GDSCRIPT_HANDLED_EFFECTS`
## (`Innate Understanding`, `The Avatar Walks`, `Every Move Was Planned`) as `out_of_fight_live = true`
## and `not_run = false` so UI never mislabels live out-of-fight Way effects as "not yet active".
static func way_effect_not_run_map(s: GameSession) -> Dictionary:
	if s == null or s.gd == null or s.gd.registry == null:
		return {}
	var cached: Variant = s._read_cache.get("way_effect_not_run_map", null)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var out: Dictionary = {}
	if s.gd.registry.has_file("combat_effects"):
		var ef_map: Variant = s.gd.file("combat_effects").get("effects", {})
		if ef_map is Dictionary:
			for ek in ef_map as Dictionary:
				var eff_name: String = str(ek)
				var is_live_gd: bool = DaoWay.GDSCRIPT_HANDLED_EFFECTS.has(eff_name)
				var ev: Variant = (ef_map as Dictionary)[ek]
				var raw_nr: bool = false
				if ev is Dictionary:
					var nr_v: Variant = (ev as Dictionary).get("not_run", false)
					if nr_v is bool:
						raw_nr = nr_v as bool
					elif nr_v is String:
						var nrs: String = (nr_v as String).strip_edges().to_lower()
						raw_nr = nrs != "" and nrs != "false" and nrs != "0"
					elif nr_v is int:
						raw_nr = int(nr_v) != 0
				if is_live_gd:
					out[eff_name] = {"not_run": false, "out_of_fight_live": true}
				elif raw_nr:
					out[eff_name] = {"not_run": true, "out_of_fight_live": false}
	for live_k in DaoWay.GDSCRIPT_HANDLED_EFFECTS:
		var live_name: String = str(live_k)
		if not out.has(live_name):
			out[live_name] = {"not_run": false, "out_of_fight_live": true}
	s.cache_put("way_effect_not_run_map", out.duplicate(true))
	return out


## Pure-peek wrapper around `DaoDoTree.preview_respec_subtree` (`Codex #05`, ADR-0006) so UI never
## accesses `session.tree` directly. Zero DB writes and zero RNG draws.
static func preview_respec_subtree(s: GameSession, node_id: int) -> Dictionary:
	if s == null or s.tree == null or s.player == null or s.gd == null:
		return {"ok": false, "reason": "No session available.", "reason_code": "no_session", "cost_lt": 0}
	return s.tree.preview_respec_subtree(s.player, node_id, s.gd).duplicate(true)


## Pure-peek data-driven Pinnacle Ascension readiness check (`Opus P3-3`, `Codex #05`, ADR-0006):
## reads `TribulationRules.ascension_step(s.gd).required_level` (never hardcodes Lv 110) and returns
## `{ready, level, required_level, can_open}` without UI touching `session.player`.
static func is_pinnacle_ascension_ready(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"ready": false, "level": 0, "required_level": 0, "can_open": false}
	var step: Dictionary = TribulationRules.ascension_step(s.gd)
	var req_lvl: int = int(step.get("required_level", s.gd.ladder().level_cap))
	var cur_lvl: int = int(s.player.level)
	var ready: bool = TribulationRules.can_attempt_ascension(s.player, s.gd)
	var ended: bool = (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
	)
	var can_open: bool = ready and not ended and not s.has_pending_event() and not s.has_pending_mercy()
	return {
		"ready": ready,
		"level": cur_lvl,
		"required_level": req_lvl,
		"can_open": can_open,
	}


## Unified pure read-only Breakthrough Attempt Quote (`T1-07`, `Codex P1-04`, `P1-06`, ADR-0006):
## shared single source of truth for Advisor, CharacterWindow, and TribulationScreen.
## Accepts `opts := {pill_id, use_talisman, burn_life, force_bare, protector_id}` and returns a
## deep-copied quote (with `breakdown` converted to `breakdown_dict` / Breakdown object preserved).
static func breakthrough_attempt_quote(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var raw: Dictionary = Advisor.breakthrough_attempt_quote(s, opts)
	var out: Dictionary = {}
	for k in raw:
		var v: Variant = raw[k]
		if v is Dictionary:
			out[k] = (v as Dictionary).duplicate(true)
		elif v is Array:
			out[k] = (v as Array).duplicate(true)
		else:
			out[k] = v
	return out


## Pure read-only Reference Dummy Sample Spar (`T2-02`, Council D4d 6-0, ADR-0006):
## runs a deterministic, zero-mutation fight against the realm's `"typical"` or `"top_end"` Reference
## Dummy (`FighterCompiler.from_data`) and returns a full [method serialize_fight_view] replay DTO.
## Defaults to `exclude_consumables = true` (Pure-Arena parity); pass `opts := {include_consumables: true}`
## for zero-consume Prep sandbox mode with `projected_consumable_lt_burn` & breakdown readout.
static func watch_sample_spar(s: GameSession, bucket: String = "typical", opts: Dictionary = {}) -> Dictionary:
	if s == null or s.gd == null or s.db == null or s.player == null:
		return {"ok": false, "reason": "Session unavailable."}
	if not bool(s.gd.combat().get("fight_engine", {}).get("enabled", false)):
		return {"ok": false, "reason": "The fight engine is switched off in this build."}
	var gd: GameData = s.gd
	var c: Character = s.player
	var norm_bucket: String = bucket.strip_edges().to_lower()
	if norm_bucket != "top_end":
		norm_bucket = "typical"
	var realm: int = clampi(int(opts.get("realm_index", c.realm_index)), 0, maxi(0, gd.realms().size() - 1))
	var include_cons: bool = bool(opts.get("include_consumables", false))
	var exclude_cons: bool = not include_cons
	if opts.has("exclude_consumables") and not opts.has("include_consumables"):
		exclude_cons = bool(opts.get("exclude_consumables", true))
		include_cons = not exclude_cons
	var sit_s: String = str(opts.get("situation", "foreseen")).strip_edges().to_lower()
	if sit_s == "":
		sit_s = "foreseen"
	var prep: Dictionary = (
		s._effective_fight_prep(sit_s).duplicate(true)
		if include_cons
		else {}
	)
	prep["exclude_consumables"] = exclude_cons
	prep["situation"] = sit_s
	for pk in [
		"combat_belt_pill_id",
		"combat_belt_pill",
		"combat_belt_pills",
		"combat_belt_threshold_pct",
		"combat_belt_mode",
		"dao_prep",
		"phu_bao_armed",
	]:
		if opts.has(pk):
			prep[pk] = opts[pk].duplicate(true) if (opts[pk] is Dictionary or opts[pk] is Array) else opts[pk]
	var player_sheet: StatSheet = s.sheet()
	var compile_errs: Array = []
	var prof_a: FighterProfile = FighterCompiler.compile(c, gd, s.db, player_sheet, [], compile_errs, prep)
	var ref_b: FighterProfile = FighterCompiler.from_data(norm_bucket, realm, gd)
	if prof_a == null or ref_b == null:
		return {
			"ok": false,
			"reason": compile_errs[0] if not compile_errs.is_empty() else "Reference spar fighter could not be compiled.",
		}
	Diagrams.compile_read(gd, s.db, c, prof_a, player_sheet)
	var realm_name: String = str(gd.realm(realm).get("name", "Realm %d" % realm))
	var dummy_char := Character.new()
	dummy_char.id = "ref_dummy:%s:%d" % [norm_bucket, realm]
	dummy_char.name = (
		("Top-End %s Reference" % realm_name)
		if norm_bucket == "top_end"
		else ("Typical %s Reference" % realm_name)
	)
	dummy_char.realm_index = realm
	dummy_char.stage = 2 if norm_bucket == "top_end" else 1
	dummy_char.alive = true
	dummy_char.is_player = false
	var dummy_sheet := StatSheet.new()

	var req := FightRequest.new()
	req.a = prof_a
	req.b = ref_b
	req.situation = _parse_fight_situation_enum(sit_s)
	var sample_idx: int = maxi(0, int(opts.get("sample_index", 0)))
	req.fight_seed = RngUtils.stable_hash(
		"sample_spar:%s:%s:%d:%d:%d:%s"
		% [c.id, norm_bucket, realm, s.season_index(), sample_idx, "prep" if include_cons else "arena"]
	)
	req.log_enabled = true
	var r: FightResult = CombatService.new(CombatConstants.from_game_data(gd)).resolve(req)
	if r == null:
		return {"ok": false, "reason": "The sample spar did not run."}

	# Compute projected LT burn of consumables used during zero-consume Prep sandbox spar.
	var proj_burn_lt: int = 0
	var burn_breakdown: Array = []
	if include_cons:
		# 1. Formation fuel when laid in foreseen spar.
		var f_pre: Dictionary = Diagrams.player_foreseen_preset(c)
		if sit_s == "foreseen" and not f_pre.is_empty() and bool(f_pre.get("lay", true)):
			var d_rec: Dictionary = Diagrams.record_of(gd, str(f_pre.get("id", "")))
			if not d_rec.is_empty():
				var d_lv: int = maxi(1, int(f_pre.get("level", 1)))
				var d_leff: int = Diagrams.level_eff(
					gd, d_lv, c.skill_level("tran_phap"), c.has_capability(15), int(d_rec.get("max_level", 99))
				)
				var d_fuel: int = Diagrams.fuel(
					gd, Diagrams.open_count(d_rec, d_leff), int(d_rec.get("grade", 0)), d_leff, c.realm_index
				)
				if d_fuel > 0:
					proj_burn_lt += d_fuel
					burn_breakdown.append(
						{"kind": "formation_fuel", "name": str(d_rec.get("name", f_pre.get("id", ""))), "qty": 1, "lt": d_fuel}
					)
		# 2. Slotted combat talismans fired in the replay.
		var tal_fired_counts: Dictionary = {}
		if r.a_end != null:
			var fired_arr: Array = Array(r.a_end.fired)
			for i in mini(fired_arr.size(), prof_a.arts.size()):
				var f_cnt: int = int(fired_arr[i])
				var a_def: ArtDef = prof_a.arts[i]
				if f_cnt > 0 and a_def != null and a_def.is_talisman:
					var t_key: String = "%s|%d" % [str(a_def.talisman_template), int(a_def.talisman_tier)]
					tal_fired_counts[t_key] = int(tal_fired_counts.get(t_key, 0)) + f_cnt
		for tk in tal_fired_counts:
			var parts: PackedStringArray = str(tk).split("|")
			var tpl_t: String = parts[0] if parts.size() >= 1 else ""
			var tier_t: int = int(parts[1]) if parts.size() >= 2 else 0
			var used_n: int = int(tal_fired_counts[tk])
			var unit_lt: int = 0
			var t_name: String = tpl_t
			for raw_it in s.db.items_of(c.id):
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				if (
					str(it.get("kind", "")) == "talisman"
					and not bool(it.get("is_phu_bao", false))
					and str(it.get("template", "")) == tpl_t
					and int(it.get("tier", 0)) == tier_t
				):
					unit_lt = maxi(1, int(s.items.value_of(it)))
					t_name = str(it.get("name", tpl_t))
					break
			if unit_lt <= 0 and s.talismans != null:
				unit_lt = maxi(1, int(s.talismans.ink(tpl_t, tier_t, c, player_sheet)))
			var cost_t: int = unit_lt * used_n
			proj_burn_lt += cost_t
			burn_breakdown.append(
				{"kind": "talisman", "template": tpl_t, "tier": tier_t, "name": t_name, "qty": used_n, "lt": cost_t}
			)
		# 3. Phù Bảo charge used in the replay (scan log_rows for side A phu_bao row).
		var pb_fired: bool = false
		for row in r.log_rows:
			if str(row.side).to_upper() == "A" and (str(row.art_id) == "phu_bao" or str(row.hit_kind) == "phu_bao"):
				pb_fired = true
				break
		if pb_fired and not prof_a.phu_bao.is_empty():
			var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
			var pb_rec: Dictionary = s.db.peek_record("items", pb_id) if pb_id != "" else {}
			var max_ch: int = maxi(1, int(pb_rec.get("max_charges", 1)))
			var pb_val: int = int(s.items.value_of(pb_rec)) if not pb_rec.is_empty() else 0
			var charge_lt: int = maxi(1, int(ceil(float(pb_val) / float(max_ch)))) if pb_val > 0 else 0
			if charge_lt > 0:
				proj_burn_lt += charge_lt
				burn_breakdown.append(
					{
						"kind": "phu_bao_charge",
						"item_id": pb_id,
						"name": str(pb_rec.get("name", "Phù Bảo")),
						"qty": 1,
						"lt": charge_lt,
					}
				)
		# 4. Combat Belt pill(s) triggered in the replay (matches `combat_belt:<recipe_id>` and legacy `pill*`).
		var fired_belt_ids: Array[String] = []
		for row in r.log_rows:
			if str(row.side).to_upper() != "A":
				continue
			var r_aid: String = str(row.art_id)
			if r_aid.begins_with("combat_belt:") or r_aid.begins_with("pill"):
				fired_belt_ids.append(r_aid)
		if not fired_belt_ids.is_empty():
			var configured_pills: Array = []
			if prep.get("combat_belt_pills", null) is Array:
				for raw_bp in prep["combat_belt_pills"] as Array:
					if raw_bp is Dictionary:
						configured_pills.append(raw_bp as Dictionary)
			elif prep.get("combat_belt_pill", null) is Dictionary and not (prep["combat_belt_pill"] as Dictionary).is_empty():
				configured_pills.append(prep["combat_belt_pill"] as Dictionary)
			else:
				var fallback_pid: String = str(prep.get("combat_belt_pill_id", c.interaction_flags.get("combat_belt_pill_id", "")))
				if fallback_pid != "":
					configured_pills.append({"item_id": fallback_pid})
			var used_belt_indices: Dictionary = {}
			for fired_aid in fired_belt_ids:
				var fired_rid: String = ""
				if fired_aid.begins_with("combat_belt:"):
					fired_rid = fired_aid.substr("combat_belt:".length()).split("#")[0]
				var matched_iid: String = ""
				var matched_idx: int = -1
				for ci in configured_pills.size():
					if used_belt_indices.has(ci):
						continue
					var bp: Dictionary = configured_pills[ci] as Dictionary
					var biid: String = str(bp.get("item_id", ""))
					var brec: Dictionary = s.db.peek_record("items", biid) if biid != "" else {}
					var btpl: String = str(brec.get("template", bp.get("recipe_id", "")))
					if fired_rid == "" or btpl == fired_rid:
						matched_iid = biid
						matched_idx = ci
						break
				if matched_idx >= 0:
					used_belt_indices[matched_idx] = true
				var p_rec: Dictionary = s.db.peek_record("items", matched_iid) if matched_iid != "" else {}
				if p_rec.is_empty() and fired_rid != "":
					for raw_it in s.db.items_of(c.id):
						if raw_it is Dictionary and str((raw_it as Dictionary).get("kind", "")) == "pill" and str((raw_it as Dictionary).get("template", "")) == fired_rid:
							p_rec = raw_it as Dictionary
							matched_iid = str(p_rec.get("id", ""))
							break
				var p_lt: int = maxi(1, int(s.items.value_of(p_rec))) if not p_rec.is_empty() else 0
				if p_lt > 0:
					proj_burn_lt += p_lt
					burn_breakdown.append(
						{
							"kind": "combat_belt_pill",
							"item_id": matched_iid,
							"name": str(p_rec.get("name", fired_rid if fired_rid != "" else matched_iid)),
							"qty": 1,
							"lt": p_lt,
						}
					)

	var view: Dictionary = serialize_fight_view(
		s, c, dummy_char, prof_a, ref_b, player_sheet, dummy_sheet, r, prep, {"situation": sit_s}
	)
	if not bool(view.get("ok", false)):
		return view
	view["sample_spar"] = true
	view["bucket"] = norm_bucket
	view["realm_index"] = realm
	view["include_consumables"] = include_cons
	view["exclude_consumables"] = exclude_cons
	view["zero_consume_sandbox"] = true
	view["projected_consumable_lt_burn"] = proj_burn_lt
	view["projected_consumable_breakdown"] = burn_breakdown
	return view.duplicate(true)


## Pure read-only Dual-Furnace Alchemy Quote (`T2-06`, `Codex P2-07`, ADR-0006):
## reuses `s.alchemy.quote_attempt()`, `s.alchemy.quote_batch()`, `s.alchemy.find_ingredients()`, and
## `s.alchemy.success_chance()` to compute individual odds, joint herb/ingredient competition across both
## furnaces, combined tier-scaled fuel + `dan_lo` Master Kiln Wonder fees, and maximum jointly viable
## batch count. Zero mutations to session, inventory, or WorldDB.
static func quote_dual_furnace_alchemy(
	s: GameSession, recipe_id_1: String, recipe_id_2: String = "", batch_count: int = 1
) -> Dictionary:
	var req_batches: int = maxi(1, batch_count)
	var empty_out := {
		"ok": false,
		"reason": "missing_context",
		"is_dual": recipe_id_2.strip_edges() != "",
		"has_dual_furnace_cap": false,
		"requested_batches": req_batches,
		"max_joint_batches": 0,
		"max_solo_1": 0,
		"max_solo_2": 0,
		"ingredient_competition": false,
		"total_fuel_lt": 0,
		"total_gp_fee_lt": 0,
		"total_lt": 0,
		"per_batch_fuel_lt": 0,
		"per_batch_gp_fee_lt": 0,
		"per_batch_total_lt": 0,
		"available_lt": 0,
		"remaining_lt": 0,
		"use_gp_kiln": false,
		"furnace_1": {},
		"furnace_2": {},
	}
	if s == null or s.player == null or s.gd == null or s.db == null or s.alchemy == null:
		return empty_out
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var rid1: String = recipe_id_1.strip_edges()
	var rid2: String = recipe_id_2.strip_edges()
	var is_dual: bool = rid2 != ""
	var has_cap10: bool = c.has_capability(10)
	empty_out["has_dual_furnace_cap"] = has_cap10
	empty_out["available_lt"] = c.linh_thach
	empty_out["remaining_lt"] = c.linh_thach
	if rid1 == "":
		empty_out["reason"] = "missing_recipe"
		return empty_out
	var rec1: Dictionary = gd.recipe(rid1)
	if rec1.is_empty():
		empty_out["reason"] = "unknown_recipe_1"
		return empty_out
	var rec2: Dictionary = gd.recipe(rid2) if is_dual else {}
	if is_dual and rec2.is_empty():
		empty_out["reason"] = "unknown_recipe_2"
		return empty_out

	var skill_lv: int = c.skill_level(Alchemy.SKILL)
	var min_lv1: int = int(rec1.get("min_level", 1))
	var skill_ok1: bool = skill_lv + 1 >= min_lv1
	var ch1: Breakdown = s.alchemy.success_chance(c, sh, rec1)
	var q1_single: Dictionary = s.alchemy.quote_attempt(c, rec1, c.linh_thach)
	var plan1_single: Dictionary = s.alchemy.find_ingredients(c, rec1)
	var f1_info := {
		"id": rid1,
		"name": str(rec1.get("name", rid1)),
		"min_level": min_lv1,
		"skill_ok": skill_ok1,
		"chance": ch1.total,
		"chance_pct": snappedf(ch1.total, 0.1),
		"fuel_lt": int(q1_single.get("fuel", 0)),
		"gp_fee_lt": int(q1_single.get("gp_fee", 0)),
		"total_lt": int(q1_single.get("total_lt", 0)),
		"use_gp_kiln": bool(q1_single.get("use_gp_kiln", false)),
		"ingredients_ok": bool(plan1_single.get("ok", false)),
		"missing": Array(plan1_single.get("missing", [])).duplicate(),
	}

	var f2_info: Dictionary = {}
	var skill_ok2: bool = true
	if is_dual:
		var min_lv2: int = int(rec2.get("min_level", 1))
		skill_ok2 = skill_lv + 1 >= min_lv2
		var ch2: Breakdown = s.alchemy.success_chance(c, sh, rec2)
		var q2_single: Dictionary = s.alchemy.quote_attempt(c, rec2, c.linh_thach)
		var plan2_single: Dictionary = s.alchemy.find_ingredients(c, rec2)
		f2_info = {
			"id": rid2,
			"name": str(rec2.get("name", rid2)),
			"min_level": min_lv2,
			"skill_ok": skill_ok2,
			"chance": ch2.total,
			"chance_pct": snappedf(ch2.total, 0.1),
			"fuel_lt": int(q2_single.get("fuel", 0)),
			"gp_fee_lt": int(q2_single.get("gp_fee", 0)),
			"total_lt": int(q2_single.get("total_lt", 0)),
			"use_gp_kiln": bool(q2_single.get("use_gp_kiln", false)),
			"ingredients_ok": bool(plan2_single.get("ok", false)),
			"missing": Array(plan2_single.get("missing", [])).duplicate(),
		}

	# Snapshot unplanted bag herb/item quantities locally to simulate ingredient competition without mutating DB.
	var base_qty := {}
	for raw_it in s.db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		if bool(it.get("reserved", false)) or bool(it.get("consigned", false)):
			continue
		base_qty[str(it.get("id", ""))] = maxi(1, int(it.get("qty", 1)))

	var sim_solo_max := func(rec: Dictionary, sk_ok: bool) -> int:
		if not sk_ok or rec.is_empty():
			return 0
		var rem_q: Dictionary = base_qty.duplicate()
		var excl: Dictionary = {}
		var sim_lt: int = c.linh_thach
		var cnt: int = 0
		while cnt < 20:
			var pl: Dictionary = s.alchemy.find_ingredients(c, rec, excl)
			if not bool(pl.get("ok", false)):
				break
			var qa: Dictionary = s.alchemy.quote_attempt(c, rec, sim_lt)
			if not bool(qa.get("ok", false)):
				break
			sim_lt = int(qa.get("remaining_lt", 0))
			var items_picked: Array = Array(pl.get("items", []))
			if items_picked.is_empty():
				break
			for raw_id in items_picked:
				var sid: String = str(raw_id)
				var nxt: int = int(rem_q.get(sid, 1)) - 1
				rem_q[sid] = nxt
				if nxt <= 0:
					excl[sid] = true
			cnt += 1
		return cnt

	var max_solo_1: int = int(sim_solo_max.call(rec1, skill_ok1))
	var max_solo_2: int = int(sim_solo_max.call(rec2, skill_ok2)) if is_dual else 0

	# Joint simulation across batches (cap 20): both ingredient competition AND sequential purse + GP kiln fees!
	var joint_rem_q: Dictionary = base_qty.duplicate()
	var joint_excl: Dictionary = {}
	var joint_purse: int = c.linh_thach
	var max_joint: int = 0
	var joint_shortfall_reason: String = ""
	var sim_cap: int = maxi(20, req_batches)
	var skills_ok: bool = skill_ok1 and (not is_dual or (skill_ok2 and has_cap10))
	if not skill_ok1:
		joint_shortfall_reason = "skill_too_low_1"
	elif is_dual and not has_cap10:
		joint_shortfall_reason = "dual_furnace_locked"
	elif is_dual and not skill_ok2:
		joint_shortfall_reason = "skill_too_low_2"

	if skills_ok:
		while max_joint < sim_cap:
			var step_rem: Dictionary = joint_rem_q.duplicate()
			var step_excl: Dictionary = joint_excl.duplicate()
			var step_recipes: Array = [rec1]
			var p1: Dictionary = s.alchemy.find_ingredients(c, rec1, step_excl)
			if not bool(p1.get("ok", false)):
				if joint_shortfall_reason == "":
					joint_shortfall_reason = "insufficient_ingredients_1"
				break
			for raw_id in Array(p1.get("items", [])):
				var sid: String = str(raw_id)
				var nxt: int = int(step_rem.get(sid, 1)) - 1
				step_rem[sid] = nxt
				if nxt <= 0:
					step_excl[sid] = true
			if is_dual:
				var p2: Dictionary = s.alchemy.find_ingredients(c, rec2, step_excl)
				if not bool(p2.get("ok", false)):
					if joint_shortfall_reason == "":
						joint_shortfall_reason = (
							"ingredient_competition"
							if bool(f2_info.get("ingredients_ok", false))
							else "insufficient_ingredients_2"
						)
					break
				for raw_id2 in Array(p2.get("items", [])):
					var sid2: String = str(raw_id2)
					var nxt2: int = int(step_rem.get(sid2, 1)) - 1
					step_rem[sid2] = nxt2
					if nxt2 <= 0:
						step_excl[sid2] = true
				step_recipes.append(rec2)
			var step_qb: Dictionary = s.alchemy.quote_batch(c, step_recipes, joint_purse)
			if not bool(step_qb.get("ok", false)):
				if joint_shortfall_reason == "":
					joint_shortfall_reason = "insufficient_stones"
				break
			joint_rem_q = step_rem
			joint_excl = step_excl
			joint_purse = int(step_qb.get("remaining_lt", 0))
			max_joint += 1

	# Quote exact combined fuel & GP kiln fees for 1 batch and for `req_batches`.
	var one_batch_recs: Array = [rec1, rec2] if is_dual else [rec1]
	var one_batch_q: Dictionary = s.alchemy.quote_batch(c, one_batch_recs, c.linh_thach)
	var req_recs: Array = []
	for _bi in req_batches:
		req_recs.append(rec1)
		if is_dual:
			req_recs.append(rec2)
	var req_batch_q: Dictionary = s.alchemy.quote_batch(c, req_recs, c.linh_thach)
	var use_kiln_any: bool = false
	for raw_att in Array(req_batch_q.get("attempts", [])):
		if raw_att is Dictionary and bool((raw_att as Dictionary).get("use_gp_kiln", false)):
			use_kiln_any = true
			break
	var ing_competition: bool = (
		is_dual and skills_ok and (max_joint < mini(max_solo_1, max_solo_2))
	)
	var req_ok: bool = skills_ok and max_joint >= req_batches and bool(req_batch_q.get("ok", false))
	var final_reason: String = "" if req_ok else (
		joint_shortfall_reason
		if joint_shortfall_reason != ""
		else str(req_batch_q.get("reason", "insufficient_resources"))
	)
	return {
		"ok": req_ok,
		"reason": final_reason,
		"is_dual": is_dual,
		"has_dual_furnace_cap": has_cap10,
		"requested_batches": req_batches,
		"max_joint_batches": max_joint,
		"max_solo_1": max_solo_1,
		"max_solo_2": max_solo_2,
		"ingredient_competition": ing_competition,
		"total_fuel_lt": int(req_batch_q.get("total_fuel", 0)),
		"total_gp_fee_lt": int(req_batch_q.get("total_gp_fee", 0)),
		"total_lt": int(req_batch_q.get("total_lt", 0)),
		"per_batch_fuel_lt": int(one_batch_q.get("total_fuel", 0)),
		"per_batch_gp_fee_lt": int(one_batch_q.get("total_gp_fee", 0)),
		"per_batch_total_lt": int(one_batch_q.get("total_lt", 0)),
		"available_lt": c.linh_thach,
		"remaining_lt": int(req_batch_q.get("remaining_lt", maxi(0, c.linh_thach - int(req_batch_q.get("total_lt", 0))))),
		"use_gp_kiln": use_kiln_any,
		"furnace_1": f1_info,
		"furnace_2": f2_info,
	}.duplicate(true)


## Pure read-only Continental Sect Hegemony Rankings (`T2-05`, ADR-0006):
## ranks active sects by strength, provinces/regions held, tier, and treasury, with season rank deltas,
## active war badges, and Tournament Champion badges via [method EvergreenWorldCycles.tournament_champion_summary].
static func sect_hegemony_rankings(s: GameSession) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {"ok": false, "rows": [], "champions": [], "player_sect_id": "", "player_sect_rank": 0}
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var player_sid: String = s.player.sect_id if s.player != null else ""
	var active_sects: Array = []
	for raw_sec in db.all("sects"):
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) == "active":
			active_sects.append(raw_sec as Dictionary)
	var str_map: Dictionary = SectPolitics.strengths(gd, db, active_sects)
	var prov_counts: Dictionary = {}
	for raw_reg in db.all("regions"):
		if raw_reg is Dictionary:
			var h: String = str((raw_reg as Dictionary).get("holder", ""))
			if h != "":
				prov_counts[h] = int(prov_counts.get(h, 0)) + 1
	var place_counts: Dictionary = {}
	for raw_pl in db.all("places"):
		if raw_pl is Dictionary:
			var ph: String = str((raw_pl as Dictionary).get("holder", ""))
			if ph != "":
				place_counts[ph] = int(place_counts.get(ph, 0)) + 1

	# Index living Tournament Champions by sect and globally (strictly read-only).
	var champs_by_sect: Dictionary = {}
	var all_champs: Array = []
	var pre_champs: Dictionary = _preindex_tournament_champions(db)
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		if not pre_champs.has(pid) and not _has_champion_flags(p):
			continue
		var cs: Dictionary = (
			pre_champs[pid] as Dictionary
			if pre_champs.has(pid)
			else EvergreenWorldCycles.tournament_champion_summary(db, pid)
		)
		if bool(cs.get("is_champion", false)):
			var psid: String = str(p.get("sect_id", ""))
			var entry := {
				"id": pid,
				"name": str(p.get("name", pid)),
				"sect_id": psid,
				"realm_index": int(p.get("realm_index", 0)),
				"realm_label": gd.realm_label(int(p.get("realm_index", 0)), int(p.get("stage", 0))),
				"wins": int(cs.get("wins", 0)),
				"renown": int(cs.get("renown", 0)),
				"title": str(cs.get("title", "")),
				"last_year": int(cs.get("last_year", 0)),
			}
			all_champs.append(entry)
			if psid != "":
				if not champs_by_sect.has(psid):
					champs_by_sect[psid] = []
				(champs_by_sect[psid] as Array).append(entry)
	all_champs.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.wins) != int(b.wins):
				return int(a.wins) > int(b.wins)
			if int(a.renown) != int(b.renown):
				return int(a.renown) > int(b.renown)
			return str(a.id) < str(b.id)
	)

	var rows: Array = []
	for srec in active_sects:
		var sid: String = str(srec.get("id", ""))
		if sid == "":
			continue
		var kind_s: String = str(srec.get("kind", "minor"))
		var tier_rank: int = 2 if kind_s == "great" else (1 if kind_s == "minor" else 0)
		var power_v: float = float(str_map.get(sid, 0.0))
		var prov_n: int = int(prov_counts.get(sid, 0))
		var place_n: int = int(place_counts.get(sid, 0))
		var treas: float = float(srec.get("treasury", 0.0))
		var wars_raw: Array = SectPolitics.active_wars_for(db, sid)
		var war_badges: Array = []
		for raw_w in wars_raw:
			if raw_w is Dictionary:
				var wd: Dictionary = raw_w as Dictionary
				var opp_id: String = str(wd.get("opponent_id", ""))
				if opp_id == "":
					opp_id = str(wd.get("d", wd.get("b", ""))) if str(wd.get("a", "")) == sid else str(wd.get("a", ""))
				var opp_name: String = str(wd.get("opponent_name", ""))
				if opp_name == "" and opp_id != "":
					var opp_rec: Dictionary = db.peek_record("sects", opp_id)
					opp_name = str(opp_rec.get("name", opp_id))
				war_badges.append(
					{
						"war_id": str(wd.get("war_id", wd.get("id", ""))),
						"opponent_id": opp_id,
						"opponent_name": opp_name,
						"war_ordinal": int(wd.get("war_ordinal", 1)),
						"warscore": int(wd.get("warscore", 0)),
					}
				)
		var lid: String = str(srec.get("leader_id", ""))
		var l_rec: Dictionary = db.peek_record("people", lid) if lid != "" else {}
		var leader_champ: Dictionary = (
			EvergreenWorldCycles.tournament_champion_summary(db, lid)
			if lid != ""
			else {"is_champion": false, "renown": 0, "wins": 0, "title": "", "last_year": 0, "host_sect_id": "", "relic_id": ""}
		)
		var sec_champs: Array = Array(champs_by_sect.get(sid, [])).duplicate(true)
		var prev_rank: int = int(srec.get("prev_hegemony_rank", srec.get("hegemony_rank_prev", 0)))
		rows.append(
			{
				"id": sid,
				"name": str(srec.get("name", sid)),
				"hq_place_id": str(srec.get("hq_place_id", srec.get("seat_place_id", ""))).strip_edges(),
				"kind": kind_s,
				"tier": tier_rank,
				"doctrine": str(srec.get("doctrine", "")),
				"state": str(srec.get("state", "steady")),
				"power": snappedf(power_v, 0.1),
				"provinces": prov_n,
				"places": place_n,
				"treasury": snappedf(treas, 0.1),
				"leader_id": lid,
				"leader_name": str(l_rec.get("name", "")),
				"leader_champion": leader_champ,
				"champion_count": sec_champs.size(),
				"champions": sec_champs,
				"at_war": not war_badges.is_empty(),
				"war_count": war_badges.size(),
				"active_wars": war_badges,
				"is_player_sect": sid == player_sid,
				"prev_rank": prev_rank,
				"rank": 0,
				"rank_delta": 0,
			}
		)
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.power), float(b.power)):
				return float(a.power) > float(b.power)
			if int(a.provinces) != int(b.provinces):
				return int(a.provinces) > int(b.provinces)
			if int(a.tier) != int(b.tier):
				return int(a.tier) > int(b.tier)
			if not is_equal_approx(float(a.treasury), float(b.treasury)):
				return float(a.treasury) > float(b.treasury)
			return str(a.id) < str(b.id)
	)
	var player_rank: int = 0
	for i in rows.size():
		var row: Dictionary = rows[i] as Dictionary
		var cur_r: int = i + 1
		row["rank"] = cur_r
		var pr: int = int(row.get("prev_rank", 0))
		row["rank_delta_available"] = pr > 0
		row["rank_delta"] = (pr - cur_r) if pr > 0 else 0
		if bool(row.get("is_player_sect", false)):
			player_rank = cur_r
	return {
		"ok": true,
		"season": s.season_index(),
		"player_sect_id": player_sid,
		"player_sect_rank": player_rank,
		"rows": rows,
		"champions": all_champs,
	}.duplicate(true)


## Pure read-only `tong_chu` Sovereign Steering view (`T2-05`, Council D5b, ADR-0006):
## exposes pinned Wonder / SectWorks priority (`SectPolitics.get_sovereign_priority`), conserved treasury
## co-pay quote (`SectPolitics.sovereign_treasury_copay_quote`), Thiên Xu outmatched readiness warning
## (`SectPolitics.thien_xu_petition_readiness`), and `rank_stone_mult` diplomacy cost quotes.
static func tong_chu_steering_view(
	s: GameSession, copay_sample_cost: int = 400, target_sect_id: String = ""
) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.gd == null:
		return {"ok": false, "reason": "missing_context", "is_tong_chu": false}
	var c: Character = s.player
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var sid: String = c.sect_id
	if sid == "":
		return {
			"ok": true,
			"has_sect": false,
			"sect_id": "",
			"is_tong_chu": false,
			"canon_rank": "",
			"rank_stone_mult": 1.0,
			"sovereign_priority": {"pinned_wonder_id": "", "pinned_work_key": ""},
			"treasury_copay": {},
			"thien_xu_readiness": {},
			"thien_xu_by_rival": {},
			"diplomacy_costs": {},
		}
	var srec: Dictionary = db.peek_record("sects", sid)
	var canon_rank: String = SectMembers.canonical_ladder_rank(c.sect_rank)
	var is_head: bool = canon_rank == "tong_chu" or str(srec.get("leader_id", "")) == c.id
	var prio: Dictionary = SectPolitics.get_sovereign_priority(db, sid)
	var pinned_wid: String = str(prio.get("pinned_wonder_id", ""))
	var pinned_wrec: Dictionary = db.peek_record(GreatProjects.TABLE, pinned_wid) if pinned_wid != "" else {}
	prio["pinned_wonder_name"] = str(pinned_wrec.get("name", pinned_wid)) if pinned_wid != "" else ""
	var copay_q: Dictionary = SectPolitics.sovereign_treasury_copay_quote(
		gd, db, c, maxi(0, copay_sample_cost), s.season_index()
	)
	var diplo_actions := [
		SectPolitics.DIPLOMACY_ACTION_TRUCE,
		SectPolitics.DIPLOMACY_ACTION_RALLY,
		SectPolitics.DIPLOMACY_ACTION_ENVOY,
		SectPolitics.LEVER_VASSAL_DECREE,
		SectPolitics.LEVER_NUDGE_DIAL,
		SectPolitics.LEVER_PETITION_THIEN_XU,
	]
	var costs_map: Dictionary = {}
	var r_stone_mult: float = 1.0
	for act_id in diplo_actions:
		var dc: Dictionary = SectPolitics.diplomacy_costs(gd, str(act_id), c)
		costs_map[str(act_id)] = dc
		r_stone_mult = float(dc.get("rank_stone_mult", r_stone_mult))

	var tx_by_rival: Dictionary = {}
	var rel_map: Dictionary = Dictionary(srec.get("relation", {}))
	for raw_other in db.all("sects"):
		if not (raw_other is Dictionary):
			continue
		var osec: Dictionary = raw_other as Dictionary
		var osid: String = str(osec.get("id", ""))
		if osid == "" or osid == sid or str(osec.get("status", "active")) != "active":
			continue
		var rel_s: String = str(rel_map.get(osid, ""))
		if osid == target_sect_id or str(osec.get("kind", "")) == "great" or rel_s in ["feud", "rival", "hostile"]:
			tx_by_rival[osid] = SectPolitics.thien_xu_petition_readiness(gd, db, osid)
	var focused_tx: Dictionary = {}
	if target_sect_id != "":
		focused_tx = (
			Dictionary(tx_by_rival[target_sect_id]).duplicate(true)
			if tx_by_rival.has(target_sect_id)
			else SectPolitics.thien_xu_petition_readiness(gd, db, target_sect_id)
		)
	return {
		"ok": true,
		"has_sect": true,
		"sect_id": sid,
		"sect_name": str(srec.get("name", sid)),
		"is_tong_chu": is_head,
		"canon_rank": canon_rank,
		"rank_stone_mult": r_stone_mult,
		"treasury": float(srec.get("treasury", 0.0)),
		"sovereign_priority": prio,
		"treasury_copay": copay_q,
		"thien_xu_readiness": focused_tx,
		"thien_xu_by_rival": tx_by_rival,
		"diplomacy_costs": costs_map,
	}.duplicate(true)


## Pure read-only *Giang Hồ* Social Loops view (`T2-07`, Council D5a, ADR-0006):
## exposes `dao_lu` Co-Reside status, `su_do` *Hộ Pháp* breakthrough protector & disciple errand eligibility,
## traveling `companion` travel guard & `ket_nghia` sworn-sibling `p_help`, and regional `feud` vendetta heat.
static func giang_ho_social_view(s: GameSession, npc_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.db == null or s.gd == null:
		return {"ok": false}
	var c: Character = s.player
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var now_s: int = s.season_index()
	var here_id: String = c.location_id
	var here_reg: String = str(db.peek_record("places", here_id).get("region_id", "")) if here_id != "" else ""
	var ties_cfg: Dictionary = Ties.cfg(gd)
	var daolu_pct: float = float(ties_cfg.get("daolu_cult_pct", 8.0))
	var prot: Dictionary = Ties.breakthrough_protector_bonus(db, c)
	var comp_guard: Dictionary = Ties.companion_travel_guard(db, c.id)
	var alarm_prot: bool = CaveAbode.has_alarm_array(db, here_id, c) if here_id != "" else false

	var dao_lu_list: Array = []
	var disciples_list: Array = []
	var masters_list: Array = []
	var companions_list: Array = []
	var siblings_list: Array = []
	var feuds_list: Array = []
	var local_feud_count: int = 0
	var focused_npc: Dictionary = {}

	for raw_rec in db.ties_of(c.id):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		var oid: String = str(rec.get("b", "")) if str(rec.get("a", "")) == c.id else str(rec.get("a", ""))
		if oid == "":
			continue
		var other: Dictionary = db.peek_record("people", oid)
		if other.is_empty() or not bool(other.get("alive", false)) or bool(other.get("is_beast", false)):
			continue
		var oname: String = str(other.get("name", oid))
		var o_loc: String = str(other.get("location_id", ""))
		var o_home: String = str(other.get("home_id", ""))
		var o_reg: String = str(db.peek_record("places", o_loc).get("region_id", "")) if o_loc != "" else ""
		var o_realm: int = int(other.get("realm_index", 0))
		var o_att: int = int(other.get("attitude", 0))
		var co_loc: bool = here_id != "" and o_loc == here_id
		var pin: Dictionary = Dictionary(rec.get("pin", {}))
		var soft: Dictionary = Dictionary(rec.get("soft", {}))

		var npc_roles: Array = []
		var dao_lu_entry: Dictionary = {}
		var disc_entry: Dictionary = {}
		var master_entry: Dictionary = {}
		var comp_entry: Dictionary = {}
		var sib_entry: Dictionary = {}
		var feud_entry: Dictionary = {}

		if pin.has("dao_lu"):
			npc_roles.append("dao_lu")
			var co_residing: bool = c.home_id != "" and (o_home == c.home_id or o_loc == c.home_id)
			dao_lu_entry = {
				"id": oid,
				"name": oname,
				"realm_index": o_realm,
				"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
				"attitude": o_att,
				"location_id": o_loc,
				"home_id": o_home,
				"player_home_id": c.home_id,
				"co_residing": co_residing,
				"co_located": co_loc,
				"can_co_reside": c.home_id != "" and not co_residing,
				"daolu_cult_pct": daolu_pct,
				"can_protect": co_loc,
			}
			dao_lu_list.append(dao_lu_entry)

		if pin.has("su_do"):
			var master_id: String = str(pin.get("su_do", ""))
			if master_id == c.id:
				npc_roles.append("disciple")
				var err_cd: int = int(Ties.errand_tuning(gd).errand_cooldown_seasons)
				var last_es: int = int(rec.get("last_errand_season", -999999))
				var cd_left: int = maxi(0, err_cd - (now_s - last_es))
				var e_cfg: Dictionary = Ties.errand(gd, c.realm_index, o_realm)
				var e_cost: int = int(e_cfg.get("cost", 0))
				var e_budget: int = int(e_cfg.get("budget", 0))
				var e_reason: String = ""
				if cd_left > 0:
					e_reason = "errand_cooldown"
				elif c.linh_thach < e_cost:
					e_reason = "insufficient_stones"
				disc_entry = {
					"id": oid,
					"name": oname,
					"realm_index": o_realm,
					"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
					"attitude": o_att,
					"location_id": o_loc,
					"co_located": co_loc,
					"can_protect": co_loc,
					"errand_eligible": e_reason == "",
					"errand_reason": e_reason,
					"errand_cost_lt": e_cost,
					"errand_budget_lt": e_budget,
					"errand_cooldown_left": cd_left,
					"errands_completed": int(rec.get("errands_completed", 0)),
				}
				disciples_list.append(disc_entry)
			else:
				npc_roles.append("master")
				master_entry = {
					"id": oid,
					"name": oname,
					"realm_index": o_realm,
					"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
					"attitude": o_att,
					"location_id": o_loc,
					"co_located": co_loc,
					"can_protect": co_loc,
				}
				masters_list.append(master_entry)

		var fav_owed: bool = str(rec.get("favour", "")) == c.id
		var help_cd_s: int = maxi(1, int(Ties.cfg(gd).get("help_cooldown_seasons", 4)))
		var last_hs: int = int(rec.get("last_help_season", -999999))
		var help_cd_left: int = maxi(0, help_cd_s - (now_s - last_hs))
		var p_help_v: float = Ties.p_help(gd, float(o_att), fav_owed)
		if pin.has("companion"):
			npc_roles.append("companion")
			comp_entry = {
				"id": oid,
				"name": oname,
				"realm_index": o_realm,
				"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
				"attitude": o_att,
				"location_id": o_loc,
				"co_located": co_loc,
				"is_ket_nghia": pin.has("ket_nghia"),
				"favour_owed": fav_owed,
				"help_cooldown_left": help_cd_left,
				"p_help": p_help_v,
				"can_call_help": pin.has("ket_nghia") and not fav_owed and help_cd_left <= 0,
			}
			companions_list.append(comp_entry)

		if pin.has("ket_nghia"):
			npc_roles.append("ket_nghia")
			sib_entry = {
				"id": oid,
				"name": oname,
				"realm_index": o_realm,
				"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
				"attitude": o_att,
				"location_id": o_loc,
				"co_located": co_loc,
				"favour_owed": fav_owed,
				"help_cooldown_left": help_cd_left,
				"p_help": p_help_v,
				"can_call_help": not fav_owed and help_cd_left <= 0,
			}
			siblings_list.append(sib_entry)

		var feud_v: Variant = rec.get("feud", null)
		var is_feud: bool = (
			(feud_v is Dictionary and (feud_v as Dictionary).has(oid))
			or (typeof(feud_v) == TYPE_BOOL and bool(feud_v))
			or str(soft.get("kind", "")) == "feud"
		)
		if is_feud:
			npc_roles.append("feud")
			var in_reg: bool = here_reg != "" and o_reg == here_reg
			if in_reg:
				local_feud_count += 1
			feud_entry = {
				"id": oid,
				"name": oname,
				"realm_index": o_realm,
				"realm_label": gd.realm_label(o_realm, int(other.get("stage", 0))),
				"attitude": o_att,
				"location_id": o_loc,
				"region_id": o_reg,
				"in_player_region": in_reg,
			}
			feuds_list.append(feud_entry)

		if npc_id != "" and oid == npc_id:
			focused_npc = {
				"id": oid,
				"name": oname,
				"attitude": o_att,
				"roles": npc_roles,
				"dao_lu": dao_lu_entry,
				"disciple": disc_entry,
				"master": master_entry,
				"companion": comp_entry,
				"sworn_sibling": sib_entry,
				"feud": feud_entry,
			}

	var feud_cd_until: int = int(c.interaction_flags.get("feud_ambush_cooldown_until", -999999))
	var feud_cd_left: int = maxi(0, feud_cd_until - now_s)
	var est_ambush_p: float = 0.0
	if local_feud_count > 0 and feud_cd_left == 0 and maxi(0, int(ties_cfg.get("avenger_max", 1))) > 0:
		est_ambush_p = 0.25
		if alarm_prot:
			est_ambush_p *= 0.5
		if bool(comp_guard.get("active", false)):
			est_ambush_p *= float(comp_guard.get("hazard_mult", 0.8))

	return {
		"ok": true,
		"dao_lu": {
			"spouses": dao_lu_list,
			"any_co_residing": dao_lu_list.any(func(x): return bool(x.co_residing)),
			"any_co_located": dao_lu_list.any(func(x): return bool(x.co_located)),
			"daolu_cult_pct": daolu_pct,
		},
		"su_do": {
			"protector": prot,
			"disciples": disciples_list,
			"masters": masters_list,
			"eligible_errand_count": disciples_list.filter(func(x): return bool(x.errand_eligible)).size(),
		},
		"companions": {
			"guard": comp_guard,
			"active": companions_list,
		},
		"sworn_siblings": siblings_list,
		"feuds": {
			"feud_count": feuds_list.size(),
			"local_feud_count": local_feud_count,
			"cooldown_left": feud_cd_left,
			"alarm_protected": alarm_prot,
			"companion_guarded": bool(comp_guard.get("active", false)),
			"estimated_ambush_chance": snappedf(est_ambush_p, 0.001),
			"rivals": feuds_list,
		},
		"focused_npc": focused_npc,
	}.duplicate(true)


## Pure read-only wrapper over [method Discovery.player_held_sets] (`T2-06`, Council D3b, ADR-0006):
## returns incomplete multi-piece item sets held by the player with Set Rumor inquiry costs & piece names.
static func player_held_sets_for_rumor(s: GameSession) -> Array:
	if s == null or s.gd == null or s.db == null or s.player == null:
		return []
	var gd: GameData = s.gd
	var c: Character = s.player
	var scfg: Dictionary = Dictionary(gd.session().get("discovery", {}))
	var cost_lt: int = int(scfg.get("set_rumor_lt_cost", Discovery.SET_RUMOR_LT_COST))
	var season_cost: float = float(scfg.get("set_rumor_season_cost", Discovery.SET_RUMOR_SEASON_COST))
	var raw_sets: Array = Discovery.player_held_sets(gd, s.db, c.id)
	var out: Array = []
	for raw_st in raw_sets:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = (raw_st as Dictionary).duplicate(true)
		var held_names: Array = []
		for pid in Array(st.get("held_pieces", [])):
			var nd: Dictionary = gd.named_item(str(pid))
			held_names.append(str(nd.get("name", pid)))
		var miss_names: Array = []
		for mid in Array(st.get("missing_pieces", [])):
			var nd2: Dictionary = gd.named_item(str(mid))
			miss_names.append(str(nd2.get("name", mid)))
		st["held_piece_names"] = held_names
		st["missing_piece_names"] = miss_names
		st["inquire_cost_lt"] = cost_lt
		st["inquire_season_cost"] = season_cost
		st["affordable"] = c.linh_thach >= cost_lt
		out.append(st)
	return out


## Pure read-only Spirit Beast Multi-Beast Share Penalties, Art-Stack Synergy Matches & Feedable Cores View
## (`T2-07`, ADR-0006): exposes exact `FighterCompiler` multi-beast share multipliers (`1.0 / 0.75 / 0.55`),
## art-stack synergy matches against active player arts, and feedable monster cores / matching herbs in bag.
static func beast_synergy_and_feed_view(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"ok": false,
			"share_mults": [1.0, 0.75, 0.55],
			"share_floor": 0.45,
			"beasts": [],
			"feedable_items": [],
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var cfg_b: Dictionary = gd.file("spirit_beasts") if gd.registry.has_file("spirit_beasts") else {}
	var mb_mults: Array = Array(cfg_b.get("multi_beast_share_mults", [1.0, 0.75, 0.55]))
	var mb_floor: float = float(cfg_b.get("multi_beast_share_floor", 0.45))
	var ce_file: Dictionary = gd.file("combat_engine") if gd.registry.has_file("combat_engine") else {}
	var u_table: Array = Array(ce_file.get("U", [6.31, 15.85, 39.81, 100.0, 1758.33]))
	var r_owner: int = clampi(c.realm_index, 0, maxi(0, u_table.size() - 1))
	var u_owner: float = maxf(1e-6, float(u_table[r_owner]))
	var stage_o: float = maxf(0.1, Ladder.stage_mult(gd, c.stage))
	var has_cap17: bool = c.has_capability(17)
	var cap17_params: Dictionary = Dictionary(gd.capability(17).get("params", {})) if has_cap17 else {}
	var base_share_b: float = (
		float(cfg_b.get("beast_base_share", 0.35)) * (float(cap17_params.get("share_mult", 2.0)) if has_cap17 else 1.0)
	)
	var inj_mult_cfg: float = float(cfg_b.get("injured_power_mult", 0.70))
	var cap17_natal_cfg: float = float(cap17_params.get("natal_bonus_pct", 20.0))

	# Compile player's active arts once for art-stack synergy matching.
	var prof: FighterProfile = FighterCompiler.compile(c, gd, db, sh)
	var lib: Dictionary = gd.file("combat_library").get("arts", {})
	var player_arts_meta: Array = []
	if prof != null:
		for a in prof.arts:
			if a == null or a.is_talisman:
				continue
			var aid: String = str(a.id)
			var tset := {}
			for t_s in a.tags_s:
				tset[str(t_s).to_lower()] = true
			if str(a.element) != "":
				tset[str(a.element).to_lower()] = true
			if str(a.dtype) != "":
				tset[str(a.dtype).to_lower()] = true
			player_arts_meta.append(
				{
					"id": aid,
					"name": str(Dictionary(lib.get(aid, {})).get("name", aid)),
					"element": str(a.element).to_lower(),
					"dtype": str(a.dtype).to_lower(),
					"tags": tset,
				}
			)

	# Gather living owned beasts and filter by exact FighterCompiler combat eligibility
	# (active_in_combat, loyalty >= loyalty_min_for, at most 1 active +1 realm beast) BEFORE assigning
	# 100%/75%/55% multi-beast share slots (Codex NEW-P2-07).
	var candidate_bids: Array[String] = []
	for raw_bid in c.beasts:
		var bid: String = str(raw_bid)
		if bid != "" and not candidate_bids.has(bid):
			candidate_bids.append(bid)
	candidate_bids.sort()

	var loyal_active_recs: Array = []
	var plus_one_recs: Array = []
	var excluded_beasts: Array = []
	var beast_elements: Dictionary = {}
	var beast_feed_costs: Dictionary = {}

	var _record_beast_meta := func(bid_m: String, rec_m: Dictionary) -> Dictionary:
		var el_m: String = BeastKeeper.beast_primary_element(gd, rec_m).to_lower()
		var feed_m: int = maxi(1, s.beasts.beast_feed_season(c, rec_m)) if s.beasts != null else 1
		beast_elements[bid_m] = el_m
		beast_feed_costs[bid_m] = feed_m
		return {"primary_element": el_m, "feed_lt": feed_m}

	for bid in candidate_bids:
		var rec: Dictionary = db.peek_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", true)) or not bool(rec.get("is_beast", false)):
			continue
		if str(rec.get("owner_id", c.id)) != c.id:
			continue
		var bm: Dictionary = _record_beast_meta.call(bid, rec)
		var is_active: bool = bool(rec.get("active_in_combat", true))
		var min_loy: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, rec)
		var cur_loy: int = int(rec.get("loyalty", 0))
		if not is_active:
			excluded_beasts.append(
				{
					"id": bid,
					"name": str(rec.get("nickname", rec.get("name", bid))),
					"is_natal": bool(rec.get("is_natal", false)),
					"rank_slot": 0,
					"share_mult": 0.0,
					"penalty_pct": 100,
					"loyalty": cur_loy,
					"min_loyalty": min_loy,
					"active_in_combat": false,
					"eligible": false,
					"exclusion_reason": "benched",
					"primary_element": str(bm.primary_element),
					"seasonal_feed_lt": int(bm.feed_lt),
				}
			)
			continue
		if cur_loy < min_loy:
			excluded_beasts.append(
				{
					"id": bid,
					"name": str(rec.get("nickname", rec.get("name", bid))),
					"is_natal": bool(rec.get("is_natal", false)),
					"rank_slot": 0,
					"share_mult": 0.0,
					"penalty_pct": 100,
					"loyalty": cur_loy,
					"min_loyalty": min_loy,
					"active_in_combat": true,
					"eligible": false,
					"exclusion_reason": "low_loyalty",
					"primary_element": str(bm.primary_element),
					"seasonal_feed_lt": int(bm.feed_lt),
				}
			)
			continue
		loyal_active_recs.append({"bid": bid, "rec": rec, "meta": bm, "min_loy": min_loy})
		if int(rec.get("realm_index", 0)) > c.realm_index:
			plus_one_recs.append(rec)

	var kept_plus_one_id: String = ""
	if not plus_one_recs.is_empty():
		plus_one_recs.sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				var nx: bool = bool(x.get("is_natal", false))
				var ny: bool = bool(y.get("is_natal", false))
				if nx != ny:
					return nx
				return str(x.get("id", "")) < str(y.get("id", ""))
		)
		kept_plus_one_id = str((plus_one_recs[0] as Dictionary).get("id", ""))

	var raw_beasts: Array = []
	for raw_ent in loyal_active_recs:
		var ent_l: Dictionary = raw_ent as Dictionary
		var bid: String = str(ent_l.bid)
		var rec: Dictionary = ent_l.rec as Dictionary
		var bm: Dictionary = ent_l.meta as Dictionary
		if int(rec.get("realm_index", 0)) > c.realm_index and bid != kept_plus_one_id:
			excluded_beasts.append(
				{
					"id": bid,
					"name": str(rec.get("nickname", rec.get("name", bid))),
					"is_natal": bool(rec.get("is_natal", false)),
					"rank_slot": 0,
					"share_mult": 0.0,
					"penalty_pct": 100,
					"loyalty": int(rec.get("loyalty", 0)),
					"min_loyalty": int(ent_l.min_loy),
					"active_in_combat": true,
					"eligible": false,
					"exclusion_reason": "cross_realm_cap",
					"primary_element": str(bm.primary_element),
					"seasonal_feed_lt": int(bm.feed_lt),
				}
			)
			continue
		var r_be: int = clampi(int(rec.get("realm_index", 0)), 0, maxi(0, u_table.size() - 1))
		var u_ratio: float = float(u_table[r_be]) / u_owner
		var stage_be: float = Ladder.stage_mult(gd, int(rec.get("stage", 0)))
		var is_natal: bool = bool(rec.get("is_natal", false))
		var natal_pct: float = BeastKeeper.natal_bond_pct(gd, rec)
		var cap17_natal: float = cap17_natal_cfg if (has_cap17 and is_natal) else 0.0
		var loy: float = float(rec.get("loyalty", 0))
		var loy_mult: float = 0.85 + 0.15 * clampf((loy - 30.0) / 70.0, 0.0, 1.0)
		var inj_mult: float = inj_mult_cfg if int(rec.get("injured_seasons", 0)) > 0 else 1.0
		var explicit_share_v: Variant = rec.get("power_share", null)
		var share_base: float = float(explicit_share_v) if explicit_share_v != null else base_share_b
		var c_raw: float = maxf(
			0.0,
			u_ratio * (stage_be / stage_o) * share_base * (1.0 + (natal_pct + cap17_natal) / 100.0) * loy_mult * inj_mult
		)
		raw_beasts.append(
			{
				"bid": bid,
				"rec": rec,
				"is_natal": is_natal,
				"c_raw": c_raw,
				"has_explicit_share": explicit_share_v != null,
			}
		)
	raw_beasts.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool:
			if bool(x.is_natal) != bool(y.is_natal):
				return bool(x.is_natal)
			if not is_equal_approx(float(x.c_raw), float(y.c_raw)):
				return float(x.c_raw) > float(y.c_raw)
			return str(x.bid) < str(y.bid)
	)

	var beasts_out: Array = []
	for b_idx in raw_beasts.size():
		var ent: Dictionary = raw_beasts[b_idx] as Dictionary
		var rec: Dictionary = ent.rec as Dictionary
		var bid: String = str(ent.bid)
		var share_mult: float = (
			1.0
			if bool(ent.has_explicit_share)
			else (float(mb_mults[b_idx]) if b_idx < mb_mults.size() else mb_floor)
		)
		var primary_el: String = BeastKeeper.beast_primary_element(gd, rec).to_lower()
		var b_dtype: String = BeastKeeper.beast_combat_dtype(gd, rec).to_lower()
		var b_tags: Array = BeastKeeper.beast_tags(rec)
		var b_tag_set := {}
		for bt in b_tags:
			b_tag_set[str(bt).to_lower()] = true
		var matched_ids: Array = []
		var matched_names: Array = []
		var syn_reasons: Array = []
		for am in player_arts_meta:
			var amd: Dictionary = am as Dictionary
			var atags: Dictionary = amd.tags as Dictionary
			var hit_el: bool = primary_el != "" and (str(amd.element) == primary_el or atags.has(primary_el))
			var hit_dt: bool = b_dtype != "" and (str(amd.dtype) == b_dtype or atags.has(b_dtype))
			var hit_comp: bool = atags.has("companion") or atags.has("beast")
			var hit_tag: bool = false
			for tk in b_tag_set:
				if atags.has(tk):
					hit_tag = true
					break
			if hit_el or hit_dt or hit_comp or hit_tag:
				matched_ids.append(str(amd.id))
				matched_names.append(str(amd.name))
				if hit_el and not syn_reasons.has("element:%s" % primary_el):
					syn_reasons.append("element:%s" % primary_el)
				if hit_dt and not syn_reasons.has("dtype:%s" % b_dtype):
					syn_reasons.append("dtype:%s" % b_dtype)
				if hit_comp and not syn_reasons.has("companion_art"):
					syn_reasons.append("companion_art")
				if hit_tag and not syn_reasons.has("beast_tag"):
					syn_reasons.append("beast_tag")
		var feed_lt: int = maxi(1, s.beasts.beast_feed_season(c, rec)) if s.beasts != null else 1
		beast_elements[bid] = primary_el
		beast_feed_costs[bid] = feed_lt
		beasts_out.append(
			{
				"id": bid,
				"name": str(rec.get("name", bid)),
				"realm_index": int(rec.get("realm_index", 0)),
				"realm_label": gd.realm_label(int(rec.get("realm_index", 0)), int(rec.get("stage", 0))),
				"is_natal": bool(ent.is_natal),
				"rank_slot": b_idx + 1,
				"share_mult": snappedf(share_mult, 0.01),
				"penalty_pct": int(roundf((1.0 - share_mult) * 100.0)),
				"loyalty": int(rec.get("loyalty", 0)),
				"prepaid_feed_seasons": int(rec.get("prepaid_feed_seasons", 0)),
				"seasonal_feed_lt": feed_lt,
				"primary_element": primary_el,
				"combat_dtype": b_dtype,
				"matched_art_ids": matched_ids,
				"matched_art_names": matched_names,
				"synergy_count": matched_ids.size(),
				"synergy_reasons": syn_reasons,
			}
		)

	# Scan bag for feedable monster cores (Yêu Đan / Yêu Hồn / Yêu Cốt) & matching elemental unplanted herbs.
	var feedable_items: Array = []
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("reserved", false)) or bool(it.get("consigned", false)) or int(it.get("qty", 1)) <= 0:
			continue
		var kind_s: String = str(it.get("kind", ""))
		var tpl: String = str(it.get("template", ""))
		var is_core: bool = false
		var item_el: String = ""
		if kind_s == "material":
			var mdef: Dictionary = gd.material(tpl)
			var rk: String = str(mdef.get("resource_kind", it.get("resource_kind", "")))
			is_core = (
				rk == "beast"
				or tpl.begins_with("yeu_dan")
				or tpl.begins_with("yeu_hon")
				or tpl.begins_with("yeu_cot")
			)
			item_el = str(it.get("element", mdef.get("element", ""))).to_lower()
		elif kind_s == "herb" and int(it.get("plot", -1)) < 0:
			var hdef: Dictionary = gd.herb(tpl)
			item_el = str(hdef.get("element", it.get("element", ""))).to_lower()
		else:
			continue
		var match_bids: Array = []
		var est_by_beast: Dictionary = {}
		var it_val: int = maxi(1, int(it.get("value", s.items.value_of(it))))
		var all_feed_beasts: Array = beasts_out + excluded_beasts
		for b_row in all_feed_beasts:
			var bid: String = str((b_row as Dictionary).id)
			var b_el: String = str(beast_elements.get(bid, ""))
			if is_core or (kind_s == "herb" and item_el != "" and b_el != "" and item_el == b_el):
				match_bids.append(bid)
				var scost: int = maxi(1, int(beast_feed_costs.get(bid, 1)))
				est_by_beast[bid] = clampi(int(roundf(float(it_val) / float(scost))), 1, 4)
		if is_core or not match_bids.is_empty():
			feedable_items.append(
				{
					"item_id": str(it.get("id", "")),
					"name": str(it.get("name", tpl)),
					"kind": kind_s,
					"template": tpl,
					"qty": int(it.get("qty", 1)),
					"value": it_val,
					"element": item_el,
					"is_monster_core": is_core,
					"matching_beast_ids": match_bids,
					"estimated_seasons_by_beast": est_by_beast,
				}
			)

	return {
		"ok": true,
		"share_mults": mb_mults.duplicate(),
		"share_floor": mb_floor,
		"multi_beast_penalty_active": beasts_out.size() > 1,
		"beasts": beasts_out,
		"excluded_beasts": excluded_beasts,
		"feedable_items": feedable_items,
	}.duplicate(true)


## Pure read-only Cave Abode Extras view (`T2-07`, Council D2/P2-1, ADR-0006):
## exposes `Global vs Home` array scope tags, solo `Tĩnh Tâm Điều Tức` heart-demon meditation quote
## (`1` season, `0 tu_vi`, `-6..-10 tam_ma`), and nearby scavengeable `_npc_ruin` ancient abodes.
static func cave_abode_extras_view(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "array_scopes": [], "tinh_tam_meditation": {}, "scavengeable_ruins": []}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var at_home: bool = c.home_id != "" and c.location_id == c.home_id
	var home_p: Dictionary = db.peek_record("places", c.home_id) if c.home_id != "" else {}
	var home_qi: Dictionary = Dictionary(home_p.get("qi", {}))
	var home_rec: Dictionary = CaveAbode.home_rec(home_qi, c.id) if not home_qi.is_empty() else {}
	var dormant: Array = Array(home_rec.get("dormant", []))

	# 1. Global vs Home array scope tags for built & catalogue formations.
	var array_scopes: Array = []
	var tinh_tam_arr_lv: int = 0
	var f_list: Array = (
		Array(s.formations.config().get("formations", []))
		if s.formations != null
		else Array(gd.file("crafting_formations").get("formations", []))
	)
	for raw_f in f_list:
		if not (raw_f is Dictionary):
			continue
		var f: Dictionary = raw_f as Dictionary
		var fid: String = str(f.get("id", ""))
		if fid == "":
			continue
		var applies: String = str(f.get("applies", "home"))
		var is_global: bool = applies == "always"
		var lv: int = int(c.formations.get(fid, 0))
		var is_dormant: bool = dormant.has("f:%s" % fid)
		if fid == "tinh_tam_tran" and lv > 0 and not is_dormant:
			tinh_tam_arr_lv = lv
		array_scopes.append(
			{
				"id": fid,
				"name": str(f.get("name", fid)),
				"applies": applies,
				"scope_tag": "Global" if is_global else "Home",
				"is_global": is_global,
				"level": lv,
				"built": lv > 0,
				"dormant": is_dormant,
				"active_now": lv > 0 and not is_dormant and (is_global or at_home),
			}
		)

	# 2. Solo Tĩnh Tâm Điều Tức meditation quote (matches GameSession.meditate_heart_demon: 1 season, 0 tu_vi, -6..-10 tam_ma).
	var sh: StatSheet = s.sheet()
	var mcfg: Dictionary = Dictionary(gd.session().get("meditate_heart_demon", {}))
	var base_red: float = maxf(0.0, float(mcfg.get("base_reduction", 6.0)))
	var max_red: float = maxf(base_red, float(mcfg.get("max_reduction", 10.0)))
	var dao_tam: float = maxf(0.0, sh.effective("dao_tam", c) if sh != null else float(c.base_stat("dao_tam")))
	var dt_bonus: float = clampf(dao_tam / 100.0, 0.0, 1.0) * 2.5
	var abode_bonus: float = 0.0
	if at_home:
		var grade_v: int = int(home_qi.get("grade", CaveAbode.grade_of(home_rec) if not home_rec.is_empty() else 0))
		abode_bonus = 0.75 + clampf(float(grade_v) * 0.25, 0.0, 0.75)
	var est_red: float = snappedf(minf(c.tam_ma, clampf(base_red + dt_bonus + abode_bonus, base_red, max_red)), 0.1)
	var red_min: float = snappedf(minf(c.tam_ma, base_red), 0.1)
	var red_max: float = snappedf(minf(c.tam_ma, max_red), 0.1)
	var can_med: bool = (not s.has_pending_event()) and (not s.has_pending_mercy()) and c.tam_ma > 0.05
	var tinh_tam_quote := {
		"action_id": "meditate_heart_demon",
		"name": "Tĩnh Tâm Điều Tức",
		"season_cost": 1.0,
		"tu_vi_gain": 0.0,
		"tam_ma_before": snappedf(c.tam_ma, 0.1),
		"estimated_reduction": est_red,
		"tam_ma_reduction_min": red_min,
		"tam_ma_reduction_max": red_max,
		"tam_ma_after_estimated": snappedf(maxf(0.0, c.tam_ma - est_red), 0.1),
		"tam_ma_after_min": snappedf(maxf(0.0, c.tam_ma - red_max), 0.1),
		"tam_ma_after_max": snappedf(maxf(0.0, c.tam_ma - red_min), 0.1),
		"at_home": at_home,
		"tinh_tam_array_level": tinh_tam_arr_lv,
		"recommended": c.tam_ma >= 20.0,
		"can_meditate": can_med,
		"unavailable_reason": (
			"event_waiting"
			if (s.has_pending_event() or s.has_pending_mercy())
			else ("tam_ma_clear" if c.tam_ma <= 0.05 else "")
		),
	}

	# 3. Nearby scavengeable _npc_ruin abodes.
	var here_p: Dictionary = db.peek_record("places", c.location_id) if c.location_id != "" else {}
	var here_reg: String = str(here_p.get("region_id", ""))
	var ruins_out: Array = []
	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var pl: Dictionary = raw_p as Dictionary
		if not bool(pl.get("npc_ruin", false)):
			continue
		var pid: String = str(pl.get("id", ""))
		var cache: Dictionary = Dictionary(pl.get("ruin_cache", {}))
		if cache.is_empty():
			continue
		var scavenged: bool = bool(cache.get("scavenged", false))
		if scavenged:
			continue
		var r_reg: String = str(pl.get("region_id", ""))
		var is_here: bool = pid == c.location_id
		var in_reg: bool = here_reg != "" and r_reg == here_reg
		var known_p: bool = is_here or in_reg or (s.knowledge != null and s.knowledge.places.has(pid))
		if not known_p:
			continue
		var reg_rec: Dictionary = db.peek_record("regions", r_reg) if r_reg != "" else {}
		var orig_realm: int = int(cache.get("original_realm_index", cache.get("owner_realm", 0)))
		var orig_owner: String = str(cache.get("original_owner_name", cache.get("owner_name", "")))
		var relic_note: Dictionary = (
			Dictionary(cache.get("relic_note", {}))
			if cache.get("relic_note", null) is Dictionary
			else {}
		)
		var aged_herbs_arr: Array = Array(cache.get("aged_herbs", cache.get("herbs", [])))
		ruins_out.append(
			{
				"id": pid,
				"name": str(pl.get("name", pid)),
				"region_id": r_reg,
				"region_name": str(reg_rec.get("name", r_reg)),
				"grade": int(cache.get("grade", pl.get("ruin_grade", 1))),
				"realm_index": orig_realm,
				"original_realm_index": orig_realm,
				"owner_name": orig_owner,
				"original_owner_name": orig_owner,
				"ruin_season": int(pl.get("ruin_season", 0)),
				"is_here": is_here,
				"in_current_region": in_reg,
				"can_scavenge_here": is_here and not scavenged and not s.has_pending_event(),
				"has_jade_slip": not relic_note.is_empty() or bool(cache.get("has_jade_slip", false)),
				"relic_note": relic_note.duplicate(true),
				"aged_herbs": aged_herbs_arr.duplicate(true),
				"herb_count": aged_herbs_arr.size(),
				"route_seasons": 0.0 if is_here else route_seasons(s, pid),
			}
		)
	ruins_out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.is_here) != bool(b.is_here):
				return bool(a.is_here)
			if bool(a.in_current_region) != bool(b.in_current_region):
				return bool(a.in_current_region)
			return float(a.route_seasons) < float(b.route_seasons)
	)

	return {
		"ok": true,
		"at_home": at_home,
		"array_scopes": array_scopes,
		"tinh_tam_meditation": tinh_tam_quote,
		"scavengeable_ruins": ruins_out,
	}.duplicate(true)


# --- Observer & Chronicle Read-Only Queries (Story 1.2, ADR-0006, ADR-0017 Decision 6) ---


## Read-only. Unrestricted paginated full Character Biography for [param pid] (lifts the legacy
## 5-event / 3-tie display cap). Delegates to [QueryChronicle.biography], returning a deep copy
## with Realm / Life Chapters (`realm_chapters`), dead-legend `epitaph`, 2-generation blood &
## master-disciple `lineage`, causal `cause_ref` breadcrumbs, all `ties`, and diacritic-folded
## search. Safe when `s.player == null` (detached Observer Mode).
static func biography(s: GameSession, pid: String, opts: Dictionary = {}) -> Dictionary:
	var had_meta: bool = Engine.has_meta(_L10N_PROVIDER_META)
	var prev_meta: Variant = Engine.get_meta(_L10N_PROVIDER_META, null) if had_meta else null
	var proxy: _SafeChronicleL10nProxy = null
	var active_loc: Object = _active_l10n_provider(opts.get("loc", null))
	if active_loc != null:
		proxy = _SafeChronicleL10nProxy.new(active_loc)
		Engine.set_meta(_L10N_PROVIDER_META, weakref(proxy))
	var bio: Dictionary = _QueryChronicle.biography(s, pid, opts)
	if proxy != null:
		if had_meta:
			Engine.set_meta(_L10N_PROVIDER_META, prev_meta)
		elif Engine.has_meta(_L10N_PROVIDER_META):
			Engine.remove_meta(_L10N_PROVIDER_META)
	if s != null and s.db != null and bool(bio.get("found", false)):
		var rec: Dictionary = s.db.peek_record("people", pid)
		bio["agency_readout"] = _build_agency_readout(s, rec, opts.get("loc", null))
	else:
		bio["agency_readout"] = _hidden_agency_readout()
	return bio


## Read-only. Paginated reads for unified World History Ledgers across
## `tab in ["eras", "wars", "dynasties", "artifacts", "ledger"]`. Accepts either
## `world_ledgers(s, "eras", opts)` or `world_ledgers(s, {"tab": "ledger", ...})`
## (`ADR-0017` 2026-12-16 Addendum). Delegates `"ledger"` to [QueryGrandSim.world_ledgers_ledger_tab]
## (`< 3 ms`) and historical tabs to [QueryChronicle.world_ledgers], returning deep copies.
## Safe when `s.player == null`.
static func world_ledgers(s: GameSession, tab_or_opts: Variant = "eras", opts: Dictionary = {}) -> Dictionary:
	var tab_s: String = "eras"
	var eff_opts: Dictionary = opts
	if tab_or_opts is Dictionary:
		eff_opts = (tab_or_opts as Dictionary).duplicate(false)
		if not opts.is_empty():
			for ok in opts:
				if not eff_opts.has(ok):
					eff_opts[ok] = opts[ok]
		tab_s = str(eff_opts.get("tab", "eras")).strip_edges().to_lower()
	else:
		tab_s = str(tab_or_opts).strip_edges().to_lower()
	if tab_s == "":
		tab_s = "eras"
	if tab_s == "ledger":
		return _QueryGrandSim.world_ledgers_ledger_tab(s, eff_opts)
	return _QueryChronicle.world_ledgers(s, tab_s, eff_opts)


## Read-only. Importance-ranked continental headline feed (`Backlog #2`): surfaces Continental
## Macro (`>= 8` per 50 when available) and Major Drama first while capping Routine chatter
## at `<= 30%`, expanding every entry cleanly through `ProseComposer` / localized resolvers.
static func world_headlines(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	return _QueryChronicle.world_headlines(s, opts)


## Read-only. Pure localized display name resolver for any artifact, named item, blueprint,
## or beast-drop name (`Backlog #14`), guaranteeing zero English leaks in Vietnamese (`vi`).
static func localized_item_name(
	item_or_name: Variant,
	loc: Variant = null,
	locale_override: String = "",
	named_key: String = "",
	db: WorldDB = null
) -> String:
	var prov: Object = _active_l10n_provider(loc if loc is Object else null)
	return ItemFactory.localize_item_name(item_or_name, prov, locale_override, named_key, db)


## Read-only. High-speed cached continent-wide cultivator finder (`CharacterFinderWindow`,
## `< 8 ms` cold / `< 0.5 ms` cached on 5,000+ living NPCs, `50`-row pages, `TextNorm.fold()`
## Vietnamese/English diacritic-insensitive search, 4 Quick Preset Chips; `ADR-0006`, `ADR-0010`,
## `ADR-0017` 2026-12-16 Addendum). Always returns a deep copy; safe when `s.player == null`.
static func find_characters(
	s: GameSession, filters: Dictionary = {}, sort: Dictionary = {}, page: int = 0
) -> Dictionary:
	return _QueryGrandSim.find_characters(s, filters, sort, page)


## Read-only. Cached strategic map lens overlay DTO (`< 5 ms` per lens; `ADR-0006`, `ADR-0017`
## 2026-12-16 Addendum) for Grand-Sim v2 lenses `"sect_realms"`, `"live_dramas"`,
## `"titans_relics"`, and `"legacy_ruins"`. Always returns a deep copy; safe when `s.player == null`.
static func map_lens_data(s: GameSession, lens_id: String, opts: Dictionary = {}) -> Dictionary:
	return _QueryGrandSim.map_lens_data(s, lens_id, opts)


## Read-only. Grand-Sim v2 Character Biography enrichment DTO for [param pid]: localized structured
## `memories` (`<= 16` via `ProseComposer`), live 2-beat `active_milestone` Ambition strip,
## clickable 3-generation Blood / Sư Môn `lineage_tree`, and `dao_lineage` summary (`ADR-0006`,
## `ADR-0010`, `ADR-0017` 2026-12-16 Addendum). Always returns a deep copy; safe when `s.player == null`.
static func character_biography_v2(
	s: GameSession, pid: String, opts: Dictionary = {}
) -> Dictionary:
	return _QueryGrandSim.character_biography_v2(s, pid, opts)


const _HISTORICAL_BORDER_PALETTE: Array[String] = [
	"#8B2E24", "#2B5B6E", "#4A6B3E", "#8A6228",
	"#5E3E78", "#2E6E5E", "#A64A2E", "#3B4F7A",
	"#6B5A32", "#7D3554", "#3E6B4F", "#966B36",
	"#4C4073", "#2A6B78", "#7A3B2E", "#5A6B2E",
]


static func _hb_sect_color_hex(sect_key_or_id: String, alignment: String = "") -> String:
	var h: int = 2166136261
	var key_s: String = sect_key_or_id.strip_edges().to_lower()
	for i in key_s.length():
		h = int((h ^ key_s.unicode_at(i)) * 16777619) & 0x7fffffff
	if key_s == "":
		match alignment.to_lower():
			"chinh":
				return "#2B5B6E"
			"ma":
				return "#8B2E24"
			_:
				return "#6B5A32"
	return _HISTORICAL_BORDER_PALETTE[posmod(h, _HISTORICAL_BORDER_PALETTE.size())]


static func _hb_register_sect_meta(
	meta: Dictionary, sid: String, db: WorldDB, hist_sects_by_key: Dictionary
) -> void:
	if sid == "" or meta.has(sid):
		return
	var srec: Dictionary = db.peek_record("sects", sid) if db != null else {}
	var skey: String = str(srec.get("key", sid)).strip_edges()
	var hs: Dictionary = hist_sects_by_key.get(skey, hist_sects_by_key.get(sid, {})) as Dictionary
	var sname: String = str(srec.get("name", hs.get("name", sid))).strip_edges()
	var sstatus: String = str(srec.get("status", "fallen" if hs.has("fell") else "active"))
	var align: String = str(srec.get("alignment", hs.get("alignment", "")))
	var hex_c: String = _hb_sect_color_hex(skey if skey != "" else sid, align)
	meta[sid] = {
		"id": sid,
		"key": skey,
		"name": sname if sname != "" else sid,
		"status": sstatus,
		"color": hex_c,
		"color_hex": hex_c,
	}


## Read-only. Replays `world_history.json` (`territory.land_changes`) and `w_world_ledgers.wars[].transferred_places`
## up to `[param target_year]` / `[param target_season]` without mutating `WorldDB` or `session.rng`.
## Returns `{ok, year, season, places: {place_id -> sect_id}, regions: {region_id -> sect_id},
## sects: {sect_id -> {id, key, name, status, color, color_hex}}, transfer_count}` as a deep copy.
## Safe when `s.player == null` (detached Observer Mode).
static func historical_borders(s: GameSession, target_year: int, target_season: int = 0) -> Dictionary:
	var c_season: int = clampi(target_season, 0, 3)
	if s == null or s.db == null:
		return {
			"ok": false,
			"year": target_year,
			"season": c_season,
			"places": {},
			"regions": {},
			"sects": {},
			"transfer_count": 0,
		}
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var hist: Dictionary = (
		gd.file(_WorldLedgers.HISTORY_FILE)
		if (gd != null and gd.registry != null and gd.registry.has_file(_WorldLedgers.HISTORY_FILE))
		else {}
	)
	var start_year: int = int(hist.get("start_year", 1200))

	# 1. Build pure read-only crosswalks between authored keys/cids and runtime WorldDB ids.
	var sect_by_key: Dictionary = {}
	var hist_sects_by_key: Dictionary = {}
	for tbl_k in ["sects", "fallen_sects"]:
		for raw_hs in Array(hist.get(tbl_k, [])):
			if raw_hs is Dictionary:
				var hsk: String = str((raw_hs as Dictionary).get("key", "")).strip_edges()
				if hsk != "":
					hist_sects_by_key[hsk] = raw_hs
	for raw_s in db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var srec: Dictionary = raw_s as Dictionary
		var sid: String = str(srec.get("id", "")).strip_edges()
		var sk: String = str(srec.get("key", "")).strip_edges()
		if sid != "" and sk != "":
			sect_by_key[sk] = sid

	var region_by_cid: Dictionary = {}
	var places_by_region_id: Dictionary = {}
	var places_by_region_cid: Dictionary = {}
	var place_region_id: Dictionary = {}
	var place_by_name_lower: Dictionary = {}
	var current_place_owner: Dictionary = {}
	var current_region_owner: Dictionary = {}

	for raw_r in db.all("regions"):
		if not (raw_r is Dictionary):
			continue
		var rrec: Dictionary = raw_r as Dictionary
		var rid: String = str(rrec.get("id", "")).strip_edges()
		if rid == "":
			continue
		var rcid: int = int(rrec.get("continent_id", -1))
		if rcid >= 0:
			region_by_cid[rcid] = rid
			if not places_by_region_cid.has(rcid):
				places_by_region_cid[rcid] = []
		if not places_by_region_id.has(rid):
			places_by_region_id[rid] = []
		current_region_owner[rid] = str(rrec.get("holder", "")).strip_edges()

	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var prec: Dictionary = raw_p as Dictionary
		var pid: String = str(prec.get("id", "")).strip_edges()
		if pid == "":
			continue
		var rid: String = str(prec.get("region_id", "")).strip_edges()
		place_region_id[pid] = rid
		if rid != "":
			if not places_by_region_id.has(rid):
				places_by_region_id[rid] = []
			(places_by_region_id[rid] as Array).append(pid)
			var rrec_p: Dictionary = db.peek_record("regions", rid)
			var rcid_p: int = int(rrec_p.get("continent_id", -1))
			if rcid_p >= 0:
				if not places_by_region_cid.has(rcid_p):
					places_by_region_cid[rcid_p] = []
				(places_by_region_cid[rcid_p] as Array).append(pid)
		var pname_low: String = str(prec.get("name", "")).strip_edges().to_lower()
		if pname_low != "":
			place_by_name_lower[pname_low] = pid
		var owner_id: String = str(prec.get("holder", prec.get("sect_id", ""))).strip_edges()
		if owner_id == "" and rid != "":
			owner_id = str(current_region_owner.get(rid, ""))
		current_place_owner[pid] = owner_id

	# 2. Collect all war territory transfers from w_world_ledgers.wars[].transferred_places.
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var war_transfers: Array = []
	var tx_idx: int = 0
	for raw_w in Array(led.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var w_seq: int = int(wd.get("seq", 0))
		var def_y: int = int(wd.get("end_year", wd.get("start_year", 0)))
		var def_s: int = maxi(0, int(wd.get("end_season", wd.get("start_season", 0))))
		for raw_tp in Array(wd.get("transferred_places", [])):
			if not (raw_tp is Dictionary):
				continue
			var tp: Dictionary = raw_tp as Dictionary
			var ty: int = int(tp.get("year", def_y))
			var ts: int = clampi(int(tp.get("season", def_s)), 0, 3)
			var from_raw: String = str(tp.get("from_sect", tp.get("from", ""))).strip_edges()
			var to_raw: String = str(tp.get("to_sect", tp.get("to", ""))).strip_edges()
			var from_sid: String = str(sect_by_key.get(from_raw, from_raw)) if from_raw != "" else ""
			var to_sid: String = str(sect_by_key.get(to_raw, to_raw)) if to_raw != "" else ""
			war_transfers.append({
				"year": ty,
				"season": ts,
				"seq": w_seq,
				"idx": tx_idx,
				"place_id": str(tp.get("place_id", tp.get("id", ""))).strip_edges(),
				"region_id": str(tp.get("region_id", "")).strip_edges(),
				"region_cid": int(tp.get("region_cid", -1)) if tp.has("region_cid") and tp.get("region_cid") != null else -1,
				"from_sect": from_sid,
				"to_sect": to_sid,
			})
			tx_idx += 1
	war_transfers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a["year"])
		var yb: int = int(b["year"])
		if ya != yb:
			return ya < yb
		var sa: int = int(a["season"])
		var sb: int = int(b["season"])
		if sa != sb:
			return sa < sb
		var qa: int = int(a["seq"])
		var qb: int = int(b["seq"])
		if qa != qb:
			return qa < qb
		return int(a["idx"]) < int(b["idx"])
	)

	var place_owners: Dictionary = {}
	var region_owners: Dictionary = {}
	var transfer_count: int = 0

	if target_year < start_year:
		# Pre-1200 historical replay from world_history.json territory.land_changes (Years 0..start_year-1).
		for pid_k in current_place_owner:
			place_owners[pid_k] = ""
		for rid_k in current_region_owner:
			region_owners[rid_k] = ""
		var terr: Dictionary = hist.get("territory", {}) as Dictionary if hist.get("territory") is Dictionary else {}
		var land_changes: Array = []
		var raw_lcs: Array = Array(terr.get("land_changes", []))
		for i in raw_lcs.size():
			if raw_lcs[i] is Dictionary:
				var lc_copy: Dictionary = (raw_lcs[i] as Dictionary).duplicate(true)
				lc_copy["_ord"] = i
				land_changes.append(lc_copy)
		land_changes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("year", 0))
			var yb: int = int(b.get("year", 0))
			if ya != yb:
				return ya < yb
			return int(a.get("_ord", 0)) < int(b.get("_ord", 0))
		)
		for lc_v in land_changes:
			var lc: Dictionary = lc_v as Dictionary
			if int(lc.get("year", 0)) > target_year:
				break
			var to_raw: String = str(lc.get("to", "")).strip_edges() if lc.get("to") != null else ""
			var to_sid: String = str(sect_by_key.get(to_raw, to_raw)) if to_raw != "" else ""
			var land_v: Variant = lc.get("land", null)
			var touched_places: Array = []
			if land_v is int or land_v is float:
				var lcid: int = int(land_v)
				var rid_m: String = str(region_by_cid.get(lcid, ""))
				if rid_m != "":
					region_owners[rid_m] = to_sid
				touched_places = Array(places_by_region_cid.get(lcid, []))
			else:
				var holds_nm: String = str(lc.get("holds", "")).strip_edges().to_lower()
				if holds_nm != "" and place_by_name_lower.has(holds_nm):
					touched_places.append(str(place_by_name_lower[holds_nm]))
				else:
					for raw_pcid in Array(lc.get("parts_of", [])):
						var pcid: int = int(raw_pcid)
						var rid_p: String = str(region_by_cid.get(pcid, ""))
						if rid_p != "":
							region_owners[rid_p] = to_sid
						for pid_c in Array(places_by_region_cid.get(pcid, [])):
							touched_places.append(str(pid_c))
			for pid_t in touched_places:
				place_owners[str(pid_t)] = to_sid
			transfer_count += 1
		# Apply any explicit place-level ledger transfers recorded before start_year up to target_year.
		for tx_v in war_transfers:
			var tx: Dictionary = tx_v as Dictionary
			var ty: int = int(tx["year"])
			var ts: int = int(tx["season"])
			if ty >= start_year:
				continue
			if ty > target_year or (ty == target_year and ts > c_season):
				continue
			var tx_pid: String = str(tx["place_id"])
			if tx_pid != "":
				place_owners[tx_pid] = str(tx["to_sect"])
				transfer_count += 1
	else:
		# Y1200+ replay: start from live DB ownership, reverse transfers strictly after (target_year, target_season),
		# and forward-apply post-start_year transfers at or before (target_year, target_season).
		place_owners = current_place_owner.duplicate()
		region_owners = current_region_owner.duplicate()
		var post_txs: Array = []
		for tx_v in war_transfers:
			var tx: Dictionary = tx_v as Dictionary
			if int(tx["year"]) >= start_year:
				post_txs.append(tx)
		# Reverse-apply strictly future transfers (newest down to oldest).
		for i in range(post_txs.size() - 1, -1, -1):
			var tx: Dictionary = post_txs[i] as Dictionary
			var ty: int = int(tx["year"])
			var ts: int = int(tx["season"])
			if ty > target_year or (ty == target_year and ts > c_season):
				var from_s: String = str(tx["from_sect"])
				var tx_pid: String = str(tx["place_id"])
				var tx_rid: String = str(tx["region_id"])
				var tx_rcid: int = int(tx["region_cid"])
				if tx_pid != "":
					place_owners[tx_pid] = from_s
					transfer_count += 1
				elif tx_rid != "":
					region_owners[tx_rid] = from_s
					for pid_c in Array(places_by_region_id.get(tx_rid, [])):
						place_owners[str(pid_c)] = from_s
					transfer_count += 1
				elif tx_rcid >= 0:
					var rid_c: String = str(region_by_cid.get(tx_rcid, ""))
					if rid_c != "":
						region_owners[rid_c] = from_s
					for pid_c in Array(places_by_region_cid.get(tx_rcid, [])):
						place_owners[str(pid_c)] = from_s
					transfer_count += 1
		# Forward-apply post-start_year transfers at or before (target_year, target_season).
		for tx_v in post_txs:
			var tx: Dictionary = tx_v as Dictionary
			var ty: int = int(tx["year"])
			var ts: int = int(tx["season"])
			if ty > target_year or (ty == target_year and ts > c_season):
				continue
			var to_s: String = str(tx["to_sect"])
			var tx_pid: String = str(tx["place_id"])
			var tx_rid: String = str(tx["region_id"])
			var tx_rcid: int = int(tx["region_cid"])
			if tx_pid != "":
				place_owners[tx_pid] = to_s
				transfer_count += 1
			elif tx_rid != "":
				region_owners[tx_rid] = to_s
				for pid_c in Array(places_by_region_id.get(tx_rid, [])):
					place_owners[str(pid_c)] = to_s
				transfer_count += 1
			elif tx_rcid >= 0:
				var rid_c: String = str(region_by_cid.get(tx_rcid, ""))
				if rid_c != "":
					region_owners[rid_c] = to_s
				for pid_c in Array(places_by_region_cid.get(tx_rcid, [])):
					place_owners[str(pid_c)] = to_s
				transfer_count += 1

	# 3. Build sect color & name metadata for every referenced sect.
	var sect_meta: Dictionary = {}
	for sid_v in place_owners.values():
		_hb_register_sect_meta(sect_meta, str(sid_v), db, hist_sects_by_key)
	for sid_v in region_owners.values():
		_hb_register_sect_meta(sect_meta, str(sid_v), db, hist_sects_by_key)

	return {
		"ok": true,
		"year": target_year,
		"season": c_season,
		"places": place_owners,
		"regions": region_owners,
		"sects": sect_meta,
		"transfer_count": transfer_count,
	}.duplicate(true)


static func _otw_person_entry(
	s: GameSession, prec: Dictionary, category: String, reason: String
) -> Dictionary:
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var pid: String = str(prec.get("id", "")).strip_edges()
	var ridx: int = int(prec.get("realm_index", 0))
	var stg: int = int(prec.get("stage", 0))
	var sid: String = str(prec.get("sect_id", "")).strip_edges()
	var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
	var sname: String = str(srec.get("name", "")) if not srec.is_empty() else ""
	var pl_id: String = str(prec.get("location_id", prec.get("home_id", ""))).strip_edges()
	var pl_rec: Dictionary = db.peek_record("places", pl_id) if pl_id != "" else {}
	var pl_name: String = str(pl_rec.get("name", "")) if not pl_rec.is_empty() else ""
	var rlabel: String = gd.realm_label(ridx, stg) if gd != null else "Realm %d" % ridx
	return {
		"pid": pid,
		"id": pid,
		"name": str(prec.get("name", pid)),
		"alive": bool(prec.get("alive", true)),
		"age": float(prec.get("age", 0.0)),
		"realm_index": ridx,
		"stage": stg,
		"realm_label": rlabel,
		"sect_id": sid,
		"sect_name": sname,
		"place_id": pl_id,
		"place_name": pl_name,
		"category": category,
		"reason": reason,
		"portrait": portrait_of(s, prec),
	}


## Read-only. Pure starter discovery returning categorized notable cultivators across
## `"prodigies"` (top rising/high-realm cultivators), `"relics"` (current legendary artifact holders
## from `w_world_ledgers.artifacts`), and `"successors"` (aging sect masters & heirs).
## Each entry includes `pid`, `name`, `realm_index`, `realm_label`, `sect_name`, `place_id`,
## `place_name`, `category`, `reason`, and `portrait`. Safe when `s.player == null`.
static func ones_to_watch(s: GameSession, limit: int = 24) -> Array:
	if s == null or s.db == null:
		return []
	var max_n: int = maxi(1, limit)
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var player_id: String = s.player.id if s.player != null else ""
	var otw_slot: String = "ones_to_watch:" + str(max_n)
	var otw_key: Array = [s.state_revision, max_n, player_id, db.count("people"), db.count("sects"), _active_locale_code(_active_l10n_provider(null))]
	var otw_hit: Variant = s.cache_get(otw_slot, null)
	if otw_hit is Dictionary and (otw_hit as Dictionary).get("key", null) == otw_key:
		return ((otw_hit as Dictionary)["data"] as Array).duplicate(true)

	var living_people: Array = []
	var living_by_id: Dictionary = {}
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid == "" or pid == player_id or bool(p.get("is_player", false)):
			continue
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		living_people.append(p)
		living_by_id[pid] = p

	# 1. Relics: current living legendary artifact holders from w_world_ledgers.artifacts.
	var otw_provider: Object = _active_l10n_provider(null)
	var relic_cands: Array = []
	var relic_seen: Dictionary = {}
	var led: Dictionary = db.peek_record("world", _WorldLedgers.WORLD_ID)
	var arts_v: Variant = led.get("artifacts", null)
	if arts_v is Dictionary:
		var art_keys: Array = (arts_v as Dictionary).keys()
		art_keys.sort()
		for iid_v in art_keys:
			var iid: String = str(iid_v)
			var raw_art: Variant = (arts_v as Dictionary)[iid_v]
			if not (raw_art is Dictionary):
				continue
			var art: Dictionary = raw_art as Dictionary
			var rt_item: Dictionary = db.peek_record("items", iid)
			var holder_id: String = ""
			if not rt_item.is_empty():
				var oid: String = str(rt_item.get("owner_id", "")).strip_edges()
				if living_by_id.has(oid):
					holder_id = oid
			if holder_id == "":
				var evs: Array = Array(art.get("events", []))
				if not evs.is_empty():
					var last_ev: Dictionary = evs[evs.size() - 1] as Dictionary
					if str(last_ev.get("kind", "")) != "lost":
						var lpid: String = str(last_ev.get("person_id", "")).strip_edges()
						if living_by_id.has(lpid):
							holder_id = lpid
			if holder_id == "" or relic_seen.has(holder_id):
				continue
			relic_seen[holder_id] = true
			var hrec: Dictionary = living_by_id[holder_id] as Dictionary
			var aname: String = str(art.get("name", rt_item.get("name", iid))).strip_edges()
			var hsid: String = str(hrec.get("sect_id", "")).strip_edges()
			var hsname: String = str(db.peek_record("sects", hsid).get("name", "")) if hsid != "" else ""
			var rsn: String = _l10n_t(otw_provider, "ui.spotlight.reason.holds_relic_sect", "Holds {artifact} · {sect}", {"artifact": aname, "sect": hsname}) if hsname != "" else _l10n_t(otw_provider, "ui.spotlight.reason.holds_relic", "Holds {artifact}", {"artifact": aname})
			relic_cands.append({"prec": hrec, "realm_index": int(hrec.get("realm_index", 0)), "pid": holder_id, "reason": rsn})
	relic_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["realm_index"]) > int(b["realm_index"]) if int(a["realm_index"]) != int(b["realm_index"]) else str(a["pid"]) < str(b["pid"]))

	# 2. Successors: aging sect masters & senior heirs/disciples of active sects.
	var succ_cands: Array = []
	var succ_seen: Dictionary = {}
	var active_sects_by_id: Dictionary = {}
	var leader_age_ratio_by_sect: Dictionary = {}
	for raw_s in db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var srec: Dictionary = raw_s as Dictionary
		if str(srec.get("status", "active")) != "active":
			continue
		var sid: String = str(srec.get("id", "")).strip_edges()
		if sid == "":
			continue
		active_sects_by_id[sid] = srec
		var lid: String = str(srec.get("leader_id", "")).strip_edges()
		if lid == "" or not living_by_id.has(lid):
			continue
		var lrec: Dictionary = living_by_id[lid] as Dictionary
		var l_ri: int = int(lrec.get("realm_index", 0))
		var l_age: float = float(lrec.get("age", 0.0))
		var l_span: float = 120.0
		if gd != null:
			var r_def: Dictionary = gd.realm(l_ri)
			l_span = maxf(60.0, float(r_def.get("lifespan", 120.0)))
		var ratio: float = l_age / l_span
		leader_age_ratio_by_sect[sid] = ratio
		if not succ_seen.has(lid):
			succ_seen[lid] = true
			var is_aging: bool = ratio >= 0.55 or l_age >= 80.0
			var rsn_m: String = _l10n_t(otw_provider, "ui.spotlight.reason.aging_sect_master", "Aging Sect Master · Age {age}", {"age": int(l_age)}) if is_aging else _l10n_t(otw_provider, "ui.spotlight.reason.sect_master", "Sect Master · Age {age}", {"age": int(l_age)})
			succ_cands.append({"prec": lrec, "score": (200.0 if is_aging else 80.0) + ratio * 100.0 + float(l_ri) * 15.0, "pid": lid, "reason": rsn_m})
	# Also surface senior elders / heirs of active sects (prioritizing sects with aging masters).
	for p_v in living_people:
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		if succ_seen.has(pid):
			continue
		var sid: String = str(p.get("sect_id", "")).strip_edges()
		if sid == "" or not active_sects_by_id.has(sid):
			continue
		var srec: Dictionary = active_sects_by_id[sid] as Dictionary
		var lid: String = str(srec.get("leader_id", "")).strip_edges()
		var rank_s: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
		var is_direct_heir: bool = (
			(lid != "" and (str(p.get("master_id", "")) == lid or str(p.get("parent_id", "")) == lid))
			or rank_s in ["pho_tong_chu", "truong_lao", "chan_truyen", "de_tu_chan_truyen", "heir"]
		)
		if not is_direct_heir:
			continue
		succ_seen[pid] = true
		var l_ratio: float = float(leader_age_ratio_by_sect.get(sid, 0.3))
		var ridx: int = int(p.get("realm_index", 0))
		var p_age_i: int = int(float(p.get("age", 0.0)))
		succ_cands.append({"prec": p, "score": 90.0 + l_ratio * 90.0 + float(ridx) * 20.0, "pid": pid, "reason": _l10n_t(otw_provider, "ui.spotlight.reason.sect_elder", "Heir & Senior · Age {age}", {"age": p_age_i})})
	succ_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"]) if not is_equal_approx(float(a["score"]), float(b["score"])) else str(a["pid"]) < str(b["pid"]))

	# 3. Prodigies: top rising / high-realm living cultivators.
	var prod_cands: Array = []
	for p_v in living_people:
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		var ridx: int = int(p.get("realm_index", 0))
		var stg: int = int(p.get("stage", 0))
		var age_f: float = float(p.get("age", 25.0))
		var cast_bonus: float = 25.0 if str(p.get("cast_key", "")).strip_edges() != "" else 0.0
		var score: float = float(ridx) * 100.0 + float(stg) * 18.0 + cast_bonus - age_f * 0.25
		var sid: String = str(p.get("sect_id", "")).strip_edges()
		var rank_p: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
		var rsn_p: String = (
			_l10n_t(otw_provider, "ui.spotlight.reason.sect_master", "Sect Master · Age {age}", {"age": int(age_f)}) if (sid != "" and rank_p == "tong_chu")
			else (_l10n_t(otw_provider, "ui.spotlight.reason.sect_elder", "Heir & Senior · Age {age}", {"age": int(age_f)}) if (sid != "" and rank_p in ["pho_tong_chu", "truong_lao", "chan_truyen", "de_tu_chan_truyen", "heir"])
			else (_l10n_t(otw_provider, "ui.spotlight.reason.rising_prodigy", "Rising Prodigy · Age {age}", {"age": int(age_f)}) if (sid != "" and age_f < (150.0 if ridx >= 2 else 65.0))
			else (_l10n_t(otw_provider, "ui.spotlight.reason.sect_senior", "Senior Cultivator · Age {age}", {"age": int(age_f)}) if sid != ""
			else (_l10n_t(otw_provider, "ui.spotlight.reason.unattached_master", "Unattached Master · Age {age}", {"age": int(age_f)}) if ridx >= 3
			else _l10n_t(otw_provider, "ui.spotlight.reason.rogue_cultivator", "Rogue Cultivator · Age {age}", {"age": int(age_f)})))))
		)
		prod_cands.append({
			"prec": p,
			"score": score,
			"realm_index": ridx,
			"pid": pid,
			"reason": rsn_p,
		})
	prod_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if not is_equal_approx(sa, sb):
			return sa > sb
		var ra: int = int(a["realm_index"])
		var rb: int = int(b["realm_index"])
		if ra != rb:
			return ra > rb
		return str(a["pid"]) < str(b["pid"])
	)

	# 3b. Arc Leads: living participants headlining active emergent arcs (`world:w_npc_arcs`).
	var arc_lead_cands: Array = []
	var arc_lead_seen: Dictionary = {}
	var arcs_rec_otw: Dictionary = db.peek_record("world", "w_npc_arcs")
	var active_arcs_v: Variant = arcs_rec_otw.get("active", null)
	if active_arcs_v is Array and not (active_arcs_v as Array).is_empty():
		for raw_arc in active_arcs_v as Array:
			if not (raw_arc is Dictionary):
				continue
			var arc_d: Dictionary = raw_arc as Dictionary
			var fam_id: String = str(arc_d.get("family", "")).strip_edges().to_lower()
			var fam_lbl: String = _arc_family_display_label(otw_provider, fam_id)
			var stg_i: int = clampi(int(arc_d.get("stage", 1)), 1, 4)
			var role_pairs: Array = _extract_arc_role_pairs(arc_d.get("roles", null))
			for rp_v in role_pairs:
				var rp: Dictionary = rp_v as Dictionary
				var apid: String = str(rp.get("pid", "")).strip_edges()
				if apid == "" or arc_lead_seen.has(apid) or not living_by_id.has(apid):
					continue
				arc_lead_seen[apid] = true
				var aprec: Dictionary = living_by_id[apid] as Dictionary
				var a_ridx: int = int(aprec.get("realm_index", 0))
				var stage_txt: String = _l10n_t(
					otw_provider,
					"ui.arcs.climax_imminent" if stg_i == 3 else "ui.arcs.stage_badge",
					"Climax Imminent" if stg_i == 3 else "Stage {stage}/4",
					{"stage": stg_i}
				)
				var rsn_a: String = _l10n_t(otw_provider, "ui.spotlight.reason.active_drama", "{family} · {stage}", {"family": fam_lbl, "stage": stage_txt})
				arc_lead_cands.append({"prec": aprec, "score": float(stg_i) * 100.0 + (50.0 if stg_i == 3 else 0.0) + float(a_ridx) * 15.0, "pid": apid, "reason": rsn_a})
		arc_lead_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["score"]) > float(b["score"]) if not is_equal_approx(float(a["score"]), float(b["score"])) else str(a["pid"]) < str(b["pid"]))

	# 4. Balanced selection across all active categories up to `limit` with zero duplicate pids.
	var buckets: Array = [
		["prodigies", prod_cands],
		["relics", relic_cands],
		["successors", succ_cands],
	]
	if not arc_lead_cands.is_empty():
		buckets.insert(1, ["arc_leads", arc_lead_cands])
	var per_cat: int = maxi(1, int(ceilf(float(max_n) / float(buckets.size()))))
	var out: Array = []
	var used_pids: Dictionary = {}
	for spec in buckets:
		var cat: String = str(spec[0])
		var arr: Array = spec[1] as Array
		var added: int = 0
		for c_v in arr:
			if added >= per_cat or out.size() >= max_n:
				break
			var cd: Dictionary = c_v as Dictionary
			var pid: String = str(cd["pid"])
			if used_pids.has(pid):
				continue
			used_pids[pid] = true
			out.append(_otw_person_entry(s, cd["prec"] as Dictionary, cat, str(cd["reason"])))
			added += 1
	# Fill any remaining slots if one category had fewer than `per_cat` entries.
	if out.size() < max_n:
		for spec in buckets:
			var cat: String = str(spec[0])
			var arr: Array = spec[1] as Array
			for c_v in arr:
				if out.size() >= max_n:
					break
				var cd: Dictionary = c_v as Dictionary
				var pid: String = str(cd["pid"])
				if used_pids.has(pid):
					continue
				used_pids[pid] = true
				out.append(_otw_person_entry(s, cd["prec"] as Dictionary, cat, str(cd["reason"])))
	s.cache_put(otw_slot, {"key": otw_key, "data": out})
	return out.duplicate(true)


# --- God Mode & Possession Read-Only Queries & Previews (EPIC-OG-02 Stories 2.1 & 2.2, ADR-0017 §6.4) ---


static func _is_person_watched_ro(db: WorldDB, rec: Dictionary, pid: String) -> bool:
	if bool(rec.get("observer_watched", false)):
		return true
	if db == null or pid == "":
		return false
	var obs: Dictionary = db.peek_record("world", "w_observer_state")
	for raw_e in Array(obs.get("watchlist_npcs", [])):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if str(ed.get("pid", ed.get("id", ""))) == pid:
				return true
		elif raw_e is String and str(raw_e) == pid:
			return true
	return false


static func _person_rating_and_power_ro(
	s: GameSession, rec: Dictionary, is_live_player: bool = false
) -> Dictionary:
	var ridx: int = clampi(
		int(rec.get("realm_index", 0)),
		0,
		maxi(0, s.gd.realms().size() - 1) if (s != null and s.gd != null and not s.gd.realms().is_empty()) else 4
	)
	var stg: int = maxi(0, int(rec.get("stage", 0)))
	if s != null and s.ratings != null and s.ratings_on() and not bool(rec.get("compacted", false)):
		var src: Dictionary = (
			s.player.to_dict()
			if (is_live_player and s.player != null)
			else rec
		)
		var r_rec: Dictionary = s.ratings.peek_person(src)
		var r_val: float = float(r_rec.get("base", 0.0)) + float(r_rec.get("offset", 0.0))
		var p_num: float = float(s.ratings.ladder.power_number(r_val))
		return {
			"has_rating": true,
			"rating": snappedf(r_val, 0.1),
			"power": p_num,
			"state": str(r_rec.get("state", RatingService.PROVISIONAL)),
		}
	var pw: float = float(rec.get("power", 0.0))
	if pw <= 0.0:
		pw = pow(4.0, float(ridx)) * (50.0 + float(stg) * 15.0)
	return {
		"has_rating": false,
		"rating": 0.0,
		"power": snappedf(pw, 0.1),
		"state": "",
	}


static func _person_lifespan_ro(
	s: GameSession, rec: Dictionary, is_live_player: bool = false
) -> float:
	if s == null or s.gd == null:
		return 100.0
	var max_r: int = maxi(0, s.gd.realms().size() - 1) if not s.gd.realms().is_empty() else 4
	if is_live_player and s.player != null:
		var c_pl: Character = s.player
		var sh_pl: StatSheet = s.sheet()
		var base_pl: float = (
			CultivationRules.lifespan(c_pl, s.gd, sh_pl).total
			if sh_pl != null
			else float(s.gd.realm(clampi(c_pl.realm_index, 0, max_r)).get("lifespan", 100.0))
		)
		if c_pl.lifespan_bonus < 0.0:
			base_pl += c_pl.lifespan_bonus
		return maxf(1.0, snappedf(base_pl, 0.1))
	var ridx: int = clampi(int(rec.get("realm_index", 0)), 0, max_r)
	var lb: float = float(rec.get("lifespan_bonus", 0.0))
	if not bool(rec.get("compacted", false)) and s.builds != null:
		var c_tmp: Character = Character.from_dict(rec)
		var sh_tmp: StatSheet = s.builds.sheet_of(c_tmp)
		var life_v: float = (
			CultivationRules.lifespan(c_tmp, s.gd, sh_tmp).total
			if sh_tmp != null
			else float(s.gd.realm(ridx).get("lifespan", 100.0))
		)
		if lb < 0.0:
			life_v += lb
		return maxf(1.0, snappedf(life_v, 0.1))
	var base_life: float = float(s.gd.realm(ridx).get("lifespan", 100.0))
	var eff_life: float = (
		base_life + CultivationRules.lifespan_bonus_curved(s.gd, ridx, lb)
		if lb > 0.0
		else base_life + lb
	)
	return maxf(1.0, snappedf(eff_life, 0.1))


static func _possession_host_summary(
	s: GameSession, rec: Dictionary, is_live_player: bool, prior_set: Dictionary
) -> Dictionary:
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var max_r: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	var pid: String = s.player.id if (is_live_player and s.player != null) else str(rec.get("id", "")).strip_edges()
	var compacted: bool = bool(rec.get("compacted", false)) and not is_live_player
	var name_s: String = s.player.name if (is_live_player and s.player != null) else str(rec.get("name", pid))
	var ridx: int = clampi(
		s.player.realm_index if (is_live_player and s.player != null) else int(rec.get("realm_index", 0)),
		0,
		max_r
	)
	var stg: int = maxi(0, s.player.stage if (is_live_player and s.player != null) else int(rec.get("stage", 0)))
	var rdef: Dictionary = gd.realm(ridx)
	var rname: String = str(rdef.get("name", gd.realm_label(ridx, stg)))
	var rlabel: String = gd.realm_label(ridx, stg)
	var age_f: float = (
		float(s.player.age)
		if (is_live_player and s.player != null)
		else float(rec.get("age", 0.0))
	)
	var life_f: float = _person_lifespan_ro(s, rec, is_live_player)
	var sid: String = (
		str(s.player.sect_id).strip_edges()
		if (is_live_player and s.player != null)
		else str(rec.get("sect_id", "")).strip_edges()
	)
	var srec: Dictionary = db.peek_record("sects", sid) if sid != "" else {}
	var sname: String = str(srec.get("name", "")) if not srec.is_empty() else ""
	var loc_id: String = (
		str(s.player.location_id).strip_edges()
		if (is_live_player and s.player != null)
		else str(rec.get("location_id", rec.get("home_id", ""))).strip_edges()
	)
	var pl_rec: Dictionary = db.peek_record("places", loc_id) if loc_id != "" else {}
	var pl_name: String = str(pl_rec.get("name", "")) if not pl_rec.is_empty() else ""
	var lt_float: float = (
		float(s.player.linh_thach)
		if (is_live_player and s.player != null)
		else maxf(0.0, db.peek_purse(pid))
	)
	var lt_floor: int = int(floor(maxf(0.0, lt_float)))
	var rp: Dictionary = _person_rating_and_power_ro(s, rec, is_live_player)
	var nt_dict: Dictionary = {}
	if not compacted:
		if is_live_player and s.player != null:
			nt_dict = s.player.npc_traits
		elif rec.get("npc_traits", null) is Dictionary:
			nt_dict = rec.get("npc_traits") as Dictionary
	var traits_arr: Array = traits_view(gd, nt_dict, _QCommon.icon_cache(s)) if not compacted else []
	var natal_id: String = (
		str(s.player.natal_item_id).strip_edges()
		if (is_live_player and s.player != null)
		else str(rec.get("natal_item_id", "")).strip_edges()
	)
	var natal_rec: Dictionary = db.peek_record("items", natal_id) if natal_id != "" else {}
	var natal_name: String = str(natal_rec.get("name", "")) if not natal_rec.is_empty() else ""
	var tie_cnt: int = db.ties_of(pid).size() if (not compacted and pid != "") else 0
	var item_cnt: int = db.items_of(pid).size() if (not compacted and pid != "") else 0
	var is_prior: bool = bool(rec.get("prior_player", false)) or prior_set.has(pid)
	return {
		"id": pid,
		"name": name_s,
		"realm_index": ridx,
		"realm_name": rname,
		"realm_label": rlabel,
		"stage": stg,
		"age": snappedf(age_f, 0.01),
		"lifespan": life_f,
		"sect_id": sid,
		"sect_name": sname,
		"location_id": loc_id,
		"place_name": pl_name,
		"linh_thach": lt_float,
		"linh_thach_floor": lt_floor,
		"power_estimate": float(rp.get("power", 0.0)),
		"traits": traits_arr,
		"natal_item_id": natal_id,
		"natal_item_name": natal_name,
		"tie_count": tie_cnt,
		"item_count": item_cnt,
		"is_prior_player": is_prior,
	}


static func _event_id_numeric(eid: String) -> int:
	if eid.length() > 1 and eid.substr(1).is_valid_int():
		return int(eid.substr(1))
	return -1


## Read-only. Pre-possession host comparison card DTO for the God Mode Incarnate tab and
## CharacterWindow `[Possess]` modal (`ADR-0017` §6.4, `AC-OG-14`, `AC-OG-15`).
## Validates target possession eligibility, populates `target`, `current_host` (plus `diff` when
## embodied), `prior_hosts` / `previous_host_id` / `can_return_to_previous_host` from
## `world:w_meta.prior_player_ids`, and `requires_sandbox_consent`. Strictly read-only and safe
## when `s.player == null`.
static func possession_compare(s: GameSession, pid: String) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {
			"ok": false,
			"reason": "missing_context",
			"can_possess": false,
			"blocked_reason": "missing_context",
			"target": {},
			"current_host": {},
			"diff": {},
			"prior_hosts": [],
			"previous_host_id": "",
			"can_return_to_previous_host": false,
			"requires_sandbox_consent": true,
		}
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var clean_pid: String = pid.strip_edges()
	var requires_consent: bool = not _is_sandbox_mode(s)

	# Build Return to Previous Host candidates from w_meta.prior_player_ids strictly via peek_record.
	var w_meta: Dictionary = db.peek_record("world", "w_meta")
	var raw_priors: Array = Array(w_meta.get("prior_player_ids", []))
	var prior_set: Dictionary = {}
	var prior_hosts: Array = []
	var seen_prior: Dictionary = {}
	var cur_player_id: String = s.player.id if s.player != null else ""
	var max_r: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	for raw_pp in raw_priors:
		var ppid: String = str(raw_pp).strip_edges()
		if ppid == "" or seen_prior.has(ppid):
			continue
		seen_prior[ppid] = true
		prior_set[ppid] = true
		if ppid == cur_player_id:
			continue
		var prec: Dictionary = db.peek_record("people", ppid)
		if prec.is_empty():
			continue
		if (
			not bool(prec.get("alive", false))
			or bool(prec.get("is_beast", false))
			or bool(prec.get("compacted", false))
			or bool(prec.get("archived_stub", false))
			or str(prec.get("name", "")).strip_edges() == ""
		):
			continue
		if bool(prec.get("is_player", false)):
			continue
		var pridx: int = clampi(int(prec.get("realm_index", 0)), 0, max_r)
		var pstg: int = maxi(0, int(prec.get("stage", 0)))
		var psid: String = str(prec.get("sect_id", "")).strip_edges()
		var psname: String = str(db.peek_record("sects", psid).get("name", "")) if psid != "" else ""
		var ploc: String = str(prec.get("location_id", prec.get("home_id", ""))).strip_edges()
		var plname: String = str(db.peek_record("places", ploc).get("name", "")) if ploc != "" else ""
		prior_hosts.append({
			"id": ppid,
			"name": str(prec.get("name", ppid)),
			"realm_index": pridx,
			"realm_name": str(gd.realm(pridx).get("name", gd.realm_label(pridx, pstg))),
			"stage": pstg,
			"sect_id": psid,
			"sect_name": psname,
			"location_id": ploc,
			"place_name": plname,
		})
	var previous_host_id: String = (
		str((prior_hosts[prior_hosts.size() - 1] as Dictionary).get("id", ""))
		if not prior_hosts.is_empty()
		else ""
	)
	var can_return_prev: bool = previous_host_id != "" and s.player == null

	var current_host: Dictionary = {}
	if s.player != null:
		var cur_rec: Dictionary = db.peek_record("people", cur_player_id)
		current_host = _possession_host_summary(s, cur_rec, true, prior_set)

	if clean_pid == "":
		return {
			"ok": false,
			"reason": "missing_person_id",
			"can_possess": false,
			"blocked_reason": "missing_person_id",
			"target": {},
			"current_host": current_host,
			"diff": {},
			"prior_hosts": prior_hosts,
			"previous_host_id": previous_host_id,
			"can_return_to_previous_host": can_return_prev,
			"requires_sandbox_consent": requires_consent,
		}.duplicate(true)

	var rec: Dictionary = db.peek_record("people", clean_pid)
	if rec.is_empty():
		return {
			"ok": false,
			"reason": "unknown_person",
			"can_possess": false,
			"blocked_reason": "unknown_person",
			"target": {},
			"current_host": current_host,
			"diff": {},
			"prior_hosts": prior_hosts,
			"previous_host_id": previous_host_id,
			"can_return_to_previous_host": can_return_prev,
			"requires_sandbox_consent": requires_consent,
		}.duplicate(true)

	var blocked_reason: String = ""
	if (
		bool(rec.get("compacted", false))
		or bool(rec.get("archived_stub", false))
		or str(rec.get("name", "")).strip_edges() == ""
	):
		blocked_reason = "target_compacted_stub"
	elif not bool(rec.get("alive", false)):
		blocked_reason = "target_dead"
	elif bool(rec.get("is_beast", false)):
		blocked_reason = "target_is_beast"
	elif s.player != null or bool(rec.get("is_player", false)):
		blocked_reason = "already_embodied"

	var target_is_live_player: bool = s.player != null and clean_pid == cur_player_id
	var target_summary: Dictionary = _possession_host_summary(s, rec, target_is_live_player, prior_set)
	var diff_out: Dictionary = {}
	if not current_host.is_empty():
		diff_out = {
			"realm_delta": int(target_summary.get("realm_index", 0)) - int(current_host.get("realm_index", 0)),
			"linh_thach_delta": snappedf(
				float(target_summary.get("linh_thach", 0.0)) - float(current_host.get("linh_thach", 0.0)),
				0.01
			),
			"linh_thach_floor_delta": (
				int(target_summary.get("linh_thach_floor", 0)) - int(current_host.get("linh_thach_floor", 0))
			),
			"age_delta": snappedf(
				float(target_summary.get("age", 0.0)) - float(current_host.get("age", 0.0)),
				0.01
			),
		}

	var can_possess: bool = blocked_reason == ""
	return {
		"ok": true,
		"reason": blocked_reason,
		"can_possess": can_possess,
		"blocked_reason": blocked_reason,
		"target": target_summary,
		"current_host": current_host,
		"diff": diff_out,
		"prior_hosts": prior_hosts,
		"previous_host_id": previous_host_id,
		"can_return_to_previous_host": can_return_prev,
		"requires_sandbox_consent": requires_consent,
	}.duplicate(true)


## Read-only. Pre-duel odds preview card DTO (`ADR-0017` §6.4, `AC-OG-19`).
## Rejects invalid, identical, dead, beast, or embodied-player fighters cleanly without mutating
## `WorldDB`, `ratings`, or `session.rng`. Uses logistic Elo/rating odds via
## [method RatingService.peek_person] when ratings are enabled, or a deterministic power ratio
## fallback otherwise, clamped to `[0.05, 0.95]`. Safe when `s.player == null`.
static func preview_duel_odds(s: GameSession, a_id: String, b_id: String) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {"ok": false, "reason": "missing_context"}
	var aid: String = a_id.strip_edges()
	var bid: String = b_id.strip_edges()
	if aid == "" or bid == "":
		return {"ok": false, "reason": "missing_fighter_id"}
	if aid == bid:
		return {"ok": false, "reason": "identical_fighters"}

	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var ppl_view: Dictionary = db.table_view("people")
	var rec_a_v: Variant = ppl_view.get(aid, null)
	if not (rec_a_v is Dictionary) or (rec_a_v as Dictionary).is_empty():
		return {"ok": false, "reason": "unknown_fighter_a", "a_id": aid, "b_id": bid}
	var rec_a: Dictionary = rec_a_v as Dictionary
	var rec_b_v: Variant = ppl_view.get(bid, null)
	if not (rec_b_v is Dictionary) or (rec_b_v as Dictionary).is_empty():
		return {"ok": false, "reason": "unknown_fighter_b", "a_id": aid, "b_id": bid}
	var rec_b: Dictionary = rec_b_v as Dictionary

	if (
		not bool(rec_a.get("alive", false))
		or bool(rec_a.get("compacted", false))
		or not bool(rec_b.get("alive", false))
		or bool(rec_b.get("compacted", false))
	):
		return {"ok": false, "reason": "target_dead", "a_id": aid, "b_id": bid}
	if bool(rec_a.get("is_beast", false)) or bool(rec_b.get("is_beast", false)):
		return {"ok": false, "reason": "target_is_beast", "a_id": aid, "b_id": bid}
	if (
		(s.player != null and (aid == s.player.id or bid == s.player.id))
		or bool(rec_a.get("is_player", false))
		or bool(rec_b.get("is_player", false))
	):
		return {"ok": false, "reason": "cannot_target_embodied_player", "a_id": aid, "b_id": bid}

	var rp_a: Dictionary = _person_rating_and_power_ro(s, rec_a, false)
	var rp_b: Dictionary = _person_rating_and_power_ro(s, rec_b, false)
	var has_rating: bool = bool(rp_a.get("has_rating", false)) and bool(rp_b.get("has_rating", false))
	var ra_val: float = float(rp_a.get("rating", 0.0))
	var rb_val: float = float(rp_b.get("rating", 0.0))
	var pa_val: float = float(rp_a.get("power", 0.0))
	var pb_val: float = float(rp_b.get("power", 0.0))

	var combat_cfg: Dictionary = gd.combat()
	var duel_cfg: Dictionary = (
		combat_cfg.get("duel", {}) as Dictionary
		if combat_cfg.get("duel", null) is Dictionary
		else {}
	)
	var floor_v: float = float(duel_cfg.get("injured_power_floor", 0.4))
	var kv_pp: float = float(duel_cfg.get("khi_van_per_point", 0.002))
	var tp_a: Dictionary = rec_a.get("thien_phu", {}) as Dictionary if rec_a.get("thien_phu", null) is Dictionary else {}
	var tp_b: Dictionary = rec_b.get("thien_phu", {}) as Dictionary if rec_b.get("thien_phu", null) is Dictionary else {}
	var kv_a: float = float(tp_a.get("khi_van", 50.0))
	var kv_b: float = float(tp_b.get("khi_van", 50.0))

	var a_win_chance: float = 0.5
	if has_rating:
		var he_v: Variant = s.ratings.knob("health_elo") if s.ratings != null else null
		var he: float = float(he_v) if he_v != null else 400.0
		var roll_a: float = ra_val + he * log(maxf(float(rec_a.get("vitality", 1.0)), floor_v)) / log(10.0)
		var roll_b: float = rb_val + he * log(maxf(float(rec_b.get("vitality", 1.0)), floor_v)) / log(10.0)
		a_win_chance = clampf(PanelSearch.expected(roll_a, roll_b) + (kv_a - kv_b) * kv_pp, 0.05, 0.95)
	else:
		var pa_eff: float = maxf(1.0, pa_val * maxf(floor_v, float(rec_a.get("vitality", 1.0))))
		var pb_eff: float = maxf(1.0, pb_val * maxf(floor_v, float(rec_b.get("vitality", 1.0))))
		var est_a: float = 800.0 * log(pa_eff) / log(10.0)
		var est_b: float = 800.0 * log(pb_eff) / log(10.0)
		a_win_chance = clampf(PanelSearch.expected(est_a, est_b) + (kv_a - kv_b) * kv_pp, 0.05, 0.95)
	var b_win_chance: float = 1.0 - a_win_chance

	var max_r: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	var realm_a: int = clampi(int(rec_a.get("realm_index", 0)), 0, max_r)
	var realm_b: int = clampi(int(rec_b.get("realm_index", 0)), 0, max_r)
	var stage_a: int = maxi(0, int(rec_a.get("stage", 0)))
	var stage_b: int = maxi(0, int(rec_b.get("stage", 0)))
	var sid_a: String = str(rec_a.get("sect_id", "")).strip_edges()
	var sid_b: String = str(rec_b.get("sect_id", "")).strip_edges()
	var sects_view: Dictionary = db.table_view("sects")
	var srec_a: Dictionary = sects_view.get(sid_a, {}) as Dictionary if (sid_a != "" and sects_view.get(sid_a) is Dictionary) else {}
	var srec_b: Dictionary = sects_view.get(sid_b, {}) as Dictionary if (sid_b != "" and sects_view.get(sid_b) is Dictionary) else {}
	var sname_a: String = str(srec_a.get("name", "")) if not srec_a.is_empty() else ""
	var sname_b: String = str(srec_b.get("name", "")) if not srec_b.is_empty() else ""
	var name_a: String = str(rec_a.get("name", aid))
	var name_b: String = str(rec_b.get("name", bid))

	var is_upset_candidate: bool = (
		(realm_a < realm_b and a_win_chance >= 0.25)
		or (realm_b < realm_a and b_win_chance >= 0.25)
		or (absf(a_win_chance - 0.5) <= 0.15)
	)
	var provider: Object = _active_l10n_provider(null)
	var is_en: bool = _is_god_l10n_en(provider, {})
	var leader_risk_parts: PackedStringArray = PackedStringArray()
	if not srec_a.is_empty() and str(srec_a.get("leader_id", "")) == aid:
		leader_risk_parts.append(
			("%s leads %s" if is_en else "%s là tông chủ %s") % [name_a, sname_a]
		)
	if not srec_b.is_empty() and str(srec_b.get("leader_id", "")) == bid:
		leader_risk_parts.append(
			("%s leads %s" if is_en else "%s là tông chủ %s") % [name_b, sname_b]
		)

	var fav_name: String = name_a if a_win_chance >= b_win_chance else name_b
	var dog_name: String = name_b if a_win_chance >= b_win_chance else name_a
	var lethal_risk_key: String = "ui.god.duel_risk.favored"
	var lethal_risk_note: String = ""
	if a_win_chance >= 0.80 or b_win_chance >= 0.80:
		lethal_risk_key = "ui.god.duel_risk.lopsided"
		var fb_lop: String = (
			"Heavily favored for {fav}; lethal duel carries severe death risk for {dog}."
			if is_en
			else "{fav} áp đảo hoàn toàn; sinh tử chiến mang nguy cơ vẫn lạc cực cao cho {dog}."
		)
		lethal_risk_note = _l10n_t(
			provider, lethal_risk_key, fb_lop, {"fav": fav_name, "dog": dog_name, "a": name_a, "b": name_b}
		)
	elif absf(a_win_chance - 0.5) <= 0.15:
		lethal_risk_key = "ui.god.duel_risk.even"
		var fb_even: String = (
			"Closely matched contest; lethal duel puts both cultivators at high risk of death."
			if is_en
			else "Thực lực ngang tài ngang sức; sinh tử chiến đặt cả hai tu sĩ vào nguy cơ vẫn lạc cao."
		)
		lethal_risk_note = _l10n_t(
			provider, lethal_risk_key, fb_even, {"fav": fav_name, "dog": dog_name, "a": name_a, "b": name_b}
		)
	else:
		lethal_risk_key = "ui.god.duel_risk.favored"
		var fb_fav: String = (
			"{fav} holds the advantage, though {dog} retains a real upset chance in a lethal duel."
			if is_en
			else "{fav} chiếm ưu thế, nhưng {dog} vẫn còn cơ hội lật ngược thế trận trong sinh tử chiến."
		)
		lethal_risk_note = _l10n_t(
			provider, lethal_risk_key, fb_fav, {"fav": fav_name, "dog": dog_name, "a": name_a, "b": name_b}
		)
	if not leader_risk_parts.is_empty():
		var warn_fb: String = (
			"Sect succession risk: {leaders}."
			if is_en
			else "Nguy cơ biến động tông chủ: {leaders}."
		)
		lethal_risk_note += " " + _l10n_t(
			provider,
			"ui.god.duel_risk.lethal_warning",
			warn_fb,
			{"leaders": "; ".join(leader_risk_parts)}
		)

	return {
		"ok": true,
		"a": {
			"id": aid,
			"name": name_a,
			"realm_index": realm_a,
			"realm_name": str(gd.realm(realm_a).get("name", gd.realm_label(realm_a, stage_a))),
			"stage": stage_a,
			"rating": ra_val,
			"power": pa_val,
			"sect_id": sid_a,
			"sect_name": sname_a,
			"watched": _is_person_watched_ro(db, rec_a, aid),
		},
		"b": {
			"id": bid,
			"name": name_b,
			"realm_index": realm_b,
			"realm_name": str(gd.realm(realm_b).get("name", gd.realm_label(realm_b, stage_b))),
			"stage": stage_b,
			"rating": rb_val,
			"power": pb_val,
			"sect_id": sid_b,
			"sect_name": sname_b,
			"watched": _is_person_watched_ro(db, rec_b, bid),
		},
		"a_win_chance": a_win_chance,
		"b_win_chance": b_win_chance,
		"lethal_risk_key": lethal_risk_key,
		"lethal_risk_note": lethal_risk_note,
		"is_upset_candidate": is_upset_candidate,
		"irreversible_if_lethal": true,
		"rating_backed": has_rating,
	}.duplicate(true)


## Read-only. Wrapper around [method TribulationRunner.estimate_npc_odds] returning a deep copy
## enriched with `{name, watched, irreversible: true}` (`ADR-0017` §6.4, `AC-OG-20`).
## Rejects the embodied player with `{ok: false, reason: "cannot_target_embodied_player"}`.
## Safe when `s.player == null`.
static func preview_tribulation_odds(
	s: GameSession, pid: String, step_id: String = ""
) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {"ok": false, "reason": "missing_context"}
	var clean_pid: String = pid.strip_edges()
	if clean_pid == "":
		return {"ok": false, "reason": "invalid_args"}
	if s.player != null and clean_pid == s.player.id:
		return {
			"ok": false,
			"reason": "cannot_target_embodied_player",
			"person_id": clean_pid,
		}
	var ppl_view: Dictionary = s.db.table_view("people")
	var rec_v: Variant = ppl_view.get(clean_pid, null)
	var rec: Dictionary = rec_v as Dictionary if rec_v is Dictionary else {}
	if not rec.is_empty() and bool(rec.get("is_player", false)):
		return {
			"ok": false,
			"reason": "cannot_target_embodied_player",
			"person_id": clean_pid,
		}
	var odds: Dictionary = TribulationRunner.estimate_npc_odds(s.db, s.gd, clean_pid, step_id, s.tree)
	if not bool(odds.get("ok", false)):
		var fail_out: Dictionary = odds.duplicate(true)
		if str(fail_out.get("reason", "")) == "player_target":
			fail_out["reason"] = "cannot_target_embodied_player"
		return fail_out
	var out: Dictionary = odds.duplicate(true)
	out["name"] = str(rec.get("name", clean_pid))
	out["watched"] = _is_person_watched_ro(s.db, rec, clean_pid)
	out["irreversible"] = true
	return out.duplicate(true)


## Read-only. Pure before/after realized delta preview for any God Mode operation (`ADR-0017` §2).
## Delegates dynamically to `res://src/gameplay/session/god_mode_ops.gd`'s static `preview` method
## when available, returning a deep copy or `{ok: false, reason: "god_mode_ops_unavailable"}`.
## Safe when `s.player == null`.
static func god_mode_preview(
	s: GameSession, op: String, params: Dictionary = {}
) -> Dictionary:
	if s == null or s.db == null or s.gd == null:
		return {"ok": false, "reason": "missing_context"}
	const OPS_PATH := "res://src/gameplay/session/god_mode_ops.gd"
	if not ResourceLoader.exists(OPS_PATH):
		return {"ok": false, "reason": "god_mode_ops_unavailable"}
	var ops_script: Variant = load(OPS_PATH)
	if ops_script == null or not (ops_script is Script):
		return {"ok": false, "reason": "god_mode_ops_unavailable"}
	var has_preview: bool = (ops_script as Object).has_method(&"preview")
	if not has_preview:
		for raw_m in (ops_script as Script).get_script_method_list():
			if raw_m is Dictionary and str((raw_m as Dictionary).get("name", "")) == "preview":
				has_preview = true
				break
	if not has_preview:
		return {"ok": false, "reason": "god_mode_ops_unavailable"}
	var res: Variant = (ops_script as Object).call(&"preview", s, op, params.duplicate(true))
	if res is Dictionary:
		return (res as Dictionary).duplicate(true)
	return {"ok": false, "reason": "god_mode_ops_invalid_preview"}


## Read-only. Returns searchable candidate rows for God Mode pickers (`"npc"`, `"event"`, etc.)
## by delegating dynamically to `res://src/gameplay/session/god_mode_ops.gd`'s static
## `picker_candidates` method (`ADR-0017` §2). Safe when `s.player == null`.
static func god_mode_picker_candidates(
	s: GameSession, kind: String, query: String = "", limit: int = 300
) -> Array:
	if s == null or s.db == null:
		return []
	const OPS_PATH := "res://src/gameplay/session/god_mode_ops.gd"
	if not ResourceLoader.exists(OPS_PATH):
		return []
	var ops_script: Variant = load(OPS_PATH)
	if ops_script == null or not (ops_script is Script):
		return []
	var has_fn: bool = (ops_script as Object).has_method(&"picker_candidates")
	if not has_fn:
		for raw_m in (ops_script as Script).get_script_method_list():
			if raw_m is Dictionary and str((raw_m as Dictionary).get("name", "")) == "picker_candidates":
				has_fn = true
				break
	if not has_fn:
		return []
	var res: Variant = (ops_script as Object).call(&"picker_candidates", s, kind, query, limit)
	if res is Array:
		return (res as Array).duplicate(true)
	return []


static func _is_god_l10n_en(provider: Object, opts: Dictionary) -> bool:
	var req_loc: String = str(opts.get("locale", "")).strip_edges().to_lower()
	if req_loc != "":
		return req_loc.begins_with("en")
	if provider != null and provider.has_method(&"active_locale"):
		var aloc: String = str(provider.call(&"active_locale")).strip_edges().to_lower()
		if aloc != "":
			return aloc.begins_with("en")
	var ts_loc: String = TranslationServer.get_locale().strip_edges().to_lower()
	if ts_loc.begins_with("vi"):
		return false
	return true


static func _god_op_label_fallback(op_s: String, is_en: bool) -> String:
	const LABELS := {
		"grant_stones": {"en": "Bestow Spirit Stones", "vi": "Ban Linh Thạch"},
		"drain_stones": {"en": "Reclaim Spirit Stones", "vi": "Thu Hồi Linh Thạch"},
		"spawn_item": {"en": "Bestow Artifact", "vi": "Ban Bảo Vật"},
		"transfer_artifact": {"en": "Transfer Artifact", "vi": "Chuyển Giao Pháp Bảo"},
		"advance_realm": {"en": "Elevate Realm", "vi": "Điểm Hóa Cảnh Giới"},
		"grant_technique": {"en": "Bestow Technique", "vi": "Truyền Thụ Công Pháp"},
		"restore_vitality": {"en": "Restore Vitality", "vi": "Phục Hồi Khí Huyết"},
		"adjust_lifespan": {"en": "Alter Lifespan", "vi": "Điều Chỉnh Thọ Nguyên"},
		"edit_trait": {"en": "Reshape Fate Trait", "vi": "Cải Biến Mệnh Cách"},
		"trigger_tribulation": {"en": "Summon Heavenly Tribulation", "vi": "Giáng Thiên Kiếp"},
		"trigger_event": {"en": "Weave Fated Event", "vi": "Giáng Cơ Duyên"},
		"trigger_arc": {"en": "Seed Karmic Arc", "vi": "Dệt Nhân Quả"},
		"edit_tie": {"en": "Weave Bond", "vi": "Dệt Nhân Duyên"},
		"relocate_npc": {"en": "Relocate Cultivator", "vi": "Na Di Tu Sĩ"},
		"force_duel": {"en": "Decree Duel", "vi": "Định Đoạt Quyết Đấu"},
		"trigger_world_cycle": {"en": "Trigger World Cycle", "vi": "Khởi Động Thiên Cơ"},
		"shift_land_qi": {"en": "Shift Land Spirit Qi", "vi": "Cải Biến Linh Mạch"},
		"edit_sect_politics": {"en": "Decree Sect Politics", "vi": "Can Thiệp Chính Sự Tông Môn"},
		"edit_sect_treasury": {"en": "Alter Sect Treasury", "vi": "Điều Chỉnh Tông Khố"},
		"set_storyteller_rules": {"en": "Storyteller World Rules", "vi": "Quy Tắc Thiên Đạo"},
		"create_cultivator": {"en": "Forge Cultivator", "vi": "Tạo Tu Sĩ"},
		"drop_relic_lure": {"en": "Drop Relic Lure", "vi": "Thả Mồi Cổ Bảo"},
		"found_sect": {"en": "Found Sect", "vi": "Khai Sơn Lập Phái"},
		"shatter_sect": {"en": "Shatter Sect", "vi": "Phá Diệt Tông Môn"},
		"bless_bloodline": {"en": "Bless Bloodline", "vi": "Chúc Phúc Huyết Mạch"},
	}
	var entry: Variant = LABELS.get(op_s, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", op_s))
	return "Divine Decree" if is_en else "Thiên Đạo Sắc Lệnh"


static func _hydrate_intervention_entry_ro(
	db: WorldDB, item: Dictionary, provider: Object, is_en: bool
) -> Dictionary:
	var out: Dictionary = item.duplicate(true)
	var op_s: String = str(out.get("op", "")).strip_edges()
	var op_label: String = _l10n_t(provider, "ui.god.op." + op_s, _god_op_label_fallback(op_s, is_en))
	out["op_label"] = op_label

	var ppl_view: Dictionary = db.table_view("people")
	var sec_view: Dictionary = db.table_view("sects")
	var pl_view: Dictionary = db.table_view("places")
	var sparams: Dictionary = (
		(out.get("summary_params") as Dictionary).duplicate(true)
		if out.get("summary_params") is Dictionary
		else {}
	)
	var targets: Array = Array(out.get("targets", []))

	var target_id: String = str(out.get("target_id", "")).strip_edges()
	var target_kind: String = str(out.get("target_kind", "")).strip_edges().to_lower()
	var target_name: String = str(out.get("target_name", "")).strip_edges()
	var place_id: String = str(out.get("place_id", "")).strip_edges()
	var place_name: String = str(out.get("place_name", "")).strip_edges()
	var sect_id: String = str(out.get("sect_id", "")).strip_edges()
	var sect_name: String = str(out.get("sect_name", "")).strip_edges()

	if target_id == "" and not targets.is_empty():
		target_id = str(targets[0]).strip_edges()
	if target_kind == "":
		if op_s == "shift_land_qi" or op_s == "drop_relic_lure":
			target_kind = "place"
		elif op_s == "edit_sect_politics" or op_s == "edit_sect_treasury" or op_s == "found_sect" or op_s == "shatter_sect":
			target_kind = "sect"
		elif op_s == "create_cultivator":
			target_kind = "npc"
		elif op_s == "trigger_world_cycle" or op_s == "set_storyteller_rules":
			target_kind = "world"
		elif target_id != "":
			if ppl_view.has(target_id):
				target_kind = "npc"
			elif sec_view.has(target_id):
				target_kind = "sect"
			elif pl_view.has(target_id):
				target_kind = "place"
			else:
				target_kind = "world"

	if target_kind == "npc" and target_id != "":
		var prec_v: Variant = ppl_view.get(target_id, null)
		if prec_v is Dictionary:
			var prec: Dictionary = prec_v as Dictionary
			if target_name == "":
				target_name = str(prec.get("name", target_id))
			if place_id == "":
				place_id = str(prec.get("location_id", "")).strip_edges()
			if sect_id == "":
				sect_id = str(prec.get("sect_id", "")).strip_edges()
	elif target_kind == "sect" and target_id != "":
		if sect_id == "":
			sect_id = target_id
		var srec_v: Variant = sec_view.get(target_id, null)
		if srec_v is Dictionary and target_name == "":
			target_name = str((srec_v as Dictionary).get("name", target_id))
	elif target_kind == "place" and target_id != "":
		if place_id == "":
			place_id = target_id
		var plrec_v: Variant = pl_view.get(target_id, null)
		if plrec_v is Dictionary and target_name == "":
			target_name = str((plrec_v as Dictionary).get("name", target_id))

	for raw_t in targets:
		var ts: String = str(raw_t).strip_edges()
		if ts == "":
			continue
		if place_id == "" and pl_view.has(ts):
			place_id = ts
		if sect_id == "" and sec_view.has(ts):
			sect_id = ts

	if place_id != "" and place_name == "":
		var plv: Variant = pl_view.get(place_id, null)
		place_name = str((plv as Dictionary).get("name", place_id)) if plv is Dictionary else place_id
	if sect_id != "" and sect_name == "":
		var sv: Variant = sec_view.get(sect_id, null)
		sect_name = str((sv as Dictionary).get("name", sect_id)) if sv is Dictionary else sect_id
	if target_name == "":
		target_name = str(
			sparams.get("name", sparams.get("person", sparams.get("sect", sparams.get("place", target_id))))
		).strip_edges()

	out["target_id"] = target_id
	out["target_kind"] = target_kind
	out["target_name"] = target_name
	out["place_id"] = place_id
	out["place_name"] = place_name
	out["sect_id"] = sect_id
	out["sect_name"] = sect_name

	if target_name != "" and not sparams.has("name"):
		sparams["name"] = target_name
	if target_name != "" and not sparams.has("person"):
		sparams["person"] = target_name
	if place_name != "" and not sparams.has("place"):
		sparams["place"] = place_name
	if sect_name != "" and not sparams.has("sect"):
		sparams["sect"] = sect_name
	if op_s == "trigger_arc":
		var raw_fam_id: String = str(sparams.get("family_id", sparams.get("family", ""))).strip_edges().to_lower()
		if raw_fam_id != "" and _ARC_FAMILY_KEYS.has(raw_fam_id):
			sparams["family"] = _arc_family_display_label(provider, raw_fam_id)
	elif op_s == "set_storyteller_rules":
		var raw_pre_id: String = str(sparams.get("preset", "")).strip_edges()
		if raw_pre_id != "":
			sparams["preset"] = _storyteller_preset_label_ro(provider, raw_pre_id, is_en)
	elif op_s == "edit_sect_politics":
		var raw_act_id: String = str(sparams.get("action_id", sparams.get("action", ""))).strip_edges()
		if _DECREE_SECT_ACTION_FALLBACKS.has(raw_act_id.to_lower()):
			sparams["action"] = _localized_decree_action_label(provider, raw_act_id, is_en)

	var sum_key: String = str(out.get("summary_key", "")).strip_edges()
	var existing_sum: String = str(out.get("summary", "")).strip_edges()
	var resolved_sum: String = _resolve_event_text_key_ro(provider, sum_key, sparams)
	if resolved_sum == "":
		if sum_key == "" and existing_sum != "" and existing_sum != op_s:
			resolved_sum = existing_sum
		else:
			resolved_sum = _format_divine_summary_fallback(
				op_s, op_label, sparams, target_name, place_name, sect_name, out, is_en
			)
	out["summary"] = resolved_sum
	return out


static func _format_divine_summary_fallback(
	op_s: String,
	op_label: String,
	p: Dictionary,
	target_name: String,
	place_name: String,
	sect_name: String,
	item: Dictionary,
	is_en: bool
) -> String:
	var who: String = str(p.get("name", p.get("person", target_name))).strip_edges()
	var pl: String = str(p.get("place", place_name)).strip_edges()
	var sc: String = str(p.get("sect", sect_name)).strip_edges()
	match op_s:
		"grant_stones":
			var amt: float = float(p.get("amount", item.get("realized", 0.0)))
			return (
				"Bestowed %.0f Spirit Stones upon %s." % [amt, who]
				if is_en
				else "Thiên đạo ban %.0f linh thạch cho %s." % [amt, who]
			)
		"drain_stones":
			var amt_d: float = float(p.get("amount", item.get("realized", 0.0)))
			return (
				"Reclaimed %.0f Spirit Stones from %s." % [amt_d, who]
				if is_en
				else "Thiên đạo thu hồi %.0f linh thạch từ %s." % [amt_d, who]
			)
		"spawn_item":
			var iname: String = str(p.get("item", "artifact"))
			return (
				"Bestowed %s upon %s." % [iname, who]
				if is_en
				else "Thiên đạo ban bảo vật %s cho %s." % [iname, who]
			)
		"transfer_artifact":
			var iname_t: String = str(p.get("item", "artifact"))
			return (
				"Transferred %s to %s." % [iname_t, who]
				if is_en
				else "Thiên đạo chuyển giao trọng bảo %s cho %s." % [iname_t, who]
			)
		"advance_realm":
			var rlm: String = str(p.get("realm", ""))
			return (
				"Elevated %s to %s." % [who, rlm]
				if is_en
				else "Thiên đạo điểm hóa %s tiến nhập %s." % [who, rlm]
			)
		"grant_technique":
			var tname: String = str(p.get("technique", ""))
			return (
				"Bestowed technique %s upon %s." % [tname, who]
				if is_en
				else "Thiên đạo truyền thụ công pháp %s cho %s." % [tname, who]
			)
		"restore_vitality":
			return (
				"Restored vitality and healed afflictions of %s." % who
				if is_en
				else "Thiên đạo chữa lành thương thế và phục hồi khí huyết cho %s." % who
			)
		"adjust_lifespan":
			var dlt: float = float(p.get("delta", 0.0))
			return (
				"Adjusted lifespan of %s (%+.0f yrs)." % [who, dlt]
				if is_en
				else "Thiên đạo điều chỉnh thọ nguyên %s (%+.0f năm)." % [who, dlt]
			)
		"edit_trait":
			return (
				"Reshaped the fate traits of %s." % who
				if is_en
				else "Thiên đạo cải biến mệnh cách của %s." % who
			)
		"trigger_tribulation":
			var surv: bool = bool(p.get("survived", false))
			if is_en:
				return (
					"Summoned Heavenly Tribulation upon %s — survived." % who
					if surv
					else "Summoned Heavenly Tribulation upon %s — perished beneath the lightning." % who
				)
			return (
				"Thiên đạo giáng thiên kiếp xuống %s — vượt kiếp thành công." % who
				if surv
				else "Thiên đạo giáng thiên kiếp xuống %s — vẫn lạc dưới lôi kiếp." % who
			)
		"trigger_event":
			var etitle: String = str(p.get("title", p.get("event_id", "")))
			return (
				"Wove fated encounter (%s) for %s." % [etitle, who]
				if is_en
				else "Thiên đạo giáng cơ duyên %s cho %s." % [etitle, who]
			)
		"trigger_arc":
			var fam: String = str(p.get("family", ""))
			return (
				"Seeded karmic arc (%s) around %s." % [fam, who]
				if is_en
				else "Thiên đạo dệt nên nhân quả %s quanh %s." % [fam, who]
			)
		"edit_tie":
			var an: String = str(p.get("a", who))
			var bn: String = str(p.get("b", ""))
			var tk: String = str(p.get("tie_kind", ""))
			return (
				"Wove bond (%s) between %s and %s." % [tk, an, bn]
				if is_en
				else "Thiên đạo dệt nhân duyên (%s) giữa %s và %s." % [tk, an, bn]
			)
		"relocate_npc":
			return (
				"Relocated %s to %s." % [who, pl]
				if is_en
				else "Thiên đạo na di %s tới %s." % [who, pl]
			)
		"force_duel":
			var an_d: String = str(p.get("a", who))
			var bn_d: String = str(p.get("b", ""))
			var wn_d: String = str(p.get("winner", ""))
			if is_en:
				return (
					"Decreed duel between %s and %s — %s prevailed." % [an_d, bn_d, wn_d]
					if wn_d != ""
					else "Decreed duel between %s and %s." % [an_d, bn_d]
				)
			return "Thiên đạo định đoạt cuộc chiến giữa %s và %s." % [an_d, bn_d]
		"trigger_world_cycle":
			var cid: String = str(p.get("cycle_id", target_name))
			return (
				"Triggered world cycle (%s)." % cid
				if is_en
				else "Thiên đạo giáng thiên cơ %s." % cid
			)
		"shift_land_qi":
			var mlt: float = float(p.get("mult", item.get("after", 1.0)))
			return (
				"Shifted Land Spirit Qi at %s (%.2fx)." % [pl, mlt]
				if is_en
				else "Thiên đạo cải biến linh mạch tại %s (%.2fx)." % [pl, mlt]
			)
		"edit_sect_politics":
			var raw_act_fb: String = str(p.get("action_id", p.get("action", ""))).strip_edges()
			var act: String = (
				str((_DECREE_SECT_ACTION_FALLBACKS[raw_act_fb.to_lower()] as Dictionary).get("en" if is_en else "vi", raw_act_fb))
				if _DECREE_SECT_ACTION_FALLBACKS.has(raw_act_fb.to_lower())
				else raw_act_fb
			)
			return (
				"The unseen hand of Thiên Đạo reshaped the politics of %s (%s)." % [sc, act]
				if is_en
				else "Thiên đạo can thiệp chính sự tông môn %s (%s)." % [sc, act]
			)
		"edit_sect_treasury":
			var d_t: float = float(p.get("delta", 0.0))
			return (
				"Altered treasury of %s (%+.0f Spirit Stones)." % [sc, d_t]
				if is_en
				else "Thiên đạo điều chỉnh tông khố %s (%+.0f linh thạch)." % [sc, d_t]
			)
		"set_storyteller_rules":
			var pre_lbl: String = _storyteller_preset_label_ro(null, str(p.get("preset", "standard")), is_en)
			return (
				"Thiên Đạo reshaped the laws of the continent (%s)." % pre_lbl
				if is_en
				else "Thiên Đạo đã định lại quy tắc vận hành của đại lục (%s)." % pre_lbl
			)
		"create_cultivator":
			return (
				"By decree of Thiên Đạo, %s stepped into the world at %s." % [who, pl]
				if is_en
				else "Theo sắc lệnh Thiên Đạo, tu sĩ %s đã giáng thế tại %s." % [who, pl]
			)
		"drop_relic_lure":
			var it_lure: String = str(p.get("item", "relic"))
			return (
				"Thiên Đạo veiled the relic %s at %s." % [it_lure, pl]
				if is_en
				else "Thiên Đạo giáng di bảo %s xuống %s." % [it_lure, pl]
			)
		"found_sect":
			var fdr: String = str(p.get("founder", who))
			return (
				"Under the gaze of Thiên Đạo, %s founded %s at %s." % [fdr, sc, pl]
				if is_en
				else "Dưới chiếu chỉ Thiên Đạo, %s khai sơn lập %s tại %s." % [fdr, sc, pl]
			)
		"shatter_sect":
			return (
				"By an irreversible decree of Thiên Đạo, %s shattered into permanent ruin." % sc
				if is_en
				else "Theo sắc lệnh không thể hoàn tác của Thiên Đạo, %s bị phá diệt thành phế tích." % sc
			)
		"bless_bloodline":
			var lin_lbl: String = str(p.get("lineage", p.get("name", target_name)))
			return (
				"Thiên Đạo blessed the lineage of %s." % lin_lbl
				if is_en
				else "Thiên Đạo gia trì đạo thống %s." % lin_lbl
			)
	var existing_sum: String = str(item.get("summary", "")).strip_edges()
	if existing_sum != "" and existing_sum != op_s:
		return existing_sum
	return ("%s — %s" % [op_label, target_name]) if target_name != "" else op_label


static func _localize_ripple_title_ro(
	db: WorldDB, ev: Dictionary, ev_data: Dictionary, provider: Object, is_en: bool
) -> String:
	if ProseComposer.has_composer_payload(ev):
		var composed_rip: String = ProseComposer.compose_event(
			provider, ev, db, "en" if (is_en and provider == null) else ""
		)
		if composed_rip != "":
			return composed_rip
	var ev_type: String = str(ev.get("type", "")).strip_edges()
	if ev_type in ["sect_war", "tick_duel_kill", "sect_succession", "sect_schism"]:
		var rip_loc: String = "en" if is_en else "vi"
		var rip_composed: String = _QueryChronicle._render_event_display_text(
			db, ev, {"loc": provider, "locale": rip_loc}, rip_loc, is_en
		)
		if rip_composed != "":
			return rip_composed
	var tkey: String = str(ev_data.get("text_key", ev_data.get("text_id", ev.get("text_key", "")))).strip_edges()
	var raw_tp: Variant = ev_data.get("text_params", ev.get("text_params", null))
	var tp: Dictionary = (raw_tp as Dictionary).duplicate(true) if raw_tp is Dictionary else {}
	_hydrate_event_text_params_ro(db, ev, ev_data, tkey, tp)
	var ppl_view: Dictionary = db.table_view("people")
	var sec_view: Dictionary = db.table_view("sects")
	var pl_view: Dictionary = db.table_view("places")
	# Resolve raw entity IDs in text_params to display names for clean token rendering.
	for k in tp.keys():
		var ks: String = str(k)
		var v: Variant = tp[k]
		if v is String:
			var vs: String = str(v)
			if tp.has(ks + "_name") and str(tp[ks + "_name"]).strip_edges() != "":
				tp[k] = str(tp[ks + "_name"])
			elif ppl_view.has(vs):
				tp[k] = str((ppl_view[vs] as Dictionary).get("name", vs))
			elif sec_view.has(vs):
				tp[k] = str((sec_view[vs] as Dictionary).get("name", vs))
			elif pl_view.has(vs):
				tp[k] = str((pl_view[vs] as Dictionary).get("name", vs))
	var hit: String = _resolve_event_text_key_ro(provider, tkey, tp)
	if hit != "":
		return _sanitize_unresolved_placeholders_ro(hit, ev_data, ev, tp)
	if is_en:
		var t_en: String = str(ev_data.get("text_en", "")).strip_edges()
		if t_en != "":
			return t_en
		var an: String = str(tp.get("a_name", tp.get("a", tp.get("person", tp.get("actor_name", ""))))).strip_edges()
		var bn: String = str(tp.get("b_name", tp.get("b", ""))).strip_edges()
		var s1: String = str(tp.get("s1", "")).strip_edges()
		var s2: String = str(tp.get("s2", "")).strip_edges()
		var rlm: String = str(tp.get("realm", "")).strip_edges()
		match ev_type:
			"tie_formed":
				if an != "" and bn != "":
					return "%s and %s formed a bond (%s)." % [an, bn, str(tp.get("tie_kind", ev_data.get("tie_kind", "")))]
			"forced_duel":
				if an != "" and bn != "":
					var wn: String = str(tp.get("winner", "")).strip_edges()
					var leth: bool = bool(ev_data.get("lethal", false))
					if wn != "":
						return (
							"%s and %s fought a lethal duel — %s prevailed." % [an, bn, wn]
							if leth
							else "%s and %s dueled — %s prevailed." % [an, bn, wn]
						)
					return "%s and %s fought to a draw." % [an, bn]
			"tribulation_death":
				if an != "":
					var stp: String = str(tp.get("step", ev_data.get("step_id", "Heavenly Tribulation")))
					var fw: int = int(tp.get("fatal_wave", ev_data.get("fatal_wave", 1)))
					return "%s perished during %s (Wave %d)." % [an, stp, fw]
			"tribulation_breakthrough":
				if an != "":
					var stp_b: String = str(tp.get("step", "Heavenly Tribulation"))
					return "%s survived %s and broke through to %s." % [an, stp_b, rlm]
			"tick_breakthrough":
				if an != "":
					return "%s broke through to %s." % [an, rlm]
			"tick_duel":
				if an != "" and bn != "":
					var wn_td: String = str(tp.get("winner_name", tp.get("winner", ""))).strip_edges()
					var pl_td: String = str(tp.get("place_name", tp.get("place", ""))).strip_edges()
					if pl_td != "" and wn_td != "":
						return "%s and %s clashed in a duel at %s; %s prevailed." % [an, bn, pl_td, wn_td]
					if wn_td != "":
						return "%s and %s clashed in a duel; %s prevailed." % [an, bn, wn_td]
					return "%s and %s clashed in a duel." % [an, bn]
			"tick_duel_kill":
				if an != "" and bn != "":
					return "%s slew %s in combat." % [an, bn]
			"divine_death":
				if an != "":
					return "%s (%s) perished as their lifespan ran dry." % [an, rlm]
			"sect_war":
				if s1 != "" and s2 != "":
					return "%s declared war on %s." % [s1, s2]
			"sect_war_ended":
				var out_s: String = str(ev_data.get("outcome", "")).strip_edges()
				if s1 != "" and s2 != "":
					return "The war between %s and %s ended (%s)." % [s1, s2, out_s]
				elif out_s != "":
					return "Sect war concluded (%s)." % out_s
			"sect_treaty_signed":
				var tr_s: String = str(ev_data.get("treaty_kind", "")).strip_edges()
				if s1 != "" and s2 != "":
					return "%s and %s signed a treaty (%s)." % [s1, s2, tr_s]
				elif tr_s != "":
					return "Sect treaty signed (%s)." % tr_s
			"vassal_rebellion":
				if s1 != "" and s2 != "":
					return "%s rose in rebellion against %s." % [s1, s2]
			"sect_succession", "tick_succession":
				if an != "":
					return "%s succeeded to sect leadership." % an
			"tie_end":
				if an != "" and bn != "":
					var raw_rsn: String = str(tp.get("reason", ev_data.get("reason", ""))).strip_edges()
					var loc_rsn: String = _localize_tie_end_reason_ro(provider, raw_rsn, true)
					var raw_pt2: String = str(tp.get("part", ev_data.get("part", ""))).strip_edges()
					if raw_pt2 != "":
						var loc_pt2: String = _localize_tie_part_ro(provider, raw_pt2, true)
						return "The bond (%s) between %s and %s ended (%s)." % [loc_pt2, an, bn, loc_rsn]
					return "All ties between %s and %s ended (%s)." % [an, bn, loc_rsn]
			"artifact_forged", "artifact_claimed", "artifact_looted", "artifact_transferred", "artifact_inherited", "artifact_auctioned", "artifact_lost", "artifact_found", "artifact_awakened", "artifact_shattered":
				var art_fb_en: String = _format_artifact_event_fallback_ro(ev_type, ev_data, tp, true)
				if art_fb_en != "":
					return art_fb_en
	if not is_en and ev_type.begins_with("artifact_"):
		var art_fb_vi: String = _format_artifact_event_fallback_ro(ev_type, ev_data, tp, false)
		if art_fb_vi != "":
			return art_fb_vi
	var raw_txt: String = str(ev.get("text", "")).strip_edges()
	if raw_txt != "" and raw_txt != ev_type:
		return raw_txt
	if ev_type == "tie_end":
		var an_v: String = str(tp.get("a_name", tp.get("a", ""))).strip_edges()
		var bn_v: String = str(tp.get("b_name", tp.get("b", ""))).strip_edges()
		if an_v != "" and bn_v != "":
			var rsn_l: String = _localize_tie_end_reason_ro(provider, str(tp.get("reason", ev_data.get("reason", ""))), is_en)
			var pt_l: String = _localize_tie_part_ro(provider, str(tp.get("part", ev_data.get("part", ""))), is_en)
			if pt_l != "":
				return (
					"The bond (%s) between %s and %s ended (%s)." % [pt_l, an_v, bn_v, rsn_l]
					if is_en
					else "Mối nhân duyên (%s) giữa %s và %s đã kết thúc (%s)." % [pt_l, an_v, bn_v, rsn_l]
				)
			return (
				"All ties between %s and %s ended (%s)." % [an_v, bn_v, rsn_l]
				if is_en
				else "Mọi nhân duyên giữa %s và %s đã chấm dứt (%s)." % [an_v, bn_v, rsn_l]
			)
	if ev_type == "tribulation_death":
		var pn: String = str(tp.get("person", tp.get("a_name", tp.get("a", ""))))
		return ("%s perished in Heavenly Tribulation." if is_en else "%s vẫn lạc dưới Thiên Kiếp.") % pn
	if ev_type == "divine_death":
		var pn_d: String = str(tp.get("person", tp.get("a_name", tp.get("a", ""))))
		return ("%s perished under divine decree." if is_en else "%s thọ nguyên cạn kiệt dưới thiên mệnh.") % pn_d
	return str(ev_data.get("title", ev.get("title", ev_type)))


static func _format_artifact_event_fallback_ro(
	ev_type: String,
	ev_data: Dictionary,
	tp: Dictionary,
	is_en: bool,
	locale: String = "",
	db: WorldDB = null
) -> String:
	var raw_item_n: String = str(tp.get("item", ev_data.get("item_name", ev_data.get("item_id", "")))).strip_edges()
	var named_k: String = str(tp.get("named_key", ev_data.get("named_key", ""))).strip_edges()
	var eff_loc: String = locale if locale != "" else ("en" if is_en else "vi")
	var item_n: String = ItemFactory.localize_item_name(raw_item_n, _active_l10n_provider(null), eff_loc, named_k, db)
	if item_n == "":
		item_n = raw_item_n
	var actor_n: String = str(tp.get("actor", tp.get("a_name", tp.get("a", ev_data.get("person_name", ""))))).strip_edges()
	var from_n: String = str(tp.get("from", ev_data.get("from_person_name", ""))).strip_edges()
	if item_n == "":
		return ""
	match ev_type:
		"artifact_forged":
			if actor_n != "":
				return ("%s forged the legendary artifact %s." if is_en else "%s luyện thành trọng bảo %s.") % [actor_n, item_n]
			return ("The legendary artifact %s emerged into the world." if is_en else "Trọng bảo %s xuất thế.") % item_n
		"artifact_claimed":
			if actor_n != "":
				return ("%s claimed the legendary artifact %s." if is_en else "%s thu phục trọng bảo %s.") % [actor_n, item_n]
			return ("The legendary artifact %s found a new master." if is_en else "Trọng bảo %s có chủ mới.") % item_n
		"artifact_looted":
			if actor_n != "" and from_n != "":
				return ("%s seized the legendary artifact %s from %s." if is_en else "%s đoạt được trọng bảo %s từ tay %s.") % [actor_n, item_n, from_n]
			return ("The legendary artifact %s was plundered." if is_en else "Trọng bảo %s bị đoạt mất.") % item_n
		"artifact_transferred", "artifact_inherited":
			if actor_n != "" and from_n != "":
				return ("The legendary artifact %s passed from %s to %s." if is_en else "Trọng bảo %s truyền từ %s sang tay %s.") % [item_n, from_n, actor_n]
			if actor_n != "":
				return ("%s inherited the legendary artifact %s." if is_en else "%s kế thừa trọng bảo %s.") % [actor_n, item_n]
			return ("The legendary artifact %s changed hands." if is_en else "Trọng bảo %s đổi chủ.") % item_n
		"artifact_auctioned":
			if actor_n != "":
				return ("%s won the legendary artifact %s at auction." if is_en else "%s đấu giá thành công trọng bảo %s.") % [actor_n, item_n]
			return ("The legendary artifact %s was sold at auction." if is_en else "Trọng bảo %s được bán ra tại phiên đấu giá.") % item_n
		"artifact_lost":
			return ("The legendary artifact %s was lost to the world." if is_en else "Trọng bảo %s thất lạc giữa chốn hồng trần.") % item_n
		"artifact_found":
			if actor_n != "":
				return ("%s unearthed the lost artifact %s." if is_en else "%s tìm thấy trọng bảo thất lạc %s.") % [actor_n, item_n]
			return ("The lost artifact %s was rediscovered." if is_en else "Trọng bảo thất lạc %s tái xuất giang hồ.") % item_n
		"artifact_awakened":
			if actor_n != "":
				return ("The legendary artifact %s awakened its spirit under %s." if is_en else "Trọng bảo %s thức tỉnh khí linh dưới tay %s.") % [item_n, actor_n]
			return ("The legendary artifact %s awakened its latent spirit." if is_en else "Trọng bảo %s thức tỉnh khí linh tiềm ẩn.") % item_n
		"artifact_shattered":
			return ("The legendary artifact %s was shattered." if is_en else "Trọng bảo %s bị hủy diệt vỡ nát.") % item_n
	return ""


## Read-only. Paginated DTO for the God Mode Drawer's Intervention Log tab (`ADR-0017` §6.4).
## Reads `world:w_observer_state.intervention_log` newest-first, filters by `op_filter` and
## diacritic-folded `search` ([method TextNorm.fold]), paginates cleanly (`page` 0-indexed), and
## enriches each page item with up to `12` chronologically sorted downstream `ripples` matched
## via `events[*].data.cause_ref == item.intervention_id`. Safe when `s.player == null`.
static func intervention_log(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var page_size: int = clampi(int(opts.get("page_size", opts.get("size", 20))), 1, 200)
	var page_req: int = maxi(0, int(opts.get("page", 0)))
	if s == null or s.db == null:
		return {
			"ok": false,
			"total": 0,
			"page": 0,
			"page_size": page_size,
			"total_pages": 0,
			"intervention_count": 0,
			"items": [],
		}
	var db: WorldDB = s.db
	var obs: Dictionary = db.peek_record("world", "w_observer_state")
	var raw_log: Array = Array(obs.get("intervention_log", []))
	var intervention_count: int = maxi(0, int(obs.get("intervention_count", raw_log.size())))
	var op_filter: String = str(opts.get("op_filter", "")).strip_edges().to_lower()
	var search_raw: String = str(opts.get("search", opts.get("query", ""))).strip_edges()
	var search_folded: String = TextNorm.fold(search_raw)
	var provider: Object = _active_l10n_provider(opts.get("loc", null))
	var is_en: bool = _is_god_l10n_en(provider, opts)

	var indexed: Array = []
	for i in raw_log.size():
		var raw_item: Variant = raw_log[i]
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = _hydrate_intervention_entry_ro(db, raw_item as Dictionary, provider, is_en)
		if op_filter != "" and str(item.get("op", "")).strip_edges().to_lower() != op_filter:
			continue
		if search_folded != "":
			var parts: PackedStringArray = PackedStringArray([
				str(item.get("intervention_id", "")),
				str(item.get("op", "")),
				str(item.get("op_label", "")),
				str(item.get("summary", "")),
				str(item.get("title", "")),
				str(item.get("target_id", "")),
				str(item.get("target_name", "")),
				str(item.get("place_id", "")),
				str(item.get("place_name", "")),
				str(item.get("sect_id", "")),
				str(item.get("sect_name", "")),
			])
			for raw_t in Array(item.get("targets", [])):
				parts.append(str(raw_t))
			var p_v: Variant = item.get("params", null)
			if p_v is Dictionary:
				for pk in (p_v as Dictionary):
					var pv: Variant = (p_v as Dictionary)[pk]
					if pv is String:
						parts.append(str(pv))
			var haystack: String = TextNorm.fold(" ".join(parts))
			if not haystack.contains(search_folded):
				continue
		indexed.append({
			"item": item,
			"year": int(item.get("year", 0)),
			"season": int(item.get("season", 0)),
			"seq": int(item.get("seq", i)),
			"idx": i,
		})

	# Order newest-first deterministically.
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a["year"])
		var yb: int = int(b["year"])
		if ya != yb:
			return ya > yb
		var sa: int = int(a["season"])
		var sb: int = int(b["season"])
		if sa != sb:
			return sa > sb
		var qa: int = int(a["seq"])
		var qb: int = int(b["seq"])
		if qa != qb:
			return qa > qb
		return int(a["idx"]) > int(b["idx"])
	)

	var total: int = indexed.size()
	var total_pages: int = int(ceil(float(total) / float(page_size))) if total > 0 else 0
	var page: int = clampi(page_req, 0, maxi(0, total_pages - 1)) if total_pages > 0 else 0
	var start_idx: int = page * page_size
	var end_idx: int = mini(total, start_idx + page_size)
	var page_entries: Array = indexed.slice(start_idx, end_idx) if start_idx < end_idx else []

	# Collect intervention IDs on the visible page and compute ripples in a single table_view scan.
	var ripples_by_iv: Dictionary = {}
	for pe_v in page_entries:
		var pe: Dictionary = pe_v as Dictionary
		var item_d: Dictionary = pe["item"] as Dictionary
		var iv_id: String = str(item_d.get("intervention_id", "")).strip_edges()
		if iv_id != "" and not ripples_by_iv.has(iv_id):
			ripples_by_iv[iv_id] = []

	if not ripples_by_iv.is_empty():
		var ev_tbl: Dictionary = db.table_view("events")
		for ev_v in ev_tbl.values():
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var ev_data_v: Variant = ev.get("data", null)
			if not (ev_data_v is Dictionary):
				continue
			var ev_data: Dictionary = ev_data_v as Dictionary
			var cref: String = str(ev_data.get("cause_ref", "")).strip_edges()
			if cref == "" or not ripples_by_iv.has(cref):
				continue
			var ev_type: String = str(ev.get("type", ""))
			if ev_type == "divine_intervention" and str(ev_data.get("intervention_id", "")).strip_edges() == cref:
				continue
			var ev_title: String = _localize_ripple_title_ro(db, ev, ev_data, provider, is_en)
			var ppl: Array = []
			for raw_p in Array(ev.get("people", [])):
				ppl.append(str(raw_p))
			(ripples_by_iv[cref] as Array).append({
				"event_id": str(ev.get("id", "")),
				"type": ev_type,
				"year": int(ev.get("year", 0)),
				"season": int(ev.get("season", 0)),
				"title": ev_title,
				"people": ppl,
			})
		for iv_k in ripples_by_iv:
			var r_arr: Array = ripples_by_iv[iv_k] as Array
			r_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ya: int = int(a["year"])
				var yb: int = int(b["year"])
				if ya != yb:
					return ya < yb
				var sa: int = int(a["season"])
				var sb: int = int(b["season"])
				if sa != sb:
					return sa < sb
				var ea: String = str(a["event_id"])
				var eb: String = str(b["event_id"])
				var na: int = _event_id_numeric(ea)
				var nb: int = _event_id_numeric(eb)
				if na >= 0 and nb >= 0 and na != nb:
					return na < nb
				return ea < eb
			)
			if r_arr.size() > 12:
				ripples_by_iv[iv_k] = r_arr.slice(0, 12)

	var out_items: Array = []
	for pe_v in page_entries:
		var pe: Dictionary = pe_v as Dictionary
		var item_copy: Dictionary = (pe["item"] as Dictionary).duplicate(true)
		var iv_id: String = str(item_copy.get("intervention_id", "")).strip_edges()
		item_copy["ripples"] = (
			(ripples_by_iv[iv_id] as Array).duplicate(true)
			if (iv_id != "" and ripples_by_iv.has(iv_id))
			else []
		)
		out_items.append(item_copy)

	return {
		"ok": true,
		"total": total,
		"page": page,
		"page_size": page_size,
		"total_pages": total_pages,
		"intervention_count": intervention_count,
		"items": out_items,
	}.duplicate(true)


# --- NPC Agency Visibility Gate, Active / Incoming Travelers & Ambition Readout (Story 3.3, ADR-0017) ---

const _TRAVELER_CAP_BY_FILTER := {
	"watched": 32,
	"arc_leads": 40,
	"elites": 40,
}

const _AMBITION_FALLBACKS := {
	"seek_breakthrough": {
		"label": "Seeking Breakthrough",
		"desc": "Searching for spirit treasures or rich spirit veins to break through a realm bottleneck.",
	},
	"hunt_rival": {
		"label": "Pursuing a Vendetta",
		"desc": "Tracking down a blood-feud enemy or bitter rival across the continent.",
	},
	"explore_secret_realm": {
		"label": "Exploring Secret Domain",
		"desc": "Journeying toward an opening Secret Domain in search of trials and fortune.",
	},
	"seek_treasure": {
		"label": "Hunting Lost Relics",
		"desc": "Pursuing rumours of an unclaimed relic or ancient treasure.",
	},
	"serve_sect": {
		"label": "Sect Duty",
		"desc": "Answering sect summons, war-front mobilization, or clan obligations.",
	},
	"trade_or_auction": {
		"label": "Seeking Trade & Auctions",
		"desc": "Traveling to a regional market or auction pavilion to trade rare goods.",
	},
	"seek_master_or_dao_lu": {
		"label": "Seeking Dao Bond",
		"desc": "Seeking a revered mentor, worthy disciple, or Dao companion.",
	},
	"flee_danger": {
		"label": "Evading Peril",
		"desc": "Retreating from a war zone, deadly enemy, or looming calamity.",
	},
	"wander_for_fate": {
		"label": "Wandering for Fate",
		"desc": "Roaming the continent in search of richer spirit lands and fateful encounters.",
	},
	"cultivate_diligently": {
		"label": "Quiet Seclusion",
		"desc": "Focusing quietly on spiritual cultivation and inner refinement.",
	},
}


static func _rumour_seen_season(s: GameSession, rec: Dictionary, pid: String) -> int:
	if s == null or pid == "":
		return -1
	var best: int = -1
	if s.knowledge != null:
		var rs_v: Variant = s.knowledge.get("rumour_seen")
		if rs_v == null and s.knowledge.has_meta(&"rumour_seen"):
			rs_v = s.knowledge.get_meta(&"rumour_seen", null)
		if rs_v is Dictionary and (rs_v as Dictionary).has(pid):
			var entry: Variant = (rs_v as Dictionary)[pid]
			if entry is int or entry is float:
				best = maxi(best, int(entry))
			elif entry is Dictionary:
				var ed: Dictionary = entry as Dictionary
				if ed.has("season"):
					best = maxi(best, int(ed["season"]))
				elif ed.has("season_index"):
					best = maxi(best, int(ed["season_index"]))
	if s.db != null:
		var w_meta: Dictionary = s.db.peek_record("world", "w_meta")
		var wm_rs: Variant = w_meta.get("rumour_seen", null)
		if wm_rs is Dictionary and (wm_rs as Dictionary).has(pid):
			var entry2: Variant = (wm_rs as Dictionary)[pid]
			if entry2 is int or entry2 is float:
				best = maxi(best, int(entry2))
			elif entry2 is Dictionary:
				var ed2: Dictionary = entry2 as Dictionary
				if ed2.has("season"):
					best = maxi(best, int(ed2["season"]))
				elif ed2.has("season_index"):
					best = maxi(best, int(ed2["season_index"]))
	if rec.has("rumour_seen_season"):
		var rv: Variant = rec.get("rumour_seen_season", -1)
		if rv is int or rv is float:
			best = maxi(best, int(rv))
	return best


## Shared canonical mortal-visibility predicate for NPC ambitions, travel routes, chronicle
## biographies, and incoming travelers (`ADR-0017` §6.4; `design/ux/observer-and-chronicle.md`
## Surface 6.3 & 7.2).
## Returns `{visible: bool, reason: String}` (`"observer" | "self" | "attitude" | "rumour" | "hidden"`).
## Mortal Outliner pins NEVER unlock visibility. Strictly read-only.
static func can_see_npc_agency(s: GameSession, rec: Dictionary) -> Dictionary:
	if s == null:
		return {"visible": false, "reason": "hidden"}
	if _is_observer_mode(s):
		return {"visible": true, "reason": "observer"}
	var pid: String = str(rec.get("id", "")).strip_edges()
	if s.player != null and ((pid != "" and pid == str(s.player.id)) or bool(rec.get("is_player", false))):
		return {"visible": true, "reason": "self"}
	var agency_cfg: Dictionary = s.gd.npc_agency() if s.gd != null else {}
	var reveal_att: int = int(agency_cfg.get("ambition_reveal_attitude", 30))
	var rumour_win: int = int(agency_cfg.get("rumour_window_seasons", 8))
	var att: int = 0
	if rec.has("attitude"):
		att = int(rec.get("attitude", 0))
	elif pid != "" and s.db != null:
		var db_rec: Dictionary = s.db.peek_record("people", pid)
		if not db_rec.is_empty():
			att = int(db_rec.get("attitude", 0))
	if att >= reveal_att:
		return {"visible": true, "reason": "attitude"}
	var seen_season: int = _rumour_seen_season(s, rec, pid)
	if seen_season >= 0:
		var delta_s: int = s.season_index() - seen_season
		if delta_s >= 0 and delta_s <= rumour_win:
			return {"visible": true, "reason": "rumour"}
	return {"visible": false, "reason": "hidden"}


static func _can_see_npc_agency(s: GameSession, rec: Dictionary) -> Dictionary:
	return can_see_npc_agency(s, rec)


static func _resolve_ambition_info(gd: GameData, provider: Object, raw_goal_id: String) -> Dictionary:
	var gid: String = raw_goal_id.strip_edges()
	if gid == "":
		return {"id": "", "label": "", "desc": "", "hook_kind": ""}
	var agency_cfg: Dictionary = gd.npc_agency() if gd != null else {}
	var aliases_v: Variant = agency_cfg.get("ambition_aliases", null)
	if aliases_v is Dictionary and (aliases_v as Dictionary).has(gid):
		gid = str((aliases_v as Dictionary)[gid]).strip_edges()
	var entry: Dictionary = {}
	var ambs_v: Variant = agency_cfg.get("ambitions", null)
	if ambs_v is Array:
		for raw_a in ambs_v as Array:
			if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")).strip_edges() == gid:
				entry = raw_a as Dictionary
				break
	var title_key: String = str(entry.get("title_key", "npc_agency.%s.name" % gid))
	var desc_key: String = str(entry.get("desc_key", "npc_agency.%s.desc" % gid))
	var fb_d: Dictionary = _AMBITION_FALLBACKS.get(gid, {}) as Dictionary
	var fb_label: String = str(fb_d.get("label", gid.replace("_", " ").capitalize()))
	var fb_desc: String = str(fb_d.get("desc", ""))
	var lbl: String = _resolve_provider_opt_field(provider, "npc_agency", gid, "name")
	if lbl == "":
		lbl = _l10n_t(provider, title_key, fb_label)
	var dsc: String = _resolve_provider_opt_field(provider, "npc_agency", gid, "desc")
	if dsc == "":
		dsc = _l10n_t(provider, desc_key, fb_desc)
	return {
		"id": gid,
		"label": lbl,
		"desc": dsc,
		"hook_kind": str(entry.get("hook_kind", "")),
	}


static func _extract_agent_goal_id(agent: Dictionary, travel: Dictionary) -> String:
	var gid: String = str(travel.get("goal_id", "")).strip_edges()
	if gid != "":
		return gid
	gid = str(agent.get("goal_id", "")).strip_edges()
	if gid != "":
		return gid
	var ambs_v: Variant = agent.get("ambitions", null)
	if ambs_v is Array and not (ambs_v as Array).is_empty():
		var first_v: Variant = (ambs_v as Array)[0]
		if first_v is Dictionary:
			gid = str((first_v as Dictionary).get("id", (first_v as Dictionary).get("goal_id", ""))).strip_edges()
		elif first_v is String:
			gid = (first_v as String).strip_edges()
	return gid


static func _active_arc_role_map(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var active_v: Variant = arcs_rec.get("active", null)
	if not (active_v is Array):
		return out
	for raw_arc in active_v as Array:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
		var marker: String = aid if aid != "" else "__arc__"
		var roles_v: Variant = arc.get("roles", null)
		if roles_v is Dictionary:
			for rk in (roles_v as Dictionary):
				var rv: Variant = (roles_v as Dictionary)[rk]
				if rv is String:
					var rpid: String = (rv as String).strip_edges()
					if rpid != "" and not out.has(rpid):
						out[rpid] = marker
				elif rv is Array:
					for item in rv as Array:
						var ipid: String = str(item).strip_edges()
						if ipid != "" and not out.has(ipid):
							out[ipid] = marker
		elif roles_v is Array:
			for rv2 in roles_v as Array:
				if rv2 is String:
					var rpid2: String = (rv2 as String).strip_edges()
					if rpid2 != "" and not out.has(rpid2):
						out[rpid2] = marker
				elif rv2 is Dictionary:
					var rpid3: String = str((rv2 as Dictionary).get("pid", (rv2 as Dictionary).get("id", ""))).strip_edges()
					if rpid3 != "" and not out.has(rpid3):
						out[rpid3] = marker
	return out


static func _observer_watched_pid_set(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var obs_rec: Dictionary = db.peek_record("world", "w_observer_state")
	var wl_v: Variant = obs_rec.get("watchlist_npcs", null)
	if wl_v is Array:
		for raw_w in wl_v as Array:
			if raw_w is Dictionary:
				var wpid: String = str((raw_w as Dictionary).get("pid", (raw_w as Dictionary).get("id", ""))).strip_edges()
				if wpid != "":
					out[wpid] = true
			elif raw_w is String:
				var wpid2: String = (raw_w as String).strip_edges()
				if wpid2 != "":
					out[wpid2] = true
	return out


static func _active_sect_index(db: WorldDB) -> Dictionary:
	var leaders: Dictionary = {}
	var active_sects: Dictionary = {}
	if db == null:
		return {"leaders": leaders, "active_sects": active_sects}
	var sects_tbl: Dictionary = db.table_view("sects")
	for raw_sid in sects_tbl:
		var raw_sec: Variant = sects_tbl[raw_sid]
		if not (raw_sec is Dictionary):
			continue
		var sec: Dictionary = raw_sec as Dictionary
		if str(sec.get("status", "active")) == "fallen" or bool(sec.get("fallen", false)):
			continue
		var sid_s: String = str(sec.get("id", raw_sid)).strip_edges()
		if sid_s != "":
			active_sects[sid_s] = sec
		var lid: String = str(sec.get("leader_id", "")).strip_edges()
		if lid != "":
			leaders[lid] = true
	return {"leaders": leaders, "active_sects": active_sects}


static func _place_tile_pos(places_tbl: Dictionary, place_id: String) -> Vector2:
	if place_id == "":
		return Vector2.ZERO
	var pl_v: Variant = places_tbl.get(place_id, null)
	if pl_v is Dictionary:
		var tile_v: Variant = (pl_v as Dictionary).get("tile", null)
		if tile_v is Array and (tile_v as Array).size() >= 2:
			return Vector2(float((tile_v as Array)[0]), float((tile_v as Array)[1]))
		if tile_v is Vector2i:
			return Vector2(tile_v as Vector2i)
		if tile_v is Vector2:
			return tile_v as Vector2
	return Vector2.ZERO


static func _hidden_agency_readout() -> Dictionary:
	return {
		"visible": false,
		"reason": "hidden",
		"veiled_key": "ui.char.ambition_veiled",
		"tier": -1,
		"prominence_key": "",
		"goal_id": "",
		"goal_label": "",
		"goal_desc": "",
		"arc_id": "",
		"travel": {"active": false},
	}


static func _build_agency_readout(s: GameSession, rec: Dictionary, loc: Variant = null) -> Dictionary:
	if s == null or rec.is_empty():
		return _hidden_agency_readout()
	var vis: Dictionary = _can_see_npc_agency(s, rec)
	if not bool(vis.get("visible", false)):
		return _hidden_agency_readout()
	var db: WorldDB = s.db
	var pid: String = str(rec.get("id", "")).strip_edges()
	var agent_v: Variant = rec.get("agent", null)
	var agent: Dictionary = agent_v as Dictionary if agent_v is Dictionary else {}
	var eff_tier: int = clampi(mini(int(agent.get("tier", 2)), int(agent.get("sticky_tier", 2))), 0, 2)
	var travel_v: Variant = agent.get("travel", null)
	var travel: Dictionary = travel_v as Dictionary if travel_v is Dictionary else {}
	var travel_active: bool = (
		not travel.is_empty()
		and str(travel.get("dest_id", "")).strip_edges() != ""
		and bool(rec.get("alive", true))
	)
	var provider: Object = _active_l10n_provider(loc)
	var raw_gid: String = _extract_agent_goal_id(agent, travel if travel_active else {})
	var amb: Dictionary = _resolve_ambition_info(s.gd, provider, raw_gid)
	var arc_id: String = str(agent.get("arc_id", "")).strip_edges()
	if arc_id == "" and pid != "" and db != null:
		var arc_map: Dictionary = _active_arc_role_map(db)
		var mapped: String = str(arc_map.get(pid, ""))
		if mapped != "" and mapped != "__arc__":
			arc_id = mapped
	var goal_id_str: String = str(amb.get("id", ""))
	var goal_label_str: String = str(amb.get("label", ""))
	if goal_id_str == "pursue_arc" and db != null:
		goal_label_str = _resolve_pursue_arc_goal_label(
			db, s.gd, provider, pid, agent, travel if travel_active else {}, goal_label_str
		)
	var travel_dto: Dictionary = {
		"active": false,
		"origin_id": "",
		"origin_name": "",
		"dest_id": "",
		"dest_name": "",
		"route_step_id": "",
		"step_name": "",
		"eta_seasons": -1,
		"total_seasons": -1,
	}
	if travel_active:
		var places_tbl: Dictionary = db.table_view("places") if db != null else {}
		var orig_id: String = str(travel.get("origin_id", rec.get("location_id", ""))).strip_edges()
		var dest_id: String = str(travel.get("dest_id", "")).strip_edges()
		var step_id: String = str(travel.get("route_step_id", orig_id)).strip_edges()
		if step_id == "":
			step_id = orig_id
		var orig_rec: Variant = places_tbl.get(orig_id, null)
		var dest_rec: Variant = places_tbl.get(dest_id, null)
		var step_rec: Variant = places_tbl.get(step_id, null)
		var eta_s: int = int(travel.get("eta_seasons", 0))
		var tot_s: int = maxi(eta_s, int(travel.get("total_seasons", eta_s)))
		travel_dto = {
			"active": true,
			"origin_id": orig_id,
			"origin_name": str((orig_rec as Dictionary).get("name", orig_id)) if orig_rec is Dictionary else orig_id,
			"dest_id": dest_id,
			"dest_name": str((dest_rec as Dictionary).get("name", dest_id)) if dest_rec is Dictionary else dest_id,
			"route_step_id": step_id,
			"step_name": str((step_rec as Dictionary).get("name", step_id)) if step_rec is Dictionary else step_id,
			"eta_seasons": eta_s,
			"total_seasons": tot_s,
		}
	return {
		"visible": true,
		"reason": str(vis.get("reason", "observer")),
		"tier": eff_tier,
		"prominence_key": "ui.char.prominence.tier_%d" % eff_tier,
		"goal_id": goal_id_str,
		"goal_label": goal_label_str,
		"goal_desc": str(amb.get("desc", "")),
		"arc_id": arc_id,
		"travel": travel_dto,
	}


static func _build_traveler_row(
	s: GameSession,
	pid: String,
	rec: Dictionary,
	agent: Dictionary,
	travel: Dictionary,
	vis: Dictionary,
	is_watched: bool,
	is_arc_lead: bool,
	is_elite: bool,
	places_tbl: Dictionary,
	sects_tbl: Dictionary,
	provider: Object,
	matrix_box: Array,
	arcs_idx: Dictionary = {}
) -> Dictionary:
	var visible: bool = bool(vis.get("visible", false))
	var ridx: int = int(rec.get("realm_index", 0))
	var stg: int = int(rec.get("stage", 0))
	var realm_name: String = (
		str(s.gd.realm(ridx).get("name", s.gd.realm_label(ridx, stg)))
		if s.gd != null
		else ""
	)
	var sect_id: String = str(rec.get("sect_id", "")).strip_edges()
	var sec_v: Variant = sects_tbl.get(sect_id, null) if sect_id != "" else null
	var sect_name: String = str((sec_v as Dictionary).get("name", "")) if sec_v is Dictionary else ""
	var orig_id: String = str(travel.get("origin_id", rec.get("location_id", ""))).strip_edges()
	var raw_dest_id: String = str(travel.get("dest_id", "")).strip_edges()
	var step_id: String = str(travel.get("route_step_id", orig_id)).strip_edges()
	if step_id == "":
		step_id = orig_id
	var orig_v: Variant = places_tbl.get(orig_id, null)
	var step_v: Variant = places_tbl.get(step_id, null)
	var orig_name: String = str((orig_v as Dictionary).get("name", orig_id)) if orig_v is Dictionary else orig_id
	var step_name: String = str((step_v as Dictionary).get("name", step_id)) if step_v is Dictionary else step_id
	var origin_pos: Vector2 = _place_tile_pos(places_tbl, orig_id)
	var step_pos: Vector2 = _place_tile_pos(places_tbl, step_id)
	var eff_tier: int = clampi(mini(int(agent.get("tier", 2)), int(agent.get("sticky_tier", 2))), 0, 2)

	var dest_id: String = ""
	var dest_name: String = ""
	var eta_s: int = -1
	var total_s: int = -1
	var goal_id: String = ""
	var goal_label: String = ""
	var hook_kind: String = ""
	var waypoints := PackedStringArray()
	var dest_pos := Vector2.ZERO

	if visible:
		dest_id = raw_dest_id
		var dest_v: Variant = places_tbl.get(dest_id, null)
		dest_name = str((dest_v as Dictionary).get("name", dest_id)) if dest_v is Dictionary else dest_id
		eta_s = int(travel.get("eta_seasons", 0))
		total_s = maxi(eta_s, int(travel.get("total_seasons", eta_s)))
		var raw_gid: String = _extract_agent_goal_id(agent, travel)
		var amb: Dictionary = _resolve_ambition_info(s.gd, provider, raw_gid)
		goal_id = str(amb.get("id", ""))
		goal_label = str(amb.get("label", ""))
		if goal_id == "pursue_arc" and s.db != null:
			goal_label = _resolve_pursue_arc_goal_label(
				s.db, s.gd, provider, pid, agent, travel, goal_label, arcs_idx
			)
		hook_kind = str(travel.get("hook_kind", amb.get("hook_kind", ""))).strip_edges()
		dest_pos = _place_tile_pos(places_tbl, dest_id)
		if orig_id != "" and dest_id != "":
			if matrix_box[0] == null:
				matrix_box[0] = _NpcTravelCostMatrix.get_or_build(s.gd, s.db)
			var mat: _NpcTravelCostMatrix = matrix_box[0] as _NpcTravelCostMatrix
			if mat != null:
				waypoints = mat.build_waypoints(orig_id, dest_id, ridx, INF)
			if waypoints.is_empty():
				waypoints = PackedStringArray([orig_id]) if orig_id == dest_id else PackedStringArray([orig_id, dest_id])

	return {
		"pid": pid,
		"name": str(rec.get("name", pid)),
		"realm_index": ridx,
		"realm_name": realm_name,
		"sect_id": sect_id,
		"sect_name": sect_name,
		"origin_id": orig_id,
		"origin_name": orig_name,
		"dest_id": dest_id,
		"dest_name": dest_name,
		"route_step_id": step_id,
		"step_name": step_name,
		"eta_seasons": eta_s,
		"total_seasons": total_s,
		"goal_id": goal_id,
		"goal_label": goal_label,
		"hook_kind": hook_kind,
		"tier": eff_tier,
		"watched": is_watched,
		"is_arc_lead": is_arc_lead,
		"is_elite": is_elite,
		"agency_visible": visible,
		"visibility_reason": str(vis.get("reason", "hidden")),
		"waypoints": waypoints,
		"origin_pos": origin_pos,
		"step_pos": step_pos,
		"dest_pos": dest_pos,
	}


static func _collect_pin_pids_into(raw_pins: Variant, out: Dictionary) -> void:
	if not (raw_pins is Array):
		return
	for item in raw_pins as Array:
		if item is String:
			var ps: String = (item as String).strip_edges()
			if ps != "" and not ps.begins_with("colony:"):
				out[ps] = true
		elif item is Dictionary:
			var pd: Dictionary = item as Dictionary
			if str(pd.get("kind", "")).strip_edges().to_lower() == "colony":
				continue
			var ps2: String = str(pd.get("pid", pd.get("person_id", pd.get("id", "")))).strip_edges()
			if ps2 != "" and not ps2.begins_with("colony:"):
				out[ps2] = true


static func _mortal_outliner_pin_set(s: GameSession, explicit_pins: Array = []) -> Dictionary:
	var out: Dictionary = {}
	_collect_pin_pids_into(explicit_pins, out)
	if s == null:
		return out
	var fe_v: Variant = s.get("frontend")
	if fe_v == null and s.has_meta(&"frontend"):
		fe_v = s.get_meta(&"frontend", null)
	if fe_v is Dictionary:
		_collect_pin_pids_into((fe_v as Dictionary).get("outliner_pins", null), out)
	var direct_v: Variant = s.get("outliner_pins")
	if direct_v == null and s.has_meta(&"outliner_pins"):
		direct_v = s.get_meta(&"outliner_pins", null)
	_collect_pin_pids_into(direct_v, out)
	return out


static func _compare_incoming_traveler_prominence(a: Dictionary, b: Dictionary) -> bool:
	var wa: int = 1 if bool(a.get("watched", false)) else 0
	var wb: int = 1 if bool(b.get("watched", false)) else 0
	if wa != wb:
		return wa > wb
	var aa: int = 1 if bool(a.get("is_arc_lead", false)) else 0
	var ab: int = 1 if bool(b.get("is_arc_lead", false)) else 0
	if aa != ab:
		return aa > ab
	var ela: int = 1 if bool(a.get("is_elite", false)) else 0
	var elb: int = 1 if bool(b.get("is_elite", false)) else 0
	if ela != elb:
		return ela > elb
	var ra: int = int(a.get("realm_index", 0))
	var rb: int = int(b.get("realm_index", 0))
	if ra != rb:
		return ra > rb
	var ea: int = int(a.get("eta_seasons", 999999))
	var eb: int = int(b.get("eta_seasons", 999999))
	if ea != eb:
		return ea < eb
	return str(a.get("pid", "")) < str(b.get("pid", ""))


## Read-only. Filtered list of active traveling living NPCs for `MapView`'s Traveler Overlay
## (`ADR-0017` §6.4; `design/ux/observer-and-chronicle.md` Surface 7.2).
## [param filter] accepts `"off"`, `"watched"`, `"arc_leads"`, or `"elites"`.
## [param outliner_pins] optionally supplies Mortal Play outliner pin IDs (in addition to any
## `frontend.outliner_pins` / `outliner_pins` attached to [param s]).
## Enforces strict Mortal Fog-of-War: in Mortal Play, ALL `agency_visible == false` rows are
## excluded so live `step_pos` / `route_step_id` never leak across Fog of War. Observer Mode remains
## 100% omniscient. Scans `NpcTravelResolver.active_traveler_ids(db)` in `O(T_traveling)`, sorts
## candidates, and applies mode caps (`watched <= 32`, `arc_leads <= 40`, `elites <= 40`) BEFORE
## waypoint reconstruction. Strictly read-only, deep-copied, and safe when `s.player == null`.
static func active_travelers(s: GameSession, filter: String = "watched", outliner_pins: Array = []) -> Dictionary:
	var filt: String = filter.strip_edges().to_lower()
	if not (filt in ["off", "watched", "arc_leads", "elites"]):
		filt = "watched"
	if s == null or s.db == null:
		return {"ok": false, "filter": filt, "count": 0, "travelers": []}
	if filt == "off":
		return {"ok": true, "filter": "off", "count": 0, "travelers": []}

	var db: WorldDB = s.db
	var active_ids: PackedStringArray = _NpcTravelResolver.active_traveler_ids(db)
	if active_ids.is_empty():
		return {"ok": true, "filter": filt, "count": 0, "travelers": []}

	var is_obs: bool = _is_observer_mode(s)
	var player_id: String = str(s.player.id) if s.player != null else ""
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var watched_set: Dictionary = _observer_watched_pid_set(db)
	var mortal_pin_set: Dictionary = {} if is_obs else _mortal_outliner_pin_set(s, outliner_pins)
	var arc_role_map: Dictionary = _active_arc_role_map(db)
	var sect_idx: Dictionary = _active_sect_index(db)
	var active_sect_leaders: Dictionary = sect_idx["leaders"] as Dictionary
	var active_sects: Dictionary = sect_idx["active_sects"] as Dictionary
	var player_tie_pids: Dictionary = {}
	if not is_obs and player_id != "":
		for raw_t in db.ties_of_any(player_id):
			if raw_t is Dictionary:
				var ta: String = str((raw_t as Dictionary).get("a", ""))
				var tb: String = str((raw_t as Dictionary).get("b", ""))
				var other_id: String = tb if ta == player_id else ta
				if other_id != "" and other_id != player_id:
					player_tie_pids[other_id] = true

	var candidates: Array = []

	for pid in active_ids:
		if pid == "" or (player_id != "" and pid == player_id):
			continue
		var raw_p: Variant = people_tbl.get(pid, null)
		if not (raw_p is Dictionary):
			continue
		var rec: Dictionary = raw_p as Dictionary
		if not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
			continue
		var agent_v: Variant = rec.get("agent", null)
		if not (agent_v is Dictionary):
			continue
		var agent: Dictionary = agent_v as Dictionary
		var travel_v: Variant = agent.get("travel", null)
		if not (travel_v is Dictionary) or (travel_v as Dictionary).is_empty():
			continue
		var travel: Dictionary = travel_v as Dictionary
		if str(travel.get("dest_id", "")).strip_edges() == "":
			continue

		var vis: Dictionary = can_see_npc_agency(s, rec)
		# Strict Mortal Fog-of-War: never emit hidden travelers' live positions across Fog of War.
		if not is_obs and not bool(vis.get("visible", false)):
			continue

		var is_mortal_pinned: bool = (not is_obs) and mortal_pin_set.has(pid)
		var is_watched: bool = (
			(bool(rec.get("observer_watched", false)) or watched_set.has(pid))
			if is_obs
			else (is_mortal_pinned or bool(rec.get("observer_watched", false)) or watched_set.has(pid))
		)
		var is_arc_lead: bool = str(agent.get("arc_id", "")).strip_edges() != "" or arc_role_map.has(pid)
		var ridx: int = int(rec.get("realm_index", 0))
		var sid: String = str(rec.get("sect_id", "")).strip_edges()
		var srank: String = str(rec.get("sect_rank", "")).strip_edges()
		var is_sect_master: bool = active_sect_leaders.has(pid) or (
			srank == "tong_chu" and (sid == "" or active_sects.has(sid))
		)
		var is_elite: bool = ridx >= 4 or is_sect_master

		var include: bool = false
		match filt:
			"watched":
				if is_obs:
					include = is_watched
				else:
					include = (
						is_mortal_pinned
						or is_watched
						or player_tie_pids.has(pid)
						or bool(vis.get("visible", false))
					)
			"arc_leads":
				include = is_arc_lead
			"elites":
				include = is_elite
		if not include:
			continue

		candidates.append({
			"pid": pid,
			"rec": rec,
			"agent": agent,
			"travel": travel,
			"vis": vis,
			"watched": is_watched,
			"is_arc_lead": is_arc_lead,
			"is_elite": is_elite,
			"realm_index": ridx,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: int = 1 if bool(a["watched"]) else 0
		var wb: int = 1 if bool(b["watched"]) else 0
		if wa != wb:
			return wa > wb
		var aa: int = 1 if bool(a["is_arc_lead"]) else 0
		var ab: int = 1 if bool(b["is_arc_lead"]) else 0
		if aa != ab:
			return aa > ab
		var ea: int = 1 if bool(a["is_elite"]) else 0
		var eb: int = 1 if bool(b["is_elite"]) else 0
		if ea != eb:
			return ea > eb
		var ra: int = int(a["realm_index"])
		var rb: int = int(b["realm_index"])
		if ra != rb:
			return ra > rb
		return str(a["pid"]) < str(b["pid"])
	)

	var cap: int = int(_TRAVELER_CAP_BY_FILTER.get(filt, 40))
	if candidates.size() > cap:
		candidates.resize(cap)

	var provider: Object = _active_l10n_provider(null)
	var matrix_box: Array = [null]
	var arcs_idx: Dictionary = _active_arcs_lookup(db)
	var travelers: Array = []
	for cand_v in candidates:
		var c: Dictionary = cand_v as Dictionary
		travelers.append(
			_build_traveler_row(
				s,
				str(c["pid"]),
				c["rec"] as Dictionary,
				c["agent"] as Dictionary,
				c["travel"] as Dictionary,
				c["vis"] as Dictionary,
				bool(c["watched"]),
				bool(c["is_arc_lead"]),
				bool(c["is_elite"]),
				places_tbl,
				sects_tbl,
				provider,
				matrix_box,
				arcs_idx
			)
		)

	return {
		"ok": true,
		"filter": filt,
		"count": travelers.size(),
		"travelers": travelers,
	}.duplicate(true)


## Read-only batch query returning all visible living NPCs traveling toward any place in
## [param place_ids] in ONE SINGLE PASS over `NpcTravelResolver.active_traveler_ids(db)`
## (`O(T_traveling)`). Each place's traveler list is sorted prominence-first:
## `(watched DESC, is_arc_lead DESC, is_elite DESC, realm_index DESC, eta_seasons ASC, pid ASC)`.
## Returns deep-copied `{ok: bool, by_place: {place_id: Array[Dictionary]}, total: int}`.
## Strictly read-only and safe when `s.player == null`.
static func incoming_travelers_by_places(s: GameSession, place_ids: Array) -> Dictionary:
	if s == null or s.db == null:
		return {"ok": false, "by_place": {}, "total": 0}

	var target_places: Dictionary = {}
	var by_place: Dictionary = {}
	for raw_pl in place_ids:
		var clean_pl: String = str(raw_pl).strip_edges()
		if clean_pl != "" and not target_places.has(clean_pl):
			target_places[clean_pl] = true
			by_place[clean_pl] = []
	if target_places.is_empty():
		return {"ok": true, "by_place": {}, "total": 0}

	var db: WorldDB = s.db
	var active_ids: PackedStringArray = _NpcTravelResolver.active_traveler_ids(db)
	if active_ids.is_empty():
		return {"ok": true, "by_place": by_place, "total": 0}.duplicate(true)

	var is_obs: bool = _is_observer_mode(s)
	var player_id: String = str(s.player.id) if s.player != null else ""
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var watched_set: Dictionary = _observer_watched_pid_set(db)
	var mortal_pin_set: Dictionary = {} if is_obs else _mortal_outliner_pin_set(s)
	var arc_role_map: Dictionary = _active_arc_role_map(db)
	var sect_idx: Dictionary = _active_sect_index(db)
	var active_sect_leaders: Dictionary = sect_idx["leaders"] as Dictionary
	var active_sects: Dictionary = sect_idx["active_sects"] as Dictionary
	var provider: Object = _active_l10n_provider(null)
	var matrix_box: Array = [null]
	var arcs_idx: Dictionary = _active_arcs_lookup(db)
	var total: int = 0

	for pid in active_ids:
		if pid == "" or (player_id != "" and pid == player_id):
			continue
		var raw_p: Variant = people_tbl.get(pid, null)
		if not (raw_p is Dictionary):
			continue
		var rec: Dictionary = raw_p as Dictionary
		if not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
			continue
		var agent_v: Variant = rec.get("agent", null)
		if not (agent_v is Dictionary):
			continue
		var agent: Dictionary = agent_v as Dictionary
		var travel_v: Variant = agent.get("travel", null)
		if not (travel_v is Dictionary) or (travel_v as Dictionary).is_empty():
			continue
		var travel: Dictionary = travel_v as Dictionary
		var dest_id: String = str(travel.get("dest_id", "")).strip_edges()
		if not target_places.has(dest_id):
			continue

		var vis: Dictionary = can_see_npc_agency(s, rec)
		if not bool(vis.get("visible", false)):
			continue

		var is_watched: bool = (
			(bool(rec.get("observer_watched", false)) or watched_set.has(pid))
			if is_obs
			else (mortal_pin_set.has(pid) or bool(rec.get("observer_watched", false)) or watched_set.has(pid))
		)
		var is_arc_lead: bool = str(agent.get("arc_id", "")).strip_edges() != "" or arc_role_map.has(pid)
		var ridx: int = int(rec.get("realm_index", 0))
		var sid: String = str(rec.get("sect_id", "")).strip_edges()
		var srank: String = str(rec.get("sect_rank", "")).strip_edges()
		var is_sect_master: bool = active_sect_leaders.has(pid) or (
			srank == "tong_chu" and (sid == "" or active_sects.has(sid))
		)
		var is_elite: bool = ridx >= 4 or is_sect_master

		var bucket: Array = by_place[dest_id] as Array
		bucket.append(
			_build_traveler_row(
				s,
				pid,
				rec,
				agent,
				travel,
				vis,
				is_watched,
				is_arc_lead,
				is_elite,
				places_tbl,
				sects_tbl,
				provider,
				matrix_box,
				arcs_idx
			)
		)
		total += 1

	for pl_k in by_place:
		var rows: Array = by_place[pl_k] as Array
		if rows.size() > 1:
			rows.sort_custom(_compare_incoming_traveler_prominence)

	return {
		"ok": true,
		"by_place": by_place,
		"total": total,
	}.duplicate(true)


## Read-only. Lists all living NPCs currently traveling toward [param place_id] whose agency
## destination is visible under [method can_see_npc_agency] (all converging travelers in Observer
## Mode; only Friendly `>= 30` or fresh-rumour `<= 8` seasons travelers in Mortal Play).
## Scans `NpcTravelResolver.active_traveler_ids(db)` in `O(T_traveling)` and sorts prominence-first:
## `(watched DESC, is_arc_lead DESC, is_elite DESC, realm_index DESC, eta_seasons ASC, pid ASC)`.
## Returns deep copies and is safe when `s.player == null`.
static func incoming_travelers(s: GameSession, place_id: String) -> Dictionary:
	var clean_place: String = place_id.strip_edges()
	if s == null or s.db == null or clean_place == "":
		return {"ok": false, "place_id": clean_place, "count": 0, "travelers": []}
	var batch: Dictionary = incoming_travelers_by_places(s, [clean_place])
	if not bool(batch.get("ok", false)):
		return {"ok": false, "place_id": clean_place, "count": 0, "travelers": []}
	var by_place: Dictionary = batch.get("by_place", {}) as Dictionary
	var travelers: Array = Array(by_place.get(clean_place, []))
	return {
		"ok": true,
		"place_id": clean_place,
		"count": travelers.size(),
		"travelers": travelers,
	}


# --- Emergent Multi-Stage NPC Arcs Read Queries (`EPIC-NA-02`, Story 4.1, ADR-0017) ---

const _ARC_CANONICAL_FAMILIES: Array[String] = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const _ARC_FAMILY_KEYS := {
	"blood_vendetta": "ui.arcs.family_blood_vendetta",
	"forbidden_bond": "ui.arcs.family_forbidden_bond",
	"relic_scramble": "ui.arcs.family_relic_scramble",
	"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
	"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
	"sect_schism": "ui.arcs.family_sect_schism",
	"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
	"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
}

const _ARC_FAMILY_FALLBACKS := {
	"blood_vendetta": "Blood Vendetta",
	"forbidden_bond": "Forbidden Bond",
	"relic_scramble": "Relic Scramble",
	"mentor_betrayal": "Mentor Betrayal",
	"prodigy_rivalry": "Prodigy Rivalry",
	"sect_schism": "Sect Schism",
	"fallen_sect_revival": "Fallen Sect Revival",
	"hermit_inheritance": "Hermit Inheritance",
}


static func _arc_family_display_label(provider: Object, family_id: String) -> String:
	var fam: String = family_id.strip_edges().to_lower()
	if fam == "":
		return ""
	var fb: String = str(_ARC_FAMILY_FALLBACKS.get(fam, fam.replace("_", " ").capitalize()))
	var key: String = str(_ARC_FAMILY_KEYS.get(fam, ""))
	if key != "":
		var lbl: String = _l10n_t(provider, key, "")
		if lbl != "" and lbl != key:
			return lbl
	var ov_name: String = _resolve_provider_opt_field(provider, "npc_emergent_arcs", fam, "name")
	if ov_name != "":
		return ov_name
	return fb


static func _active_arcs_lookup(db: WorldDB) -> Dictionary:
	var by_id: Dictionary = {}
	var by_pid: Dictionary = {}
	if db == null:
		return {"by_id": by_id, "by_pid": by_pid}
	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var active_v: Variant = arcs_rec.get("active", null)
	if not (active_v is Array):
		return {"by_id": by_id, "by_pid": by_pid}
	for raw_arc in active_v as Array:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
		if aid != "":
			by_id[aid] = arc
		for rp_v in _extract_arc_role_pairs(arc.get("roles", null)):
			var rpid: String = str((rp_v as Dictionary).get("pid", "")).strip_edges()
			if rpid != "" and not by_pid.has(rpid):
				by_pid[rpid] = arc
	return {"by_id": by_id, "by_pid": by_pid}


static func _resolve_pursue_arc_goal_label(
	db: WorldDB,
	gd: GameData,
	provider: Object,
	pid: String,
	agent: Dictionary,
	travel: Dictionary,
	fallback_label: String,
	arcs_idx: Dictionary = {}
) -> String:
	var idx: Dictionary = arcs_idx if not arcs_idx.is_empty() else _active_arcs_lookup(db)
	var by_id: Dictionary = idx.get("by_id", {}) as Dictionary
	var by_pid: Dictionary = idx.get("by_pid", {}) as Dictionary
	var arc: Dictionary = {}
	for cand_raw in [
		travel.get("dest_ref_id", ""),
		travel.get("arc_id", ""),
		agent.get("arc_id", ""),
	]:
		var cid: String = str(cand_raw).strip_edges()
		if cid != "" and by_id.has(cid):
			arc = by_id[cid] as Dictionary
			break
	if arc.is_empty() and pid != "" and by_pid.has(pid):
		arc = by_pid[pid] as Dictionary
	if arc.is_empty():
		return fallback_label
	var fam: String = str(arc.get("family", "")).strip_edges().to_lower()
	var vid: String = str(arc.get("variant_id", "")).strip_edges()
	if vid == "" and fam != "" and gd != null:
		var cfg_idx: Dictionary = _arc_config_indexes(gd)
		var def_map: Dictionary = cfg_idx.get("default_variant_by_family", {}) as Dictionary
		if def_map.has(fam):
			vid = str(def_map[fam])
	var title_s: String = ""
	if vid != "":
		title_s = _resolve_provider_opt_field(provider, "npc_emergent_arcs", vid, "title")
	if title_s == "":
		title_s = str(arc.get("title", "")).strip_edges()
	if title_s == "" and fam != "":
		title_s = _arc_family_display_label(provider, fam)
	if title_s == "":
		return fallback_label
	var stg: int = clampi(int(arc.get("stage", 1)), 1, 4)
	if stg == 3:
		return _l10n_t(
			provider,
			"ui.arcs.travel_goal_climax_fmt",
			"{title} — Climax",
			{"title": title_s}
		)
	return _l10n_t(
		provider,
		"ui.arcs.travel_goal_fmt",
		"{title} (Stage {stage}/4)",
		{"title": title_s, "stage": stg}
	)


static func _arc_config_indexes(gd: GameData) -> Dictionary:
	var variants_by_id: Dictionary = {}
	var default_variant_by_family: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file("npc_emergent_arcs"):
		return {
			"variants_by_id": variants_by_id,
			"default_variant_by_family": default_variant_by_family,
		}
	var raw_cfg: Variant = gd.file("npc_emergent_arcs")
	if not (raw_cfg is Dictionary):
		return {
			"variants_by_id": variants_by_id,
			"default_variant_by_family": default_variant_by_family,
		}
	for raw_fam in Array((raw_cfg as Dictionary).get("families", [])):
		if not (raw_fam is Dictionary):
			continue
		var fam_d: Dictionary = raw_fam as Dictionary
		var fam_id: String = str(fam_d.get("id", "")).strip_edges().to_lower()
		for raw_var in Array(fam_d.get("variants", [])):
			if not (raw_var is Dictionary):
				continue
			var var_d: Dictionary = raw_var as Dictionary
			var vid: String = str(var_d.get("id", "")).strip_edges()
			if vid == "":
				continue
			var stages_by_num: Dictionary = {}
			var max_stg: int = 0
			for raw_st in Array(var_d.get("stages", [])):
				if not (raw_st is Dictionary):
					continue
				var st_d: Dictionary = raw_st as Dictionary
				var snum: int = int(st_d.get("stage", 0))
				if snum > 0:
					stages_by_num[snum] = st_d
					max_stg = maxi(max_stg, snum)
			var entry := {
				"id": vid,
				"family": fam_id,
				"max_stage": maxi(1, max_stg) if max_stg > 0 else 4,
				"stages_by_num": stages_by_num,
			}
			variants_by_id[vid] = entry
			if fam_id != "" and not default_variant_by_family.has(fam_id):
				default_variant_by_family[fam_id] = vid
	return {
		"variants_by_id": variants_by_id,
		"default_variant_by_family": default_variant_by_family,
	}


static func _observer_watched_arc_set(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var obs_rec: Dictionary = db.peek_record("world", "w_observer_state")
	var wl_v: Variant = obs_rec.get("watchlist_arcs", null)
	if wl_v is Array:
		for raw_a in wl_v as Array:
			if raw_a is String:
				var aid: String = (raw_a as String).strip_edges()
				if aid != "":
					out[aid] = true
			elif raw_a is Dictionary:
				var aid2: String = str((raw_a as Dictionary).get("arc_id", (raw_a as Dictionary).get("id", ""))).strip_edges()
				if aid2 != "":
					out[aid2] = true
	return out


static func _extract_arc_role_pairs(roles_v: Variant) -> Array:
	var out: Array = []
	var seen_pids: Dictionary = {}
	if roles_v is Dictionary:
		var roles_d: Dictionary = roles_v as Dictionary
		var ordered_keys: Array[String] = []
		for pref in ["lead_a", "lead_b"]:
			if roles_d.has(pref):
				ordered_keys.append(pref)
		var other_keys: Array = roles_d.keys()
		other_keys.sort()
		for rk_v in other_keys:
			var rks: String = str(rk_v)
			if not ordered_keys.has(rks):
				ordered_keys.append(rks)
		for rkey in ordered_keys:
			var rv: Variant = roles_d[rkey]
			if rv is String:
				var pid: String = (rv as String).strip_edges()
				if pid != "" and not seen_pids.has(pid):
					seen_pids[pid] = true
					out.append({"role": rkey, "pid": pid})
			elif rv is Array:
				for item in rv as Array:
					var ipid: String = str(item).strip_edges()
					if ipid != "" and not seen_pids.has(ipid):
						seen_pids[ipid] = true
						out.append({"role": rkey, "pid": ipid})
	elif roles_v is Array:
		for raw_r in roles_v as Array:
			if raw_r is String:
				var pid2: String = (raw_r as String).strip_edges()
				if pid2 != "" and not seen_pids.has(pid2):
					seen_pids[pid2] = true
					out.append({"role": "lead", "pid": pid2})
			elif raw_r is Dictionary:
				var rd: Dictionary = raw_r as Dictionary
				var pid3: String = str(rd.get("pid", rd.get("id", ""))).strip_edges()
				if pid3 != "" and not seen_pids.has(pid3):
					seen_pids[pid3] = true
					out.append({"role": str(rd.get("role", "lead")), "pid": pid3})
	return out


static func _resolve_arc_beat_label(
	provider: Object, variant_id: String, family_id: String, stage_num: int, max_stage: int, variants_by_id: Dictionary
) -> String:
	var stg: int = clampi(stage_num, 1, maxi(1, max_stage))
	var stage_id: String = _resolve_arc_stage_id(variant_id, family_id, stg, variants_by_id)
	if stage_id != "":
		var beat: String = _resolve_provider_opt_field(provider, "npc_emergent_arcs", stage_id, "beat_label")
		if beat != "":
			return beat
	return _l10n_t(provider, "ui.arcs.stage_badge", "Stage {stage}/4", {"stage": stg})


static func _resolve_arc_stage_id(
	variant_id: String, family_id: String, stg: int, variants_by_id: Dictionary
) -> String:
	var stage_id: String = ""
	if variant_id != "" and variants_by_id.has(variant_id):
		var var_entry: Dictionary = variants_by_id[variant_id] as Dictionary
		var sbn: Dictionary = var_entry.get("stages_by_num", {}) as Dictionary
		if sbn.has(stg):
			stage_id = str((sbn[stg] as Dictionary).get("id", "")).strip_edges()
	if stage_id == "":
		if variant_id != "":
			stage_id = "%s_s%d" % [variant_id, stg]
		elif family_id != "":
			stage_id = "%s_v1_s%d" % [family_id, stg]
	return stage_id


static func _resolve_arc_headline(
	provider: Object,
	variant_id: String,
	family_id: String,
	stage_num: int,
	max_stage: int,
	variants_by_id: Dictionary,
	lead_a_name: String,
	lead_b_name: String,
	place_name: String
) -> String:
	var stg: int = clampi(stage_num, 1, maxi(1, max_stage))
	var stage_id: String = _resolve_arc_stage_id(variant_id, family_id, stg, variants_by_id)
	if stage_id == "":
		return ""
	var tpl: String = _resolve_provider_opt_field(provider, "npc_emergent_arcs", stage_id, "headline")
	if tpl == "":
		return ""
	if tpl.contains("{lead_a}") and lead_a_name == "":
		return ""
	if tpl.contains("{lead_b}") and lead_b_name == "":
		return ""
	if tpl.contains("{place}") and place_name == "":
		return ""
	var out: String = tpl
	if lead_a_name != "":
		out = out.replace("{lead_a}", lead_a_name)
	if lead_b_name != "":
		out = out.replace("{lead_b}", lead_b_name)
	if place_name != "":
		out = out.replace("{place}", place_name)
	out = out.strip_edges()
	if out.contains("{") or out.contains("}") or out.contains("$"):
		return ""
	return out


static func _variant_references_any_pid(val: Variant, pids: Dictionary, depth: int = 4) -> bool:
	if depth <= 0 or pids.is_empty():
		return false
	if val is String or val is StringName:
		var s_val: String = str(val).strip_edges()
		return s_val != "" and pids.has(s_val)
	if val is Array:
		for item in val as Array:
			if _variant_references_any_pid(item, pids, depth - 1):
				return true
		return false
	if val is Dictionary:
		for v in (val as Dictionary).values():
			if _variant_references_any_pid(v, pids, depth - 1):
				return true
		return false
	return false


static func _event_references_any_pid(ev: Dictionary, pids: Dictionary) -> bool:
	if pids.is_empty():
		return false
	var ppl_v: Variant = ev.get("people", null)
	if ppl_v is Array:
		for raw_p in ppl_v as Array:
			var sp: String = str(raw_p).strip_edges()
			if sp != "" and pids.has(sp):
				return true
	var tgt_v: Variant = ev.get("targets", null)
	if tgt_v is Array:
		for raw_t in tgt_v as Array:
			var st: String = str(raw_t).strip_edges()
			if st != "" and pids.has(st):
				return true
	for k in [
		"actor_id",
		"subject_id",
		"target_id",
		"lead_a",
		"lead_b",
		"person_id",
		"a",
		"b",
		"winner",
		"loser",
		"killer",
		"victim",
		"primary_pid",
		"secondary_id",
	]:
		var sv: String = str(ev.get(k, "")).strip_edges()
		if sv != "" and pids.has(sv):
			return true
	var data_v: Variant = ev.get("data", null)
	if data_v is Dictionary and _variant_references_any_pid(data_v, pids, 4):
		return true
	return false


## Read-only. Returns filtered, sorted, paginated active emergent NPC arcs from `world:w_npc_arcs`
## for `ObserverWatchlistPopover` and `WorldLegendsWindow` Tab 5 (`Live Dramas`, `EPIC-NA-02` Story 4.1).
## Enforces Mortal Fog-of-War (`AC-NA-16`): in Mortal Play (`not is_observer_mode()` and
## `not is_sandbox_mode()`), only arcs where at least one participant satisfies [method can_see_npc_agency]
## are returned, with unseen co-participants cleanly redacted. Observer Mode and Sandbox Mode are omniscient.
## Deep-copied, null-player safe, and memoized strictly inside non-serialized [member GameSession._read_cache].
static func active_arcs(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var family_f: String = str(opts.get("family", "")).strip_edges().to_lower()
	if family_f == "all":
		family_f = ""
	var stage_f: int = clampi(int(opts.get("stage", 0)), 0, 4)
	var climax_only: bool = bool(opts.get("climax_only", false))
	var watched_only: bool = bool(opts.get("watched_only", false))
	var search_raw: String = str(opts.get("search", opts.get("query", ""))).strip_edges()
	var search_folded: String = TextNorm.fold(search_raw)
	var sort_mode: String = str(opts.get("sort", "stage")).strip_edges().to_lower()
	if not (sort_mode in ["stage", "recent", "family"]):
		sort_mode = "stage"
	var req_page: int = maxi(1, int(opts.get("page", 1)))
	var req_page_size: int = int(opts.get("page_size", 20))
	var watched_cap: int = 16
	if s != null and s.gd != null:
		var obs_cfg: Dictionary = s.gd.observer_mode()
		var caps_v: Variant = obs_cfg.get("caps", null)
		if caps_v is Dictionary and (caps_v as Dictionary).has("watchlist_arcs"):
			watched_cap = maxi(1, int((caps_v as Dictionary).get("watchlist_arcs", 16)))

	if s == null or s.db == null:
		return {
			"ok": false,
			"total": 0,
			"total_all": 0,
			"watched_count": 0,
			"watched_cap": watched_cap,
			"page": req_page,
			"page_size": 80 if req_page_size <= 0 else clampi(req_page_size, 1, 80),
			"total_pages": 0,
			"families_summary": {},
			"rows": [],
			"is_observer": false,
			"mortal_fog": false,
		}

	var is_obs: bool = _is_observer_mode(s)
	var is_sb: bool = _is_sandbox_mode(s)
	var omniscient: bool = is_obs or is_sb
	var provider: Object = _active_l10n_provider(opts.get("loc", null))
	var locale_code: String = str(opts.get("locale", "")).strip_edges()
	if locale_code == "" and provider != null and provider.has_method(&"active_locale"):
		locale_code = str(provider.call(&"active_locale"))

	var cache_key: String = "active_arcs:%d:%d:%d:%d:%s:%d:%d:%d:%s:%s:%d:%d:%s" % [
		s.state_revision,
		s.season_index(),
		1 if is_obs else 0,
		1 if omniscient else 0,
		family_f,
		stage_f,
		1 if climax_only else 0,
		1 if watched_only else 0,
		search_folded,
		sort_mode,
		req_page,
		req_page_size,
		locale_code,
	]
	var cached_v: Variant = s._read_cache.get(cache_key, null)
	if cached_v is Dictionary:
		return (cached_v as Dictionary).duplicate(true)

	var db: WorldDB = s.db
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var events_tbl: Dictionary = db.table_view("events")
	var live_divine_causes: Dictionary = {}
	var obs_state_rec: Dictionary = db.peek_record("world", "w_observer_state")
	for raw_iv in Array(obs_state_rec.get("intervention_log", [])):
		if raw_iv is Dictionary:
			var iv_id: String = str((raw_iv as Dictionary).get("intervention_id", "")).strip_edges()
			if iv_id != "":
				live_divine_causes[iv_id] = raw_iv
	var watched_arcs: Dictionary = _observer_watched_arc_set(db)
	var watched_npcs: Dictionary = _observer_watched_pid_set(db)
	var cfg_idx: Dictionary = _arc_config_indexes(s.gd)
	var variants_by_id: Dictionary = cfg_idx["variants_by_id"] as Dictionary
	var default_var_by_fam: Dictionary = cfg_idx["default_variant_by_family"] as Dictionary

	var arcs_rec: Dictionary = db.peek_record("world", "w_npc_arcs")
	var raw_active: Array = Array(arcs_rec.get("active", []))
	var families_summary: Dictionary = {}
	var total_all: int = 0
	var filtered: Array = []

	for raw_arc in raw_active:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var aid: String = str(arc.get("arc_id", arc.get("id", ""))).strip_edges()
		if aid == "":
			continue
		var fam: String = str(arc.get("family", "")).strip_edges().to_lower()
		var fam_label: String = _arc_family_display_label(provider, fam)
		var vid: String = str(arc.get("variant_id", "")).strip_edges()
		if vid == "" and fam != "" and default_var_by_fam.has(fam):
			vid = str(default_var_by_fam[fam])
		var max_stg: int = 4
		if vid != "" and variants_by_id.has(vid):
			max_stg = maxi(1, int((variants_by_id[vid] as Dictionary).get("max_stage", 4)))
		var stg: int = clampi(int(arc.get("stage", 1)), 1, max_stg)
		var state_s: String = str(arc.get("state", "STAGE_ACTIVE")).strip_edges()

		var role_pairs: Array = _extract_arc_role_pairs(arc.get("roles", null))
		var participants: Array[Dictionary] = []
		var redacted_pids: Dictionary = {}
		var any_visible: bool = omniscient
		var fallback_place_id: String = ""
		var search_names: PackedStringArray = PackedStringArray()

		for rp_v in role_pairs:
			var rp: Dictionary = rp_v as Dictionary
			var pid: String = str(rp.get("pid", "")).strip_edges()
			var rkey: String = str(rp.get("role", "lead"))
			var prec_v: Variant = people_tbl.get(pid, null)
			var prec: Dictionary = prec_v as Dictionary if prec_v is Dictionary else {"id": pid}
			var p_visible: bool = omniscient or bool(can_see_npc_agency(s, prec).get("visible", false))
			if p_visible:
				any_visible = true
				var p_name: String = str(prec.get("name", pid)).strip_edges()
				if p_name == "":
					p_name = pid
				var p_loc: String = str(prec.get("location_id", "")).strip_edges()
				if fallback_place_id == "" and p_loc != "":
					fallback_place_id = p_loc
				search_names.append(p_name)
				participants.append({
					"id": pid,
					"name": p_name,
					"role": rkey,
					"realm_index": int(prec.get("realm_index", 0)),
					"alive": bool(prec.get("alive", true)),
					"watched": bool(prec.get("observer_watched", false)) or watched_npcs.has(pid),
				})
			else:
				if pid != "":
					redacted_pids[pid] = true
				participants.append({
					"id": "",
					"name": _l10n_t(provider, "ui.arcs.unknown_cultivator", "Unknown Cultivator"),
					"role": rkey,
					"realm_index": -1,
					"alive": true,
					"watched": false,
					"redacted": true,
				})

		if not omniscient and not any_visible:
			continue

		total_all += 1
		if fam != "":
			families_summary[fam] = int(families_summary.get(fam, 0)) + 1

		var is_watched: bool = watched_arcs.has(aid)
		if family_f != "" and fam != family_f:
			continue
		if stage_f > 0 and stg != stage_f:
			continue
		if climax_only and stg != 3:
			continue
		if watched_only and not is_watched:
			continue

		var title_s: String = ""
		if vid != "":
			title_s = _resolve_provider_opt_field(provider, "npc_emergent_arcs", vid, "title")
		if title_s == "":
			title_s = str(arc.get("title", "")).strip_edges()
		if title_s == "":
			title_s = fam_label if fam_label != "" else aid

		var place_id: String = str(arc.get("place_id", "")).strip_edges()
		if place_id == "":
			place_id = fallback_place_id
		var place_name: String = ""
		if place_id != "":
			var pl_v: Variant = places_tbl.get(place_id, null)
			if pl_v is Dictionary:
				place_name = str((pl_v as Dictionary).get("name", place_id)).strip_edges()
			if place_name == "":
				place_name = place_id

		var next_stg: int = mini(stg + 1, max_stg)
		var next_beat: String = _resolve_arc_beat_label(provider, vid, fam, next_stg, max_stg, variants_by_id)

		var lead_a_name: String = ""
		var lead_b_name: String = ""
		for p_entry in participants:
			var r_s: String = str(p_entry.get("role", ""))
			var n_s: String = str(p_entry.get("name", "")).strip_edges()
			if r_s == "lead_a" and lead_a_name == "":
				lead_a_name = n_s
			elif r_s == "lead_b" and lead_b_name == "":
				lead_b_name = n_s
		if lead_a_name == "" and participants.size() >= 1:
			lead_a_name = str(participants[0].get("name", "")).strip_edges()
		if lead_b_name == "" and participants.size() >= 2:
			lead_b_name = str(participants[1].get("name", "")).strip_edges()
		var live_last_event_id: String = str(arc.get("last_event_id", "")).strip_edges()
		if not omniscient and live_last_event_id != "" and not redacted_pids.is_empty():
			var last_ev_v: Variant = events_tbl.get(live_last_event_id, null)
			if last_ev_v is Dictionary and _event_references_any_pid(last_ev_v as Dictionary, redacted_pids):
				live_last_event_id = ""

		var latest_headline: String = ""
		if live_last_event_id != "":
			var latest_ev_v: Variant = events_tbl.get(live_last_event_id, null)
			if latest_ev_v is Dictionary and ProseComposer.has_composer_payload(latest_ev_v as Dictionary):
				latest_headline = ProseComposer.compose_event(
					provider,
					latest_ev_v as Dictionary,
					db,
					str(opts.get("locale", "")).strip_edges()
				)
		if latest_headline == "":
			latest_headline = _resolve_arc_headline(
				provider, vid, fam, stg, max_stg, variants_by_id, lead_a_name, lead_b_name, place_name
			)

		var raw_cause_ref: String = str(arc.get("cause_ref", "")).strip_edges()
		var live_cause_ref: String = (
			raw_cause_ref
			if (raw_cause_ref != "" and (events_tbl.has(raw_cause_ref) or live_divine_causes.has(raw_cause_ref)))
			else ""
		)
		if not omniscient and live_cause_ref != "" and not redacted_pids.is_empty():
			var cause_ev_v: Variant = events_tbl.get(live_cause_ref, null)
			if cause_ev_v is Dictionary and _event_references_any_pid(cause_ev_v as Dictionary, redacted_pids):
				live_cause_ref = ""
			elif live_divine_causes.has(live_cause_ref):
				var cause_iv_v: Variant = live_divine_causes.get(live_cause_ref, null)
				if cause_iv_v is Dictionary and _variant_references_any_pid(cause_iv_v, redacted_pids, 4):
					live_cause_ref = ""

		if search_folded != "":
			var hay_parts: PackedStringArray = PackedStringArray([
				aid,
				title_s,
				fam_label,
				fam,
				place_name,
				next_beat,
				latest_headline,
			])
			for sn in search_names:
				hay_parts.append(sn)
			var hay: String = TextNorm.fold(" ".join(hay_parts))
			if not hay.contains(search_folded):
				continue

		filtered.append({
			"arc_id": aid,
			"family": fam,
			"family_label": fam_label,
			"variant_id": vid,
			"title": title_s,
			"stage": stg,
			"max_stage": max_stg,
			"climax_imminent": stg == 3,
			"state": state_s,
			"place_id": place_id,
			"place_name": place_name,
			"seeded_season": int(arc.get("seeded_season", 0)),
			"stage_entered_season": int(arc.get("stage_entered_season", arc.get("seeded_season", 0))),
			"next_eligible_season": int(arc.get("next_eligible_season", 0)),
			"next_beat_label": next_beat,
			"latest_headline": latest_headline,
			"watched": is_watched,
			"participants": participants,
			"cause_ref": live_cause_ref,
			"last_event_id": live_last_event_id,
		})

	match sort_mode:
		"recent":
			filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var sa: int = int(a["stage_entered_season"])
				var sb: int = int(b["stage_entered_season"])
				if sa != sb:
					return sa > sb
				var sta: int = int(a["stage"])
				var stb: int = int(b["stage"])
				if sta != stb:
					return sta > stb
				return str(a["arc_id"]) < str(b["arc_id"])
			)
		"family":
			filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var fa: String = TextNorm.fold(str(a["family_label"]))
				var fb: String = TextNorm.fold(str(b["family_label"]))
				if fa != fb:
					return fa < fb
				var sta: int = int(a["stage"])
				var stb: int = int(b["stage"])
				if sta != stb:
					return sta > stb
				return str(a["arc_id"]) < str(b["arc_id"])
			)
		_:
			filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var sta: int = int(a["stage"])
				var stb: int = int(b["stage"])
				if sta != stb:
					return sta > stb
				return str(a["arc_id"]) < str(b["arc_id"])
			)

	var total_filtered: int = filtered.size()
	var eff_page_size: int = 80 if req_page_size <= 0 else clampi(req_page_size, 1, 80)
	var total_pages: int = 0
	var cur_page: int = 1
	var page_rows: Array = []
	if total_filtered > 0:
		if req_page_size <= 0:
			total_pages = 1
			cur_page = 1
			page_rows = filtered.slice(0, mini(total_filtered, 80))
		else:
			total_pages = int(ceilf(float(total_filtered) / float(eff_page_size)))
			cur_page = clampi(req_page, 1, total_pages)
			var start_idx: int = (cur_page - 1) * eff_page_size
			var end_idx: int = mini(total_filtered, start_idx + eff_page_size)
			page_rows = filtered.slice(start_idx, end_idx)

	var result := {
		"ok": true,
		"total": total_filtered,
		"total_all": total_all,
		"watched_count": watched_arcs.size(),
		"watched_cap": watched_cap,
		"page": cur_page,
		"page_size": eff_page_size,
		"total_pages": total_pages,
		"families_summary": families_summary,
		"rows": page_rows,
		"is_observer": is_obs,
		"mortal_fog": not omniscient,
	}
	s.cache_put(cache_key, result.duplicate(true))
	return result.duplicate(true)
