class_name GameSession
extends RefCounted
## One life: owns the clock, the player, the world database and every gameplay service,
## and exposes each player action as a method that returns {ok, lines, ...}.
## Frontends (the debug terminal now, a Godot UI later) only call this API and render
## the returned lines; no gameplay rule lives in a frontend.
## Design: design/gdd/game-concept.md (core loop: seasons, actions, events, breakthroughs).
##
## Time model: one turn = one season (0.25 year). Every action that costs time passes
## seasons through [method _pass_season], which ages herbs, the player and the world.
##
## Usage:
## [codeblock]
## var s := GameSession.new(GameData.load_from(), LlmService.new(gd))
## s.new_game(42, {"mode": "roll", "name": "Lâm Vô Danh", "gender": "male", "origin": "tan_tu"})
## var r: Dictionary = s.cultivate(4)
## for line in r.lines: print(line)
## if s.has_pending_event(): s.choose(0)
## [/codeblock]

signal life_ended(summary: Dictionary)
## A great breakthrough succeeded (player only, Realms rule 9). [param realm_index] is the new realm.
signal breakthrough_succeeded(realm_index: int)

const SAVE_VERSION := 3
## Save versions load_dict can read (ADR-0011 Section 3: hybrid v3 + fail-closed w_meta;
## version 2 is the retired 300-level ladder with a dedicated refusal message; historical pre-w_meta v1 is retired).
const SAVE_VERSIONS_READ := [3]
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _EventEngine := preload("res://src/gameplay/events/event_engine.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _EventBudget := preload("res://src/gameplay/events/event_budget.gd")
const _QuestBoard := preload("res://src/gameplay/quests/quest_board.gd")
const _QuestService := preload("res://src/gameplay/quests/quest_service.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")

static var _pending_evict_mutex: Mutex = Mutex.new()
static var _pending_evict_ids: Array[int] = []

var gd: GameData
var tree: DaoDoTree
## Set by [method load_dict] when the loaded player's tree was migrated from the generated map (rule 19).
var _player_migrated: bool = false
var _player_migration_refund_pts: int = 0
var llm: LlmService
var db: WorldDB
var rng := RandomNumberGenerator.new()

var items: ItemFactory
var builds: BuildGenerator
var field: HerbField
var alchemy: Alchemy
var refinery: Refinery
var talismans: Talismans
var beasts: BeastKeeper
## Spirit Insect Colonies (Linh Trùng) lifecycle keeper (ADR-0014, Spirit Beasts #19).
var colonies: _InsectColonyKeeper
var formations: Formations
var market: Market
var ticker: WorldTicker
## Sects & Missions, the member's side (standing, contribution, joining, promotion, leaving).
var sect_members: SectMembers
## Power Rankings (design/gdd/power-rankings.md; ADR-0003), behind combat_rankings.json "enabled".
var ratings: RatingService
## Runs each season's rating batch on a background thread while the season is played (ADR-0003 decision 6); false
## runs it, blocking, when the season ends (tools and tests). Either way the batch completes, so results do not
## depend on how fast the season was played.
var ratings_background: bool = true
## {season, panels, panel_fights, pair_fights} of the last applied season batch (the terminal's 'rankings').
var last_rating_batch: Dictionary = {}
## The batch planned at this season's start (running in the background through this season and the next).
var _rating_batch: SeasonBatch
## The batch planned at the previous season's start: it applies at the end of this season (power-rankings.md rule 13,
## one season late, user decision 2026-11-22), so End turn waits only if it is still running a whole season later.
var _rating_prev: SeasonBatch
## A multi-season command in progress (user decision 2026-11-14): the seasons that begin and end inside it share one
## season_fight_budget, split evenly in order, so a command waits for about one season's batch however many seasons
## it passes. _bulk_left counts the command's seasons still to pass; -1 outside such a command.
var _bulk_left: int = -1
var _bulk_share: int = 0
var _bulk_rem: int = 0
var _bulk_overshoot: bool = false
## Transient stepped multi-season handle (never serialized; released by multi_end without cancelling persisted sealing_job).
var _multi_run: Dictionary = {}
## Latched UI/player Stop flag applied at the next season boundary (hud.md:642-644).
var _multi_stop_latched: bool = false
var templates: EventTemplateSource
var validator: EventValidator
var resolver: EventResolver
## Event Engine (#23) orchestrator: pulses, hooks, follow-ups, stories, NPC off-screen events (no back-ref to self).
var event_engine: _EventEngine
## Template Quests (#31) standing town/sect boards (no back-ref to self).
var quest_board: _QuestBoard
## Template Quests (#31) lifecycle, stages, payouts, and Event Engine story bridge (no back-ref to self).
var quests: _QuestService
var narrator: Narrator
## NPC Interaction & Dialogue (#30): verbs, loans, spars, and voiced replies (no back-reference to self).
var interactions: InteractionService
## Share of the current season's focus spent on timed interactions (GDD Rule 4, 0.0..1.0).
var season_time_used: float = 0.0

var seed_value: int = 0
var year: int = 0
var season: int = 0
var player: Character
## Normalized event waiting for a choice ({} when none).
var pending_event: Dictionary = {}
## {source, warnings, llm_error} of the pending event.
var pending_meta: Dictionary = {}
## Post-duel cultivator Mercy decision waiting for spare/kill ({event, choice_index, target_id, title}; {} when none).
var pending_mercy: Dictionary = {}
## Pending Destiny Perk offer waiting for selection ([perk_id, ...]; [] when none; ADR-0011 Section 5).
var pending_perk_offer: Array = []
## Origin of [member pending_perk_offer]: "" | "birth" | "heir" | "rebirth".
var pending_perk_context: String = ""
## Pending The Way (Đạo) glimpse offer waiting for pick or decline
## ({realm: int, offer: [way_id, ...], source_event: String}; {} when none; ADR-0016 Decisions 3-4).
var pending_way_glimpse: Dictionary = {}
var life_over: bool = false
## Set when debug commands touched this life: it can no longer earn achievements.
var cheated: bool = false
## The main character's edge (thiên mệnh, starting items, cơ duyên); false = baseline life.
var edge: bool = true
## Realm index -> cơ duyên events offered in that realm.
var co_duyen_used: Dictionary = {}
## Events of the running action (a breakthrough, the end of the life), handed back by [method run] in its result
## (ADR-0006 decision 7). Not saved.
var _events: Array = []
## Ephemeral read-query memoization cache cap (ADR-0006, AC-GL-30). Not saved.
const READ_CACHE_MAX_ENTRIES := 128
## Monotonic ephemeral state revision incremented on mutating actions (ADR-0006). Not saved.
var state_revision: int = 0
## Ephemeral read-query memoization cache keyed by [member state_revision] (ADR-0006). Not saved.
var _read_cache: Dictionary = {}
var epitaph_text: String = ""
## What the player knows of the map: known tiles and places, clues, finds (Travel & Map rule 14; null in an old world).
var knowledge: MapKnowledge = null
## The new game's chosen start place (a continent place id or name; "" = picked), read by _place_player.
var _start_home: String = ""
## Lines from the yearly tick (upkeep, stipend) shown with the next action's result.
var _notices: Array = []

# --- Heavenly Tribulation (#22) ---------------------------------------------------
var _tribulation_enabled: Variant = null
## Playthrough Heavenly Tribulation toggle (fixed at new_game; default ON from tribulation_rules.json).
var tribulation_enabled: bool:
	get:
		if _tribulation_enabled == null:
			return TribulationRules.is_enabled(gd) if gd != null else true
		return bool(_tribulation_enabled)
	set(v):
		_tribulation_enabled = bool(v)
## Pending survival reward choices until claimed ({step_id, choices, buff}); empty otherwise.
var pending_tribulation_reward: Dictionary = {}
## Transient last tribulation result (wave summaries & Combat logs for UI/Terminal replay; not saved).
var last_tribulation: Dictionary = {}
## Optional injected fight callable for deterministic tribulation integration tests (empty = real CombatService).
var tribulation_fight_fn: Callable = Callable()
## Transient Fight Preparation toggles for the next Heavenly Tribulation attempt (offense_prep, defense_prep, phu_bao_armed).
var tribulation_prep: Dictionary = {}

# --- Utility Talisman Toggles (m1-tl-006; transient UI/session state, not serialized) ---
## Explicit Breakthrough Preview `pha_canh` toggle override (`null` = default ON on first pill attempt).
var _breakthrough_pha_canh_override: Variant = null
## Transient Event Card utility toggles (`than_hanh` flee, `an_than` hide; OFF by default, cleared per event).
var _event_talisman_toggles: Dictionary = {}
## Transient Travel Focus Comparison departure toggles (`use_suc_dia`, `use_an_than`; OFF by default, cleared per trip).
var _travel_talisman_toggles: Dictionary = {"use_suc_dia": false, "use_an_than": false}
## Transient Fight Preparation talisman toggles (`offense_prep`, `defense_prep`, `phu_bao_armed`; OFF/SAFE by default).
var _fight_prep_talismans: Dictionary = {"offense_prep": {}, "defense_prep": {}, "phu_bao_armed": false}
## Transient R8 Pre-Fight Preparation Choice overrides (`source_id -> choice value`); defaults to `player.prep_choice_presets`.
var _fight_prep_choices: Dictionary = {}

# --- Codex & Karmic Carryover (#12) -----------------------------------------------
## Profile-level Codex store (defaults to pure in-memory "" unless configured; no cyclic back-reference).
var codex_store: CodexStore
## Pure domain Codex rules over GameData + codex_store (no cyclic back-reference).
var codex: Codex
var _playthrough_mode: String = KarmicRules.MODE_ONE_LIFE
## Playthrough mode ("one_life" | "continue"), fixed at new_game and immutable thereafter (AC-CK-01).
var playthrough_mode: String:
	get:
		return str(get_meta("playthrough_mode")) if has_meta("playthrough_mode") else _playthrough_mode
	set(v):
		_playthrough_mode = v
		if has_meta("playthrough_mode"):
			remove_meta("playthrough_mode")
## Stable identifier for this playthrough (used for AC-CK-21 death_reloaded detection).
var playthrough_id: String = ""
## Playthrough lifecycle status ("active" | "succession" | "ended").
var playthrough_status: String = KarmicRules.STATUS_ACTIVE
## Unspent karma accumulated across deaths in this Continue playthrough (always 0 at start, AC-CK-10).
var karma: int = 0
## Count of Codex entries raised to "known" for the first time during the current life (Formula A).
var k_new_this_life: int = 0
## Realm index at which the current life began (0 for new/reborn, heir's realm for heir lives).
var start_realm_this_life: int = 0
## True when the current life began via heir succession (Rule 6: realm karma only if advancing past start_realm).
var is_heir_life: bool = false
var _death_reloaded: bool = false
## True when loading a One Life pre-death save after a prior death of the same playthrough_id (Rule 11, AC-CK-21).
var death_reloaded: bool:
	get:
		return bool(get_meta("death_reloaded")) if has_meta("death_reloaded") else _death_reloaded
	set(v):
		_death_reloaded = v
		if has_meta("death_reloaded"):
			remove_meta("death_reloaded")
## Living partners from the dead life carried into a reborn life for past-life recognition events (AC-CK-22).
var past_ties: Array = []
## Number of past-life recognition events fired in this reborn life (capped at recognition_max = 2, AC-CK-22).
var recognition_used: int = 0
## Pre-death snapshot fields for Continue-mode succession (persisted if saved during succession).
var _last_death_player_id: String = ""
var _last_death_killer: String = ""
var _last_death_disciples: Array = []
var _last_death_sect_id: String = ""
var _last_death_region_id: String = ""
var _last_death_surname: String = ""
var _last_death_karma_earned: int = 0
## Death-time Natal Spirit Beast ID preserved across Continue-mode "succession" save/reload (AC-SB-22).
var _last_death_natal_beast_id: String = ""
## True while dead player's post-refund material estate is held intact across Continue-mode "succession" (Rule 4a).
var _last_death_estate_held: bool = false
## Pre-TieTick standard estate heir snapshot (for Rebirth / end_playthrough Rule 9 / Formula F fallback).
var _last_death_default_heir: String = ""

# --- Achievements (#32, additive under SAVE_VERSION = 3) --------------------------
## Profile-level Achievement store (defaults to pure in-memory "" unless configured; no cyclic back-reference).
var achievement_store: AchievementStore
## Pure domain Achievements evaluator over GameData + achievement_store (no cyclic back-reference).
var achievements: Achievements
## Total generations played in this playthrough (1 at new_game; +1 per Continue succeed_heir/succeed_rebirth).
var continue_generation: int = 1
## Fated (Thiên Định) generations played in this playthrough (1 on Fated new_game, 0 on Tự Định; +1 on Fated succession).
var fated_continue_generation: int = 0
## Flat pre-succession NPC heir baseline snapshot captured inside succeed_heir() (cleared on new_game/succeed_rebirth).
var heir_baselines: Dictionary = {}
## Transient CLI --set override latch (never serialized): forces cheated = true before _check_achievements() on new_game/load_dict.
var force_cheated: bool = false


func _init(game_data: GameData, llm_service: LlmService, dao_do_tree: DaoDoTree = null, codex_inst: Variant = null, achievements_inst: Variant = null) -> void:
	gd = game_data
	llm = llm_service
	tree = dao_do_tree if dao_do_tree != null else DaoDoTree.load_map(gd)
	if codex_inst is Codex:
		codex = codex_inst as Codex
		codex_store = codex.store
	elif codex_inst is CodexStore:
		codex_store = codex_inst as CodexStore
		codex = Codex.new(gd, codex_store)
	else:
		codex_store = CodexStore.new("")
		codex = Codex.new(gd, codex_store)
	if achievements_inst is _Achievements:
		achievements = achievements_inst
		achievement_store = achievements.store
	elif achievements_inst is _AchievementStore:
		achievement_store = achievements_inst
		achievements = _Achievements.new(gd, achievement_store)
	else:
		achievement_store = _AchievementStore.new("")
		achievements = _Achievements.new(gd, achievement_store)


# --- Life cycle -------------------------------------------------------------------

## Generates a new world and player. [param spec]: mode ("roll" | "custom"), name, gender,
## origin, start (an element or variant id the root holds; else the strongest, Đạo Đồ rule 3), and for custom:
## thien_phu {id: value}, purities {element: purity}, variants [ids].
## Job. One at a time, off the main thread (ADR-0006).
func new_game(seed_v: int, spec: Dictionary) -> Dictionary:
	multi_end()
	_finish_ratings(false)
	_notices = []
	_events = []
	last_rating_batch = {}
	seed_value = seed_v
	rng.seed = seed_v
	if db != null:
		_evict_db_caches(db.get_instance_id())
	# World Generation & History: the authored continent and its history (WorldBuilder); the old random generator
	# only when the authored data is missing
	if gd.registry.has_file(WorldBuilder.HISTORY_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
		var builder := WorldBuilder.new(gd, tree)
		db = builder.generate(rng, str(seed_v))
		year = builder.current_year
		if not builder.errors.is_empty():
			push_error("World build: %s" % "; ".join(builder.errors))
	else:
		var gen := WorldGenerator.new(gd, tree)
		db = gen.generate(rng)
		year = gen.current_year
	# The player and the play that follows draw from their own stream keyed on the seed, so a change to how much the
	# world's build draws does not change the character a seed rolls (paired balance runs, plan world-economy B).
	rng.seed = RngUtils.stable_hash("player:%d" % seed_v)
	season = 0
	_wire()
	life_over = false
	cheated = force_cheated
	season_time_used = 0.0
	continue_generation = 1
	fated_continue_generation = 0
	heir_baselines = {}
	edge = bool(spec.get("edge", true))
	co_duyen_used = {}
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = []
	pending_perk_context = ""
	pending_way_glimpse = {}
	epitaph_text = ""
	pending_tribulation_reward = {}
	last_tribulation = {}
	tribulation_prep = {}
	var name: String = str(spec.get("name", "Vô Danh"))
	var gender: String = str(spec.get("gender", "male"))
	var origin: String = str(spec.get("origin", "tan_tu"))
	tribulation_enabled = bool(spec.get("tribulation_enabled", TribulationRules.is_enabled(gd)))
	playthrough_mode = KarmicRules.normalize_mode(str(spec.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)))
	# ADR-0011 Section 5: mint playthrough_id from wall-clock + OS entropy (0 session.rng draws);
	# preserve spec.playthrough_id override for deterministic tests.
	var custom_pt_id: String = str(spec.get("playthrough_id", ""))
	playthrough_id = custom_pt_id if custom_pt_id != "" else _mint_playthrough_id()
	playthrough_status = KarmicRules.STATUS_ACTIVE
	karma = KarmicRules.starting_karma()
	k_new_this_life = 0
	start_realm_this_life = 0
	is_heir_life = false
	death_reloaded = false
	past_ties = []
	recognition_used = 0
	_last_death_player_id = ""
	_last_death_killer = ""
	_last_death_disciples = []
	_last_death_sect_id = ""
	_last_death_region_id = ""
	_last_death_surname = ""
	_last_death_karma_earned = 0
	_last_death_natal_beast_id = ""
	_last_death_estate_held = false
	_last_death_default_heir = ""
	_start_home = str(spec.get("home", ""))
	if spec.has("character"):
		# A character already created and approved in a frontend (e.g. the rerollable
		# preview in the terminal's character creation).
		player = Character.from_dict(spec.character)
		player.id = ""
	elif str(spec.get("mode", "roll")) == "custom":
		player = CharacterFactory.custom_player(gd, rng, name, gender, origin, spec.get("thien_phu", {}), spec.get("purities", {}), spec.get("variants", []))
	else:
		player = CharacterFactory.roll_player(gd, rng, name, gender, origin)
	player.has_edge = edge
	if ticker != null:
		ticker.player = player
	if edge:
		var req_perk: String = str(spec.get("perk", ""))
		var defer_pick: bool = bool(spec.get("defer_perk_pick", false))
		if defer_pick and ProgressionEdges.perk(gd, req_perk).is_empty():
			var offer_bm: String = str(spec.get("birth_mode", ""))
			if offer_bm == "":
				offer_bm = player.birth_mode
			var offered: Array = ProgressionEdges.roll_perk_choices(gd, rng, offer_bm)
			if not offered.is_empty():
				pending_perk_offer = offered.duplicate(true)
				pending_perk_context = "birth"
		else:
			_grant_edge(req_perk)
	_choose_start(str(spec.get("start", "")))
	player.id = db.add("people", player.to_dict())
	_place_player()
	_teach_starter_diagram()
	if market != null:
		_ensure_market_and_pavilion(player.location_id)
	knowledge = MapKnowledge.start(gd, db, player) if db.has_record("world", "w_meta") else null
	if edge:
		for si in ProgressionEdges.config(gd).player.starting_items:
			if si.has("talisman"):
				var tal: Dictionary = items.talisman(str(si.talisman), int(si.qty))
				tal["owner_id"] = player.id
				db.add("items", tal)
	_reset_utility_talisman_toggles()
	fated_continue_generation = 1 if player.birth_mode == "thien_dinh" else 0
	sync_player()
	_bump_state_revision()
	_codex_note_player_variants()
	var rated: Dictionary = {}
	if ratings_on():   # Power Rankings rule 16, while the game loads
		rated = ratings.worldgen(seed_value, player, sheet(), player.location_id)
		_start_ratings()
	var lines: Array = ["A new world: %d regions, %d places, %d sects, %d people, %d recorded events (%s năm %d)." % [
		db.count("regions"), db.count("places"), db.count("sects"), db.count("people"), db.count("events"), gd.world_gen().calendar_name, year]]
	lines.append("%s is born: %s" % [player.name, player.linh_can.describe(gd)])
	lines.append(_start_line())
	if not rated.is_empty():
		var pre_cast: int = int(rated.get("precomputed_cast", 0))
		if pre_cast > 0:
			lines.append("Power Rankings: the player's panel (%d fights), %d precomputed cast ratings, and %d coarse panels (%d fights) rated at load." % [
				int(rated.player_fights), pre_cast, int(rated.coarse_panels), int(rated.fights)])
		else:
			lines.append("Power Rankings: the player's panel (%d fights) and %d coarse panels (%d fights) rated at load." % [
				int(rated.player_fights), int(rated.coarse_panels), int(rated.fights)])
	var newly_earned: Array = _check_achievements()
	return {"ok": true, "lines": lines, "newly_earned_achievements": newly_earned}


## Gives the thiên mệnh perk: the one chosen in the frontend, else a random one of the offer.
func _grant_edge(perk_id: String) -> void:
	var pid: String = perk_id
	if ProgressionEdges.perk(gd, pid).is_empty():
		pid = str(ProgressionEdges.roll_perk_choices(gd, rng)[0])
	ProgressionEdges.apply_birth(player, gd, pid)


## Event context with the session facts the rules need (edge, cơ duyên left this realm, past-life recognition).
## Internal: a frontend never calls it (ADR-0006 decision 2).
func event_context() -> Dictionary:
	var per: int = ProgressionEdges.co_duyen_limit(gd, player.realm_index)
	var left: int = maxi(0, per - int(co_duyen_used.get(player.realm_index, 0))) if edge else 0
	var rec_max: int = KarmicRules.recognition_max(gd)
	var rec_left: int = maxi(0, rec_max - recognition_used)
	var ctx: Dictionary = EventContext.build(player, gd, db, sheet(), year, season, llm.language, {
		"edge": edge,
		"co_duyen_left": left,
		"past_ties": past_ties,
		"recognition_left": rec_left,
	})
	ctx["ways_unlocked"] = player.ways_unlocked.duplicate()
	ctx["way_nodes_open"] = player.way_nodes_open.duplicate(true)
	ctx["way_glimpses_used"] = player.way_glimpses_used.duplicate()
	ctx["avatar_way_id"] = player.avatar_way_id
	ctx["linh_can"] = player.linh_can.to_dict() if player.linh_can != null else {}
	ctx["dao_glimpse_slot_key"] = DaoWay.glimpse_slot_key(player, gd)
	ctx["has_avatar_fifth_dao"] = DaoWay.has_avatar_fifth_dao(player, gd)
	return ctx


## Rebuilds services around the current database (after new_game or load).
func _wire() -> void:
	items = ItemFactory.new(gd)
	builds = BuildGenerator.new(gd, tree, db)
	field = HerbField.new(gd, db, items)
	alchemy = Alchemy.new(gd, db, items)
	refinery = Refinery.new(gd, db, items)
	talismans = Talismans.new(gd, db, items)
	beasts = BeastKeeper.new(gd, db)
	colonies = _InsectColonyKeeper.new(gd, db)
	formations = Formations.new(gd, db)
	market = Market.new(gd, db, items)
	ticker = WorldTicker.new(gd, db, builds)
	ticker.player = player
	sect_members = SectMembers.new(gd, db)
	ratings = RatingService.new(gd, db)
	ratings.sheet_fn = builds.sheet_of
	ticker.ratings = ratings
	templates = EventTemplateSource.new(gd, db, builds)
	validator = EventValidator.new(gd, db, builds)
	resolver = EventResolver.new(gd, db, builds, items)
	resolver.ratings = ratings
	resolver.rating_clock = _rating_clock   # a method, not a lambda: a lambda capturing self would cycle and leak
	resolver.kill_npc_fn = _kill_npc_from_event
	event_engine = _EventEngine.new(gd, db, builds, templates, validator, resolver)
	event_engine.ratings = ratings
	ticker.event_engine = event_engine
	quest_board = _QuestBoard.new(gd, db, builds)
	quests = _QuestService.new(gd, db, builds, items, event_engine, quest_board)
	narrator = Narrator.new(gd, db, llm, templates, validator)
	interactions = InteractionService.new(gd, db, builds, items, market, sect_members, resolver, templates, validator, ratings, quests)


func _place_player() -> void:
	var o: Dictionary = gd.origin(player.origin)
	var home: Dictionary = _origin_home(player.origin)
	if not home.is_empty() and bool(o.get("sect", false)):
		var seat_sect: Dictionary = db.get_record("sects", str(home.get("sect_id", "")))
		if not seat_sect.is_empty():
			player.sect_id = seat_sect.id
			player.sect_rank = str(gd.session().sect.join_rank)
			seat_sect.members.append(player.id)
			sect_members.record(str(seat_sect.id), player.id)
	elif bool(o.get("sect", false)):
		var sects: Array = db.find("sects", func(s): return s.status == "active")
		if not sects.is_empty():
			var s: Dictionary = RngUtils.pick(rng, sects)
			player.sect_id = s.id
			player.sect_rank = str(gd.session().sect.join_rank)
			s.members.append(player.id)
			sect_members.record(str(s.id), player.id)
			home = db.get_record("places", s.hq_place_id)
	if home.is_empty():
		var types: Array = gd.session().home_place_types
		var towns: Array = db.find("places", func(p): return types.has(p.type))
		home = RngUtils.pick(rng, towns) if not towns.is_empty() else RngUtils.pick(rng, db.all("places"))
	player.home_id = home.id
	player.location_id = home.id
	start_residence()
	if player.origin == "gia_toc":
		_clan_family(home)
	var cp: Dictionary = items.cong_phap(rng, maxi(0, gd.cong_phap_tier_rank(str(o.get("cong_phap_tier", "hoang")))), [_starting_element()])
	cp["owner_id"] = player.id
	db.add("items", cp)
	CongPhap.learn(player, cp)
	player.main_tech = str(cp.tech_id)
	var province: Array = db.find("places", func(p): return bool(p.get("market", false)) and p.get("region_id", "") == home.get("region_id", ""))
	if province.is_empty():
		province = db.find("places", func(p): return bool(p.get("market", false)))
	if not province.is_empty():
		market.stock_guaranteed(province[0].id)
	var plot: int = 0
	for h in o.get("starting_herbs", []):
		for k in int(h.qty):
			var herb: Dictionary = items.herb(str(h.herb), float(h.age))
			herb["owner_id"] = player.id
			herb["plot"] = plot
			plot += 1
			db.add("items", herb)
	_log("player_born", {"a": player.id, "place": home.id})
	if player.sect_id != "":
		player.ever_joined_sect = true
		_log("player_joined_sect", {"a": player.id, "s1": player.sect_id})


## The strongest base element, ties in cycle order (cong-phap.md Edge Cases).
## World Generation rule 12 and Travel & Map rule 14: on the continent, the origin's start place comes from the
## approved home lists (world_continent.json origin_homes: a sect seat, a cultivator market or a clan town), the
## spec's "home" (a continent place id or name) when it is one of them, else a pick by the game's stream. {} in a
## world without continent places (an old generated world).
func _origin_home(origin_id: String) -> Dictionary:
	var homes: Array = gd.file(ContinentData.DATA_FILE).get("origin_homes", {}).get(origin_id, [])
	var places: Array = []
	for cid in homes:
		var found: Array = db.find("places", func(p): return int(p.get("continent_id", -1)) == int(cid))
		if not found.is_empty():
			places.append(found[0])
	if places.is_empty():
		return {}
	var want: String = str(_start_home)
	for p in places:
		if want != "" and (str(p.continent_id) == want or str(p.name) == want):
			return p
	return RngUtils.pick(rng, places)


func _starting_element() -> String:
	return player.linh_can.strongest_in_cycle(gd)


## Writes the live player object back to its people record.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func sync_player() -> void:
	if player == null or db == null:
		return
	var rec: Dictionary = player.to_dict()
	var old: Dictionary = db.get_record("people", player.id)
	rec["created_by"] = "player"
	if builds != null:
		rec["power"] = builds.power_of(player)
	if old.has("death_year"):
		rec["death_year"] = old.death_year
	if old.has("cast_key"):
		rec["cast_key"] = old.cast_key
	db.put("people", rec)


## Bumps [member state_revision] and clears ephemeral [member _read_cache] (ADR-0006).
func _bump_state_revision() -> void:
	state_revision += 1
	_read_cache.clear()


## Stores [param value] in ephemeral non-serialized [member _read_cache] under [param key],
## enforcing [constant READ_CACHE_MAX_ENTRIES] (`128`) by evicting oldest keys when full (ADR-0006, AC-GL-30).
func cache_put(key: String, value: Variant) -> void:
	while not _read_cache.has(key) and _read_cache.size() >= READ_CACHE_MAX_ENTRIES:
		var oldest: Variant = _read_cache.keys()[0]
		_read_cache.erase(oldest)
	_read_cache[key] = value


## Validates the unified 4-key ADR-0007 `"frontend"` save block (`outliner_pins`, `focus_baselines`,
## `once_per_bottleneck`, `once_per_lifespan`) independently per field with safe typed fallbacks so
## missing or corrupted keys never crash load (ADR-0007, AC-GL-23). Pure static helper; never stored
## on `GameSession` or serialized by `to_dict()`.
## Read-only.
static func validate_frontend_block(block: Variant) -> Dictionary:
	var out: Dictionary = {
		"outliner_pins": [],
		"focus_baselines": {},
		"once_per_bottleneck": false,
		"once_per_lifespan": false,
	}
	if not (block is Dictionary):
		return out
	var d: Dictionary = block as Dictionary
	var raw_pins: Variant = d.get("outliner_pins", null)
	if raw_pins is Array:
		var clean_pins: Array = []
		for item in raw_pins as Array:
			if item is String or item is Dictionary:
				clean_pins.append(item.duplicate(true) if item is Dictionary else str(item))
		out["outliner_pins"] = clean_pins
	var raw_fb: Variant = d.get("focus_baselines", null)
	if raw_fb is Dictionary:
		var clean_fb: Dictionary = {}
		var valid_bands := {"none": true, "low": true, "medium": true, "high": true, "can_kill": true}
		for fk in (raw_fb as Dictionary).keys():
			var ks: String = str(fk)
			var fv: Variant = (raw_fb as Dictionary)[fk]
			if fv is String and valid_bands.has(str(fv)):
				clean_fb[ks] = str(fv)
			elif fv is Dictionary:
				var fd: Dictionary = (fv as Dictionary).duplicate(true)
				if fd.has("risk_band") and valid_bands.has(str(fd["risk_band"])):
					clean_fb[ks] = fd
		out["focus_baselines"] = clean_fb
	var raw_bn: Variant = d.get("once_per_bottleneck", null)
	if raw_bn is bool:
		out["once_per_bottleneck"] = bool(raw_bn)
	var raw_ls: Variant = d.get("once_per_lifespan", null)
	if raw_ls is bool:
		out["once_per_lifespan"] = bool(raw_ls)
	return out


## Clears life-scoped ADR-0007 `"frontend"` stop state (`focus_baselines`, `once_per_bottleneck`,
## `once_per_lifespan`) on Continue-mode succession while preserving `outliner_pins` (hud.md:580, AC-GL-23).
## Read-only.
static func clear_frontend_life_block(block: Variant) -> Dictionary:
	var clean: Dictionary = validate_frontend_block(block)
	clean["focus_baselines"] = {}
	clean["once_per_bottleneck"] = false
	clean["once_per_lifespan"] = false
	return clean


## Fresh stat sheet for the player.
## Read-only. Never changes the world (ADR-0006 decision 1).
func sheet() -> StatSheet:
	return StatSheet.build(player, gd, db, tree)


## "Năm 312, Thu" style clock label.
## Read-only. Never changes the world (ADR-0006 decision 1).
func clock_label() -> String:
	var names: Array = gd.world_gen().season_names
	var s_label: String = str(names[season]) if (season >= 0 and season < names.size()) else str(season)
	return "%s năm %d, %s" % [gd.world_gen().calendar_name, year, s_label]


## Absolute season counter (used for once-per-season limits).
## Read-only. Never changes the world (ADR-0006 decision 1).
func season_index() -> int:
	return year * maxi(1, int(gd.cultivation_rules().seasons_per_year)) + season


## True while an event waits for a choice.
## Read-only. Never changes the world (ADR-0006 decision 1).
func has_pending_event() -> bool:
	return not pending_event.is_empty()


## True while a post-duel cultivator Mercy decision waits for spare/kill (Event Engine Rule 17, AC-EV-30).
## Read-only. Never changes the world (ADR-0006 decision 1).
func has_pending_mercy() -> bool:
	return not pending_mercy.is_empty()


## True while a Way Glimpse (Ngộ Đạo) offer waits for selection or decline (ADR-0016 Decision 3).
## Read-only. Never changes the world (ADR-0006 decision 1).
func has_pending_way_glimpse() -> bool:
	return not pending_way_glimpse.is_empty()


## Returns the highest-priority blocking decision waiting for the player (`life_over`, `perk_pick`,
## `way_glimpse`, `event`, `mercy`, or `none`). Used by Look-only lock guards and TurnController.
## Read-only. Never changes the world (ADR-0006 decision 1).
func pending_blocker() -> Dictionary:
	if life_over or playthrough_status == KarmicRules.STATUS_ENDED or (player != null and not player.alive):
		return {
			"kind": "life_over",
			"title": "",
			"reason": "This life has ended.",
		}
	if not pending_perk_offer.is_empty():
		return {
			"kind": "perk_pick",
			"title": pending_perk_context,
			"reason": "A destiny perk offer is waiting for your choice.",
		}
	if has_pending_way_glimpse():
		return {
			"kind": "way_glimpse",
			"title": str(pending_way_glimpse.get("source_event", "")),
			"reason": "A Way Glimpse (Ngộ Đạo) offer is waiting for your choice.",
		}
	if has_pending_event():
		return {
			"kind": "event",
			"title": str(pending_event.get("title", "")),
			"reason": "An event is waiting for your answer.",
		}
	if has_pending_mercy():
		return {
			"kind": "mercy",
			"title": str(pending_mercy.get("title", "")),
			"reason": "A mercy decision is waiting for your answer.",
		}
	return {"kind": "none", "title": "", "reason": ""}


# --- Time ---------------------------------------------------------------------------

func _guard(needs_time: bool) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "lines": ["No game in progress. Use 'new'."]}
	if life_over or playthrough_status == KarmicRules.STATUS_ENDED or not player.alive:
		return {"ok": false, "lines": ["This life has ended. Use 'new' to begin another."]}
	if not pending_perk_offer.is_empty():
		return {
			"ok": false,
			"reason": "perk_pick_waiting",
			"lines": ["Choose your Destiny Perk (Thiên mệnh) first."],
		}
	if has_pending_way_glimpse():
		return {
			"ok": false,
			"reason": "way_glimpse_waiting",
			"lines": ["Choose or decline your Way Glimpse (Ngộ Đạo) offer first."],
		}
	if needs_time and has_pending_event():
		return {"ok": false, "reason": "event_waiting", "lines": ["An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'." % str(pending_event.get("title", "event"))]}
	if needs_time and has_pending_mercy():
		return {"ok": false, "reason": "event_waiting", "lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))]}
	return {"ok": true, "lines": []}


func _guard_reason(g: Dictionary) -> String:
	var r: String = str(g.get("reason", ""))
	if r != "":
		return r
	return "no_game" if (db == null or player == null) else "life_ended"


## Commits a deferred birth or succession Destiny Perk (Thiên mệnh) from [member pending_perk_offer]
## (design/gdd/progression-edges.md Rule 4, PE-B01, PE-B02, AC-PE-06, AC-PE-07).
## Validates active life and offer directly (bypassing `_guard`), applies the perk once, clears the
## pending offer, refreshes ratings, records variants/log/achievements, and unlocks actions.
## Action. Returns {ok, perk_id, newly_earned_achievements, lines}; a frontend calls it through run() (ADR-0006).
func commit_perk(perk_id: String) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No game in progress. Use 'new'."]}
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return {"ok": false, "reason": "life_ended", "lines": ["This life has ended. Use 'new' to begin another."]}
	if pending_perk_offer.is_empty():
		return {"ok": false, "reason": "no_pending_perk", "lines": ["No Destiny Perk offer is waiting."]}
	if perk_id == "" or not pending_perk_offer.has(perk_id):
		return {"ok": false, "reason": "invalid_perk", "lines": ["'%s' is not among the offered Destiny Perks." % perk_id]}
	var perk_def: Dictionary = ProgressionEdges.perk(gd, perk_id)
	if perk_def.is_empty():
		return {"ok": false, "reason": "invalid_perk", "lines": ["Unknown Destiny Perk '%s'." % perk_id]}
	var ctx: String = pending_perk_context
	ProgressionEdges.apply_birth(player, gd, perk_id)
	pending_perk_offer = []
	pending_perk_context = ""
	_sync_and_rate()
	if ratings_on():
		if _rating_batch != null:
			_rating_batch.cancel()
			_rating_batch.finish()
			_rating_batch = null
		_start_ratings()
	_codex_note_player_variants()
	_log("player_perk_committed", {"a": player.id, "perk": perk_id, "context": ctx})
	_bump_state_revision()
	var newly_earned: Array = _check_achievements()
	var perk_name: String = str(perk_def.get("name", perk_id))
	var lines: Array = ["Destiny Perk (Thiên mệnh) chosen: %s." % perk_name]
	return {
		"ok": true,
		"perk_id": perk_id,
		"newly_earned_achievements": newly_earned,
		"lines": lines,
	}


## Look-only lock guard for all mutating 0-season actions (Tier-1/Tier-2 market trades,
## Phù Bảo collector sales, and mutating NPC Trade/Barter commits; hud.md:36-43, market.md Rule 3).
## Blocks whenever a pending event or mercy decision waits, returning `{ok: false, reason: "event_waiting"}`
## in 0 seasons with 0 mutation.
func _guard_mutating() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if has_pending_event():
		return {
			"ok": false,
			"reason": "event_waiting",
			"lines": ["An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'." % str(pending_event.get("title", "event"))],
		}
	if has_pending_mercy():
		return {
			"ok": false,
			"reason": "event_waiting",
			"lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))],
		}
	return {"ok": true, "lines": []}


## Session extras passed to [EventEngine] pulses, hooks, and queue drains (no cyclic ref to self).
func _event_extras(extra: Dictionary = {}) -> Dictionary:
	var per: int = ProgressionEdges.co_duyen_limit(gd, player.realm_index) if player != null else 0
	var left: int = maxi(0, per - int(co_duyen_used.get(player.realm_index, 0))) if (edge and player != null) else 0
	var rec_max: int = KarmicRules.recognition_max(gd)
	var rec_left: int = maxi(0, rec_max - recognition_used)
	var out := {
		"year": year,
		"season": season,
		"language": llm.language if llm != null else "vi",
		"edge": edge,
		"co_duyen_left": left,
		"past_ties": past_ties,
		"recognition_left": rec_left,
	}
	for k in extra.keys():
		out[k] = extra[k]
	return out


## Activates a normalized event returned by [EventEngine] as [member pending_event] and returns its banner lines.
func _activate_engine_event(ev: Dictionary, extra_meta: Dictionary = {}) -> Array:
	if ev.is_empty():
		return []
	pending_event = ev
	_event_talisman_toggles = {}
	pending_meta = {"source": str(ev.get("source", "")), "warnings": Array(ev.get("_warnings", [])), "llm_error": ""}
	for k in extra_meta.keys():
		pending_meta[k] = extra_meta[k]
	if _is_past_life_event(pending_event):
		recognition_used += 1
	return ["", "*** EVENT: %s ***  (type 'event' to read, 'choose <n>' to act)" % str(pending_event.get("title", ""))]


## Raises an [EventEngine] hook; if an event fires and none is waiting, activates it and returns banner lines.
func _raise_event_hook(hook_id: String, payload: Dictionary = {}) -> Array:
	if event_engine == null or player == null or life_over:
		return []
	var res: Dictionary = event_engine.raise_hook(hook_id, player, sheet(), rng, _event_extras(payload))
	if not bool(res.get("ok", false)):
		return []
	var ev: Dictionary = Dictionary(res.get("event", {}))
	if ev.is_empty() or has_pending_event() or has_pending_mercy():
		return []
	return _activate_engine_event(ev, {"hook": hook_id})


## Detects cycled secret realm transitions after [method WorldTicker.tick], emitting [code]on_secret_realm[/code]
## and enforcing AC-EV-45 (closing event when player is inside a closing secret realm, else fallback move to gate).
## Opened/announced phases are gated on player relevance (known place or same region) and enqueued via
## [code]queue_only[/code] so [method _maybe_event] drains them on interactive actions rather than blocking mid-season.
func _check_secret_realm_transitions(realm_was_open: Dictionary) -> void:
	if db == null or player == null or life_over:
		return
	var meta_seed: String = str(db.get_record("world", "w_meta").get("seed", ""))
	var abs_s: int = MapChange.abs_season(year, season)
	var player_place: Dictionary = db.get_record("places", player.location_id)
	var player_region: String = str(player_place.get("region_id", ""))
	for p in db.all("places"):
		if not p.has("cycle"):
			continue
		var pid: String = str(p.id)
		var was_open: bool = bool(realm_was_open.get(pid, false))
		var now_open: bool = bool(p.get("open", false))
		var st: Dictionary = MapChange.realm_state(p, abs_s, meta_seed)
		if not was_open and now_open:
			if _secret_realm_relevant_to_player(p, pid, player_region):
				_raise_event_hook("on_secret_realm", {
					"secret_realm_phase": "opened",
					"secret_realm_id": pid,
					"secret_realm_name": str(p.get("name", pid)),
					"secret_realm_slot": str(p.get("slot", "")),
					"queue_only": true,
				})
		elif was_open and not now_open:
			if player.location_id == pid:
				var cbanner: Array = _raise_event_hook("on_secret_realm", {
					"secret_realm_phase": "closing",
					"secret_realm_id": pid,
					"secret_realm_name": str(p.get("name", pid)),
					"secret_realm_slot": str(p.get("slot", "")),
					"chance_override": 1.0,
				})
				if not cbanner.is_empty():
					for l in cbanner:
						_notices.append(str(l))
				else:
					var gate_id: String = _secret_realm_gate(p)
					if gate_id != "" and gate_id != pid:
						player.location_id = gate_id
						for b in beasts.owned(player):
							b["location_id"] = gate_id
						var gname: String = str(db.get_record("places", gate_id).get("name", gate_id))
						_notices.append("  %s closes behind you; you are cast out to %s." % [str(p.get("name", pid)), gname])
		elif not now_open and int(st.get("next_open_in", 99)) == int(Dictionary(p.get("cycle", {})).get("rumour_lead", 4)):
			if _secret_realm_relevant_to_player(p, pid, player_region):
				_raise_event_hook("on_secret_realm", {
					"secret_realm_phase": "announced",
					"secret_realm_id": pid,
					"secret_realm_name": str(p.get("name", pid)),
					"secret_realm_slot": str(p.get("slot", "")),
					"queue_only": true,
				})


## True when a cycled secret realm's opening/announcement is relevant to the player
## (either already known on their map or located in their current region).
func _secret_realm_relevant_to_player(place_rec: Dictionary, pid: String, player_region: String) -> bool:
	if knowledge != null and knowledge.knows_place(pid):
		return true
	var p_region: String = str(place_rec.get("region_id", ""))
	return player_region != "" and p_region == player_region


## Fallback gate place when a player is expelled from a closing secret realm (AC-EV-45).
func _secret_realm_gate(realm_place: Dictionary) -> String:
	var pid: String = str(realm_place.get("id", ""))
	for link in Array(realm_place.get("links", [])):
		var lid: String = str(link.get("to", "")) if link is Dictionary else str(link)
		if lid != "" and lid != pid and db.has_record("places", lid):
			return lid
	var reg: String = str(realm_place.get("region_id", ""))
	for p in db.all("places"):
		if str(p.id) != pid and not p.has("cycle") and not bool(p.get("hidden", false)) and str(p.get("region_id", "")) == reg:
			return str(p.id)
	if player != null and player.home_id != "" and player.home_id != pid and db.has_record("places", player.home_id):
		return player.home_id
	for p in db.all("places"):
		if str(p.id) != pid and not p.has("cycle"):
			return str(p.id)
	return ""


## Provinces rule 9 (provinces-runtime Stage 8): the player funds the next level (or the repair) of building
## [param kind] in province [param province_id] for their sect. It is the sect's own candidate (price at its track's
## free level, slot, one order of a kind at a time); the player pays it, the order is marked funded_by the player, and
## it earns contribution and standing as a mission of that cash would.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func fund_building(province_id: String, kind: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if player.sect_id == "" or not db.has_record("sects", player.sect_id):
		return {"ok": false, "lines": ["Province buildings are funded through a sect, and you belong to none."]}
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	var cands: Array = SectWorks.candidates(gd, db, sect).filter(func(c): return str(c.province) == province_id and str(c.kind) == kind)
	var kname: String = str(ProvinceBuildings.kind(gd, kind).get("name", kind))
	if cands.is_empty():
		return {"ok": false, "lines": ["%s cannot order a %s there now: not a province it pays for, no free slot, nothing it would gain, or one already building." % [str(sect.name), kname]]}
	var c: Dictionary = cands[0]
	var cost: int = int(ceil(float(c.cost)))
	if player.linh_thach < cost:
		return {"ok": false, "lines": ["Level %d of the %s costs %d linh thạch; you have %d." % [int(c.level), kname, cost, player.linh_thach]]}
	MoneyLedger.player_pay(db, player, "", cost, "province_building")
	var v: Dictionary = SectWorks.place_order(gd, db, c, player.id)
	var rw: Dictionary = sect_members.mission_reward(player, cost)
	_log("player_fund_building", {"a": player.id})
	return {"ok": true, "lines": ["You fund %s %d of the %s in %s (%d linh thạch, %d season(s) to build): +%d contribution with %s." % [
		"the repair of level" if bool(c.get("repair", false)) else "level", int(c.level), kname, str(v.get("name", v.id)), cost,
		ProvinceBuildings.build_seasons(gd, kind, int(c.level)), int(rw.contribution), str(sect.name)]]}


## Great Projects (#49, Rule 7, Formula F3): pledges [param amount] spirit stones into the active `"funding"`
## Shared Construction Pool at [param place_id]. 0-season civic action; blocked during Look-only lock (`pending_blocker`).
## Action. Returns {ok, place_id, amount, pool_lt, target_cost, rem_lt, cp_gain, st_gain, is_patron, newly_patron, started_building, seasons_left, lines}; a frontend calls it through run() (ADR-0006).
func pledge_great_project(place_id: String, amount: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = GreatProjects.pledge_player(gd, db, player, place_id, amount, season_index(), year, season)
	if not bool(res.get("ok", false)):
		return res
	sync_player()
	_bump_state_revision()
	_log("player_pledge_great_project", {"a": player.id, "place": place_id})
	return res


## Great Projects (#49, Rule 7, UX B1 canonical 3-arg signature): opens a `"stage"`, `"refinement"`, or `"repair"`
## funding order at [param place_id]; [param kind] is required only when founding Stage 1 on an unbuilt site.
## Action. Returns {ok, place_id, work_mode, kind, target_cost, free_level, lines}; a frontend calls it through run() (ADR-0006).
func start_great_project_work(place_id: String, work_mode: String, kind: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = GreatProjects.start_work_order(gd, db, player, place_id, work_mode, kind, year, season, sheet())
	if not bool(res.get("ok", false)):
		return res
	sync_player()
	_bump_state_revision()
	_log("player_start_great_project_work", {"a": player.id, "place": place_id})
	return res


## Great Projects (#49, Rule 12, Phase 2 Own Ground): commissions Stage 1 of [param project_kind] on the player's
## home Cave Abode (Grade >= 4 & active stacked density >= 1.5) or founded minor sect seat. Enforces `Away` lock.
## Action. Returns {ok, place_id, kind, holder_id, target_cost, free_level, lines}; a frontend calls it through run() (ADR-0006).
func commission_own_great_project(project_kind: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = GreatProjects.commission_own_ground(gd, db, player, project_kind, year, season, sheet())
	if not bool(res.get("ok", false)):
		return res
	sync_player()
	_bump_state_revision()
	_log("player_commission_own_great_project", {"a": player.id, "place": player.home_id})
	return res


## Great Projects (#49, Rule 9, Formula F5): toggles an opt-in continuous active-perk access pass at [param place_id]
## (charging conserved `great_project_fee` transfer for non-free outsiders; auto-pauses with zero debt on departure/shortfall/refusal/unpaid).
## Action. Returns {ok, place_id, enabled, fee, access_tier, reason, lines}; a frontend calls it through run() (ADR-0006).
func toggle_great_project_access(place_id: String, enabled: bool) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = GreatProjects.toggle_player_access(gd, db, player, place_id, enabled, season_index())
	if not bool(res.get("ok", false)):
		return res
	sync_player()
	_bump_state_revision()
	return res


## Passes one season. [param mode]: "cultivate", "closed_door", "travel", or "" (time passes only).
## [param travel_share]: exact fraction of this season spent travelling (0..1) for Cap #8 interval-overlap proration;
## when negative (default), falls back to [code]focus_yield_share[/code] for full-season travel.
## [param cd_warmup]: when true during `"closed_door"` (Season 1 warm-up per time-and-turn.md Rule 7 / OQ-TT-2),
## applies `1.0x` cultivation rate and `1.0x` aging instead of `closed_door_efficiency` / Cap #7.
## Returns {tu_vi, stages, points, news: [event ids], died}.
func _pass_season(mode: String, travel_share: float = -1.0, cd_warmup: bool = false) -> Dictionary:
	var sh: StatSheet = sheet()
	var out := {"tu_vi": 0.0, "stages": 0, "points": 0, "news": [], "died": false}
	var yield_share: float = InteractionRules.focus_yield_share(season_time_used)
	var cultivating: bool = mode == "cultivate" or mode == "closed_door"
	var use_cd_bonus: bool = (mode == "closed_door") and (not cd_warmup)
	var tech_adv: Array = CongPhap.season_tick(player, gd, sh.effective("ngo_tinh", player), cultivating, db)
	out["techniques"] = tech_adv
	if not tech_adv.is_empty():
		sh = sheet()
	if knowledge != null:   # Formula M rent before Step 2 cultivation: unpaid leases downgrade before density is read
		var rent_lines: Array = _bill_residence()
		if not rent_lines.is_empty():
			_notices.append_array(rent_lines)
			sh = sheet()
	if cultivating:
		var density: float = float(db.get_record("places", player.location_id).get("density", 1.0))
		var gain: float = maxf(0.0, CultivationRules.rate_per_season(player, gd, db, sh, density, use_cd_bonus, db.get_record("places", player.location_id).get("qi", {})).total) * yield_share
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, gain)
		out.tu_vi = gain
		out.stages = res.stages
		out.points = res.tree_points
		if DaoDoTree.has_effect(player, gd, DaoDoTree.EFFECT_SUN_NEVER_SETS, sh, tree) \
				and player.sun_dao_tam_realm_gained < DaoDoTree.SUN_DAO_TAM_PER_REALM_CAP:
			var max_base_dt: int = int(gd.attributes().get("roll", {}).get("max", 100))
			var cur_dt: int = player.base_stat("dao_tam")
			if cur_dt < max_base_dt:
				player.thien_phu["dao_tam"] = mini(max_base_dt, cur_dt + 1)
				player.sun_dao_tam_realm_gained += 1
				out["sun_dao_tam_gained"] = 1
				sh = sheet()
		if res.stages > 0:
			sh = sheet()
	elif mode == "travel" and player.has_capability(8):
		var density_t: float = float(db.get_record("places", player.location_id).get("density", 1.0))
		var share_t: float = clampf(travel_share, 0.0, 1.0) if travel_share >= 0.0 else yield_share
		var rate_t: float = maxf(0.0, CultivationRules.rate_per_season(player, gd, db, sh, density_t, false, db.get_record("places", player.location_id).get("qi", {})).total)
		var mult_t: float = clampf(float(gd.capability(8).params.rate_mult), 0.0, 1.0)
		var r8: Dictionary = CultivationRules.add_tu_vi(player, gd, mult_t * share_t * rate_t)
		out.tu_vi = r8.gained
		out.stages = r8.stages
		out.points = r8.tree_points
		if r8.stages > 0:
			sh = sheet()
	field.grow(player, sh, 1)
	if knowledge != null:   # Formula J upkeep once a season (routed to _notices so Step 13 out.news never overwrites them)
		var home_p: Dictionary = db.get_record("places", player.home_id)
		if not home_p.get("qi", {}).is_empty():   # Cave Abode rules 6, 8, 9: the grade upkeep is paid before the works'
			_notices.append_array(CaveAbode.season(gd, db, player, home_p.qi))
		_notices.append_array(CaveAbode.fade_left(gd, db, player.id))   # rule 10: arrays left behind fade
		_notices.append_array(MapWorks.upkeep(gd, db, player))
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			_notices.append_array(GreatProjects.bill_player_own_ground_upkeep(gd, db, player))
		_sect_residence()
	var d: Dictionary = gd.attributes().derived
	player.dan_doc = maxf(player.dan_doc - maxf(0.0, CharacterRules.dan_doc_decay(player, gd, sh).total), 0.0)
	player.tam_ma = maxf(player.tam_ma - maxf(0.0, float(d.tam_ma_natural_decay)), 0.0)
	player.vitality = clampf(player.vitality + maxf(0.0, float(d.injury_recovery_frac_per_season)), 0.0, 1.0)
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var aging: float = clampf(float(gd.capability(7).params.age_mult), 1e-6, 1.0) if use_cd_bonus and player.has_capability(7) else 1.0
	player.age += aging / float(spy)
	# Snapshot cycled secret realms before WorldTicker advances MapChange.season() (AC-EV-45).
	var realm_was_open: Dictionary = {}
	for p in db.all("places"):
		if p.has("cycle"):
			realm_was_open[str(p.id)] = bool(p.get("open", false))
	# S0 end-of-T auto-resolve for still-"open" Periodic Auctions via MoneyLedger.new(db, player)
	# strictly BEFORE season += 1 and WorldTicker.tick() (ADR-0014, market.md Rule 10 Ch. 2C, AC-MK-13e).
	if db != null and db.count(WorldEconomy.TABLE) > 0 and db.count(_MarketAuctions.TABLE) > 0:
		var auc_money := MoneyLedger.new(db, player)
		var auc_res: Dictionary = _MarketAuctions.auto_resolve_open_auctions(gd, db, auc_money, player, season_index(), seed_value, builds)
		for raw_ar in Array(auc_res.get("results", [])):
			if raw_ar is Dictionary:
				for raw_st in Array((raw_ar as Dictionary).get("settled_lots", [])):
					if raw_st is Dictionary and str((raw_st as Dictionary).get("winner_id", "")) == player.id:
						_record_milestone("auction_lot_won")
		for nl in Array(auc_res.get("notices", [])):
			_notices.append("  " + str(nl))
		if int(auc_res.get("resolved_count", 0)) > 0:
			sync_player()
	season += 1
	var year_rolled: bool = false
	if season >= spy:
		season = 0
		year += 1
		year_rolled = true
	# NPC Interaction & Dialogue (#30): reset seasonal focus tax / F7 counter and expire finished buffs
	season_time_used = 0.0
	player.season_time_used = 0.0
	player.heart_demon_used = 0.0
	player.cap_used.erase("10_brew")   # sanitize legacy Cap #10 split-furnace save key (time-and-turn.md Rule 11)
	var s_idx: int = season_index()
	if not player.interaction_buffs.is_empty():
		player.interaction_buffs = player.interaction_buffs.filter(func(b): return b is Dictionary and int((b as Dictionary).get("expires_season", 0)) > s_idx)
	# Talismans (#18 Rule 5d): decrement active Sealing Exhaustion once per completed season rollover
	# (outgoing cultivation already read -30% cultivation_speed_pct; Drawn applies 4/2 AFTER final tick).
	if player.sealing_exhaustion_seasons > 0:
		player.sealing_exhaustion_seasons = maxi(0, player.sealing_exhaustion_seasons - 1)
	# Step 9b (Artifact Refining #16 Rule 9, ADR-0014): out-of-combat Natal Treasure nourishment tick.
	if player.natal_item_id != "" or player.natal_attuned_this_season:
		out["natal"] = Refinery.step_natal_nourishment(gd, db, player, sheet())
	# Event Engine (#23): expire flags and clear prior-season leftovers BEFORE yearly/new-season hooks enqueue.
	_EventStore.expire_flags(db, s_idx)
	if event_engine != null:
		event_engine.end_of_season_cleanup(year, season)
	if year_rolled:
		_yearly()
	if event_engine != null:
		event_engine.on_season_start(player, sheet(), rng, year, season, _event_extras())
	_roll_ratings()   # rule 13, one season late: the previous season's batch applies; this season's waits a season
	db.mark_hook_dirty(player.id)   # NPC Relationships rule 15a: the player's realm and place change often
	var bonds_before_tick: Dictionary = _player_pinned_bond_snapshot()
	if ticker != null:
		ticker.past_ties = past_ties
	out.news = ticker.tick(rng, year, season)
	_check_new_pinned_bond_milestone(bonds_before_tick)
	_MarketAuctions.reconcile_player_refunds(db, player)
	if not life_over and gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
		_notices.append_array(GreatProjects.bill_player_access_toggles(gd, db, player, s_idx, year_rolled))
	# NPC Relationships rule 15a: the hook pass wrote the player's tie rows on the World DB record
	player.tie_rows = Array(db.get_record("people", player.id).get("tie_rows", [])).duplicate(true)
	# Step 13b (Spirit Beasts & Spirit Insects #19, ADR-0014): player companions tick strictly AFTER
	# WorldTicker.tick() (which opens MoneyLedger for the season and skips player beasts pre-L67).
	if not life_over and beasts != null:
		var comp_tick: Dictionary = beasts.player_season(player, sheet(), {"year": year, "season": season, "colonies": colonies})
		out["companions"] = comp_tick
		for nl in Array(comp_tick.get("notices", [])):
			_notices.append("  " + str(nl))
		for ms in Array(comp_tick.get("milestones", [])):
			if ms is Dictionary:
				var msd: Dictionary = ms as Dictionary
				var mtype: String = str(msd.get("type", "companion_milestone"))
				var eid: String = _log(mtype, Dictionary(msd.get("refs", {})))
				if eid != "" and str(msd.get("text", "")) != "":
					var ev_rec: Dictionary = db.get_record("events", eid)
					if not ev_rec.is_empty() and str(ev_rec.get("text", "")) == mtype:
						ev_rec["text"] = str(msd.get("text", ""))
				if eid != "":
					out.news.append(eid)
		if bool(comp_tick.get("should_stop_closed_door", false)):
			out["closed_door_stops"] = Array(comp_tick.get("closed_door_stops", []))
	_check_secret_realm_transitions(realm_was_open)
	if market != null and not life_over:
		var start_reg: String = str(db.get_record("places", player.home_id).get("region_id", ""))
		var par_news: Array = market.check_par_manuals_season(year, season, player.sect_id, start_reg)
		if not par_news.is_empty():
			out.news.append_array(par_news)
		if db.has_record("world", _MarketPavilion.LEAK_WORLD_RECORD):
			var leak_news: Array = _MarketPavilion.tick_manual_leaks(gd, db, year, season, seed_value)
			if not leak_news.is_empty():
				out.news.append_array(leak_news)
		_ensure_market_and_pavilion(player.location_id)
	# Template Quests (#31): AC-QS-57 strict 4-step season-end resolution order & local board refresh.
	if quests != null and not life_over:
		quests.on_season_end(player, sheet(), year, season, {
			"season_idx": s_idx,
			"seed": seed_value,
			"refresh_board": true,
		})
	elif quest_board != null and not life_over and quest_board.has_board(player.location_id):
		quest_board.refresh_place(player.location_id, player, sheet(), seed_value, s_idx)
	if _bulk_left > 0:
		_bulk_left -= 1
	_start_ratings()
	# Step 17 (ADR-0013 / time-and-turn.md AC-TT-22): rebuild StatSheet fresh before old-age death check.
	sh = sheet()
	if not life_over and player.age >= maxf(CultivationRules.lifespan(player, gd, sh).total, 0.0):
		_end_life("Thọ nguyên cạn kiệt ở tuổi %d" % int(player.age))
		out.died = true
	sync_player()
	_bump_state_revision()
	return out


func _yearly() -> void:
	if player.sect_id != "":
		var stipend: int = int(gd.session().sect.stipend_per_year_by_realm.get(gd.realm(player.realm_index).id, 0))
		var got: int = MoneyLedger.player_take(db, player, "sect:%s" % player.sect_id, stipend, "stipend")   # paid by the treasury (Formula H)
		if got < stipend:
			_notices.append("  Your sect's treasury could pay only %d of your %d linh thạch stipend." % [got, stipend])
	for l in formations.pay_upkeep(player):
		_notices.append("  " + l)
		_log("player_formation_decay", {"a": player.id})
	InteractionService.yearly_attitude_drift(gd, db, db.get_record("people", player.id))
	_raise_event_hook("on_year_start", {"year": year, "season": season, "queue_only": true})


func _news_lines(news: Array, limit: int = 3) -> Array:
	var lines: Array = _notices.duplicate()
	_notices.clear()
	for eid in news.slice(-limit):
		lines.append("  [tin đồn] " + str(db.get_record("events", eid).get("text", "")))
	return lines


## Builds structured line metadata ({kind, text}) for news/notice lines so dev tools
## (e.g., TerminalApp._style) style rumours by kind rather than prose substrings.
func _news_line_meta(news: Array, limit: int = 3, notices_snapshot: Array = []) -> Array:
	var meta: Array = []
	for n_line in notices_snapshot:
		meta.append({"kind": "plain", "text": str(n_line)})
	for eid in news.slice(-limit):
		meta.append({"kind": "rumor", "text": "  [tin đồn] " + str(db.get_record("events", eid).get("text", ""))})
	return meta


## Computes the legacy (event_engine == null) season pulse probability using Formula A + Q1 Channel 1
## with the non-negative co_duyen_pct floor (progression-edges.md Formula F3, AC-PE-14).
func _legacy_pulse_chance(bonus: float = 0.0) -> float:
	var cfg: Dictionary = gd.event_templates().random_event_chance
	var place: Dictionary = db.get_record("places", player.location_id)
	var chance: float = float(cfg.base) + float(cfg.per_danger) * float(place.get("danger", 1)) + bonus
	var cd_left: int = maxi(0, ProgressionEdges.co_duyen_limit(gd, player.realm_index) - int(co_duyen_used.get(player.realm_index, 0))) if edge else 0
	if edge and CultivationRules.at_bottleneck(player, gd) and cd_left > 0:
		chance += float(ProgressionEdges.config(gd).player.co_duyen_bottleneck_event_bonus) * maxf(0.0, 1.0 + float(sheet().total("co_duyen_pct")) / 100.0)
	return clampf(chance, 0.0, 1.0)


## Rolls for a random event at the current place via [EventEngine]. Returns lines describing it, or [].
## At a bình cảnh a life with the edge is likelier to meet one (cơ duyên).
func _maybe_event(bonus: float, mode: String = "cultivate") -> Array:
	if has_pending_event() or has_pending_mercy() or has_pending_way_glimpse():
		return []
	# NPC Interaction & Dialogue (#30): fire scheduled follow-up events (e.g. overdue loan collection) first.
	var fu: Dictionary = InteractionService.pop_due_followup(db, season_index())
	if not fu.is_empty():
		var fu_npc: Dictionary = db.get_record("people", str(fu.get("npc_id", "")))
		if not fu_npc.is_empty() and bool(fu_npc.get("alive", false)):
			var ctx: Dictionary = event_context()
			var raw_fu: Dictionary = templates.generate_for_npc(ctx, fu_npc, rng, str(fu.get("template_id", "")))
			if not raw_fu.is_empty():
				var norm_fu: Dictionary = validator.normalize(raw_fu, ctx, rng, str(raw_fu.source))
				if bool(norm_fu.ok):
					pending_event = norm_fu.event
					pending_meta = {"source": str(norm_fu.event.source), "warnings": norm_fu.warnings, "llm_error": ""}
					return ["", "*** EVENT: %s ***  (type 'event' to read, 'choose <n>' to act)" % pending_event.title]
	if event_engine != null:
		var extras: Dictionary = _event_extras()
		var queued: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, extras)
		if not queued.is_empty():
			return _activate_engine_event(queued, {"queued": true})
		var p_res: Dictionary = event_engine.roll_pulse(player, sheet(), rng, mode, bonus, extras)
		var pulsed: Dictionary = Dictionary(p_res.get("event", {})) if bool(p_res.get("ok", false)) else {}
		if not pulsed.is_empty():
			return _activate_engine_event(pulsed)
		return []
	var chance: float = _legacy_pulse_chance(bonus)
	if not RngUtils.chance(rng, chance):
		return []
	var lines: Array = start_event("")
	# Capability #20: a hostile event may pass the character by (suppressed while Sun That Never Sets #8995 is active).
	if DaoDoTree.can_capability_act(player, gd, 20, sheet(), tree) and has_pending_event() and rng.randf() >= float(gd.capability(20).params.hostile_mult):
		if pending_event.choices.any(func(ch): return str(ch.check.type) == "combat"):
			pending_event = {}
			pending_meta = {}
			return []
	return lines


## Generates an event now (LLM first, templates as fallback). [param template_id] forces a template.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func start_event(template_id: String) -> Array:
	var ctx: Dictionary = event_context()
	if template_id != "" and gd != null and gd.registry != null and gd.registry.has_file("events_cultivation"):
		for raw_t in Array(gd.file("events_cultivation").get("templates", [])):
			if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == template_id:
				var norm_c: Dictionary = validator.normalize((raw_t as Dictionary).duplicate(true), ctx, rng, "template:" + template_id)
				if bool(norm_c.ok):
					pending_event = norm_c.event
					pending_meta = {"source": "template:" + template_id, "warnings": norm_c.warnings, "llm_error": ""}
					return ["", "*** EVENT: %s ***  (type 'event' to read, 'choose <n>' to act)" % pending_event.title]
				return ["(Event '%s' failed validation: %s)" % [template_id, str(norm_c.get("error", ""))]]
	var res: Dictionary = narrator.generate_event(ctx, rng, template_id)
	if not res.ok:
		return ["(No event fits here.%s)" % ((" " + res.llm_error) if res.llm_error != "" else "")]
	pending_event = res.event
	pending_meta = {"source": res.source, "warnings": res.warnings, "llm_error": res.llm_error}
	if _is_past_life_event(pending_event):
		recognition_used += 1
	return ["", "*** EVENT: %s ***  (type 'event' to read, 'choose <n>' to act)" % pending_event.title]


# --- Actions ------------------------------------------------------------------------

## Tu luyện for [param seasons] seasons (stops early if an event interrupts).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func cultivate(seasons: int) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var n: int = clampi(seasons, 1, int(gd.session().cultivate.max_seasons_per_command))
	var total: float = 0.0
	var stages: int = 0
	var points: int = 0
	var news: Array = []
	var lines: Array = []
	var done: int = 0
	_bulk_begin(n)
	for i in n:
		var r: Dictionary = _pass_season("cultivate")
		done += 1
		total += r.tu_vi
		stages += r.stages
		points += r.points
		news.append_array(r.news)
		if r.died:
			break
		var ev: Array = _maybe_event(0.0)
		if not ev.is_empty():
			lines.append_array(ev)
			break
	_bulk_end()
	lines.push_front("Tu luyện %d season(s): +%.0f tu vi%s. Now %s (%.0f / %.0f)." % [done, total,
		(", +%d stage(s), +%d Đạo Đồ points" % [stages, points]) if stages > 0 else "",
		gd.realm_label(player.realm_index, player.stage), player.tu_vi, CultivationRules.level_requirement(player, gd)])
	var line_meta: Array = []
	for li in lines.size():
		line_meta.append({"kind": "plain", "text": str(lines[li])})
	var at_bn: bool = CultivationRules.at_bottleneck(player, gd)
	if at_bn:
		var bn_text: String = "  Bình cảnh! Further tu vi is wasted. Use 'breakthrough' (a %s helps greatly)." % str(gd.realm(player.realm_index + 1).entry_requirement.item_tag)
		lines.insert(1, bn_text)
		line_meta.insert(1, {"kind": "bottleneck", "text": bn_text})
	var notices_snap: Array = _notices.duplicate()
	var news_out: Array = _news_lines(news)
	lines.append_array(news_out)
	line_meta.append_array(_news_line_meta(news, 3, notices_snap))
	if life_over:
		var dlines: Array = death_lines()
		lines.append_array(dlines)
		for dl in dlines:
			line_meta.append({"kind": "failure", "text": str(dl)})
	return {"ok": true, "bottleneck": at_bn, "lines": lines, "line_meta": line_meta}


## Bế quan for whole years: more efficient, no events, the world moves on.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func closed_door(years: int) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var y: int = clampi(years, 1, int(gd.session().closed_door.max_years))
	var total: float = 0.0
	var stages: int = 0
	var news: Array = []
	var seasons: int = y * int(gd.cultivation_rules().seasons_per_year)
	var done: int = 0
	var auto_stops: Array = []
	_bulk_begin(seasons)
	for i in seasons:
		var r: Dictionary = _pass_season("closed_door")
		done += 1
		total += r.tu_vi
		stages += r.stages
		news.append_array(r.news)
		if r.died:
			break
		var c_stops: Array = Array(r.get("closed_door_stops", []))
		if not c_stops.is_empty():
			auto_stops = c_stops
			break
	_bulk_end()
	var lines: Array = ["Bế quan %.1f năm: +%.0f tu vi (x%s efficiency)%s. Now %s, age %d." % [
		float(done) / float(gd.cultivation_rules().seasons_per_year), total, str(gd.cultivation_rules().closed_door_efficiency),
		(", +%d stage(s)" % stages) if stages > 0 else "", gd.realm_label(player.realm_index, player.stage), int(player.age)]]
	if not auto_stops.is_empty():
		lines.append("  Seclusion paused early (%d companion alert(s))." % auto_stops.size())
	if CultivationRules.at_bottleneck(player, gd):
		lines.append("  You reached a bình cảnh during seclusion; excess tu vi was lost.")
	lines.append("  %d things happened in the world while you were secluded; 'news' shows them." % news.size())
	lines.append_array(_news_lines(news))
	if life_over:
		lines.append_array(death_lines())
	return {
		"ok": true,
		"lines": lines,
		"seasons_done": done,
		"auto_stopped": not auto_stops.is_empty(),
		"auto_stops": auto_stops,
	}


## Sect mission (at your sect's headquarters) or bounty work (in a town). One season.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func mission() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var cfg: Dictionary = gd.session().mission
	var place: Dictionary = db.get_record("places", player.location_id)
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	var base: float
	var kind: String
	if not sect.is_empty() and sect.hq_place_id == player.location_id:
		base = float(cfg.sect_base_income)
		kind = "Sect mission for %s" % sect.name
	elif bool(place.get("bounties", false)):
		base = float(cfg.bounty_base_income)
		kind = "Bounty work in %s" % place.name
	else:
		return {"ok": false, "lines": ["No work here: go to your sect's headquarters or a town/city with bounties."]}
	var sh: StatSheet = sheet()
	var income := Breakdown.new("Income")
	income.base(kind, base)
	income.mul("Realm scale", float(cfg.income_realm_scale.get(gd.realm(player.realm_index).id, 1.0)))
	income.mul("Kim/mission multiplier", CharacterRules.mission_income(player, gd, sh).total)
	var yield_share_m: float = InteractionRules.focus_yield_share(season_time_used)
	if yield_share_m < 1.0:
		income.mul("Season focus remaining (%.0f%%)" % (yield_share_m * 100.0), yield_share_m)
	var earned: int = int(roundf(income.total))
	# Formula H: a sect mission is paid by the sect's treasury, a bounty by the town's commons (the market's pool)
	var client: String = "sect:%s" % sect.id if not sect.is_empty() and sect.hq_place_id == player.location_id else "pool:%s" % MoneyLedger.market_sect_of(db, player.location_id)
	var asked: int = earned
	earned = MoneyLedger.player_take(db, player, client, earned, "player_mission")
	var lines: Array = ["%s: +%d linh thạch (now %d)." % [kind, earned, player.linh_thach]]
	if earned < asked:
		lines.append("  The client could pay only %d of the %d agreed." % [earned, asked])
	if not sect.is_empty() and sect.hq_place_id == player.location_id:
		# Sects rule 25, F10, F12: contribution and standing with the sect
		var rw: Dictionary = sect_members.mission_reward(player, earned)
		lines.append("  +%d contribution (now %d), standing %+.1f (now %.0f)." % [int(rw.contribution),
			sect_members.contribution(sect.id, player.id), float(rw.standing), sect_members.standing(sect.id, player.id)])
	if rng.randf() < float(cfg.injury_chance):
		player.vitality = maxf(player.vitality - float(cfg.injury_khi_huyet_loss_pct) / 100.0, 0.05)
		lines.append("  You were wounded: khí huyết -%d%%." % int(cfg.injury_khi_huyet_loss_pct))
	var r: Dictionary = _pass_season("")
	lines.append_array(_news_lines(r.news))
	if not r.died:
		lines.append_array(_maybe_event(0.0, "mission"))
	else:
		lines.append_array(death_lines())
	return {"ok": true, "lines": lines}


## Explore the current place for a season: small finds, lost treasures, likely events.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func explore() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var cfg: Dictionary = gd.session().explore
	var place: Dictionary = db.get_record("places", player.location_id)
	if place.has("cycle"):   # Travel & Map rule 26: a secret realm on a cycle is entered only while open
		var st: Dictionary = MapChange.realm_state(place, MapChange.abs_season(year, season), str(db.get_record("world", "w_meta").get("seed", "")))
		if not bool(st.open):
			return {"ok": false, "lines": ["The gate of %s is sealed. It opens in %d season(s)." % [place.name, int(st.next_open_in)]]}
	var b: Dictionary = EventContext.budget(player, gd, sheet())
	var yield_share_e: float = InteractionRules.focus_yield_share(season_time_used)
	var found: int = int(roundf(RngUtils.range_f(rng, cfg.loot_linh_thach_frac) * float(b.linh_thach_max) * yield_share_e))
	# Formula K: found money is drawn from the lost stash of the market here (fed by a share of every mine)
	found = MoneyLedger.player_take(db, player, "stash:%s" % MoneyLedger.market_sect_of(db, player.location_id), found, "found")
	var lines: Array = ["You explore %s for a season and find %d linh thạch." % [place.name, found]]
	if rng.randf() < float(cfg.get("material_find_chance", 0.0)):
		var m: Dictionary = items.random_material(rng, int(b.get("material_rarity_max", 1)))
		m["qty"] = rng.randi_range(1, int(cfg.get("material_qty_max", 1)))
		m["owner_id"] = player.id
		var mid: String = market.add_or_merge(player, m)
		lines.append("  You also gather %s." % items.describe(db.get_record("items", mid)))
	for lost in db.items_of(place.id):
		var sh: StatSheet = sheet()
		var chance: float = resolver.stat_check_chance(player, sh, str(cfg.lost_item_check.stat), float(cfg.lost_item_check.difficulty)).total
		if rng.randf() < chance:
			db.set_owner(lost, player.id)
			lost.erase("lost")
			lost.erase("lost_since")
			_log("player_found_lost", {"a": player.id, "item": lost.id, "place": place.id})
			lines.append("  !!! You sense a hidden aura and unearth %s, lost here long ago. [%s]" % [items.describe(lost), lost.id])
		else:
			lines.append("  You sense something hidden here, but cannot find it (%.0f%% chance)." % (chance * 100.0))
		break
	lines.append_array(_gather_herbs(place))
	if knowledge != null and str(place.get("kind", "")) in gd.world_gen().get("continent", {}).get("settled_kinds", []):
		var heard: String = Discovery.rumour(gd, db, knowledge, rng, str(place.get("region_id", "")))
		if heard != "":
			lines.append(heard)
			_codex_note_knowledge_secrets()
	if str(place.get("slot", "")) != "":
		_codex_note(Codex.BOOK_SECRETS, str(place.slot), CodexStore.LEVEL_KNOWN)
	var r: Dictionary = _pass_season("")
	lines.append_array(_news_lines(r.news))
	if not r.died:
		lines.append_array(_maybe_event(float(gd.event_templates().random_event_chance.explore_bonus), "explore"))
	else:
		lines.append_array(death_lines())
	return {"ok": true, "lines": lines}


## Pure-peek preview of a travel route to [param dest_id] (place id or name) by [param how]
## (`"ground"`, `"flight"`, or `"teleport"`) with optional departure talisman toggles
## `{use_suc_dia: bool, use_an_than: bool}`. When [param talisman_opts] is null, reads current
## transient travel toggles (default both OFF). Never mutates WorldDB or rng (`ADR-0002`, `ADR-0006`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_travel(dest_id: String, how: String = "ground", talisman_opts: Variant = null) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "code": "no_game", "reason": "No game in progress."}
	var target_id: String = dest_id
	if not db.has_record("places", target_id):
		var named: Array = db.find("places", func(p): return str(p.name) == target_id)
		if named.is_empty():
			return {"ok": false, "code": "unknown_place", "reason": "No place '%s'." % dest_id}
		target_id = str(named[0].id)
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	return Travel.preview(gd, db, player, sheet(), target_id, how, eff_opts)


## Travel to a linked place. Takes the link's seasons (faster with travel_speed_pct).
## Travels to [param dest_id] (a place id or name), any reachable place, by the quickest way (Travel & Map rules
## 9-13, Formulas D-E; Talismans #18 Rule 5c & F7; user decision 2026-11-20). On the continent the trip is a tile path:
## roads, rivers by boat, sea lanes and the wilderness, or flight when [param how] is "flight" (Foundation Establishment
## and up); in an old generated world it follows the links. Optional [param talisman_opts] (`{use_suc_dia, use_an_than}`,
## default both false) applies `suc_dia` piecewise FIRST then `an_than` hazard scaling SECOND and rolls departure `p_keep`
## in fixed order `(1) suc_dia -> (2) an_than`. A trip of T seasons spends ceil(T) seasons and the rest of the last season
## cultivates at the destination; each season of the trip may draw one encounter (Formula E).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func travel(dest_id: String, how: String = "ground", talisman_opts: Variant = null) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {"ok": false, "code": "look_only_lock", "reason": str(blk.get("kind", "event")), "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var here: Dictionary = db.get_record("places", player.location_id)
	if not db.has_record("places", dest_id):
		var named: Array = db.find("places", func(p): return str(p.name) == dest_id)
		if named.is_empty():
			return {"ok": false, "lines": ["No place '%s'. Use 'map' to see roads." % dest_id]}
		dest_id = str(named[0].id)
	if dest_id == player.location_id:
		return {"ok": false, "lines": ["You are already at %s." % here.name]}
	if knowledge != null and not knowledge.knows_place(dest_id) and not _map_clue_for(dest_id):
		return {"ok": false, "lines": ["You have not heard of such a place."]}
	var sh: StatSheet = sheet()
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	var plan: Dictionary = Travel.plan(gd, db, player, sh, dest_id, how, eff_opts)
	if not bool(plan.ok):
		return {
			"ok": false,
			"code": str(plan.get("code", "")),
			"reason": str(plan.get("reason", "")),
			"lines": [str(plan.get("reason", "Cannot travel."))],
		}
	var dep_tal: Dictionary = Travel.commit_departure_talismans(
		gd, db, player, sh, rng, bool(plan.get("use_suc_dia", false)), bool(plan.get("use_an_than", false))
	)
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	var dest: Dictionary = db.get_record("places", dest_id)
	var t: float = float(plan.seasons)
	var hops: String = str(plan.get("hops", ""))
	var stretches: Array = Array(plan.get("stretches", []))
	var path_tiles: Array = Array(plan.get("path_tiles", []))
	var flown: float = float(plan.get("flown", 0.0))
	if str(plan.get("route_kind", "")) == "links":
		for pid in Array(plan.get("route_path", [])):
			if not player.visited.has(pid):
				player.visited.append(pid)
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_base: float = maxf(0.0, t)
	var t_eff: float = t_base + used_before
	t = t_eff
	var split: Dictionary = Travel.split(t_eff)
	var seasons: int = int(split.seasons)
	var news: Array = []
	var died: bool = false
	var encounter: Dictionary = {}
	_bulk_begin(seasons)
	for i in seasons:
		var share_i: float = maxf(0.0, minf(float(i + 1), t_eff) - maxf(float(i), used_before))
		var r: Dictionary = _pass_season("travel", share_i)
		news.append_array(r.news)
		if r.died:
			died = true
			break
		if encounter.is_empty() and i < stretches.size() and rng.randf() < float(stretches[i].chance):
			encounter = stretches[i]
	_bulk_end()
	if died:
		return {"ok": true, "lines": ["You die on the road."] + death_lines()}
	player.location_id = dest_id
	if not player.visited.has(dest_id):
		player.visited.append(dest_id)
	Travel.relocate_owned_beasts(db, player)
	var lines: Array = Array(dep_tal.get("lines", [])).duplicate()
	lines.append("You travel %.2f season(s) (%s) and arrive at %s; %d season(s) pass." % [t, hops, dest.name, seasons])
	if knowledge != null:
		knowledge.signposts(db, dest_id)
	if knowledge != null and not path_tiles.is_empty():
		var sh_travel: StatSheet = sheet()
		var ds: float = CharacterRules.than_thuc(player, gd, sh_travel).total
		var cd_pct_travel: float = float(sh_travel.total("co_duyen_pct"))
		var seen: Array = knowledge.reveal_path(db, path_tiles, MapKnowledge.sight_radius(gd, ds))
		if not seen.is_empty():
			lines.append("You see %d place(s) you did not know along the way." % seen.size())
		var found_before: int = knowledge.found.size()
		lines.append_array(Discovery.check_path(gd, db, knowledge, rng, player, ds, path_tiles, how == "flight", year, season, cd_pct_travel))
		_codex_note_knowledge_secrets()
		if knowledge.found.size() > found_before:
			lines.append_array(_raise_event_hook("on_discover", {"place_id": dest_id}))
	if str(dest.get("slot", "")) != "":
		_codex_note(Codex.BOOK_SECRETS, str(dest.slot), CodexStore.LEVEL_KNOWN)
	if flown > 0.0:
		var pool: float = float(plan.get("flight_pool_arrive", 1.0))
		lines.append("You land with %d%% of your linh lực (Formula D flight drain)." % int(round(pool * 100.0)))
	var left: float = 1.0 - float(split.last_share)
	if left > 0.0 and not CultivationRules.at_bottleneck(player, gd):
		var eta: float = Travel.arrival_cultivation_efficiency(gd, db, dest_id)
		var rate: float = maxf(0.0, CultivationRules.rate_per_season(player, gd, db, sheet(), float(dest.get("density", 1.0)), false, dest.get("qi", {})).total)
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, rate * left * eta)
		lines.append("The rest of the season (%d%%) you cultivate there: +%.1f tu vi." % [int(round(left * 100.0)), float(res.gained)])
	sync_player()
	_ensure_market_and_pavilion(dest_id)
	if quests != null:
		var q_arr: Array = quests.on_arrive_place(player, dest_id, year, season, {"season_idx": season_index()})
		for qa in q_arr:
			if qa is Dictionary and bool((qa as Dictionary).get("ok", false)):
				var qrec: Dictionary = Dictionary((qa as Dictionary).get("quest", {}))
				lines.append("  Quest stage completed: %s." % str(qrec.get("name", qrec.get("id", ""))))
		quests.on_reach(player, sheet(), year, season, {"season_idx": season_index()})
	if quest_board != null and quest_board.has_board(dest_id):
		quest_board.refresh_place(dest_id, player, sheet(), seed_value, season_index())
	lines.append_array(_news_lines(news))
	if not encounter.is_empty():
		lines.append_array(_road_encounter(encounter))
	else:
		var arr_ev: Array = _raise_event_hook("on_arrive", {"place_id": dest_id})
		if not arr_ev.is_empty():
			lines.append_array(arr_ev)
		else:
			lines.append_array(_maybe_event(0.0, "travel"))
	return {"ok": true, "lines": lines, "plan": plan, "departure_talismans": dep_tal}


## Coerces a tile coordinate stored as either `Vector2i` or a 2-element JSON `Array` to `Vector2i`.
static func _vec2i_from_tile(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return Vector2i.ZERO


## Formula E & Event Engine AC-EV-08: an encounter on the way draws exclusively from [code]on_travel_stretch[/code]
## filtered by biome and travel mode, with no pulse roll.
func _road_encounter(st: Dictionary) -> Array:
	var tg: TravelGrid = TravelGrid.of(gd)
	var legend: Dictionary = gd.file(ContinentData.DATA_FILE).get("legend", {}).get("biome_ids", {})
	var enc_tile: Vector2i = _vec2i_from_tile(st.get("tile", Vector2i.ZERO))
	var biome: String = str(legend.get(str(tg.biome_at(enc_tile)), "")).to_lower().replace(" ", "_")
	var types: Dictionary = gd.file(Travel.RULES_FILE).get("encounter_place_type", {})
	var ptype: String = str(types.get(biome, types.get("default", "son")))
	if event_engine != null:
		var r_res: Dictionary = event_engine.raise_hook("on_travel_stretch", player, sheet(), rng, _event_extras({
			"biome": biome,
			"travel_mode": str(st.mode),
			"danger": int(st.danger),
			"place_type": ptype,
			"chance_override": 1.0,
		}))
		var ev: Dictionary = Dictionary(r_res.get("event", {})) if bool(r_res.get("ok", false)) else {}
		if ev.is_empty():
			return []
		_activate_engine_event(ev, {"on_the_road": st, "hook": "on_travel_stretch"})
		return ["", "*** ON THE ROAD (%s, danger %d): %s ***  (type 'event' to read, 'choose <n>' to act)" % [str(st.mode), int(st.danger), str(pending_event.get("title", ""))]]
	return []


## Travel & Map rule 18 and Trade Goods Formula K: gathering at a wild herb ground while exploring it. Returns lines.
func _gather_herbs(place: Dictionary) -> Array:
	var grounds: Array = place.get("herb_grounds", [])
	var hg: Dictionary = gd.file(MapProduction.DATA_FILE).get("herb_ground", {})
	if grounds.is_empty() or not RngUtils.chance(rng, float(hg.get("gather_chance", 0.6))):
		return []
	var weights: Array = []
	for g in grounds:
		weights.append(float(g.fit))
	var idx: int = RngUtils.weighted_index(rng, weights)
	if idx < 0:
		return []
	var pick: Dictionary = grounds[idx]
	var herb: Dictionary = gd.herb(str(pick.herb))
	var q: float = minf(float(hg.get("q_max", 0.5)), float(hg.get("q_base", 0.15)) * float(place.get("density", 1.0)) * (1.0 - float(hg.get("access_default", 0.5))))
	var units: int = rng.randi_range(int(hg.get("units_min", 1)), int(hg.get("units_max", 2)))
	var s_idx: int = season_index()
	var out: Array = []
	for u in units:
		var j: int = 0
		var key: String = "%s:herb:%s:%d:%s:%d" % [str(seed_value), str(place.id), s_idx, str(pick.herb), u]
		var hrng: RandomNumberGenerator = RngUtils.keyed_rng(key)
		while j < 8 and RngUtils.chance(hrng, q):
			j += 1
		var age: float = float(herb.get("mature_years", 1)) * pow(2.0, float(j))
		var item: Dictionary = items.herb(str(pick.herb), age)
		item["owner_id"] = player.id
		item["origin_market"] = WorldEconomy.market_of_region(db, db.get_record("regions", str(place.get("region_id", ""))))   # Formula G: gathered here
		db.add("items", item)
		_codex_note(Codex.BOOK_HERBS, str(pick.herb), CodexStore.LEVEL_KNOWN)
		out.append("  You gather %s (%.0f năm) from the wild herb ground here." % [herb.get("name", pick.herb), age])
	return out


## Searches the current region for a season with the clues held for it (Travel & Map rule 17, Formula F). The
## season is spent off-road, so it may draw an encounter at the region's danger (Formula E, mode "search").
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func search() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if knowledge == null:
		return {"ok": false, "lines": ["There is nothing hidden to search for in this world."]}
	var place: Dictionary = db.get_record("places", player.location_id)
	var region_id: String = str(place.get("region_id", ""))
	var sh_search: StatSheet = sheet()
	var ds: float = CharacterRules.than_thuc(player, gd, sh_search).total
	var f: float = Travel.speed_factor(gd, sh_search.total("travel_speed_pct"))
	var cd_pct_search: float = float(sh_search.total("co_duyen_pct"))
	var found_before_s: int = knowledge.found.size()
	var res: Dictionary = Discovery.search(gd, db, knowledge, rng, player, ds, f, region_id, year, season, cd_pct_search)
	_codex_note_knowledge_secrets()
	var lines: Array = ["You spend a season searching the wilds of %s." % db.get_record("regions", region_id).get("name", "")]
	lines.append_array(res.lines)
	var r: Dictionary = _pass_season("")
	lines.append_array(_news_lines(r.news))
	if r.died:
		return {"ok": true, "lines": lines + death_lines()}
	if knowledge.found.size() > found_before_s or not Array(res.get("found", [])).is_empty():
		lines.append_array(_raise_event_hook("on_discover", {"region_id": region_id, "place_id": player.location_id}))
	var hz: Array = gd.file(Travel.RULES_FILE).get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var danger: int = clampi(int(place.get("danger", 1)) + 1, 1, hz.size())
	var chance: float = 1.0 - exp(-float(hz[danger - 1]) * float(gd.file(Travel.RULES_FILE).get("mode_factor", {}).get("search", 1.0)))
	if not has_pending_event() and rng.randf() < chance:
		var enc_tile: Vector2i = _vec2i_from_tile(place.get("tile", [0, 0]))
		lines.append_array(_road_encounter({"tile": enc_tile, "mode": "search", "danger": danger}))
	return {"ok": true, "lines": lines}


## The clues the player holds, as lines (never the truth: a false clue looks like a true one).
## Read-only. Never changes the world (ADR-0006 decision 1).
func clue_lines() -> Array:
	if knowledge == null or knowledge.clues.is_empty():
		return ["You hold no clues to hidden places. Explore settlements to hear rumours."]
	var out: Array = []
	for c in knowledge.clues:
		var roll: Dictionary = Discovery.ledger(db).get(str(c.slot), {})
		var done: String = " (found)" if knowledge.found.has(str(c.slot)) else ""
		out.append("  %-9s %s in %s, quality %.2f%s" % [str(c.kind), Discovery._kind_words(str(roll.get("kind", ""))), db.get_record("regions", str(c.region)).get("name", "?"), float(c.quality), done])
	return out


## Whether the player holds an exact map to the hidden place [param place_id] (it may then be travelled to).
func _map_clue_for(place_id: String) -> bool:
	if knowledge == null:
		return false
	var slot: String = str(db.get_record("places", place_id).get("slot", ""))
	return slot != "" and knowledge.clues.any(func(c): return str(c.slot) == slot and str(c.kind) == "map")


## Travel & Map rule 11 and Formula K: a jump between two teleport-array cities. The fee grows with the straight-line
## distance d in tiles: round(linh_thach_max[realm] * min(fee_base_frac + fee_per_tile_frac * d, fee_frac_max) *
## owner_mult); the jump takes jump_seasons, and the rest of the season cultivates at the destination. {} fee when
## either end has no array.
## Read-only. Never changes the world (ADR-0006 decision 1).
func teleport_fee(dest_id: String) -> Dictionary:
	var here: Dictionary = db.get_record("places", player.location_id)
	var dest: Dictionary = db.get_record("places", dest_id)
	if not bool(here.get("array", false)) or not bool(dest.get("array", false)) or dest_id == player.location_id:
		return {}
	var tp: Dictionary = gd.file(Travel.RULES_FILE).get("teleport", {})
	var d: int = maxi(absi(int(here.tile[0]) - int(dest.tile[0])), absi(int(here.tile[1]) - int(dest.tile[1])))
	var frac: float = minf(float(tp.get("fee_base_frac", 0.05)) + float(tp.get("fee_per_tile_frac", 0.0005)) * float(d), float(tp.get("fee_frac_max", 0.3)))
	var lt_max: float = float(gd.realm_budget(player.realm_index).get("linh_thach_max", 0))
	return {"fee": int(round(lt_max * frac * float(tp.get("owner_mult", 1.0)))), "tiles": d, "seasons": float(tp.get("jump_seasons", 0.05))}


## Jumps through the teleport array here to the one at [param dest_id] (a place id or name).
## Refuses `use_suc_dia == true` (`code: "teleport_forbidden"`, Talismans Rule 5c & F7).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func teleport(dest_id: String, talisman_opts: Variant = null) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {"ok": false, "code": "look_only_lock", "reason": str(blk.get("kind", "event")), "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	var tval: Dictionary = Travel.validate_talisman_opts(gd, db, player, eff_opts, true)
	if not bool(tval.ok):
		return {
			"ok": false,
			"code": str(tval.get("code", "")),
			"reason": str(tval.get("reason", "")),
			"lines": [str(tval.get("reason", "Cannot use that talisman on a Teleport Array."))],
		}
	if not db.has_record("places", dest_id):
		var named: Array = db.find("places", func(p): return str(p.name) == dest_id)
		dest_id = str(named[0].id) if not named.is_empty() else dest_id
	var fee: Dictionary = teleport_fee(dest_id)
	if fee.is_empty():
		return {"ok": false, "lines": ["A jump needs a teleport array here and at the destination (the great cities that hold one: 'arrays')."]}
	if player.linh_thach < int(fee.fee):
		return {"ok": false, "lines": ["The array keepers ask %d linh thạch; you have %d." % [int(fee.fee), player.linh_thach]]}
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	# Formula H: f_burn of the fee powers the arrays, the rest goes to the sect that holds the array here
	var f_burn: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("f_burn", 0.5)) if db.count(WorldEconomy.TABLE) > 0 else 1.0
	var burned: int = int(round(int(fee.fee) * f_burn))
	MoneyLedger.player_pay(db, player, "", burned, "array_fees")
	var keeper: String = str(db.get_record("places", player.location_id).get("holder", ""))
	MoneyLedger.player_pay(db, player, "sect:%s" % keeper if keeper != "" else "", int(fee.fee) - burned, "array_fees")
	var dest: Dictionary = db.get_record("places", dest_id)
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_base: float = maxf(0.0, float(fee.seasons))
	var t_eff: float = t_base + used_before
	var split: Dictionary = Travel.split(t_eff)
	var seasons: int = int(split.seasons)
	var news: Array = []
	var died: bool = false
	if seasons >= 2:
		_bulk_begin(seasons)
	for i in seasons:
		var share_i: float = maxf(0.0, minf(float(i + 1), t_eff) - maxf(float(i), used_before))
		var r: Dictionary = _pass_season("travel", share_i)
		news.append_array(r.news)
		if r.died:
			died = true
			break
	if seasons >= 2:
		_bulk_end()
	if died:
		return {"ok": true, "lines": ["You die before the array takes you."] + death_lines()}
	player.location_id = dest_id
	if not player.visited.has(dest_id):
		player.visited.append(dest_id)
	Travel.relocate_owned_beasts(db, player)
	if knowledge != null:
		knowledge.places[dest_id] = true
	var lines: Array = ["The array flares: %d tiles in %.2f of a season, for %d linh thạch. You arrive at %s." % [int(fee.tiles), float(fee.seasons), int(fee.fee), dest.name]]
	var left: float = 1.0 - float(split.last_share)
	if left > 0.0 and not CultivationRules.at_bottleneck(player, gd):
		var eta: float = Travel.arrival_cultivation_efficiency(gd, db, dest_id)
		var rate: float = maxf(0.0, CultivationRules.rate_per_season(player, gd, db, sheet(), float(dest.get("density", 1.0)), false, dest.get("qi", {})).total)
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, rate * left * eta)
		lines.append("The rest of the season you cultivate there: +%.1f tu vi." % float(res.gained))
	sync_player()
	if market != null:
		_ensure_market_and_pavilion(dest_id)
	if quests != null:
		var q_tp: Array = quests.on_arrive_place(player, dest_id, year, season, {"season_idx": season_index()})
		for qa in q_tp:
			if qa is Dictionary and bool((qa as Dictionary).get("ok", false)):
				var qrec: Dictionary = Dictionary((qa as Dictionary).get("quest", {}))
				lines.append("  Quest stage completed: %s." % str(qrec.get("name", qrec.get("id", ""))))
		quests.on_reach(player, sheet(), year, season, {"season_idx": season_index()})
	if quest_board != null and quest_board.has_board(dest_id):
		quest_board.refresh_place(dest_id, player, sheet(), seed_value, season_index())
	lines.append_array(_news_lines(news))
	lines.append_array(_raise_event_hook("on_arrive", {"place_id": dest_id}))
	return {"ok": true, "lines": lines}


## The teleport-array cities and the fee from here to each, as lines.
## Read-only. Never changes the world (ADR-0006 decision 1).
func array_lines() -> Array:
	var out: Array = []
	for p in db.find("places", func(x): return bool(x.get("array", false))):
		var fee: Dictionary = teleport_fee(str(p.id))
		var here_array: bool = bool(db.get_record("places", player.location_id).get("array", false))
		var note: String = "(you are here)" if str(p.id) == player.location_id else ("%d LT, %d tiles" % [int(fee.fee), int(fee.tiles)] if not fee.is_empty() else ("" if here_array else "(go to an array city to jump)"))
		out.append("  %-5s %-22s %s" % [p.id, p.name, note])
	return out if not out.is_empty() else ["No teleport arrays in this world."]


## Builds or raises a work on the land here (Travel & Map rules 31-32, Formula J): a shared work at a place the
## player holds, a home work at home. Permanent works take their level's seasons; upkept ones one season.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func build_work(work_id: String, element: String = "") -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var place: Dictionary = db.get_record("places", player.location_id)
	var r: Dictionary = MapWorks.build(gd, db, player, place, work_id, element)
	if not r.ok:
		return r
	var lines: Array = r.lines
	for i in int(r.seasons):
		var t: Dictionary = _pass_season("")
		lines.append_array(_news_lines(t.news))
		if t.died:
			return {"ok": true, "lines": lines + death_lines()}
	return {"ok": true, "lines": lines}


## The works here and what each would cost next, as lines.
## Read-only. Never changes the world (ADR-0006 decision 1).
func work_lines() -> Array:
	var place: Dictionary = db.get_record("places", player.location_id)
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return ["This ground has no land qi to work."]
	var out: Array = ["Works at %s (layer 2 shared%s; layer 1 at your home):" % [place.name, ", you hold it" if MapWorks.holds(db, player, place) else ", held by others"]]
	if float(qi.get("prebuilt", 0.0)) > 0.0:
		out.append("  the ground's own works: density +%.2f (kept up by its holder)" % float(qi.prebuilt))
	var mine: Dictionary = qi.get("layer1", {}).get(player.id, {})
	for id in MapWorks.cfg(gd).works:
		var w: Dictionary = MapWorks.work(gd, str(id))
		var store: Dictionary = qi.get("layer2", {}) if int(w.layer) == 2 else mine
		var lv: int = int(store.get(id, {}).get("level", 0))
		var wmax: int = int(w.get("max", 0))   # 0: no highest level (layer 2 since 2026-11-24)
		var next: String = "max" if wmax > 0 and lv >= wmax else "next %d LT, %d materials, %d season(s)" % [int(MapWorks.cost(gd, str(id), lv + 1).lt), int(MapWorks.cost(gd, str(id), lv + 1).materials), int(MapWorks.cost(gd, str(id), lv + 1).seasons)]
		out.append("  %-15s layer %d %-9s %-10s level %d/%s  (%s)" % [id, int(w.layer), str(w.kind), str(w.stat), lv, str(wmax) if wmax > 0 else "-", next])
	return out


## Opens a cave abode on the wilderness tile ([param x], [param y]) (Travel & Map rule 8, Formulas M): travels there,
## pays round(linh_thach_max x abode_cost_frac) and a season, and the abode becomes the player's home, a new place
## with the tile part's terrain and qi ([param part] 0-2; -1 picks the part with the best density x land match).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func open_abode(x: int, y: int, part: int = -1) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var tg: TravelGrid = TravelGrid.of(gd)
	var here: Dictionary = db.get_record("places", player.location_id)
	if knowledge == null or not here.has("tile") or not tg.errors.is_empty():
		return {"ok": false, "lines": ["Cave abodes can be opened on the continent's wilderness only."]}
	var t := Vector2i(x, y)
	if not tg.passable(t) or db.find("places", func(p): return p.has("tile") and int(p.tile[0]) == x and int(p.tile[1]) == y).size() > 0:
		return {"ok": false, "lines": ["Tile %d,%d is not open wilderness (water, or a place stands there)." % [x, y]]}
	var grid := ContinentGrid.from_continent(gd)
	var best: int = -1
	var best_v: float = -1.0
	for k in 3:
		var q: Dictionary = grid.part_qi(x, y, k)
		if q.is_empty() or int(grid.value("BIO%d" % (k + 1), x, y)) in [ContinentGrid.SEA_ID, ContinentGrid.LAKE_ID]:
			continue
		var v: float = float(q.density) * LandQi.land_match(player, gd, q).total
		if (part < 0 and v > best_v) or k == part:
			best = k
			best_v = v
	if best < 0:
		return {"ok": false, "lines": ["Tile %d,%d has no land to dig into (sea or lake)." % [x, y]]}
	var q: Dictionary = grid.part_qi(x, y, best)
	if q.is_empty():
		return {"ok": false, "lines": ["That tile has no land to dig into."]}
	var cost: int = int(round(float(gd.realm_budget(player.realm_index).get("linh_thach_max", 0)) * float(MapWorks.cfg(gd).get("abode_cost_frac", 0.05))))
	var trip: Dictionary = tg.trip(Vector2i(int(here.tile[0]), int(here.tile[1])), t, "ground", Travel.speed_factor(gd, sheet().total("travel_speed_pct")))
	if trip.is_empty():
		return {"ok": false, "lines": ["You cannot reach tile %d,%d on foot." % [x, y]]}
	if player.linh_thach < cost:
		return {"ok": false, "lines": ["Opening a cave abode costs %d linh thạch; you have %d." % [cost, player.linh_thach]]}
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_base: float = maxf(0.0, float(trip.seasons))
	var t_eff: float = t_base + used_before
	var travel_seasons: int = int(Travel.split(t_eff).seasons)
	var seasons: int = travel_seasons + 1
	var lines: Array = ["You walk %.2f season(s) to tile %d,%d and open a cave abode there (%d linh thạch, a season's work)." % [float(trip.seasons), x, y, cost]]
	_bulk_begin(seasons)
	for i in seasons:
		var is_travel: bool = i < travel_seasons
		var share_i: float = maxf(0.0, minf(float(i + 1), t_eff) - maxf(float(i), used_before)) if is_travel else -1.0
		var r: Dictionary = _pass_season("travel" if is_travel else "", share_i)
		lines.append_array(_news_lines(r.news))
		if r.died:
			_bulk_end()
			return {"ok": true, "lines": lines + death_lines()}
	_bulk_end()
	MoneyLedger.player_pay(db, player, "", cost, "works")   # a cave abode's opening is works (burned)
	var region_cid: int = grid.region(x, y)
	var region: Array = db.find("regions", func(r): return int(r.get("continent_id", -1)) == region_cid)
	var rec := {"name": "Động phủ của %s" % player.name, "type": "dong_phu", "kind": "abode", "region_id": str(region[0].id) if not region.is_empty() else "",
		"density": float(q.density), "danger": int(q.danger), "market": false, "bounties": false, "links": [], "sect_id": "",
		"tile": [x, y], "qi": {"shares": q.shares, "variants": q.variants, "land_density": float(q.density), "part": best,
			"abode": {"owner": player.id, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []}},
		"owner_id": player.id, "opened_year": year}
	WorldBuilder._climate(rec, grid)
	CaveAbode.leave(gd, player, db.get_record("places", player.home_id))   # Cave Abode rule 10: the old home is left
	GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	var pid: String = db.add("places", rec)
	if not region.is_empty():
		region[0].places.append(pid)
	knowledge.places[pid] = true
	knowledge.reveal_path(db, trip.tiles, MapKnowledge.sight_radius(gd, CharacterRules.than_thuc(player, gd, sheet()).total))
	player.location_id = pid
	player.home_id = pid
	db.log_event(year, season, "abode_opened", "%s mở động phủ tại %s." % [player.name, rec.region_id], [player.id], [pid], [], {"tile": [x, y]})
	sync_player()
	lines.append("Your new home: density %.2f, danger %d, land match x%.3f." % [float(q.density), int(q.danger), LandQi.land_match(player, gd, rec.qi).total])
	return {"ok": true, "lines": lines}


## Cave Abode (user decision 2026-11-21): a home that is neither an abode nor a residence (an origin's home town) is a
## free grade-1 residence of that place: 2 slots, works up to level 3, its furnishing, no rent. Also for an older save.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func start_residence() -> void:
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.get("qi", {}).is_empty() or not CaveAbode.home_rec(home.qi, player.id).is_empty():
		return
	if str(home.qi.get("abode", {}).get("owner", "")) == player.id or str(home.get("owner_id", "")) == player.id:
		return   # the player's own cave abode (an older save without a home record gets one in load_dict)
	if player.sect_id != "" and str(db.get_record("sects", player.sect_id).get("hq_place_id", "")) == str(home.id):
		_sect_residence()   # the sect houses its member by realm (Travel & Map rule 34)
		return
	if not home.qi.has("residences"):
		home.qi["residences"] = {}
	home.qi.residences[player.id] = {"grade": 1, "own": true, "rent": 0, "origin": true}
	CaveAbode.reconcile(gd, home.qi, player)


## Rule 6 and F1: raises the player's cave abode a grade (one season). The residence's grade is fixed.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func raise_abode() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if player.location_id != player.home_id:
		return {"ok": false, "lines": ["The abode is raised at your home."]}
	var home: Dictionary = db.get_record("places", player.home_id)
	var r: Dictionary = CaveAbode.raise(gd, db, player, home.get("qi", {}))
	if not bool(r.ok):
		return r
	if _owned_abode_grade_of(player) >= 5:
		_record_milestone("abode_grade")
	var lines: Array = r.lines
	var t: Dictionary = _pass_season("")
	lines.append_array(_news_lines(t.news))
	if t.died:
		return {"ok": true, "lines": lines + death_lines()}
	return {"ok": true, "lines": lines}


## Rule 11 and F4: claims the Left or ruined cave abode here (half the opening fee, one season); it becomes the home.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func claim_abode() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var place: Dictionary = db.get_record("places", player.location_id)
	if not CaveAbode.claimable(place, player):
		return {"ok": false, "lines": ["There is no left or ruined abode here to claim."]}
	if player.linh_thach < CaveAbode.claim_fee(gd, player.realm_index):
		return {"ok": false, "lines": ["Claiming this abode costs %d linh thạch; you have %d." % [CaveAbode.claim_fee(gd, player.realm_index), player.linh_thach]]}
	if player.home_id != str(place.id):
		CaveAbode.leave(gd, player, db.get_record("places", player.home_id))
		GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	var r: Dictionary = CaveAbode.claim(gd, db, player, place)
	if not bool(r.ok):
		return r
	player.home_id = str(place.id)
	if _owned_abode_grade_of(player) >= 5:
		_record_milestone("abode_grade")
	db.log_event(year, season, "abode_claimed", "%s chiếm động phủ %s." % [player.name, place.name], [player.id], [place.id], [])
	sync_player()
	var lines: Array = r.lines
	var t: Dictionary = _pass_season("")
	lines.append_array(_news_lines(t.news))
	if t.died:
		return {"ok": true, "lines": lines + death_lines()}
	if str(place.qi.abode.get("state", "")) == "claimed":
		place.qi.abode["state"] = "open"   # the claim season has passed
	return {"ok": true, "lines": lines}


## World Generation rule 8, Families: a gia_toc player has a living parent and 0 to player_siblings_max siblings in
## the clan town (people already there, renamed to the player's surname; the player is made last, so no one has seen
## them yet). Kin through NPC Relationships.
func _clan_family(home: Dictionary) -> void:
	var c: Dictionary = Families.cfg(gd)
	var ordinary: Array = db.living().filter(func(p): return bool(p.get("alive", true)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)) and not p.has("cast_key") and str(p.get("parent_id", "")) == "" and str(p.get("sect_id", "")) == "")
	ordinary.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var region: String = str(home.get("region_id", ""))
	var here: Array = ordinary.filter(func(p): return str(p.get("location_id", "")) == str(home.id))
	var gap: float = float(c.get("parent_age_gap", 18))
	var elders: Array = []
	for pool in [here, ordinary.filter(func(p): return str(db.get_record("places", str(p.get("location_id", ""))).get("region_id", "")) == region), ordinary]:
		elders = pool.filter(func(p): return float(p.get("age", 0.0)) >= player.age + gap)
		if not elders.is_empty():
			break   # the clan town first, then its region, then anywhere: the family lives in the clan town
	var parent: Dictionary = {}
	if elders.is_empty():   # no loose elder anywhere (a small world): the parent is made in the clan town
		var pid: String = builds.create_person(rng, {"realm_index": 0, "stage": 0, "age": player.age + gap + float(rng.randi() % 20), "location_id": str(home.id)})
		parent = db.get_record("people", pid)
	else:
		parent = elders[rng.randi() % elders.size()]
	parent["location_id"] = str(home.id)
	var surname: String = Families.surname_of(gd, player.name)
	parent["name"] = Families.with_surname(gd, str(parent.name), surname)
	db.put("people", parent)
	sync_player()
	var me: Dictionary = db.get_record("people", player.id)
	Families.link(gd, db, me, parent, Ties.now(db), true)
	player.parent_id = str(parent.id)
	var peers: Array = ordinary.filter(func(p): return str(p.id) != str(parent.id) and absf(float(p.get("age", 0.0)) - player.age) <= gap and float(parent.get("age", 0.0)) >= float(p.get("age", 0.0)) + gap)
	for i in mini(rng.randi() % (int(c.get("player_siblings_max", 2)) + 1), peers.size()):
		peers[i]["location_id"] = str(home.id)
		db.put("people", peers[i])
		Families.link(gd, db, peers[i], parent, Ties.now(db))


## Rule 9: the owner picks which work sleeps while a lost slot forces one to (a swap; see CaveAbode.sleep).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func abode_sleep(id: String, wake: String = "") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if player.location_id != player.home_id:
		return {"ok": false, "lines": ["You choose at your home."]}
	var home: Dictionary = db.get_record("places", player.home_id)
	var r: Dictionary = CaveAbode.sleep(gd, home.get("qi", {}), player, id, wake)
	sync_player()
	return r


## Rule 13: the home's stat block (grade, slots, works and their state, upkeep, the next grade).
## Read-only. Never changes the world (ADR-0006 decision 1).
func abode_lines() -> Array:
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.get("qi", {}).is_empty():
		return ["Your home has no land qi (an old generated world)."]
	return CaveAbode.lines(gd, home.qi, player, sheet().total("home_array_density"), sheet().total("formation_power_pct"))


## Rents or buys a residence of [param grade] here (Travel & Map rule 34, Formula M): settled ground only, the grade
## within the place's max_grade and the realm minimum. A sect member lives at their seat by realm for free.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func take_residence(grade: int, buy: bool = false) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var place: Dictionary = db.get_record("places", player.location_id)
	var cfg: Dictionary = MapWorks.cfg(gd)
	if place.get("qi", {}).is_empty() or not MapWorks.settled(gd, place):
		return {"ok": false, "lines": ["Residences are let in settlements and sect grounds."]}
	if player.sect_id != "" and str(place.get("sect_id", "")) == player.sect_id:
		return {"ok": false, "lines": ["Your sect houses you here by your realm; there is nothing to rent."]}
	var max_g: int = CaveAbode.effective_max_grade(gd, db, place)
	if grade < 1 or grade > max_g:
		return {"ok": false, "lines": ["%s has residences of grade 1 to %d." % [place.name, max_g]]}
	if player.realm_index < int(cfg.grade_realm_min.get(str(grade), 0)):
		return {"ok": false, "lines": ["Grade %d needs %s." % [grade, gd.realm(int(cfg.grade_realm_min[str(grade)])).name]]}
	var d_res: float = float(LandQi.stacked_density(gd, player, place.qi, float(place.density), 0.0, 0.0, 0.0, db, str(place.id)).total) + float(cfg.furnish_per_grade) * grade
	var rent: int = MapWorks.rent(gd, player.realm_index, d_res)
	var price: int = rent * int(cfg.buy_seasons)
	var s_now: int = season_index()
	var existing_res: Dictionary = place.qi.get("residences", {}).get(player.id, {})
	var paid_this_season: int = 0
	if not buy and player.home_id == str(place.id) and not existing_res.is_empty() and not bool(existing_res.get("own", false)) and int(existing_res.get("rent_paid_season", -1)) == s_now:
		paid_this_season = int(existing_res.get("rent_paid_amount", existing_res.get("rent", 0)))
	var due_now: int = maxi(0, rent - paid_this_season)
	if buy and player.linh_thach < price:
		return {"ok": false, "lines": ["A grade %d residence here sells for %d linh thạch; you have %d." % [grade, price, player.linh_thach]]}
	if not buy and player.linh_thach < due_now:
		return {"ok": false, "lines": ["A grade %d residence here rents for %d linh thạch upfront (%d due now); you have %d." % [grade, rent, due_now, player.linh_thach]]}
	if buy:   # paid to the sect that holds the place (burned where none does)
		var seller: String = str(place.get("holder", ""))
		MoneyLedger.player_pay(db, player, "sect:%s" % seller if seller != "" else "", price, "residence")
	elif due_now > 0:   # collect first season's rent upfront (or upgrade delta on same-place same-season upgrade)
		var landlord: String = str(place.get("holder", ""))
		MoneyLedger.player_pay(db, player, "sect:%s" % landlord if landlord != "" else "", due_now, "rent")
	if player.home_id != str(place.id):   # Cave Abode rule 10: the old home is left (a residence returns to its holder)
		CaveAbode.leave(gd, player, db.get_record("places", player.home_id))
		GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	if not place.qi.has("residences"):
		place.qi["residences"] = {}
	var res: Dictionary = place.qi.residences.get(player.id, {})   # merged: the works' order and dormancy survive
	res["grade"] = grade
	res["own"] = buy
	res["rent"] = rent
	if buy:
		res.erase("rent_paid_season")
		res.erase("rent_paid_amount")
	else:
		res["rent_paid_season"] = s_now
		res["rent_paid_amount"] = paid_this_season + due_now
	res.erase("origin")
	place.qi.residences[player.id] = res
	player.home_id = str(place.id)
	CaveAbode.reconcile(gd, place.qi, player)
	sync_player()
	return {"ok": true, "lines": ["You %s a grade %d residence at %s%s; it is your home now." % ["buy" if buy else "rent", grade, place.name, (" for %d linh thạch" % price) if buy else (" for %d linh thạch a season" % rent)]]}


## Rule 33: a sect member lives at their seat in a residence of grade min(realm + 1, the seat's max grade), allocated
## by the sect, free (Sects #26 owns the allocation by rank).
func _sect_residence() -> void:
	if player.sect_id == "":
		return
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	var seat: Dictionary = db.get_record("places", str(sect.get("hq_place_id", "")))
	if seat.get("qi", {}).is_empty():
		return
	var grade: int = mini(player.realm_index + 1, CaveAbode.effective_max_grade(gd, db, seat))
	if not seat.qi.has("residences"):
		seat.qi["residences"] = {}
	var cur: Dictionary = seat.qi.residences.get(player.id, {})
	if cur.is_empty():
		seat.qi.residences[player.id] = {"grade": grade, "own": true, "rent": 0, "sect": true}
	elif bool(cur.get("origin", false)):   # a starting residence at the seat (an older save) becomes the sect's
		cur.erase("origin")
		cur["sect"] = true
		cur["grade"] = grade
		CaveAbode.reconcile(gd, seat.qi, player)
	elif bool(cur.get("sect", false)) and int(cur.grade) != grade:
		cur["grade"] = grade   # Cave Abode rule 9: merged, so the works' order and dormancy survive
		CaveAbode.reconcile(gd, seat.qi, player)


## Formula M: bills the season's rent of a rented residence; one unpaid season ends the lease.
## Skips billing when [code]rent_paid_season == season_index()[/code] (already paid upfront in [method take_residence]).
func _bill_residence() -> Array:
	var s_now: int = season_index()
	for p in db.all("places"):
		var res: Dictionary = p.get("qi", {}).get("residences", {}).get(player.id, {})
		if res.is_empty() or bool(res.get("own", false)):
			continue
		if int(res.get("rent_paid_season", -1)) == s_now:
			continue
		if player.linh_thach >= int(res.rent):
			var landlord: String = str(p.get("holder", ""))
			if int(res.rent) > 0:
				MoneyLedger.player_pay(db, player, "sect:%s" % landlord if landlord != "" else "", int(res.rent), "rent")
			res["rent_paid_season"] = s_now
			res["rent_paid_amount"] = int(res.rent)
			return []
		# Cave Abode: the home keeps a record, so its slots and ceiling hold: the rooms fall back to the free grade-1
		# terms of a starting residence (works over the slots go dormant, rule 9)
		p.qi.residences[player.id] = {"grade": 1, "own": true, "rent": 0, "origin": true,
			"order": res.get("order", []), "dormant": res.get("dormant", [])}
		var lines: Array = ["  You could not pay the rent at %s; you keep only a plain grade 1 room there." % p.name]
		lines.append_array(CaveAbode.reconcile(gd, p.qi, player))
		return lines
	return []


## Capability #21: once a year, travel instantly to any visited place.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func blink(dest_id: String) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if not player.has_capability(21):
		return {"ok": false, "lines": ["You hold no Blink Mark."]}
	if player.blink_year == year:
		return {"ok": false, "lines": ["The mark has not recovered this year."]}
	if not player.visited.has(dest_id):
		return {"ok": false, "lines": ["You have not been to %s." % dest_id]}
	player.blink_year = year
	player.location_id = dest_id
	Travel.relocate_owned_beasts(db, player)
	sync_player()
	if market != null:
		_ensure_market_and_pavilion(dest_id)
	return {"ok": true, "lines": ["You step through the mark to %s." % db.get_record("places", dest_id).get("name", dest_id)]}


## Luyện đan one recipe (or two atomically in the same season when holding Đạo Đồ capability #10).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func craft(recipe_id: String, extra_recipe_id: String = "") -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if extra_recipe_id != "":
		if not player.has_capability(10):
			return {"ok": false, "lines": ["A second furnace requires Đạo Đồ capability #10 (Đan Hỏa Phân Lô)."]}
		var rec1: Dictionary = gd.recipe(recipe_id)
		if rec1.is_empty():
			return {"ok": false, "lines": ["Unknown recipe '%s'." % recipe_id]}
		var rec2: Dictionary = gd.recipe(extra_recipe_id)
		if rec2.is_empty():
			return {"ok": false, "lines": ["Unknown recipe '%s'." % extra_recipe_id]}
		if player.skill_level(Alchemy.SKILL) + 1 < int(rec1.min_level):
			return {"ok": false, "lines": ["%s needs Đan Đạo level %d (you have %d; level 0 can attempt level-1 recipes)." % [rec1.name, int(rec1.min_level), player.skill_level(Alchemy.SKILL)]]}
		if player.skill_level(Alchemy.SKILL) + 1 < int(rec2.min_level):
			return {"ok": false, "lines": ["%s needs Đan Đạo level %d (you have %d; level 0 can attempt level-1 recipes)." % [rec2.name, int(rec2.min_level), player.skill_level(Alchemy.SKILL)]]}
		var plan1: Dictionary = alchemy.find_ingredients(player, rec1)
		if not plan1.ok:
			return {"ok": false, "lines": ["Missing for %s: %s" % [rec1.name, ", ".join(plan1.missing)]]}
		var reserved: Dictionary = {}
		for iid in plan1.items:
			reserved[iid] = true
		var plan2: Dictionary = alchemy.find_ingredients(player, rec2, reserved)
		if not plan2.ok:
			return {"ok": false, "lines": ["Missing for second furnace %s: %s" % [rec2.name, ", ".join(plan2.missing)]]}
		var total_fuel: int = alchemy.fuel(rec1) + alchemy.fuel(rec2)
		if player.linh_thach < total_fuel:
			return {"ok": false, "lines": ["Lighting both cauldrons costs %d linh thạch of fuel; you have %d." % [total_fuel, player.linh_thach]]}
	var r: Dictionary = alchemy.craft(player, sheet(), rng, recipe_id)
	if not r.ok:
		return {"ok": false, "lines": [r.message]}
	if bool(r.get("success", false)):
		_codex_note(Codex.BOOK_RECIPES, recipe_id, CodexStore.LEVEL_KNOWN)
		if quests != null and str(r.get("pill_id", "")) != "":
			quests.on_item_crafted(player, str(r.pill_id), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, recipe_id, CodexStore.LEVEL_SEEN)
	var lines: Array = [r.message]
	if extra_recipe_id != "":
		var r2: Dictionary = alchemy.craft(player, sheet(), rng, extra_recipe_id)
		if bool(r2.get("ok", false)):
			if bool(r2.get("success", false)):
				_codex_note(Codex.BOOK_RECIPES, extra_recipe_id, CodexStore.LEVEL_KNOWN)
				if quests != null and str(r2.get("pill_id", "")) != "":
					quests.on_item_crafted(player, str(r2.pill_id), season_index())
			else:
				_codex_note(Codex.BOOK_RECIPES, extra_recipe_id, CodexStore.LEVEL_SEEN)
			lines.append("Second furnace: " + str(r2.message))
		else:
			lines.append("Second furnace failed to start: " + str(r2.message))
	player.cap_used.erase("10_brew")
	var t: Dictionary = _pass_season("")
	lines.append_array(_news_lines(t.news))
	if t.died:
		lines.append_array(death_lines())
	return {"ok": true, "lines": lines}


func _normalize_refining_opts(opts: Dictionary) -> Dictionary:
	var out: Dictionary = opts.duplicate(true)
	if out.has("mats") and not out.has("materials"):
		var norm_mats: Array = []
		var raw_mats: Variant = out["mats"]
		if raw_mats is Array:
			for m in raw_mats as Array:
				if m is Dictionary:
					var md: Dictionary = m as Dictionary
					norm_mats.append({
						"id": str(md.get("id", md.get("item_id", ""))),
						"take": int(md.get("take", md.get("qty", 0))),
					})
		out["materials"] = norm_mats
	if out.has("bound_mode") and not out.has("bound"):
		var bm: Variant = out["bound_mode"]
		if bm is bool:
			out["bound"] = bool(bm)
		else:
			out["bound"] = str(bm).strip_edges().to_lower() in ["personal", "bound", "true", "1"]
	out["event_waiting"] = false
	out["pending_mercy"] = false
	out["season_time_used"] = season_time_used
	return out


func _guard_refining_event() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		return g
	if has_pending_event():
		return {
			"ok": false,
			"code": "event_waiting",
			"reason": "event_waiting",
			"lines": ["An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'." % str(pending_event.get("title", "event"))],
		}
	if has_pending_mercy():
		return {
			"ok": false,
			"code": "event_waiting",
			"reason": "event_waiting",
			"lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))],
		}
	return {"ok": true, "lines": []}


func _artifact_snapshot(item_id: String) -> Dictionary:
	var it: Dictionary = db.get_record("items", item_id) if (db != null and item_id != "") else {}
	if it.is_empty():
		return {}
	return {
		"tier": int(it.get("tier", 0)),
		"grade": int(it.get("grade", 0)),
		"attack": float(it.get("attack", 0.0)),
		"defense": float(it.get("defense", 0.0)),
		"value": int(items.value_of(it)),
		"bound": bool(it.get("bound", false)),
		"affixes": Array(it.get("affixes", [])).duplicate(true),
	}


func _is_item_required_by_active_quest(item_id: String, item: Dictionary) -> bool:
	if db == null or player == null or item_id == "":
		return false
	var named_id: String = str(item.get("named", ""))
	var active_qs: Array = quests.active_quests(player.id) if quests != null else db.find("quests", func(q):
		return str(q.get("owner_id", "")) == player.id and str(q.get("state", "")) in ["active", "orphaned"]
	)
	for raw_q in active_qs:
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q as Dictionary
		if str(q.get("item_id", "")) == item_id or str(q.get("unique_item_id", "")) == item_id or str(q.get("target_item_id", "")) == item_id:
			return true
		var slots_v: Variant = q.get("slots", null)
		if slots_v is Dictionary:
			for sv in (slots_v as Dictionary).values():
				if str(sv) == item_id:
					return true
		var stage_lists: Array = []
		var s1: Variant = q.get("stages", null)
		if s1 is Array:
			stage_lists.append(s1)
		var plan_v: Variant = q.get("plan", null)
		if plan_v is Dictionary:
			var s2: Variant = (plan_v as Dictionary).get("stages", null)
			if s2 is Array:
				stage_lists.append(s2)
		var done_n: int = maxi(0, int(q.get("stages_done", 0)))
		for sl in stage_lists:
			var arr: Array = sl as Array
			for idx in range(done_n, arr.size()):
				var st_v: Variant = arr[idx]
				if not (st_v is Dictionary):
					continue
				var st: Dictionary = st_v as Dictionary
				if str(st.get("item_id", "")) == item_id or str(st.get("unique_item_id", "")) == item_id or str(st.get("target_item_id", "")) == item_id:
					return true
				var ids_v: Variant = st.get("item_ids", null)
				if ids_v is Array and (ids_v as Array).has(item_id):
					return true
				if named_id != "" and str(st.get("named_id", "")) == named_id:
					return true
	return false


## Custom Artifact Forging (Luyện Chế Pháp Bảo, Rule 5): forges a custom pháp bảo of [param base_id]
## at [param tier] (-1 = own realm). Consumes 1 season (Group 3 focus >= 50%), routes fuel via
## [method MoneyLedger.player_pay] under [code]"burn_craft"[/code], and runs Step 9b via [method _pass_season].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func custom_forge(base_id: String, tier: int = -1, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var t: int = player.realm_index if tier < 0 else tier
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.custom_forge(player, sheet(), rng, base_id, t, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	if bool(r.success):
		_log("player_refined", {"a": player.id, "item": r.item_id})
		_codex_note(Codex.BOOK_RECIPES, base_id, CodexStore.LEVEL_KNOWN)
		var forged_it: Dictionary = db.get_record("items", str(r.item_id))
		_codex_note_item(forged_it)
		if int(forged_it.get("tier", t)) >= 4:
			_record_milestone("refined_t4_artifact")
		if quests != null and str(r.get("item_id", "")) != "":
			quests.on_item_crafted(player, str(r.item_id), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, base_id, CodexStore.LEVEL_SEEN)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	var new_lv: int = player.skill_level(refinery.skill())
	var outcome_kind: String = "cracked_billet"
	if bool(r.success):
		outcome_kind = "crit" if bool(r.get("crit", false)) else "success"
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": outcome_kind,
		"crit": bool(r.get("crit", false)),
		"item_id": str(r.get("item_id", "")),
		"grade": int(r.get("grade", -1)),
		"grade_pre_crit": int(r.get("grade_pre_crit", -1)),
		"element": str(r.get("element", "")),
		"origin_market": str(r.get("origin_market", "")),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel", 0)),
		"commission_fee": 0,
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": int(r.get("levels", 0)),
		"old_level": old_lv,
		"new_level": new_lv,
		"leveled_up": new_lv > old_lv,
		"natal_tick_delta": player.natal_seasons - natal_before,
	}


## Luyện khí: refines a pháp bảo of [param base_id] at [param tier] (-1 = own realm). One season.
## Alias for [method custom_forge] preserving 2-argument compatibility.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func refine(base_id: String, tier: int = -1, opts: Dictionary = {}) -> Dictionary:
	return custom_forge(base_id, tier, opts)


## Learns an owned [code]artifact_blueprint[/code] item (Rule 2, Rule 6, AC-AR-08).
## 0-season free action (allowed at < 50% focus; refused during [code]event_waiting[/code]/[code]pending_mercy[/code]).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func learn_blueprint(item_id: String) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var r: Dictionary = refinery.learn_blueprint(player, item_id, {
		"event_waiting": false,
		"pending_mercy": false,
		"codex": codex,
		"codex_store": codex_store,
		"cheated": cheated,
		"year": year,
	})
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"template": str(r.get("template", "")),
		"seasons": 0,
		"lines": [str(r.message)],
	}


## Repeatable Named-Item Forging (Đồ Phổ Luyện Bảo, Rule 6, AC-AR-08/09): forges known blueprint [param named_id]
## at [param tier] (-1 = own realm). Consumes 1 season, sets Bind-on-Forge ([code]bound: true[/code]), and routes fuel
## via [method MoneyLedger.player_pay] under [code]"burn_craft"[/code].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func named_forge(named_id: String, tier: int = -1, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var t: int = player.realm_index if tier < 0 else tier
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.named_forge(player, sheet(), rng, named_id, t, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	if bool(r.success):
		_log("player_refined", {"a": player.id, "item": r.item_id})
		_codex_note(Codex.BOOK_RECIPES, named_id, CodexStore.LEVEL_KNOWN)
		var named_forged_it: Dictionary = db.get_record("items", str(r.item_id))
		_codex_note_item(named_forged_it)
		if int(named_forged_it.get("tier", t)) >= 4:
			_record_milestone("refined_t4_artifact")
		if quests != null and str(r.get("item_id", "")) != "":
			quests.on_item_crafted(player, str(r.item_id), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, named_id, CodexStore.LEVEL_SEEN)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	var new_lv: int = player.skill_level(refinery.skill())
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "cracked_billet",
		"crit": false,
		"item_id": str(r.get("item_id", "")),
		"origin_market": str(r.get("origin_market", "")),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel", 0)),
		"commission_fee": 0,
		"v_struct": int(r.get("v_struct", 0)),
		"v_cat": int(r.get("v_cat", 0)),
		"rho": float(r.get("rho", 1.0)),
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": int(r.get("levels", 0)),
		"old_level": old_lv,
		"new_level": new_lv,
		"leveled_up": new_lv > old_lv,
		"natal_tick_delta": player.natal_seasons - natal_before,
	}


## Personal Tier Raising (Thăng Giai, Rule 7a, AC-AR-10): raises owned artifact [param item_id] by +1 tier.
## Consumes 1 season, sets permanent [code]bound: true[/code] on success, routes fuel under [code]"burn_craft"[/code],
## safe-fails cleanly, and refreshes ratings when an equipped artifact upgrades.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func tier_raise(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var before_snap: Dictionary = _artifact_snapshot(item_id)
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.tier_raise(player, sheet(), rng, item_id, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	if bool(r.success):
		_log("player_tier_raised", {"a": player.id, "item": item_id})
		var raised_it: Dictionary = db.get_record("items", item_id)
		_codex_note_item(raised_it)
		if int(raised_it.get("tier", r.get("to_tier", r.get("tier", 0)))) >= 4:
			_record_milestone("refined_t4_artifact")
	var after_snap: Dictionary = _artifact_snapshot(item_id)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if bool(r.success) and player.equipped.has(item_id) and not life_over:
		_sync_and_rate()
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	var new_lv: int = player.skill_level(refinery.skill())
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "safe_fail",
		"crit": false,
		"item_id": item_id,
		"from_tier": int(r.get("from_tier", 0)),
		"to_tier": int(r.get("to_tier", 0)),
		"tier": int(r.get("tier", 0)),
		"bound": bool(r.get("bound", false)),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel", 0)),
		"fuel_base": int(r.get("fuel_base", 0)),
		"commission_fee": 0,
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": int(r.get("levels", 0)),
		"xp_gained": float(r.get("xp_gained", 0.0)),
		"old_level": old_lv,
		"new_level": new_lv,
		"leveled_up": new_lv > old_lv,
		"natal_tick_delta": player.natal_seasons - natal_before,
		"diff": {"before": before_snap, "after": after_snap},
	}


## Master Refiner Commission Tier Raising (Rule 7b + W4, AC-AR-10, AC-AR-15): commissions resident seat master
## to raise owned artifact [param item_id] by +1 tier. Consumes 1 season, awards 0 XP, routes 1.0x fuel under
## [code]"burn_craft"[/code] and 0.5x fee under [code]"refining_commission"[/code] (or [code]"burn_craft"[/code]
## for unheld off-market / off-continent seats), and refreshes ratings when an equipped artifact upgrades.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func commission_tier_raise(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var natal_before: int = player.natal_seasons
	var before_snap: Dictionary = _artifact_snapshot(item_id)
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.commission_tier_raise(player, sheet(), rng, item_id, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	if bool(r.success):
		_log("player_commissioned_tier_raise", {"a": player.id, "item": item_id})
		var comm_it: Dictionary = db.get_record("items", item_id)
		_codex_note_item(comm_it)
		if int(comm_it.get("tier", r.get("to_tier", r.get("tier", 0)))) >= 4:
			_record_milestone("refined_t4_artifact")
	var after_snap: Dictionary = _artifact_snapshot(item_id)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if bool(r.success) and player.equipped.has(item_id) and not life_over:
		_sync_and_rate()
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "safe_fail",
		"crit": false,
		"item_id": item_id,
		"from_tier": int(r.get("from_tier", 0)),
		"to_tier": int(r.get("to_tier", 0)),
		"tier": int(r.get("tier", 0)),
		"bound": bool(r.get("bound", false)),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel_base", 0)),
		"fuel_base": int(r.get("fuel_base", 0)),
		"commission_fee": int(r.get("commission_fee", 0)),
		"fee_payee": str(r.get("fee_payee", "")),
		"fee_cause": str(r.get("fee_cause", "")),
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": 0,
		"xp_gained": 0.0,
		"old_level": player.skill_level(refinery.skill()),
		"new_level": player.skill_level(refinery.skill()),
		"leveled_up": false,
		"natal_tick_delta": player.natal_seasons - natal_before,
		"diff": {"before": before_snap, "after": after_snap},
	}


## Affix Tempering Mode A — Re-temper Affixes (Tôi Luyện, Rule 8, AC-AR-12).
## Consumes 1 season, routes fuel under [code]"burn_craft"[/code], preserves [code]bound[/code] & [code]origin_market[/code],
## safe-fails cleanly, and refreshes ratings when an equipped artifact changes.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func temper_affixes(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var before_snap: Dictionary = _artifact_snapshot(item_id)
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.temper_reroll(player, sheet(), rng, item_id, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	var after_snap: Dictionary = _artifact_snapshot(item_id)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if bool(r.success) and player.equipped.has(item_id) and not life_over:
		_sync_and_rate()
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	var new_lv: int = player.skill_level(refinery.skill())
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "safe_fail",
		"crit": false,
		"item_id": item_id,
		"tier": int(r.get("tier", 0)),
		"grade": int(r.get("grade", 0)),
		"bound": bool(r.get("bound", false)),
		"lock_index": int(r.get("lock_index", -1)),
		"lock_affix_id": str(r.get("lock_affix_id", "")),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel", 0)),
		"commission_fee": 0,
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": int(r.get("levels", 0)),
		"xp_gained": float(r.get("xp_gained", 0.0)),
		"old_level": old_lv,
		"new_level": new_lv,
		"leveled_up": new_lv > old_lv,
		"natal_tick_delta": player.natal_seasons - natal_before,
		"diff": {"before": before_snap, "after": after_snap},
	}


## Alias for [method temper_affixes].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func temper_reroll(item_id: String, opts: Dictionary = {}) -> Dictionary:
	return temper_affixes(item_id, opts)


## Affix Tempering Mode B — Elevate Grade (Đề Thăng Phẩm Giai, Rule 8, AC-AR-12).
## Consumes 1 season, sets permanent [code]bound: true[/code] on success, routes fuel under [code]"burn_craft"[/code],
## disables Khí vận crit, safe-fails cleanly, and refreshes ratings when an equipped artifact changes.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func elevate_grade(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var before_snap: Dictionary = _artifact_snapshot(item_id)
	var ropts: Dictionary = _normalize_refining_opts(opts)
	var r: Dictionary = refinery.temper_elevate(player, sheet(), rng, item_id, ropts)
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	var after_snap: Dictionary = _artifact_snapshot(item_id)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if bool(r.success) and player.equipped.has(item_id) and not life_over:
		_sync_and_rate()
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	var new_lv: int = player.skill_level(refinery.skill())
	return {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "safe_fail",
		"crit": false,
		"item_id": item_id,
		"tier": int(r.get("tier", 0)),
		"from_grade": int(r.get("from_grade", 0)),
		"to_grade": int(r.get("to_grade", 0)),
		"grade": int(r.get("grade", 0)),
		"bound": bool(r.get("bound", false)),
		"added_affix": Dictionary(r.get("added_affix", {})).duplicate(true),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel", 0)),
		"commission_fee": 0,
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": int(r.get("levels", 0)),
		"xp_gained": float(r.get("xp_gained", 0.0)),
		"old_level": old_lv,
		"new_level": new_lv,
		"leveled_up": new_lv > old_lv,
		"natal_tick_delta": player.natal_seasons - natal_before,
		"diff": {"before": before_snap, "after": after_snap},
	}


## Alias for [method elevate_grade].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func temper_elevate(item_id: String, opts: Dictionary = {}) -> Dictionary:
	return elevate_grade(item_id, opts)


## 0-season, 0-LT Discard / Relinquish action restricted strictly to [code]kind == "artifact" && bound == true[/code]
## (Artifact Refining Rule 7a, AC-AR-16). Refuses non-artifact/quest tokens, items referenced by an active quest stage
## ([code]"Required by active quest"[/code]), and [code]event_waiting[/code]/[code]pending_mercy[/code].
## Destroys the artifact on confirm (or records [code]destroyed_year[/code] for [code]unique_return_years = 50[/code]
## if unique) and resets the Natal bond with +0 heart_demon if attuned.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func discard_bound_artifact(item_id: String) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	if item_id == "":
		return {"ok": false, "code": "invalid_item", "reason": "invalid item id", "lines": ["No artifact specified."]}
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != player.id or item.has("destroyed_year"):
		return {"ok": false, "code": "invalid_item", "reason": "item is not owned", "lines": ["You do not own %s." % item_id]}
	if str(item.get("kind", "")) != "artifact":
		return {"ok": false, "code": "not_artifact", "reason": "only bound artifacts can be discarded", "lines": ["Cannot discard %s: only bound artifacts can be discarded." % str(item.get("name", item_id))]}
	if bool(item.get("quest_token", false)) or bool(item.get("is_quest_item", false)) or str(item.get("quest_id", "")) != "":
		return {"ok": false, "code": "quest_token", "reason": "quest tokens cannot be discarded", "lines": ["Cannot discard %s: quest tokens cannot be discarded." % str(item.get("name", item_id))]}
	if not bool(item.get("bound", false)):
		return {"ok": false, "code": "not_bound", "reason": "only bound artifacts can be discarded", "lines": ["Cannot discard %s: only bound artifacts can be discarded." % str(item.get("name", item_id))]}
	if _is_item_required_by_active_quest(item_id, item):
		return {"ok": false, "code": "active_quest_target", "reason": "Required by active quest", "lines": ["Cannot discard %s: Required by active quest." % str(item.get("name", item_id))]}

	var label: String = str(item.get("name", item_id))
	var was_equipped: bool = player.equipped.has(item_id)
	if was_equipped:
		player.equipped.erase(item_id)
		player.equip_slots.erase(item_id)
	var natal_reset: bool = false
	var prev_natal_seasons: int = 0
	if player.natal_item_id == item_id:
		var brk: Dictionary = Refinery.break_natal_bond(gd, player, false)
		natal_reset = bool(brk.broken)
		prev_natal_seasons = int(brk.previous_seasons)

	var named_id: String = str(item.get("named", ""))
	var is_uniq: bool = bool(item.get("unique", false)) or (named_id != "" and items.is_unique(named_id))
	var return_years: int = 0
	if is_uniq:
		return_years = int(gd.artifacts_file().get("named", {}).get("unique_return_years", 50))
		db.set_owner(item, "")
		item["destroyed_year"] = year
		db.put("items", item)
	else:
		db.remove("items", item_id)

	if was_equipped:
		_sync_and_rate()
	else:
		sync_player()
	_bump_state_revision()
	_log("player_discarded_artifact", {"a": player.id, "item": item_id})
	var msg: String = "Relinquished %s (0 linh thạch)." % label
	if natal_reset:
		msg += " Natal bond reset (lost %d seasons)." % prev_natal_seasons
	if is_uniq:
		msg += " This unique treasure may return to the world after %d years." % return_years
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"lt_gained": 0,
		"seasons": 0,
		"unique": is_uniq,
		"unique_return_years": return_years,
		"natal_reset": natal_reset,
		"previous_natal_seasons": prev_natal_seasons,
		"lines": [msg],
	}


func _guard_talisman_action(needs_season: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {
			"ok": false,
			"code": "life_ended",
			"reason": "life_ended",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Succession or ended life is read-only; talisman actions are locked."],
		}
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
	if needs_season:
		var fshare: float = InteractionRules.focus_yield_share(season_time_used)
		if fshare + 1e-6 < Talismans.FOCUS_TIME_REQUIRED:
			return {
				"ok": false,
				"code": "focus_low",
				"reason": "focus_low",
				"seasons_spent": 0,
				"events": [],
				"lines": ["Not enough season focus remaining (%.0f%%; requires >= 50%%)." % (fshare * 100.0)],
			}
	return {"ok": true, "code": "", "reason": "", "lines": []}


## Phù lục: draws one batch of talismans (1 season; requires >= 50% season focus and no pending
## blocker). Accepts either a structured Dictionary `{template_id, tier, material_ids, catalyst_id, ...}`
## or a legacy single `String` template id. Books ink via `MoneyLedger.player_pay(..., "burn_craft")`
## and emits a `talisman_drawn` event.
## Action. Returns {ok, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func draw_talisman(params: Variant) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(true)
	if not bool(g.ok):
		return g
	var template_id: String = ""
	var tier: int = -1
	var opts: Dictionary = {"season_time_used": season_time_used}
	if params is String:
		template_id = str(params)
	elif params is Dictionary:
		var pd: Dictionary = params as Dictionary
		template_id = str(pd.get("template_id", pd.get("talisman_id", "")))
		if pd.has("tier"):
			tier = int(pd["tier"])
			opts["tier"] = tier
		for k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids", "current_market", "altar_level_eff", "seat_hall_success"]:
			if pd.has(k):
				opts[k] = pd[k]
	else:
		return {"ok": false, "code": "invalid_params", "reason": "invalid draw_talisman params", "seasons_spent": 0, "events": [], "lines": ["Invalid talisman draw request."]}

	var ev_start: int = _events.size()
	var r: Dictionary = talismans.draw(player, sheet(), rng, template_id, tier, opts)
	if not bool(r.ok):
		return {
			"ok": false,
			"code": str(r.get("code", "")),
			"reason": str(r.get("reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.message)],
		}
	if bool(r.get("success", false)):
		_codex_note(Codex.BOOK_RECIPES, template_id, CodexStore.LEVEL_KNOWN)
		var out_id: String = str(r.get("item_id", ""))
		if quests != null and out_id != "":
			quests.on_item_crafted(player, out_id, season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, template_id, CodexStore.LEVEL_SEEN)
	_emit_event("talisman_drawn", {
		"template_id": template_id,
		"tier": int(r.get("tier", 0)),
		"success": bool(r.get("success", false)),
		"qty": int(r.get("qty", 0)),
		"item_id": str(r.get("item_id", "")),
		"origin_market": str(r.get("origin_market", "")),
		"ink": int(r.get("ink", 0)),
		"ink_net": int(r.get("ink_net", 0)),
		"ink_fail_refund": int(r.get("ink_fail_refund", 0)),
		"xp_gain": int(r.get("xp_gain", 0)),
		"levels": int(r.get("levels", 0)),
	})
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"success": bool(r.get("success", false)),
		"template_id": template_id,
		"tier": int(r.get("tier", 0)),
		"qty": int(r.get("qty", 0)),
		"item_id": str(r.get("item_id", "")),
		"origin_market": str(r.get("origin_market", "")),
		"ink": int(r.get("ink", 0)),
		"ink_net": int(r.get("ink_net", 0)),
		"ink_fail_refund": int(r.get("ink_fail_refund", 0)),
		"xp_gain": int(r.get("xp_gain", 0)),
		"levels": int(r.get("levels", 0)),
		"seasons_spent": 1,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Learns an owned `talisman_pattern` consumable (0 seasons; refused under Look-only lock when
## `pending_blocker().kind != "none"`). Records in `player.known_talisman_patterns` and `Codex`.
## Action. Returns {ok, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func learn_talisman_pattern(item_id: String) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = talismans.learn_pattern(player, item_id, {})
	if not bool(r.ok):
		return {
			"ok": false,
			"code": str(r.get("code", "")),
			"reason": str(r.get("reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.message)],
		}
	var pat_id: String = str(r.get("pattern_id", ""))
	_codex_note(Codex.BOOK_RECIPES, pat_id, CodexStore.LEVEL_KNOWN)
	_emit_event("talisman_pattern_learned", {
		"pattern_id": pat_id,
		"is_phu_bao_pattern": bool(r.get("is_phu_bao_pattern", false)),
	})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"pattern_id": pat_id,
		"is_phu_bao_pattern": bool(r.get("is_phu_bao_pattern", false)),
		"seasons": 0,
		"seasons_spent": 0,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.message)],
	}


## Resets all transient utility talisman toggles back to their defaults (Breakthrough `pha_canh`
## default ON on first pill attempt; Event Card & Travel departure toggles default OFF).
func _reset_utility_talisman_toggles() -> void:
	_breakthrough_pha_canh_override = null
	_event_talisman_toggles = {}
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	_fight_prep_talismans = {"offense_prep": {}, "defense_prep": {}, "phu_bao_armed": false}
	_fight_prep_choices = {}


## Resolves the effective Event Card utility toggles (`{than_hanh: bool, an_than: bool}`) for
## choice [param index] on the active pending event. Pure read-only helper.
func _effective_event_toggles_for(index: int) -> Dictionary:
	var use_th: bool = bool(_event_talisman_toggles.get("than_hanh", false))
	var use_at: bool = bool(_event_talisman_toggles.get("an_than", false))
	var by_ch: Variant = _event_talisman_toggles.get("by_choice", null)
	if by_ch is Dictionary and (by_ch as Dictionary).has(index):
		var cd: Dictionary = (by_ch as Dictionary)[index] as Dictionary
		if cd.has("than_hanh"):
			use_th = bool(cd["than_hanh"])
		if cd.has("an_than"):
			use_at = bool(cd["an_than"])
	return {"than_hanh": use_th, "an_than": use_at}


## Toggles an opt-in/opt-out utility talisman across Breakthrough (`pha_canh`), Event Card
## (`than_hanh` flee / `an_than` hide), and Travel (`suc_dia` / `an_than`) contexts (0 seasons,
## 0 RNG draws, 0 WorldDB mutations; Talismans #18 Rules 2, 5c, F7, AC-TL-10, AC-TL-11, AC-TL-14a).
## Enforces partitioned `Look-only lock`:
## - `context == "breakthrough"` & `context == "travel"` are REFUSED while `pending_blocker().kind != "none"`.
## - `context == "event"` is explicitly ALLOWED in-context while `pending_blocker().kind == "event"`.
## Action. Returns {ok, code, reason, context, template_id, on, events, lines}; a frontend calls it through run() (ADR-0006).
func toggle_utility_talisman(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {
			"ok": false,
			"code": "life_ended",
			"reason": "life_ended",
			"events": [],
			"lines": ["Succession or ended life is read-only; utility talisman toggles are locked."],
		}
	var ctx: String = str(params.get("context", "")).strip_edges().to_lower()
	var tpl: String = str(params.get("template_id", params.get("talisman_id", ""))).strip_edges()
	var on: bool = bool(params.get("on", true))
	var blk: Dictionary = pending_blocker()
	var blk_kind: String = str(blk.get("kind", "none"))
	var ev_start: int = _events.size()

	match ctx:
		"breakthrough":
			if blk_kind != "none":
				return {
					"ok": false,
					"code": "look_only_lock",
					"reason": blk_kind,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
				}
			if tpl != "pha_canh":
				return {
					"ok": false,
					"code": "invalid_talisman",
					"reason": "Only Realm-Breaking Talisman (pha_canh) applies to Breakthrough.",
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["Only Phá Cảnh Phù applies to Breakthrough."],
				}
			if on:
				if player.talisman_used:
					return {
						"ok": false,
						"code": "already_used_this_step",
						"reason": "A Realm-Breaking Talisman has already been used on this realm step.",
						"context": ctx,
						"template_id": tpl,
						"on": false,
						"events": [],
						"lines": ["A Phá Cảnh Phù has already been used on this realm step."],
					}
				if Talismans.owned_talisman_qty(db, player.id, "pha_canh") <= 0:
					return {
						"ok": false,
						"code": "none_held",
						"reason": "No Realm-Breaking Talisman (pha_canh) held.",
						"context": ctx,
						"template_id": tpl,
						"on": false,
						"events": [],
						"lines": ["No Phá Cảnh Phù held."],
					}
			_breakthrough_pha_canh_override = on
			_emit_event("utility_talisman_toggled", {"context": ctx, "template_id": tpl, "on": on})
			return {
				"ok": true,
				"code": "",
				"reason": "",
				"context": ctx,
				"template_id": tpl,
				"on": on,
				"events": _events.slice(ev_start).duplicate(true),
				"lines": ["Breakthrough Phá Cảnh Phù toggled %s." % ("ON" if on else "OFF")],
			}
		"event":
			if blk_kind == "mercy" or blk_kind == "perk_pick" or blk_kind == "life_over":
				return {
					"ok": false,
					"code": "look_only_lock",
					"reason": blk_kind,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
				}
			if not has_pending_event():
				return {
					"ok": false,
					"code": "no_pending_event",
					"reason": "No active Event Card is waiting.",
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["No active event is waiting."],
				}
			if tpl != "than_hanh" and tpl != "an_than":
				return {
					"ok": false,
					"code": "invalid_talisman",
					"reason": "Event Card toggles accept only than_hanh (flee) or an_than (hide).",
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["Only Thần Hành Phù or Ẩn Thân Phù may be toggled on an Event Card."],
				}
			var choices: Array = Array(pending_event.get("choices", []))
			var choice_idx: int = int(params.get("choice_index", -1))
			if choice_idx >= choices.size():
				return {
					"ok": false,
					"code": "invalid_choice",
					"reason": "choice_index %d out of range" % choice_idx,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["Invalid event choice index."],
				}
			if on:
				if choice_idx >= 0:
					var ch: Dictionary = choices[choice_idx] as Dictionary
					var chk: Dictionary = Dictionary(ch.get("check", {"type": "none"}))
					var lbl: String = str(ch.get("label", ""))
					var eligible: bool = (
						EventResolver.is_flee_check(chk, lbl)
						if tpl == "than_hanh"
						else EventResolver.is_hide_check(chk, lbl)
					)
					if not eligible:
						return {
							"ok": false,
							"code": "check_mismatch",
							"reason": "%s does not apply to this check." % tpl,
							"context": ctx,
							"template_id": tpl,
							"choice_index": choice_idx,
							"on": false,
							"events": [],
							"lines": ["%s does not apply to this event check." % tpl],
						}
				else:
					var any_eligible: bool = false
					for raw_c in choices:
						if raw_c is Dictionary:
							var cd: Dictionary = raw_c as Dictionary
							var chk: Dictionary = Dictionary(cd.get("check", {"type": "none"}))
							var lbl: String = str(cd.get("label", ""))
							if (tpl == "than_hanh" and EventResolver.is_flee_check(chk, lbl)) or (tpl == "an_than" and EventResolver.is_hide_check(chk, lbl)):
								any_eligible = true
								break
					if not any_eligible:
						return {
							"ok": false,
							"code": "check_mismatch",
							"reason": "%s has no matching check on the active Event Card." % tpl,
							"context": ctx,
							"template_id": tpl,
							"choice_index": -1,
							"on": false,
							"events": [],
							"lines": ["%s does not apply to any choice on this event." % tpl],
						}
				if Talismans.owned_talisman_qty(db, player.id, tpl) <= 0:
					return {
						"ok": false,
						"code": "none_held",
						"reason": "No %s held." % tpl,
						"context": ctx,
						"template_id": tpl,
						"choice_index": choice_idx,
						"on": false,
						"events": [],
						"lines": ["No %s held." % tpl],
					}
			if choice_idx >= 0:
				if not _event_talisman_toggles.has("by_choice") or not (_event_talisman_toggles["by_choice"] is Dictionary):
					_event_talisman_toggles["by_choice"] = {}
				var bc: Dictionary = _event_talisman_toggles["by_choice"] as Dictionary
				if not bc.has(choice_idx) or not (bc[choice_idx] is Dictionary):
					bc[choice_idx] = {}
				(bc[choice_idx] as Dictionary)[tpl] = on
			else:
				_event_talisman_toggles[tpl] = on
			_emit_event("utility_talisman_toggled", {"context": ctx, "template_id": tpl, "choice_index": choice_idx, "on": on})
			return {
				"ok": true,
				"code": "",
				"reason": "",
				"context": ctx,
				"template_id": tpl,
				"choice_index": choice_idx,
				"on": on,
				"events": _events.slice(ev_start).duplicate(true),
				"lines": ["Event Card %s toggled %s." % [tpl, "ON" if on else "OFF"]],
			}
		"travel":
			if blk_kind != "none":
				return {
					"ok": false,
					"code": "look_only_lock",
					"reason": blk_kind,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
				}
			if tpl != "suc_dia" and tpl != "an_than":
				return {
					"ok": false,
					"code": "invalid_talisman",
					"reason": "Travel departure toggles accept only suc_dia or an_than.",
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["Only Súc Địa Phù or Ẩn Thân Phù may be toggled on departure."],
				}
			if int(params.get("count", 1)) > 1:
				return {
					"ok": false,
					"code": "max_one_per_departure",
					"reason": "At most 1 %s may be armed per departure." % tpl,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["At most 1 %s may be armed per departure." % tpl],
				}
			var is_tp: bool = bool(params.get("is_teleport", false)) or str(params.get("how", params.get("mode", ""))) == "teleport"
			if tpl == "suc_dia" and on and is_tp:
				return {
					"ok": false,
					"code": "teleport_forbidden",
					"reason": "Earth-Shrinking Talisman (suc_dia) cannot be used on Teleport Array routes.",
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["Súc Địa Phù cannot be used on Teleport Arrays."],
				}
			if on and Talismans.owned_talisman_qty(db, player.id, tpl) <= 0:
				return {
					"ok": false,
					"code": "none_held",
					"reason": "No %s held." % tpl,
					"context": ctx,
					"template_id": tpl,
					"on": false,
					"events": [],
					"lines": ["No %s held." % tpl],
				}
			_travel_talisman_toggles["use_" + tpl] = on
			_emit_event("utility_talisman_toggled", {"context": ctx, "template_id": tpl, "on": on})
			return {
				"ok": true,
				"code": "",
				"reason": "",
				"context": ctx,
				"template_id": tpl,
				"on": on,
				"toggles": _travel_talisman_toggles.duplicate(true),
				"events": _events.slice(ev_start).duplicate(true),
				"lines": ["Travel %s toggled %s." % [tpl, "ON" if on else "OFF"]],
			}
		_:
			return {
				"ok": false,
				"code": "invalid_context",
				"reason": "Unknown utility talisman context '%s'." % ctx,
				"context": ctx,
				"template_id": tpl,
				"on": false,
				"events": [],
				"lines": ["Unknown utility talisman context."],
			}


## Slots or unslots a combat talisman or Phù Bảo in the player's Combat Pouch (0 seasons;
## refused under Look-only lock when `pending_blocker().kind != "none"`).
## [param params]: `{template_id?, tier?, item_id?, is_phu_bao?, unslot?, guard_spec?, free_slot?, blind_auto_arm?}`.
## Action. Returns {ok, code, reason, slot, events, lines}; a frontend calls it through run() (ADR-0006).
func slot_talisman(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var is_unslot: bool = bool(params.get("unslot", false))
	var item_id: String = str(params.get("item_id", "")).strip_edges()
	var tpl_id: String = str(params.get("template_id", params.get("template", ""))).strip_edges()
	var is_pb: bool = bool(params.get("is_phu_bao", false))
	if not is_pb and item_id != "":
		var rec_chk: Dictionary = db.get_record("items", item_id)
		if bool(rec_chk.get("is_phu_bao", false)):
			is_pb = true
		elif tpl_id == "" and str(rec_chk.get("kind", "")) == "talisman":
			tpl_id = str(rec_chk.get("template", ""))
	if is_unslot:
		if is_pb or str(params.get("slot_id", "")) == "phu_bao":
			var ur_pb: Dictionary = Talismans.unslot_phu_bao(player, "manual")
			if not bool(ur_pb.ok):
				return {"ok": false, "code": "not_slotted", "reason": "no Phù Bảo slotted", "events": [], "lines": ["No Phù Bảo is currently slotted."]}
			sync_player()
			_bump_state_revision()
			_emit_event("talisman_loadout_updated", {"action": "unslot", "is_phu_bao": true})
			return {"ok": true, "code": "", "reason": "", "slot": {}, "events": _events.slice(ev_start).duplicate(true), "lines": ["Unslotted Phù Bảo from Combat Pouch."]}
		var ur: Dictionary = Talismans.unslot_combat_talisman(player, tpl_id, "manual")
		if not bool(ur.ok):
			return {"ok": false, "code": "not_slotted", "reason": "talisman '%s' is not slotted" % tpl_id, "events": [], "lines": ["Talisman '%s' is not slotted." % tpl_id]}
		sync_player()
		_bump_state_revision()
		_emit_event("talisman_loadout_updated", {"action": "unslot", "template_id": tpl_id})
		return {"ok": true, "code": "", "reason": "", "slot": {}, "events": _events.slice(ev_start).duplicate(true), "lines": ["Unslotted %s from Combat Pouch." % tpl_id]}
	if is_pb:
		var pb_opts: Dictionary = {"lock_active": false}
		if params.has("guard_spec"):
			pb_opts["guard_spec"] = params["guard_spec"]
		if params.has("blind_auto_arm"):
			pb_opts["blind_auto_arm"] = bool(params["blind_auto_arm"])
		if params.has("free_slot"):
			pb_opts["free_slot"] = bool(params["free_slot"])
		var r_pb: Dictionary = Talismans.slot_phu_bao(db, player, item_id, pb_opts)
		if not bool(r_pb.ok):
			return {"ok": false, "code": "slot_refused", "reason": str(r_pb.get("reason", "")), "events": [], "lines": [str(r_pb.get("reason", "Cannot slot Phù Bảo."))]}
		sync_player()
		_bump_state_revision()
		_emit_event("talisman_loadout_updated", {"action": "slot", "is_phu_bao": true, "item_id": item_id})
		return {"ok": true, "code": "", "reason": "", "slot": Dictionary(r_pb.get("slot", {})).duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Slotted Phù Bảo in Combat Pouch."]}
	var tier_val: int = int(params.get("tier", -1))
	if tier_val < 0 and item_id != "":
		var rec_t: Dictionary = db.get_record("items", item_id)
		if not rec_t.is_empty():
			tier_val = int(rec_t.get("tier", 0))
	if tier_val < 0:
		tier_val = 0
	var sl_opts: Dictionary = {"lock_active": false}
	if params.has("guard_spec"):
		sl_opts["guard_spec"] = params["guard_spec"]
	if params.has("free_slot"):
		sl_opts["free_slot"] = bool(params["free_slot"])
	var r_sl: Dictionary = Talismans.slot_combat_talisman(db, player, gd, tpl_id, tier_val, sl_opts)
	if not bool(r_sl.ok):
		return {"ok": false, "code": "slot_refused", "reason": str(r_sl.get("reason", "")), "events": [], "lines": [str(r_sl.get("reason", "Cannot slot talisman."))]}
	sync_player()
	_bump_state_revision()
	_emit_event("talisman_loadout_updated", {"action": "slot", "template_id": tpl_id, "tier": tier_val})
	return {"ok": true, "code": "", "reason": "", "slot": Dictionary(r_sl.get("slot", {})).duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Slotted %s (T%d) in Combat Pouch." % [tpl_id, tier_val]]}


## Updates the firing guard predicate on a slotted combat talisman or slotted Phù Bảo (0 seasons;
## refused under Look-only lock when `pending_blocker().kind != "none"`).
## [param params]: `{slot_id?, template_id?, is_phu_bao?, guard_spec?: Array, guard_text?: String}`.
## Action. Returns {ok, code, reason, guard_spec, events, lines}; a frontend calls it through run() (ADR-0006).
func set_talisman_guard(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var new_guard: Array = []
	if params.has("guard_spec"):
		if not (params["guard_spec"] is Array):
			return {"ok": false, "code": "invalid_guard", "reason": "guard_spec must be an Array", "events": [], "lines": ["Invalid talisman guard specification."]}
		new_guard = (params["guard_spec"] as Array).duplicate(true)
	elif params.has("guard_text"):
		new_guard = Talismans.parse_default_guard(str(params["guard_text"]))
	else:
		return {"ok": false, "code": "invalid_guard", "reason": "missing guard_spec or guard_text", "events": [], "lines": ["Missing guard specification."]}
	var is_pb: bool = bool(params.get("is_phu_bao", false)) or str(params.get("slot_id", "")) == "phu_bao"
	if is_pb:
		if player.slotted_phu_bao.is_empty() or str(player.slotted_phu_bao.get("item_id", "")) == "":
			return {"ok": false, "code": "not_slotted", "reason": "no Phù Bảo slotted", "events": [], "lines": ["No Phù Bảo is currently slotted."]}
		player.slotted_phu_bao["guard_spec"] = new_guard.duplicate(true)
		sync_player()
		_bump_state_revision()
		_emit_event("talisman_loadout_updated", {"field": "guard_spec", "is_phu_bao": true})
		return {"ok": true, "code": "", "reason": "", "guard_spec": new_guard.duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Updated Phù Bảo guard condition."]}
	var target_tpl: String = str(params.get("template_id", params.get("slot_id", ""))).strip_edges()
	var found_idx: int = -1
	for i in player.slotted_talismans.size():
		if player.slotted_talismans[i] is Dictionary and str((player.slotted_talismans[i] as Dictionary).get("template", "")) == target_tpl:
			found_idx = i
			break
	if found_idx < 0:
		return {"ok": false, "code": "not_slotted", "reason": "talisman '%s' is not slotted" % target_tpl, "events": [], "lines": ["Talisman '%s' is not slotted." % target_tpl]}
	(player.slotted_talismans[found_idx] as Dictionary)["guard_spec"] = new_guard.duplicate(true)
	sync_player()
	_bump_state_revision()
	_emit_event("talisman_loadout_updated", {"field": "guard_spec", "template_id": target_tpl})
	return {"ok": true, "code": "", "reason": "", "guard_spec": new_guard.duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Updated guard condition for %s." % target_tpl]}


## Toggles persistent `blind_auto_arm` on the player's slotted Phù Bảo (0 seasons;
## refused under Look-only lock when `pending_blocker().kind != "none"`).
## Action. Returns {ok, code, reason, blind_auto_arm, events, lines}; a frontend calls it through run() (ADR-0006).
func set_phu_bao_blind_auto_arm(enabled_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var enabled: bool = bool(enabled_or_params.get("enabled", enabled_or_params.get("blind_auto_arm", true))) if enabled_or_params is Dictionary else bool(enabled_or_params)
	var ev_start: int = _events.size()
	var r: Dictionary = Talismans.set_phu_bao_blind_auto_arm(db, player, enabled, {"lock_active": false})
	if not bool(r.ok):
		return {"ok": false, "code": "not_slotted", "reason": str(r.get("reason", "")), "events": [], "lines": [str(r.get("reason", "No Phù Bảo slotted."))]}
	sync_player()
	_bump_state_revision()
	_emit_event("talisman_loadout_updated", {"field": "blind_auto_arm", "blind_auto_arm": enabled})
	return {"ok": true, "code": "", "reason": "", "blind_auto_arm": enabled, "events": _events.slice(ev_start).duplicate(true), "lines": ["Phù Bảo Blind-Fight Auto-Arm set to %s." % ("ON" if enabled else "OFF")]}


## Sets or clears an opt-in Fight-Start Preparation talisman (`offense_prep` / `defense_prep`) for the
## upcoming Foreseen or Ambush encounter / Heavenly Tribulation (0 seasons; explicitly ALLOWED in-context
## when `pending_blocker().kind == "event"`, refused on `life_over` / `perk_pick` / `mercy`).
## Action. Returns {ok, code, reason, prep, events, lines}; a frontend calls it through run() (ADR-0006).
func set_fight_prep_talisman(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {"ok": false, "code": "life_ended", "reason": "life_ended", "events": [], "lines": ["Succession or ended life is read-only."]}
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return {"ok": false, "code": "look_only_lock", "reason": bkind, "events": [], "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var slot_kind: String = str(params.get("kind", params.get("slot", ""))).strip_edges().to_lower()
	if slot_kind == "offense" or slot_kind == "prep_offense":
		slot_kind = "offense_prep"
	elif slot_kind == "defense" or slot_kind == "prep_defense":
		slot_kind = "defense_prep"
	if slot_kind != "offense_prep" and slot_kind != "defense_prep":
		return {"ok": false, "code": "invalid_kind", "reason": "kind must be offense_prep or defense_prep", "events": [], "lines": ["Invalid Fight Prep slot kind."]}
	var ev_start: int = _events.size()
	var item_id: String = str(params.get("item_id", "")).strip_edges()
	var tpl_id: String = str(params.get("template_id", params.get("template", ""))).strip_edges()
	var tier_val: int = int(params.get("tier", -1))
	if item_id != "":
		var rec: Dictionary = db.get_record("items", item_id)
		if rec.is_empty() or str(rec.get("owner_id", "")) != player.id:
			return {"ok": false, "code": "invalid_item", "reason": "prep talisman item not owned", "events": [], "lines": ["Fight Prep talisman not owned."]}
		if tpl_id == "":
			tpl_id = str(rec.get("template", ""))
		if tier_val < 0:
			tier_val = int(rec.get("tier", 0))
	var clear_slot: bool = (tpl_id == "" and item_id == "") or (params.has("on") and not bool(params["on"]))
	if clear_slot:
		_fight_prep_talismans[slot_kind] = {}
		tribulation_prep[slot_kind] = {}
		_bump_state_revision()
		_emit_event("fight_prep_updated", {"slot": slot_kind, "armed": false})
		return {"ok": true, "code": "", "reason": "", "prep": _fight_prep_talismans.duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Cleared %s." % slot_kind]}
	if tier_val < 0:
		tier_val = 0
	var has_shield: bool = bool(params.get("has_shield_ward", _player_has_slotted_shield_ward()))
	var test_prep: Dictionary = {
		"situation": str(params.get("situation", "foreseen")),
		slot_kind: {"template": tpl_id, "tier": tier_val},
	}
	var chk: Dictionary = Talismans.validate_fight_prep(db, player, gd, test_prep, has_shield)
	if not bool(chk.ok):
		return {"ok": false, "code": "prep_refused", "reason": str(chk.get("reason", "")), "events": [], "lines": [str(chk.get("reason", "Fight Prep selection refused."))]}
	var entry := {"template": tpl_id, "tier": tier_val, "item_id": item_id}
	_fight_prep_talismans[slot_kind] = entry
	tribulation_prep[slot_kind] = entry.duplicate(true)
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"slot": slot_kind, "template_id": tpl_id, "tier": tier_val, "armed": true})
	return {"ok": true, "code": "", "reason": "", "prep": _fight_prep_talismans.duplicate(true), "events": _events.slice(ev_start).duplicate(true), "lines": ["Armed %s (T%d) for Fight Preparation." % [tpl_id, tier_val]]}


## Sets the per-fight Phù Bảo Safety Latch (`SAFE` = false, `ARMED` = true) on Fight Preparation
## (0 seasons; explicitly ALLOWED in-context when `pending_blocker().kind == "event"`, refused on
## `life_over` / `perk_pick` / `mercy`).
## Action. Returns {ok, code, reason, armed, events, lines}; a frontend calls it through run() (ADR-0006).
func set_phu_bao_safety_latch(armed_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {"ok": false, "code": "life_ended", "reason": "life_ended", "events": [], "lines": ["Succession or ended life is read-only."]}
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return {"ok": false, "code": "look_only_lock", "reason": bkind, "events": [], "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var armed: bool = bool(armed_or_params.get("armed", armed_or_params.get("on", false))) if armed_or_params is Dictionary else bool(armed_or_params)
	var ev_start: int = _events.size()
	if armed:
		if player.slotted_phu_bao.is_empty() or str(player.slotted_phu_bao.get("item_id", "")) == "":
			return {"ok": false, "code": "no_phu_bao", "reason": "no Phù Bảo slotted", "events": [], "lines": ["No Phù Bảo is slotted to arm."]}
		var pb_it: Dictionary = db.get_record("items", str(player.slotted_phu_bao.get("item_id", "")))
		if pb_it.is_empty() or int(pb_it.get("charges", 0)) <= 0:
			return {"ok": false, "code": "no_charges", "reason": "slotted Phù Bảo has 0 charges remaining", "events": [], "lines": ["Slotted Phù Bảo has no charges left."]}
	_fight_prep_talismans["phu_bao_armed"] = armed
	tribulation_prep["phu_bao_armed"] = armed
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "phu_bao_armed", "armed": armed})
	return {"ok": true, "code": "", "reason": "", "armed": armed, "events": _events.slice(ev_start).duplicate(true), "lines": ["Phù Bảo Safety Latch set to %s." % ("ARMED" if armed else "SAFE")]}


## Builds the effective `fight_prep` Dictionary passed to `FighterCompiler.compile()` for [param situation]
## (`"foreseen"`, `"ambush"`, or `"blind"`), merging armed talismans, validated R8 preparation choices
## (`player.prep_choice_presets` overridden by `_fight_prep_choices`), `stored_jade_art`, and `si_chosen_tag`.
func _effective_fight_prep(situation: String = "foreseen") -> Dictionary:
	var out: Dictionary = _fight_prep_talismans.duplicate(true)
	if player == null or gd == null:
		return out
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var active_choices: Dictionary = effective_prep_choices(sit)
	if not active_choices.is_empty():
		out["prep_choices"] = active_choices
	if player.stored_jade_art != "":
		out["stored_jade_art"] = player.stored_jade_art
	if player.si_chosen_tag != "":
		out["si_chosen_tag"] = player.si_chosen_tag
	return out


## Resolves the active, validated R8 pre-fight preparation choices for [param situation]
## (`player.prep_choice_presets` overridden by transient `_fight_prep_choices`, clamped to unlocked specs).
## Pure read-only helper.
func effective_prep_choices(situation: String = "foreseen") -> Dictionary:
	var out: Dictionary = {}
	if player == null or gd == null:
		return out
	var sit: String = situation.strip_edges().to_lower()
	var specs: Array = DaoWay.available_prep_choices(player, gd, sit)
	for raw_spec in specs:
		var spec: Dictionary = raw_spec as Dictionary
		var sid: String = str(spec.get("id", ""))
		if sid == "":
			continue
		var has_override: bool = _fight_prep_choices.has(sid)
		var has_preset: bool = player.prep_choice_presets.has(sid)
		var candidate: Variant = _fight_prep_choices[sid] if has_override else (player.prep_choice_presets[sid] if has_preset else spec.get("default"))
		var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, candidate)
		if bool(chk.get("ok", false)):
			out[sid] = chk["value"]
		else:
			# E.g. Blind clamps ti_webs to 1 or preset exceeds reduced cap: clamp cleanly to spec bounds
			var mode_s: String = str(spec.get("mode", "single"))
			if mode_s == "int_range" and (candidate is int or candidate is float):
				out[sid] = clampi(int(candidate), int(spec.get("min", 0)), int(spec.get("max", 0)))
			elif mode_s == "multi" and candidate is Array:
				var trimmed: Array = (candidate as Array).slice(0, maxi(1, int(spec.get("max_picks", 1))))
				var chk2: Dictionary = DaoWay.validate_prep_choice_value(spec, trimmed)
				if bool(chk2.get("ok", false)):
					out[sid] = chk2["value"]
				else:
					out[sid] = spec.get("default", [])
			else:
				out[sid] = spec.get("default")
	return out


## Sets or clears a persistent R8 Pre-Fight Preparation Choice preset (`player.prep_choice_presets[source_id]`)
## and updates the active encounter choice override (0 seasons; allowed in-context when `pending_blocker().kind == "event"`).
## Pass `null` (or `""` on single-select) to clear the preset back to default.
## Action. Returns `{ok, code, reason, source_id, value, presets, events, lines}`; call through `run()` (ADR-0006).
func set_prep_choice_preset(source_id: String, choice_id: Variant) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {"ok": false, "code": "life_ended", "reason": "life_ended", "events": [], "lines": ["Succession or ended life is read-only."]}
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return {"ok": false, "code": "look_only_lock", "reason": bkind, "events": [], "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var sid: String = source_id.strip_edges()
	if sid == "":
		return {"ok": false, "code": "invalid_source", "reason": "source_id is required", "events": [], "lines": ["Preparation choice source is required."]}
	var spec: Dictionary = DaoWay.prep_choice_spec(player, gd, sid, "all")
	if spec.is_empty():
		return {"ok": false, "code": "prep_choice_locked", "reason": "Preparation choice '%s' is not unlocked." % sid, "events": [], "lines": ["Preparation choice '%s' is not unlocked." % sid]}
	var ev_start: int = _events.size()
	var mode_s: String = str(spec.get("mode", "single"))
	var should_clear: bool = (choice_id == null) or (mode_s == "single" and choice_id is String and (choice_id as String).strip_edges() == "")
	if should_clear:
		player.prep_choice_presets.erase(sid)
		_fight_prep_choices.erase(sid)
		sync_player()
		_bump_state_revision()
		_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "cleared": true})
		return {
			"ok": true, "code": "", "reason": "", "source_id": sid, "value": null,
			"presets": player.prep_choice_presets.duplicate(true),
			"events": _events.slice(ev_start).duplicate(true),
			"lines": ["Cleared preparation choice preset '%s'." % sid],
		}
	var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, choice_id)
	if not bool(chk.get("ok", false)):
		var err_r: String = str(chk.get("reason", "Invalid preparation choice value."))
		return {"ok": false, "code": "invalid_choice", "reason": err_r, "events": [], "lines": [err_r]}
	var norm_val: Variant = chk["value"]
	player.prep_choice_presets[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	_fight_prep_choices[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "value": norm_val})
	return {
		"ok": true, "code": "", "reason": "", "source_id": sid, "value": norm_val,
		"presets": player.prep_choice_presets.duplicate(true),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Set preparation choice '%s' = %s." % [sid, str(norm_val)]],
	}


## UI-friendly entry point for R8 Fight Preparation Choice updates: accepts either `(source_id, value)` or
## a single `{source_id, value, persist: bool = true}` Dictionary (matching `FightScreen.fight_prep_changed`).
## Action. Returns `{ok, code, reason, source_id, value, presets, events, lines}`; call through `run()` (ADR-0006).
func set_fight_prep_choice(source_id_or_params: Variant, value: Variant = null) -> Dictionary:
	var sid: String = ""
	var val: Variant = value
	var persist: bool = true
	if source_id_or_params is Dictionary:
		var p: Dictionary = source_id_or_params as Dictionary
		sid = str(p.get("source_id", p.get("id", ""))).strip_edges()
		val = p.get("value", p.get("choice_id", null))
		persist = bool(p.get("persist", true))
	else:
		sid = str(source_id_or_params).strip_edges()
	if persist:
		return set_prep_choice_preset(sid, val)
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	var spec: Dictionary = DaoWay.prep_choice_spec(player, gd, sid, "all")
	if spec.is_empty():
		return {"ok": false, "code": "prep_choice_locked", "reason": "Preparation choice '%s' is not unlocked." % sid, "events": [], "lines": ["Preparation choice '%s' is not unlocked." % sid]}
	var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, val)
	if not bool(chk.get("ok", false)):
		var err_r: String = str(chk.get("reason", "Invalid preparation choice value."))
		return {"ok": false, "code": "invalid_choice", "reason": err_r, "events": [], "lines": [err_r]}
	var ev_start: int = _events.size()
	var norm_val: Variant = chk["value"]
	_fight_prep_choices[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "value": norm_val})
	return {
		"ok": true, "code": "", "reason": "", "source_id": sid, "value": norm_val,
		"presets": player.prep_choice_presets.duplicate(true),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Set encounter preparation choice '%s' = %s." % [sid, str(norm_val)]],
	}


## Applies Advisor's conservative R8 preparation preset for [param situation_or_params] (`"foreseen"`, `"ambush"`,
## or `"blind"`) to both `_fight_prep_choices` and `player.prep_choice_presets`.
## Action. Returns `{ok, code, reason, situation, presets, applied, events, lines}`; call through `run()` (ADR-0006).
func apply_advisor_prep_preset(situation_or_params: Variant = "foreseen") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {"ok": false, "code": "life_ended", "reason": "life_ended", "events": [], "lines": ["Succession or ended life is read-only."]}
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return {"ok": false, "code": "look_only_lock", "reason": bkind, "events": [], "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var sit: String = str(situation_or_params.get("situation", "foreseen")) if situation_or_params is Dictionary else str(situation_or_params)
	sit = sit.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var rec: Dictionary = Advisor.recommend_prep_choices(player, gd, db, sit)
	var ev_start: int = _events.size()
	for sid in rec.keys():
		var v: Variant = rec[sid]
		var copy_v: Variant = v.duplicate(true) if v is Array else v
		player.prep_choice_presets[str(sid)] = copy_v
		_fight_prep_choices[str(sid)] = v.duplicate(true) if v is Array else v
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "advisor_preset", "situation": sit, "count": rec.size()})
	return {
		"ok": true, "code": "", "reason": "", "situation": sit,
		"presets": player.prep_choice_presets.duplicate(true),
		"applied": rec.duplicate(true),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Applied Advisor preparation preset (%d choice(s))." % rec.size()],
	}


## Sets or clears Si Đạo *Forget the Self* chosen tag (`player.si_chosen_tag`; R37).
## Allowed in-context during preparation; pass `""` to clear.
## Action. Returns `{ok, code, reason, tag, events, lines}`; call through `run()` (ADR-0006).
func set_si_chosen_tag(tag_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {"ok": false, "code": "life_ended", "reason": "life_ended", "events": [], "lines": ["Succession or ended life is read-only."]}
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return {"ok": false, "code": "look_only_lock", "reason": bkind, "events": [], "lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))]}
	var tag: String = str(tag_or_params.get("tag", "")) if tag_or_params is Dictionary else str(tag_or_params)
	tag = tag.strip_edges().to_lower()
	if tag != "" and not DaoWay.held_effects(player, gd).has("Forget the Self"):
		return {"ok": false, "code": "effect_not_held", "reason": "Requires Si Đạo node 'Forget the Self'.", "events": [], "lines": ["Requires Si Đạo node 'Forget the Self'."]}
	var ev_start: int = _events.size()
	player.si_chosen_tag = tag
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "si_chosen_tag", "tag": tag})
	return {
		"ok": true, "code": "", "reason": "", "tag": tag,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Set Si Đạo chosen tag to '%s'." % tag if tag != "" else "Cleared Si Đạo chosen tag."],
	}


func _player_has_slotted_shield_ward() -> bool:
	if player == null:
		return false
	for raw_st in player.slotted_talismans:
		if raw_st is Dictionary:
			var d: Dictionary = Talismans.def_of(gd, str((raw_st as Dictionary).get("template", "")))
			var aspec: Variant = d.get("art_spec", null)
			if aspec is Dictionary and float((aspec as Dictionary).get("s_tal", 0.0)) > 0.0:
				return true
	return false


## Pure-peek preview of an active Event Card choice [param index], reflecting armed opt-in
## `than_hanh` (`+20` `flee_score`) / `an_than` (`+25` `stealth`) toggles with 0 WorldDB mutations
## and 0 RNG draws (`ADR-0002`, `ADR-0006`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_event_choice(index: int, talisman_opts: Variant = null) -> Dictionary:
	if db == null or player == null or not has_pending_event():
		return {"ok": false, "code": "no_pending_event", "reason": "No active event is waiting."}
	var choices: Array = Array(pending_event.get("choices", []))
	if index < 0 or index >= choices.size():
		return {"ok": false, "code": "invalid_choice", "reason": "choice index out of range"}
	var ch: Dictionary = choices[index] as Dictionary
	var chk: Dictionary = Dictionary(ch.get("check", {"type": "none"}))
	var lbl: String = str(ch.get("label", ""))
	var ev_kind: String = EventResolver.evade_check_kind(chk, lbl)
	var toggles: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _effective_event_toggles_for(index)
	)
	var use_th: bool = bool(toggles.get("than_hanh", false)) and EventResolver.is_flee_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "than_hanh") > 0
	var use_at: bool = bool(toggles.get("an_than", false)) and EventResolver.is_hide_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "an_than") > 0
	var sh: StatSheet = sheet()
	var flee_bonus: float = 0.0
	var stealth_bonus: float = 0.0
	if use_th:
		flee_bonus = Talismans.event_utility_bonus(gd, "than_hanh")
		sh.add_mod("Phù lục: Thần Hành Phù", "flee_score", flee_bonus)
	if use_at:
		stealth_bonus = Talismans.event_utility_bonus(gd, "an_than")
		sh.add_mod("Phù lục: Ẩn Thân Phù", "stealth", stealth_bonus)
	var chance_val: float = 1.0
	var bd_dict: Dictionary = {}
	if str(chk.get("type", "none")) == "stat":
		var is_ev: bool = bool(chk.get("evade", false)) or ev_kind != ""
		var bd: Breakdown = resolver.stat_check_chance(player, sh, str(chk.stat), float(chk.difficulty), is_ev, ev_kind)
		chance_val = bd.total
		bd_dict = bd.to_dict()
	return {
		"ok": true,
		"choice_index": index,
		"evade_kind": ev_kind,
		"can_use_than_hanh": EventResolver.is_flee_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "than_hanh") > 0,
		"can_use_an_than": EventResolver.is_hide_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "an_than") > 0,
		"use_than_hanh": use_th,
		"use_an_than": use_at,
		"flee_bonus": flee_bonus,
		"stealth_bonus": stealth_bonus,
		"chance": chance_val,
		"breakdown": bd_dict,
	}


## Pure-peek preview for multi-season Phù Bảo sealing (Pillar 2, ADR-0006, talismans.md Rule 5d & F5).
## Read-only. Never changes the world, WorldDB, or rng.
func preview_seal_phu_bao(params: Dictionary) -> Dictionary:
	if db == null or player == null or talismans == null:
		return {"ok": false, "code": "no_game", "reason": "no game in progress"}
	var tier: int = int(params.get("tier", 2))
	var art_id: String = str(params.get("sealed_art_id", params.get("art_id", "")))
	var opts: Dictionary = {
		"look_only": str(pending_blocker().get("kind", "none")) != "none",
		"season_time_used": season_time_used,
	}
	for k in ["pattern_id", "material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids",
			"current_market", "art_def", "altar_level_eff", "seat_hall_success"]:
		if params.has(k):
			opts[k] = params[k]
	return talismans.preview_seal_phu_bao(player, sheet(), tier, art_id, opts)


## True when the player's current location is safe to begin closed-door seclusion or `retreat_until_ripe`
## (time-and-turn.md Rule 7 commitment guard #2: home abode/residence, settled town/city, or own sect seat;
## never open wilderness or inside a cycling secret realm).
## Read-only. Never changes the world (ADR-0006 decision 1).
func is_safe_seclusion_location() -> bool:
	if db == null or player == null or player.location_id == "":
		return false
	var place: Dictionary = db.get_record("places", player.location_id)
	if place.is_empty():
		return false
	if place.has("cycle") or str(place.get("kind", "")) == "secret_realm" or str(place.get("type", "")) == "bi_canh":
		return false
	if player.location_id == player.home_id and player.home_id != "":
		return true
	if MapWorks.settled(gd, place):
		return true
	var ptype: String = str(place.get("type", ""))
	if ptype != "" and Array(gd.session().get("home_place_types", [])).has(ptype):
		return true
	var pkind: String = str(place.get("kind", ""))
	if pkind in ["village", "town", "city", "market", "great_seat", "minor_seat", "sect_hall"]:
		return true
	if player.sect_id != "":
		var sect: Dictionary = db.get_record("sects", player.sect_id)
		if not sect.is_empty() and str(sect.get("hq_place_id", "")) == player.location_id:
			return true
	return false


## Deterministic read-only pre-flight check and confirm-dialog preview for `retreat_until_ripe(recipe_id)`
## (time-and-turn.md Rule 8, AC-TT-28). Performs 0 WorldDB writes and 0 session.rng draws.
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_retreat_until_ripe(recipe_id: String = "") -> Dictionary:
	return _analyze_retreat_until_ripe(recipe_id, true)


## One-click stepped "Retreat Until Ripe" action (time-and-turn.md Rule 8, OQ-TT-1 Option A, AC-TT-28).
## Drives `multi_begin("retreat_until_ripe", ...)` + `multi_step()` until ripe, cap_reached, or safety stop,
## with zero auto-harvesting. Pass `{"keep_paused": true}` to leave a paused stepped handle attached for
## manual `multi_continue()`.
## Action. Returns {ok, code, reason, stop_reason, done_reason, seasons_elapsed, years_elapsed, ripe_recipe_id, ripe_herbs, digest, lines};
## a frontend calls it through run() (ADR-0006).
func retreat_until_ripe(recipe_id: String = "", params: Dictionary = {}) -> Dictionary:
	var p: Dictionary = params.duplicate(true)
	p["recipe_id"] = recipe_id
	var beg: Dictionary = multi_begin("retreat_until_ripe", p)
	if not bool(beg.ok):
		return beg
	var keep_paused: bool = bool(params.get("keep_paused", false))
	var all_lines: Array = Array(beg.get("lines", [])).duplicate()
	var last: Dictionary = beg
	var safety_cap: int = maxi(1, int(_multi_run.get("cap_seasons", 200))) + 4
	var steps: int = 0
	while steps < safety_cap and not _multi_run.is_empty():
		last = multi_step()
		steps += 1
		if not bool(last.get("ok", false)):
			break
		if bool(last.get("done", false)) or bool(last.get("paused", false)):
			break
	for l in Array(last.get("lines", [])):
		all_lines.append(str(l))
	var digest: Dictionary = Dictionary(last.get("digest", {}))
	if bool(last.get("paused", false)) and not keep_paused and not _multi_run.is_empty():
		var end_res: Dictionary = multi_end({"replan_ratings": true})
		if digest.is_empty() and end_res.has("digest"):
			digest = Dictionary(end_res.get("digest", {}))
	last["lines"] = all_lines
	last["digest"] = digest
	return last


## Begins a stepped multi-season command (time-and-turn.md Rules 3, 7 & 8; ADR-0006; ADR-0014).
## Supports `kind == "seal_phu_bao"` and `kind == "retreat_until_ripe"`: validates all pre-flight gates
## (including focus >= 50% and Look-only lock), allocates one Formula I `_bulk_begin(planned_seasons)`
## rating budget, and initializes transient `_multi_run`.
## Action. Returns {ok, planned_seasons, preview, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func multi_begin(kind: String, params: Dictionary = {}) -> Dictionary:
	if kind == "retreat_until_ripe":
		return _multi_begin_retreat_until_ripe(params)
	if kind != "seal_phu_bao":
		return {
			"ok": false,
			"code": "unsupported_kind",
			"reason": "unsupported multi-season kind '%s'" % kind,
			"seasons_spent": 0,
			"events": [],
			"lines": ["Unsupported multi-season command '%s'." % kind],
		}
	var g: Dictionary = _guard_talisman_action(true)
	if not bool(g.ok):
		return g
	if not _multi_run.is_empty() or player.sealing_job != null:
		return {
			"ok": false,
			"code": "multi_already_active",
			"reason": "a multi-season job is already active",
			"seasons_spent": 0,
			"events": [],
			"lines": ["A multi-season job is already in progress."],
		}
	var tier: int = int(params.get("tier", 2))
	var art_id: String = str(params.get("sealed_art_id", params.get("art_id", "")))
	var opts: Dictionary = {"season_time_used": season_time_used}
	for k in ["pattern_id", "material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids",
			"current_market", "art_def", "altar_level_eff", "seat_hall_success"]:
		if params.has(k):
			opts[k] = params[k]

	var ev_start: int = _events.size()
	var r: Dictionary = talismans.begin_sealing(player, sheet(), tier, art_id, opts)
	if not bool(r.ok):
		return {
			"ok": false,
			"code": str(r.get("code", "")),
			"reason": str(r.get("reason", "")),
			"seasons_spent": 0,
			"events": [],
			"preview": Dictionary(r.get("preview", {})),
			"lines": [str(r.message)],
		}

	var planned: int = int((player.sealing_job as Dictionary).get("seasons_remaining", 2))
	_bulk_begin(planned)
	var sh_start: StatSheet = sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(player, gd, sh_start).total)
	var ls_warn_share: float = _lifespan_warn_share()
	var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - player.age) / ls_total <= ls_warn_share + 1e-9)
	var at_bn: bool = CultivationRules.at_bottleneck(player, gd)
	_multi_stop_latched = false
	_multi_run = {
		"kind": "seal_phu_bao",
		"planned_seasons": planned,
		"elapsed_seasons": 0,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"health_stop_armed": player.vitality >= 0.50,
		"lifespan_warn_armed": (not ls_warn_now) or (not bool(params.get("lifespan_warn_acknowledged", false))),
		"started_at_bottleneck": at_bn,
		"was_at_bottleneck": at_bn,
		"digest_event_ids": [],
		"current_market": str(params.get("current_market", "")),
	}
	_emit_event("sealing_started", {
		"tier": tier,
		"sealed_art_id": art_id,
		"sealed_element": str((player.sealing_job as Dictionary).get("sealed_element", "")),
		"pattern_id": str((player.sealing_job as Dictionary).get("pattern_id", "")),
		"seasons_remaining": planned,
		"reserved_ink": int((player.sealing_job as Dictionary).get("reserved_ink", 0)),
		"reserved_items": Array((player.sealing_job as Dictionary).get("reserved_items", [])).duplicate(),
	})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "seal_phu_bao",
		"planned_seasons": planned,
		"elapsed_seasons": 0,
		"seasons_spent": 0,
		"sealing_job": Character.normalize_sealing_job(player.sealing_job),
		"preview": Dictionary(r.get("preview", {})),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.message)],
	}


## Latches a player Stop request (Z5 Stop / Esc / gamepad B; hud.md:642-644) applied at the next
## season boundary of an active stepped multi-season command.
## Action.
func multi_latch_stop() -> void:
	_multi_stop_latched = true


## Advances an active stepped multi-season command by one season (time-and-turn.md Rules 7 & 8,
## talismans.md Rule 5d & States Table 1). Preserves Formula I `_bulk_left`/`_bulk_share` across steps.
## Action. Returns {ok, done, paused, stop_reason, done_reason, elapsed_seasons, planned_seasons, ...};
## a frontend calls it through run() (ADR-0006).
func multi_step(opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if not _multi_run.is_empty() and str(_multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_step_retreat_until_ripe(opts)
	if _multi_run.is_empty() or str(_multi_run.get("kind", "")) != "seal_phu_bao" or not (player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_multi_run",
			"reason": "no active stepped multi-season run",
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active stepped multi-season run."],
		}
	if bool(_multi_run.get("paused", false)):
		return {
			"ok": false,
			"code": "multi_paused",
			"reason": "stepped run is paused; call multi_continue() or multi_end()",
			"done": false,
			"paused": true,
			"stop_reason": str(_multi_run.get("stop_reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": ["Stepped sealing run is paused; continue or cancel first."],
		}
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"stop_reason": "blocking_event",
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
	if bool(opts.get("player_stop", false)):
		_multi_stop_latched = true

	var ev_start: int = _events.size()
	var job: Dictionary = player.sealing_job as Dictionary
	if bool(job.get("pending_resolution", false)):
		return _finish_sealing_step(ev_start, 0, [])

	var realm_before: int = player.realm_index
	var rem_before: int = int(job.get("seasons_remaining", 1))
	var p: Dictionary = _pass_season("")
	_multi_run["elapsed_seasons"] = int(_multi_run.get("elapsed_seasons", 0)) + 1
	var digest_ids: Array = Array(_multi_run.get("digest_event_ids", []))
	digest_ids.append_array(Array(p.get("news", [])))
	_multi_run["digest_event_ids"] = digest_ids
	var lines: Array = _news_lines(Array(p.get("news", [])))

	# Terminal death path: _end_life() already executed W1 root death-cleanup hook BEFORE purse/items settlement.
	if bool(p.get("died", false)) or life_over or not player.alive:
		var elapsed_d: int = int(_multi_run.get("elapsed_seasons", 0))
		var planned_d: int = int(_multi_run.get("planned_seasons", elapsed_d))
		_multi_run = {}
		_multi_stop_latched = false
		_bulk_end()
		lines.append_array(death_lines())
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "death",
			"done_reason": "death",
			"elapsed_seasons": elapsed_d,
			"planned_seasons": planned_d,
			"seasons_spent": 1,
			"sealing_job": null,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# Advance remaining count; on final tick (rem_before == 1), set seasons_remaining = 0 AND
	# pending_resolution = true strictly BEFORE boundary trigger checks (talismans.md Rule 5d, AC-TL-12b).
	var rem_after: int = maxi(0, rem_before - 1)
	job["seasons_remaining"] = rem_after
	if rem_after == 0:
		job["pending_resolution"] = true
	sync_player()

	# Drain mandatory queued events / due follow-ups at the season boundary (time-and-turn.md Rule 7).
	lines.append_array(_drain_seclusion_wakeups(opts))

	var bchk: Dictionary = _evaluate_multi_boundary_stops(realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	if stop_reason != "":
		_multi_run["paused"] = true
		_multi_run["stop_reason"] = stop_reason
		sync_player()
		_bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": stop_reason,
			"done_reason": "",
			"elapsed_seasons": int(_multi_run.get("elapsed_seasons", 0)),
			"planned_seasons": int(_multi_run.get("planned_seasons", 0)),
			"seasons_remaining": rem_after,
			"seasons_spent": 1,
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"sealing_job": Character.normalize_sealing_job(player.sealing_job),
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	if bool(job.get("pending_resolution", false)):
		return _finish_sealing_step(ev_start, 1, lines, bchk)

	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": int(_multi_run.get("elapsed_seasons", 0)),
		"planned_seasons": int(_multi_run.get("planned_seasons", 0)),
		"seasons_remaining": rem_after,
		"seasons_spent": 1,
		"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
		"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
		"sealing_job": Character.normalize_sealing_job(player.sealing_job),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Resumes a paused stepped multi-season run (`retreat_until_ripe` or `seal_phu_bao`) or a detached
## persisted `sealing_job` after reload (time-and-turn.md Rules 7 & 8, talismans.md Rule 5d).
## Preserves edge-trigger latches and never re-triggers closed-door Season-1 warm-up.
## Action. Returns {ok, done, paused, stop_reason, seasons_spent, ...}; a frontend calls it through run() (ADR-0006).
func multi_continue() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Resolve the pending decision before continuing."))],
		}
	if not _multi_run.is_empty() and str(_multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_continue_retreat_until_ripe()
	if not (player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_multi_run",
			"reason": "no paused multi-season job to continue",
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": ["No paused multi-season job to continue."],
		}
	var job: Dictionary = player.sealing_job as Dictionary
	var ev_start: int = _events.size()

	# Final-boundary resume (seasons_remaining == 0, pending_resolution == true): Drawn in 0 extra seasons!
	if bool(job.get("pending_resolution", false)):
		return _finish_sealing_step(ev_start, 0, [])

	var rem: int = int(job.get("seasons_remaining", 0))
	if rem <= 0:
		job["pending_resolution"] = true
		return _finish_sealing_step(ev_start, 0, [])

	if _multi_run.is_empty():
		var tier: int = clampi(int(job.get("tier", 2)), 2, 4)
		var total_planned: int = maxi(rem, talismans.phu_bao_seasons_for(tier))
		_bulk_begin(rem)
		var sh_now: StatSheet = sheet()
		var ls_total: float = maxf(0.0, CultivationRules.lifespan(player, gd, sh_now).total)
		var ls_warn_share: float = _lifespan_warn_share()
		var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - player.age) / ls_total <= ls_warn_share + 1e-9)
		var at_bn: bool = CultivationRules.at_bottleneck(player, gd)
		_multi_stop_latched = false
		_multi_run = {
			"kind": "seal_phu_bao",
			"planned_seasons": total_planned,
			"elapsed_seasons": maxi(0, total_planned - rem),
			"paused": false,
			"stop_reason": "",
			"done_reason": "",
			"health_stop_armed": player.vitality >= 0.50,
			"lifespan_warn_armed": not ls_warn_now,
			"started_at_bottleneck": at_bn,
			"was_at_bottleneck": at_bn,
			"digest_event_ids": [],
			"current_market": "",
		}
	else:
		_multi_run["paused"] = false
		_multi_run["stop_reason"] = ""
		_multi_stop_latched = false

	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": int(_multi_run.get("elapsed_seasons", 0)),
		"planned_seasons": int(_multi_run.get("planned_seasons", rem)),
		"seasons_remaining": rem,
		"seasons_spent": 0,
		"sealing_job": Character.normalize_sealing_job(player.sealing_job),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Resumed Phù Bảo sealing (%d season(s) remaining)." % rem],
	}


## Explicitly cancels an active Phù Bảo `sealing_job` (works whether `_multi_run` is attached OR
## detached after save/reload, including at `pending_resolution == true` BEFORE `Drawn`).
## Transitions to `Cancelled`: restores `reserved_ink` onto both `player.linh_thach` and
## `p_rec["linh_thach"]`, unflags & re-merges `reserved_items` by `stack_key`, clears `sealing_job = null`,
## burns `0` ink, and applies `0` `Sealing Exhaustion`.
## Action. Returns {ok, restored_ink, restored_items, seasons_spent: 0, lines, events};
## a frontend calls it through run() (ADR-0006).
func cancel_sealing_job(opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if bool(opts.get("enforce_look_only", false)):
		var blk: Dictionary = pending_blocker()
		if str(blk.get("kind", "none")) != "none":
			return {
				"ok": false,
				"code": "look_only_lock",
				"reason": str(blk.get("kind", "event")),
				"restored_ink": 0,
				"restored_items": [],
				"seasons_spent": 0,
				"events": [],
				"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
			}
	if not (player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active Phù Bảo sealing job to cancel."],
		}
	return multi_end({"cancel_sealing": true})


func _lifespan_warn_share() -> float:
	if gd != null and gd.registry != null and gd.registry.has_file("session_advisor"):
		return float(gd.file("session_advisor").get("lifespan_warn_share", 0.10))
	if gd != null:
		return float(gd.session().get("lifespan_warn_share", 0.10))
	return 0.10


func _drain_seclusion_wakeups(opts: Dictionary) -> Array:
	var lines: Array = []
	if life_over:
		return lines
	# Scheduled NPC follow-ups (e.g. overdue loan collection; Rule 7 commitment guard #3)
	if not has_pending_event() and not has_pending_mercy() and db != null and templates != null and validator != null:
		var fu: Dictionary = InteractionService.pop_due_followup(db, season_index())
		if not fu.is_empty():
			var fu_npc: Dictionary = db.get_record("people", str(fu.get("npc_id", "")))
			if not fu_npc.is_empty() and bool(fu_npc.get("alive", false)):
				var ctx: Dictionary = event_context()
				var raw_fu: Dictionary = templates.generate_for_npc(ctx, fu_npc, rng, str(fu.get("template_id", "")))
				if not raw_fu.is_empty():
					var norm_fu: Dictionary = validator.normalize(raw_fu, ctx, rng, str(raw_fu.source))
					if bool(norm_fu.ok):
						pending_event = norm_fu.event
						pending_meta = {"source": str(norm_fu.event.source), "warnings": norm_fu.warnings, "llm_error": ""}
						lines.append("*** EVENT: %s ***" % str(pending_event.get("title", "event")))
	# Mandatory queued events (no random pulse rolls in closed-door mode)
	if not has_pending_event() and not has_pending_mercy() and event_engine != null:
		var next_ev: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
		if not next_ev.is_empty():
			lines.append_array(_activate_engine_event(next_ev, {"queued": true}))
	if opts.has("boundary_event") and opts["boundary_event"] is Dictionary and not (opts["boundary_event"] as Dictionary).is_empty() and not has_pending_event():
		lines.append_array(_activate_engine_event((opts["boundary_event"] as Dictionary).duplicate(true), {"source": "boundary_trigger"}))
	return lines


func _evaluate_multi_boundary_stops(realm_before: int, opts: Dictionary) -> Dictionary:
	var stop_reason: String = ""
	var ls_triggered: bool = false
	var ls_reset: bool = false
	var sh_now: StatSheet = sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(player, gd, sh_now).total)
	var ls_warn_share: float = _lifespan_warn_share()
	var ls_warn: bool = (ls_total <= 0.0) or ((ls_total - player.age) / ls_total <= ls_warn_share + 1e-9)
	var was_bn: bool = bool(_multi_run.get("was_at_bottleneck", false))
	var now_bn: bool = CultivationRules.at_bottleneck(player, gd)
	var suppress_bn: bool = bool(_multi_run.get("suppress_bottleneck_stop", false)) and bool(_multi_run.get("started_at_bottleneck", false))
	_multi_run["was_at_bottleneck"] = now_bn

	# Re-arm hysteresis / edge-trigger latches when condition clears.
	if player.vitality >= 0.50:
		_multi_run["health_stop_armed"] = true
	if (not ls_warn) and not bool(_multi_run.get("lifespan_warn_armed", true)):
		_multi_run["lifespan_warn_armed"] = true
		ls_reset = true

	# Exact priority order (time-and-turn.md Rule 7, hud.md:636-644):
	# 1. death (handled before calling) -> 2. blocking_event -> 3. fight -> 4. breakthrough ->
	# 5. bottleneck (edge; suppressed when already at bottleneck in retreat_until_ripe) ->
	# 6. lifespan_warning (edge) -> 7. health_below_half (hysteresis) -> 8. player_stop.
	if has_pending_event() or has_pending_mercy() or not pending_perk_offer.is_empty() or has_pending_way_glimpse():
		stop_reason = "blocking_event"
	elif bool(opts.get("fight_triggered", false)):
		stop_reason = "fight"
	elif player.realm_index > realm_before or bool(opts.get("breakthrough_triggered", false)):
		stop_reason = "breakthrough"
	elif (not suppress_bn) and (not was_bn) and now_bn:
		stop_reason = "bottleneck"
	elif bool(_multi_run.get("lifespan_warn_armed", false)) and ls_warn:
		stop_reason = "lifespan_warning"
		_multi_run["lifespan_warn_armed"] = false
		ls_triggered = true
	elif bool(_multi_run.get("health_stop_armed", true)) and player.vitality < 0.50:
		stop_reason = "health_below_half"
		_multi_run["health_stop_armed"] = false
	elif _multi_stop_latched:
		stop_reason = "player_stop"
		_multi_stop_latched = false

	return {
		"stop_reason": stop_reason,
		"lifespan_warn_triggered": ls_triggered,
		"lifespan_warn_reset": ls_reset,
	}


# --- Stepped Retreat Until Ripe (time-and-turn.md Rule 8, AC-TT-28) -----------------

func _virtual_herb_pool_snapshot(sh: StatSheet) -> Array:
	var pool: Array = []
	if db == null or player == null or gd == null:
		return pool
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var h: float = maxf(0.0, CharacterRules.herb_growth(player, gd, sh).total)
	var home_place: Dictionary = db.get_record("places", player.home_id) if player.home_id != "" else {}
	var max_plots: int = field.plot_count(player, sh) if field != null else 0
	var has_sg: bool = h > 0.0 and BeastKeeper.has_spirit_garden(player, gd, sh, tree)
	var has_cap12: bool = player.has_capability(12)
	var cap12_rate: float = maxf(0.0, float(gd.capability(12).params.rate)) if has_cap12 else 0.0
	for it in db.items_of(player.id):
		if str(it.get("kind", "")) != "herb":
			continue
		var tpl: String = str(it.get("template", ""))
		var hdef: Dictionary = gd.herb(tpl)
		var p_idx: int = int(it.get("plot", -1))
		var delta_s: float = 0.0
		var sg_bonus: float = 0.0
		var source: String = "bag"
		if p_idx >= 0 and p_idx < max_plots:
			var fg: float = maxf(0.0, float(HerbFit.fit(gd, hdef, home_place).growth))
			delta_s = (1.0 / float(spy)) * h * fg
			if has_sg and fg > 0.0 and not bool(it.get("spirit_garden_applied", false)):
				sg_bonus = delta_s
			source = "plot"
		elif p_idx >= max_plots:
			delta_s = 0.0
			source = "frozen"
		elif has_cap12:
			delta_s = (1.0 / float(spy)) * h * cap12_rate
			source = "cap12_bag"
		var els: Array = ItemFactory.herb_elements(hdef) if not hdef.is_empty() else []
		pool.append({
			"id": str(it.get("id", "")),
			"template": tpl,
			"name": str(it.get("name", hdef.get("name", tpl))),
			"age": float(it.get("age", 0.0)),
			"plot": p_idx,
			"source": source,
			"delta_s": delta_s,
			"sg_bonus": sg_bonus,
			"elements": els,
			"el_count": els.size(),
		})
	return pool


static func _virtual_pool_satisfies(gd: GameData, recipe: Dictionary, pool: Array) -> Dictionary:
	var used: Dictionary = {}
	var chosen: Array = []
	var missing: Array = []
	var ings: Array = Array(recipe.get("ingredients", []))
	# Sort youngest first for deterministic Alchemy.find_ingredients parity on main herbs
	var sorted_pool: Array = pool.duplicate()
	sorted_pool.sort_custom(func(a, b):
		if not is_equal_approx(float(a.age), float(b.age)):
			return float(a.age) < float(b.age)
		return str(a.id) < str(b.id))
	for ing in ings:
		if not Alchemy.is_herb_entry(ing):
			continue
		var want_tpl: String = str(ing.herb)
		var min_a: float = float(ing.min_age)
		var qty: int = int(ing.qty)
		var got: int = 0
		for item in sorted_pool:
			if got >= qty:
				break
			if used.has(item.id) or str(item.template) != want_tpl or float(item.age) < min_a - 1e-9:
				continue
			used[item.id] = true
			chosen.append(item.id)
			got += 1
		if got < qty:
			missing.append("%s >= %.0f năm: %d of %d" % [str(gd.herb(want_tpl).get("name", want_tpl)), min_a, got, qty])
	for ing in ings:
		if Alchemy.is_herb_entry(ing):
			continue
		var el: String = str(ing.element)
		var need: float = float(ing.value)
		var cands: Array = []
		for item in sorted_pool:
			if used.has(item.id) or Advisor._is_main_herb_of(recipe, str(item.template)):
				continue
			if not (item.elements as Array).has(el):
				continue
			var v: float = Alchemy.value_at(gd, str(item.template), float(item.age))
			if v <= 0.0:
				continue
			cands.append({"id": item.id, "el_count": int(item.el_count), "value": v, "age": float(item.age)})
		cands.sort_custom(func(a, b):
			if int(a.el_count) != int(b.el_count):
				return int(a.el_count) < int(b.el_count)
			if not is_equal_approx(float(a.value), float(b.value)):
				return float(a.value) > float(b.value)
			return str(a.id) < str(b.id))
		var acc: float = 0.0
		for cand in cands:
			if acc >= need - 1e-9:
				break
			used[cand.id] = true
			chosen.append(cand.id)
			acc += float(cand.value)
		if acc < need - 1e-9:
			missing.append("%s %.0f needed, %.0f held" % [gd.element_name(el), need, acc])
	return {"ok": missing.is_empty(), "items": chosen, "missing": missing}


func _analyze_retreat_until_ripe(recipe_id: String, is_preview: bool) -> Dictionary:
	var fail := func(code: String, msg: String, missing: Array = []) -> Dictionary:
		return {
			"ok": false,
			"code": code,
			"reason": code,
			"missing": missing,
			"seasons_spent": 0,
			"events": [],
			"lines": [msg],
		}
	if db == null or player == null or gd == null:
		return fail.call("no_game", "No game in progress.")
	if not is_preview:
		var g: Dictionary = _guard(true)
		if not bool(g.ok):
			var gr: String = _guard_reason(g)
			return fail.call(gr, str(Array(g.get("lines", ["Cannot retreat now."]))[0]))
		if not _multi_run.is_empty() or player.sealing_job != null:
			return fail.call("multi_already_active", "A multi-season job is already in progress.")
	# 1. at_max_realm (ONLY when recipe_id == "")
	var recipe: Dictionary = {}
	if recipe_id == "":
		if CultivationRules.is_capped(player, gd) or player.realm_index >= gd.realms().size() - 1:
			return fail.call("at_max_realm", "You are already at the highest realm; pass an explicit recipe id to retreat for a non-breakthrough pill.")
		var tag: String = str(gd.realm(player.realm_index + 1).entry_requirement.item_tag)
		recipe = Advisor.recipe_for_tag(gd, tag)
		if recipe.is_empty():
			return fail.call("unknown_recipe", "No breakthrough pill recipe found for the next realm.")
	else:
		recipe = gd.recipe(recipe_id)
		if recipe.is_empty():
			return fail.call("unknown_recipe", "Unknown recipe '%s'." % recipe_id)
	# 2. unsafe_location
	if not is_safe_seclusion_location():
		return fail.call("unsafe_location", "You cannot enter closed-door seclusion here; return to your home, a settled town/city, or your sect seat.")
	# 3. insufficient_focus_time (Rule 7 commitment guard #4: focus_yield_share >= 0.50 -> season_time_used <= 0.50)
	var f_yield: float = InteractionRules.focus_yield_share(season_time_used)
	if f_yield < 0.50 - 1e-9:
		return fail.call("insufficient_focus_time", "Insufficient focus time left this season (%.0f%%; requires at least 50%%)." % (f_yield * 100.0))
	# 4a. Non-herb prerequisites (Alchemy mastery & non-breakthrough fuel)
	var missing_prereqs: Array = []
	if player.skill_level(Alchemy.SKILL) + 1 < int(recipe.get("min_level", 1)):
		missing_prereqs.append("Đan Đạo level %d required (you have %d)" % [int(recipe.min_level), player.skill_level(Alchemy.SKILL)])
	var fuel_lt: int = alchemy.fuel(recipe) if alchemy != null else 0
	if fuel_lt > player.linh_thach:
		missing_prereqs.append("Cauldron fuel requires %d LT (you have %d)" % [fuel_lt, player.linh_thach])
	if not missing_prereqs.is_empty():
		return fail.call("missing_non_growing_prereq", "Missing prerequisites: %s." % "; ".join(PackedStringArray(missing_prereqs)), missing_prereqs)

	var sh: StatSheet = sheet()
	var pool: Array = _virtual_herb_pool_snapshot(sh)

	# 5. already_ripe (scoped strictly to the requested recipe's virtual pool; never blocked by holding a prior pill!)
	var now_sat: Dictionary = _virtual_pool_satisfies(gd, recipe, pool)
	if bool(now_sat.ok):
		return fail.call("already_ripe", "Herbs for %s are already ripe in your field and inventory." % str(recipe.get("name", recipe.id)))

	# 6. zero_herb_growth
	var h: float = maxf(0.0, CharacterRules.herb_growth(player, gd, sh).total)
	if h <= 0.0:
		return fail.call("zero_herb_growth", "No herb can ripen at current growth (h = 0).")

	# 4b. Supply-reachability partition: recipe_ripe vs batch_ripe vs missing_non_growing_prereq vs zero_herb_growth
	var ings: Array = Array(recipe.get("ingredients", []))
	var batch_slots: Array = []
	var batch_item_ids: Array = []
	var batch_min_ages: Dictionary = {}
	var zero_fit_blocked: bool = false
	var reserved_check: Dictionary = {}

	for ing in ings:
		if not Alchemy.is_herb_entry(ing):
			continue
		var want_tpl: String = str(ing.herb)
		var min_a: float = float(ing.min_age)
		var qty: int = int(ing.qty)
		var n_qual_now: int = 0
		var aging_items: Array = []
		var n_stalled_planted: int = 0
		for item in pool:
			if str(item.template) != want_tpl:
				continue
			if float(item.age) >= min_a - 1e-9:
				n_qual_now += 1
				reserved_check[item.id] = true
			elif float(item.delta_s) > 0.0:
				aging_items.append(item)
				reserved_check[item.id] = true
			elif int(item.plot) >= 0:
				n_stalled_planted += 1
		if n_qual_now < qty:
			if aging_items.is_empty():
				if n_stalled_planted > 0:
					zero_fit_blocked = true
				else:
					missing_prereqs.append("No aging %s planted (need %d >= %.0fy, have %d ripe)" % [str(gd.herb(want_tpl).get("name", want_tpl)), qty, min_a, n_qual_now])
			elif n_qual_now + aging_items.size() < qty:
				batch_slots.append({
					"herb": want_tpl,
					"name": str(gd.herb(want_tpl).get("name", want_tpl)),
					"min_age": min_a,
					"qty": qty,
					"n_qual_now": n_qual_now,
					"n_aging": aging_items.size(),
				})
				for ai in aging_items:
					if not batch_item_ids.has(str(ai.id)):
						batch_item_ids.append(str(ai.id))
					batch_min_ages[str(ai.id)] = maxf(float(batch_min_ages.get(str(ai.id), 0.0)), min_a)

	for ing in ings:
		if Alchemy.is_herb_entry(ing):
			continue
		var el: String = str(ing.element)
		var need_v: float = float(ing.value)
		var cur_v: float = 0.0
		var has_aging_c: bool = false
		var has_stalled_c: bool = false
		for item in pool:
			if reserved_check.has(item.id) or Advisor._is_main_herb_of(recipe, str(item.template)):
				continue
			if not (item.elements as Array).has(el):
				continue
			cur_v += Alchemy.value_at(gd, str(item.template), float(item.age))
			if float(item.delta_s) > 0.0:
				has_aging_c = true
			elif int(item.plot) >= 0:
				has_stalled_c = true
		if cur_v < need_v - 1e-9:
			if not has_aging_c:
				if has_stalled_c:
					zero_fit_blocked = true
				else:
					missing_prereqs.append("No aging %s companion herb planted (need %.0f, have %.0f)" % [gd.element_name(el), need_v, cur_v])

	if not missing_prereqs.is_empty():
		return fail.call("missing_non_growing_prereq", "Missing growing herbs: %s." % "; ".join(PackedStringArray(missing_prereqs)), missing_prereqs)
	if zero_fit_blocked:
		return fail.call("zero_herb_growth", "Planted target herbs have zero growth rate at this home (fit_growth <= 0).")

	var target_mode: String = "batch_ripe" if not batch_slots.is_empty() else "recipe_ripe"

	# Deterministic season-by-season projection on a pure local copy of pool (0 DB writes, 0 RNG draws).
	var sim_pool: Array = pool.duplicate(true)
	var proj_k: int = 0
	var max_proj: int = 4000
	while proj_k < max_proj:
		proj_k += 1
		for item in sim_pool:
			if float(item.delta_s) > 0.0:
				var extra_sg: float = float(item.get("sg_bonus", 0.0)) if proj_k == 1 else 0.0
				item["age"] = float(item.age) + float(item.delta_s) + extra_sg
		if target_mode == "batch_ripe":
			var all_batch_ripe: bool = true
			for bid in batch_item_ids:
				var found: bool = false
				for item in sim_pool:
					if str(item.id) == str(bid):
						found = true
						if float(item.age) < float(batch_min_ages[bid]) - 1e-9:
							all_batch_ripe = false
						break
				if not found:
					all_batch_ripe = false
				if not all_batch_ripe:
					break
			if all_batch_ripe:
				break
		else:
			if bool(_virtual_pool_satisfies(gd, recipe, sim_pool).ok):
				break

	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var max_y: int = maxi(1, int(gd.session().closed_door.max_years))
	var cap_seasons: int = max_y * spy
	var inv_seasons: int = mini(proj_k, cap_seasons)
	var cap7_mult: float = clampf(float(gd.capability(7).params.age_mult), 1e-6, 1.0) if player.has_capability(7) else 1.0
	# Factor Season-1 warm-up (1.0x aging on season 1; cap7_mult from season 2+)
	var inv_life_years: float = (1.0 + float(maxi(0, inv_seasons - 1)) * cap7_mult) / float(spy) if inv_seasons >= 1 else 0.0
	var total_life_years: float = (1.0 + float(maxi(0, proj_k - 1)) * cap7_mult) / float(spy) if proj_k >= 1 else 0.0
	var l_cap: float = maxf(0.0, CultivationRules.lifespan(player, gd, sh).total)
	var age_end: float = player.age + inv_life_years
	var fatal_year: int = -1
	if player.age + total_life_years >= l_cap:
		var rem_y: float = maxf(0.0, l_cap - player.age)
		fatal_year = year + int(ceil(rem_y))
	var ripe_herbs_preview: Array = []
	for item in sim_pool:
		if float(item.delta_s) > 0.0:
			ripe_herbs_preview.append({
				"id": str(item.id),
				"template": str(item.template),
				"name": str(item.name),
				"plot": int(item.plot),
				"source": str(item.source),
				"projected_age": float(item.age),
			})
	var chunk_note: String = ""
	if proj_k > cap_seasons:
		chunk_note = "Runs up to %d seasons (%d years) per stretch; Continue resumes without re-triggering Season-1 warm-up." % [cap_seasons, max_y]
	var batch_note: String = ""
	if target_mode == "batch_ripe" and not batch_slots.is_empty():
		var bs: Dictionary = batch_slots[0]
		batch_note = "%d/%d %s ripe in %d seasons — harvest & replant final wave." % [int(bs.n_qual_now) + int(bs.n_aging), int(bs.qty), str(bs.name), proj_k]

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"recipe_id": str(recipe.id),
		"recipe_name": str(recipe.get("name", recipe.id)),
		"target_mode": target_mode,
		"projected_seasons_total": proj_k,
		"invocation_seasons": inv_seasons,
		"cap_seasons": cap_seasons,
		"seasons": inv_seasons,
		"lifespan_years": inv_life_years,
		"total_lifespan_years": total_life_years,
		"age_end": age_end,
		"fatal_year": fatal_year,
		"risk_band": "can_kill" if fatal_year >= 0 else "none",
		"can_kill": fatal_year >= 0,
		"ripe_herbs": ripe_herbs_preview,
		"batch_slots": batch_slots,
		"batch_item_ids": batch_item_ids,
		"batch_min_ages": batch_min_ages,
		"batch_note": batch_note,
		"chunk_note": chunk_note,
		"stops": ["death", "blocking_event", "fight", "breakthrough", "lifespan_warning", "health_below_half", "player_stop"],
		"lines": [],
	}


func _multi_begin_retreat_until_ripe(params: Dictionary) -> Dictionary:
	var recipe_id: String = str(params.get("recipe_id", ""))
	var analysis: Dictionary = _analyze_retreat_until_ripe(recipe_id, false)
	if not bool(analysis.ok):
		return analysis
	var inv_seasons: int = int(analysis.invocation_seasons)
	var proj_total: int = int(analysis.projected_seasons_total)
	var cap_seasons: int = int(analysis.cap_seasons)
	_bulk_begin(inv_seasons)
	var sh_start: StatSheet = sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(player, gd, sh_start).total)
	var ls_warn_share: float = _lifespan_warn_share()
	var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - player.age) / ls_total <= ls_warn_share + 1e-9)
	var at_bn: bool = CultivationRules.at_bottleneck(player, gd)
	_multi_stop_latched = false
	_multi_run = {
		"kind": "retreat_until_ripe",
		"recipe_id": str(analysis.recipe_id),
		"recipe_name": str(analysis.recipe_name),
		"target_mode": str(analysis.target_mode),
		"batch_item_ids": Array(analysis.batch_item_ids).duplicate(),
		"batch_min_ages": Dictionary(analysis.batch_min_ages).duplicate(true),
		"planned_seasons": inv_seasons,
		"projected_seasons_total": proj_total,
		"cap_seasons": cap_seasons,
		"elapsed_seasons": 0,
		"chunk_elapsed": 0,
		"start_age": player.age,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"health_stop_armed": player.vitality >= 0.50,
		"lifespan_warn_armed": (not ls_warn_now) or (not bool(params.get("lifespan_warn_acknowledged", false))),
		"started_at_bottleneck": at_bn,
		"was_at_bottleneck": at_bn,
		"suppress_bottleneck_stop": true,
		"digest_event_ids": [],
	}
	_bump_state_revision()
	var intro: String = "Entering closed-door retreat until %s is ripe (%d season(s) projected%s)." % [
		str(analysis.recipe_name),
		proj_total,
		("; chunk cap %d" % cap_seasons) if proj_total > cap_seasons else "",
	]
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "retreat_until_ripe",
		"recipe_id": str(analysis.recipe_id),
		"target_mode": str(analysis.target_mode),
		"planned_seasons": inv_seasons,
		"projected_seasons_total": proj_total,
		"invocation_seasons": inv_seasons,
		"elapsed_seasons": 0,
		"seasons_spent": 0,
		"preview": analysis.duplicate(true),
		"events": [],
		"lines": [intro],
	}


func _check_retreat_ripe_status() -> Dictionary:
	var rid: String = str(_multi_run.get("recipe_id", ""))
	var recipe: Dictionary = gd.recipe(rid)
	if recipe.is_empty():
		return {"done_reason": "", "ripe_herbs": []}
	var sh: StatSheet = sheet()
	var pool: Array = _virtual_herb_pool_snapshot(sh)
	var sat: Dictionary = _virtual_pool_satisfies(gd, recipe, pool)
	if bool(sat.ok):
		var chosen_set: Dictionary = {}
		for cid in Array(sat.items):
			chosen_set[str(cid)] = true
		var ripe_h: Array = []
		for item in pool:
			if chosen_set.has(str(item.id)):
				ripe_h.append({"id": str(item.id), "template": str(item.template), "name": str(item.name), "plot": int(item.plot), "age": float(item.age), "source": str(item.source)})
		return {"done_reason": "recipe_ripe", "ripe_herbs": ripe_h}
	if str(_multi_run.get("target_mode", "")) == "batch_ripe":
		var bids: Array = Array(_multi_run.get("batch_item_ids", []))
		var bmins: Dictionary = Dictionary(_multi_run.get("batch_min_ages", {}))
		if not bids.is_empty():
			var all_ripe: bool = true
			var ripe_h: Array = []
			for bid in bids:
				var it_rec: Dictionary = db.get_record("items", str(bid))
				if it_rec.is_empty() or str(it_rec.get("owner_id", "")) != player.id:
					continue
				var age_v: float = float(it_rec.get("age", 0.0))
				if age_v < float(bmins.get(str(bid), 0.0)) - 1e-9:
					all_ripe = false
					break
				ripe_h.append({
					"id": str(bid),
					"template": str(it_rec.get("template", "")),
					"name": str(it_rec.get("name", "")),
					"plot": int(it_rec.get("plot", -1)),
					"age": age_v,
				})
			if all_ripe and not ripe_h.is_empty():
				return {"done_reason": "batch_ripe", "ripe_herbs": ripe_h}
	return {"done_reason": "", "ripe_herbs": []}


func _multi_step_retreat_until_ripe(opts: Dictionary) -> Dictionary:
	if bool(_multi_run.get("paused", false)):
		return {
			"ok": false,
			"code": "multi_paused",
			"reason": "stepped retreat is paused; call multi_continue() or multi_end()",
			"done": false,
			"paused": true,
			"stop_reason": str(_multi_run.get("stop_reason", "")),
			"done_reason": str(_multi_run.get("done_reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": ["Stepped retreat is paused; continue or end first."],
		}
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"stop_reason": "blocking_event",
			"done_reason": "",
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
	if bool(opts.get("player_stop", false)):
		_multi_stop_latched = true

	var ev_start: int = _events.size()
	var realm_before: int = player.realm_index
	var elapsed_before: int = int(_multi_run.get("elapsed_seasons", 0))
	var chunk_elapsed_before: int = int(_multi_run.get("chunk_elapsed", 0))
	var cap_seasons: int = int(_multi_run.get("cap_seasons", 200))
	var is_warmup: bool = (elapsed_before == 0)

	# Formula I mid-retreat debuff overshoot protection: on or past the final planned season of a chunk
	# (`_bulk_left <= 1`, since `_pass_season` decrements `_bulk_left` before `_start_ratings()`),
	# arm `_bulk_overshoot = true` so internal overshoot seasons plan `budget = 0` (keeping total internal
	# fights `<= season_fight_budget`); if this season completes the run, lines below cancel the 0-budget
	# batch and replan the idle batch at full `season_fight_budget`.
	if ratings_on() and _bulk_left <= 1 and chunk_elapsed_before < cap_seasons:
		_bulk_overshoot = true

	var p: Dictionary = _pass_season("closed_door", -1.0, is_warmup)
	var elapsed_now: int = elapsed_before + 1
	var chunk_elapsed_now: int = chunk_elapsed_before + 1
	_multi_run["elapsed_seasons"] = elapsed_now
	_multi_run["chunk_elapsed"] = chunk_elapsed_now
	var digest_ids: Array = Array(_multi_run.get("digest_event_ids", []))
	digest_ids.append_array(Array(p.get("news", [])))
	_multi_run["digest_event_ids"] = digest_ids
	var lines: Array = _news_lines(Array(p.get("news", [])))

	# 1. Terminal death check
	if bool(p.get("died", false)) or life_over or not player.alive:
		var start_age_d: float = float(_multi_run.get("start_age", player.age))
		var planned_d: int = int(_multi_run.get("planned_seasons", elapsed_now))
		var rid_d: String = str(_multi_run.get("recipe_id", ""))
		var digest_d: Dictionary = _compile_seclusion_digest(digest_ids) if elapsed_now >= 2 else {}
		_multi_run = {}
		_multi_stop_latched = false
		_bulk_end()
		lines.append_array(death_lines())
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "death",
			"done_reason": "death",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": player.age - start_age_d,
			"planned_seasons": planned_d,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_d,
			"ripe_herbs": [],
			"lifespan_warn_triggered": false,
			"lifespan_warn_reset": false,
			"digest": digest_d,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# Drain mandatory queued events / due follow-ups (no random pulses in closed-door)
	lines.append_array(_drain_seclusion_wakeups(opts))

	# 2-8. Boundary safety stops in exact hud.md priority order
	var bchk: Dictionary = _evaluate_multi_boundary_stops(realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	var start_age: float = float(_multi_run.get("start_age", player.age))
	var planned_now: int = int(_multi_run.get("planned_seasons", elapsed_now))
	var rid_now: String = str(_multi_run.get("recipe_id", ""))
	if stop_reason != "":
		_multi_run["paused"] = true
		_multi_run["stop_reason"] = stop_reason
		var digest_p: Dictionary = _compile_seclusion_digest(digest_ids) if elapsed_now >= 2 else {}
		lines.append("Retreat paused (%s) after %d season(s)." % [stop_reason, elapsed_now])
		if not digest_p.is_empty():
			lines.append_array(Array(digest_p.get("lines", [])))
		sync_player()
		_bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": stop_reason,
			"done_reason": "",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": [],
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_p,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# 9a. Ripe / batch_ripe completion (zero auto-harvest!)
	var ripe_chk: Dictionary = _check_retreat_ripe_status()
	var done_reason: String = str(ripe_chk.done_reason)
	if done_reason != "":
		var digest_done: Dictionary = _compile_seclusion_digest(digest_ids) if elapsed_now >= 2 else {}
		var had_bulk: bool = (_bulk_left > 0) or _bulk_overshoot
		_multi_run = {}
		_multi_stop_latched = false
		if had_bulk and _rating_batch != null and not life_over and ratings_on():
			_rating_batch.cancel()
			_rating_batch.finish()
			_rating_batch = null
			_bulk_end()
			_start_ratings()
		else:
			_bulk_end()
		lines.append("Retreat finished (%s) after %d season(s); herbs remain in plots ready to harvest." % [done_reason, elapsed_now])
		if not digest_done.is_empty():
			lines.append_array(Array(digest_done.get("lines", [])))
		_bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "done",
			"done_reason": done_reason,
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": Array(ripe_chk.ripe_herbs).duplicate(true),
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_done,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# 9b. Per-invocation chunk cap (K > 200 -> pause at cap_reached; Continue resumes without Season-1 warm-up!)
	if chunk_elapsed_now >= cap_seasons:
		var digest_cap: Dictionary = _compile_seclusion_digest(digest_ids) if elapsed_now >= 2 else {}
		_multi_run["paused"] = true
		_multi_run["stop_reason"] = "done"
		_multi_run["done_reason"] = "cap_reached"
		var had_bulk_cap: bool = (_bulk_left > 0) or _bulk_overshoot
		if had_bulk_cap and _rating_batch != null and not life_over and ratings_on():
			_rating_batch.cancel()
			_rating_batch.finish()
			_rating_batch = null
			_bulk_end()
			_start_ratings()
		else:
			_bulk_end()
		lines.append("Seclusion chunk cap reached (%d seasons); press Continue to resume waiting." % cap_seasons)
		if not digest_cap.is_empty():
			lines.append_array(Array(digest_cap.get("lines", [])))
		_bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": "done",
			"done_reason": "cap_reached",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": [],
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_cap,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": elapsed_now,
		"seasons_elapsed": elapsed_now,
		"years_elapsed": player.age - start_age,
		"planned_seasons": planned_now,
		"seasons_spent": 1,
		"ripe_recipe_id": rid_now,
		"ripe_herbs": [],
		"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
		"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
		"digest": {},
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


func _multi_continue_retreat_until_ripe() -> Dictionary:
	var rid: String = str(_multi_run.get("recipe_id", ""))
	var elapsed_now: int = int(_multi_run.get("elapsed_seasons", 0))
	var start_age: float = float(_multi_run.get("start_age", player.age))
	# If herbs already became ripe on the paused boundary, finish cleanly in 0 extra seasons.
	var ripe_chk: Dictionary = _check_retreat_ripe_status()
	if str(ripe_chk.done_reason) != "":
		var digest_done: Dictionary = _compile_seclusion_digest(Array(_multi_run.get("digest_event_ids", []))) if elapsed_now >= 2 else {}
		var had_bulk: bool = (_bulk_left > 0) or _bulk_overshoot
		var planned_f: int = int(_multi_run.get("planned_seasons", elapsed_now))
		_multi_run = {}
		_multi_stop_latched = false
		if had_bulk and _rating_batch != null and not life_over and ratings_on():
			_rating_batch.cancel()
			_rating_batch.finish()
			_rating_batch = null
			_bulk_end()
			_start_ratings()
		else:
			_bulk_end()
		_bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "done",
			"done_reason": str(ripe_chk.done_reason),
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": player.age - start_age,
			"planned_seasons": planned_f,
			"seasons_spent": 0,
			"ripe_recipe_id": rid,
			"ripe_herbs": Array(ripe_chk.ripe_herbs).duplicate(true),
			"digest": digest_done,
			"events": [],
			"lines": ["Herbs are already ripe (%s)." % str(ripe_chk.done_reason)],
		}

	if str(_multi_run.get("done_reason", "")) == "cap_reached":
		# Launch next chunk with fresh Formula I budget while keeping elapsed_seasons monotonic (no Season-1 warm-up!).
		var rem_preview: Dictionary = _analyze_retreat_until_ripe(rid, true)
		var cap_seasons: int = int(_multi_run.get("cap_seasons", 200))
		var next_chunk: int = mini(int(rem_preview.get("projected_seasons_total", cap_seasons)), cap_seasons) if bool(rem_preview.get("ok", false)) else cap_seasons
		next_chunk = maxi(1, next_chunk)
		_bulk_begin(next_chunk)
		_multi_run["chunk_elapsed"] = 0
		_multi_run["planned_seasons"] = elapsed_now + next_chunk
		_multi_run["digest_event_ids"] = []
	_multi_run["paused"] = false
	_multi_run["stop_reason"] = ""
	_multi_run["done_reason"] = ""
	_multi_stop_latched = false
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": elapsed_now,
		"seasons_elapsed": elapsed_now,
		"planned_seasons": int(_multi_run.get("planned_seasons", elapsed_now)),
		"seasons_spent": 0,
		"ripe_recipe_id": rid,
		"events": [],
		"lines": ["Resumed retreat until %s is ripe." % str(_multi_run.get("recipe_name", rid))],
	}


## Compiles a read-only grouped seclusion digest from logged WorldDB event IDs (living-world-tick.md Rule 17,
## time-and-turn.md Rule 7): totals by category, then lines grouped by known person (newest first),
## capped at `digest_lines_max = 12` with `"and N more in the log"`. Adds 0 events.
func _compile_seclusion_digest(event_ids: Array, max_lines: int = 12) -> Dictionary:
	var totals := {
		"deaths": 0,
		"breakthroughs": 0,
		"successions": 0,
		"wars": 0,
		"territory_transfers": 0,
	}
	if db == null or player == null:
		return {"totals": totals, "lines": [], "total_events": 0, "truncated_count": 0}
	var known_ids: Dictionary = {player.id: true}
	for t in db.ties_of(player.id):
		var other: String = str(t.b) if str(t.a) == player.id else str(t.a)
		if other != "":
			known_ids[other] = true
	for mid in player.met_list:
		known_ids[str(mid)] = true

	var relevant: Array = []
	var seen_eids: Dictionary = {}
	for raw_eid in event_ids:
		var eid: String = str(raw_eid)
		if eid == "" or seen_eids.has(eid):
			continue
		seen_eids[eid] = true
		var ev: Dictionary = db.get_record("events", eid)
		if ev.is_empty():
			continue
		var ppl: Array = Array(ev.get("people", []))
		var known_person: String = ""
		for pid in ppl:
			if known_ids.has(str(pid)) and str(pid) != player.id:
				known_person = str(pid)
				break
		var is_news: bool = bool(ev.get("news", false)) or str(ev.get("type", "")) in [
			"npc_death", "old_age_death", "tick_duel_kill", "npc_breakthrough", "breakthrough",
			"sect_succession", "sect_war", "war", "territory_transfer", "place_holder_changed",
		]
		if known_person == "" and not is_news:
			continue
		var etype: String = str(ev.get("type", ""))
		if etype.contains("death") or etype.contains("kill"):
			totals["deaths"] = int(totals["deaths"]) + 1
		elif etype.contains("breakthrough"):
			totals["breakthroughs"] = int(totals["breakthroughs"]) + 1
		elif etype.contains("succession"):
			totals["successions"] = int(totals["successions"]) + 1
		elif etype.contains("war"):
			totals["wars"] = int(totals["wars"]) + 1
		elif etype.contains("territory") or etype.contains("holder") or etype.contains("conquest"):
			totals["territory_transfers"] = int(totals["territory_transfers"]) + 1
		relevant.append({
			"id": eid,
			"year": int(ev.get("year", year)),
			"season": int(ev.get("season", season)),
			"person": known_person,
			"text": str(ev.get("text", etype)),
			"idx": relevant.size(),
		})

	# Sort newest first (year desc, season desc, original index desc), grouping known-person lines ahead of general news.
	relevant.sort_custom(func(a, b):
		var ka: int = 0 if str(a.person) != "" else 1
		var kb: int = 0 if str(b.person) != "" else 1
		if ka != kb:
			return ka < kb
		if str(a.person) != str(b.person):
			return str(a.person) < str(b.person)
		if int(a.year) != int(b.year):
			return int(a.year) > int(b.year)
		if int(a.season) != int(b.season):
			return int(a.season) > int(b.season)
		return int(a.idx) > int(b.idx))

	var lines: Array = []
	lines.append("Seclusion digest: %d death(s), %d breakthrough(s), %d succession(s), %d war(s), %d territory change(s)." % [
		int(totals.deaths),
		int(totals.breakthroughs),
		int(totals.successions),
		int(totals.wars),
		int(totals.territory_transfers),
	])
	var body_cap: int = maxi(1, max_lines - 1)
	var shown: int = mini(relevant.size(), body_cap)
	for i in shown:
		var r: Dictionary = relevant[i]
		lines.append("  [Y%d] %s" % [int(r.year), str(r.text)])
	var truncated: int = maxi(0, relevant.size() - shown)
	if truncated > 0:
		lines.append("  and %d more in the log" % truncated)
	return {
		"totals": totals,
		"lines": lines,
		"total_events": relevant.size(),
		"truncated_count": truncated,
	}


func _finish_sealing_step(ev_start: int, seasons_spent: int, base_lines: Array, bchk: Dictionary = {}) -> Dictionary:
	var elapsed: int = int(_multi_run.get("elapsed_seasons", 0))
	var planned: int = int(_multi_run.get("planned_seasons", elapsed))
	var cur_mkt: String = str(_multi_run.get("current_market", ""))
	var draw_res: Dictionary = talismans.resolve_sealing(player, sheet(), rng, {"current_market": cur_mkt})
	_multi_run = {}
	_multi_stop_latched = false
	_bulk_end()
	if not bool(draw_res.get("ok", false)):
		return {
			"ok": false,
			"code": str(draw_res.get("code", "sealing_resolve_failed")),
			"reason": str(draw_res.get("reason", "failed to resolve sealing")),
			"done": true,
			"seasons_spent": seasons_spent,
			"events": _events.slice(ev_start).duplicate(true),
			"lines": [str(draw_res.get("message", "Failed to resolve sealing."))],
		}
	var out_id: String = str(draw_res.get("item_id", ""))
	if bool(draw_res.get("success", false)):
		_record_milestone("phu_bao_sealed")
		if quests != null and out_id != "":
			quests.on_item_crafted(player, out_id, season_index())
	_emit_event("phu_bao_sealed", {
		"success": bool(draw_res.get("success", false)),
		"tier": int(draw_res.get("tier", 2)),
		"sealed_art_id": str(draw_res.get("sealed_art_id", "")),
		"sealed_element": str(draw_res.get("sealed_element", "")),
		"pattern_id": str(draw_res.get("pattern_id", "")),
		"sealed_l4_pts": int(draw_res.get("sealed_l4_pts", 0)),
		"item_id": out_id,
		"origin_market": str(draw_res.get("origin_market", "")),
		"ink": int(draw_res.get("ink", 0)),
		"ink_net": int(draw_res.get("ink_net", 0)),
		"ink_fail_refund": int(draw_res.get("ink_fail_refund", 0)),
		"xp_gain": int(draw_res.get("xp_gain", 0)),
		"levels": int(draw_res.get("levels", 0)),
		"exhaustion_seasons": int(draw_res.get("exhaustion_seasons", 0)),
	})
	sync_player()
	_bump_state_revision()
	var lines: Array = base_lines.duplicate()
	lines.push_front(str(draw_res.get("message", "")))
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": true,
		"paused": false,
		"stop_reason": "done",
		"done_reason": "completed",
		"elapsed_seasons": elapsed,
		"planned_seasons": planned,
		"seasons_remaining": 0,
		"seasons_spent": seasons_spent,
		"lifespan_warn_triggered": bool(bchk.get("lifespan_warn_triggered", false)),
		"lifespan_warn_reset": bool(bchk.get("lifespan_warn_reset", false)),
		"sealing_job": null,
		"result": draw_res,
		"success": bool(draw_res.get("success", false)),
		"item_id": out_id,
		"sealed_l4_pts": int(draw_res.get("sealed_l4_pts", 0)),
		"ink": int(draw_res.get("ink", 0)),
		"ink_net": int(draw_res.get("ink_net", 0)),
		"ink_fail_refund": int(draw_res.get("ink_fail_refund", 0)),
		"xp_gain": int(draw_res.get("xp_gain", 0)),
		"levels": int(draw_res.get("levels", 0)),
		"exhaustion_seasons": int(draw_res.get("exhaustion_seasons", 0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


func _cancel_sealing_job_internal(reason: String) -> Dictionary:
	if player == null or db == null or talismans == null or not (player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active Phù Bảo sealing job to cancel."],
		}
	var ev_start: int = _events.size()
	var cres: Dictionary = talismans.cancel_sealing(player)
	db.sync_purse(player.id)
	var p_rec: Dictionary = db.get_record("people", player.id)
	if not p_rec.is_empty():
		p_rec["linh_thach"] = player.linh_thach
		p_rec["sealing_job"] = null
		db.put("people", p_rec)
	sync_player()
	_emit_event("sealing_cancelled", {
		"reason": reason,
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
	})
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
		"seasons_spent": 0,
		"sealing_job": null,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(cres.get("message", "Cancelled Phù Bảo sealing."))],
	}


## W1 Root Death-Cleanup Hook (talismans.md Rule 5d, AC-TL-12b, EPIC.md W1):
## invoked by `_end_life()` immediately after `sync_player()` and `p_rec = db.get_record("people", player.id)`
## and strictly BEFORE `_settle_player_purse()`, `db.items_on_death()`, and Continue-mode estate holding.
## Restores `reserved_ink` onto BOTH `player.linh_thach` and `p_rec["linh_thach"]`, unflags/re-merges
## `reserved_items` by `stack_key`, clears `sealing_job = null`, burns 0 ink, and applies 0 exhaustion.
func _cancel_sealing_job_on_death(p_rec: Dictionary) -> void:
	_multi_run = {}
	_multi_stop_latched = false
	_bulk_end()
	if player == null or db == null or talismans == null:
		return
	if player.sealing_job == null and p_rec.get("sealing_job", null) is Dictionary:
		player.sealing_job = Character.normalize_sealing_job(p_rec.get("sealing_job", null))
	if not (player.sealing_job is Dictionary):
		return
	var cres: Dictionary = talismans.cancel_sealing(player)
	db.sync_purse(player.id)
	p_rec["linh_thach"] = player.linh_thach
	p_rec["sealing_job"] = null
	db.put("people", p_rec)
	_emit_event("sealing_cancelled", {
		"reason": "death",
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
	})


## Trận pháp: raises a formation at the động phủ one level. One season.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func formation_build(formation_id: String) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var r: Dictionary = formations.build(player, formation_id)
	if not r.ok:
		return {"ok": false, "lines": [r.message]}
	_log("player_formation", {"a": player.id, "place": player.home_id})
	var lines: Array = [r.message]
	var p: Dictionary = _pass_season("")
	lines.append_array(_news_lines(p.news))
	if p.died:
		lines.append_array(death_lines())
	return {"ok": true, "lines": lines}


## Appends a structured session event to the active action's event buffer (ADR-0006).
func _emit_event(kind: String, payload: Dictionary = {}) -> Dictionary:
	var ev: Dictionary = payload.duplicate(true)
	ev["kind"] = kind
	_events.append(ev)
	return ev


## Maps domain-keeper refusal reason codes to the canonical GameSession companion facade vocabulary (AC-SB-14a).
static func _normalize_companion_reason(raw_reason: String) -> String:
	match raw_reason:
		"injured":
			return "beast_injured"
		"already_healthy":
			return "beast_healthy_and_loyal"
		"cross_realm_beast_cap":
			return "cross_realm_beast_cap_reached"
		"prepaid_lock":
			return "prepaid_rehibernate_locked"
		"invalid_keep_count":
			return "invalid_cull_count"
		_:
			return raw_reason


## Under Capability #17 (Beast Soul Union), benches all combat-active companions other than
## ([param keep_kind], [param keep_id]) in a 1-click radio swap, emitting `companion_auto_benched` events.
func _cap17_radio_bench_others(keep_kind: String, keep_id: String) -> Array:
	var benched: Array = []
	if player == null or not player.has_capability(17):
		return benched
	if db != null:
		for raw_bid in player.beasts:
			var bid: String = str(raw_bid)
			if keep_kind == "beast" and bid == keep_id:
				continue
			var rec: Dictionary = db.get_record("people", bid)
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != player.id:
				continue
			if bool(rec.get("active_in_combat", true)):
				rec["active_in_combat"] = false
				db.sync_purse(bid)
				db.put("people", rec)
				var bname: String = str(rec.get("nickname", ""))
				if bname == "":
					bname = str(rec.get("name", bid))
				var entry := {
					"benched_kind": "beast",
					"benched_id": bid,
					"name": bname,
					"replaced_by_kind": keep_kind,
					"replaced_by_id": keep_id,
				}
				benched.append(entry)
				_emit_event("companion_auto_benched", entry)
	for raw_col in player.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		if keep_kind == "colony" and cid == keep_id:
			continue
		if int(col.get("deploy_count", 0)) > 0:
			col["deploy_count"] = 0
			var sid: String = str(col.get("species_id", ""))
			var sdef: Dictionary = colonies.species_def(sid) if colonies != null else {}
			var cname: String = str(sdef.get("name_vi", sdef.get("name", sid)))
			var entry := {
				"benched_kind": "colony",
				"benched_id": cid,
				"name": cname,
				"replaced_by_kind": keep_kind,
				"replaced_by_id": keep_id,
			}
			benched.append(entry)
			_emit_event("companion_auto_benched", entry)
	return benched


## Shared companion action guard (Spirit Beasts #19 Rule 2, AC-SB-14a):
## refuses all 0-season and 1-season companion actions during ended/succession life, blocking modal events,
## or Mercy decisions (`event_waiting`), and refuses 1-season actions (`needs_season == true`)
## when `focus_yield_share < 0.50` in `0` seasons with `{ok: false, reason: "focus_low"}`.
func _guard_companion_action(needs_season: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"reason": gr,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return {
			"ok": false,
			"reason": "life_ended",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Succession or ended life is read-only; companion actions are locked."],
		}
	if has_pending_event():
		return {
			"ok": false,
			"reason": "event_waiting",
			"seasons_spent": 0,
			"events": [],
			"lines": ["An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'." % str(pending_event.get("title", "event"))],
		}
	if has_pending_mercy():
		return {
			"ok": false,
			"reason": "event_waiting",
			"seasons_spent": 0,
			"events": [],
			"lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))],
		}
	if needs_season:
		var fshare: float = InteractionRules.focus_yield_share(season_time_used)
		if fshare + 1e-6 < 0.50:
			return {
				"ok": false,
				"reason": "focus_low",
				"seasons_spent": 0,
				"events": [],
				"lines": ["Not enough season focus remaining (%.0f%%; requires >= 50%%)." % (fshare * 100.0)],
			}
	return {"ok": true, "reason": "", "lines": []}


## Toggles an owned Spirit Beast between combat-active and benched (0 seasons; enforces Rule 5 single
## active `+1` realm beast cap and Cap #17 1-click radio swap emitting `companion_auto_benched`).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func toggle_beast_active(beast_id: String, active: bool) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var rec: Dictionary = db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != player.id or not player.beasts.has(beast_id):
		return {
			"ok": false,
			"reason": "not_owned",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Beast %s is not an active owned Spirit Beast." % beast_id],
		}
	var ev_start: int = _events.size()
	var auto_benched: Array = []
	if active:
		if player.has_capability(17):
			auto_benched = _cap17_radio_bench_others("beast", beast_id)
		elif int(rec.get("realm_index", 0)) > player.realm_index:
			for raw_other in player.beasts:
				var obid: String = str(raw_other)
				if obid == beast_id:
					continue
				var orec: Dictionary = db.get_record("people", obid)
				if orec.is_empty() or not bool(orec.get("alive", false)) or str(orec.get("owner_id", "")) != player.id:
					continue
				if bool(orec.get("active_in_combat", true)) and int(orec.get("realm_index", 0)) > player.realm_index:
					return {
						"ok": false,
						"reason": "cross_realm_beast_cap_reached",
						"seasons_spent": 0,
						"events": [],
						"lines": ["Only one cross-realm (+1) Spirit Beast may be active in combat at once."],
					}
	rec["active_in_combat"] = active
	db.sync_purse(beast_id)
	db.put("people", rec)
	BeastKeeper.enforce_combined_roster_guard(player, gd, db)
	_emit_event("companion_toggled", {
		"target_kind": "beast",
		"beast_id": beast_id,
		"active": active,
	})
	_sync_and_rate()
	_bump_state_revision()
	var bname: String = str(rec.get("nickname", ""))
	if bname == "":
		bname = str(rec.get("name", beast_id))
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"beast_id": beast_id,
		"active": active,
		"auto_benched": auto_benched.duplicate(true),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["%s is now %s." % [bname, "active in combat" if active else "benched"]],
	}


## Compatibility alias forwarding to [method toggle_beast_active].
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_beast_active(beast_id: String, active: bool) -> Dictionary:
	return toggle_beast_active(beast_id, active)


## Sets or resets a non-authored owned Spirit Beast's custom nickname (0 seasons; NFC-normalized via
## [method TextNorm.to_nfc], trimmed to `<= 24` Unicode characters, empty/whitespace resets `nickname = ""`).
## Refuses authored Spirit Beasts (`is_authored` or non-empty `key` / `cast_key`) with `authored_beast`.
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func rename_beast(beast_id: String, raw_nickname: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var rec: Dictionary = db.get_record("people", beast_id)
	if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != player.id or not player.beasts.has(beast_id):
		return {
			"ok": false,
			"reason": "not_owned",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Beast %s is not an active owned Spirit Beast." % beast_id],
		}
	var is_authored: bool = bool(rec.get("is_authored", false)) or str(rec.get("key", "")) != "" or str(rec.get("cast_key", "")) != ""
	if is_authored:
		return {
			"ok": false,
			"reason": "authored_beast",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Authored Spirit Beasts cannot be renamed."],
		}
	var ev_start: int = _events.size()
	var stripped_ctrl: PackedStringArray = []
	var nfc: String = TextNorm.to_nfc(raw_nickname)
	for i in nfc.length():
		var cp: int = nfc.unicode_at(i)
		if cp >= 0x20 and cp != 0x7F:
			stripped_ctrl.append(nfc[i])
	var clean: String = "".join(stripped_ctrl).strip_edges()
	if clean.length() > 24:
		clean = clean.substr(0, 24).strip_edges()
	rec["nickname"] = clean
	db.sync_purse(beast_id)
	db.put("people", rec)
	var display_name: String = clean if clean != "" else str(rec.get("name", beast_id))
	_emit_event("beast_renamed", {
		"beast_id": beast_id,
		"nickname": clean,
		"display_name": display_name,
	})
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"beast_id": beast_id,
		"nickname": clean,
		"display_name": display_name,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [
			"Reset %s to its species name." % display_name if clean == "" else "Renamed Spirit Beast to %s." % clean
		],
	}


## Lets an owned linh thú go (0 seasons; immediate Violent Severance if Natal).
## Action. Returns {ok, reason, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func release_beast(beast_id: String, confirm_violent: bool = true) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var brec: Dictionary = db.get_record("people", beast_id)
	if not confirm_violent and not brec.is_empty() and bool(brec.get("is_natal", false)):
		return {
			"ok": false,
			"reason": "confirm_violent_required",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Releasing a Natal Spirit Beast triggers Violent Severance; pass confirm_violent=true to proceed."],
		}
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.release_beast(player, sheet(), beast_id)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", "not_owned"))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var was_natal: bool = bool(r.get("was_natal", false))
	_emit_event("beast_released", {
		"beast_id": beast_id,
		"was_natal": was_natal,
	})
	if was_natal:
		_emit_event("natal_severed", {
			"beast_id": beast_id,
			"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
			"tu_vi_lost": float(r.get("tu_vi_lost", 0.0)),
		})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"was_natal": was_natal,
		"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
		"tu_vi_lost": float(r.get("tu_vi_lost", 0.0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.get("message", ""))],
	}


## Switches an owned Spirit Insect colony's seasonal care mode (`"breed"`, `"maintain"`, `"dormant"`, 0 seasons).
## Action. Returns {ok, reason, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_mode(colony_id: String, new_mode: String, confirm_wake: bool = true) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	BeastKeeper.unlock_eligible_heirloom_colonies(player)
	var col: Dictionary = colonies.find_colony(player, colony_id)
	if not confirm_wake and not col.is_empty() and str(col.get("mode", "")) == "dormant" and new_mode != "dormant":
		return {
			"ok": false,
			"reason": "confirm_wake_required",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Waking a dormant colony charges upfront maintain feed; confirm to proceed."],
		}
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_colony_mode(player, colony_id, new_mode)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var wake_fee: int = int(r.get("wake_fee_paid", 0))
	if wake_fee > 0 and player.has_capability(17) and int(col.get("deploy_count", 0)) > 0:
		var guard_res: Dictionary = BeastKeeper.enforce_cap17_auto_bench(player, gd, db)
		for b_cid in Array(guard_res.get("benched_colonies", [])):
			var s_cid: String = str(b_cid)
			var bcol: Dictionary = colonies.find_colony(player, s_cid)
			var sid_b: String = str(bcol.get("species_id", s_cid))
			var sdef_b: Dictionary = colonies.species_def(sid_b)
			_emit_event("companion_auto_benched", {
				"benched_kind": "colony",
				"benched_id": s_cid,
				"name": str(sdef_b.get("name_vi", sdef_b.get("name", sid_b))),
				"replaced_by_kind": str(guard_res.get("kept_kind", "")),
				"replaced_by_id": str(guard_res.get("kept_id", "")),
			})
	_emit_event("colony_mode_changed", {
		"colony_id": colony_id,
		"mode": str(r.get("mode", new_mode)),
		"changed": bool(r.get("changed", false)),
	})
	if wake_fee > 0:
		_emit_event("colony_woken", {
			"colony_id": colony_id,
			"wake_fee_paid": wake_fee,
			"prepaid_feed_lt": int(r.get("prepaid_feed_lt", wake_fee)),
		})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"mode": str(r.get("mode", new_mode)),
		"wake_fee_paid": wake_fee,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.get("message", ""))],
	}


## Moves an owned Spirit Insect colony by [param delta] (`-1` up / `+1` down) in priority order (0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func reorder_colony(colony_id: String, delta: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var idx: int = colonies.find_colony_index(player, colony_id)
	if idx < 0:
		return {
			"ok": false,
			"reason": "not_found",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Colony %s not found." % colony_id],
		}
	var ev_start: int = _events.size()
	var target: int = clampi(idx + delta, 0, maxi(0, player.insect_colonies.size() - 1))
	var r: Dictionary = colonies.reorder_colony(player, colony_id, target)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("colony_reordered", {
		"colony_id": colony_id,
		"from_index": idx,
		"to_index": int(r.get("index", target)),
		"delta": delta,
	})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"index": int(r.get("index", target)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Colony priority updated to #%d." % (int(r.get("index", target)) + 1)],
	}


## Sets an owned Spirit Insect colony's combat deployment count `deploy_count` (0 seasons; enforces
## `heirloom_locked`, `colony_dormant`, and Cap #17 1-click radio swap emitting `companion_auto_benched`).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_deploy(colony_id: String, deploy_count: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var col: Dictionary = colonies.find_colony(player, colony_id)
	if col.is_empty():
		return {
			"ok": false,
			"reason": "not_found",
			"seasons_spent": 0,
			"events": [],
			"lines": ["Colony %s not found." % colony_id],
		}
	if deploy_count > 0:
		if bool(col.get("heirloom_locked", false)) or int(col.get("tier", 0)) > player.realm_index + 1:
			return {
				"ok": false,
				"reason": "heirloom_locked",
				"seasons_spent": 0,
				"events": [],
				"lines": ["Heirloom colony exceeds your realm and cannot deploy yet."],
			}
		if str(col.get("mode", "maintain")) == "dormant":
			return {
				"ok": false,
				"reason": "colony_dormant",
				"seasons_spent": 0,
				"events": [],
				"lines": ["Wake the colony before deploying insects to combat."],
			}
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_deploy_count(player, colony_id, deploy_count)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var clamped: int = int(r.get("deploy_count", 0))
	var auto_benched: Array = []
	if clamped > 0 and player.has_capability(17):
		auto_benched = _cap17_radio_bench_others("colony", colony_id)
		BeastKeeper.enforce_combined_roster_guard(player, gd, db)
	_emit_event("colony_deploy_changed", {
		"colony_id": colony_id,
		"deploy_count": clamped,
	})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"deploy_count": clamped,
		"auto_benched": auto_benched.duplicate(true),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Colony deploy count set to %d." % clamped],
	}


## Sets an owned Spirit Insect colony's `breed_target` (`>= 0`; `0` disables auto-stop; 0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_breed_target(colony_id: String, target: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_breed_target(player, colony_id, target)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var v: int = int(r.get("breed_target", 0))
	_emit_event("colony_breed_target_changed", {
		"colony_id": colony_id,
		"breed_target": v,
	})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"breed_target": v,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Colony breed target set to %d." % v],
	}


## Toggles `stone_substitute` (`3.5×` emergency diet shortfall payment) on an owned colony (0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_stone_substitute(colony_id: String, enabled: bool) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_stone_substitute(player, colony_id, enabled)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("colony_substitute_changed", {
		"colony_id": colony_id,
		"enabled": enabled,
	})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"stone_substitute": enabled,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": ["Colony stone substitute %s." % ("enabled" if enabled else "disabled")],
	}


## Culls surplus insects from an owned Spirit Insect colony down to [param keep_count] (0 seasons, 0 refund).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func cull_colony(colony_id: String, keep_count: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.cull_colony(player, colony_id, keep_count)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("colony_culled", {
		"colony_id": colony_id,
		"count": int(r.get("count", keep_count)),
		"deploy_count": int(r.get("deploy_count", 0)),
	})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"count": int(r.get("count", keep_count)),
		"deploy_count": int(r.get("deploy_count", 0)),
		"refund_lt": 0,
		"refund_items": 0,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.get("message", ""))],
	}


## Permanently disbands an owned Spirit Insect colony (0 seasons, 0 stones / 0 items refunded).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func disband_colony(colony_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.disband_colony(player, colony_id)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("colony_disbanded", {
		"colony_id": colony_id,
	})
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"colony_id": colony_id,
		"refund_lt": 0,
		"refund_items": 0,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.get("message", ""))],
	}


## Purchases a starter T0 Spirit Beast egg or Spirit Insect brood from an active sect's Beast Hall
## (Ngự Thú Đường, 0 seasons, 1 claim per life per sect; AC-SB-16).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func buy_sect_starter_companion(sect_id: String, offer_kind: String = "beast_egg", opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var call_opts: Dictionary = opts.duplicate()
	call_opts["look_only"] = has_pending_event() or has_pending_mercy()
	var r: Dictionary = market.buy_sect_beast_hall(player, sect_id, offer_kind, call_opts)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("sect_starter_companion_bought", {
		"sect_id": sect_id,
		"offer_kind": offer_kind,
		"item_id": str(r.get("item_id", "")),
		"price": int(r.get("price", 0)),
	})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 0,
		"sect_id": sect_id,
		"offer_kind": offer_kind,
		"item_id": str(r.get("item_id", "")),
		"price": int(r.get("price", 0)),
		"paid": int(r.get("paid", 0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": [str(r.get("message", ""))],
	}


## Hatches an owned `beast_egg` item into a Spirit Beast (1 season; Group 3 focus >= 50%; AC-SB-14a, AC-SB-16).
## Job. One at a time, off the main thread (ADR-0006).
func hatch_beast(egg_item_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.hatch_beast(player, sheet(), egg_item_id, {"tree": tree, "year": year})
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var centry: String = str(r.get("codex_entry", ""))
	if centry != "":
		_codex_note(Codex.BOOK_BEASTS, centry, CodexStore.LEVEL_KNOWN)
	_record_milestone("beasts")
	_emit_event("beast_hatched", {
		"beast_id": str(r.get("beast_id", "")),
		"family_id": str(r.get("family_id", "")),
		"auto_benched": bool(r.get("auto_benched", false)),
	})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"beast_id": str(r.get("beast_id", "")),
		"family_id": str(r.get("family_id", "")),
		"auto_benched": bool(r.get("auto_benched", false)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Attempts active 1-season deterministic Beast Advancement (Thú Đột Phá; Group 3 focus >= 50%; AC-SB-04, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func advance_beast(beast_id: String, material_selection: Array, ctx_override: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var ctx := {
		"game_seed": seed_value,
		"season_index": season_index(),
		"year": year,
	}
	for k in ctx_override.keys():
		ctx[k] = ctx_override[k]
	var r: Dictionary = beasts.advance_beast(player, sheet(), beast_id, material_selection, ctx)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var milestone_eid: String = ""
	var succeeded: bool = bool(r.get("success", false))
	if succeeded:
		milestone_eid = _log("player_beast_advance", {"a": player.id, "b": beast_id})
		if milestone_eid != "":
			var ev_rec: Dictionary = db.get_record("events", milestone_eid)
			if not ev_rec.is_empty() and str(ev_rec.get("text", "")) == "player_beast_advance":
				ev_rec["text"] = str(r.get("message", ""))
		_emit_event("beast_advanced", {
			"beast_id": beast_id,
			"target_realm": int(r.get("target_realm", 0)),
			"fuel_paid": int(r.get("fuel_paid", 0)),
			"milestone_event_id": milestone_eid,
		})
	else:
		_emit_event("beast_advance_failed", {
			"beast_id": beast_id,
			"target_realm": int(r.get("target_realm", 0)),
			"fuel_paid": int(r.get("fuel_paid", 0)),
			"insight_pp": float(r.get("insight_pp", 0.0)),
		})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	if milestone_eid != "":
		p.news.append(milestone_eid)
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"success": succeeded,
		"beast_id": beast_id,
		"target_realm": int(r.get("target_realm", 0)),
		"fuel_paid": int(r.get("fuel_paid", 0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Forges a lifelong Blood-Soul Contract (Huyết Khế) with an owned Spirit Beast (1 season; focus >= 50%; AC-SB-05, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func bind_natal_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.bind_natal_beast(player, beast_id)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_record_milestone("natal_beast_bound")
	_emit_event("natal_beast_bound", {"beast_id": beast_id})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"beast_id": beast_id,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Safely dissolves a Blood-Soul Contract without losing the beast (1 season; focus >= 50%; AC-SB-05, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func unbind_natal_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.unbind_natal_beast(player, sheet(), beast_id)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("natal_beast_unbound", {
		"beast_id": beast_id,
		"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
	})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"beast_id": beast_id,
		"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Treats an injured or low-loyalty owned Spirit Beast (1 season; focus >= 50%; AC-SB-11b, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func tend_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.tend_beast(player, beast_id)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	_emit_event("beast_tended", {
		"beast_id": beast_id,
		"cost": int(r.get("cost", 0)),
		"loyalty": int(r.get("loyalty", 0)),
	})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"beast_id": beast_id,
		"cost": int(r.get("cost", 0)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Hatches an owned `insect_brood` item into a Spirit Insect Colony (1 season; focus >= 50%; AC-SB-07, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func hatch_insect(brood_item_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.hatch_insect(player, brood_item_id, {
		"season_index": season_index(),
		"year": year,
	})
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var centry: String = str(r.get("codex_entry", ""))
	if centry != "":
		_codex_note(Codex.BOOK_BEASTS, centry, CodexStore.LEVEL_KNOWN)
	_record_milestone("insect_colonies")
	_emit_event("insect_hatched", {
		"colony_id": str(r.get("colony_id", "")),
		"species_id": str(r.get("species_id", "")),
		"auto_benched": bool(r.get("auto_benched", false)),
	})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"colony_id": str(r.get("colony_id", "")),
		"species_id": str(r.get("species_id", "")),
		"auto_benched": bool(r.get("auto_benched", false)),
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Performs active 1-season Devouring Evolution on a non-dormant Insect Colony (focus >= 50%; AC-SB-08, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func evolve_swarm(colony_id: String, material_selection: Array, ctx_override: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var ctx := {
		"game_seed": seed_value,
		"season_index": season_index(),
		"year": year,
	}
	for k in ctx_override.keys():
		ctx[k] = ctx_override[k]
	var r: Dictionary = colonies.evolve_swarm(player, sheet(), colony_id, material_selection, ctx)
	if not bool(r.get("ok", false)):
		return {
			"ok": false,
			"reason": _normalize_companion_reason(str(r.get("reason", ""))),
			"seasons_spent": 0,
			"events": [],
			"lines": [str(r.get("message", ""))],
		}
	var milestone_eid: String = ""
	var succeeded: bool = bool(r.get("success", false))
	var sov_awakened: bool = bool(r.get("sovereign_awakened", false))
	if sov_awakened:
		milestone_eid = _log("player_swarm_sovereign", {"a": player.id})
		if milestone_eid != "":
			var ev_rec: Dictionary = db.get_record("events", milestone_eid)
			if not ev_rec.is_empty() and str(ev_rec.get("text", "")) == "player_swarm_sovereign":
				ev_rec["text"] = "Trùng đàn của %s thức tỉnh Trùng Vương!" % player.name
	if succeeded:
		_emit_event("swarm_evolved", {
			"colony_id": colony_id,
			"target_tier": int(r.get("target_tier", 0)),
			"count": int(r.get("count", 0)),
			"sovereign_awakened": sov_awakened,
			"milestone_event_id": milestone_eid,
		})
		if sov_awakened:
			_emit_event("sovereign_awakened", {
				"colony_id": colony_id,
				"target_tier": int(r.get("target_tier", 0)),
				"milestone_event_id": milestone_eid,
			})
	else:
		_emit_event("swarm_evolve_failed", {
			"colony_id": colony_id,
			"target_tier": int(r.get("target_tier", 0)),
			"count": int(r.get("count", 0)),
			"insight_pp": float(r.get("insight_pp", 0.0)),
		})
	var lines: Array = [str(r.get("message", ""))]
	var p: Dictionary = _pass_season("")
	if milestone_eid != "":
		p.news.append(milestone_eid)
	_emit_event("season_passed", {"year": year, "season": season, "died": bool(p.died)})
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())
	else:
		_sync_and_rate()
		_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"seasons_spent": 1,
		"success": succeeded,
		"colony_id": colony_id,
		"target_tier": int(r.get("target_tier", 0)),
		"sovereign_awakened": sov_awakened,
		"events": _events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Plants a seed (herb template id or name) or transplants an owned herb item id.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func plant(what: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var r: Dictionary
	if db.has_record("items", what):
		r = field.transplant(player, sheet(), what)
	else:
		var herb_id: String = _herb_id(what)
		r = field.plant_seed(player, sheet(), herb_id)
	sync_player()
	if bool(r.ok):
		_bump_state_revision()
	return {"ok": r.ok, "lines": [r.message]}


## Harvests a plot, or every plot with [param plot] = -1.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func harvest(plot: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var lines: Array = []
	var planted: Dictionary = field.planted(player)
	var plots: Array = [plot] if plot >= 0 else planted.keys()
	if plots.is_empty():
		return {"ok": false, "lines": ["Nothing is planted."]}
	if plot < 0:
		# "harvest all" never pulls a herb younger than its mature age; name the plot to force it.
		var young: Array = plots.filter(func(p): return float(planted[p].age) < float(gd.herb(planted[p].template).get("mature_years", 0.0)))
		for p in young:
			lines.append("Plot %d: %s is not mature yet (%.1f / %.0f năm); left in the ground. Use 'harvest %d' to force." % [int(p), planted[p].name, float(planted[p].age), float(gd.herb(planted[p].template).mature_years), int(p)])
		plots = plots.filter(func(p): return not young.has(p))
	var any_ok: bool = false
	for p in plots:
		var tpl_h: String = str(planted.get(p, {}).get("template", ""))
		var r: Dictionary = field.harvest(player, int(p))
		lines.append(r.message)
		if r.ok and tpl_h != "":
			_codex_note(Codex.BOOK_HERBS, tpl_h, CodexStore.LEVEL_KNOWN)
		any_ok = any_ok or r.ok
	if any_ok:
		_bump_state_revision()
	return {"ok": any_ok, "lines": lines}


## Atomically applies [method Advisor.plant_plan]'s `recommended_steps` (guidance-layer.md Rule 4.6,
## AC-GL-14b, Scenario Warning W2; time-and-turn.md Rules 2 & 3). Pre-validates EVERY step (blocking
## modal guard, `can_apply_now`, W2 `seed_rarity_by_realm` + open-home-market gates, total
## `linh_thach >= seed_cost_lt`, plot bounds/occupancy sequence, item ownership, and `HerbFit.plantable`)
## strictly before mutating any plot or deducting any spirit stones via [MoneyLedger].
## Action. Returns {ok, reason, recipe_id, steps_applied, seed_cost_lt, lines}; a frontend calls it through run() (ADR-0006).
func apply_plant_plan(recipe_id: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false,
			"reason": gr,
			"recipe_id": recipe_id,
			"steps_applied": 0,
			"seed_cost_lt": 0,
			"lines": Array(g.get("lines", [])),
		}
	var can_tend: bool = (player.location_id == player.home_id) or player.has_capability(14)
	if bool(gd.session().field.must_be_home) and not can_tend:
		return {
			"ok": false,
			"reason": "not_at_home",
			"recipe_id": recipe_id,
			"steps_applied": 0,
			"seed_cost_lt": 0,
			"lines": ["You must be at your động phủ (or hold Portable Cave Abode) to apply the plant plan."],
		}
	var plan: Dictionary = Advisor.plant_plan(self, recipe_id)
	var resolved_rid: String = str(plan.get("recipe_id", recipe_id))
	if resolved_rid == "":
		return {
			"ok": false,
			"reason": "no_recipe",
			"recipe_id": "",
			"steps_applied": 0,
			"seed_cost_lt": 0,
			"lines": ["No target breakthrough recipe available for a plant plan."],
		}
	if bool(plan.get("w2_blocked", false)):
		var w2_r: String = str(plan.get("w2_block_reason", "market_closed"))
		return {
			"ok": false,
			"reason": w2_r,
			"recipe_id": resolved_rid,
			"steps_applied": 0,
			"seed_cost_lt": 0,
			"lines": ["Cannot apply plant plan: seed purchase blocked (%s)." % w2_r],
		}
	var steps: Array = Array(plan.get("recommended_steps", []))
	if steps.is_empty():
		return {
			"ok": false,
			"reason": "nothing_to_apply",
			"recipe_id": resolved_rid,
			"steps_applied": 0,
			"seed_cost_lt": 0,
			"lines": ["Nothing to harvest or plant for the current plant plan."],
		}

	# --- Atomic dry-run pre-validation across EVERY step before mutating any plot or purse ---
	var sh: StatSheet = sheet()
	var n_plots: int = field.plot_count(player, sh)
	var home_place: Dictionary = db.get_record("places", player.home_id)
	var mkt_access: Dictionary = field.home_market_access(player, market)
	var sim_planted: Dictionary = {}
	for p_idx in field.planted(player).keys():
		sim_planted[int(p_idx)] = str(field.planted(player)[p_idx].get("id", ""))
	var sim_harvested_items: Dictionary = {}
	var sim_used_items: Dictionary = {}
	var total_seed_cost: int = 0

	for raw_st in steps:
		if not (raw_st is Dictionary):
			return {"ok": false, "reason": "invalid_step", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Invalid plant plan step."]}
		var st: Dictionary = raw_st as Dictionary
		var op: String = str(st.get("op", ""))
		var plot: int = int(st.get("plot", -1))
		var tid: String = str(st.get("target_id", ""))
		if op == "harvest":
			if not sim_planted.has(plot):
				return {"ok": false, "reason": "plot_empty", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d is empty." % plot]}
			var cur_id: String = str(sim_planted[plot])
			if tid != "" and cur_id != tid:
				return {"ok": false, "reason": "plot_mismatch", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d does not hold item %s." % [plot, tid]]}
			sim_planted.erase(plot)
			sim_harvested_items[cur_id] = true
		elif op == "plant_item":
			if plot < 0 or plot >= n_plots:
				return {"ok": false, "reason": "invalid_plot", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d is out of range." % plot]}
			if sim_planted.has(plot):
				return {"ok": false, "reason": "plot_occupied", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d is already occupied." % plot]}
			if sim_used_items.has(tid):
				return {"ok": false, "reason": "duplicate_item", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Item %s referenced twice in plan." % tid]}
			var it: Dictionary = db.get_record("items", tid)
			if it.is_empty() or str(it.get("owner_id", "")) != player.id or str(it.get("kind", "")) != "herb":
				return {"ok": false, "reason": "invalid_item", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["You do not own herb item %s." % tid]}
			if int(it.get("plot", -1)) >= 0 and not sim_harvested_items.has(tid):
				return {"ok": false, "reason": "item_already_planted", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Herb %s is already planted." % tid]}
			var hf_i: Dictionary = HerbFit.fit(gd, gd.herb(str(it.get("template", ""))), home_place)
			if not bool(hf_i.get("plantable", false)):
				return {"ok": false, "reason": "unplantable", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["%s cannot grow at home." % str(it.get("name", tid))]}
			sim_planted[plot] = tid
			sim_used_items[tid] = true
		elif op == "plant_seed":
			if plot < 0 or plot >= n_plots:
				return {"ok": false, "reason": "invalid_plot", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d is out of range." % plot]}
			if sim_planted.has(plot):
				return {"ok": false, "reason": "plot_occupied", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Plot %d is already occupied." % plot]}
			var hdef: Dictionary = gd.herb(tid)
			if hdef.is_empty():
				return {"ok": false, "reason": "unknown_herb", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Unknown herb '%s'." % tid]}
			if not field.is_seed_allowed_at_realm(tid, player.realm_index):
				return {"ok": false, "reason": "seed_rarity_blocked", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["%s seeds exceed your realm's rarity limit." % str(hdef.get("name", tid))]}
			if not bool(mkt_access.get("ok", false)):
				var mr: String = str(mkt_access.get("reason", "market_closed"))
				return {"ok": false, "reason": mr, "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": [str(mkt_access.get("message", "Home market is closed for seed purchases."))]}
			var hf_s: Dictionary = HerbFit.fit(gd, hdef, home_place)
			if not bool(hf_s.get("plantable", false)):
				return {"ok": false, "reason": "unplantable", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["%s cannot grow at home." % str(hdef.get("name", tid))]}
			total_seed_cost += int(hdef.get("seed_price", 0))
			sim_planted[plot] = "__seed__"
		else:
			return {"ok": false, "reason": "invalid_step", "recipe_id": resolved_rid, "steps_applied": 0, "seed_cost_lt": 0, "lines": ["Unsupported plant plan op '%s'." % op]}

	if player.linh_thach < total_seed_cost:
		return {
			"ok": false,
			"reason": "insufficient_linh_thach",
			"recipe_id": resolved_rid,
			"steps_applied": 0,
			"seed_cost_lt": total_seed_cost,
			"lines": ["Plant plan seeds cost %d linh thạch; you have %d." % [total_seed_cost, player.linh_thach]],
		}

	# --- Commit point: all steps validated; apply atomically ---
	var lines: Array = []
	for raw_st in steps:
		var st: Dictionary = raw_st as Dictionary
		var op: String = str(st.get("op", ""))
		var plot: int = int(st.get("plot", -1))
		var tid: String = str(st.get("target_id", ""))
		if op == "harvest":
			var p_rec: Dictionary = field.planted(player).get(plot, {})
			var tpl_h: String = str(p_rec.get("template", ""))
			var hr: Dictionary = field.harvest(player, plot)
			lines.append(str(hr.message))
			if bool(hr.ok) and tpl_h != "":
				_codex_note(Codex.BOOK_HERBS, tpl_h, CodexStore.LEVEL_KNOWN)
		elif op == "plant_item":
			var tr: Dictionary = field.transplant(player, sh, tid, plot)
			lines.append(str(tr.message))
		elif op == "plant_seed":
			var sr: Dictionary = field.plant_seed(player, sh, tid, plot)
			lines.append(str(sr.message))
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"recipe_id": resolved_rid,
		"steps_applied": steps.size(),
		"seed_cost_lt": total_seed_cost,
		"lines": lines,
	}


## Eats a pill or uses a treasure. [param element] is the player's pick for a Linh Căn Quả;
## without a valid one the fruit is kept and the answer lists the choices.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func use_item(item_id: String, element: String = "") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if db.get_record("items", item_id).get("kind", "") == "treasure":
		var t: Dictionary = TreasureEffects.use(player, gd, db, rng, item_id, element)
		if t.has("unseal_item"):
			return {"ok": false, "lines": ["The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired)."]}
		if t.has("dao_glimpse_slip"):
			return _use_dao_glimpse_slip(Dictionary(t["dao_glimpse_slip"]))
		if t.has("dao_slip_mode"):
			var slip_lines: Array = [str(t.get("message", ""))]
			var slip_wid: String = str(t.get("way_id", ""))
			var tv_res_v: Variant = t.get("tu_vi_res", null)
			if tv_res_v is Dictionary:
				var tv_res: Dictionary = tv_res_v as Dictionary
				if int(tv_res.get("stages", 0)) > 0:
					slip_lines.append("  Stage up! Now %s (+%d Đạo Đồ points)." % [gd.realm_label(player.realm_index, player.stage), int(tv_res.get("tree_points", 0))])
				if bool(tv_res.get("bottleneck", false)):
					slip_lines.append("  Bình cảnh reached.")
			var places_arr: Array = [player.location_id] if player.location_id != "" else []
			db.log_event(
				year, season, "dao_slip_resonance",
				"%s resonated with a Dao Comprehension Slip." % player.name,
				[player.id], places_arr, [],
				{"way_id": slip_wid, "mode": str(t.get("dao_slip_mode", ""))}
			)
			_sync_and_rate()
			var out_res := {
				"ok": true,
				"dao_slip_mode": str(t.get("dao_slip_mode", "")),
				"way_id": slip_wid,
				"lines": slip_lines,
			}
			if t.has("tree_points"):
				out_res["tree_points"] = int(t["tree_points"])
			if t.has("tu_vi"):
				out_res["tu_vi"] = float(t["tu_vi"])
			return out_res
		if t.get("needs_element", false):
			return {"ok": false, "needs_element": true, "options": t.options, "lines": TreasureEffects.preview_lines(player, gd, t.options, item_id)}
		if t.ok:
			_log_root_changes("player_linh_can_changed", t.changes)
			if not Array(t.get("changes", [])).is_empty():
				_record_milestone("player_linh_can_changed")
			_codex_note_player_variants()
		_sync_and_rate()
		var out_t := {"ok": t.ok, "lines": [t.message]}
		if t.has("reason"):
			out_t["reason"] = str(t["reason"])
		return out_t
	var r: Dictionary = PillEffects.consume(player, gd, db, sheet(), item_id)
	var lines: Array = [r.message]
	if r.ok:
		_log_root_changes("player_root_purified", r.get("changes", []))
		if not Array(r.get("changes", [])).is_empty():
			_record_milestone("player_linh_can_changed")
	if r.ok and float(r.get("tu_vi", 0.0)) > 0.0:
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, float(r.tu_vi))
		if res.stages > 0:
			lines.append("  Stage up! Now %s (+%d Đạo Đồ points)." % [gd.realm_label(player.realm_index, player.stage), res.tree_points])
		if res.bottleneck:
			lines.append("  Bình cảnh reached.")
	_sync_and_rate()
	return {"ok": r.ok, "lines": lines}


## Resolves a Dao Comprehension Slip (`dao_slip`) glimpse handoff from [TreasureEffects]:
## rolls a keyed offer pinning [code]way_id[/code] as Card #1 (`0` draws on `session.rng`),
## consumes the slip, opens [member pending_way_glimpse], and logs the WorldDB event.
func _use_dao_glimpse_slip(spec: Dictionary) -> Dictionary:
	var item_id: String = str(spec.get("item_id", ""))
	var item_name: String = str(spec.get("item_name", "Đạo Giản"))
	var way_id: String = str(spec.get("way_id", "")).strip_edges()
	var slot_key: String = str(spec.get("slot_key", "")).strip_edges()
	if slot_key == "":
		slot_key = DaoWay.glimpse_slot_key(player, gd)
	if slot_key == "":
		return {
			"ok": false,
			"reason": "glimpse_already_used",
			"lines": ["Your Dao Glimpse (Ngộ Đạo) for this realm is already spent; keep %s for your next realm." % item_name],
		}
	var offer_ids: Array = _roll_slip_glimpse_offer(slot_key, way_id)
	if offer_ids.is_empty():
		return {
			"ok": false,
			"reason": "no_eligible_ways",
			"lines": ["No eligible Ways remain to glimpse with %s." % item_name],
		}
	db.remove("items", item_id)
	var src_ev: String = ("dao_slip:" + way_id) if way_id != "" else "dao_slip"
	var glimpse_payload := {
		"realm": player.realm_index,
		"offer": offer_ids.duplicate(),
		"source_event": src_ev,
	}
	if slot_key == DaoWay.AVATAR_GLIMPSE_KEY:
		glimpse_payload["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
	pending_way_glimpse = glimpse_payload.duplicate(true)
	var places_arr: Array = [player.location_id] if player.location_id != "" else []
	db.log_event(
		year, season, "dao_glimpse_slip",
		"%s studied %s, drawing a Dao Glimpse." % [player.name, item_name],
		[player.id], places_arr, [],
		{"way_id": way_id, "offer": offer_ids.duplicate(), "realm": player.realm_index}
	)
	var ev_out := {
		"kind": "dao_glimpse",
		"realm": player.realm_index,
		"offer": offer_ids.duplicate(),
		"source_event": src_ev,
	}
	if slot_key == DaoWay.AVATAR_GLIMPSE_KEY:
		ev_out["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
	_events.append(ev_out)
	_sync_and_rate()
	var offer_names: Array = []
	for wid in offer_ids:
		offer_names.append(str(DaoWay.way(gd, str(wid)).get("name", wid)))
	return {
		"ok": true,
		"dao_glimpse": pending_way_glimpse.duplicate(true),
		"lines": ["You study %s. Glimpse of The Way (Ngộ Đạo): %s" % [item_name, ", ".join(offer_names)]],
	}


## Rolls a deterministic keyed glimpse offer (`0` draws on `session.rng`), delegating to
## [method DaoWay.roll_glimpse_offer] with `preferred_ways` when supported and otherwise
## pinning [param way_id] as Card #1 and filling remaining slots via keyed Fisher-Yates.
func _roll_slip_glimpse_offer(slot_key: String, way_id: String) -> Array:
	var seed_str: String = str(seed_value)
	var pref_idx: int = -1
	var slot_idx: int = -1
	var dao_script: Script = DaoWay as Script
	if dao_script != null:
		for m in dao_script.get_script_method_list():
			if str(m.get("name", "")) == "roll_glimpse_offer":
				var m_args: Array = Array(m.get("args", []))
				for i in m_args.size():
					var aname: String = str((m_args[i] as Dictionary).get("name", ""))
					if aname == "preferred_ways":
						pref_idx = i
					elif aname == "slot_key_override":
						slot_idx = i
				break
	if way_id == "":
		if dao_script != null and slot_idx == 6:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [], "", slot_key))
		if dao_script != null and slot_idx == 4:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, slot_key))
		if dao_script != null:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0))
		return DaoWay.roll_glimpse_offer(player, gd, seed_str, 0)
	if dao_script != null and pref_idx == 4 and slot_idx == 6:
		var res6: Array = Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [way_id], "", slot_key))
		if not res6.is_empty():
			return res6
	elif dao_script != null and pref_idx == 5 and slot_idx == 4:
		var res5: Array = Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, slot_key, [way_id]))
		if not res5.is_empty():
			return res5
	elif dao_script != null and pref_idx == 4:
		var res4: Array = Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [way_id]))
		if not res4.is_empty():
			return res4
	var pool: Array = DaoWay.eligible_ways(player, gd)
	if pool.is_empty() or not pool.has(way_id):
		return []
	var sz: int = maxi(1, DaoWay.offer_size(gd))
	var k: int = mini(sz, pool.size())
	var remaining: Array = []
	for wid in pool:
		if str(wid) != way_id:
			remaining.append(str(wid))
	var offer: Array = [way_id]
	var need: int = mini(k - 1, remaining.size())
	if need > 0:
		var offer_rng := RandomNumberGenerator.new()
		offer_rng.seed = RngUtils.stable_hash("dao_offer_themed:%s:%s:%s:%s" % [seed_str, player.id, slot_key, way_id])
		for i in need:
			var j: int = i + offer_rng.randi_range(0, remaining.size() - 1 - i)
			var tmp: Variant = remaining[i]
			remaining[i] = remaining[j]
			remaining[j] = tmp
			offer.append(remaining[i])
	return offer


## Equips a pháp bảo in [param slot] ("weapon", "armour", "ring", "necklace" or "extra"); with none, the first
## fitting free base slot, then an extra slot (item-database.md rule 11).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func equip(item_id: String, slot: String = "") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or item.owner_id != player.id or item.kind != "artifact":
		return {"ok": false, "lines": ["You own no pháp bảo %s." % item_id]}
	if player.equipped.has(item_id):
		return {"ok": false, "lines": ["Already equipped."]}
	var to: String = EquipSlots.slot_for(player, gd, db, sheet(), item, slot)
	if to == "":
		if slot != "":
			return {"ok": false, "lines": ["%s cannot go in the %s slot, or it is full." % [item.name, slot]]}
		return {"ok": false, "lines": ["No free slot fits %s." % item.name]}
	player.equipped.append(item_id)
	player.equip_slots[item_id] = to
	_codex_note_item(item)
	_check_full_artifact_set_milestone()
	_sync_and_rate()
	var p: Dictionary = CombatPower.compute(player, gd, db, sheet())
	var where: String = "an extra slot" if to == EquipSlots.EXTRA else "the %s slot" % to
	var lines: Array = ["Equipped %s in %s. Chiến lực now %.0f." % [item.name, where, p.total]]
	if p.overflow.has(item_id):
		lines.append("  Warning: it is past your extra slots (%d); it adds nothing until a slot frees up (thần thức %.0f opens the next)." % [p.extra_limit, EquipSlots.next_slot_than_thuc(player, gd, sheet())])
	return {"ok": true, "lines": lines}


## Attunes an active equipped non-0/0 pháp bảo as the player's Natal Treasure (Bản Mệnh Pháp Bảo; Artifact Refining rule 9).
## Consumes 1 season (Group 3 focus >= 50%; 0 RNG draws from attunement itself) and skips Step 9b during the attunement
## season so natal_seasons == 0 immediately after attunement. Switching replaces the old bond and resets natal_seasons to 0
## with +0 heart_demon.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func attune_natal(item_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if has_pending_event():
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting", "lines": ["An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'." % str(pending_event.get("title", "event"))]}
	if has_pending_mercy():
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting", "lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))]}
	var r: Dictionary = refinery.attune_natal(player, sheet(), item_id, {
		"event_waiting": false,
		"pending_mercy": false,
		"season_time_used": season_time_used,
	})
	if not bool(r.ok):
		return {"ok": false, "code": str(r.get("code", "")), "reason": str(r.get("reason", "")), "lines": [str(r.message)]}
	_record_milestone("natal_attuned")
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if not life_over:
		_sync_and_rate()
	lines.append_array(_news_lines(p.news))
	if p.died:
		lines.append_array(death_lines())
	return {
		"ok": true,
		"lines": lines,
		"outcome_kind": "natal_attuned",
		"item_id": item_id,
		"switching": bool(r.get("switching", false)),
		"previous_natal_reset": bool(r.get("switching", false)),
		"previous_item_id": str(r.get("previous_item_id", "")),
		"previous_seasons": int(r.get("previous_seasons", 0)),
		"natal_seasons": player.natal_seasons,
		"natal_paused": player.natal_paused,
	}


## Deprecated alias for [method attune_natal] retained until Story 007 migrates UI/terminal callers.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func nurture(item_id: String) -> Dictionary:
	return attune_natal(item_id)


## Unequips a pháp bảo. Voluntarily unequipping the Natal Treasure resets natal_seasons to 0 with +0 heart_demon.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func unequip(item_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if not player.equipped.has(item_id):
		return {"ok": false, "lines": ["%s is not equipped." % item_id]}
	player.equipped.erase(item_id)
	player.equip_slots.erase(item_id)
	if player.natal_item_id == item_id:
		Refinery.break_natal_bond(gd, player, false)
	_sync_and_rate()
	return {"ok": true, "lines": ["Unequipped %s." % db.get_record("items", item_id).get("name", item_id)]}


## Reads an owned manual: its technique joins the known list at layer 1 (cong-phap.md rule 4).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func learn(item_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var item: Dictionary = db.get_record("items", item_id)
	if not item.is_empty() and item.owner_id == player.id and item.kind == "artifact_blueprint":
		return learn_blueprint(item_id)
	if not item.is_empty() and item.owner_id == player.id and item.kind == "diagram_manual":   # a formation manual
		var known: bool = player.known_diagrams.any(func(k): return str(k.id) == str(item.diagram_id))
		if known:
			return {"ok": false, "lines": ["You already know that formation."]}
		return learn_diagram(str(item.diagram_id))
	if item.is_empty() or item.owner_id != player.id or item.kind != "cong_phap":
		return {"ok": false, "lines": ["You own no manual %s." % item_id]}
	if not CongPhap.learn(player, item):
		return {"ok": false, "lines": ["You already know %s." % item.name]}
	_codex_note(Codex.BOOK_TECHNIQUES, str(item.get("tech_id", "")), CodexStore.LEVEL_KNOWN)
	_sync_and_rate()
	var lines: Array = ["You learn %s at layer 1. Put it in a slot with 'slot'." % item.name]
	if not CongPhap.usable(player, player.techniques[str(item.tech_id)].def):
		lines.append("  Your root lacks what it names, so it cannot be slotted yet.")
	return {"ok": true, "lines": lines}


## Changes a technique slot at the season start. [param slot] is main, second or aux with
## [param index]; key "" empties it. A change that would end the life needs [param confirm]
## (Realms rule 14). Returns {ok, lines, needs_confirm}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_slot(slot: String, index: int, key: String, confirm: bool = false) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var before: Dictionary = {"main": player.main_tech, "second": player.second_tech, "aux": player.aux_tech.duplicate()}
	var r: Dictionary = CongPhap.set_slot(player, gd, slot, index, key)
	if not r.ok:
		return {"ok": false, "lines": [r.reason]}
	var cap: float = CultivationRules.lifespan(player, gd, sheet()).total
	if cap <= player.age and not confirm:
		player.main_tech = before.main
		player.second_tech = before.second
		player.aux_tech = before.aux
		return {"ok": false, "needs_confirm": true, "lines": ["Your lifespan falls to %d; you are %d: you will die of old age." % [int(cap), int(player.age)]]}
	_sync_and_rate()
	if cap <= player.age:
		_end_life("Thọ nguyên cạn kiệt ở tuổi %d" % int(player.age))
		return {"ok": true, "lines": death_lines()}
	var f: Dictionary = CongPhap.speed_factor(player, gd)
	return {"ok": true, "lines": ["Slots set. Speed factor: %s = x%.2f." % [f.label, f.mult]]}


# --- Formations Part I: the player's combat diagram (design/gdd/formations.md rules 1-12) ------------------------

## Rule 8 (user 2026-11-24: taught only, one at the start): the player knows the catalogue's starter diagram and has
## it set in both Foreseen (`lay: true`) and Ambush (`lay: false`) presets, arts placed by fit (F4, Q4b AC-GL-16).
func _teach_starter_diagram() -> void:
	var sid: String = str(Diagrams.cfg(gd).get("starter", ""))
	var rec: Dictionary = Diagrams.record_of(gd, sid)
	if rec.is_empty() or player == null:
		return
	if not player.known_diagrams.any(func(k): return str(k.id) == sid):
		player.known_diagrams.append({"id": sid, "level": 1})
	var starter_pl: Array = Diagrams.place(rec, _diagram_pool(), 1).placement
	if player.diagram_preset_foreseen.is_empty() and player.diagram.is_empty():
		player.diagram_preset_foreseen = {"id": sid, "level": 1, "placement": starter_pl.duplicate(), "lay": true}
		player.diagram = player.diagram_preset_foreseen.duplicate(true)
	if player.diagram_preset_ambush.is_empty():
		player.diagram_preset_ambush = {"id": sid, "level": 1, "placement": starter_pl.duplicate(), "lay": false}


## The arts a diagram's nodes can hold: the player's compiled art pool, [{id, tags}] in slot order.
func _diagram_pool() -> Array:
	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sheet())
	return [] if prof == null else prof.arts.map(func(a): return {"id": str(a.id), "tags": Array(a.tags_s)})


## Rules 2-4: sets the known diagram [param id] as the Foreseen combat diagram loadout ("" for Plain Row), keeping its
## level and placing the arts by fit. Backward-compatible alias for `set_diagram_preset("foreseen", id)`.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_diagram(id: String) -> Dictionary:
	return set_diagram_preset("foreseen", id)


## Q4b (guidance-layer.md Rule 6, formations.md Rule 9 / OQ #8, AC-GL-16): sets the player's `"foreseen"` or
## `"ambush"` combat formation diagram preset to known diagram [param id] ("" clears to Plain Row).
## `"ambush"` presets always force `lay = false`; updating `"foreseen"` syncs `player.diagram` and invalidates
## `RatingService.build_sig(p)` to trigger re-rating.
## Action. Returns {ok, preset, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_diagram_preset(slot: String, id: String, lay_opt: Variant = null) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var norm_slot: String = slot.strip_edges().to_lower()
	if norm_slot != "foreseen" and norm_slot != "ambush":
		return {"ok": false, "lines": ["Preset slot must be 'foreseen' or 'ambush'."]}
	if id == "":
		if norm_slot == "foreseen":
			player.diagram_preset_foreseen = {}
			player.diagram = {}
			_sync_and_rate()
		else:
			player.diagram_preset_ambush = {}
			sync_player()
			_bump_state_revision()
		return {"ok": true, "preset": norm_slot, "lines": ["The Plain Row: your arts in plain slots."]}
	var known: Array = player.known_diagrams.filter(func(k): return str(k.id) == id)
	var rec: Dictionary = Diagrams.record_of(gd, id)
	if known.is_empty() or rec.is_empty():
		return {"ok": false, "lines": ["You do not know that formation."]}
	var level: int = int(known[0].get("level", 1))
	var check: Dictionary = diagram_check(rec, level)
	if not bool(check.ok):
		return {"ok": false, "lines": [str(check.reason)]}
	var l_eff: int = Diagrams.level_eff(gd, level, player.skill_level("tran_phap"), player.has_capability(15), int(rec.get("max_level", 99)))
	var pl: Array = Diagrams.place(rec, _diagram_pool(), l_eff).placement
	if norm_slot == "foreseen":
		var lay: bool = bool(lay_opt) if lay_opt != null else bool(player.diagram_preset_foreseen.get("lay", player.diagram.get("lay", true)))
		player.diagram_preset_foreseen = {"id": id, "level": level, "placement": pl, "lay": lay}
		player.diagram = player.diagram_preset_foreseen.duplicate(true)
		_sync_and_rate()
	else:
		player.diagram_preset_ambush = {"id": id, "level": level, "placement": pl, "lay": false}
		sync_player()
		_bump_state_revision()
	return {"ok": true, "preset": norm_slot, "lines": ["%s set as your %s formation." % [str(rec.get("name", id)), norm_slot]]}


## Rule 8: the player learns the catalogue's diagram [param id] at level 1 (taught: by a sect, a manual; the screenshot
## fixtures). Already known: nothing changes. {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func learn_diagram(id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var rec: Dictionary = Diagrams.record_of(gd, id)
	if rec.is_empty():
		return {"ok": false, "lines": ["No such formation."]}
	if player.known_diagrams.any(func(k): return str(k.id) == id):
		return {"ok": true, "lines": ["You already know %s." % str(rec.get("name", id))]}
	player.known_diagrams.append({"id": id, "level": 1})
	_sync_and_rate()
	return {"ok": true, "lines": ["You learn %s (%s)." % [str(rec.get("name", id)), str(rec.get("name_vi", ""))]]}


## F3 and rule 7: raising the known diagram [param id] a level: {ok, reason, cost, target, cap}. The level cap is
## min(its max_level, Trận Pháp skill + 1) (+2 with the keystone); raising is done at home (the abode, rule 7) and costs
## raise_cost(grade, target) linh thạch (its materials are not in the game yet). Read-only.
func diagram_raise_check(id: String) -> Dictionary:
	var rec: Dictionary = Diagrams.record_of(gd, id)
	var known: Array = player.known_diagrams.filter(func(k): return str(k.id) == id)
	if rec.is_empty() or known.is_empty():
		return {"ok": false, "reason": "You do not know that formation.", "cost": 0, "target": 0, "cap": 0}
	var level: int = int(known[0].get("level", 1))
	var own: int = int(rec.get("max_level", 5))
	var cap: int = mini(mini(int(Diagrams.cfg(gd).strength.max_level), player.skill_level("tran_phap") + 1) + (2 if player.has_capability(15) else 0), own)
	var target: int = level + 1
	var cost: int = Diagrams.raise_cost(gd, int(rec.get("grade", 0)), target)
	var why: String = ""
	if level >= own:
		why = "%s has no higher level." % str(rec.get("name", id))
	elif level >= cap:
		why = "Your Trận Pháp skill caps it at level %d." % cap
	elif player.location_id != player.home_id:
		why = "Raise it at home (your abode)."
	elif float(player.linh_thach) < float(cost):
		why = "It costs %d linh thạch; you have %d." % [cost, int(player.linh_thach)]
	return {"ok": why == "", "reason": why, "cost": cost, "target": target, "cap": cap}


## F3: raises the known diagram [param id] a level (diagram_raise_check), paying its linh thạch (burn_formation,
## Formula H). The Set diagram keeps its placement; a node the new level opens starts empty.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func raise_diagram(id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var chk: Dictionary = diagram_raise_check(id)
	if not bool(chk.ok):
		return {"ok": false, "lines": [str(chk.reason)]}
	MoneyLedger.player_pay(db, player, "", int(chk.cost), "formation")
	for k in player.known_diagrams:
		if str(k.id) == id:
			k["level"] = int(chk.target)
	if str(player.diagram_preset_foreseen.get("id", "")) == id:
		player.diagram_preset_foreseen["level"] = int(chk.target)
		player.diagram = player.diagram_preset_foreseen.duplicate(true)
	elif str(player.diagram.get("id", "")) == id:
		player.diagram["level"] = int(chk.target)
	if str(player.diagram_preset_ambush.get("id", "")) == id:
		player.diagram_preset_ambush["level"] = int(chk.target)
	_sync_and_rate()
	var rec: Dictionary = Diagrams.record_of(gd, id)
	return {"ok": true, "lines": ["%s raised to level %d (%d linh thạch)." % [str(rec.get("name", id)), int(chk.target), int(chk.cost)]]}


## Formations rule 8 and Sects rule 19a: whether the player's sect teaches them formation [param id] now. {ok, reason,
## cost, rank}: it must be on the sect's list (sects_teaching.json), the player's rank must reach the one it needs, their
## realm and Trận Pháp skill must meet the formation's, and they must hold its contribution. Read-only.
func sect_teach_check(id: String) -> Dictionary:
	var rec: Dictionary = Diagrams.record_of(gd, id)
	if player.sect_id == "" or not db.has_record("sects", player.sect_id) or rec.is_empty():
		return {"ok": false, "reason": "Join a sect to learn its formations.", "cost": 0, "rank": ""}
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	var row: Array = Diagrams.taught_at(gd, str(sect.get("key", ""))).filter(func(r): return str(r.id) == id)
	if row.is_empty():
		return {"ok": false, "reason": "%s does not teach it." % str(sect.get("name", "")), "cost": 0, "rank": ""}
	var need: String = str(row[0].rank)
	var cost: int = Diagrams.learn_cost(gd, int(rec.get("grade", 0)))
	var why: String = ""
	if player.known_diagrams.any(func(k): return str(k.id) == id):
		why = "You know it."
	elif not Diagrams.rank_reaches(player.sect_rank, need):
		why = "Taught to the %s and above." % sect_members.rank_name(need)
	elif player.realm_index < int(rec.get("realm_min", 0)):
		why = "It needs %s." % gd.realm_label(int(rec.get("realm_min", 0)), 0)
	elif player.skill_level("tran_phap") < int(rec.get("skill_min", 0)):
		why = "It needs Trận Pháp %d." % int(rec.get("skill_min", 0))
	elif sect_members.contribution(player.sect_id, player.id) < cost:
		why = "It costs %d contribution; you hold %d." % [cost, sect_members.contribution(player.sect_id, player.id)]
	return {"ok": why == "", "reason": why, "cost": cost, "rank": need}


## Formations rule 8: the player's sect teaches them formation [param id] for its contribution (sect_teach_check).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func learn_sect_diagram(id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var chk: Dictionary = sect_teach_check(id)
	if not bool(chk.ok):
		return {"ok": false, "lines": [str(chk.reason)]}
	var rec: Dictionary = sect_members.record(player.sect_id, player.id)
	rec["contribution"] = int(rec.contribution) - int(chk.cost)
	var r: Dictionary = learn_diagram(id)
	r["lines"] = Array(r.lines) + ["(%d contribution spent, %d left.)" % [int(chk.cost), int(rec.contribution)]]
	return r


## Rules 3 and 9a for the player: whether [param rec] at [param level] can be set now. {ok, reason}.
func diagram_check(rec: Dictionary, level: int) -> Dictionary:
	var sh: StatSheet = sheet()
	var l_eff: int = Diagrams.level_eff(gd, level, player.skill_level("tran_phap"), player.has_capability(15), int(rec.get("max_level", 99)))
	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sh)
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = int(sl[clampi(player.realm_index, 0, sl.size() - 1)]) + int(sh.total("bonus_slots"))
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	return Diagrams.can_set(rec, slots, 0.0 if prof == null else prof.reserved, sh.total("reserve_eff_pct"), k.reserve_cap, l_eff)


## Rule 4: puts art [param art_id] in node [param node] (1-based) of the active diagram preset (`"foreseen"` by
## default, or `"ambush"`; "" empties it); an art already in another node moves here (each art sits in one node).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func place_diagram_art(node: int, art_id: String, preset: String = "foreseen") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var norm_slot: String = preset.strip_edges().to_lower()
	if norm_slot != "foreseen" and norm_slot != "ambush":
		return {"ok": false, "lines": ["Preset slot must be 'foreseen' or 'ambush'."]}
	var target_d: Dictionary = player.diagram_preset_foreseen if norm_slot == "foreseen" else player.diagram_preset_ambush
	if target_d.is_empty() and norm_slot == "foreseen" and not player.diagram.is_empty():
		target_d = player.diagram
	var rec: Dictionary = Diagrams.record_of(gd, str(target_d.get("id", "")))
	if rec.is_empty():
		return {"ok": false, "lines": ["No formation is set: the Plain Row has no nodes."]}
	var nodes: Array = rec.get("nodes", [])
	if node < 1 or node > nodes.size():
		return {"ok": false, "lines": ["No such node."]}
	var level: int = Diagrams.level_eff(gd, int(target_d.get("level", 1)), player.skill_level("tran_phap"), player.has_capability(15), int(rec.get("max_level", 99)))
	if not Diagrams.is_open(nodes[node - 1], level):
		return {"ok": false, "lines": ["That node opens at level %d." % int(nodes[node - 1].get("unlock", 1))]}
	if art_id != "" and not _diagram_pool().any(func(a): return str(a.id) == art_id):
		return {"ok": false, "lines": ["You have no such art in your slots."]}
	var pl: Array = Array(target_d.get("placement", [])).duplicate()
	pl.resize(nodes.size())
	for i in pl.size():
		if pl[i] == null:
			pl[i] = ""
		if art_id != "" and str(pl[i]) == art_id:
			pl[i] = ""
	pl[node - 1] = art_id
	if norm_slot == "foreseen":
		player.diagram_preset_foreseen = target_d.duplicate(true)
		player.diagram_preset_foreseen["placement"] = pl
		player.diagram = player.diagram_preset_foreseen.duplicate(true)
		_sync_and_rate()
	else:
		player.diagram_preset_ambush = target_d.duplicate(true)
		player.diagram_preset_ambush["placement"] = pl
		player.diagram_preset_ambush["lay"] = false
		sync_player()
		_bump_state_revision()
	return {"ok": true, "preset": norm_slot, "lines": ["Node %d: %s." % [node, art_id if art_id != "" else "empty"]]}


## Q4b convenience action to place an art in node [param node] of either `"foreseen"` or `"ambush"` preset.
## Action. Returns {ok, preset, lines, ...}; a frontend calls it through run() (ADR-0006).
func place_diagram_preset_art(slot: String, node: int, art_id: String) -> Dictionary:
	return place_diagram_art(node, art_id, slot)


## Rule 9: whether the player lays the Foreseen diagram preset (burns fuel) in a foreseen fight, or always carries it.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_diagram_lay(on: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var target_d: Dictionary = player.diagram_preset_foreseen if not player.diagram_preset_foreseen.is_empty() else player.diagram
	if target_d.is_empty():
		return {"ok": false, "lines": ["No formation is set."]}
	player.diagram_preset_foreseen = target_d.duplicate(true)
	player.diagram_preset_foreseen["lay"] = on
	player.diagram = player.diagram_preset_foreseen.duplicate(true)
	_sync_and_rate()
	return {"ok": true, "lines": ["Lay in foreseen fights: %s." % ("on" if on else "off (carried at 70 %)")]}


## Q4b action to update the lay toggle for `"foreseen"` (`"ambush"` is always carried, `lay: false`).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_diagram_preset_lay(slot: String, on: bool) -> Dictionary:
	var norm_slot: String = slot.strip_edges().to_lower()
	if norm_slot == "ambush":
		if on:
			return {"ok": false, "lines": ["Ambush/Blind preset is always carried (lay: false)."]}
		if not player.diagram_preset_ambush.is_empty():
			player.diagram_preset_ambush["lay"] = false
			sync_player()
			_bump_state_revision()
		return {"ok": true, "lines": ["Ambush/Blind preset stays carried (lay: false)."]}
	if norm_slot != "foreseen":
		return {"ok": false, "lines": ["Preset slot must be 'foreseen' or 'ambush'."]}
	return set_diagram_lay(on)


## Local spiritual qi: the place's density plus density_bonus, the same sum the rate uses.
## The density the player would cultivate at in [param place_id] (Formula B's stack for them there, density_bonus
## included; the place's density in an old generated world).
## Read-only. Never changes the world (ADR-0006 decision 1).
func place_density(place_id: String) -> float:
	var p: Dictionary = db.get_record("places", place_id)
	var bonus: float = sheet().total("density_bonus")
	if p.get("qi", {}).is_empty():
		return float(p.get("density", 1.0)) + bonus + sheet().total("home_array_density")
	return float(LandQi.stacked_density(gd, player, p.qi, float(p.get("density", 1.0)), bonus, sheet().total("home_array_density"), sheet().total("formation_power_pct"), db, place_id).total)


## Read-only. Never changes the world (ADR-0006 decision 1).
func local_density(sh: StatSheet) -> float:
	var here: Dictionary = db.get_record("places", player.location_id)
	if here.get("qi", {}).is_empty():
		return float(here.get("density", 1.0)) + sh.total("density_bonus") + sh.total("home_array_density")
	return float(LandQi.stacked_density(gd, player, here.qi, float(here.get("density", 1.0)), sh.total("density_bonus"), sh.total("home_array_density"), sh.total("formation_power_pct"), db, player.location_id).total)


## True if a Realm-Breaking Talisman (`pha_canh`) may be armed on this realm step: at least 1
## non-reserved slip held and none used yet this realm step (`not player.talisman_used`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func talisman_available() -> bool:
	if db == null or player == null:
		return false
	return Talismans.owned_talisman_qty(db, player.id, "pha_canh") > 0 and not player.talisman_used


func _breakthrough_talisman() -> Dictionary:
	if db == null or player == null:
		return {}
	for it in db.items_of(player.id):
		if str(it.get("kind", "")) == "talisman" and not bool(it.get("is_phu_bao", false)) and not bool(it.get("reserved", false)) and int(it.get("qty", 0)) > 0:
			if str(Talismans.def_of(gd, str(it.get("template", ""))).get("use", "")) == "breakthrough":
				return it
	return {}


## Pure-peek Breakthrough Preview (Talismans #18 Rule 5c, AC-TL-10, AC-TL-14a; ADR-0006).
## Always allowed read-only even under `Look-only lock` (`pending_blocker().kind != "none"`),
## returning deep copies with 0 WorldDB mutations and 0 RNG draws.
## Defaults `use_pha_canh` ON on the realm step's first pill attempt when held and unused.
## Read-only. Never changes the world (ADR-0006 decision 1).
func breakthrough_preview() -> Dictionary:
	if db == null or player == null or gd == null:
		return {"ok": false, "code": "no_game", "reason": "No game in progress."}
	var blk: Dictionary = pending_blocker()
	var look_only: bool = str(blk.get("kind", "none")) != "none"
	var at_bt: bool = CultivationRules.at_bottleneck(player, gd)
	var held_qty: int = Talismans.owned_talisman_qty(db, player.id, "pha_canh")
	var avail: bool = held_qty > 0 and not player.talisman_used
	if player.realm_index >= gd.realms().size() - 1:
		return {
			"ok": true,
			"at_bottleneck": false,
			"is_pill": false,
			"is_bare": false,
			"condition": {"met": false, "text": ""},
			"pill": {},
			"talisman_template_id": "pha_canh",
			"talisman_held_qty": held_qty,
			"talisman_used_this_breakthrough": player.talisman_used,
			"talisman_available": avail,
			"talisman_default_on": false,
			"use_pha_canh": false,
			"talisman_tau": 0.0,
			"look_only_locked": look_only,
			"blocker_kind": str(blk.get("kind", "none")),
			"chance": 0.0,
			"breakdown": {},
		}
	var next: Dictionary = gd.realm(player.realm_index + 1)
	var sh: StatSheet = sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(player, gd, local_density(sh))
	var pill: Dictionary = Advisor.best_pill(self, str(next.entry_requirement.item_tag))
	var is_pill: bool = not pill.is_empty() and bool(cond.met)
	var rank: int = int(pill.quality) if is_pill else -1
	var default_on: bool = is_pill and avail
	var toggle_on: bool = true if _breakthrough_pha_canh_override == null else bool(_breakthrough_pha_canh_override)
	var use_pc: bool = is_pill and avail and toggle_on
	var bd: Breakdown = CultivationRules.breakthrough_chance(player, gd, sh, rank, use_pc, db, player.location_id)
	var tau_eff: float = CultivationRules.talisman_value(gd) if use_pc else 0.0
	return {
		"ok": true,
		"at_bottleneck": at_bt,
		"is_pill": is_pill,
		"is_bare": not is_pill,
		"condition": cond.duplicate(true),
		"pill": pill.duplicate(true),
		"talisman_template_id": "pha_canh",
		"talisman_held_qty": held_qty,
		"talisman_used_this_breakthrough": player.talisman_used,
		"talisman_available": avail,
		"talisman_default_on": default_on,
		"use_pha_canh": use_pc,
		"talisman_tau": tau_eff,
		"look_only_locked": look_only,
		"blocker_kind": str(blk.get("kind", "none")),
		"chance": bd.total,
		"breakdown": bd.to_dict(),
	}


## Attempts the great breakthrough (Realms rules 7-11; Talismans #18 Rule 5c, AC-TL-10, AC-TL-14a).
## The best matching pill and (when armed on a pill attempt) Realm-Breaking Talisman (`pha_canh`)
## apply; `pha_canh` rolls F4 `p_keep` and deducts via universal multi-stack order, setting
## `player.talisman_used_this_breakthrough = true` even when preserved by `p_keep`.
## With a pill held but the condition unmet the attempt would be bare: that needs [param confirm_bare].
## [param use_talisman]: `null` reads the Breakthrough Preview toggle (defaults ON on first pill attempt),
## or an explicit `bool` overrides it. [param burn_life] commits capability #23's extra roll if this pill
## attempt fails. Refused under `Look-only lock` (`pending_blocker().kind != "none"`).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func breakthrough(confirm_bare: bool = false, use_talisman: Variant = null, burn_life: bool = false, tk_prep: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		if str(g.get("reason", "")) == "event_waiting":
			g["code"] = "look_only_lock"
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
	if not CultivationRules.at_bottleneck(player, gd):
		return {"ok": false, "lines": ["You are not at a bottleneck (%s, %.0f / %.0f tu vi)." % [gd.realm_label(player.realm_index, player.stage), player.tu_vi, CultivationRules.level_requirement(player, gd)]]}
	var next: Dictionary = gd.realm(player.realm_index + 1)
	var pill: Dictionary = Advisor.best_pill(self, str(next.entry_requirement.item_tag))
	if not pill.is_empty():
		pill = db.get_record("items", str(pill.id))   # the live record: the action burns it (Advisor returns copies)
	var sh: StatSheet = sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(player, gd, local_density(sh))
	var is_pill: bool = not pill.is_empty() and bool(cond.met)
	if not is_pill and not CultivationRules.bare_attempt_left(player, gd):
		return {"ok": false, "lines": ["Bare attempts used up for this breakthrough."]}
	if not pill.is_empty() and not bool(cond.met) and not confirm_bare:
		var cap: int = int(gd.ladder().bare_attempt_cap)
		var bare: float = CultivationRules.breakthrough_chance(player, gd, sh, -1).total
		return {"ok": false, "needs_confirm": true, "chance": bare, "lines": ["Condition not met: %s. This would be a bare attempt at %.3f%%, burning no pill and using 1 of the %d of %d bare attempts left." % [cond.text, 100.0 * bare, cap - player.bare_attempts, cap]]}
	var rank: int = int(pill.quality) if is_pill else -1
	var want_talisman: bool = (
		(true if _breakthrough_pha_canh_override == null else bool(_breakthrough_pha_canh_override))
		if use_talisman == null
		else bool(use_talisman)
	)
	var talisman: bool = is_pill and want_talisman and talisman_available()
	var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, player, player.location_id)
	var gp_bt_fee: int = int(gp_bt.fee) if bool(gp_bt.active) else 0
	var use_gp_bt: bool = bool(gp_bt.active) and (gp_bt_fee <= 0 or player.linh_thach >= gp_bt_fee)
	var bt_db: WorldDB = db if use_gp_bt else null
	var chance: Breakdown = CultivationRules.breakthrough_chance(player, gd, sh, rank, talisman, bt_db, player.location_id)
	var odds: float = chance.total
	var lines: Array = Array(chance.lines())
	var step_used: bool = player.cap_used.has("22") or player.cap_used.has("23")
	var left: float = CultivationRules.lifespan(player, gd, sh).total - player.age
	var tau: float = CultivationRules.talisman_value(gd) * CultivationRules.gate_factor(player, gd) if talisman else 0.0
	var held: int = int(pill.get("qty", 0)) if is_pill else 0
	if is_pill and player.has_capability(22) and not step_used and left < float(gd.capability(22).params.years_left):
		var s_guard: float = CultivationRules.guard_success(player, gd, held, odds - tau)
		odds = CultivationRules.q_desperate(gd, odds - tau, tau, s_guard) + tau
		player.cap_used["22"] = true
		step_used = true
		lines.append("  Hồi Quang Phản Chiếu lifts this attempt to %.1f%%." % (odds * 100.0))
	if use_gp_bt and gp_bt_fee > 0:
		GreatProjects.charge_per_use_perk_fee(gd, db, player, player.location_id, "tinh_that", false)
	var tal_res: Dictionary = {}
	if talisman:
		tal_res = Talismans.consume_utility(player, gd, db, sh, rng, "pha_canh")
		player.talisman_used = true
		var kept_note: String = " (preserved)" if bool(tal_res.get("kept", false)) else ""
		lines.push_front("You burn %s%s." % [str(tal_res.get("name", "Phá Cảnh Phù")), kept_note])
	if is_pill:
		pill["qty"] = int(pill.qty) - 1
		if int(pill.qty) <= 0:
			db.remove("items", pill.id)
		lines.append("  Consumed 1 %s." % pill.name)
	var tk_step: Dictionary = TribulationRules.step_for(gd, player.realm_index)
	var tk_on: bool = TribulationRules.should_trigger(gd, player.realm_index, tribulation_enabled)
	var res: Dictionary = CultivationRules.resolve_attempt(player, gd, sh, rng, odds, is_pill, tk_on, bt_db, player.location_id)
	lines.append("Roll %.0f vs %.0f%%." % [res.roll * 100.0, res.chance * 100.0])
	if not res.success and not res.died and is_pill and burn_life and player.has_capability(23) and not step_used:
		var burn: float = CultivationRules.burn_cost(player, gd)
		var life_left: float = CultivationRules.lifespan(player, gd, sheet()).total - player.age
		if life_left > burn:
			player.age += burn
			player.cap_used["23"] = true
			var q: float = CultivationRules.breakthrough_chance(player, gd, sheet(), rank, false, bt_db, player.location_id).total
			var insight: float = CultivationRules.failure_insight(gd, player.failed_pills)
			var s_g: float = CultivationRules.guard_success(player, gd, maxi(held - 1, 0), q)
			var retry: float = CultivationRules.q_retry(gd, q, insight, s_g, CultivationRules.gate_factor(player, gd))
			lines.append("Thiêu Thọ Phá Cảnh: %.0f years burn; an extra roll at %.1f%%." % [burn, retry * 100.0])
			res = CultivationRules.resolve_attempt(player, gd, sheet(), rng, retry, true, tk_on, bt_db, player.location_id)
			lines.append("Roll %.0f vs %.0f%%." % [res.roll * 100.0, res.chance * 100.0])
	var line_meta: Array = []
	for bl in lines:
		line_meta.append({"kind": "plain", "text": str(bl)})
	if res.success and tk_on:
		var tk_lines: Array = _run_tribulation(tk_step, next, sh, tk_prep)
		lines.append_array(tk_lines)
		for tl in tk_lines:
			line_meta.append({"kind": "breakthrough_success" if not life_over else "breakthrough_fail", "text": str(tl)})
	elif res.success:
		_log("player_breakthrough", {"a": player.id, "realm": next.name})
		var ok_line: String = "*** BREAKTHROUGH! You are now %s. +%d Đạo Đồ points. Lifespan rises to %.0f. ***" % [gd.realm_label(player.realm_index, player.stage), res.points, CultivationRules.lifespan(player, gd, sheet()).total]
		lines.append(ok_line)
		line_meta.append({"kind": "breakthrough_success", "text": ok_line})
		var post_bt: Array = _on_breakthrough_succeeded()
		lines.append_array(post_bt)
		for pl in post_bt:
			line_meta.append({"kind": "breakthrough_success", "text": str(pl)})
	else:
		_log("player_breakthrough_fail", {"a": player.id, "realm": next.name})
		var fail_line: String = "Breakthrough failed: -%.0f tu vi, tâm ma +%.1f, khí huyết now %d%%." % [res.tu_vi_lost, res.tam_ma_gained, int(player.vitality * 100.0)]
		lines.append(fail_line)
		line_meta.append({"kind": "breakthrough_fail", "text": fail_line})
		if res.backlash:
			var bl_line: String = "  Tẩu hỏa nhập ma! Your meridians convulse."
			lines.append(bl_line)
			line_meta.append({"kind": "qi_deviation", "text": bl_line})
		if res.died:
			_end_life(player.death_cause, "", "backlash")
			var dlines: Array = death_lines()
			lines.append_array(dlines)
			for dl in dlines:
				line_meta.append({"kind": "qi_deviation", "text": str(dl)})
	_sync_and_rate()
	var t: Dictionary = {"died": false, "news": []}
	if not life_over:
		t = _pass_season("")
	var notices_snap: Array = _notices.duplicate()
	lines.append_array(_news_lines(t.news))
	line_meta.append_array(_news_line_meta(t.news, 3, notices_snap))
	if t.died:
		var dlines2: Array = death_lines()
		lines.append_array(dlines2)
		for dl2 in dlines2:
			line_meta.append({"kind": "failure", "text": str(dl2)})
	elif not life_over:
		var bt_lines: Array = _raise_event_hook("on_breakthrough", {"success": bool(res.success), "realm_index": player.realm_index})
		lines.append_array(bt_lines)
		for hl in bt_lines:
			line_meta.append({"kind": "plain", "text": str(hl)})
		if bool(res.success) and not has_pending_event():
			var enter_lines: Array = _raise_event_hook("on_realm_enter", {"realm_index": player.realm_index})
			lines.append_array(enter_lines)
			for el in enter_lines:
				line_meta.append({"kind": "plain", "text": str(el)})
	return {
		"ok": true,
		"success": bool(res.success),
		"chance": float(res.chance),
		"backlash": bool(res.backlash),
		"talisman_applied": talisman,
		"talisman_kept": bool(tal_res.get("kept", false)),
		"talisman_deducted": int(tal_res.get("deducted", 0)),
		"lines": lines,
		"line_meta": line_meta,
	}


## Read-only. Previews the Heavenly Tribulation step, boss pool with weights, player setup,
## and escape-art warning without rolling or calling the wave draw (AC-TK-80, AC-TK-81).
func tribulation_preview() -> Dictionary:
	if player == null or gd == null:
		return {"enabled": false, "active": false, "step_id": "", "wave_count": 0, "pool": [], "setup": {}, "has_escape_art": false, "escape_warning": ""}
	var enabled: bool = tribulation_enabled
	var step: Dictionary = TribulationRules.step_for(gd, player.realm_index)
	var active: bool = enabled and not step.is_empty()
	var step_id: String = str(step.get("id", ""))
	var cfg: Dictionary = TribulationRules.config(gd)
	var wave_count: int = int(step.get("wave_count", cfg.get("wave_count", 3))) if not step.is_empty() else 0
	var pool_views: Array = []
	if step_id != "":
		for b in TribulationRules.bosses_for_step(gd, step_id):
			var rew: Dictionary = b.get("reward", {}) if b.get("reward") is Dictionary else {}
			var raw_arts: Array = Array(b.get("build", {}).get("arts", []))
			var art_names: Array = []
			for ra in raw_arts:
				if ra is Dictionary:
					art_names.append(str((ra as Dictionary).get("lib", (ra as Dictionary).get("id", ""))))
			pool_views.append({
				"id": str(b.get("id", "")),
				"name": str(b.get("name", "")),
				"main_kind": str(b.get("main_kind", "")),
				"weight": float(b.get("weight", 1.0)),
				"boss_pool_mult": float(b.get("boss_pool_mult", 1.0)),
				"off_estimate": float(b.get("off_estimate", 0.0)),
				"ehp_estimate": float(b.get("ehp_estimate", 0.0)),
				"off_shares": Dictionary(b.get("off_shares", {})).duplicate(true),
				"resist": Dictionary(b.get("resist", {})).duplicate(true),
				"arts": art_names,
				"reward_label": str(rew.get("label", str(rew.get("template", "")))),
				"provisional": bool(b.get("provisional", false)),
			})
	var sh: StatSheet = sheet()
	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sh)
	if prof != null:
		Diagrams.compile_read(gd, db, player, prof, sh)
	var has_escape: bool = TribulationRules.has_escape_art(prof)
	var art_ids: Array = []
	if prof != null:
		for a in prof.arts:
			art_ids.append(str(a.id))
	var place_tags: Array = _tribulation_place_tags()
	var stock: Dictionary = _tribulation_talisman_stock()
	return {
		"enabled": enabled,
		"active": active,
		"step_id": step_id,
		"from_realm": str(step.get("from_realm", "")),
		"to_realm": str(step.get("to_realm", "")),
		"wave_count": wave_count,
		"pool": pool_views,
		"setup": {
			"realm_index": player.realm_index,
			"realm_label": gd.realm_label(player.realm_index, player.stage),
			"vitality": player.vitality,
			"diagram_id": str(player.diagram.get("id", "")),
			"place_id": player.location_id,
			"place_tags": place_tags,
			"arts": art_ids,
			"talismans": stock,
		},
		"has_escape_art": has_escape,
		"escape_warning": "Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation." if has_escape else "",
	}


## Action. Claims one survival reward choice by 0-based [param choice_idx] after clearing a Heavenly Tribulation
## (AC-TK-51, AC-TK-52). Returns {ok, lines, item_id, choice}; a frontend calls it through run() (ADR-0006).
func claim_tribulation_reward(choice_idx: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if pending_tribulation_reward.is_empty():
		return {"ok": false, "lines": ["No tribulation reward is waiting."]}
	var choices: Array = Array(pending_tribulation_reward.get("choices", []))
	if choice_idx < 0 or choice_idx >= choices.size():
		return {"ok": false, "lines": ["Choose a reward between 1 and %d." % choices.size()]}
	var choice: Dictionary = Dictionary(choices[choice_idx]).duplicate(true)
	var item: Dictionary = _create_tribulation_reward_item(choice)
	if item.is_empty():
		return {"ok": false, "lines": ["Could not materialize reward '%s'." % str(choice.get("label", choice.get("template", "?")))]}
	item["owner_id"] = player.id
	var iid: String = db.add("items", item)
	_codex_note_item(item)
	pending_tribulation_reward = {}
	_sync_and_rate()
	var lbl: String = str(choice.get("label", items.describe(item)))
	return {"ok": true, "lines": ["Claimed tribulation reward: %s [%s]." % [lbl, iid]], "item_id": iid, "choice": choice}


## Action. Alias for [method claim_tribulation_reward]. Returns {ok, lines, item_id, choice}.
func choose_tribulation_reward(index: int) -> Dictionary:
	return claim_tribulation_reward(index)


func _run_tribulation(tk_step: Dictionary, next_realm: Dictionary, sh: StatSheet, tk_prep: Dictionary = {}) -> Array:
	var lines: Array = []
	var merged_prep: Dictionary = tribulation_prep.duplicate(true)
	for pk in tk_prep:
		merged_prep[pk] = tk_prep[pk]
	tribulation_prep = {}

	var fight_prep: Dictionary = {
		"situation": "foreseen",
		"phu_bao_armed": bool(merged_prep.get("phu_bao_armed", false)),
	}
	var eff_prep_choices: Dictionary = effective_prep_choices("foreseen")
	if not eff_prep_choices.is_empty():
		fight_prep["prep_choices"] = eff_prep_choices
	if player.stored_jade_art != "":
		fight_prep["stored_jade_art"] = player.stored_jade_art
	if player.si_chosen_tag != "":
		fight_prep["si_chosen_tag"] = player.si_chosen_tag
	if merged_prep.get("offense_prep") is Dictionary and not (merged_prep["offense_prep"] as Dictionary).is_empty():
		fight_prep["offense_prep"] = (merged_prep["offense_prep"] as Dictionary).duplicate(true)
	if merged_prep.get("defense_prep") is Dictionary and not (merged_prep["defense_prep"] as Dictionary).is_empty():
		fight_prep["defense_prep"] = (merged_prep["defense_prep"] as Dictionary).duplicate(true)
	if merged_prep.has("sealed_art_def"):
		fight_prep["sealed_art_def"] = merged_prep["sealed_art_def"]
	var has_sh_ward: bool = FighterCompiler.has_slotted_shield_ward(player, gd, db, fight_prep)
	var prep_chk: Dictionary = Talismans.validate_fight_prep(db, player, gd, fight_prep, has_sh_ward)
	var valid_off_prep: Dictionary = {}
	var valid_def_prep: Dictionary = {}
	if bool(prep_chk.get("ok", false)):
		var raw_off: Dictionary = prep_chk.get("offense", {})
		if not raw_off.is_empty():
			valid_off_prep = {"template": str(raw_off.template), "tier": int(raw_off.tier)}
		var raw_def: Dictionary = prep_chk.get("defense", {})
		if not raw_def.is_empty():
			valid_def_prep = {"template": str(raw_def.template), "tier": int(raw_def.tier)}
	else:
		fight_prep.erase("offense_prep")
		fight_prep.erase("defense_prep")

	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sh, [], [], fight_prep)
	var fuel_due: Array = []
	var diagram_apply_fn: Callable = func(wp: FighterProfile, wave_k: int) -> void:
		Diagrams.compile_for(gd, db, player, wp, sh, FightRequest.Situation.FORESEEN, -1, fuel_due if wave_k == 1 else [])
	var stock: Dictionary = _tribulation_talisman_stock()
	var run_remaining: Dictionary = _tribulation_run_remaining()
	var run_pb_charges: int = _tribulation_pb_charges()
	var stock_cap: int = Talismans.fight_stock_cap(sh, gd)
	var place_tags: Array = _tribulation_place_tags()
	var stock_norm: Dictionary = {}
	for sk in stock.keys():
		stock_norm[str(sk)] = int(stock[sk])
	var diag_place: Array = []
	for dp in Array(player.diagram.get("placement", [])):
		diag_place.append(str(dp))
	var prep := {
		"ward": str(player.diagram.get("id", "")),
		"diagram_level": int(player.diagram.get("level", 0)),
		"diagram_placement": diag_place,
		"diagram_lay": bool(player.diagram.get("lay", true)),
		"place_id": str(player.location_id),
		"consumable_stock": stock_norm,
		"run_remaining": run_remaining,
		"run_pb_charges": run_pb_charges,
		"fight_stock_cap": stock_cap,
		"phu_bao_armed": bool(fight_prep.get("phu_bao_armed", false)),
		"offense_prep": valid_off_prep,
		"defense_prep": valid_def_prep,
	}
	var params := {
		"world_seed": seed_value,
		"char_id": player.id,
		"step": tk_step,
		"step_id": str(tk_step.get("id", "")),
		"player_profile": prof,
		"prep": prep,
		"place_tags": place_tags,
		"start_vitality": player.vitality,
		"abs_season": season_index(),
		"log_enabled": true,
		"diagram_apply_fn": diagram_apply_fn,
	}
	var tk: Dictionary = TribulationRunner.run(params, gd, tribulation_fight_fn)
	last_tribulation = tk
	if not bool(tk.get("ok", false)):
		lines.append("Heavenly Tribulation error: %s" % str(tk.get("error", "unknown")))
		return lines
	var end_m: Dictionary = Dictionary(tk.get("end_meters", {}))
	if not end_m.is_empty():
		player.save_fight_meters(end_m)
	for due in fuel_due:
		Diagrams.pay_fuel(db, due[0], int(due[1]))
	# W1 (Talismans #18 Rules 5a/5b/5d, AC-TL-15, AC-TK-20, AC-TK-53, EPIC.md W1):
	# Commit spent run_pb_charges (burning to ash at 0) and execute isolated (tribulation_id, "talisman_keep")
	# post-run p_keep rolls & universal multi-stack deductions on BOTH Survival AND Death,
	# strictly BEFORE _end_life() / db.items_on_death so spent charges never falsely persist into estate inheritance.
	var tal_settle: Dictionary = TribulationRunner.settle_talismans(db, player, gd, sh, tk, seed_value)
	tk["talisman_settlement"] = tal_settle
	sync_player()
	for w in Array(tk.get("waves", [])):
		lines.append(str(w.get("header", "")))
		lines.append("  -> %s (%s, %.1f s | HP %.0f/%.0f, Qi %.0f/%.0f)" % [
			"CLEARED" if bool(w.get("cleared", false)) else "FAILED",
			str(w.get("ending", "")), float(w.get("seconds", 0.0)),
			float(w.get("health_end", 0.0)), float(w.get("health_max", 0.0)),
			float(w.get("qi_end", 0.0)), float(w.get("qi_max", 0.0)),
		])
	# Spirit Beasts Rule 10 / AC-SB-14b / AC-TK-20: single post-run F6 companion outcome pass on isolated
	# keyed stream strictly before breakthrough or Continue-mode _end_life() succession holding (0 outer rng draws).
	if beasts != null and (not player.beasts.is_empty() or not player.insect_colonies.is_empty()):
		var f6_out: Dictionary = beasts.apply_tribulation_outcomes(player, sh, bool(tk.get("survived", false)), {
			"game_seed": seed_value,
			"tribulation_id": tk.get("tribulation_id", str(tk.get("step_id", ""))),
		})
		tk["companion_outcomes"] = f6_out
	if bool(tk.get("survived", false)):
		_record_milestone("player_tribulation_survived")
		var pts: int = CultivationRules.enter_next_realm(player, gd)
		var tb: Dictionary = Dictionary(tk.get("tempered_buff", {})).duplicate(true)
		if not tb.is_empty():
			tb["step_id"] = str(tk.get("step_id", ""))
			var replaced: bool = false
			for bi in player.tribulation_buffs.size():
				if str(Dictionary(player.tribulation_buffs[bi]).get("step_id", "")) == str(tb.step_id):
					player.tribulation_buffs[bi] = tb
					replaced = true
					break
			if not replaced:
				player.tribulation_buffs.append(tb)
		var boss_ids: Array = Array(tk.get("waves", [])).map(func(w): return str(w.get("boss_id", "")))
		var surv_text: String = str(gd.world_gen().history.texts.get("player_tribulation_survived", "{a} vượt qua Thiên Kiếp ({waves} đợt), tấn cấp {realm}."))
		surv_text = surv_text.replace("{a}", player.name).replace("{waves}", str(int(tk.waves_cleared))).replace("{realm}", str(next_realm.name))
		db.log_event(year, season, "player_tribulation_survived", surv_text, [player.id], [player.location_id], [], {
			"step_id": str(tk.step_id),
			"bosses": boss_ids,
			"waves_cleared": int(tk.waves_cleared),
			"cause": "tribulation",
		})
		_log("player_breakthrough", {"a": player.id, "realm": next_realm.name})
		var choices: Array = Array(tk.get("reward_choices", [])).duplicate(true)
		if not choices.is_empty():
			pending_tribulation_reward = {
				"step_id": str(tk.step_id),
				"choices": choices,
				"buff": tb.duplicate(true),
			}
		lines.append("*** HEAVENLY TRIBULATION CLEARED (%d/%d)! You are now %s. +%d Đạo Đồ points. Lifespan rises to %.0f. ***" % [
			int(tk.waves_cleared), int(tk.wave_count), gd.realm_label(player.realm_index, player.stage),
			pts, CultivationRules.lifespan(player, gd, sheet()).total])
		lines.append_array(_on_breakthrough_succeeded())
		lines.append_array(_raise_event_hook("on_tribulation_end", {
			"survived": true,
			"step_id": str(tk.step_id),
			"waves_cleared": int(tk.waves_cleared),
			"realm_index": player.realm_index,
		}))
		_events.append({
			"kind": "tribulation",
			"survived": true,
			"step_id": str(tk.step_id),
			"waves_cleared": int(tk.waves_cleared),
			"needs_reward": not choices.is_empty(),
		})
	else:
		var fb: Dictionary = Dictionary(tk.get("fatal_boss", {}))
		var fw: int = int(tk.get("fatal_wave", int(tk.get("waves_cleared", 0)) + 1))
		var fb_name: String = str(fb.get("name", str(fb.get("id", "?"))))
		var fail_text: String = str(gd.world_gen().history.texts.get("player_tribulation_failed", "{a} vẫn lạc dưới Thiên Kiếp tại đợt {wave} trước {boss}."))
		fail_text = fail_text.replace("{a}", player.name).replace("{wave}", str(fw)).replace("{boss}", fb_name)
		db.log_event(year, season, "player_tribulation_failed", fail_text, [player.id], [player.location_id], [], {
			"step_id": str(tk.step_id),
			"cause": "tribulation",
			"waves_cleared": int(tk.waves_cleared),
			"fatal_wave": fw,
			"fatal_boss": str(fb.get("id", "")),
			"fail_reason": str(tk.get("fail_reason", "")),
		})
		_end_life("Thiên Kiếp (%s, đợt %d)" % [fb_name, fw], "", "tribulation")
		_events.append({
			"kind": "tribulation",
			"survived": false,
			"step_id": str(tk.step_id),
			"waves_cleared": int(tk.waves_cleared),
			"fatal_wave": fw,
			"fatal_boss": fb_name,
		})
		lines.append("Heavenly Tribulation failed on wave %d against %s." % [fw, fb_name])
		lines.append_array(death_lines())
	return lines


## The player-only breakthrough_succeeded event: Mutation Awakening when capability #24 is held
## (linh-can.md rule 10). Only a formed variant is recorded.
func _on_breakthrough_succeeded() -> Array:
	_breakthrough_pha_canh_override = null
	if player != null and player.is_player:
		if not player.breakthrough_ages.has(player.realm_index):
			player.breakthrough_ages[player.realm_index] = maxf(0.0, float(player.age))
		if gd != null and player.realm_index == gd.realm_index("hoa_than") and player.hoa_than_root_tier == 0 and player.linh_can != null:
			player.hoa_than_root_tier = clampi(player.linh_can.base_count(), 1, 5)
	breakthrough_succeeded.emit(player.realm_index)
	_events.append({"kind": "breakthrough", "realm_index": player.realm_index})
	var unlocked_cols: Array = BeastKeeper.unlock_eligible_heirloom_colonies(player)
	if not unlocked_cols.is_empty():
		_notices.append("Heirloom insect colony unlocked (%d)." % unlocked_cols.size())
	if db != null and gd != null and player != null:
		_EventBudget.on_realm_change(db, gd, player, sheet())
		if quests != null:
			quests.on_reach(player, sheet(), year, season, {"season_idx": season_index()})
	if not player.has_capability(int(gd.attributes().linh_can.awakening_capability)):
		return []
	var formed: Array = player.linh_can.awakening_pass(gd, rng)
	var changes: Array = []
	for id in formed:
		changes.append({"what": "variant", "id": id, "from": 0, "to": player.linh_can.purity(id)})
	_log_root_changes("player_variant_awakened", changes)
	_codex_note_player_variants()
	return [TreasureEffects.variants_text(gd, player.linh_can, formed).strip_edges()] if not formed.is_empty() else []


## Opens a Đạo Đồ node; with [param walk_path] opens the whole shortest path.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func tree_allocate(node_id: int, walk_path: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var targets: Array = tree.path_to(player, gd, node_id) if walk_path else [node_id]
	if walk_path and targets.size() > player.tree_points:
		return {"ok": false, "lines": ["The route costs %d points; you have %d." % [targets.size(), player.tree_points]]}
	if targets.is_empty():
		return {"ok": false, "lines": ["Nothing to open (already open or unreachable)."]}
	if targets.size() > player.tree_points:
		return {"ok": false, "lines": ["Path needs %d points; you have %d." % [targets.size(), player.tree_points]]}
	var lines: Array = []
	for nid in targets:
		var check: Dictionary = tree.can_allocate(player, int(nid), gd)
		if not check.ok:
			lines.append("Cannot open #%d %s: %s" % [int(nid), tree.node(int(nid)).get("name", ""), check.reason])
			break
		var opened: Dictionary = tree.open_node(player, int(nid), gd)
		var nd: Dictionary = tree.node(int(nid))
		if (bool(nd.get("gated", false)) or int(nd.get("area_kind", -1)) == DaoDoTree.AREA_CHAOS) and str(nd.get("kind", "")) != "start" and int(nid) != 0:
			_record_milestone("dao_do_chaos_opened")
		lines.append("Opened #%d %s: %s" % [int(nid), nd.name, tree.describe_mods(int(nid), player.linh_can, gd)])
		for id in opened.road:
			lines.append("  %s purity +%s (now %s)." % [gd.element_label(str(id)), LinhCan.fmt(float(opened.road[id])), LinhCan.fmt(player.linh_can.purity(str(id)))])
		if int(opened.cap) > 0:
			lines.append("  Capability gained: %s. %s" % [gd.capability(int(opened.cap)).name, gd.capability(int(opened.cap)).desc])
	_sync_and_rate()
	return {"ok": true, "lines": lines}


## The starts the player's root may pick (Đạo Đồ rule 3), as {id, key, name, current}.
## Read-only. Never changes the world (ADR-0006 decision 1).
func tree_starts() -> Array:
	var out: Array = []
	var cur: int = tree.start_of_character(player)
	for sid in tree.starts_for(player.linh_can, gd):
		out.append({"id": sid, "key": str(tree.start_of[sid]), "name": str(tree.node(sid).name), "current": sid == cur})
	return out


## Changes the player's start to the start of [param key] (an element or variant id the root holds), allowed while no
## Dao mark has been opened yet: at birth, and after a migrated save (rule 19). Returns {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func tree_choose_start(key: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if player.tree_nodes.size() > 1:
		return {"ok": false, "lines": ["The start is fixed once a Dao mark is open."]}
	var sid: int = int(tree.starts.get(key, -1))
	if sid < 0 or not tree.starts_for(player.linh_can, gd).has(sid):
		return {"ok": false, "lines": ["Your root may start at: %s." % ", ".join(tree_starts().map(func(x): return x.key))]}
	player.tree_nodes = [sid]
	_sync_and_rate()
	return {"ok": true, "lines": ["You start at the %s (#%d)." % [str(tree.node(sid).name), sid]]}


## Points refunded to the player during a pre-v5 Đạo Đồ migration on this load (0 if not migrated).
## Read-only. Never changes the world (ADR-0006 decision 1).
func player_migration_refund_pts() -> int:
	return _player_migration_refund_pts


## Spends shared Đạo Đồ points on ranked nodes inside a cultivation-technique or item side tree,
## all or nothing (m2-gd-007, ADR-0004). Enforces blocking-modal guard, parent adjacency, rank caps,
## and shared unspent point pool with zero refunds/respec.
## Action. Returns {ok, tree_id, spent, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func side_tree_apply(tree_id: String, allocations: Array) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = SideTree.apply_allocations(player, gd, db, tree_id, allocations)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = player.tree_points
	return res


## Transactionally commits Đạo Đồ Cluster Mastery picks (`{cluster_id: mastery_id}` Dictionary or
## `[{cluster_id, mastery_id}]` Array) all-or-nothing via [method DaoDoMastery.apply_masteries].
## Enforces blocking-modal and ended-playthrough guards, logs a WorldDB `"dao_do_mastery"` event,
## syncs player/power/ratings caches via [method _sync_and_rate], and bumps [member state_revision].
## Action. Returns {ok, error, applied, budget, spent, remaining, masteries, ...}; a frontend calls it through run() (ADR-0006).
func tree_mastery_apply(picks: Variant) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		var g_lines: Array = Array(g.get("lines", []))
		var g_err: String = str(g_lines[0]) if not g_lines.is_empty() else "Action not allowed."
		var g_reason: String = _guard_reason(g)
		var g_budget: int = DaoDoMastery.points_total(player, gd) if (player != null and gd != null) else 0
		var g_spent: int = DaoDoMastery.points_spent(player) if player != null else 0
		var g_rem: int = maxi(0, g_budget - g_spent)
		return {
			"ok": false,
			"error": g_err,
			"reason": g_reason,
			"reason_code": g_reason,
			"applied": [],
			"budget": g_budget,
			"spent": g_spent,
			"remaining": g_rem,
			"mastery_points_left": g_rem,
			"masteries": player.dao_do_masteries.duplicate(true) if player != null else {},
			"lines": g_lines if not g_lines.is_empty() else [g_err],
		}
	if playthrough_status != KarmicRules.STATUS_ACTIVE:
		var end_err: String = "This life has ended. Use 'new' to begin another."
		var e_budget: int = DaoDoMastery.points_total(player, gd)
		var e_spent: int = DaoDoMastery.points_spent(player)
		var e_rem: int = maxi(0, e_budget - e_spent)
		return {
			"ok": false,
			"error": end_err,
			"reason": "life_ended",
			"reason_code": "life_ended",
			"applied": [],
			"budget": e_budget,
			"spent": e_spent,
			"remaining": e_rem,
			"mastery_points_left": e_rem,
			"masteries": player.dao_do_masteries.duplicate(true),
			"lines": [end_err],
		}
	var res: Dictionary = DaoDoMastery.apply_masteries(player, gd, tree, picks)
	var budget_now: int = DaoDoMastery.points_total(player, gd)
	var spent_now: int = DaoDoMastery.points_spent(player)
	var rem_now: int = DaoDoMastery.points_unspent(player, gd)
	if not bool(res.get("ok", false)):
		var err_msg: String = str(res.get("reason", "Invalid Cluster Mastery pick."))
		var fail_out: Dictionary = res.duplicate(true)
		fail_out["ok"] = false
		fail_out["error"] = err_msg
		fail_out["applied"] = []
		fail_out["budget"] = budget_now
		fail_out["spent"] = spent_now
		fail_out["remaining"] = rem_now
		fail_out["mastery_points_left"] = rem_now
		fail_out["masteries"] = player.dao_do_masteries.duplicate(true)
		if not fail_out.has("lines") or not (fail_out["lines"] is Array) or (fail_out["lines"] as Array).is_empty():
			fail_out["lines"] = [err_msg]
		return fail_out
	var applied_steps: Array = Array(res.get("applied", [])).duplicate(true)
	var batch_spent: int = int(res.get("spent", applied_steps.size()))
	var places_arr: Array = [player.location_id] if player.location_id != "" else []
	var names_arr := PackedStringArray()
	for st_v in applied_steps:
		if st_v is Dictionary:
			var sd: Dictionary = st_v as Dictionary
			names_arr.append(str(sd.get("name", sd.get("mastery_id", ""))))
	var ev_text: String = "%s attuned Cluster Mastery: %s." % [player.name, ", ".join(names_arr)]
	var eid: String = db.log_event(
		year, season, "dao_do_mastery",
		ev_text,
		[player.id], places_arr, [],
		{"applied": applied_steps, "batch_spent": batch_spent}
	)
	_sync_and_rate()
	var mastery_ev := {"kind": "dao_do_mastery", "applied": applied_steps, "world_event_id": eid}
	_events.append(mastery_ev)
	return {
		"ok": true,
		"error": "",
		"reason": "",
		"reason_code": "",
		"applied": applied_steps,
		"batch_spent": batch_spent,
		"budget": budget_now,
		"spent": spent_now,
		"remaining": rem_now,
		"mastery_points_left": rem_now,
		"masteries": player.dao_do_masteries.duplicate(true),
		"world_event_id": eid,
		"lines": Array(res.get("lines", [])).duplicate(),
	}


## Commits a Way Glimpse pick (or `""` to decline) from [member pending_way_glimpse]
## (design/gdd/dao.md Rules 5-6, Edge Cases, AC-DAO-14, AC-DAO-17; ADR-0016 Decision 3).
## Validates active life and pending offer directly (bypassing `_guard`), opens the chosen Way with
## free `start_id = 0` and writes one WorldDB event, or declines on `""` consuming the realm's
## allowance while leaving offered Ways eligible in future realms.
## Action. Returns {ok, way_id, declined, realm, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func way_pick_glimpse(way_id: String) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No game in progress. Use 'new'."]}
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return {"ok": false, "reason": "life_ended", "lines": ["This life has ended. Use 'new' to begin another."]}
	if pending_way_glimpse.is_empty():
		return {"ok": false, "reason": "no_pending_way_glimpse", "lines": ["No Way Glimpse offer is waiting."]}
	var realm_i: int = int(pending_way_glimpse.get("realm", player.realm_index))
	var offer: Array = Array(pending_way_glimpse.get("offer", []))
	var slot_key: String = str(pending_way_glimpse.get("slot_key", "")).strip_edges()
	if slot_key == "":
		slot_key = str(realm_i)
	var is_avatar_slot: bool = (slot_key == DaoWay.AVATAR_GLIMPSE_KEY)
	if way_id == "":
		player.way_glimpses_used[slot_key] = true
		pending_way_glimpse = {}
		_sync_and_rate()
		var dec_ev := {"kind": "way_glimpse_declined", "realm": realm_i}
		if is_avatar_slot:
			dec_ev["slot_key"] = slot_key
		_events.append(dec_ev)
		return {
			"ok": true,
			"way_id": "",
			"declined": true,
			"realm": realm_i,
			"slot_key": slot_key,
			"is_avatar": is_avatar_slot,
			"lines": ["You let the glimpse of The Way fade (this realm's glimpse is spent)."],
			"events": [dec_ev],
		}
	if not offer.has(way_id):
		return {"ok": false, "reason": "invalid_way", "lines": ["'%s' is not among the offered Ways." % way_id]}
	var w: Dictionary = DaoWay.way(gd, way_id)
	if w.is_empty():
		return {"ok": false, "reason": "unknown_way", "lines": ["Unknown Way '%s'." % way_id]}
	if player.ways_unlocked.has(way_id):
		return {"ok": false, "reason": "already_unlocked", "lines": ["You have already glimpsed %s." % str(w.get("name", way_id))]}
	var way_cap: int = DaoWay.max_ways(player, gd)
	if player.ways_unlocked.size() >= way_cap:
		return {"ok": false, "reason": "way_cap_reached", "lines": ["You have reached your maximum of %d Ways." % way_cap]}
	var start_id: int = int(w.get("start_id", 0))
	player.ways_unlocked.append(way_id)
	player.way_nodes_open[way_id] = [start_id]
	player.way_glimpses_used[slot_key] = true
	if is_avatar_slot:
		player.avatar_way_id = way_id
	pending_way_glimpse = {}
	var way_name: String = str(w.get("name", way_id))
	var places_arr: Array = [player.location_id] if player.location_id != "" else []
	var ev_data := {"way_id": way_id, "way_name": way_name, "realm": realm_i}
	if is_avatar_slot:
		ev_data["slot_key"] = slot_key
		ev_data["is_avatar"] = true
	var eid: String = db.log_event(
		year, season, "dao_glimpse",
		"%s glimpsed %s." % [player.name, way_name],
		[player.id], places_arr, [],
		ev_data
	)
	_sync_and_rate()
	var pick_ev := {"kind": "way_glimpsed", "way_id": way_id, "realm": realm_i, "world_event_id": eid}
	if is_avatar_slot:
		pick_ev["slot_key"] = slot_key
		pick_ev["is_avatar"] = true
	_events.append(pick_ev)
	var title_s: String = str(w.get("title", ""))
	var line: String = "You glimpsed %s (%s)." % [way_name, title_s] if title_s != "" else "You glimpsed %s." % way_name
	return {
		"ok": true,
		"way_id": way_id,
		"declined": false,
		"realm": realm_i,
		"slot_key": slot_key,
		"is_avatar": is_avatar_slot,
		"world_event_id": eid,
		"lines": [line],
		"events": [pick_ev],
	}


## Allocates ordered Way nodes all-or-nothing at `dao_node_cost` (2 pts/node) from the shared
## Đạo Đồ skill-point pool (ADR-0016 Decision 2, AC-DAO-07, 08, 14, 23).
## Enforces blocking-modal guard (`_guard_mutating`), adjacency, rival exclusion, shared-minor
## deduplication, WorldDB capstone logging (1 per capstone, 0 for last non-capstone), `_sync_and_rate()`,
## and `state_revision` bump.
## Action. Returns {ok, way_id, spent, points_left, state, nodes_opened, capstones_bought, world_events, lines};
## a frontend calls it through run() (ADR-0006).
func way_apply(way_id: String, node_ids: Array) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = DaoWay.apply_allocations(player, gd, db, way_id, node_ids, year, season)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	res["points_left"] = player.tree_points
	return res


## Sets the player's start: [param key]'s if the root holds it, else the strongest element's (rule 3).
func _choose_start(key: String) -> void:
	var sid: int = int(tree.starts.get(key, -1))
	if sid < 0 or not tree.starts_for(player.linh_can, gd).has(sid):
		sid = tree.npc_start(player.linh_can, gd)
	player.tree_nodes = [sid] if sid >= 0 else []
	player.tree_baseline = DaoDoTree.BASELINE


func _start_line() -> String:
	var sid: int = tree.start_of_character(player)
	var others: Array = tree_starts().filter(func(x): return not x.current)
	var s: String = "Đạo Đồ start: %s (#%d)." % [str(tree.node(sid).get("name", "?")), sid]
	if not others.is_empty():
		s += " Before opening a Dao mark you may move it: 'tree start <%s>'." % "|".join(others.map(func(x): return x.key))
	return s


## Buys one unit of an item from the market here (0 seasons, Look-only locked via `_guard_mutating`).
## Passes the post-merge `bought_id` to `_codex_note_item()` (market.md Rule 8, AC-MK-09a).
## Action. Returns {ok, reason, item_id, lines, ...}; a frontend calls it through run() (ADR-0006).
func buy(item_id: String) -> Dictionary:
	return buy_bulk(item_id, 1)


## Buys [param qty] units of [param item_id] from the market here (0 seasons, Look-only locked via `_guard_mutating`).
## Passes the post-merge `bought_id` to `_codex_note_item()` (market.md Rule 8, AC-MK-09a).
## Action. Returns {ok, reason, item_id, qty, unit_price, total_price, lines}; a frontend calls it through run() (ADR-0006).
func buy_bulk(item_id: String, qty: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = market.buy_bulk(player, sheet(), player.location_id, item_id, qty)
	var bought_id: String = str(r.get("item_id", item_id))
	if bool(r.get("ok", false)):
		_codex_note_item(db.get_record("items", bought_id))
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate()
	out["lines"] = [str(r.get("message", ""))]
	return out


## Sells one unit of an owned item at the market here (0 seasons, Look-only locked via `_guard_mutating`).
## Action. Returns {ok, reason, lines, ...}; a frontend calls it through run() (ADR-0006).
func sell(item_id: String, opts: Dictionary = {}) -> Dictionary:
	return sell_bulk(item_id, 1, opts)


## Sells [param qty] units of an owned item at the market here using exact iterative Formula F2 slippage
## (0 seasons, Look-only locked via `_guard_mutating`).
## Action. Returns {ok, reason, paid, offer_raw, capped, lines, ...}; a frontend calls it through run() (ADR-0006).
func sell_bulk(item_id: String, qty: int, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = market.sell_bulk(player, sheet(), player.location_id, item_id, qty, opts)
	if bool(r.get("ok", false)):
		if player.natal_item_id == item_id and db.get_record("items", item_id).is_empty():
			Refinery.handle_natal_item_removed(gd, player, item_id, false)
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate()
	out["lines"] = [str(r.get("message", ""))]
	return out


## Sells an unbound, `charges >= 1` *Phù Bảo* via exact 3-branch collector resale (market.md F4, AC-MK-08b;
## 0 seasons, Look-only locked via `_guard_mutating`).
## Action. Returns {ok, reason, branch, paid, offer_raw, capped_offer, lines, ...}; a frontend calls it through run() (ADR-0006).
func sell_phu_bao_collector(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = market.sell_phu_bao_collector(player, player.location_id, item_id, opts)
	if bool(r.get("ok", false)):
		if player.natal_item_id == item_id and db.get_record("items", item_id).is_empty():
			Refinery.handle_natal_item_removed(gd, player, item_id, false)
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate()
	out["lines"] = [str(r.get("message", ""))]
	return out


## Ensures both Tier-1 market shelves and Tier-2 *Vạn Bảo Lâu* Pavilion Showcase are stocked/refreshed
## at [param place_id] using per-life ADR-0002 keyed streams (zero draws from [member rng]).
func _ensure_market_and_pavilion(place_id: String) -> void:
	if market == null or player == null:
		return
	market.ensure_stock(rng, place_id, year, player.realm_index, player.linh_can, seed_value)
	_MarketPavilion.refresh_showcase(gd, db, place_id, year, seed_value)


## Pawns one unit of an owned Tier-2 treasure at the *Vạn Bảo Lâu* Pavilion Desk here
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b).
## Action. Returns {ok, reason, paid, offer_raw, capped_offer, capped, dest_bucket, dest_place_id, lines, ...};
## a frontend calls it through run() (ADR-0006).
func pawn_item(item_id: String, confirmed_flags: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketPavilion.pawn_item(gd, db, player, player.location_id, item_id, year, confirmed_flags, season)
	if bool(r.get("ok", false)):
		if player.natal_item_id == item_id and db.get_record("items", item_id).is_empty():
			Refinery.handle_natal_item_removed(gd, player, item_id, false)
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Buys an appraised Tier-2 treasure from the *Vạn Bảo Lâu* Showcase here at 1.80× V_appraised
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b).
## Action. Returns {ok, reason, item_id, price, v_appraised, origin_market, lines, ...};
## a frontend calls it through run() (ADR-0006).
func buy_showcase(item_id: String, confirmed: Variant = true) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketPavilion.buy_showcase(gd, db, player, player.location_id, item_id, confirmed)
	var bought_id: String = str(r.get("item_id", item_id))
	if bool(r.get("ok", false)):
		_codex_note_item(db.get_record("items", bought_id))
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Commits a Tier-2 Direct NPC Barter exchange (*Dĩ Vật Dịch Vật*) with [param npc_id]
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2B, Formula F7, AC-MK-13b).
## Action. Returns {ok, reason, given_ids, received_ids, npc_equipped_ids, player_boot, npc_boot,
## leak_ids, lines, ...}; a frontend calls it through run() (ADR-0006).
func commit_barter(
	npc_id: String,
	player_ids: Array,
	npc_ids: Array,
	boot_dir: String = "",
	boot_amt: int = 0,
	confirmed: Variant = true
) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketBarter.commit_barter(
		gd,
		db,
		player,
		npc_id,
		player_ids,
		npc_ids,
		boot_dir,
		boot_amt,
		year,
		season,
		seed_value,
		confirmed,
		builds
	)
	if bool(r.get("ok", false)):
		for rid in Array(r.get("received_ids", [])):
			var r_id_s: String = str(rid)
			if r_id_s != "":
				_codex_note_item(db.get_record("items", r_id_s))
		if player.natal_item_id != "":
			var nat_it: Dictionary = db.get_record("items", player.natal_item_id)
			if nat_it.is_empty() or str(nat_it.get("owner_id", "")) != player.id:
				Refinery.handle_natal_item_removed(gd, player, player.natal_item_id, false)
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Consigns one unit (`qty == 1` split) of an owned Tier-2 treasure to an announced Periodic Auction
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2C, AC-MK-13d).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func consign_auction_item(
	auction_id: String,
	item_id: String,
	reserve: int,
	confirmed_flags: Dictionary = {}
) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.consign_item(
		gd, db, player, player.location_id, auction_id, item_id, reserve,
		season_index(), seed_value, confirmed_flags, builds
	)
	if bool(r.get("ok", false)):
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Cancels a pending player consignment before the Auction opens (`0` penalty, refunds deposit; 0 seasons).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func cancel_auction_consignment(auction_id: String, item_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.cancel_consignment(db, player, auction_id, item_id)
	if bool(r.get("ok", false)):
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Enters an `"open"` Periodic Auction at the player's current settlement in `0` seasons (AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_enter(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_enter(gd, db, player, auction_id, season_index(), builds)
	if bool(r.get("ok", false)):
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Submits a turn-stepped English bid in an attended `"open"` Auction (0 seasons; market.md F8, AC-MK-13d).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_bid(auction_id: String, bid_amount: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var money := MoneyLedger.new(db, player)
	var r: Dictionary = _MarketAuctions.auction_bid(gd, db, money, player, auction_id, bid_amount, season_index(), builds)
	if bool(r.get("ok", false)):
		if bool(r.get("lot_settled", false)):
			var st: Dictionary = r.get("settlement", {}) as Dictionary
			if str(st.get("winner_id", "")) == player.id:
				_record_milestone("auction_lot_won")
				var iid: String = str(st.get("item_id", ""))
				if iid != "":
					_codex_note_item(db.get_record("items", iid))
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Passes on the active lot (or advances a Consignor Spectator lot) in an attended Auction (0 seasons).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_pass(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var money := MoneyLedger.new(db, player)
	var r: Dictionary = _MarketAuctions.auction_pass(gd, db, money, player, auction_id, season_index(), builds)
	if bool(r.get("ok", false)):
		if bool(r.get("lot_settled", false)):
			var st: Dictionary = r.get("settlement", {}) as Dictionary
			if str(st.get("winner_id", "")) == player.id:
				_record_milestone("auction_lot_won")
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Leaves an attended `"open"` Auction early (`Back to map`), clearing remaining lots immediately via
## `MoneyLedger.new(db, player)` (0 seasons; AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_leave(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var money := MoneyLedger.new(db, player)
	var r: Dictionary = _MarketAuctions.auction_leave(gd, db, money, player, auction_id, season_index(), builds)
	if bool(r.get("ok", false)):
		for raw_st in Array(r.get("settled_lots", [])):
			if raw_st is Dictionary and str((raw_st as Dictionary).get("winner_id", "")) == player.id:
				_record_milestone("auction_lot_won")
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## Collects items from the non-decaying Place Claim Box (`"claim:<place_id>:<player_id>"`) in `0` seasons
## (allowed even when market is Embargoed/Closed; enforces `AC-TG-45` carry capacity; AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func collect_claim_box(place_id: String = "", item_ids: Array = []) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var eff_pid: String = place_id if place_id != "" else player.location_id
	var r: Dictionary = _MarketAuctions.collect_claim_box(gd, db, player, eff_pid, item_ids)
	if bool(r.get("ok", false)):
		for cid in Array(r.get("collected_ids", [])):
			var s_cid: String = str(cid)
			if s_cid != "":
				_codex_note_item(db.get_record("items", s_cid))
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(true)
	out["lines"] = [str(r.get("message", ""))]
	return out


## NPC Traits F3: at the player's first meeting with [param npc], its attitude to the player starts at att0 (its
## opinion of the player from traits, ties and sect, plus a quarter of the player's standing with its sect). Later
## meetings change nothing here (Quests' attitude rules take over).
## Internal: a frontend never calls it (ADR-0006 decision 2).
func meet(npc: Dictionary) -> void:
	if Ties.enabled(gd):   # NPC Relationships rule 6: the met list; someone pushed off it is tested at the next S8b
		var m: Dictionary = Ties.met_after(gd, player.met_list, str(npc.id))
		player.met_list = m.list
		for x in m.dropped:
			TieTick.enqueue(db, {"kind": "notability", "pid": str(x)})
		sync_player()
	var st: float = 0.0
	if str(npc.get("sect_id", "")) != "":
		st = sect_members.standing(str(npc.sect_id), player.id)
	var prec: Dictionary = db.get_record("people", player.id)
	if prec.is_empty():
		prec = player.to_dict()
	NpcTraits.first_meeting(gd, db, npc, prec, st, int(gd.session().talk.hostile_threshold))
	var ck: String = str(npc.get("cast_key", ""))
	if ck != "":
		_codex_note(Codex.BOOK_CAST, ck, CodexStore.LEVEL_SEEN)
	var n_lc: Variant = npc.get("linh_can", {})
	if n_lc is Dictionary:
		for vid in Dictionary((n_lc as Dictionary).get("variants", {})).keys():
			_codex_note(Codex.BOOK_VARIANTS, str(vid), CodexStore.LEVEL_SEEN)


## Executes an NPC Interaction & Dialogue (#30) verb (17 base verbs + 19 trait [code]verb:[/code] hooks)
## against [param person_id]. Returns [code]{ok, accepted, lines, reply, effect_lines, voice_meta, ...}[/code].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func interact(person_id: String, verb_id: String, opts: Dictionary = {}) -> Dictionary:
	var is_mutating_trade: bool = verb_id == "trade" and str(opts.get("trade_action", "browse")) != "browse"
	var g: Dictionary = _guard_mutating() if is_mutating_trade else _guard(false)
	if not g.ok:
		return g
	if has_pending_mercy():
		return {"ok": false, "reason": "event_waiting", "lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))]}
	var bonds_before: Dictionary = _player_pinned_bond_snapshot()
	var prev_sect_id: String = player.sect_id
	var prev_sect_rank: String = player.sect_rank
	var res: Dictionary = interactions.execute(self, person_id, verb_id, opts)
	if bool(res.get("ok", false)):
		if player.sect_id != "" and prev_sect_id != player.sect_id:
			player.ever_joined_sect = true
		if player.sect_rank == "tong_chu" and prev_sect_rank != "tong_chu":
			_record_milestone("sect_leader_or_founded")
		_check_new_pinned_bond_milestone(bonds_before)
		if is_mutating_trade and bool(res.get("accepted", false)):
			var t_act: String = str(opts.get("trade_action", ""))
			if t_act == "buy":
				var bought_tid: String = str(res.get("item_id", ""))
				if bought_tid != "":
					_codex_note_item(db.get_record("items", bought_tid))
			elif t_act == "barter":
				for rid in Array(res.get("received_ids", [])):
					var r_id_s: String = str(rid)
					if r_id_s != "":
						_codex_note_item(db.get_record("items", r_id_s))
		if player.natal_item_id != "":
			var nat_it: Dictionary = db.get_record("items", player.natal_item_id)
			if nat_it.is_empty() or str(nat_it.get("owner_id", "")) != player.id:
				Refinery.handle_natal_item_removed(gd, player, player.natal_item_id, false)
	sync_player()
	_bump_state_revision()
	return res


## Backwards-compatible greeting helper delegating cleanly to [method interact].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func greet(person_id: String) -> Dictionary:
	return interact(person_id, "greet")


## Talks to a person at the same place (once per season each).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func talk(npc_id: String, player_line: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if has_pending_mercy():
		return {"ok": false, "reason": "event_waiting", "lines": ["An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill." % str(pending_mercy.get("title", "duel"))]}
	var npc: Dictionary = db.get_record("people", npc_id)
	if npc.is_empty() or not npc.alive or npc.get("is_player", false):
		return {"ok": false, "lines": ["No living person %s." % npc_id]}
	if str(npc.location_id) != player.location_id:
		return {"ok": false, "lines": ["%s is not here." % npc.name]}
	if npc.get("is_beast", false):
		return {"ok": false, "lines": ["%s only growls." % npc.name]}
	if int(npc.get("last_talk_season", -1)) == season_index():
		return {"ok": false, "lines": ["You already spoke with %s this season." % npc.name]}
	meet(npc)   # before the talk is noted: a past talk counts as a meeting
	npc["last_talk_season"] = season_index()
	var ctx: Dictionary = event_context()
	var r: Dictionary = narrator.talk(npc, ctx, player_line, rng)
	var cfg: Dictionary = gd.session().talk
	var change: int = clampi(int(r.attitude_change), -int(cfg.attitude_change_max), int(cfg.attitude_change_max))
	npc["attitude"] = clampi(int(npc.get("attitude", 0)) + change, int(cfg.relationship_min), int(cfg.relationship_max))
	var lines: Array = [r.reply]
	if r.rumor_id != "":
		var ent: Dictionary = db.lookup(r.rumor_id)
		lines.append("  (hint: %s %s — 'db show %s')" % [r.rumor_id, str(ent.get("name", ent.get("text", ""))).substr(0, 60), r.rumor_id])
	lines.append("  [%s | attitude %+d -> %d]%s" % [r.source, change, int(npc.attitude), (" " + r.error) if r.error != "" else ""])
	return {"ok": true, "lines": lines}


## Resolves the pending event with choice [param index] (0-based).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func choose(index: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if not has_pending_event():
		return {"ok": false, "lines": ["No event is waiting."]}
	var check: Dictionary = resolver.can_choose(player, pending_event, index)
	if not check.ok:
		return {"ok": false, "lines": ["Cannot choose that: %s." % check.reason]}
	var event: Dictionary = pending_event
	var ev_src_pre: String = str(event.get("source", ""))
	var ev_toggles: Dictionary = _effective_event_toggles_for(index)
	var sh: StatSheet = sheet()
	var beasts_before: int = player.beasts.size()
	var player_realm_before: int = player.realm_index
	var prev_sect_id: String = player.sect_id
	var prev_sect_rank: String = player.sect_rank
	var bonds_before: Dictionary = _player_pinned_bond_snapshot()
	var combat_enemy_realm: int = -1
	var combat_sit: String = "foreseen"
	if index >= 0 and index < event.choices.size() and event.choices[index] is Dictionary:
		var ch_chk: Dictionary = Dictionary((event.choices[index] as Dictionary).get("check", {}))
		if str(ch_chk.get("type", "")) == "combat":
			combat_sit = str(ch_chk.get("situation", "foreseen")).strip_edges().to_lower()
			var enemy_id_chk: String = str(ch_chk.get("enemy", ""))
			if enemy_id_chk != "" and db.has_record("people", enemy_id_chk):
				combat_enemy_realm = int(db.get_record("people", enemy_id_chk).get("realm_index", -1))
	var result: Dictionary
	var story: Dictionary
	if event_engine != null:
		var emit_fe: bool = ev_src_pre != "template:provoke_duel" and not ev_src_pre.begins_with("interaction:")
		result = event_engine.resolve_event(player, sh, rng, event, index, year, season, {
			"map_knowledge": knowledge,
			"emit_fight_end_hook": emit_fe,
			"event_talisman_toggles": ev_toggles,
			"fight_prep": _effective_fight_prep(combat_sit),
			"game_seed": str(seed_value),
		})
		story = narrator.narrate(event, index, result)
		var log_id: String = str(result.get("event_log_id", ""))
		if log_id != "":
			var ev_log: Dictionary = db.get_record("events", log_id)
			if not ev_log.is_empty():
				var ev_data: Dictionary = Dictionary(ev_log.get("data", {}))
				ev_data["narration"] = story.text
				if pending_meta.has("source") and str(ev_data.get("source", "")) == "":
					ev_data["source"] = pending_meta.get("source", "")
				ev_log["data"] = ev_data
	else:
		result = resolver.resolve(player, sh, rng, event, index, {
			"event_talisman_toggles": ev_toggles,
			"fight_prep": _effective_fight_prep(combat_sit),
			"game_seed": str(seed_value),
		})
		story = narrator.narrate(event, index, result)
		var people: Array = [player.id]
		if str(event.get("npc_id", "")) != "":
			people.append(event.npc_id)
		db.log_event(year, season, "story", "%s — %s: %s" % [event.title, event.choices[index].label, "thành công" if result.success else "thất bại"],
			people, [event.place_id], result.items, {"narration": story.text, "effects": result.lines, "source": pending_meta.get("source", "")})
	if bool(result.get("co_duyen_granted", false)):
		co_duyen_used[player_realm_before] = int(co_duyen_used.get(player_realm_before, 0)) + 1
		_log("player_co_duyen", {"a": player.id, "place": player.location_id})
	if combat_enemy_realm >= player_realm_before + 1 and bool(result.get("success", false)) and not bool(result.get("died", false)):
		_record_milestone("cross_realm_win")
	if player.sect_id != "" and prev_sect_id != player.sect_id:
		player.ever_joined_sect = true
	if player.sect_rank == "tong_chu" and prev_sect_rank != "tong_chu":
		_record_milestone("sect_leader_or_founded")
	_check_new_pinned_bond_milestone(bonds_before)
	# AC-WG-56: sync uncovered hidden chronicles into the profile Codex History book.
	for raw_cid in Array(result.get("uncovered_chronicles", [])):
		var cid: String = str(raw_cid)
		if cid != "" and codex != null:
			_codex_note(Codex.BOOK_HISTORY, cid, CodexStore.LEVEL_KNOWN)
	if player.beasts.size() > beasts_before:
		_record_milestone("beasts")
		for bi in range(beasts_before, player.beasts.size()):
			var brec: Dictionary = db.get_record("people", str(player.beasts[bi]))
			var bkey: String = str(brec.get("cast_key", brec.get("species", "")))
			if bkey != "":
				_codex_note(Codex.BOOK_BEASTS, bkey, CodexStore.LEVEL_KNOWN)
	for gained_iid in Array(result.get("items", [])):
		_codex_note_item(db.get_record("items", str(gained_iid)))
	var ev_src: String = str(event.get("source", ""))
	if ev_src == "template:loan_collection" and index == 0 and bool(result.success):
		InteractionService.mark_loans_repaid(db, player.id, str(event.npc_id))
	elif ev_src.begins_with("template:tien_kiep_") and index == 0 and bool(result.success) and str(event.get("npc_id", "")) != "" and Ties.enabled(gd):
		var sk_tie: String = "rival" if ev_src == "template:tien_kiep_cuu_thu" else "friend"
		TieTick.enqueue(db, {"kind": "soft", "holder": str(event.npc_id), "other": player.id, "sk": sk_tie, "delta": 25, "cause": {"kind": "past_life"}})
	var lines: Array = ["> " + str(event.choices[index].label), ""]
	lines.append(story.text)
	lines.append("")
	for l in result.lines:
		lines.append("  " + l)
	if story.error != "":
		lines.append("  (%s)" % story.error)
	# Template Quests (#31): advance linked quest event stage if this event belonged to a quest.
	var qid_ev: String = str(event.get("quest_id", ""))
	if qid_ev != "" and quests != null and not bool(result.died):
		var q_res: Dictionary = quests.trigger_stage_event(player, sheet(), rng, qid_ev, {
			"event_result": bool(result.success),
			"year": year,
			"season": season,
			"season_idx": season_index(),
		})
		if bool(q_res.get("stage_completed", false)):
			lines.append("  Quest stage advanced (%s)." % qid_ev)
	# Post-duel Mercy (Event Engine Rule 17, AC-EV-30; Dialogue #30 provoke_duel compatibility).
	var mercy_id: String = str(result.get("mercy_npc_id", result.get("mercy_target_id", "")))
	if mercy_id != "" and not bool(result.died):
		if ev_src == "template:provoke_duel":
			pending_event = InteractionService.build_mercy_event(db, player, mercy_id, player.location_id, year)
			pending_meta = {"source": "interaction:mercy_choice", "warnings": [], "llm_error": ""}
		else:
			pending_event = {}
			pending_meta = {}
			pending_mercy = {
				"event": event.duplicate(true),
				"choice_index": index,
				"target_id": mercy_id,
				"title": str(event.get("title", "")),
			}
	else:
		pending_event = {}
		pending_meta = {}
	_event_talisman_toggles = {}
	# The Way (#39, ADR-0016 Decision 3): surface pending_way_glimpse if dao_glimpse resolved cleanly.
	var glimpse_res: Dictionary = Dictionary(result.get("dao_glimpse", {}))
	if not glimpse_res.is_empty() and not bool(result.died):
		pending_way_glimpse = glimpse_res.duplicate(true)
		for rev_ev in Array(result.get("events", [])):
			if rev_ev is Dictionary:
				_events.append((rev_ev as Dictionary).duplicate(true))
	if result.died:
		var killer_id: String = str(event.get("npc_id", "")) if str(event.choices[index].check.type) == "combat" else ""
		var ckey: String = "duel" if killer_id != "" else "event"
		_end_life(player.death_cause, killer_id, ckey)
		lines.append_array(death_lines())
	elif not has_pending_event() and not has_pending_mercy() and not has_pending_way_glimpse() and event_engine != null:
		# AC-EV-43: drain any queued hook/follow-up under the season pacing cap after resolution.
		var next_ev: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
		if not next_ev.is_empty():
			lines.append_array(_activate_engine_event(next_ev, {"queued": true}))
	_sync_and_rate()
	return {
		"ok": true,
		"lines": lines,
		"dao_glimpse": pending_way_glimpse.duplicate(true),
		"talisman_used": Array(result.get("talisman_used", [])),
		"talisman_unslotted": Array(result.get("talisman_unslotted", [])),
	}


## Resolves the pending post-duel cultivator Mercy choice (Event Engine Rule 17, AC-EV-30).
## [param kill] == false spares the foe ([code]spared_by[/code] flag); true kills via [WorldTicker].
## Action. Returns {ok, lines, killed, target_id}; a frontend calls it through run() (ADR-0006).
func choose_mercy(kill: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if not has_pending_mercy():
		if has_pending_event() and str(pending_event.get("source", "")) == "interaction:mercy_choice":
			return choose(1 if kill else 0)
		return {"ok": false, "lines": ["No mercy decision is waiting."]}
	var target_id: String = str(pending_mercy.get("target_id", ""))
	var mres: Dictionary = resolver.resolve_mercy(player, target_id, kill, year, season)
	pending_mercy = {}
	if event_engine != null and not has_pending_event():
		event_engine.busy = false
	var lines: Array = Array(mres.get("lines", [])).duplicate()
	if not has_pending_event() and event_engine != null and not life_over:
		var next_ev: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
		if not next_ev.is_empty():
			lines.append_array(_activate_engine_event(next_ev, {"queued": true}))
	_sync_and_rate()
	return {
		"ok": bool(mres.get("ok", true)),
		"killed": bool(mres.get("killed", false)),
		"target_id": target_id,
		"lines": lines,
	}


# --- Template Quests (#31) Actions (ADR-0006) ----------------------------------------

## Accepts an offered or board quest [param quest_id] (Quests Rule 7, AC-QS-01, AC-QS-44).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_accept(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.accept(player, quest_id, season_index(), {
		"year": year,
		"place_id": player.location_id,
	})
	_sync_and_rate()
	var lines: Array = []
	if bool(res.get("ok", false)):
		var q: Dictionary = Dictionary(res.get("quest", {}))
		lines.append("Accepted quest: %s [%s]." % [str(q.get("name", quest_id)), str(q.get("id", quest_id))])
	else:
		lines.append("Cannot accept quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))])
	res["lines"] = lines
	return res


## Declines an open person/sect quest offer [param quest_id] (Quests Rule 7, AC-QS-45..47).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_decline(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.decline(quest_id, season_index(), year)
	_sync_and_rate()
	var lines: Array = []
	if bool(res.get("ok", false)):
		lines.append("Declined quest offer '%s'." % quest_id)
	else:
		lines.append("Cannot decline quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))])
	res["lines"] = lines
	return res


## Abandons an active quest [param quest_id] (or drops an orphaned quest with no penalty; AC-QS-49, AC-QS-53).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_abandon(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.abandon(player, quest_id, year, season, {"season_idx": season_index()})
	_sync_and_rate()
	var lines: Array = []
	if bool(res.get("ok", false)):
		lines.append("Abandoned quest '%s'." % quest_id)
	else:
		lines.append("Cannot abandon quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))])
	res["lines"] = lines
	return res


## Drops an orphaned quest [param quest_id] cleanly with no penalty (Quests Rule 10, AC-QS-53).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_drop(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.drop_orphaned(player, quest_id, year, season, {"season_idx": season_index()})
	_sync_and_rate()
	var lines: Array = []
	if bool(res.get("ok", false)):
		lines.append("Dropped orphaned quest '%s'." % quest_id)
	else:
		lines.append("Cannot drop quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))])
	res["lines"] = lines
	return res


## Submits [param item_id] (or linh thạch when empty) for a [code]deliver[/code] quest stage (1 season; AC-QS-61).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func quest_deliver(quest_id: String, item_id: String = "") -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.submit_deliver(player, quest_id, item_id, year, season, {"season_idx": season_index()})
	if not bool(res.get("ok", false)):
		res["lines"] = ["Cannot deliver for quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
		return res
	var lines: Array = ["Delivered item for quest '%s'." % quest_id]
	if bool(res.get("action_spent", true)) and not life_over:
		var p: Dictionary = _pass_season("")
		lines.append_array(_news_lines(p.news))
		if p.died:
			lines.append_array(death_lines())
	_sync_and_rate()
	res["lines"] = lines
	return res


## Spends one season on a quest's [code]mission[/code] stage with [code]mission_income = 0[/code] (AC-QS-62, AC-QS-69).
## Action. Returns {ok, lines, mission_income, ...}; a frontend calls it through run() (ADR-0006).
func quest_mission(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "mission_income": 0, "lines": ["Quest service is unavailable."]}
	var res: Dictionary = quests.run_mission_stage(player, quest_id, year, season, {"season_idx": season_index()})
	if not bool(res.get("ok", false)):
		res["lines"] = ["Cannot work mission stage for '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
		return res
	var lines: Array = ["Worked quest mission stage (%d/%d season(s), 0 mission income)." % [
		int(res.get("seasons_done", 1)), int(res.get("seasons_needed", 1))]]
	var p: Dictionary = _pass_season("")
	lines.append_array(_news_lines(p.news))
	if p.died:
		lines.append_array(death_lines())
	_sync_and_rate()
	res["mission_income"] = 0
	res["lines"] = lines
	return res


## Starts the current [code]event[/code] or [code]defeat[/code] stage of [param quest_id] (1 season).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func quest_start_stage(quest_id: String) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if quests == null:
		return {"ok": false, "reason": "quests_unavailable", "lines": ["Quest service is unavailable."]}
	var q: Dictionary = quests.get_quest(quest_id)
	if q.is_empty() or not (str(q.get("state", "")) in ["active", "orphaned"]):
		return {"ok": false, "reason": "quest_not_active", "lines": ["Quest '%s' is not active." % quest_id]}
	var plan_q: Dictionary = Dictionary(q.get("plan", q))
	var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
	var st_idx: int = clampi(int(q.get("stage", 1)) - 1, 0, maxi(0, stages.size() - 1))
	if stages.is_empty():
		return {"ok": false, "reason": "no_stages", "lines": ["Quest '%s' has no stages." % quest_id]}
	var st: Dictionary = Dictionary(stages[st_idx])
	var kind: String = str(st.get("kind", ""))
	if kind == "event":
		var res: Dictionary = quests.trigger_stage_event(player, sheet(), rng, quest_id, {
			"auto_pass": false,
			"year": year,
			"season": season,
			"season_idx": season_index(),
		})
		if not bool(res.get("ok", false)):
			res["lines"] = ["Cannot start event stage for '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
			return res
		var lines: Array = []
		var raw_ev: Dictionary = Dictionary(res.get("event", {}))
		if bool(res.get("pending", false)) and not raw_ev.is_empty():
			var cstat: String = str(raw_ev.get("check_stat", st.get("check_stat", "")))
			var cdiff: float = float(raw_ev.get("check_difficulty", st.get("check_difficulty", 50.0)))
			var ev_obj := {
				"id": str(raw_ev.get("id", "qev_%s" % quest_id)),
				"template_id": str(raw_ev.get("id", "qev_%s" % quest_id)),
				"source": "quest:%s" % quest_id,
				"kind": "story",
				"quest_id": quest_id,
				"story_instance_id": str(raw_ev.get("story_id", q.get("story_id", ""))),
				"story_id": str(raw_ev.get("story_id", q.get("story_id", ""))),
				"story_name": str(q.get("name", quest_id)),
				"story_stage": "stage_%d" % int(q.get("stage", 1)),
				"chain_id": str(raw_ev.get("chain_id", q.get("chain_id", ""))),
				"title": str(raw_ev.get("title", q.get("name", "Sự kiện ủy thác"))),
				"text": str(raw_ev.get("text", st.get("description", "Bạn bắt tay xử lý bước ủy thác này."))),
				"place_id": str(raw_ev.get("place_id", st.get("place_id", player.location_id))),
				"npc_id": str(raw_ev.get("target_id", st.get("target_id", ""))),
				"choices": [
					{
						"label": "Thực hiện",
						"check": {"type": "stat", "stat": cstat, "difficulty": cdiff} if cstat != "" else {"type": "none"},
						"always": [],
						"success": {"text": "Bạn hoàn tất bước ủy thác thuận lợi.", "effects": []},
						"failure": {"text": "Mọi việc không suôn sẻ như dự tính.", "effects": []},
					},
					{
						"label": "Tạm lùi chờ thời cơ",
						"check": {"type": "none"},
						"always": [],
						"success": {"text": "Bạn tạm rút lui để chuẩn bị lại.", "effects": []},
						"failure": {"text": "", "effects": []},
					},
				],
			}
			lines.append_array(_activate_engine_event(ev_obj, {"quest_id": quest_id}))
		var p: Dictionary = _pass_season("")
		lines.append_array(_news_lines(p.news))
		if p.died:
			lines.append_array(death_lines())
		_sync_and_rate()
		res["lines"] = lines
		return res
	if kind == "defeat":
		var defeat_fight_fn: Callable = Callable()
		var tid: String = str(st.get("target_id", ""))
		var player_realm_before: int = player.realm_index
		var target_realm_before: int = int(db.get_record("people", tid).get("realm_index", -1)) if (tid != "" and db.has_record("people", tid)) else -1
		if bool(gd.combat().get("fight_engine", {}).get("enabled", false)) and tid != "" and db.has_record("people", tid):
			var trec_chk: Dictionary = db.get_record("people", tid)
			if bool(trec_chk.get("alive", true)):
				defeat_fight_fn = func(_q: Dictionary, stage_d: Dictionary, pl: Character) -> Variant:
					var target_id: String = str(stage_d.get("target_id", tid))
					var trec: Dictionary = db.get_record("people", target_id)
					if trec.is_empty() or not bool(trec.get("alive", true)):
						return ""
					var sit_raw: Variant = stage_d.get("situation", FightRequest.Situation.FORESEEN)
					var sit: int = int(sit_raw) if (sit_raw is int or sit_raw is float) else FightRequest.Situation.FORESEEN
					var gtags: Array = Array(stage_d.get("ground_tags", []))
					var no_heal: bool = bool(stage_d.get("no_heal", false))
					var fought: Dictionary = resolver.fight_check(pl, sheet(), Character.from_dict(trec), rng, sit, gtags, no_heal)
					if not bool(fought.get("ran", false)):
						return ""
					match str(fought.get("code", "draw")):
						"A":
							return "knockout"
						"B":
							return "down"
						"flight":
							return "flight"
						_:
							return "draw"
		var dres: Dictionary = quests.run_defeat_stage(player, sheet(), rng, quest_id, defeat_fight_fn, {
			"year": year,
			"season": season,
			"season_idx": season_index(),
		})
		if not bool(dres.get("ok", false)):
			dres["lines"] = ["Cannot start defeat stage for '%s': %s." % [quest_id, str(dres.get("reason", "unknown"))]]
			return dres
		if str(dres.get("result", "")) == "knockout" and target_realm_before >= player_realm_before + 1:
			_record_milestone("cross_realm_win")
		var lines_d: Array = ["Quest combat resolved: %s." % str(dres.get("result", "done"))]
		if bool(dres.get("action_spent", false)) and not life_over:
			var pd: Dictionary = _pass_season("")
			lines_d.append_array(_news_lines(pd.news))
			if pd.died:
				lines_d.append_array(death_lines())
		_sync_and_rate()
		dres["lines"] = lines_d
		return dres
	return {"ok": false, "reason": "stage_not_startable", "lines": ["Current stage '%s' cannot be started via quest_start_stage." % kind]}


## Asks [param npc_id] for work through the Dialogue #30 [code]work[/code] bridge (Quests Rule 2, AC-QS-154).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func quest_ask_work(npc_id: String) -> Dictionary:
	return interact(npc_id, "work")


# --- Death & Succession (Codex & Karmic Carryover #12) -------------------------------

func _end_life(cause: String, killer_id: String = "", cause_key: String = "") -> void:
	if life_over:
		return
	life_over = true
	_finish_ratings(false)
	# Snapshot pre-death relationships, disciples, sect, region, and surname BEFORE S8b removes the dead player's ties.
	_last_death_player_id = player.id
	_last_death_killer = killer_id
	_last_death_sect_id = player.sect_id
	_last_death_region_id = str(db.get_record("places", player.location_id).get("region_id", ""))
	_last_death_surname = Families.surname_of(gd, player.name)
	_snapshot_pre_death_ties()

	# Sync live player state before world death settlement.
	sync_player()
	var p_rec: Dictionary = db.get_record("people", player.id)

	# W1 (Talismans #18 Rule 5d, AC-TL-12b, EPIC.md W1): cancel any active Phù Bảo sealing escrow
	# strictly BEFORE _settle_player_purse(), db.items_on_death(), and Continue-mode estate holding.
	_cancel_sealing_job_on_death(p_rec)
	# Market Auctions (#20 Rule 10 Ch. 2C, AC-MK-13e, R3-B3): cancel pending lots across BOTH "announced"
	# and "open" auctions, credit reserved_listing_fee on BOTH live player & DB, and sweep "claim:*:<pid>"
	# strictly BEFORE _settle_player_purse(), db.items_on_death(), and Continue-mode estate holding.
	_MarketAuctions.on_person_death(db, player.id, player)

	# Snapshot standard default estate heir BEFORE S8b removes the dead player's ties.
	var estate_heir: String = _resolve_player_estate_heir(p_rec, killer_id)
	_last_death_default_heir = estate_heir
	var is_continue: bool = playthrough_mode == KarmicRules.MODE_CONTINUE

	# Mode-specific estate & companion holding (Codex Rules 4a/4b & Spirit Beasts AC-SB-22):
	# - Continue mode: clear is_natal = false (preserving death-time was_natal ID & bond_years for
	#   succeed_heir sorting), hold surviving beasts + insect_colonies intact, and hold material estate
	#   intact when no killer looted the corpse (killer_id == "").
	# - One-Life mode: settle material estate immediately via Rule 9 / Formula F, release surviving
	#   beasts to wilds, and clear insect_colonies immediately.
	if is_continue:
		_last_death_natal_beast_id = _snapshot_and_clear_natal_beast(player.id)
		if killer_id != "":
			_last_death_estate_held = false
			_settle_player_purse(estate_heir)
		else:
			_last_death_estate_held = true
	else:
		_last_death_natal_beast_id = ""
		_last_death_estate_held = false
		_settle_player_purse(estate_heir)

	player.alive = false
	player.death_cause = cause
	p_rec["alive"] = false
	p_rec["death_cause"] = cause
	p_rec["death_year"] = year
	db.mark_dead(player.id)
	var home_d: Dictionary = db.get_record("places", player.home_id)   # Cave Abode rule 10: the dead owner's abode is a Ruin
	if str(home_d.get("qi", {}).get("abode", {}).get("owner", "")) == player.id:
		CaveAbode.ruin(home_d)
	GreatProjects.on_player_death(gd, db, player.id, player.home_id)
	if ticker != null:
		ticker.bereave_close_ties(p_rec, year, season)
	var death_eid: String = _log("player_death", {"a": player.id, "cause": cause})
	InteractionService.on_player_death(db, player.id, year, season)
	# Event Engine (#23) AC-EV-44 & Template Quests (#31) AC-QS-58 / AC-QS-145: root death cleanup.
	if quests != null:
		quests.on_player_death(player, year, season, {"season_idx": season_index()})
	if event_engine != null:
		event_engine.on_root_death(player.id, year, season)
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = []
	pending_perk_context = ""
	pending_way_glimpse = {}
	if not is_continue or killer_id != "":
		db.items_on_death(player.id, player.location_id, killer_id, estate_heir)
		player.equipped = []
		player.equip_slots = {}
	if not is_continue:
		_release_dead_player_companions(player.id)
	if ticker != null:
		var succ_leader: String = ticker.settle_sect_leader(p_rec)
		if succ_leader != "":
			_log("tick_succession", {"a": succ_leader, "b": player.id})
	TieTick.enqueue(db, {
		"kind": "death",
		"dead": player.id,
		"killer": killer_id,
		"known": killer_id != "",
		"cause": cause_key if cause_key != "" else "death",
		"place": player.location_id,
		"event": death_eid,
	})
	TieTick.run(gd, db, season_index())

	var facts: String = "%s, %s, died at age %d in %s. Linh căn: %s. Cause: %s. Notable events: %s" % [
		player.name, gd.realm_label(player.realm_index, player.stage), int(player.age), clock_label(),
		player.linh_can.describe(gd), cause, "; ".join(db.events_of(player.id).slice(-8).map(func(e): return str(e.text)))]
	epitaph_text = narrator.epitaph(facts).text
	sync_player()

	# Always write Lives entry to profile Codex (Rule 9, AC-CK-02, 03, 12).
	if codex != null:
		codex.record_life(self, cause, playthrough_mode, playthrough_id)

	# Mode branching: One Life ends; Continue awards karma and opens succession.
	if playthrough_mode == KarmicRules.MODE_CONTINUE:
		_last_death_karma_earned = KarmicRules.karma_earned(
			gd, playthrough_mode, player.birth_mode, cheated,
			player.realm_index, is_heir_life, start_realm_this_life, k_new_this_life
		)
		karma += _last_death_karma_earned
		playthrough_status = KarmicRules.STATUS_SUCCESSION
	else:
		_last_death_karma_earned = 0
		playthrough_status = KarmicRules.STATUS_ENDED

	var summary := {
		"name": player.name,
		"realm": gd.realm_label(player.realm_index, player.stage),
		"age": player.age,
		"cause": cause,
		"mode": playthrough_mode,
		"status": playthrough_status,
		"karma": karma,
		"karma_earned": _last_death_karma_earned,
	}
	life_ended.emit(summary)
	_events.append({"kind": "life_ended", "summary": summary})


## Read-only. Returns the succession choices available after death in Continue mode
## (heirs with karma costs, lineage rebirth status, free origins, epitaph, karma).
func succession_options() -> Dictionary:
	var dead_id: String = _last_death_player_id if _last_death_player_id != "" else (player.id if player != null else "")
	var heirs: Array = KarmicRules.heir_candidates(gd, db, dead_id, _last_death_killer, karma, _last_death_disciples) if db != null else []
	var sect_rec: Dictionary = db.get_record("sects", _last_death_sect_id) if db != null and _last_death_sect_id != "" else {}
	var sect_alive: bool = not sect_rec.is_empty() and str(sect_rec.get("status", "active")) == "active"
	var l_cost: int = KarmicRules.lineage_cost(gd)
	var origins: Array = Array(gd.attributes().get("origins", [])).duplicate(true)
	var total_perks: int = ProgressionEdges.perks(gd).size()
	return {
		"status": playthrough_status,
		"mode": playthrough_mode,
		"epitaph": epitaph_text,
		"karma": karma,
		"karma_earned": _last_death_karma_earned,
		"birth_mode": player.birth_mode if player != null else "thien_dinh",
		"heirs": heirs,
		"lineage": {
			"sect_id": _last_death_sect_id,
			"sect_name": str(sect_rec.get("name", "")),
			"sect_alive": sect_alive,
			"clan_region_id": _last_death_region_id,
			"clan_surname": _last_death_surname,
			"clan_available": _last_death_region_id != "",
			"cost": l_cost,
			"affordable": karma >= l_cost,
		},
		"origins": origins,
		"rebirth_years": KarmicRules.rebirth_years(gd),
		"rebirth_seasons": KarmicRules.rebirth_seasons(gd),
		"perk_extra_max": KarmicRules.perk_extra_max(gd),
		"total_perks": total_perks,
		"unheld_perks": total_perks,
		"pending_perk_offer": pending_perk_offer.duplicate(true),
	}


## Action. Continues a dead Continue-mode playthrough as eligible heir [param heir_id]
## (Rule 4-6, AC-CK-04, 05, 07, 20). [param opts]: perk_extra (int), perk / chosen_perk_id (String).
## Returns {ok, lines, karma_spent, karma_left, offered_perks}; a frontend calls it through run() (ADR-0006).
func succeed_heir(heir_id: String, opts: Dictionary = {}) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "lines": ["No playthrough in progress."]}
	if playthrough_mode != KarmicRules.MODE_CONTINUE or playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["Succession is only available after death in Continue mode."]}
	var dead_id: String = _last_death_player_id if _last_death_player_id != "" else player.id
	var cands: Array = KarmicRules.heir_candidates(gd, db, dead_id, _last_death_killer, karma, _last_death_disciples)
	var found: Dictionary = {}
	for cand in cands:
		if str(cand.get("id", "")) == heir_id:
			found = cand
			break
	if found.is_empty():
		return {"ok": false, "lines": ["'%s' is not an eligible living heir." % heir_id]}
	var heir_rec: Dictionary = db.get_record("people", heir_id)
	var birth_mode: String = KarmicRules.successor_birth_mode(player.birth_mode, true)
	var perk_extra: int = int(opts.get("perk_extra", 0))
	var unheld_count: int = KarmicRules.unheld_perks(gd, Array(heir_rec.get("perks", []))).size()
	var spend: Dictionary = KarmicRules.validate_spend(gd, karma, true, int(heir_rec.get("realm_index", 0)), false, perk_extra, unheld_count, birth_mode)
	if not bool(spend.ok):
		return {"ok": false, "reason": str(spend.reason), "lines": ["Cannot succeed as %s: %s." % [str(heir_rec.get("name", heir_id)), str(spend.reason)]]}
	karma = int(spend.karma_left)

	# Snapshot held companions & settle held material estate (Rule 4a Formula D) to the chosen heir_id
	# BEFORE switching player to new_p (unified chosen-heir settlement, AC-SB-22).
	var held_natal_beast_id: String = _last_death_natal_beast_id
	var held_beast_ids: Array = _collect_surviving_owned_beast_ids(dead_id)
	var old_rec: Dictionary = db.get_record("people", dead_id)
	var dead_colonies: Array = player.insect_colonies.duplicate(true) if player.id == dead_id else Array(old_rec.get("insect_colonies", [])).duplicate(true)
	if _last_death_estate_held:
		_settle_continue_heir_estate(dead_id, heir_id)
		_last_death_estate_held = false

	# Clear dead predecessor's player flag and held companion containers cleanly in WorldDB.
	if player.id == dead_id:
		player.beasts = []
		player.insect_colonies = []
	old_rec = db.get_record("people", dead_id)
	if not old_rec.is_empty():
		db.sync_purse(dead_id)
		old_rec["is_player"] = false
		old_rec["prior_player"] = true
		old_rec["beasts"] = []
		old_rec["insect_colonies"] = []
		if player.id == dead_id:
			old_rec["linh_thach"] = player.linh_thach
			old_rec["equipped"] = []
			old_rec["equip_slots"] = {}
		db.put("people", old_rec)
	_record_prior_player(dead_id)

	# Re-read heir_rec after Formula D purse settlement (with sync_purse guard for WorldDB SoA cache).
	db.sync_purse(heir_id)
	heir_rec = db.get_record("people", heir_id)
	var new_p := Character.from_dict(heir_rec.duplicate(true))
	new_p.is_player = true
	new_p.birth_mode = birth_mode
	new_p.ever_joined_sect = (new_p.sect_id != "")
	new_p.breakthrough_ages = {}
	new_p.hoa_than_root_tier = 0
	new_p.player_milestones = {}
	# Artifact Refining Rule 9 / npc-builds.md Rule 7 & F5: materialize lazy NPC Natal tenure before player control begins.
	if new_p.natal_item_id != "":
		var base_s: int = maxi(0, int(heir_rec.get("natal_base_seasons", 0)))
		var anchor_s: int = int(heir_rec.get("natal_anchor_season", -1))
		if new_p.natal_paused:
			if base_s > 0 or anchor_s >= 0:
				new_p.natal_seasons = base_s
		elif base_s > 0 or anchor_s >= 0:
			new_p.natal_seasons = BuildGenerator.natal_seasons_eff(heir_rec, season_index())
		var nat_it: Dictionary = db.get_record("items", new_p.natal_item_id)
		if nat_it.is_empty() or str(nat_it.get("owner_id", "")) != new_p.id or str(nat_it.get("kind", "")) != "artifact" or not new_p.equipped.has(new_p.natal_item_id):
			new_p.natal_item_id = ""
			new_p.natal_seasons = 0
			new_p.natal_paused = false
	else:
		new_p.natal_seasons = 0
	new_p.natal_base_seasons = 0
	new_p.natal_anchor_season = -1
	new_p.natal_attuned_this_season = false
	if heir_rec.has("natal_base_seasons") or heir_rec.has("natal_anchor_season"):
		db.sync_purse(heir_id)
		heir_rec["natal_base_seasons"] = 0
		heir_rec["natal_anchor_season"] = -1
		db.put("people", heir_rec)
	if new_p.home_id == "":
		new_p.home_id = new_p.location_id
	var offered_perks: Array = KarmicRules.roll_successor_perks(gd, rng, new_p.perks, perk_extra, birth_mode)
	var chosen_perk: String = str(opts.get("perk", opts.get("chosen_perk_id", "")))
	var defer_pick: bool = bool(opts.get("defer_perk_pick", false))
	var valid_explicit_perk: bool = chosen_perk != "" and not ProgressionEdges.perk(gd, chosen_perk).is_empty() and not new_p.perks.has(chosen_perk)
	var next_perk_offer: Array = []
	var next_perk_context: String = ""
	if valid_explicit_perk:
		ProgressionEdges.apply_birth(new_p, gd, chosen_perk)
	elif defer_pick:
		if not offered_perks.is_empty():
			next_perk_offer = offered_perks.duplicate(true)
			next_perk_context = "heir"
	elif not offered_perks.is_empty():
		ProgressionEdges.apply_birth(new_p, gd, str(offered_perks[0]))

	player = new_p
	if ticker != null:
		ticker.player = player
	edge = KarmicRules.successor_gets_edge()
	player.has_edge = edge
	if player.known_diagrams.is_empty():
		_teach_starter_diagram()
	if player.tree_nodes.is_empty():
		_choose_start("")
	is_heir_life = true
	start_realm_this_life = player.realm_index
	continue_generation += 1
	if player.birth_mode == "thien_dinh":
		fated_continue_generation += 1
	k_new_this_life = 0
	past_ties = []
	recognition_used = 0
	co_duyen_used = {}
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = next_perk_offer
	pending_perk_context = next_perk_context
	pending_way_glimpse = {}
	pending_tribulation_reward = {}
	last_tribulation = {}
	tribulation_prep = {}
	epitaph_text = ""
	life_over = false
	playthrough_status = KarmicRules.STATUS_ACTIVE
	season_time_used = 0.0
	knowledge = MapKnowledge.start(gd, db, player) if db.has_record("world", "w_meta") else null
	start_residence()
	# Settle held Spirit Beasts & Spirit Insect colonies to the chosen heir and enforce combined roster guard (AC-SB-22).
	_inherit_held_companions_to_heir(held_beast_ids, dead_colonies, held_natal_beast_id)
	_last_death_natal_beast_id = ""
	_last_death_default_heir = ""
	_last_death_estate_held = false
	if market != null:
		_ensure_market_and_pavilion(player.location_id)
	_log("player_heir_succeeded", {"a": player.id, "b": dead_id})
	_sync_and_rate()
	_codex_note_player_variants()
	_start_ratings()
	heir_baselines = _capture_heir_baselines()
	_bump_state_revision()
	var newly_earned: Array = _check_achievements()
	return {
		"ok": true,
		"lines": ["You continue as %s (%s), carrying on the legacy." % [player.name, gd.realm_label(player.realm_index, player.stage)]],
		"karma_spent": int(spend.total_cost),
		"karma_left": karma,
		"offered_perks": offered_perks.duplicate(true),
		"newly_earned_achievements": newly_earned,
	}


## Action. Advances the same world by 64 seasons (16 years) and enters as a newly born age-16 cultivator
## (Rules 4-6, AC-CK-06, 07, 11, 22). [param opts]: name, gender, origin, mode ("roll"|"custom"),
## birth_mode, lineage_kind (""|"sect"|"clan"), perk_extra (int), perk (String), thien_phu, purities, variants, start,
## optional on_mid_gap (Callable for tests).
## Returns {ok, lines, seasons_passed, news, lineage_refunded, refund_amount, karma_left, offered_perks}.
func succeed_rebirth(opts: Dictionary = {}) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "lines": ["No playthrough in progress."]}
	if playthrough_mode != KarmicRules.MODE_CONTINUE or playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["Rebirth is only available after death in Continue mode."]}
	var lineage_kind: String = str(opts.get("lineage_kind", opts.get("lineage", "")))
	var lineage: bool = lineage_kind == "sect" or lineage_kind == "clan"
	var origin: String = str(opts.get("origin", "tan_tu"))
	var req_mode: String = str(opts.get("mode", "roll"))
	var chosen_bm: String = "tu_dinh" if req_mode == "custom" else str(opts.get("birth_mode", "thien_dinh"))
	var birth_mode: String = KarmicRules.successor_birth_mode(player.birth_mode, false, chosen_bm)
	var perk_extra: int = int(opts.get("perk_extra", 0))
	var unheld_count: int = KarmicRules.unheld_perks(gd, []).size()
	var spend: Dictionary = KarmicRules.validate_spend(gd, karma, false, 0, lineage, perk_extra, unheld_count, birth_mode)
	if not bool(spend.ok):
		return {"ok": false, "reason": str(spend.reason), "lines": ["Cannot afford rebirth options: %s." % str(spend.reason)]}
	karma = int(spend.karma_left)

	# Settle held material estate via standard Rule 9 / Formula F and release surviving beasts + colonies
	# before releasing player flag and ticking the 64-season rebirth gap (AC-SB-22).
	var dead_id: String = _last_death_player_id if _last_death_player_id != "" else player.id
	_settle_held_estate_standard(dead_id)
	_release_dead_player_companions(dead_id)
	_last_death_natal_beast_id = ""
	_last_death_default_heir = ""
	_last_death_estate_held = false
	var old_rec: Dictionary = db.get_record("people", dead_id)
	if not old_rec.is_empty():
		db.sync_purse(dead_id)
		old_rec["is_player"] = false
		old_rec["prior_player"] = true
		if player.id == dead_id:
			old_rec["linh_thach"] = player.linh_thach
		db.put("people", old_rec)
	_record_prior_player(dead_id)

	# Advance the same world by 64 seasons (16 years, Formula C, AC-CK-06).
	var seasons_n: int = KarmicRules.rebirth_seasons(gd, origin)
	var mid_cb: Variant = opts.get("on_mid_gap", Callable())
	var gap_news: Array = _advance_world_only(seasons_n, mid_cb if mid_cb is Callable else Callable())

	# Check lineage survival after the 64-season gap (Edge Cases, AC-CK-11).
	var lineage_alive: bool = true
	if lineage_kind == "sect":
		var srec: Dictionary = db.get_record("sects", _last_death_sect_id)
		lineage_alive = not srec.is_empty() and str(srec.get("status", "active")) == "active"
	elif lineage_kind == "clan":
		lineage_alive = _is_clan_lineage_alive()
	var lin_res: Dictionary = KarmicRules.resolve_lineage_survival(gd, karma, lineage_kind, lineage_alive, _last_death_region_id)
	karma = int(lin_res.karma)
	var refunded: bool = bool(lin_res.refunded)
	if refunded:
		origin = str(lin_res.fallback_origin)
		lineage_kind = ""

	# Roll or build the newly born age-16 successor.
	var new_name: String = str(opts.get("name", "Tái Sinh"))
	var new_gender: String = str(opts.get("gender", "male"))
	_start_home = str(opts.get("home", ""))
	if birth_mode == "tu_dinh" or req_mode == "custom":
		player = CharacterFactory.custom_player(gd, rng, new_name, new_gender, origin, opts.get("thien_phu", {}), opts.get("purities", {}), opts.get("variants", []))
	else:
		player = CharacterFactory.roll_player(gd, rng, new_name, new_gender, origin)
	if ticker != null:
		ticker.player = player
	edge = KarmicRules.successor_gets_edge()
	player.has_edge = edge
	var offered_perks: Array = KarmicRules.roll_successor_perks(gd, rng, player.perks, perk_extra, birth_mode)
	var chosen_perk: String = str(opts.get("perk", opts.get("chosen_perk_id", "")))
	var defer_pick: bool = bool(opts.get("defer_perk_pick", false))
	var valid_explicit_perk: bool = chosen_perk != "" and not ProgressionEdges.perk(gd, chosen_perk).is_empty() and not player.perks.has(chosen_perk)
	var next_perk_offer: Array = []
	var next_perk_context: String = ""
	if valid_explicit_perk:
		ProgressionEdges.apply_birth(player, gd, chosen_perk)
	elif defer_pick:
		if not offered_perks.is_empty():
			next_perk_offer = offered_perks.duplicate(true)
			next_perk_context = "rebirth"
	elif not offered_perks.is_empty():
		ProgressionEdges.apply_birth(player, gd, str(offered_perks[0]))
	_choose_start(str(opts.get("start", "")))
	player.id = db.add("people", player.to_dict())

	if lineage_kind == "sect" and lineage_alive:
		_place_reborn_in_sect(_last_death_sect_id)
	elif lineage_kind == "clan" and lineage_alive:
		player.origin = "gia_toc"
		_place_reborn_in_region(_last_death_region_id, true)
	elif refunded and _last_death_region_id != "":
		_place_reborn_in_region(_last_death_region_id, false)
	else:
		_place_player()
	_teach_starter_diagram()
	if market != null:
		_ensure_market_and_pavilion(player.location_id)
	knowledge = MapKnowledge.start(gd, db, player) if db.has_record("world", "w_meta") else null
	# Rule 5 (AC-CK-07): a reborn receives the two starting Phá Cảnh Phù.
	for si in KarmicRules.successor_starting_talismans(gd, false):
		if si.has("talisman"):
			var tal: Dictionary = items.talisman(str(si.talisman), int(si.qty))
			tal["owner_id"] = player.id
			db.add("items", tal)

	# Keep past_ties from the dead life for past-life recognition events (up to recognition_max = 2, AC-CK-22).
	# Crucially, NO tie records exist between the reborn player and past_ties NPCs unless formed by an event.
	recognition_used = 0
	is_heir_life = false
	start_realm_this_life = 0
	continue_generation += 1
	if player.birth_mode == "thien_dinh":
		fated_continue_generation += 1
	heir_baselines = {}
	k_new_this_life = 0
	co_duyen_used = {}
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = next_perk_offer
	pending_perk_context = next_perk_context
	pending_way_glimpse = {}
	pending_tribulation_reward = {}
	last_tribulation = {}
	tribulation_prep = {}
	epitaph_text = ""
	life_over = false
	playthrough_status = KarmicRules.STATUS_ACTIVE
	season_time_used = 0.0
	_log("player_reborn", {"a": player.id, "place": player.location_id})
	_sync_and_rate()
	_codex_note_player_variants()
	_start_ratings()
	_bump_state_revision()
	var newly_earned: Array = _check_achievements()

	var lines: Array = ["%d seasons pass (%s). %s enters the world anew at age %d." % [seasons_n, clock_label(), player.name, int(player.age)]]
	if refunded:
		lines.append("Your old lineage fell during the passing years; %d karma was refunded and you begin as a loose cultivator in that region." % int(lin_res.refund_amount))
	return {
		"ok": true,
		"lines": lines,
		"seasons_passed": seasons_n,
		"news": gap_news,
		"lineage_refunded": refunded,
		"refund_amount": int(lin_res.refund_amount),
		"karma_left": karma,
		"offered_perks": offered_perks.duplicate(true),
		"newly_earned_achievements": newly_earned,
	}


## Action. Ends a Continue-mode playthrough from the succession screen (Rule 3).
## Returns {ok, lines, status}; a frontend calls it through run() (ADR-0006).
func end_playthrough() -> Dictionary:
	if playthrough_status != KarmicRules.STATUS_SUCCESSION:
		return {"ok": false, "lines": ["No succession is waiting to end."]}
	var dead_id: String = _last_death_player_id if _last_death_player_id != "" else (player.id if player != null else "")
	if db != null and dead_id != "":
		_settle_held_estate_standard(dead_id)
		_release_dead_player_companions(dead_id)
		sync_player()
	_last_death_natal_beast_id = ""
	_last_death_default_heir = ""
	_last_death_estate_held = false
	playthrough_status = KarmicRules.STATUS_ENDED
	_bump_state_revision()
	return {"ok": true, "lines": ["This playthrough has ended."], "status": playthrough_status}


## Action. Records an uncovered hidden chronicle/history entry in the Codex (World Generation rule 3a back-link).
func uncover_history(event_id: String) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if event_id == "":
		return {"ok": false, "lines": ["No history entry specified."]}
	_codex_note(Codex.BOOK_HISTORY, event_id, CodexStore.LEVEL_KNOWN)
	return {"ok": true, "lines": ["Recorded chronicle entry %s in the Codex." % event_id]}


## Precomputes combat choice previews for [member pending_event] into ephemeral non-serialized [member _read_cache]
## (Q4a, AC-GL-15a, AC-GL-30f). Runs off the main thread inside the turn's [BackgroundCall] job when an event
## activates (Foreseen: `24` keyed trials; Ambush/Blind: `0` trials, O(1) qualitative band). Leaves `to_dict()`
## and `rng.state` bitwise identical.
## Read-only. Never changes the world (ADR-0006 decision 1).
func precompute_pending_event_previews(preset_override: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	if pending_event.is_empty() or player == null or gd == null or db == null or life_over:
		return out
	var choices: Array = Array(pending_event.get("choices", []))
	for i in choices.size():
		if not (choices[i] is Dictionary):
			continue
		var ch: Dictionary = choices[i] as Dictionary
		var chk: Dictionary = Dictionary(ch.get("check", {}))
		if str(chk.get("type", "none")) != "combat":
			continue
		out[i] = Advisor.event_choice_preview(self, pending_event, i, preset_override)
	return out


## Returns a read-only [Callable] for [BackgroundCall.start] that computes and caches [method Advisor.event_choice_preview]
## for pending event choice [param index] with temporary Fight Preparation [param preset_override] off the main thread
## (ADR-0006, Q4a, AC-GL-30e,f).
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_event_choice_job(index: int, preset_override: Dictionary = {}) -> Callable:
	var ev_copy: Dictionary = pending_event.duplicate(true)
	var ov_copy: Dictionary = preset_override.duplicate(true)
	return func() -> Dictionary:
		return Advisor.event_choice_preview(self, ev_copy, index, ov_copy)


## Returns a read-only [Callable] for [BackgroundCall.start] that precomputes all combat choice previews on
## [member pending_event] with optional [param preset_override] off the main thread (ADR-0006, Q4a, AC-GL-30f).
## Read-only. Never changes the world (ADR-0006 decision 1).
func precompute_pending_event_previews_job(preset_override: Dictionary = {}) -> Callable:
	var ov_copy: Dictionary = preset_override.duplicate(true)
	return func() -> Dictionary:
		return precompute_pending_event_previews(ov_copy)


## Job. Runs [param action] (a bound action method of this session, e.g. [code]session.cultivate.bind(1)[/code]) and
## returns its result with [code]events[/code]: what happened during it that a frontend reacts to
## ([code]{kind: "breakthrough", realm_index}[/code], [code]{kind: "life_ended", summary}[/code]). A shipped frontend
## calls actions through this, off the main thread, one at a time (ADR-0006 decisions 6 and 7).
func run(action: Callable) -> Dictionary:
	_events = []
	var r: Variant = action.call()
	var out: Dictionary = r if r is Dictionary else {"ok": false, "lines": ["The action gave no result."]}
	var earned: Array = []
	if out.has("newly_earned_achievements") and out["newly_earned_achievements"] is Array:
		earned.append_array(out["newly_earned_achievements"] as Array)
	var extra: Array = _check_achievements()
	if not extra.is_empty():
		earned.append_array(extra)
	out["newly_earned_achievements"] = earned
	out["events"] = _events.duplicate(true)
	_events = []
	_bump_state_revision()
	if has_pending_event() and not life_over:
		precompute_pending_event_previews()
	return out


## Read-only. The sect status lines (the read half of [method sect_status], ADR-0006 decision 2).
func sect_lines() -> Array:
	if player == null:
		return []
	return Array(sect_status().get("lines", []))


## Lines shown when the life ends.
## Read-only. Never changes the world (ADR-0006 decision 1).
func death_lines() -> Array:
	return ["", "======== %s ========" % "ĐẠO TIÊU THÂN VẪN", epitaph_text, "", "Your life is over. 'chronicle' shows your story; 'new' begins another life."]


# --- Sects: the member's side ----------------------------------------------------

## The player's sect, rank, standing and contribution, the next promotion's needs, and any other sect's standing
## with the player (Sects rules 19-22). Returns {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func sect_status() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var lines: Array = []
	if player.sect_id == "":
		lines.append("You are a loose cultivator (tán tu).")
		var here: Dictionary = db.get_record("sects", str(db.get_record("places", player.location_id).get("sect_id", "")))
		if not here.is_empty():
			var cj: Dictionary = sect_members.can_join(player, here)
			lines.append("  %s [%s] has its seat here: %s" % [here.name, here.id, "you may join ('join')" if cj.ok else "cannot join: " + "; ".join(cj.reasons)])
	else:
		var s: Dictionary = db.get_record("sects", player.sect_id)
		lines.append("%s [%s], %s. Standing %.0f, contribution %d." % [s.get("name", player.sect_id), player.sect_id,
			sect_members.rank_name(player.sect_rank), sect_members.standing(player.sect_id, player.id), sect_members.contribution(player.sect_id, player.id)])
		var need: Dictionary = sect_members.promotion_needs(player)
		if (need.missing as Array).is_empty():
			lines.append("  You may be promoted to %s ('promote'): %d contribution." % [sect_members.rank_name(str(need.rank)), int(need.gate.contribution)])
		else:
			lines.append("  Next rank %s: %s." % [sect_members.rank_name(str(need.rank)) if need.rank != "" else "-", "; ".join(need.missing)])
	for rec in db.all(SectMembers.TABLE):
		if str(rec.person) == player.id and str(rec.sect) != player.sect_id and float(rec.standing) != 0.0:
			lines.append("  %s: standing %.0f%s" % [db.get_record("sects", str(rec.sect)).get("name", rec.sect), float(rec.standing),
				" (hostile)" if sect_members.hostile(str(rec.sect), player.id) else ""])
	return {"ok": true, "lines": lines}


## Joins the sect whose seat is here, or [param sect_id] (Sects rule 20). No time passes. Returns {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func join_sect(sect_id: String = "") -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var sid: String = sect_id if sect_id != "" else str(db.get_record("places", player.location_id).get("sect_id", ""))
	if sid == "":
		return {"ok": false, "lines": ["No sect has its seat here: a sect recruits at its seat ('map' marks them S)."]}
	var s: Dictionary = db.get_record("sects", sid)
	var cj: Dictionary = sect_members.can_join(player, s)
	if not cj.ok:
		return {"ok": false, "lines": ["You cannot join: %s." % "; ".join(cj.reasons)]}
	sect_members.join(player, s)
	player.ever_joined_sect = true
	_log("player_joined_sect", {"a": player.id, "s1": s.id})
	_sync_and_rate()
	var lines_j: Array = ["You join %s as an %s." % [s.name, sect_members.rank_name(player.sect_rank)]]
	lines_j.append_array(_raise_event_hook("on_join_sect", {"sect_id": str(s.id)}))
	return {"ok": true, "lines": lines_j}


## Promotion to the next rank when its gate is met (Sects F13). No time passes. Returns {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func promote() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var r: Dictionary = sect_members.promote(player)
	if r.ok:
		if player.sect_rank == "tong_chu":
			_record_milestone("sect_leader_or_founded")
		_sync_and_rate()
		var ev_l: Array = _raise_event_hook("on_rank_change", {"sect_id": player.sect_id, "rank": player.sect_rank})
		if not ev_l.is_empty():
			r["lines"] = Array(r.get("lines", [])) + ev_l
	return r


## Leaves the player's sect on good terms, or deserts it ([param desert]; Sects rule 22). Returns {ok, lines}.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func leave_sect(desert: bool) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var old_sect: String = player.sect_id
	var r: Dictionary = sect_members.leave(player, desert)
	if r.ok:
		_sync_and_rate()
		var ev_l: Array = _raise_event_hook("on_leave_sect", {"sect_id": old_sect, "desert": desert})
		if not ev_l.is_empty():
			r["lines"] = Array(r.get("lines", [])) + ev_l
	return r


# --- Power Rankings ---------------------------------------------------------------

## Evicts all static per-WorldDB caches keyed by [param db_id] across world, economy, and event modules.
## Lives in the session layer rather than Foundation [WorldDB] to preserve ADR-0012 acyclic dependencies.
static func evict_all_caches(db_id: int) -> void:
	if db_id == 0:
		return
	WorldSimBackend.evict_db_cache(db_id)
	BuildGenerator.evict_db_cache(db_id)
	WorldTicker.evict_db_cache(db_id)
	Provinces.evict_db_cache(db_id)
	ProvinceBuildings.evict_db_cache(db_id)
	WorldEconomy.evict_db_cache(db_id)
	SectWorks.evict_db_cache(db_id)
	TalentPlace.evict_db_cache(db_id)
	WorldMoney.evict_db_cache(db_id)
	InteractionService.evict_db_cache(db_id)
	MapProduction.evict_db_cache(db_id)
	GreatProjects.evict_db_cache(db_id)
	MarketAuctions.evict_db_cache(db_id)
	MarketEval.evict_db_cache(db_id)
	SectPolitics.evict_db_cache(db_id)
	MapChange.evict_db_cache(db_id)
	EventConditions.evict_db_cache(db_id)


## Thread-safely queues [param db_id] for deferred main-thread cache eviction when teardown runs off-thread.
static func enqueue_cache_eviction(db_id: int) -> void:
	if db_id == 0:
		return
	_pending_evict_mutex.lock()
	if not _pending_evict_ids.has(db_id):
		_pending_evict_ids.append(db_id)
	_pending_evict_mutex.unlock()


## Drains queued off-thread [WorldDB] cache evictions strictly on the main thread when quiescent.
static func flush_pending_cache_evictions() -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	_pending_evict_mutex.lock()
	if _pending_evict_ids.is_empty():
		_pending_evict_mutex.unlock()
		return
	var pending: Array[int] = _pending_evict_ids.duplicate()
	_pending_evict_ids.clear()
	_pending_evict_mutex.unlock()
	for id in pending:
		evict_all_caches(id)


static func _evict_db_caches(db_id: int) -> void:
	if db_id == 0:
		return
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		flush_pending_cache_evictions()
		evict_all_caches(db_id)
	else:
		enqueue_cache_eviction(db_id)


## Call before the program exits or the session is dropped: releases transient bulk handles and waits for a
## season batch still running on its background thread (a process quitting under a running batch hangs) and drops it unapplied.
## Job. One at a time, off the main thread (ADR-0006, ADR-0011).
func shutdown() -> void:
	multi_end()
	_finish_ratings(false)
	if db != null:
		_evict_db_caches(db.get_instance_id())


## Safety net when a [GameSession] is dropped without calling [method shutdown]: cancels and joins any
## in-flight [SeasonBatch] background threads inline so the process never exits under a live rating thread
## or worker pool. Completely idempotent after an explicit [method shutdown].
## Inline (no method calls or lambdas on a RefCounted with refcount 0 to avoid refcount resurrection/double-free).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_multi_run = {}
		_multi_stop_latched = false
		_bulk_left = -1
		_bulk_share = 0
		_bulk_rem = 0
		_bulk_overshoot = false
		var prev: SeasonBatch = _rating_prev
		var curr: SeasonBatch = _rating_batch
		_rating_prev = null
		_rating_batch = null
		if prev != null:
			prev.cancel()
		if curr != null:
			curr.cancel()
		if prev != null:
			prev.finish()
		if curr != null:
			curr.finish()


## Action. Releases any active transient stepped multi-season bulk counters and `_multi_run` handle
## WITHOUT cancelling persisted Phù Bảo `sealing_job` by default (ADR-0011 Section 4, time-and-turn.md Rule 7).
## Pass `{"cancel_sealing": true}` to explicitly cancel an active `sealing_job` (`Cancelled` before `Drawn`),
## or `{"replan_ratings": true}` on early abort outside save/shutdown to replan ratings at full budget.
func multi_end(opts: Dictionary = {}) -> Dictionary:
	var cancel_sealing: bool = bool(opts.get("cancel_sealing", false))
	var replan: bool = bool(opts.get("replan_ratings", false)) or cancel_sealing
	var had_bulk_active: bool = (_bulk_left > 0) or _bulk_overshoot
	var digest: Dictionary = {}
	if not _multi_run.is_empty() and int(_multi_run.get("elapsed_seasons", 0)) >= 2:
		digest = _compile_seclusion_digest(Array(_multi_run.get("digest_event_ids", [])))
	var out: Dictionary = {"ok": true, "code": "", "reason": "", "seasons_spent": 0, "events": [], "lines": [], "digest": digest}
	if cancel_sealing and player != null and player.sealing_job is Dictionary:
		out = _cancel_sealing_job_internal("player_cancel")
		if not digest.is_empty():
			out["digest"] = digest
	_multi_run = {}
	_multi_stop_latched = false
	if replan and had_bulk_active and _rating_batch != null and not life_over and ratings_on():
		_rating_batch.cancel()
		_rating_batch.finish()
		_rating_batch = null
		_bulk_end()
		_start_ratings()
	else:
		_bulk_end()
	return out


static func _mint_playthrough_id() -> String:
	var ts: int = int(Time.get_unix_time_from_system())
	var crypto := Crypto.new()
	var nonce: String = crypto.generate_random_bytes(8).hex_encode()
	return "pt_%d_%s" % [ts, nonce]


## True when Power Rankings runs (combat_rankings.json "enabled").
## Read-only. Never changes the world (ADR-0006 decision 1).
func ratings_on() -> bool:
	return ratings != null and ratings.enabled()


## Plans this season's rating batch and, with [member ratings_background], starts it.
## Preserves Formula I exact remainder distribution (`B mod M`) and mid-retreat overshoot protection.
func _start_ratings() -> void:
	if not ratings_on() or life_over:
		return
	sync_player()
	var budget: int = -1
	if _bulk_left > 0:
		budget = _bulk_share
		if _bulk_rem > 0:
			budget += 1
			_bulk_rem -= 1
	elif _bulk_overshoot:
		budget = 0
	_rating_batch = ratings.plan_season(seed_value, season_index(), year, season, player, sheet(), budget)
	if ratings_background:
		_rating_batch.start()


## Starts a command that passes [param seasons] seasons back to back: the `M = seasons - 1` internal seasons
## share one `season_fight_budget` exactly (`floor(B / M)` + `1` on the first `B mod M` seasons, Formula I).
## [method _bulk_end] when it returns.
func _bulk_begin(seasons: int) -> void:
	if seasons < 2 or not ratings_on():
		return
	var b_total: int = maxi(0, int(ratings.knob("season_fight_budget")))
	var m: int = seasons - 1
	_bulk_left = seasons
	_bulk_share = int(b_total / m)
	_bulk_rem = b_total % m
	_bulk_overshoot = false


func _bulk_end() -> void:
	_bulk_left = -1
	_bulk_share = 0
	_bulk_rem = 0
	_bulk_overshoot = false


## [game seed, season key] for Power Rankings' keyed event-fight seeds (EventResolver.rating_clock).
func _rating_clock() -> Array:
	return [seed_value, season_index()]


## The season-end step of rule 13 (one season late, 2026-11-22): the previous season's batch completes and applies, in
## the fixed order, and this season's batch becomes the previous one, to apply at the end of the next season.
func _roll_ratings() -> void:
	var prev: SeasonBatch = _rating_prev
	_rating_prev = _rating_batch
	_rating_batch = null
	if prev != null:
		_apply_batch(prev)


## Completes every pending batch and applies them, oldest first ([param apply] false stops and drops them instead:
## quitting, or a life or world being replaced). Tools and tests use it to flush the lag.
func _finish_ratings(apply: bool = true) -> void:
	var prev: SeasonBatch = _rating_prev
	var curr: SeasonBatch = _rating_batch
	_rating_prev = null
	_rating_batch = null
	if not apply:
		if prev != null:
			prev.cancel()   # its results are dropped: a running batch stops at its next fight
		if curr != null:
			curr.cancel()
		if prev != null:
			prev.finish()
		if curr != null:
			curr.finish()
		return
	if prev != null:
		_apply_batch(prev)
	if curr != null:
		_apply_batch(curr)


## Completes [param b] (waits for its background run, or runs it now) and applies it.
func _apply_batch(b: SeasonBatch) -> void:
	_complete_batch(b)
	if ratings != null:
		ratings.apply_batch(b)
		last_rating_batch = {"season": b.season, "budget": b.budget, "panels": b.panels.filter(func(p): return not p.result.is_empty()).size(),
			"queued": b.waiting, "panel_fights": b.panel_fights, "pair_fights": b.pair_fights, "pairs": b.pairs.size()}
		if player != null and player.is_player and not life_over and ratings_on():
			var peek: Dictionary = ratings.peek_person(player.to_dict())
			if str(peek.get("state", "")) == RatingService.RATED:
				_record_milestone("van_dinh_rank")


## Waits for [param b]'s background run, or runs it now when it was not started (a restored batch has already run).
func _complete_batch(b: SeasonBatch) -> void:
	b.finish()
	if not b.ran:
		b.run(true)


## The player's shown power (Power Rankings rule 10): the power number when ratings run (opening it while Stale runs
## the player's panel now, once per build: Edge Cases), else chiến lực. Returns {value, text, provisional}.
## Read-only. Never changes the world (ADR-0006 decision 1).
func player_power() -> Dictionary:
	if not ratings_on():
		var cl: float = CombatPower.compute(player, gd, db, sheet()).total
		return {"value": cl, "text": "Chiến lực %.0f" % cl, "provisional": false}
	return power_of_person(player.id)


## After an action that can change the player's build or realm (ADR-0006 decision 1; power-rankings.md Edge Cases):
## syncs the player's record, refreshes its rating and, when it is Stale, runs the player's panel (once per build, on
## the action's thread). The season pass does not call it: there the season batch plans the player's panel (rule 14).
func _sync_and_rate() -> void:
	sync_player()
	_bump_state_revision()
	if player == null or life_over or not ratings_on():
		return
	var rec: Dictionary = ratings.refresh_person(db.get_record("people", player.id))
	if str(rec.state) == RatingService.STALE:
		ratings.run_panel(player, sheet(), seed_value, season_index())


## A person's shown power: {value, text, provisional} (the power number when ratings run, else chiến lực).
## Read-only. Never changes the world (ADR-0006 decision 1).
func power_of_person(id: String) -> Dictionary:
	var p: Dictionary = db.get_record("people", id)
	if not ratings_on():
		return {"value": float(p.get("power", 0.0)), "text": "chiến lực %.0f" % float(p.get("power", 0.0)), "provisional": false}
	if player != null and id == player.id:
		p = player.to_dict()   # the player as it is now, which its record may not show until the next action syncs it
	var rec: Dictionary = ratings.peek_person(p)
	var n: int = ratings.ladder.power_number(float(rec.base) + float(rec.offset))
	var prov: bool = str(rec.state) == RatingService.PROVISIONAL
	return {"value": float(n), "text": "power %s%s" % [_thousands(n), "?" if prov else ""], "provisional": prov}


static func _thousands(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- Save / load ------------------------------------------------------------------

## Whole session as a JSON-safe Dictionary (ADR-0011 Sections 3-5).
## Defaults [param copy_tables] to true for full deep-copy isolation; disk-save paths writing
## straight to [method SaveStore.write] without mutating table records may pass false (ADR-0011 D4).
## Job. One at a time, off the main thread (ADR-0006).
func to_dict(copy_tables: bool = true) -> Dictionary:
	sync_player()
	multi_end()
	return {
		"version": SAVE_VERSION, "seed": str(seed_value), "rng_state": str(rng.state), "rng_seed": str(rng.seed),
		"year": year, "season": season, "player_id": player.id, "db": db.to_dict(copy_tables),
		"pending_event": pending_event.duplicate(true), "pending_meta": pending_meta.duplicate(true),
		"pending_mercy": pending_mercy.duplicate(true),
		"pending_perk_offer": pending_perk_offer.duplicate(true),
		"pending_perk_context": pending_perk_context,
		"pending_way_glimpse": pending_way_glimpse.duplicate(true),
		"life_over": life_over, "epitaph": epitaph_text, "cheated": cheated,
		"edge": edge, "co_duyen_used": co_duyen_used.duplicate(true),
		"season_time_used": season_time_used,
		"knowledge": knowledge.to_dict() if knowledge != null else {},
		"rating_pending": _pending_rating_results(),
		"rating_current": _current_rating_results(),
		"playthrough_mode": playthrough_mode,
		"playthrough_id": playthrough_id,
		"playthrough_status": playthrough_status,
		"karma": karma,
		"k_new_this_life": k_new_this_life,
		"start_realm_this_life": start_realm_this_life,
		"is_heir_life": is_heir_life,
		"continue_generation": continue_generation,
		"fated_continue_generation": fated_continue_generation,
		"heir_baselines": _normalize_heir_baselines(heir_baselines),
		"death_reloaded": death_reloaded,
		"past_ties": past_ties.duplicate(true),
		"recognition_used": recognition_used,
		"tribulation_enabled": tribulation_enabled,
		"pending_tribulation_reward": pending_tribulation_reward.duplicate(true),
		"last_death": {
			"player_id": _last_death_player_id,
			"killer": _last_death_killer,
			"disciples": _last_death_disciples.duplicate(true),
			"sect_id": _last_death_sect_id,
			"region_id": _last_death_region_id,
			"surname": _last_death_surname,
			"karma_earned": _last_death_karma_earned,
			"natal_beast_id": _last_death_natal_beast_id,
			"estate_held": _last_death_estate_held,
			"default_heir": _last_death_default_heir,
		},
	}


## Rule 13, one season late: the previous season's batch has not applied yet, so a save waits for it to finish and keeps
## its results, to apply at the end of this season after a load.
func _pending_rating_results() -> Dictionary:
	if _rating_prev == null:
		return {}
	_complete_batch(_rating_prev)
	return _rating_prev.results_to_dict()


## ADR-0011 Section 4 (AC-SL-06b): drains the current season's batch and serializes its finished results so mid-season
## reloads preserve exact Power Rankings determinism without re-planning against mutated mid-season WorldDB.
func _current_rating_results() -> Dictionary:
	if _rating_batch == null:
		return {}
	_complete_batch(_rating_batch)
	return _rating_batch.results_to_dict()


## Validates the serialized WorldDB structure before calling [method WorldDB.from_dict] (ADR-0011 Section 3).
static func _validate_db_dict(raw_db: Dictionary) -> String:
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return "Save database is missing a valid 'tables' object."
	if raw_db.has("next_id") and not (raw_db["next_id"] is Dictionary):
		return "Save database 'next_id' must be a Dictionary."
	var raw_tables: Dictionary = raw_tables_v
	for t in WorldDB.TABLES.keys():
		if not raw_tables.has(t):
			continue
		var tbl_v: Variant = raw_tables[t]
		if not (tbl_v is Dictionary):
			return "Save table '%s' must be a Dictionary." % t
		var tbl: Dictionary = tbl_v
		for k in tbl:
			if not (k is String) or str(k) == "":
				return "Save table '%s' contains an invalid record key." % t
			var rec_v: Variant = tbl[k]
			if not (rec_v is Dictionary):
				return "Save record '%s' in table '%s' must be a Dictionary." % [str(k), t]
			var rec: Dictionary = rec_v
			var rid_v: Variant = rec.get("id", null)
			if not (rid_v is String) or str(rid_v) != str(k):
				return "Save record '%s' in table '%s' has mismatched or missing id." % [str(k), t]
	return ""


## Serializes this session directly to [param store] under [param slot] using zero-copy
## `to_dict(false)` (ADR-0011 D4). Optional [param extra_fields] (e.g. `"frontend"`) are
## attached to the transient outer envelope only; live table records are never mutated.
## Returns [constant OK] or a Godot [enum Error].
func save_to_store(store: SaveStore, slot: String, extra_fields: Dictionary = {}) -> int:
	if store == null or db == null or player == null:
		return ERR_INVALID_PARAMETER
	var doc: Dictionary = to_dict(false)
	for k in extra_fields:
		if str(k) != "db":
			doc[k] = extra_fields[k]
	return store.write(slot, doc)


## Reads [param slot] from [param store] and restores it via zero-copy `load_dict(parsed, true)`
## because [method SaveStore.read] hands over a freshly parsed JSON tree owned exclusively by this load (ADR-0011 D4).
func load_from_store(store: SaveStore, slot: String) -> Dictionary:
	if store == null:
		return {"ok": false, "lines": ["Save store is not configured."]}
	var parsed: Variant = store.read(slot)
	if not (parsed is Dictionary):
		return {"ok": false, "lines": ["Cannot read save '%s'." % slot]}
	return load_dict(parsed, true)


## Restores a session saved by [method to_dict] with strict pre-mutation validation (ADR-0011 Sections 3-5).
## Returns {ok, lines}. On failure, no session fields are mutated and running rating batches are untouched.
## Defaults [param owns_dict] to false so caller mutations cannot alias live WorldDB records; disk-load paths
## handing over a freshly JSON-parsed dictionary owned exclusively by this load may pass true (ADR-0011 D4).
## Job. One at a time, off the main thread (ADR-0006).
func load_dict(d: Variant, owns_dict: bool = false) -> Dictionary:
	# 1(a). Root Dictionary and exact-integer version gate.
	if not (d is Dictionary):
		return {"ok": false, "lines": ["Save data must be a Dictionary."]}
	var data: Dictionary = d
	var raw_ver: Variant = data.get("version", null)
	if not data.has("version") or not DataRegistry.is_json_int(raw_ver):
		return {"ok": false, "lines": ["Save version %s is not supported." % str(raw_ver)]}
	var ver: int = int(raw_ver)
	if ver == 2:
		return {"ok": false, "lines": ["This save uses the old 300-level ladder and cannot be loaded."]}
	if not SAVE_VERSIONS_READ.has(ver):
		return {"ok": false, "lines": ["Save version %s is not supported." % str(ver)]}

	# 1(b). Required envelope keys and 64-bit integer string/number checks.
	for req_k in ["seed", "rng_seed", "rng_state", "year", "season", "player_id", "db"]:
		if not data.has(req_k):
			return {"ok": false, "lines": ["Save is missing required field '%s'." % req_k]}
	var parsed_seed: Dictionary = SeasonBatch._parse_int64(data["seed"])
	if not bool(parsed_seed.ok):
		return {"ok": false, "lines": ["Save has invalid 'seed'."]}
	var parsed_rng_seed: Dictionary = SeasonBatch._parse_int64(data["rng_seed"])
	if not bool(parsed_rng_seed.ok):
		return {"ok": false, "lines": ["Save has invalid 'rng_seed'."]}
	var parsed_rng_state: Dictionary = SeasonBatch._parse_int64(data["rng_state"])
	if not bool(parsed_rng_state.ok):
		return {"ok": false, "lines": ["Save has invalid 'rng_state'."]}
	if not DataRegistry.is_json_int(data["year"]):
		return {"ok": false, "lines": ["Save has invalid 'year'."]}
	if not DataRegistry.is_json_int(data["season"]):
		return {"ok": false, "lines": ["Save has invalid 'season'."]}
	if not (data["player_id"] is String) or str(data["player_id"]) == "":
		return {"ok": false, "lines": ["Save has invalid 'player_id'."]}
	if not (data["db"] is Dictionary):
		return {"ok": false, "lines": ["Save has invalid 'db'."]}

	var next_seed: int = int(parsed_seed.value)
	var next_rng_seed: int = int(parsed_rng_seed.value)
	var next_rng_state: int = int(parsed_rng_state.value)
	var next_year: int = int(data["year"])
	var next_season_raw: int = int(data["season"])
	var pid: String = str(data["player_id"])
	var raw_db: Dictionary = data["db"]

	# 1(c). Fail-closed fast-path w_meta pre-check BEFORE WorldDB.from_dict().
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return {"ok": false, "lines": ["Save database is missing a valid 'tables' object."]}
	var raw_tables: Dictionary = raw_tables_v
	var raw_world_v: Variant = raw_tables.get("world", {})
	if not (raw_world_v is Dictionary):
		return {"ok": false, "lines": ["Save database has an invalid 'world' table."]}
	var raw_world: Dictionary = raw_world_v
	var raw_meta_v: Variant = raw_world.get("w_meta", null)
	var meta: Dictionary = {}
	if raw_meta_v != null:
		if not (raw_meta_v is Dictionary):
			return {"ok": false, "lines": ["Save database has an invalid 'w_meta' record."]}
		meta = raw_meta_v

	var has_reg: bool = gd != null and gd.registry != null
	var map_now: String = str(gd.file(ContinentData.DATA_FILE).get("map_version", "")) if (has_reg and gd.registry.has_file(ContinentData.DATA_FILE)) else ""
	var prov_now: int = int(gd.file(Provinces.FILE).get("provinces_version", 0)) if (has_reg and gd.registry.has_file(Provinces.FILE)) else 0
	var wdv_now: int = int(gd.file("world_history").get("world_data_version", 0)) if (has_reg and gd.registry.has_file("world_history")) else 0
	var requires_meta: bool = map_now != "" or prov_now > 0 or wdv_now > 0
	if requires_meta and meta.is_empty():
		return {"ok": false, "lines": ["This save is missing world metadata (w_meta) and cannot be loaded."]}
	if map_now != "":
		var meta_map_v: Variant = meta.get("map_version", null)
		var meta_map: String = str(meta_map_v) if meta_map_v is String else ""
		if meta_map != map_now:
			# World Generation Core Rule 13: the terrain is read from the data files, so a save made on another map is refused
			return {"ok": false, "lines": ["This save was made on map version %s; this game has map version %s. It cannot be loaded." % [meta_map if meta_map != "" else "?", map_now]]}
	if prov_now > 0:
		var meta_prov_v: Variant = meta.get("provinces_version", null)
		if not DataRegistry.is_json_int(meta_prov_v) or int(meta_prov_v) != prov_now:
			# ADR-0008 decision 10 (user D7, 2026-11-24): a save made before the provinces table is refused, not migrated
			var got_prov: String = str(int(meta_prov_v)) if DataRegistry.is_json_int(meta_prov_v) else str(meta_prov_v)
			return {"ok": false, "lines": ["This save was made before provinces were part of the world (provinces version %s; this game has %d). It cannot be loaded." % [got_prov, prov_now]]}
	if wdv_now > 0:
		var meta_wdv_v: Variant = meta.get("world_data_version", null)
		if not DataRegistry.is_json_int(meta_wdv_v) or int(meta_wdv_v) != wdv_now:
			# ADR-0009 decision 9 (2026-11-26): a save made on another world data version is refused, not migrated
			var got_wdv: String = str(int(meta_wdv_v)) if DataRegistry.is_json_int(meta_wdv_v) else str(meta_wdv_v)
			return {"ok": false, "lines": ["This save was made with world data version %s; this game has %d. It cannot be loaded." % [got_wdv, wdv_now]]}

	# 1(d). Structural validation across all remaining deserializers and state-tuple invariants (pre-mutation).
	var db_err: String = _validate_db_dict(raw_db)
	if db_err != "":
		return {"ok": false, "lines": [db_err]}
	var raw_people_v: Variant = raw_tables.get("people", null)
	if not (raw_people_v is Dictionary) or not (raw_people_v as Dictionary).has(pid):
		return {"ok": false, "lines": ["Save references missing player '%s'." % pid]}
	var raw_player_rec: Dictionary = (raw_people_v as Dictionary)[pid]
	var char_err: String = Character.validate_dict(raw_player_rec)
	if char_err != "":
		return {"ok": false, "lines": ["Save has invalid player record: %s" % char_err]}

	for dict_key in ["pending_event", "pending_meta", "pending_mercy", "pending_way_glimpse", "pending_tribulation_reward", "last_death", "knowledge", "rating_pending", "rating_current", "co_duyen_used", "heir_baselines"]:
		if data.has(dict_key) and not (data[dict_key] is Dictionary):
			return {"ok": false, "lines": ["Save field '%s' must be a Dictionary." % dict_key]}
	if data.has("heir_baselines"):
		var raw_hb: Dictionary = data["heir_baselines"] as Dictionary
		for hbk in raw_hb.keys():
			var hbv: Variant = raw_hb[hbk]
			var hbvt: int = typeof(hbv)
			if (hbvt != TYPE_INT and hbvt != TYPE_FLOAT) or is_nan(float(hbv)) or is_inf(float(hbv)):
				return {"ok": false, "lines": ["Save field 'heir_baselines.%s' must be a finite number." % str(hbk)]}
	if data.has("past_ties") and not (data["past_ties"] is Array):
		return {"ok": false, "lines": ["Save field 'past_ties' must be an Array."]}
	if data.has("life_over") and not (data["life_over"] is bool):
		return {"ok": false, "lines": ["Save field 'life_over' must be a bool."]}
	if data.has("playthrough_id") and not (data["playthrough_id"] is String):
		return {"ok": false, "lines": ["Save field 'playthrough_id' must be a String."]}
	for int_key in ["karma", "k_new_this_life", "start_realm_this_life", "recognition_used", "continue_generation", "fated_continue_generation"]:
		if data.has(int_key) and not DataRegistry.is_json_int(data[int_key]):
			return {"ok": false, "lines": ["Save field '%s' must be an exact integer." % int_key]}
	if data.has("season_time_used"):
		var stu_t: int = typeof(data["season_time_used"])
		if (stu_t != TYPE_INT and stu_t != TYPE_FLOAT) or is_nan(float(data["season_time_used"])) or is_inf(float(data["season_time_used"])):
			return {"ok": false, "lines": ["Save field 'season_time_used' must be a finite number."]}
	var raw_ld: Dictionary = Dictionary(data.get("last_death", {}))
	if raw_ld.has("disciples") and not (raw_ld["disciples"] is Array):
		return {"ok": false, "lines": ["Save field 'last_death.disciples' must be an Array."]}
	if raw_ld.has("karma_earned") and not DataRegistry.is_json_int(raw_ld["karma_earned"]):
		return {"ok": false, "lines": ["Save field 'last_death.karma_earned' must be an exact integer."]}
	if raw_ld.has("natal_beast_id") and not (raw_ld["natal_beast_id"] is String):
		return {"ok": false, "lines": ["Save field 'last_death.natal_beast_id' must be a String."]}
	if raw_ld.has("estate_held") and not (raw_ld["estate_held"] is bool):
		return {"ok": false, "lines": ["Save field 'last_death.estate_held' must be a bool."]}
	if raw_ld.has("default_heir") and not (raw_ld["default_heir"] is String):
		return {"ok": false, "lines": ["Save field 'last_death.default_heir' must be a String."]}

	var parsed_co_duyen: Dictionary = {}
	if data.has("co_duyen_used"):
		var raw_cdu: Dictionary = data["co_duyen_used"]
		for k in raw_cdu.keys():
			var pk: Dictionary = SeasonBatch._parse_int64(k)
			if not bool(pk.ok) or not DataRegistry.is_json_int(raw_cdu[k]):
				return {"ok": false, "lines": ["Save field 'co_duyen_used' has invalid key or count."]}
			parsed_co_duyen[int(pk.value)] = maxi(0, int(raw_cdu[k]))

	# State-tuple invariants: (life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context).
	var next_life_over: bool = bool(data.get("life_over", false))
	var player_alive: bool = bool(raw_player_rec.get("alive", true))
	var next_mode: String = KarmicRules.MODE_ONE_LIFE
	if data.has("playthrough_mode"):
		if not (data["playthrough_mode"] is String):
			return {"ok": false, "lines": ["Save field 'playthrough_mode' must be a String."]}
		next_mode = str(data["playthrough_mode"])
		if next_mode != KarmicRules.MODE_ONE_LIFE and next_mode != KarmicRules.MODE_CONTINUE:
			return {"ok": false, "lines": ["Save has unrecognized playthrough_mode '%s'." % next_mode]}
	var next_status: String = KarmicRules.STATUS_ENDED if next_life_over else KarmicRules.STATUS_ACTIVE
	if data.has("playthrough_status"):
		if not (data["playthrough_status"] is String):
			return {"ok": false, "lines": ["Save field 'playthrough_status' must be a String."]}
		next_status = str(data["playthrough_status"])
		if next_status != KarmicRules.STATUS_ACTIVE and next_status != KarmicRules.STATUS_SUCCESSION and next_status != KarmicRules.STATUS_ENDED:
			return {"ok": false, "lines": ["Save has unrecognized playthrough_status '%s'." % next_status]}
	if next_status == KarmicRules.STATUS_ACTIVE:
		if next_life_over or not player_alive:
			return {"ok": false, "lines": ["Save has inconsistent active playthrough state (life_over=%s, alive=%s)." % [str(next_life_over), str(player_alive)]]}
	elif next_status == KarmicRules.STATUS_SUCCESSION:
		if not next_life_over or next_mode != KarmicRules.MODE_CONTINUE or player_alive:
			return {"ok": false, "lines": ["Save has inconsistent succession playthrough state (mode=%s, life_over=%s, alive=%s)." % [next_mode, str(next_life_over), str(player_alive)]]}
	elif next_status == KarmicRules.STATUS_ENDED:
		if not next_life_over or player_alive:
			return {"ok": false, "lines": ["Save has inconsistent ended playthrough state (life_over=%s, alive=%s)." % [str(next_life_over), str(player_alive)]]}

	var next_perk_offer: Array = []
	if data.has("pending_perk_offer"):
		if not (data["pending_perk_offer"] is Array):
			return {"ok": false, "lines": ["Save field 'pending_perk_offer' must be an Array."]}
		var has_edges: bool = has_reg and gd.registry.has_file("character_edges")
		for perk_v in (data["pending_perk_offer"] as Array):
			if not (perk_v is String) or str(perk_v) == "":
				return {"ok": false, "lines": ["Save field 'pending_perk_offer' contains an invalid perk id."]}
			var perk_id: String = str(perk_v)
			if has_edges and ProgressionEdges.perk(gd, perk_id).is_empty():
				return {"ok": false, "lines": ["Save field 'pending_perk_offer' references unknown perk '%s'." % perk_id]}
			next_perk_offer.append(perk_id)
		if not next_perk_offer.is_empty() and (next_life_over or next_status != KarmicRules.STATUS_ACTIVE):
			return {"ok": false, "lines": ["Save has non-empty 'pending_perk_offer' on a non-active playthrough."]}
	var next_perk_context: String = ""
	if data.has("pending_perk_context"):
		if not (data["pending_perk_context"] is String):
			return {"ok": false, "lines": ["Save field 'pending_perk_context' must be a String."]}
		next_perk_context = str(data["pending_perk_context"])
		if next_perk_context != "" and next_perk_context != "birth" and next_perk_context != "heir" and next_perk_context != "rebirth":
			return {"ok": false, "lines": ["Save has unrecognized 'pending_perk_context' '%s'." % next_perk_context]}

	# The Way (#39, ADR-0016 Decision 4): pre-mutation validation of additive pending_way_glimpse.
	var next_way_glimpse: Dictionary = {}
	if data.has("pending_way_glimpse"):
		var raw_wg: Dictionary = data["pending_way_glimpse"] as Dictionary
		if not raw_wg.is_empty():
			if next_life_over or next_status != KarmicRules.STATUS_ACTIVE:
				return {"ok": false, "lines": ["Save has non-empty 'pending_way_glimpse' on a non-active playthrough."]}
			var wg_realm_v: Variant = raw_wg.get("realm", null)
			if not DataRegistry.is_json_int(wg_realm_v) or int(wg_realm_v) < 0:
				return {"ok": false, "lines": ["Save field 'pending_way_glimpse.realm' must be a non-negative integer."]}
			var wg_offer_v: Variant = raw_wg.get("offer", null)
			if not (wg_offer_v is Array) or (wg_offer_v as Array).is_empty():
				return {"ok": false, "lines": ["Save field 'pending_way_glimpse.offer' must be a non-empty Array."]}
			var has_dao_file: bool = has_reg and gd.registry.has_file(DaoWay.DATA_FILE)
			var clean_wg_offer: Array = []
			for w_item in wg_offer_v as Array:
				if not (w_item is String) or (w_item as String).strip_edges() == "":
					return {"ok": false, "lines": ["Save field 'pending_way_glimpse.offer' contains an invalid Way id."]}
				var w_id: String = (w_item as String).strip_edges()
				if has_dao_file and DaoWay.way(gd, w_id).is_empty():
					return {"ok": false, "lines": ["Save field 'pending_way_glimpse.offer' references unknown Way '%s'." % w_id]}
				clean_wg_offer.append(w_id)
			var wg_src_v: Variant = raw_wg.get("source_event", "")
			if not (wg_src_v is String):
				return {"ok": false, "lines": ["Save field 'pending_way_glimpse.source_event' must be a String."]}
			var wg_slot_s: String = ""
			if raw_wg.has("slot_key"):
				var wg_sk_v: Variant = raw_wg["slot_key"]
				if not (wg_sk_v is String):
					return {"ok": false, "lines": ["Save field 'pending_way_glimpse.slot_key' must be a String."]}
				wg_slot_s = (wg_sk_v as String).strip_edges()
				if wg_slot_s != "" and wg_slot_s != DaoWay.AVATAR_GLIMPSE_KEY and not (wg_slot_s.is_valid_int() and wg_slot_s.to_int() >= 0):
					return {"ok": false, "lines": ["Save field 'pending_way_glimpse.slot_key' is invalid ('%s')." % wg_slot_s]}
			next_way_glimpse = {
				"realm": int(wg_realm_v),
				"offer": clean_wg_offer,
				"source_event": str(wg_src_v),
			}
			if wg_slot_s != "":
				next_way_glimpse["slot_key"] = wg_slot_s

	# MapKnowledge validation & decode pre-mutation (bounds against continent grid when loaded).
	var loaded_knowledge: MapKnowledge = null
	var kd: Dictionary = Dictionary(data.get("knowledge", {}))
	if not kd.is_empty():
		var max_w: int = MapKnowledge.DEFAULT_MAX_DIM
		var max_h: int = MapKnowledge.DEFAULT_MAX_DIM
		if has_reg and gd.registry.has_file(ContinentData.DATA_FILE):
			var gsize: Variant = gd.file(ContinentData.DATA_FILE).get("grid", null)
			if gsize is Array and (gsize as Array).size() >= 2:
				max_w = maxi(1, int((gsize as Array)[0]))
				max_h = maxi(1, int((gsize as Array)[1]))
		var k_err: String = MapKnowledge.validate_dict(kd, max_w, max_h)
		if k_err != "":
			return {"ok": false, "lines": ["Save has invalid map knowledge: %s" % k_err]}
		loaded_knowledge = MapKnowledge.from_dict(kd, max_w, max_h)
		if loaded_knowledge == null:
			return {"ok": false, "lines": ["Save has corrupt map knowledge bitset."]}

	# SeasonBatch validation pre-mutation.
	var pending_ratings_dict: Dictionary = Dictionary(data.get("rating_pending", {}))
	if not pending_ratings_dict.is_empty():
		var rp_err: String = SeasonBatch.validate_results(pending_ratings_dict)
		if rp_err != "":
			return {"ok": false, "lines": ["Save has invalid 'rating_pending': %s" % rp_err]}
	var current_ratings_dict: Dictionary = Dictionary(data.get("rating_current", {}))
	if not current_ratings_dict.is_empty():
		var rc_err: String = SeasonBatch.validate_results(current_ratings_dict)
		if rc_err != "":
			return {"ok": false, "lines": ["Save has invalid 'rating_current': %s" % rc_err]}

	# Build WorldDB pre-mutation; copy_tables = true by default so input mutations cannot alias live state,
	# while disk-load paths owning freshly JSON-parsed input pass owns_dict = true to avoid peak RAM duplication (ADR-0011 D4).
	var loaded_db: WorldDB = WorldDB.from_dict(raw_db, not owns_dict)
	if not loaded_db.has_record("people", pid):
		return {"ok": false, "lines": ["Save references missing player '%s'." % pid]}

	# --- COMMIT POINT: all pre-mutation checks passed; apply state atomically ---
	multi_end()
	_finish_ratings(false)
	_player_migrated = false
	_player_migration_refund_pts = 0
	_notices = []
	_events = []
	last_rating_batch = {}
	last_tribulation = {}
	tribulation_prep = {}
	_bulk_left = -1
	_bulk_share = 0
	_bulk_rem = 0
	_bulk_overshoot = false

	seed_value = next_seed
	# ADR-0011 Section 4 / deterministic-sim-core Rule 6: assign rng.seed strictly BEFORE signed int64 rng.state.
	rng.seed = next_rng_seed
	rng.state = next_rng_state
	year = next_year
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	season = clampi(next_season_raw, 0, spy - 1)
	if db != null and db != loaded_db:
		_evict_db_caches(db.get_instance_id())
	db = loaded_db

	Ties.migrate(gd, db, year * spy + season)   # NPC Relationships: masters kept only in master_id
	var load_warnings: Array = []
	var tree_baseline: String = DaoDoTree.BASELINE
	var tree_nodes_map: Dictionary = tree.nodes
	for rec in db.all("people"):
		var lc_v: Variant = rec.get("linh_can", null)
		if lc_v is Dictionary:
			var lc_d: Dictionary = lc_v
			if not (lc_d.has("variants") and lc_d.has("rolled")):
				rec["linh_can"] = LinhCan.migrate_record(lc_d, gd)
		var is_beast: bool = bool(rec.get("is_beast", false))
		var old_ladder: bool = not rec.has("level")
		if old_ladder:
			Ladder.migrate_record(rec, gd)
		if not is_beast:
			if not rec.has("techniques"):
				CongPhap.migrate_record(rec, db, gd)
			if old_ladder:
				# The old map's ids mean nothing on the new map: the points come back unspent.
				rec["tree_nodes"] = []
				rec["tree_points"] = Ladder.points_total(gd, int(rec.level))
				rec["tree_baseline"] = ""
			if str(rec.get("tree_baseline", "")) != tree_baseline:
				migrate_tree_record(rec)
			var raw_tn: Variant = rec.get("tree_nodes", null)
			if raw_tn is Array and not (raw_tn as Array).is_empty():
				for n in raw_tn as Array:
					if not tree_nodes_map.has(int(n)):
						prune_removed_tree_nodes(rec)
						break
			var raw_ic: Variant = rec.get("insect_colonies", null)
			if (raw_ic is Array and not (raw_ic as Array).is_empty()) or (not (raw_ic is Array) and bool(rec.get("is_player", false))):
				BeastKeeper.migrate_companion_record(rec, gd)
		else:
			if str(rec.get("tree_baseline", "")) != tree_baseline:
				rec["tree_baseline"] = tree_baseline
			BeastKeeper.migrate_companion_record(rec, gd)
		var nat_warn: String = _migrate_and_sanitize_natal_record(rec, spy)
		if nat_warn != "":
			load_warnings.append(nat_warn)
	_wire()
	_reallocate_migrated()
	_migrate_and_sanitize_talismans(data, pid, load_warnings)
	player = Character.from_dict(db.get_record("people", pid))
	if ticker != null:
		ticker.player = player
	var migrated: bool = _player_migrated

	life_over = next_life_over
	pending_event = Dictionary(data.get("pending_event", {})).duplicate(true)
	pending_meta = Dictionary(data.get("pending_meta", {})).duplicate(true)
	pending_mercy = Dictionary(data.get("pending_mercy", {})).duplicate(true)
	pending_perk_offer = next_perk_offer.duplicate(true)
	pending_perk_context = next_perk_context
	pending_way_glimpse = next_way_glimpse.duplicate(true)
	cheated = bool(data.get("cheated", false)) or force_cheated
	edge = bool(data.get("edge", true))
	if not raw_player_rec.has("has_edge"):
		player.has_edge = edge
	season_time_used = clampf(float(data.get("season_time_used", player.season_time_used)), 0.0, 1.0)
	player.season_time_used = season_time_used
	co_duyen_used = parsed_co_duyen
	epitaph_text = str(data.get("epitaph", ""))
	playthrough_mode = next_mode
	playthrough_id = str(data.get("playthrough_id", ""))
	playthrough_status = next_status
	karma = maxi(0, int(data.get("karma", 0)))
	k_new_this_life = maxi(0, int(data.get("k_new_this_life", 0)))
	var realm_max: int = maxi(0, gd.realms().size() - 1)
	start_realm_this_life = clampi(int(data.get("start_realm_this_life", 0)), 0, realm_max)
	is_heir_life = bool(data.get("is_heir_life", false))
	continue_generation = maxi(1, int(data.get("continue_generation", 1)))
	if data.has("fated_continue_generation"):
		fated_continue_generation = maxi(0, int(data["fated_continue_generation"]))
	else:
		fated_continue_generation = continue_generation if player.birth_mode == "thien_dinh" else 0
	heir_baselines = _normalize_heir_baselines(Dictionary(data.get("heir_baselines", {})))
	death_reloaded = bool(data.get("death_reloaded", false))
	past_ties = Array(data.get("past_ties", [])).duplicate(true)
	recognition_used = clampi(int(data.get("recognition_used", 0)), 0, maxi(0, KarmicRules.recognition_max(gd)))
	tribulation_enabled = bool(data.get("tribulation_enabled", TribulationRules.is_enabled(gd)))
	pending_tribulation_reward = Dictionary(data.get("pending_tribulation_reward", {})).duplicate(true)
	_last_death_player_id = str(raw_ld.get("player_id", ""))
	_last_death_killer = str(raw_ld.get("killer", ""))
	_last_death_disciples = Array(raw_ld.get("disciples", [])).duplicate(true)
	_last_death_sect_id = str(raw_ld.get("sect_id", ""))
	_last_death_region_id = str(raw_ld.get("region_id", ""))
	_last_death_surname = str(raw_ld.get("surname", ""))
	_last_death_karma_earned = maxi(0, int(raw_ld.get("karma_earned", 0)))
	_last_death_natal_beast_id = str(raw_ld.get("natal_beast_id", ""))
	_last_death_estate_held = bool(raw_ld.get("estate_held", false))
	_last_death_default_heir = str(raw_ld.get("default_heir", ""))
	if ticker != null:
		ticker.past_ties = past_ties
		if _last_death_player_id != "":
			ticker.protected_person_ids[_last_death_player_id] = true

	# Active-life-only post-character grandfathering (ADR-0011 Section 3 Rule 8).
	if not life_over and player.alive:
		if player.known_diagrams.is_empty():   # an older save: the character learns the starter diagram (2026-11-24)
			_teach_starter_diagram()
		var home_l: Dictionary = db.get_record("places", player.home_id)   # Cave Abode: an older save's home gets its record
		if not home_l.get("qi", {}).is_empty():
			if str(home_l.get("owner_id", "")) == player.id and not home_l.qi.has("abode"):
				home_l.qi["abode"] = {"owner": player.id, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []}
				home_l.qi.abode["grade"] = CaveAbode.grade_to_hold(gd, home_l.qi, player)   # grandfathered (user, 2026-11-21)
			start_residence()
			CaveAbode.reconcile(gd, home_l.qi, player)
		var way_rec: Dictionary = DaoWay.reconcile_character(player, gd)
		if int(way_rec.get("refunded_points", 0)) > 0:
			load_warnings.append("The Way reconciled removed data: refunded %d point(s)." % int(way_rec.refunded_points))
		sync_player()

	# Restore EventEngine non-nesting busy guard so hooks cannot overwrite pending events on resume.
	if event_engine != null:
		event_engine.busy = not pending_event.is_empty() or not pending_mercy.is_empty()

	# Rule 11 (AC-CK-21, ADR-0011 Section 5): loading a One Life pre-death save after a prior death of this
	# playthrough_id (or with an empty playthrough_id) latches death_reloaded = true so one_life prestige is denied.
	if not life_over and playthrough_mode == KarmicRules.MODE_ONE_LIFE:
		if playthrough_id == "" or Achievements.should_mark_death_reloaded(playthrough_mode, playthrough_id, codex_store):
			death_reloaded = true

	knowledge = loaded_knowledge
	ratings.normalise_loaded()
	if not pending_ratings_dict.is_empty() and not life_over and ratings_on():
		_rating_prev = SeasonBatch.from_results(ratings, pending_ratings_dict)   # rule 13: applies at the end of this season
	if not life_over and ratings_on():
		if not current_ratings_dict.is_empty():
			_rating_batch = SeasonBatch.from_results(ratings, current_ratings_dict)
		else:
			_start_ratings()   # legacy save without rating_current: plan from saved state
	var out: Array = ["Loaded %s — %s, %s." % [player.name, gd.realm_label(player.realm_index, player.stage), clock_label()]]
	if migrated:
		out.append("The Đạo Đồ was redrawn: your open Dao marks came back as %d unspent points. %s" % [player.tree_points, _start_line()])
	_reset_utility_talisman_toggles()
	_bump_state_revision()
	var newly_earned: Array = _check_achievements()
	return {"ok": true, "lines": out, "warnings": load_warnings, "newly_earned_achievements": newly_earned}


## Additive idempotent SAVE_VERSION = 3 migration for legacy `nurtured_id` / `nurture_years` keys and
## orphaned `natal_item_id` sanitization (Artifact Refining Rule 9, AC-AR-13b, ADR-0011).
## Returns a warning string if an orphaned Natal Treasure reference was sanitized (zero heart_demon penalty).
func _migrate_and_sanitize_natal_record(rec: Dictionary, spy: int) -> String:
	if bool(rec.get("is_beast", false)):
		return ""
	var has_legacy: bool = rec.has("nurtured_id") or rec.has("nurture_years")
	if not has_legacy:
		var nid_v: Variant = rec.get("natal_item_id", null)
		if nid_v is String and (nid_v as String) == "":
			var ns_v: Variant = rec.get("natal_seasons", null)
			var np_v: Variant = rec.get("natal_paused", null)
			var nb_v: Variant = rec.get("natal_base_seasons", null)
			var na_v: Variant = rec.get("natal_anchor_season", null)
			if typeof(ns_v) in [TYPE_INT, TYPE_FLOAT] and int(ns_v) >= 0 and typeof(np_v) == TYPE_BOOL and typeof(nb_v) in [TYPE_INT, TYPE_FLOAT] and int(nb_v) == 0 and typeof(na_v) in [TYPE_INT, TYPE_FLOAT] and int(na_v) == -1:
				rec["natal_seasons"] = int(ns_v)
				rec["natal_base_seasons"] = 0
				rec["natal_anchor_season"] = -1
				return ""
		elif nid_v == null and not rec.has("natal_seasons") and not rec.has("natal_paused"):
			var nb_v2: Variant = rec.get("natal_base_seasons", null)
			var na_v2: Variant = rec.get("natal_anchor_season", null)
			if typeof(nb_v2) in [TYPE_INT, TYPE_FLOAT] and int(nb_v2) == 0 and typeof(na_v2) in [TYPE_INT, TYPE_FLOAT] and int(na_v2) == -1:
				rec["natal_base_seasons"] = 0
				rec["natal_anchor_season"] = -1
				return ""
	var has_canon: bool = rec.has("natal_item_id") or rec.has("natal_seasons") or rec.has("natal_paused")
	if has_canon:
		rec["natal_item_id"] = str(rec.get("natal_item_id", ""))
		rec["natal_seasons"] = maxi(0, int(rec.get("natal_seasons", 0)))
		rec["natal_paused"] = bool(rec.get("natal_paused", false))
	elif has_legacy:
		var leg_id: String = str(rec.get("nurtured_id", ""))
		if leg_id != "":
			rec["natal_item_id"] = leg_id
			rec["natal_seasons"] = maxi(0, int(rec.get("nurture_years", 0)) * maxi(1, spy))
			rec["natal_paused"] = false
		else:
			rec["natal_item_id"] = ""
			rec["natal_seasons"] = 0
			rec["natal_paused"] = false
	rec["natal_base_seasons"] = maxi(0, int(rec.get("natal_base_seasons", 0)))
	rec["natal_anchor_season"] = int(rec.get("natal_anchor_season", -1))
	if has_legacy:
		rec.erase("nurtured_id")
		rec.erase("nurture_years")

	var nid: String = str(rec.get("natal_item_id", ""))
	if nid == "":
		rec["natal_base_seasons"] = 0
		rec["natal_anchor_season"] = -1
		return ""
	var pid: String = str(rec.get("id", ""))
	var item: Dictionary = db.get_record("items", nid)
	var eq: Array = Array(rec.get("equipped", []))
	var valid: bool = (
		not item.is_empty()
		and not item.has("destroyed_year")
		and str(item.get("owner_id", "")) == pid
		and str(item.get("kind", "")) == "artifact"
		and eq.has(nid)
	)
	if not valid:
		rec["natal_item_id"] = ""
		rec["natal_seasons"] = 0
		rec["natal_paused"] = false
		rec["natal_base_seasons"] = 0
		rec["natal_anchor_season"] = -1
		var warn: String = "Sanitized orphaned natal_item_id '%s' on person '%s' during save load (reset to unbound with +0 heart_demon)." % [nid, pid]
		push_warning(warn)
		return warn
	return ""


## Additive idempotent SAVE_VERSION = 3 migration for legacy talisman stacks, missing talisman
## character fields, and load-time orphan sanitizer (Talismans #18 Rule 5d, AC-TL-18, ADR-0011).
func _migrate_and_sanitize_talismans(data: Dictionary, pid: String, load_warnings: Array) -> void:
	if db == null or gd == null:
		return
	var has_any_talisman: bool = false
	var owners_with_reserved: Dictionary = {}
	for it in db.all("items"):
		if not has_any_talisman and str(it.get("kind", "")) == "talisman":
			has_any_talisman = true
		if bool(it.get("reserved", false)):
			var oid: String = str(it.get("owner_id", ""))
			if oid != "":
				owners_with_reserved[oid] = true
	if has_any_talisman:
		Talismans.migrate_legacy_talisman_items(gd, db, items)
	var top_stray_ink: int = maxi(0, int(data.get("reserved_ink", 0)))
	for rec in db.all("people"):
		if bool(rec.get("is_beast", false)):
			continue
		var rec_id: String = str(rec.get("id", ""))
		var is_player_rec: bool = rec_id == pid
		if is_player_rec:
			if not rec.has("known_talisman_patterns") or not (rec["known_talisman_patterns"] is Array):
				rec["known_talisman_patterns"] = []
			rec["sealing_job"] = Character.normalize_sealing_job(rec.get("sealing_job", null))
			rec["sealing_exhaustion_seasons"] = maxi(0, int(rec.get("sealing_exhaustion_seasons", 0)))
		else:
			if rec.has("sealing_job"):
				var sj_v: Variant = rec["sealing_job"]
				if sj_v != null:
					rec["sealing_job"] = Character.normalize_sealing_job(sj_v)
			if rec.has("sealing_exhaustion_seasons"):
				rec["sealing_exhaustion_seasons"] = maxi(0, int(rec.get("sealing_exhaustion_seasons", 0)))
		var extra_ink: int = top_stray_ink if is_player_rec else 0
		if extra_ink > 0 or rec.has("reserved_ink") or rec.get("sealing_job", null) != null or owners_with_reserved.has(rec_id):
			var san: Dictionary = Talismans.sanitize_orphaned_sealing(db, rec, extra_ink)
			var w: String = str(san.get("warning", ""))
			if w != "":
				push_warning(w)
				load_warnings.append(w)
		elif rec_id != "" and not rec.has("sealing_job"):
			rec["sealing_job"] = null


## Rule 19: a people record from the generated map (no `tree_baseline`) is migrated once: every open node but the old
## root comes back as an unspent point, its hidden-cluster state is dropped, and it takes the start of its strongest
## element (the player may move it with [method tree_choose_start] before opening a Dao mark). A record on the
## current baseline is left alone. Returns true if it migrated.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func migrate_tree_record(rec: Dictionary) -> bool:
	if str(rec.get("tree_baseline", "")) == DaoDoTree.BASELINE:
		return false
	if rec.get("is_beast", false):
		rec["tree_baseline"] = DaoDoTree.BASELINE
		return false
	var unique_nodes: Dictionary = {}
	for n in Array(rec.get("tree_nodes", [])):
		unique_nodes[int(n)] = true
	var opened: int = maxi(0, unique_nodes.size() - 1)
	rec["tree_points"] = int(rec.get("tree_points", 0)) + opened
	for k in ["unsealed", "discovered", "fills", "tree_visibility", "open_unseals"]:
		rec.erase(k)
	# capabilities came from opened Dao marks of the old map: they go with them (the new map's notables grant them again)
	rec["capabilities"] = []
	var lc := LinhCan.from_dict(rec.get("linh_can", {}))
	var sid: int = tree.npc_start(lc, gd)
	rec["tree_nodes"] = [sid] if sid >= 0 else []
	rec["tree_baseline"] = DaoDoTree.BASELINE
	if bool(rec.get("is_player", false)):
		_player_migrated = true
		_player_migration_refund_pts = opened
	elif opened > 0 or int(rec.get("tree_points", 0)) > 0:
		rec["_tree_realloc"] = true
	return true


## A layout edit on the v5 map (design/dao-do/layout/v5-layout-2026-11-20.json) may remove Dao marks; ids are never
## reused (rule 19). A saved record that has one open drops it and gets its point back, unspent; the marks around a
## removed one were re-linked, so the rest of the build stays connected. Returns how many it dropped.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func prune_removed_tree_nodes(rec: Dictionary) -> int:
	if bool(rec.get("is_beast", false)):
		return 0
	var raw_nodes: Variant = rec.get("tree_nodes", null)
	if not (raw_nodes is Array) or (raw_nodes as Array).is_empty():
		return 0
	var tree_nodes_map: Dictionary = tree.nodes
	var any_missing: bool = false
	for n in raw_nodes as Array:
		if not tree_nodes_map.has(int(n)):
			any_missing = true
			break
	if not any_missing:
		return 0
	var kept: Array = []
	var seen_kept: Dictionary = {}
	var seen_dropped: Dictionary = {}
	var dropped := 0
	for n in raw_nodes as Array:
		var nid: int = int(n)
		if tree_nodes_map.has(nid):
			if not seen_kept.has(nid):
				seen_kept[nid] = true
				kept.append(nid)
		else:
			if not seen_dropped.has(nid):
				seen_dropped[nid] = true
				dropped += 1
	if dropped > 0:
		var has_start: bool = false
		for nid in kept:
			if str(tree.node(int(nid)).get("kind", "")) == "start" or tree.start_of.has(int(nid)):
				has_start = true
				break
		var refund: int = dropped
		if not has_start and rec.has("linh_can") and rec["linh_can"] is Dictionary:
			var lc := LinhCan.from_dict(rec["linh_can"])
			var sid: int = tree.npc_start(lc, gd)
			if sid >= 0:
				kept.push_front(sid)
				refund = maxi(0, dropped - 1)
		rec["tree_nodes"] = kept
		rec["tree_points"] = int(rec.get("tree_points", 0)) + refund
		var caps: Array = []
		for nid in kept:
			var cap_id: int = int(tree.node(int(nid)).get("cap", 0))
			if cap_id > 0 and not caps.has(cap_id):
				caps.append(cap_id)
		rec["capabilities"] = caps
	return dropped


## After a migration (rule 19), every migrated NPC spends its refunded points on the new map by rule 5, from a stream
## keyed on the game seed and its id (ADR-0002), so a reload gives the same trees. The player chooses for itself.
func _reallocate_migrated() -> void:
	for rec in db.all("people"):
		if not rec.get("_tree_realloc", false):
			continue
		rec.erase("_tree_realloc")
		var c := Character.from_dict(rec)
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("tree_migrate:%d:%s" % [seed_value, str(rec.get("id", ""))])
		var focus: Array = gd.archetype(c.archetype).get("tree_focus", []).duplicate()
		if focus.is_empty():
			focus = [c.linh_can.strongest_element()]
		builds.allocate(c, r, focus)
		var c_dict: Dictionary = c.to_dict()
		for k in ["tree_nodes", "tree_points", "capabilities", "linh_can"]:
			rec[k] = c_dict[k]
		rec["power"] = builds.power_of(c)
		db.put("people", rec)


# --- Helpers ------------------------------------------------------------------------

## Callback invoked by [EventResolver] when a post-duel kill choice executes; routes through [WorldTicker]
## without holding a cyclic lambda reference.
func _kill_npc_from_event(npc_id: String, cause: String) -> void:
	var rec: Dictionary = db.get_record("people", npc_id)
	if rec.is_empty() or not bool(rec.get("alive", false)):
		return
	ticker.npc_death(rec, year, season, cause, "duel", player.id, "tick_duel_kill", {"a": player.id, "b": npc_id, "place": player.location_id})
	if quests != null and player != null:
		quests.on_person_death(npc_id, player.id, year, season, {"player": player, "season_idx": season_index()})


func _herb_id(what: String) -> String:
	if not gd.herb(what).is_empty():
		return what
	var needle: String = WorldDB.fold(what)
	for h in gd.herbs():
		if WorldDB.fold(h.name).contains(needle) or WorldDB.fold(h.id).contains(needle):
			return h.id
	return what


## One World Database record per root change, with old and new values (linh-can.md AC-LC-45).
func _log_root_changes(type: String, changes: Array) -> void:
	for ch in changes:
		var text: String = str(gd.world_gen().history.texts.get(type, type)).replace("{a}", player.name)
		db.log_event(year, season, type, text, [player.id], [], [], ch)


func _log(type: String, refs: Dictionary) -> String:
	var text: String = str(gd.world_gen().history.texts.get(type, type))
	var people: Array = []
	var places: Array = []
	var its: Array = []
	for key in refs.keys():
		var v: String = str(refs[key])
		var rec: Dictionary = db.lookup(v)
		text = text.replace("{%s}" % key, str(rec.get("name", v)) if not rec.is_empty() else v)
		match db.table_of(v):
			"people", "sects":
				people.append(v)
			"places":
				places.append(v)
			"items":
				its.append(v)
	return db.log_event(year, season, type, text, people, places, its, {"refs": refs})


# --- Tribulation & Codex Helpers --------------------------------------------------

func _codex_note(book: String, entry_id: String, level: String) -> void:
	if codex == null or player == null or entry_id == "":
		return
	if codex.record(book, entry_id, level, player, cheated, year):
		k_new_this_life += 1


func _codex_note_player_variants() -> void:
	if player == null:
		return
	for vid in player.linh_can.variants.keys():
		_codex_note(Codex.BOOK_VARIANTS, str(vid), CodexStore.LEVEL_KNOWN)


func _codex_note_item(item: Dictionary) -> void:
	if item.is_empty():
		return
	var named_id: String = str(item.get("named", ""))
	if named_id != "":
		_codex_note(Codex.BOOK_ITEMS, named_id, CodexStore.LEVEL_KNOWN)
	elif str(item.get("kind", "")) == "treasure":
		_codex_note(Codex.BOOK_ITEMS, str(item.get("template", "")), CodexStore.LEVEL_KNOWN)
	elif str(item.get("kind", "")) == "cong_phap":
		_codex_note(Codex.BOOK_TECHNIQUES, str(item.get("tech_id", "")), CodexStore.LEVEL_SEEN)


func _codex_note_knowledge_secrets() -> void:
	if knowledge == null:
		return
	for clue in knowledge.clues:
		var slot_s: String = str(clue.get("slot", ""))
		if slot_s != "":
			_codex_note(Codex.BOOK_SECRETS, slot_s, CodexStore.LEVEL_SEEN)
	for slot_f in knowledge.found.keys():
		var sf: String = str(slot_f)
		if sf != "":
			_codex_note(Codex.BOOK_SECRETS, sf, CodexStore.LEVEL_KNOWN)


func _is_past_life_event(ev: Dictionary) -> bool:
	var src: String = str(ev.get("source", ""))
	if not src.begins_with("template:"):
		return false
	var tid: String = src.trim_prefix("template:")
	for t in gd.event_templates().get("templates", []):
		if t is Dictionary and str((t as Dictionary).get("id", "")) == tid:
			return bool((t as Dictionary).get("requires_past_ties", false))
	return false


func _tribulation_place_tags() -> Array:
	var tags: Array = []
	if db == null or player == null:
		return tags
	var place: Dictionary = db.get_record("places", player.location_id)
	if place.is_empty():
		return tags
	for raw_t in Array(place.get("tags", [])):
		var ts: String = str(raw_t)
		if ts != "" and not tags.has(ts):
			tags.append(ts)
	var ptype: String = str(place.get("type", ""))
	var pkind: String = str(place.get("kind", ""))
	if (ptype == "linh_mach" or pkind == "spirit_vein" or bool(place.get("vein", false))) and not tags.has("vein"):
		tags.append("vein")
	if ptype != "" and not tags.has(ptype):
		tags.append(ptype)
	return tags


func _tribulation_talisman_stock() -> Dictionary:
	var stock: Dictionary = {}
	if db == null or player == null:
		return stock
	for it in db.items_of(player.id):
		if str(it.get("kind", "")) == "talisman" and not bool(it.get("is_phu_bao", false)) and not bool(it.get("reserved", false)):
			var tpl: String = str(it.get("template", ""))
			if tpl != "":
				stock[tpl] = int(stock.get(tpl, 0)) + maxi(1, int(it.get("qty", 1)))
	return stock


func _tribulation_run_remaining() -> Dictionary:
	var out: Dictionary = {}
	if db == null or player == null:
		return out
	for raw_st in player.slotted_talismans:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var tpl: String = str(st.get("template", ""))
		var tier: int = int(st.get("tier", 0))
		if tpl == "":
			continue
		var aid: String = "tal:%s:t%d" % [tpl, tier]
		out[aid] = Talismans.owned_talisman_qty(db, player.id, tpl, tier)
	return out


func _tribulation_pb_charges() -> int:
	if db == null or player == null or player.slotted_phu_bao.is_empty():
		return 0
	var pb_id: String = str(player.slotted_phu_bao.get("item_id", ""))
	if pb_id == "":
		return 0
	var pb_it: Dictionary = db.get_record("items", pb_id)
	if pb_it.is_empty() or str(pb_it.get("owner_id", "")) != player.id or not bool(pb_it.get("is_phu_bao", false)):
		return 0
	return maxi(0, int(pb_it.get("charges", 0)))


func _spend_tribulation_stock(spent: Dictionary) -> void:
	if db == null or player == null or spent.is_empty():
		return
	for raw_k in spent.keys():
		var tpl: String = str(raw_k)
		var rem: int = maxi(0, int(spent[raw_k]))
		if rem <= 0:
			continue
		for it in db.items_of(player.id):
			if rem <= 0:
				break
			if str(it.get("kind", "")) == "talisman" and str(it.get("template", "")) == tpl:
				var q: int = maxi(1, int(it.get("qty", 1)))
				var take: int = mini(q, rem)
				rem -= take
				if q - take <= 0:
					db.remove("items", str(it.id))
				else:
					it["qty"] = q - take


func _create_tribulation_reward_item(choice: Dictionary) -> Dictionary:
	var kind: String = str(choice.get("kind", ""))
	var tpl: String = str(choice.get("template", ""))
	var qty: int = maxi(1, int(choice.get("qty", 1)))
	match kind:
		"material":
			return items.material(tpl, qty)
		"treasure":
			var tr: Dictionary = items.treasure(tpl)
			if qty > 1:
				tr["qty"] = qty
			return tr
		"talisman":
			return items.talisman(tpl, qty)
		"pill":
			return items.pill(tpl, int(choice.get("quality", 1)), qty)
		"herb":
			return items.herb(tpl, float(choice.get("age", 10.0)))
		"artifact":
			if not gd.named_item(tpl).is_empty():
				var na: Dictionary = items.named_artifact(tpl, player.realm_index, db, year)
				if not na.is_empty():
					return na
			return items.artifact(rng, player.realm_index, int(choice.get("grade", 3)), "", tpl)
		"cong_phap":
			for cp in gd.file("items_cong_phap").get("templates", []):
				if str(cp.get("id", "")) == tpl:
					return items.manual_from_template(cp)
			return items.cong_phap(rng, 2)
	return {}


func _snapshot_pre_death_ties() -> void:
	past_ties = []
	_last_death_disciples = []
	if db == null or player == null:
		return
	var seen_pt := {}
	var seen_disc := {}
	for rec in db.ties_of(player.id):
		var other: String = str(rec.b) if str(rec.a) == player.id else str(rec.a)
		var orec: Dictionary = db.get_record("people", other)
		if orec.is_empty() or not bool(orec.get("alive", false)) or bool(orec.get("is_beast", false)):
			continue
		var kinds: Array = []
		var pin: Dictionary = rec.get("pin", {})
		for pk in pin.keys():
			if str(pk) == "su_do":
				if str(pin.su_do) == player.id:
					kinds.append("disciple")
					if not seen_disc.has(other):
						seen_disc[other] = true
						_last_death_disciples.append(other)
				else:
					kinds.append("master")
			else:
				kinds.append(str(pk))
		if not Dictionary(rec.get("feud", {})).is_empty():
			kinds.append("feud")
		var soft: Dictionary = rec.get("soft", {})
		if not soft.is_empty() and str(soft.get("kind", "")) != "":
			kinds.append(str(soft.kind))
		if not Dictionary(rec.get("debt", {})).is_empty():
			kinds.append("debt")
		if not seen_pt.has(other):
			seen_pt[other] = true
			past_ties.append({"id": other, "name": str(orec.get("name", other)), "kinds": kinds})
	for p in db.living():
		if str(p.get("master_id", "")) == player.id and not bool(p.get("is_beast", false)):
			var did: String = str(p.id)
			if not seen_disc.has(did):
				seen_disc[did] = true
				_last_death_disciples.append(did)
			if not seen_pt.has(did):
				seen_pt[did] = true
				past_ties.append({"id": did, "name": str(p.get("name", did)), "kinds": ["disciple"]})
	for cid in db.children_of(player.id):
		var cs: String = str(cid)
		var crec: Dictionary = db.get_record("people", cs)
		if not crec.is_empty() and bool(crec.get("alive", false)) and not seen_pt.has(cs):
			seen_pt[cs] = true
			past_ties.append({"id": cs, "name": str(crec.get("name", cs)), "kinds": ["child"]})


func _resolve_player_estate_heir(p_rec: Dictionary, killer_id: String) -> String:
	if killer_id != "":
		return killer_id
	var h: String = Inheritance.heir_of(db, gd, p_rec)
	if h != "":
		return h
	var living_kids: Array = []
	for cid in db.children_of(player.id):
		var crec: Dictionary = db.get_record("people", str(cid))
		if not crec.is_empty() and bool(crec.get("alive", false)):
			living_kids.append(crec)
	if not living_kids.is_empty():
		living_kids.sort_custom(func(a, b): return int(a.get("realm_index", 0)) > int(b.get("realm_index", 0)))
		return str(living_kids[0].id)
	return ""


func _settle_player_purse(estate_heir: String) -> void:
	var amt: int = maxi(0, player.linh_thach)
	if amt <= 0:
		return
	var has_econ: bool = db.count(WorldEconomy.TABLE) > 0
	if estate_heir != "" and db.has_record("people", estate_heir) and bool(db.get_record("people", estate_heir).get("alive", false)):
		if has_econ:
			MoneyLedger.player_pay(db, player, "npc:%s" % estate_heir, amt, "inheritance")
		else:
			db.sync_purse(estate_heir)
			var hr: Dictionary = db.get_record("people", estate_heir)
			hr["linh_thach"] = int(hr.get("linh_thach", 0)) + amt
			db.put("people", hr)
			player.linh_thach = 0
		return
	if player.sect_id != "" and db.has_record("sects", player.sect_id):
		if has_econ:
			MoneyLedger.player_pay(db, player, "sect:%s" % player.sect_id, amt, "inheritance")
		else:
			var sr: Dictionary = db.get_record("sects", player.sect_id)
			sr["treasury"] = int(sr.get("treasury", 0)) + amt
			player.linh_thach = 0
		return
	if has_econ:
		var lost_frac: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("lost_frac", 0.5))
		var burned: int = int(roundf(float(amt) * lost_frac))
		if burned > 0:
			MoneyLedger.player_pay(db, player, "", burned, "heirless")
		var left_amt: int = maxi(0, player.linh_thach)
		var ms: String = MoneyLedger.market_sect_of(db, player.location_id)
		if left_amt > 0 and ms != "":
			MoneyLedger.player_pay(db, player, "stash:%s" % ms, left_amt, "heirless")
		elif left_amt > 0:
			MoneyLedger.player_pay(db, player, "", left_amt, "heirless")
	else:
		player.linh_thach = 0


func _snapshot_and_clear_natal_beast(owner_id: String) -> String:
	var natal_id: String = ""
	if db == null or owner_id == "":
		return ""
	for bid in _collect_surviving_owned_beast_ids(owner_id):
		var rec: Dictionary = db.get_record("people", str(bid))
		if bool(rec.get("is_natal", false)):
			if natal_id == "":
				natal_id = str(bid)
			db.sync_purse(str(bid))
			rec["is_natal"] = false
			db.put("people", rec)
	return natal_id


func _collect_surviving_owned_beast_ids(owner_id: String) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if db == null or owner_id == "":
		return out
	var cand_ids: Array = []
	if player != null and player.id == owner_id:
		for raw_id in player.beasts:
			cand_ids.append(str(raw_id))
	var orec: Dictionary = db.get_record("people", owner_id)
	for raw_id in Array(orec.get("beasts", [])):
		cand_ids.append(str(raw_id))
	for p in db.living():
		if bool(p.get("is_beast", false)) and str(p.get("owner_id", "")) == owner_id:
			cand_ids.append(str(p.get("id", "")))
	for bid in cand_ids:
		if bid == "" or seen.has(bid):
			continue
		seen[bid] = true
		var rec: Dictionary = db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)):
			continue
		if str(rec.get("owner_id", "")) != owner_id:
			continue
		out.append(bid)
	return out


func _release_dead_player_companions(dead_id: String) -> void:
	if db == null or dead_id == "":
		return
	var all_ids: Array = []
	var seen: Dictionary = {}
	if player != null and player.id == dead_id:
		for raw_id in player.beasts:
			var bid: String = str(raw_id)
			if bid != "" and not seen.has(bid):
				seen[bid] = true
				all_ids.append(bid)
	var dead_rec: Dictionary = db.get_record("people", dead_id)
	for raw_id in Array(dead_rec.get("beasts", [])):
		var bid: String = str(raw_id)
		if bid != "" and not seen.has(bid):
			seen[bid] = true
			all_ids.append(bid)
	for p in db.living():
		if bool(p.get("is_beast", false)) and str(p.get("owner_id", "")) == dead_id:
			var bid: String = str(p.get("id", ""))
			if bid != "" and not seen.has(bid):
				seen[bid] = true
				all_ids.append(bid)
	for bid in all_ids:
		var rec: Dictionary = db.get_record("people", str(bid))
		if rec.is_empty() or not bool(rec.get("is_beast", false)):
			continue
		if bool(rec.get("alive", false)):
			if str(rec.get("owner_id", "")) == dead_id:
				db.sync_purse(str(bid))
				rec["owner_id"] = ""
				rec["is_natal"] = false
				rec["bond_years"] = 0.0
				db.put("people", rec)
		else:
			# Never resurrect an already-dead beast; only clear stale ownership/natal flags if present.
			if str(rec.get("owner_id", "")) == dead_id or bool(rec.get("is_natal", false)):
				db.sync_purse(str(bid))
				rec["owner_id"] = ""
				rec["is_natal"] = false
				db.put("people", rec)
	if player != null and player.id == dead_id:
		player.beasts = []
		player.insect_colonies = []
	if not dead_rec.is_empty():
		db.sync_purse(dead_id)
		dead_rec["beasts"] = []
		dead_rec["insect_colonies"] = []
		db.put("people", dead_rec)


func _settle_held_estate_standard(dead_id: String) -> void:
	if not _last_death_estate_held or db == null or dead_id == "":
		return
	var dead_rec: Dictionary = db.get_record("people", dead_id)
	var estate_heir: String = _last_death_default_heir
	if estate_heir != "":
		var hr: Dictionary = db.get_record("people", estate_heir)
		if hr.is_empty() or not bool(hr.get("alive", false)):
			estate_heir = ""
	if estate_heir == "" and not dead_rec.is_empty():
		estate_heir = _resolve_player_estate_heir(dead_rec, _last_death_killer)
	if player != null and player.id == dead_id:
		_settle_player_purse(estate_heir)
		var place_id: String = str(dead_rec.get("location_id", player.location_id))
		db.items_on_death(dead_id, place_id, _last_death_killer, estate_heir)
		player.equipped = []
		player.equip_slots = {}
	_last_death_estate_held = false


func _settle_continue_heir_estate(dead_id: String, heir_id: String) -> void:
	if db == null or dead_id == "" or heir_id == "":
		return
	var dead_rec: Dictionary = db.get_record("people", dead_id)
	var heir_rec: Dictionary = db.get_record("people", heir_id)
	if heir_rec.is_empty() or not bool(heir_rec.get("alive", false)):
		_settle_held_estate_standard(dead_id)
		return
	var meta_cfg: Dictionary = KarmicRules.config(gd)
	var tax_rate: float = clampf(float(meta_cfg.get("estate_tax_rate", 0.50)), 0.0, 1.0)
	var cap_arr: Array = Array(meta_cfg.get("heir_purse_cap_by_realm", [200, 1200, 10000, 80000, 300000]))
	var heirloom_max: int = maxi(0, int(meta_cfg.get("heir_heirloom_max", 3)))
	var misc_cap: int = maxi(0, int(meta_cfg.get("heir_misc_item_cap", 5)))
	var r_heir: int = int(heir_rec.get("realm_index", 0))
	var cap_idx: int = clampi(r_heir, 0, maxi(0, cap_arr.size() - 1))
	var heir_cap: int = int(cap_arr[cap_idx]) if not cap_arr.is_empty() else 0

	# Formula D spirit stone purse transfer (Formula H conserving).
	var purse_dead: int = maxi(0, player.linh_thach) if (player != null and player.id == dead_id) else maxi(0, int(dead_rec.get("linh_thach", 0)))
	if purse_dead > 0:
		var heir_purse: int = clampi(mini(int(floor(float(purse_dead) * (1.0 - tax_rate))), heir_cap), 0, purse_dead)
		var has_econ: bool = db.count(WorldEconomy.TABLE) > 0
		if heir_purse > 0:
			if has_econ:
				MoneyLedger.player_pay(db, player, "npc:%s" % heir_id, heir_purse, "inheritance")
			else:
				db.sync_purse(heir_id)
				heir_rec = db.get_record("people", heir_id)
				heir_rec["linh_thach"] = int(heir_rec.get("linh_thach", 0)) + heir_purse
				db.put("people", heir_rec)
				if player != null and player.id == dead_id:
					player.linh_thach = maxi(0, player.linh_thach - heir_purse)
		# Route purse_remainder = purse_dead - heir_purse via Living World Tick Formula F (sect treasury / W_dead).
		if player != null and player.id == dead_id and player.linh_thach > 0:
			_settle_player_purse("")

	# Formula D unbound item transfer: up to heir_heirloom_max signature/equipped + heir_misc_item_cap non-breakthrough misc.
	var dead_equipped: Array = player.equipped.duplicate() if (player != null and player.id == dead_id) else Array(dead_rec.get("equipped", [])).duplicate()
	var bt_herbs: Array = Market.breakthrough_main_herbs(gd)
	var heirloom_cands: Array = []
	var misc_cands: Array = []
	for raw_it in db.items_of(dead_id):
		var it: Dictionary = raw_it
		if bool(it.get("bound", false)):
			continue
		var kind: String = str(it.get("kind", ""))
		if _is_breakthrough_pill(it) or _is_breakthrough_talisman(it):
			continue
		if kind == "herb" and bt_herbs.has(str(it.get("template", ""))):
			continue
		if (kind == "cong_phap" or kind == "manual") and int(it.get("tier", 0)) > r_heir + 1:
			continue
		var iid: String = str(it.get("id", ""))
		var is_eq: bool = dead_equipped.has(iid)
		var is_named: bool = kind == "artifact" and (str(it.get("named", it.get("named_id", ""))) != "" or bool(it.get("unique", false)))
		var is_pb: bool = kind == "phu_bao" or bool(it.get("is_phu_bao", false)) or Array(it.get("tags", [])).has("phu_bao")
		var entry := {
			"id": iid,
			"is_named": is_named,
			"is_pb": is_pb,
			"is_eq": is_eq,
			"tier": int(it.get("tier", 0)),
			"rarity": ItemRarity.of(gd, it),
			"value": items.value_of(it) if items != null else int(it.get("value", 0)),
		}
		if is_eq or is_named or is_pb:
			heirloom_cands.append(entry)
		else:
			misc_cands.append(entry)

	heirloom_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_named) != bool(b.is_named):
			return bool(a.is_named)
		if bool(a.is_pb) != bool(b.is_pb):
			return bool(a.is_pb)
		if bool(a.is_eq) != bool(b.is_eq):
			return bool(a.is_eq)
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) > int(b.rarity)
		return str(a.id) < str(b.id))
	for i in mini(heirloom_max, heirloom_cands.size()):
		db.give_item(str(heirloom_cands[i].id), heir_id)

	misc_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) > int(b.rarity)
		if int(a.value) != int(b.value):
			return int(a.value) > int(b.value)
		return str(a.id) < str(b.id))
	for i in mini(misc_cap, misc_cands.size()):
		db.give_item(str(misc_cands[i].id), heir_id)

	# All remaining items on dead_id (bound, excluded breakthrough pills/herbs, over-cap) become Lost at death place.
	var place_id: String = str(dead_rec.get("location_id", player.location_id if player != null else ""))
	db.items_on_death(dead_id, place_id, "", "")
	if player != null and player.id == dead_id:
		player.equipped = []
		player.equip_slots = {}


func _is_breakthrough_pill(it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "pill":
		return false
	if str(Dictionary(it.get("effect", {})).get("type", "")) == "breakthrough":
		return true
	var tpl: String = str(it.get("template", ""))
	if tpl != "" and gd != null:
		var rdef: Dictionary = gd.recipe(tpl)
		if str(Dictionary(rdef.get("effect", {})).get("type", "")) == "breakthrough":
			return true
	return false


func _is_breakthrough_talisman(it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "talisman":
		return false
	var tpl: String = str(it.get("template", ""))
	if tpl == "" or gd == null:
		return false
	return str(Talismans.def_of(gd, tpl).get("use", "")) == "breakthrough"


func _inherit_held_companions_to_heir(
	held_beast_ids: Array,
	dead_colonies: Array,
	held_natal_beast_id: String
) -> void:
	if db == null or player == null or beasts == null:
		return
	var max_realm: int = maxi(0, gd.realms().size() - 1)
	var max_inherit_realm: int = mini(max_realm, player.realm_index + 1)
	var heir_sheet: StatSheet = sheet()

	# Clean any dead/stale IDs from the heir's pre-existing beast list before counting free slots.
	var clean_existing: Array = []
	for raw_id in player.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.get_record("people", bid)
		if not rec.is_empty() and bool(rec.get("alive", false)) and str(rec.get("owner_id", "")) == player.id:
			if not clean_existing.has(bid):
				clean_existing.append(bid)
	player.beasts = clean_existing

	var beast_cap: int = beasts.beast_slots_total(player, heir_sheet, tree)
	var free_beast_slots: int = maxi(0, beast_cap - player.beasts.size())
	var heir_loy: int = int(gd.file("creatures_linh_thu").get("loyalty", {}).get("heir_start", 60))

	var eligible_beasts: Array = []
	var release_beasts: Array = []
	for raw_bid in held_beast_ids:
		var bid: String = str(raw_bid)
		var rec: Dictionary = db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or not bool(rec.get("is_beast", false)):
			continue
		if int(rec.get("realm_index", 0)) <= max_inherit_realm:
			eligible_beasts.append(rec)
		else:
			release_beasts.append(rec)

	# Deterministic sort: (was_natal desc, realm_index desc, stage desc, bond_years desc, id asc).
	eligible_beasts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var na: bool = (held_natal_beast_id != "" and str(a.get("id", "")) == held_natal_beast_id)
		var nb: bool = (held_natal_beast_id != "" and str(b.get("id", "")) == held_natal_beast_id)
		if na != nb:
			return na
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		var sa: int = int(a.get("stage", 0))
		var sb: int = int(b.get("stage", 0))
		if sa != sb:
			return sa > sb
		var ba: float = float(a.get("bond_years", 0.0))
		var bb: float = float(b.get("bond_years", 0.0))
		if not is_equal_approx(ba, bb):
			return ba > bb
		return str(a.get("id", "")) < str(b.get("id", "")))

	var take_n: int = mini(free_beast_slots, eligible_beasts.size())
	for i in eligible_beasts.size():
		var rec: Dictionary = eligible_beasts[i]
		var bid: String = str(rec.get("id", ""))
		if i < take_n:
			db.sync_purse(bid)
			rec["owner_id"] = player.id
			rec["is_natal"] = false
			rec["bond_years"] = 0.0
			rec["loyalty"] = heir_loy
			rec["active_in_combat"] = true
			rec["location_id"] = player.location_id
			db.put("people", rec)
			if not player.beasts.has(bid):
				player.beasts.append(bid)
		else:
			release_beasts.append(rec)

	for rec in release_beasts:
		var bid: String = str(rec.get("id", ""))
		db.sync_purse(bid)
		rec["owner_id"] = ""
		rec["is_natal"] = false
		rec["bond_years"] = 0.0
		db.put("people", rec)

	# Spirit Insect colonies transfer: eligible (tier <= max_inherit_realm) first in "maintain",
	# then higher-tier heirloom colonies locked in "dormant" (heirloom_locked = true, deploy_count = 0,
	# dormant_seasons = 0), skipping any duplicate species_id already owned by the heir.
	if colonies != null and not dead_colonies.is_empty():
		var col_cap: int = colonies.colony_slots_total(player)
		var owned_species: Dictionary = {}
		var owned_ids: Dictionary = {}
		for raw_existing in player.insect_colonies:
			if raw_existing is Dictionary:
				var ed: Dictionary = raw_existing as Dictionary
				owned_species[str(ed.get("species_id", ""))] = true
				owned_ids[str(ed.get("id", ""))] = true

		var eligible_cols: Array = []
		var heirloom_cols: Array = []
		for raw_col in dead_colonies:
			if not (raw_col is Dictionary):
				continue
			var cd: Dictionary = Character.normalize_insect_colony(raw_col as Dictionary)
			var sp_id: String = str(cd.get("species_id", ""))
			if sp_id == "" or owned_species.has(sp_id):
				continue
			if int(cd.get("tier", 0)) <= max_inherit_realm:
				eligible_cols.append(cd)
			else:
				heirloom_cols.append(cd)

		for cd in eligible_cols:
			if player.insect_colonies.size() >= col_cap:
				break
			var sp_id: String = str(cd.get("species_id", ""))
			if owned_species.has(sp_id):
				continue
			var cid: String = str(cd.get("id", ""))
			if cid == "" or owned_ids.has(cid):
				var suffix: int = 2
				var base_cid: String = cid if cid != "" else ("col_%s" % sp_id)
				while owned_ids.has("%s_h%d" % [base_cid, suffix]):
					suffix += 1
				cid = "%s_h%d" % [base_cid, suffix]
				cd["id"] = cid
			cd["mode"] = "maintain"
			cd["heirloom_locked"] = false
			cd["dormant_seasons"] = 0
			cd["prepaid_feed_lt"] = 0
			cd["deploy_count"] = clampi(int(cd.get("deploy_count", cd.get("count", 1))), 0, maxi(1, int(cd.get("count", 1))))
			player.insect_colonies.append(cd)
			owned_species[sp_id] = true
			owned_ids[cid] = true

		for cd in heirloom_cols:
			if player.insect_colonies.size() >= col_cap:
				break
			var sp_id: String = str(cd.get("species_id", ""))
			if owned_species.has(sp_id):
				continue
			var cid: String = str(cd.get("id", ""))
			if cid == "" or owned_ids.has(cid):
				var suffix: int = 2
				var base_cid: String = cid if cid != "" else ("col_%s" % sp_id)
				while owned_ids.has("%s_h%d" % [base_cid, suffix]):
					suffix += 1
				cid = "%s_h%d" % [base_cid, suffix]
				cd["id"] = cid
			cd["mode"] = "dormant"
			cd["heirloom_locked"] = true
			cd["deploy_count"] = 0
			cd["dormant_seasons"] = 0
			cd["prepaid_feed_lt"] = 0
			player.insect_colonies.append(cd)
			owned_species[sp_id] = true
			owned_ids[cid] = true

	# Combined heir roster guard across pre-existing + inherited companions (Rule 5 max-1 active +1 beast + Cap #17).
	BeastKeeper.enforce_combined_roster_guard(player, gd, db)


func _record_prior_player(pid: String) -> void:
	if pid == "" or db == null:
		return
	if ticker != null:
		ticker.protected_person_ids[pid] = true
	var w_meta: Dictionary = db.get_record("world", "w_meta")
	if not w_meta.is_empty():
		var ids_v: Variant = w_meta.get("prior_player_ids", null)
		var ids: Array = ids_v as Array if ids_v is Array else []
		if not ids.has(pid):
			ids.append(pid)
			w_meta["prior_player_ids"] = ids


func _advance_world_only(seasons_n: int, on_mid_gap: Callable = Callable()) -> Array:
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var news: Array = []
	var mid: int = int(seasons_n / 2)
	if ticker != null:
		ticker.past_ties = past_ties
	for i in maxi(0, seasons_n):
		season += 1
		if season >= spy:
			season = 0
			year += 1
		news.append_array(ticker.tick(rng, year, season))
		if i == mid and on_mid_gap.is_valid():
			on_mid_gap.call()
	return news


func _is_clan_lineage_alive() -> bool:
	if _last_death_region_id == "" or db == null:
		return false
	if not db.has_record("regions", _last_death_region_id):
		return false
	for p in db.living():
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pl: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		if str(pl.get("region_id", "")) == _last_death_region_id:
			if _last_death_surname == "" or Families.surname_of(gd, str(p.get("name", ""))) == _last_death_surname:
				return true
	return false


func _place_reborn_in_sect(sect_id: String) -> void:
	var srec: Dictionary = db.get_record("sects", sect_id)
	if srec.is_empty():
		_place_player()
		return
	var hq: Dictionary = db.get_record("places", str(srec.get("hq_place_id", "")))
	if hq.is_empty():
		_place_player()
		return
	player.origin = "tong_mon"
	player.sect_id = str(srec.id)
	player.sect_rank = str(gd.session().sect.join_rank)
	player.ever_joined_sect = true
	srec.members.append(player.id)
	sect_members.record(str(srec.id), player.id)
	player.home_id = str(hq.id)
	player.location_id = str(hq.id)
	start_residence()
	_grant_starting_kit(hq)
	_log("player_born", {"a": player.id, "place": str(hq.id)})
	_log("player_joined_sect", {"a": player.id, "s1": player.sect_id})


func _place_reborn_in_region(region_id: String, with_clan: bool) -> void:
	var types: Array = gd.session().home_place_types
	var reg_places: Array = db.find("places", func(p): return str(p.get("region_id", "")) == region_id and types.has(p.get("type", "")))
	if reg_places.is_empty():
		reg_places = db.find("places", func(p): return str(p.get("region_id", "")) == region_id)
	var home: Dictionary = RngUtils.pick(rng, reg_places) if not reg_places.is_empty() else RngUtils.pick(rng, db.all("places"))
	player.home_id = str(home.id)
	player.location_id = str(home.id)
	start_residence()
	if with_clan:
		_clan_family(home)
	_grant_starting_kit(home)
	_log("player_born", {"a": player.id, "place": str(home.id)})


func _grant_starting_kit(home: Dictionary) -> void:
	var o: Dictionary = gd.origin(player.origin)
	var cp: Dictionary = items.cong_phap(rng, maxi(0, gd.cong_phap_tier_rank(str(o.get("cong_phap_tier", "hoang")))), [_starting_element()])
	cp["owner_id"] = player.id
	db.add("items", cp)
	CongPhap.learn(player, cp)
	player.main_tech = str(cp.tech_id)
	var province: Array = db.find("places", func(p): return bool(p.get("market", false)) and p.get("region_id", "") == home.get("region_id", ""))
	if province.is_empty():
		province = db.find("places", func(p): return bool(p.get("market", false)))
	if not province.is_empty():
		market.stock_guaranteed(province[0].id)
	var plot: int = 0
	for h in o.get("starting_herbs", []):
		for _k in int(h.qty):
			var herb: Dictionary = items.herb(str(h.herb), float(h.age))
			herb["owner_id"] = player.id
			herb["plot"] = plot
			plot += 1
			db.add("items", herb)


# --- Achievements & Durable Milestones (#32, ADR-0006 / ADR-0011 / ADR-0014) ------

## Records a durable player-only milestone flag on [member player] (immune to S11 event pruning).
func _record_milestone(milestone_id: String) -> void:
	if player == null or not player.is_player or milestone_id == "":
		return
	player.player_milestones[milestone_id] = true


## Evaluates newly unlocked achievements for the active player (0 session.rng draws, 0 per-NPC work),
## appends `{"kind": "achievement", "achievement": summary}` to `_events`, and returns formatted
## 9-key summary dicts (`{id, name, desc, category, one_life, requires_tribulation, life, year, age}`).
func _check_achievements() -> Array:
	if achievements == null or player == null or not player.is_player:
		return []
	_sync_player_passive_milestones()
	var fresh_raw: Array = achievements.check(self)
	if fresh_raw.is_empty():
		return []
	var out: Array = []
	for raw_a in fresh_raw:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		var info: Dictionary = Dictionary(achievement_store.earned.get(aid, {})) if achievement_store != null else {}
		var summary: Dictionary = {
			"id": aid,
			"name": str(a.get("name", aid)),
			"desc": str(a.get("desc", "")),
			"category": str(a.get("category", "")),
			"one_life": bool(a.get("one_life", false)),
			"requires_tribulation": bool(a.get("requires_tribulation", false)),
			"life": str(info.get("life", player.name)),
			"year": int(info.get("year", year)),
			"age": int(info.get("age", int(player.age))),
		}
		_events.append({"kind": "achievement", "achievement": summary.duplicate(true)})
		out.append(summary)
	return out


## Internal: evaluates achievements after direct (non-run()) tool/terminal mutations without duplicating logic.
func check_achievements() -> Array:
	return _check_achievements()


## Synchronizes strictly player-owned durable milestones derived from player quest records or sect founding.
func _sync_player_passive_milestones() -> void:
	if player == null or not player.is_player:
		return
	if quests != null and not bool(player.player_milestones.get("legendary_quest_completed", false)):
		for raw_q in quests.all_quests(player.id):
			if raw_q is Dictionary:
				var qd: Dictionary = raw_q as Dictionary
				if str(qd.get("state", "")) == "completed" and str(qd.get("tier", "")) == "legendary":
					_record_milestone("legendary_quest_completed")
					break
	if not is_heir_life and db != null and player.sect_id != "" and not bool(player.player_milestones.get("sect_leader_or_founded", false)):
		var srec: Dictionary = db.get_record("sects", player.sect_id)
		if not srec.is_empty() and str(srec.get("founder_id", "")) == player.id:
			_record_milestone("sect_leader_or_founded")


## Captures the flat pre-succession Continue-heir baseline snapshot inside [method succeed_heir]
## strictly before [method _check_achievements] (achievements.md Rule 5, F2).
func _capture_heir_baselines() -> Dictionary:
	if player == null:
		return {}
	var lv_max: int = 0
	for lv in player.formations.values():
		lv_max = maxi(lv_max, int(lv))
	for diag in player.known_diagrams:
		if diag is Dictionary:
			lv_max = maxi(lv_max, int((diag as Dictionary).get("level", 0)))
	var ks_count: int = 0
	if tree != null:
		var seen_ks: Dictionary = {}
		for raw_nid in player.tree_nodes:
			var nid: int = int(raw_nid)
			if seen_ks.has(nid):
				continue
			seen_ks[nid] = true
			if str(tree.node(nid).get("kind", "")) == "keystone":
				ks_count += 1
	var vd_rank: int = 0
	if ratings != null and ratings_on() and db != null and RatingService.TOP_REALMS.has(player.realm_index):
		var rows: Array = ratings.ranking(RatingService.TOP_REALMS, player.id)
		for ri in rows.size():
			if rows[ri] is Dictionary and str((rows[ri] as Dictionary).get("id", "")) == player.id:
				vd_rank = ri + 1
				break
	return {
		"skill:dan_dao": int(player.skill_level("dan_dao")),
		"skill:luyen_khi": int(player.skill_level("luyen_khi")),
		"skill:phu_luc": int(player.skill_level("phu_luc")),
		"skill:tran_phap": int(player.skill_level("tran_phap")),
		"skill:linh_thuc": int(player.skill_level("linh_thuc")),
		"skill:ngu_thu": int(player.skill_level("ngu_thu")),
		"max_formation_level": lv_max,
		"beasts": int(player.beasts.size()),
		"insect_colonies": int(player.insect_colonies.size()),
		"variants": int(player.linh_can.variants.size()) if player.linh_can != null else 0,
		"age": maxf(0.0, float(player.age)),
		"dao_do_nodes": int(player.tree_nodes.size()),
		"dao_do_keystones": ks_count,
		"abode_grade": _owned_abode_grade_of(player),
		"van_dinh_rank": vd_rank,
	}


## Deep-copies and normalizes flat [member heir_baselines] so JSON float-widening never breaks round-trips.
static func _normalize_heir_baselines(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw.keys():
		var ks: String = str(k)
		if ks == "":
			continue
		var v: Variant = raw[k]
		if not (v is int or v is float):
			continue
		var fv: float = float(v)
		if is_nan(fv) or is_inf(fv):
			continue
		if ks == "age":
			out[ks] = maxf(0.0, fv)
		else:
			out[ks] = maxi(0, int(roundf(fv)))
	return out


## Canonical #47 Cave Abode grade for [param c] (both `"open"` and `"claimed"` abodes; 0 for rented/sect residences).
func _owned_abode_grade_of(c: Character) -> int:
	if db == null or c == null or c.home_id == "":
		return 0
	var home: Dictionary = db.get_record("places", c.home_id)
	if home.is_empty():
		return 0
	var qi: Variant = home.get("qi", {})
	if not (qi is Dictionary):
		return 0
	var rec: Dictionary = CaveAbode.home_rec(qi as Dictionary, c.id)
	if not CaveAbode.is_abode(rec):
		return 0
	return CaveAbode.grade_of(rec)


## Records `equipped_full_set` when all `>= 2` pieces of any multi-piece Artifact Set in `items_sets.json`
## are actively worn in base/extra slots (excluding partial 2-piece bonuses on 3-/4-piece sets).
func _check_full_artifact_set_milestone() -> void:
	if player == null or not player.is_player or gd == null or db == null:
		return
	if gd.registry == null or not gd.registry.has_file("items_sets"):
		return
	var sets_raw: Variant = gd.file("items_sets").get("sets", [])
	if not (sets_raw is Array) or (sets_raw as Array).is_empty():
		return
	var assign: Dictionary = EquipSlots.assign(player, gd, db, sheet())
	var worn_named: Dictionary = {}
	for iid in Array(assign.get("base", [])) + Array(assign.get("extra", [])):
		var rec: Dictionary = db.get_record("items", str(iid))
		var nid: String = str(rec.get("named", ""))
		if nid != "":
			worn_named[nid] = true
	if worn_named.size() < 2:
		return
	for raw_s in (sets_raw as Array):
		if not (raw_s is Dictionary):
			continue
		var sdef: Dictionary = raw_s as Dictionary
		var pieces_raw: Variant = sdef.get("pieces", [])
		if not (pieces_raw is Array) or (pieces_raw as Array).size() < 2:
			continue
		var all_worn: bool = true
		for raw_pc in (pieces_raw as Array):
			var pc_id: String = str(raw_pc)
			if pc_id == "" or not worn_named.has(pc_id):
				all_worn = false
				break
		if all_worn:
			_record_milestone("equipped_full_set")
			return


## Snapshots existing qualifying player pinned-bond tie IDs (`pin.dao_lu == true` OR `pin.su_do == player.id`).
func _player_pinned_bond_snapshot() -> Dictionary:
	var out: Dictionary = {}
	if db == null or player == null or player.id == "":
		return out
	for raw_t in db.ties_of(player.id):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var pin: Variant = t.get("pin", {})
		if not (pin is Dictionary):
			continue
		var pd: Dictionary = pin as Dictionary
		if bool(pd.get("dao_lu", false)) or str(pd.get("su_do", "")) == player.id:
			out[str(t.get("id", ""))] = true
	return out


## Records `bond_companion_or_disciple` when a NEW qualifying pinned tie forms on [member player]
## (`pin.dao_lu == true` OR `pin.su_do == player.id`; explicitly excludes becoming an NPC's disciple).
func _check_new_pinned_bond_milestone(before: Dictionary) -> void:
	if player == null or not player.is_player or db == null:
		return
	for raw_t in db.ties_of(player.id):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		if before.has(tid):
			continue
		var pin: Variant = t.get("pin", {})
		if not (pin is Dictionary):
			continue
		var pd: Dictionary = pin as Dictionary
		if bool(pd.get("dao_lu", false)) or str(pd.get("su_do", "")) == player.id:
			_record_milestone("bond_companion_or_disciple")
			return
