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
## Canonical 5-state Observer & Sandbox session modes persisted in `world:w_observer_state` (ADR-0017 Decision 1.1).
const _NpcArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _WorldSimBackendExt := preload("res://src/gameplay/world/world_sim_backend_ext.gd")
const MODE_MORTAL_PLAY := "MORTAL_PLAY"
const MODE_OBSERVER_READONLY := "OBSERVER_READONLY"
const MODE_POST_DEATH_OBSERVER := "POST_DEATH_OBSERVER"
const MODE_OBSERVER_GOD := "OBSERVER_GOD"
const MODE_POSSESSED_SANDBOX := "POSSESSED_SANDBOX"
const VALID_SESSION_MODES := [
	MODE_MORTAL_PLAY,
	MODE_OBSERVER_READONLY,
	MODE_POST_DEATH_OBSERVER,
	MODE_OBSERVER_GOD,
	MODE_POSSESSED_SANDBOX,
]
const DETACHED_OBSERVER_MODES := [
	MODE_OBSERVER_READONLY,
	MODE_POST_DEATH_OBSERVER,
	MODE_OBSERVER_GOD,
]
const VALID_DETACHED_ORIGINS := ["", "start", "detach", "post_death"]
const STATUS_OBSERVER := "observer"
const OBSERVER_STATE_RECORD_ID := "w_observer_state"
const FRONTEND_OBSERVER_SPEEDS := ["1x", "4x", "10x"]
const FRONTEND_AUTO_PAUSE_PRESETS := ["quiet", "story", "everything", "custom"]
const FRONTEND_TRAVELER_FILTERS := ["off", "watched", "arc_leads", "elites"]
const FRONTEND_MAP_LENSES := [
	"sect_realms",
	"live_dramas",
	"titans_relics",
	"legacy_ruins",
	"terrain",
	"development",
	"goods",
	"diplomatic_war",
	"market_auctions",
	"qi_danger",
]
const DEFAULT_OBSERVER_MAP_LENS := "sect_realms"
const FRONTEND_AUTO_PAUSE_TRIGGER_KEYS := [
	"watched_npc_death",
	"watched_npc_duel",
	"world_realm_ascension_hoa_than_plus",
	"watched_sect_war_or_treaty",
	"watched_sect_succession_or_rebellion",
	"world_catastrophe_or_cycle",
	"watched_betrayal",
	"watched_npc_arc_climax",
	"watched_milestone",
	"watched_npc_realm_breakthrough",
	"watched_npc_major_bond",
	"watched_arc_stage_advance",
	"world_artifact_forged_or_claimed",
	"world_era_change",
	"run_until_target_reached",
	"era_shift",
	"great_power_shift",
]
const FRONTEND_AUTO_PAUSE_DEFAULTS := {
	"watched_npc_death": true,
	"watched_npc_duel": true,
	"world_realm_ascension_hoa_than_plus": true,
	"watched_sect_war_or_treaty": true,
	"watched_sect_succession_or_rebellion": true,
	"world_catastrophe_or_cycle": true,
	"watched_betrayal": true,
	"watched_npc_arc_climax": true,
	"watched_milestone": true,
	"watched_npc_realm_breakthrough": true,
	"watched_npc_major_bond": false,
	"watched_arc_stage_advance": false,
	"world_artifact_forged_or_claimed": false,
	"world_era_change": true,
	"run_until_target_reached": true,
	"era_shift": true,
	"great_power_shift": true,
	"preset": "story",
	"spoiler_safe_duels": true,
}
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
const _SessionTeardown := preload("res://src/gameplay/session/session_teardown.gd")
const _Persistence := preload("res://src/gameplay/session/session_persistence.gd")
const _MultiRunner := preload("res://src/gameplay/session/session_multi_runner.gd")
const _Succession := preload("res://src/gameplay/session/session_succession.gd")
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _GOD_MODE_OPS_PATH := "res://src/gameplay/session/god_mode_ops.gd"
const DESTRUCTIVE_DECREE_REASONS := ["shatter_sect", "force_era_shift", "shatter_the_hegemon", "age_of_cataclysm", "spark_great_war", "spark_coalition", "heavenly_tribulation_storm"]
var _god_mode_ops_cache: Script = null
## Latest divine checkpoint runtime metadata (`{slot, path, year, season, unix, created_at_ms, reason, decree_label, state_hash}`).
var last_divine_checkpoint_meta: Dictionary = {}
var _divine_checkpoint_uid: String = ""
static var _divine_cp_uid_seq: int = 0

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
## Optional per-step observer Callable(step_name, db, rng, ctx) forwarded to WorldTicker; inert when invalid.
var step_hook: Callable = Callable()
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
## Opt-in full-stride Observer async overlap (`X -> X + stride` when `observer_rating_stride >= 4`); default false keeps ADR-0017 `X -> X + 2`.
var observer_full_stride_overlap: bool = false
var _rating_mirror_batch: SeasonBatch
var _rating_mirror_prev: SeasonBatch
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
## Transient flag latched inside `SessionSuccession.end_life()` for `POSSESSED_SANDBOX` host deaths
## until `finalize_sandbox_death()` detaches back into `OBSERVER_GOD` (ADR-0017 Decision 1.1). Not saved.
var _pending_sandbox_death: bool = false
## Set when debug commands touched this life: it can no longer earn achievements.
var cheated: bool = false
## The main character's edge (thiên mệnh, starting items, cơ duyên); false = baseline life.
var edge: bool = true
## Realm index -> cơ duyên events offered in that realm.
var co_duyen_used: Dictionary = {}
## Events of the running action (a breakthrough, the end of the life), handed back by [method run] in its result
## (ADR-0006 decision 7). Not saved.
var _events: Array = []
## Ephemeral guard active during [method multi_step] when an explicit [code]boundary_event[/code] is supplied,
## preventing queued hooks/stories from shadowing the caller's boundary event before activation. Not saved.
var _boundary_event_pending: bool = false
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
## Default opt-in / default-ON retreat wake preferences for stepped multi-season commands (Council P0-6; single source on _MultiRunner).
const DEFAULT_RETREAT_WAKE_PREFS := _MultiRunner.DEFAULT_RETREAT_WAKE_PREFS
## Active player preferences for retreat wake stops (persisted additively under SAVE_VERSION = 3).
var retreat_wake_prefs: Dictionary = DEFAULT_RETREAT_WAKE_PREFS.duplicate()

# --- Utility Talisman Toggles (m1-tl-006; transient UI/session state, not serialized) ---
## Explicit Breakthrough Preview `pha_canh` toggle override (`null` = default ON on first pill attempt).
var _breakthrough_pha_canh_override: Variant = null
## Transient Event Card utility toggles (`than_hanh` flee, `an_than` hide; OFF by default, cleared per event).
var _event_talisman_toggles: Dictionary = {}
## Transient Travel Focus Comparison departure toggles (`use_suc_dia`, `use_an_than`; OFF by default, cleared per trip).
var _travel_talisman_toggles: Dictionary = {"use_suc_dia": false, "use_an_than": false}
## Transient Fight Preparation talisman, belt-pill, & companion overrides (`offense_prep`, `defense_prep`,
## `phu_bao_armed`, `combat_belt_pill`, `combat_belt_pills`, `beast_active`, `deploy_overrides`; OFF/SAFE by default).
var _fight_prep_talismans: Dictionary = {
	"offense_prep": {},
	"defense_prep": {},
	"phu_bao_armed": false,
	"combat_belt_pill": {},
	"combat_belt_pills": [],
	"beast_active": {},
	"deploy_overrides": {},
}
## Ephemeral active choice index while `choose()` resolves (never serialized).
var _active_choose_index: int = -1
## Ephemeral re-entrancy guard preventing duplicate enforcement between `choose_mercy()` and `_kill_npc_from_event()`.
var _suppress_kill_cb_enforcement: bool = false
## Transient R8 Pre-Fight Preparation Choice overrides (`source_id -> choice value`); defaults to `player.prep_choice_presets`.
var _fight_prep_choices: Dictionary = {}
## Transient Alchemy brew celebration telemetry read by `GameQuery.abode()` (MP-02 / SJ-06; never serialized).
var alchemy_brew_count: int = 0
var last_alchemy_brew_crit: bool = false
var last_alchemy_brew_season: int = -1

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
var _ap_cat_cache: Dictionary = {}
var _last_story_auto_pause_season: int = -99999
var _last_story_trigger_pause_season: Dictionary = {}


func _init(
	game_data: GameData,
	llm_service: LlmService,
	dao_do_tree: DaoDoTree = null,
	codex_inst: Variant = null,
	achievements_inst: Variant = null
) -> void:
	_SessionTeardown.ensure_registered()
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
## Optional [param prebuilt_db] reuses an already-generated [WorldDB] instead of re-running world generation
## while keeping player creation, RNG stream seeding, and session wiring identical.
## Job. One at a time, off the main thread (ADR-0006).
func new_game(seed_v: int, spec: Dictionary, prebuilt_db: WorldDB = null, start_mode: String = "") -> Dictionary:
	multi_end()
	_finish_ratings(false)
	var old_db_id: int = db.get_instance_id() if db != null else 0
	release_transient_caches(old_db_id)
	_notices = []
	_events = []
	_last_story_auto_pause_season = -99999
	_last_story_trigger_pause_season = {}
	_pending_sandbox_death = false
	seed_value = seed_v
	rng.seed = seed_v
	db = null
	# World Generation & History: the authored continent and its history (WorldBuilder); the old random generator
	# only when the authored data is missing
	if prebuilt_db != null:
		db = prebuilt_db
		if (
			gd.registry != null
			and gd.registry.has_file(WorldBuilder.HISTORY_FILE)
			and gd.registry.has_file(ContinentData.DATA_FILE)
		):
			year = int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 0))
		else:
			year = int(gd.world_gen().get("history", {}).get("years", 0))
	elif gd.registry.has_file(WorldBuilder.HISTORY_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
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
	retreat_wake_prefs = DEFAULT_RETREAT_WAKE_PREFS.duplicate()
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
	var eff_start_mode: String = start_mode.strip_edges().to_lower()
	if eff_start_mode == "":
		eff_start_mode = str(spec.get("start_mode", "mortal")).strip_edges().to_lower()
	if eff_start_mode == "observer":
		# Detached Observer Start (ADR-0017 Decision 1.4, AC-OG-01): zero mortal character or perks rolled.
		player = null
		if ticker != null:
			ticker.player = null
		knowledge = null
		life_over = false
		playthrough_status = STATUS_OBSERVER
		var obs_st: Dictionary = _default_observer_state()
		obs_st["session_mode"] = MODE_OBSERVER_READONLY
		obs_st["detached_origin"] = "start"
		obs_st["sandbox_latched"] = false
		(obs_st["rating_cursor"] as Dictionary)["observer_rating_anchor"] = season_index()
		db.put("world", obs_st)
		_reset_utility_talisman_toggles()
		_bump_state_revision()
		if ratings_on():
			ratings.worldgen(seed_value, null, null, "")
			_start_ratings()
		var cal_name: String = str(gd.world_gen().get("calendar_name", ""))
		return {
			"ok": true,
			"session_mode": MODE_OBSERVER_READONLY,
			"playthrough_status": STATUS_OBSERVER,
			"lines": [
				"%s, Year %d — Observer Mode dawns across the Great Continent." % [cal_name, year],
			],
			"newly_earned_achievements": [],
		}
	if db.has_record("world", OBSERVER_STATE_RECORD_ID):
		db.remove("world", OBSERVER_STATE_RECORD_ID)
	if spec.has("character"):
		# A character already created and approved in a frontend (e.g. the rerollable
		# preview in the terminal's character creation).
		player = Character.from_dict(spec.character)
		player.id = ""
	elif str(spec.get("mode", "roll")) == "custom" or str(spec.get("birth_mode", "")) == "tu_dinh":
		player = CharacterFactory.custom_player(
			gd, rng, name, gender, origin, spec.get("thien_phu", {}), spec.get("purities", {}), spec.get("variants", [])
		)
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
	if ratings_on():  # Power Rankings rule 16, while the game loads
		ratings.worldgen(seed_value, player, sheet(), player.location_id)
		_start_ratings()
	var place_rec: Dictionary = db.get_record("places", player.location_id) if player.location_id != "" else {}
	var birth_place: String = str(place_rec.get("name", "")).strip_edges()
	var origin_rec: Dictionary = gd.origin(player.origin)
	var origin_name: String = str(origin_rec.get("name", player.origin)).strip_edges()
	var lines: Array = [
		"%s, Year %d — A new cultivation journey dawns across the Great Continent."
		% [gd.world_gen().calendar_name, year],
		(
			"%s steps onto the Dao as %s at %s, bearing %s."
			% [player.name, origin_name, birth_place, player.linh_can.describe(gd)]
		) if birth_place != "" else (
			"%s steps onto the Dao as %s, bearing %s."
			% [player.name, origin_name, player.linh_can.describe(gd)]
		),
	]
	var sid: int = tree.start_of_character(player)
	var start_name: String = str(tree.node(sid).get("name", "")).strip_edges()
	if start_name != "":
		lines.append("Đạo Đồ origin: %s." % start_name)
	var newly_earned: Array = _check_achievements()
	return {"ok": true, "lines": lines, "newly_earned_achievements": newly_earned}


## Starts a new game using a prebuilt [WorldDB] instead of re-running [WorldBuilder]/[WorldGenerator].
## Runs the exact same player creation, RNG stream seeding (`player:<seed>`), and session wiring as [method new_game].
func new_game_with_world(seed_v: int, spec: Dictionary, prebuilt_db: WorldDB, start_mode: String = "") -> Dictionary:
	return new_game(seed_v, spec, prebuilt_db, start_mode)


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
	var ctx: Dictionary = (
		EventContext
		. build(
			player,
			gd,
			db,
			sheet(),
			year,
			season,
			llm.language,
			{
				"edge": edge,
				"co_duyen_left": left,
				"past_ties": past_ties,
				"recognition_left": rec_left,
			}
		)
	)
	ctx["ways_unlocked"] = player.ways_unlocked.duplicate()
	ctx["way_nodes_open"] = player.way_nodes_open.duplicate(true)
	ctx["way_glimpses_used"] = player.way_glimpses_used.duplicate()
	ctx["avatar_way_id"] = player.avatar_way_id
	ctx["linh_can"] = player.linh_can.to_dict() if player.linh_can != null else {}
	ctx["dao_glimpse_slot_key"] = DaoWay.glimpse_slot_key(player, gd)
	ctx["has_avatar_fifth_dao"] = DaoWay.has_avatar_fifth_dao(player, gd)
	return ctx


## Rebuilds services around the current database (after new_game or load).
func _wire(warm_caches: bool = true) -> void:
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
	ticker = WorldTicker.new(gd, db, builds, warm_caches)
	ticker.player = player
	sect_members = SectMembers.new(gd, db)
	ratings = RatingService.new(gd, db)
	ratings.sheet_fn = builds.sheet_of
	ticker.ratings = ratings
	templates = EventTemplateSource.new(gd, db, builds)
	validator = EventValidator.new(gd, db, builds)
	resolver = EventResolver.new(gd, db, builds, items)
	resolver.ratings = ratings
	resolver.rating_clock = _rating_clock  # a method, not a lambda: a lambda capturing self would cycle and leak
	resolver.kill_npc_fn = _kill_npc_from_event
	event_engine = _EventEngine.new(gd, db, builds, templates, validator, resolver)
	event_engine.ratings = ratings
	ticker.event_engine = event_engine
	quest_board = _QuestBoard.new(gd, db, builds)
	quests = _QuestService.new(gd, db, builds, items, event_engine, quest_board)
	narrator = Narrator.new(gd, db, llm, templates, validator)
	interactions = InteractionService.new(
		gd, db, builds, items, market, sect_members, resolver, templates, validator, ratings, quests
	)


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
	var cp: Dictionary = items.cong_phap(
		rng, maxi(0, gd.cong_phap_tier_rank(str(o.get("cong_phap_tier", "hoang")))), [_starting_element()]
	)
	cp["owner_id"] = player.id
	db.add("items", cp)
	CongPhap.learn(player, cp)
	player.main_tech = str(cp.tech_id)
	var province: Array = db.find(
		"places", func(p): return bool(p.get("market", false)) and p.get("region_id", "") == home.get("region_id", "")
	)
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
## Set [param bump_revision] to `false` only from non-mutating serialization (e.g. [method to_dict])
## so saving or snapshotting does not bump [member state_revision] or clear [member _read_cache].
func sync_player(bump_revision: bool = true) -> void:
	if player == null or db == null:
		return
	var old: Dictionary = db.get_record("people", player.id)
	# Pull DB-owned collapse-history and relationship status fields onto the live player
	# before rebuilding the people row so sync_player() / save() never erase tick updates.
	if not old.is_empty():
		var old_former: String = str(old.get("former_sect_id", ""))
		if old_former != "" and player.former_sect_id == "":
			player.former_sect_id = old_former
		var old_ms: String = str(old.get("marital_status", ""))
		if old_ms != "":
			player.marital_status = old_ms
		var old_ls: String = str(old.get("late_spouse", ""))
		if old_ls != "":
			player.late_spouse = old_ls
		var old_ldl: String = str(old.get("late_dao_lu", ""))
		if old_ldl != "":
			player.late_dao_lu = old_ldl
		var old_clan: String = str(old.get("clan_id", "")).strip_edges()
		if old_clan != "" and str(player.interaction_flags.get("clan_id", "")).strip_edges() == "":
			player.interaction_flags["clan_id"] = old_clan
	var rec: Dictionary = player.to_dict()
	var prev_created: String = str(old.get("created_by", ""))
	rec["created_by"] = prev_created if prev_created != "" else "player"
	if builds != null:
		rec["power"] = builds.power_of(player)
	if old.has("death_year"):
		rec["death_year"] = old.death_year
	if old.has("cast_key"):
		rec["cast_key"] = old.cast_key
	if old.has("thien_xu_heat"):
		rec["thien_xu_heat"] = maxi(0, int(old.get("thien_xu_heat", 0)))
	if old.has("thien_xu_heat_last_decay_year"):
		rec["thien_xu_heat_last_decay_year"] = int(old.get("thien_xu_heat_last_decay_year", 0))
	var eff_clan: String = str(player.interaction_flags.get("clan_id", old.get("clan_id", ""))).strip_edges()
	if eff_clan != "":
		rec["clan_id"] = eff_clan
	if player.former_sect_id != "":
		rec["former_sect_id"] = player.former_sect_id
	elif old.has("former_sect_id") and str(old.get("former_sect_id", "")) != "":
		rec["former_sect_id"] = str(old.get("former_sect_id", ""))
	if player.marital_status != "":
		rec["marital_status"] = player.marital_status
	if player.late_spouse != "":
		rec["late_spouse"] = player.late_spouse
	if player.late_dao_lu != "":
		rec["late_dao_lu"] = player.late_dao_lu
	# Closed-set Character.OWNED_OPTIONAL_KEYS blocklist inversion (ADR-0017 Decision 1.3):
	# copy forward world-owned NPC metadata absent from Character.to_dict() while keeping cleared
	# Character-owned optional fields cleared.
	if not old.is_empty():
		for k in old.keys():
			if rec.has(k):
				continue
			if Character.OWNED_OPTIONAL_KEYS.has(str(k)):
				continue
			var v: Variant = old[k]
			if v is Dictionary:
				rec[k] = (v as Dictionary).duplicate(true)
			elif v is Array:
				rec[k] = (v as Array).duplicate(true)
			else:
				rec[k] = v
	db.put("people", rec)
	if bump_revision:
		_bump_state_revision()


## Bumps [member state_revision] and clears ephemeral [member _read_cache] (ADR-0006).
func _bump_state_revision() -> void:
	state_revision += 1
	_read_cache.clear()


## Internal: reads [param key] from ephemeral non-serialized [member _read_cache] (ADR-0006, AC-GL-30).
func cache_get(key: String, default_value: Variant = null) -> Variant:
	return _read_cache.get(key, default_value)


## Internal: stores [param value] in ephemeral non-serialized [member _read_cache] under [param key],
## enforcing [constant READ_CACHE_MAX_ENTRIES] (`128`) by evicting oldest keys when full (ADR-0006, AC-GL-30).
func cache_put(key: String, value: Variant) -> void:
	while not _read_cache.has(key) and _read_cache.size() >= READ_CACHE_MAX_ENTRIES:
		var oldest: Variant = _read_cache.keys()[0]
		_read_cache.erase(oldest)
	_read_cache[key] = value


## Validates the unified ADR-0007 `"frontend"` save block (4 shipped mortal keys: `outliner_pins`,
## `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`; canonical observer/map keys:
## `observer_last_run_speed`, `observer_auto_pause` [17 allowlisted sub-keys: 15 triggers incl.
## `era_shift` & `great_power_shift` + `preset` + `spoiler_safe_duels`], `observer_drawer_open`,
## `map_traveler_filter`, `observer_map_lens` [10 allowlisted lenses, default `"sect_realms"`])
## independently per field with safe typed fallbacks so missing or corrupted keys never crash load
## (ADR-0007 2026-12-16 Addendum, ADR-0017 Decision 6.2, AC-GL-23, AC-OG-26, AC-OG-29). Pure static
## helper; never stored on `GameSession` or serialized by `to_dict()`.
## Read-only.
static func validate_frontend_block(block: Variant) -> Dictionary:
	var out: Dictionary = {
		"outliner_pins": [],
		"focus_baselines": {},
		"once_per_bottleneck": false,
		"once_per_lifespan": false,
		"observer_last_run_speed": "1x",
		"observer_auto_pause": FRONTEND_AUTO_PAUSE_DEFAULTS.duplicate(true),
		"observer_drawer_open": false,
		"map_traveler_filter": {"mortal": "off", "observer": "watched"},
		"observer_map_lens": DEFAULT_OBSERVER_MAP_LENS,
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
	var raw_spd: Variant = d.get("observer_last_run_speed", null)
	if raw_spd is String and FRONTEND_OBSERVER_SPEEDS.has(str(raw_spd)):
		out["observer_last_run_speed"] = str(raw_spd)
	var raw_ap: Variant = d.get("observer_auto_pause", null)
	if raw_ap is Dictionary:
		var ap_d: Dictionary = raw_ap as Dictionary
		var clean_ap: Dictionary = FRONTEND_AUTO_PAUSE_DEFAULTS.duplicate(true)
		if ap_d.has("preset") and ap_d["preset"] is String and FRONTEND_AUTO_PAUSE_PRESETS.has(str(ap_d["preset"])):
			clean_ap["preset"] = str(ap_d["preset"])
		if str(clean_ap["preset"]) == "quiet":
			clean_ap["great_power_shift"] = false
			clean_ap["watched_betrayal"] = false
			clean_ap["watched_milestone"] = false
		for tk in FRONTEND_AUTO_PAUSE_TRIGGER_KEYS:
			if ap_d.has(tk) and ap_d[tk] is bool:
				clean_ap[tk] = bool(ap_d[tk])
		if ap_d.has("spoiler_safe_duels") and ap_d["spoiler_safe_duels"] is bool:
			clean_ap["spoiler_safe_duels"] = bool(ap_d["spoiler_safe_duels"])
		out["observer_auto_pause"] = clean_ap
	var raw_drawer: Variant = d.get("observer_drawer_open", null)
	if raw_drawer is bool:
		out["observer_drawer_open"] = bool(raw_drawer)
	var raw_tf: Variant = d.get("map_traveler_filter", null)
	if raw_tf is Dictionary:
		var tf_d: Dictionary = raw_tf as Dictionary
		var clean_tf: Dictionary = {"mortal": "off", "observer": "watched"}
		if tf_d.has("mortal") and tf_d["mortal"] is String and FRONTEND_TRAVELER_FILTERS.has(str(tf_d["mortal"])):
			clean_tf["mortal"] = str(tf_d["mortal"])
		if (
			tf_d.has("observer")
			and tf_d["observer"] is String
			and FRONTEND_TRAVELER_FILTERS.has(str(tf_d["observer"]))
		):
			clean_tf["observer"] = str(tf_d["observer"])
		out["map_traveler_filter"] = clean_tf
	var raw_lens: Variant = d.get("observer_map_lens", d.get("map_lens", null))
	if raw_lens is String and FRONTEND_MAP_LENSES.has(str(raw_lens)):
		out["observer_map_lens"] = str(raw_lens)
	return out


## Clears life-scoped ADR-0007 `"frontend"` stop state (`focus_baselines`, `once_per_bottleneck`,
## `once_per_lifespan`) on Continue-mode succession while preserving `outliner_pins` and all 4 canonical
## Observer keys (`observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`,
## `map_traveler_filter`) (hud.md:580, ADR-0017 Decision 6.2, AC-GL-23, AC-OG-26).
## Read-only.
static func clear_frontend_life_block(block: Variant) -> Dictionary:
	var clean: Dictionary = validate_frontend_block(block)
	clean["focus_baselines"] = {}
	clean["once_per_bottleneck"] = false
	clean["once_per_lifespan"] = false
	return clean


## Fresh stat sheet for the player (returns an empty [StatSheet] when detached in Observer Mode).
## Read-only. Never changes the world (ADR-0006 decision 1).
func sheet() -> StatSheet:
	if player == null:
		return StatSheet.new()
	return StatSheet.build(player, gd, db, tree)


## "Năm 312, Thu" style clock label.
## Read-only. Never changes the world (ADR-0006 decision 1).
func clock_label() -> String:
	if gd == null:
		return "Year %d, S%d" % [year, season]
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


## Read-only. True once the current life has ended (ADR-0006 decision 1).
func is_life_over() -> bool:
	if is_observer_mode():
		return false
	return life_over or playthrough_status == KarmicRules.STATUS_ENDED or (player != null and not player.alive)


## Returns the highest-priority blocking decision waiting for the player (`life_over`, `perk_pick`,
## `way_glimpse`, `event`, `mercy`, or `none`). Used by Look-only lock guards and TurnController.
## Read-only. Never changes the world (ADR-0006 decision 1).
func pending_blocker() -> Dictionary:
	if is_observer_mode():
		return {"kind": "none", "title": "", "reason": ""}
	if is_life_over():
		return {"kind": "life_over", "title": "", "reason": "This life has ended."}
	if not pending_perk_offer.is_empty():
		return {
			"kind": "perk_pick",
			"title": pending_perk_context,
			"reason": "A destiny perk offer is waiting for your choice."
		}
	if has_pending_way_glimpse():
		return {
			"kind": "way_glimpse",
			"title": str(pending_way_glimpse.get("source_event", "")),
			"reason": "A Way Glimpse (Ngộ Đạo) offer is waiting for your choice."
		}
	if has_pending_event():
		return {
			"kind": "event",
			"title": str(pending_event.get("title", "")),
			"reason": "An event is waiting for your answer."
		}
	if has_pending_mercy():
		return {
			"kind": "mercy",
			"title": str(pending_mercy.get("title", "")),
			"reason": "A mercy decision is waiting for your answer."
		}
	return {"kind": "none", "title": "", "reason": ""}


# --- Time ---------------------------------------------------------------------------


func _fail(msg: String, reason: String = "", extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "lines": [msg]}
	if reason != "":
		out["reason"] = reason
	for k in extra.keys():
		out[k] = extra[k]
	return out


func _events_since(ev_start: int) -> Array:
	return _events.slice(ev_start).duplicate(true)


func _append_season_lines(lines: Array, p: Dictionary) -> void:
	lines.append_array(_news_lines(p.news))
	if bool(p.died):
		lines.append_array(death_lines())


func _guard(needs_time: bool) -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.")
	if is_life_over():
		return _fail("This life has ended. Use 'new' to begin another.")
	if not pending_perk_offer.is_empty():
		return _fail("Choose your Destiny Perk (Thiên mệnh) first.", "perk_pick_waiting")
	if has_pending_way_glimpse():
		return _fail("Choose or decline your Way Glimpse (Ngộ Đạo) offer first.", "way_glimpse_waiting")
	if needs_time and has_pending_event():
		return _fail(
			(
				"An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'."
				% str(pending_event.get("title", "event"))
			),
			"event_waiting"
		)
	if needs_time and has_pending_mercy():
		return _fail(
			(
				"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
				% str(pending_mercy.get("title", "duel"))
			),
			"event_waiting"
		)
	return {"ok": true, "lines": []}


func _guard_reason(g: Dictionary) -> String:
	var r: String = str(g.get("reason", ""))
	return r if r != "" else ("no_game" if (db == null or player == null) else "life_ended")


## Commits a deferred birth or succession Destiny Perk (Thiên mệnh) from [member pending_perk_offer]
## (design/gdd/progression-edges.md Rule 4, PE-B01, PE-B02, AC-PE-06, AC-PE-07).
## Validates active life and offer directly (bypassing `_guard`), applies the perk once, clears the
## pending offer, refreshes ratings, records variants/log/achievements, and unlocks actions.
## Action. Returns {ok, perk_id, newly_earned_achievements, lines}; a frontend calls it through run() (ADR-0006).
func commit_perk(perk_id: String) -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.", "no_game")
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return _fail("This life has ended. Use 'new' to begin another.", "life_ended")
	if pending_perk_offer.is_empty():
		return _fail("No Destiny Perk offer is waiting.", "no_pending_perk")
	if perk_id == "" or not pending_perk_offer.has(perk_id):
		return _fail("'%s' is not among the offered Destiny Perks." % perk_id, "invalid_perk")
	var perk_def: Dictionary = ProgressionEdges.perk(gd, perk_id)
	if perk_def.is_empty():
		return _fail("Unknown Destiny Perk '%s'." % perk_id, "invalid_perk")
	var ctx: String = pending_perk_context
	ProgressionEdges.apply_birth(player, gd, perk_id)
	pending_perk_offer = []
	pending_perk_context = ""
	_sync_and_rate()
	if ratings_on():
		_finish_ratings(false)
		_start_ratings()
	_codex_note_player_variants()
	_log("player_perk_committed", {"a": player.id, "perk": perk_id, "context": ctx})
	_bump_state_revision()
	var newly_earned: Array = _check_achievements()
	return {
		"ok": true,
		"perk_id": perk_id,
		"newly_earned_achievements": newly_earned,
		"lines": ["Destiny Perk (Thiên mệnh) chosen: %s." % str(perk_def.get("name", perk_id))]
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
		return _fail(
			(
				"An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'."
				% str(pending_event.get("title", "event"))
			),
			"event_waiting"
		)
	if has_pending_mercy():
		return _fail(
			(
				"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
				% str(pending_mercy.get("title", "duel"))
			),
			"event_waiting"
		)
	return {"ok": true, "lines": []}


## Session extras passed to [EventEngine] pulses, hooks, and queue drains (no cyclic ref to self).
func _event_extras(extra: Dictionary = {}) -> Dictionary:
	var per: int = ProgressionEdges.co_duyen_limit(gd, player.realm_index) if player != null else 0
	var left: int = maxi(0, per - int(co_duyen_used.get(player.realm_index, 0))) if (edge and player != null) else 0
	var out := {
		"year": year,
		"season": season,
		"language": llm.language if llm != null else "vi",
		"edge": edge,
		"co_duyen_left": left,
		"past_ties": past_ties,
		"recognition_left": maxi(0, KarmicRules.recognition_max(gd) - recognition_used),
		"has_pending": has_pending_event() or has_pending_mercy() or has_pending_way_glimpse() or _boundary_event_pending,
	}
	for k in extra.keys():
		out[k] = extra[k]
	return out


## Activates a normalized event returned by [EventEngine] as [member pending_event] and returns its banner lines.
func _activate_engine_event(ev: Dictionary, extra_meta: Dictionary = {}) -> Array:
	if ev.is_empty():
		return []
	if event_engine != null and player != null and not event_engine.is_event_dao_lu_eligible(ev, player):
		return []
	pending_event = ev
	_event_talisman_toggles = {}
	pending_meta = {"source": str(ev.get("source", "")), "warnings": Array(ev.get("_warnings", [])), "llm_error": ""}
	for k in extra_meta.keys():
		pending_meta[k] = extra_meta[k]
	if _is_past_life_event(pending_event):
		recognition_used += 1
	return ["", "*** EVENT: %s ***  (type 'event' to read, 'choose <n>' to act)" % str(pending_event.get("title", ""))]


## Drains the next persisted realm-transition milestone when the pending-event slot is free (P1-5).
func _drain_realm_milestones() -> Array:
	if event_engine == null or player == null or life_over:
		return []
	if has_pending_event() or has_pending_mercy() or has_pending_way_glimpse():
		return []
	var mres: Dictionary = event_engine.drain_next_realm_milestone(
		player, sheet(), rng, year, season, _event_extras()
	)
	if not bool(mres.get("ok", false)):
		return []
	var ev: Dictionary = Dictionary(mres.get("event", {}))
	if ev.is_empty():
		return []
	return _activate_engine_event(ev, {"hook": str(mres.get("hook", "")), "realm_milestone": true})


## Raises an [EventEngine] hook; if an event fires and none is waiting, activates it and returns banner lines.
func _raise_event_hook(hook_id: String, payload: Dictionary = {}) -> Array:
	if event_engine == null or player == null or life_over:
		return []
	var res: Dictionary = event_engine.raise_hook(hook_id, player, sheet(), rng, _event_extras(payload))
	if not bool(res.get("ok", false)):
		return []
	var ev: Dictionary = Dictionary(res.get("event", {}))
	return (
		[]
		if (ev.is_empty() or has_pending_event() or has_pending_mercy())
		else _activate_engine_event(ev, {"hook": hook_id})
	)


## Raises Event Engine hook [param hook_id] for the player (see [method _raise_event_hook]); used by sibling
## services such as [InteractionService] (on_talk, FP-01). Returns banner lines when an event activated.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func raise_event_hook(hook_id: String, payload: Dictionary = {}) -> Array:
	return _raise_event_hook(hook_id, payload)


## Fires the Lv 110 Hóa Thần Đại Viên Mãn pinnacle celebration hook immediately upon crossing the cap
## (instead of waiting for a 0.25-chance seasonal roll). Respects `once_per_life`, `closed_door`, and
## pending-event queuing.
func _on_pinnacle_reached(queue_only: bool = false) -> Array:
	if event_engine == null or player == null or life_over:
		return []
	player.player_milestones["hoa_than_pinnacle_110_hooked"] = true
	sync_player()
	var payload := {
		"year": year,
		"season": season,
		"template_id": "ev_hook_pinnacle_hoa_than_110",
		"chance_override": 1.0,
	}
	if queue_only:
		payload["queue_only"] = true
	return _raise_event_hook("on_season_start", payload)


## FP-01: living people the player knows ([code]{person_id: tie_kind}[/code], [code]"met"[/code] for a met-list
## entry without a tie row), snapshotted before [method WorldTicker.tick] so deaths in the tick raise
## [code]on_known_death[/code] (see [method _raise_known_death_hooks]).
func _known_people_snapshot() -> Dictionary:
	var out: Dictionary = {}
	if db == null or player == null or event_engine == null or life_over:
		return out
	for pid_v in player.met_list:
		var pid: String = str(pid_v)
		if pid != "" and pid != player.id:
			out[pid] = "met"
	for tie_v in db.ties_of_any(player.id):
		if not (tie_v is Dictionary):
			continue
		var tie: Dictionary = tie_v as Dictionary
		var a_id: String = str(tie.get("a", ""))
		var other: String = str(tie.get("b", "")) if a_id == player.id else a_id
		if other != "" and other != player.id:
			var kind: String = str(tie.get("kind", ""))
			out[other] = kind if kind != "" else "tie"
	for pid in out.keys():
		var rec: Dictionary = db.peek_record("people", str(pid))
		if rec.is_empty() or not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)):
			out.erase(pid)
	return out


## FP-01: queues [code]on_known_death[/code] for each person in [param before] (from [method _known_people_snapshot])
## whose record is now dead, tied people before merely-met ones, capped by
## [code]hooks.on_known_death.max_per_season[/code] in events_hooks.json. The deceased is passed as the bound
## [code]other[/code] and [code]subject_other_id[/code] so mourning templates render and bind them. Returns raised ids.
func _raise_known_death_hooks(before: Dictionary) -> Array:
	var dead: Array = []
	if before.is_empty() or db == null or event_engine == null or life_over:
		return dead
	for pid in before.keys():
		var rec: Dictionary = db.peek_record("people", str(pid))
		if not rec.is_empty() and not bool(rec.get("alive", false)):
			dead.append(str(pid))
	if dead.is_empty():
		return dead
	dead.sort_custom(
		func(x, y):
			var tx: bool = str(before[x]) != "met"
			var ty: bool = str(before[y]) != "met"
			return tx if tx != ty else str(x) < str(y)
	)
	var hcfg: Dictionary = Dictionary(Dictionary(gd.file("events_hooks").get("hooks", {})).get("on_known_death", {}))
	var cap: int = maxi(0, int(hcfg.get("max_per_season", 2)))
	if dead.size() > cap:
		dead.resize(cap)
	for pid in dead:
		_raise_event_hook(
			"on_known_death",
			{
				"year": year,
				"season": season,
				"other_id": pid,
				"npc_id": pid,
				"person_id": pid,
				"victim_id": pid,
				"subject_other_id": pid,
				"tie_kind": str(before[pid]),
				"queue_only": true,
			}
		)
	return dead

## Detects cycled secret realm transitions after [method WorldTicker.tick], emitting [code]on_secret_realm[/code]
## and enforcing AC-EV-45 (closing event when player is inside a closing secret realm, else fallback move to gate).
## Opened/announced phases are gated on player relevance (known place or same region) and enqueued via
## [code]queue_only[/code] so [method _maybe_event] drains them on interactive actions rather than blocking mid-season.
func _check_secret_realm_transitions(realm_was_open: Dictionary) -> void:
	if db == null or player == null or life_over:
		return
	var meta_seed: String = str(db.get_record("world", "w_meta").get("seed", ""))
	var abs_s: int = MapChange.abs_season(year, season)
	var player_region: String = str(db.get_record("places", player.location_id).get("region_id", ""))
	for p in db.all("places"):
		if not p.has("cycle"):
			continue
		var pid: String = str(p.id)
		var was_open: bool = bool(realm_was_open.get(pid, false))
		var now_open: bool = bool(p.get("open", false))
		var base_pl := {
			"secret_realm_id": pid,
			"secret_realm_name": str(p.get("name", pid)),
			"secret_realm_slot": str(p.get("slot", ""))
		}
		if not was_open and now_open:
			if _secret_realm_relevant_to_player(p, pid, player_region):
				_raise_event_hook(
					"on_secret_realm", base_pl.merged({"secret_realm_phase": "opened", "queue_only": true})
				)
		elif was_open and not now_open:
			if player.location_id == pid:
				var cbanner: Array = _raise_event_hook(
					"on_secret_realm", base_pl.merged({"secret_realm_phase": "closing", "chance_override": 1.0})
				)
				if not cbanner.is_empty():
					for l in cbanner:
						_notices.append(str(l))
				else:
					var gate_id: String = _secret_realm_gate(p)
					if gate_id != "" and gate_id != pid:
						player.location_id = gate_id
						for b in beasts.owned(player):
							b["location_id"] = gate_id
						_notices.append(
							(
								"  %s closes behind you; you are cast out to %s."
								% [str(p.get("name", pid)), str(db.get_record("places", gate_id).get("name", gate_id))]
							)
						)
		elif (
			not now_open
			and (
				int(MapChange.realm_state(p, abs_s, meta_seed).get("next_open_in", 99))
				== int(Dictionary(p.get("cycle", {})).get("rumour_lead", 4))
			)
		):
			if _secret_realm_relevant_to_player(p, pid, player_region):
				_raise_event_hook(
					"on_secret_realm", base_pl.merged({"secret_realm_phase": "announced", "queue_only": true})
				)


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
		if (
			str(p.id) != pid
			and not p.has("cycle")
			and not bool(p.get("hidden", false))
			and str(p.get("region_id", "")) == reg
		):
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
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if player.sect_id == "" or not db.has_record("sects", player.sect_id):
		return _fail("Province buildings are funded through a sect, and you belong to none.")
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	var cands: Array = SectWorks.candidates(gd, db, sect).filter(
		func(c): return str(c.province) == province_id and str(c.kind) == kind
	)
	var kname: String = str(ProvinceBuildings.kind(gd, kind).get("name", kind))
	if cands.is_empty():
		return _fail(
			(
				"%s cannot order a %s there now: not a province it pays for, no free slot, nothing it would gain, or one already building."
				% [str(sect.name), kname]
			)
		)
	var c: Dictionary = cands[0]
	var cost: int = int(ceil(float(c.cost)))
	if player.linh_thach < cost:
		return _fail(
			"Level %d of the %s costs %d linh thạch; you have %d." % [int(c.level), kname, cost, player.linh_thach]
		)
	MoneyLedger.player_pay(db, player, "", cost, "province_building")
	var v: Dictionary = SectWorks.place_order(gd, db, c, player.id)
	var rw: Dictionary = sect_members.mission_reward(player, cost)
	sync_player()
	_log("player_fund_building", {"a": player.id})
	return {
		"ok": true,
		"lines":
		[
			(
				"You fund %s %d of the %s in %s (%d linh thạch, %d season(s) to build): +%d contribution with %s."
				% [
					"the repair of level" if bool(c.get("repair", false)) else "level",
					int(c.level),
					kname,
					str(v.get("name", v.id)),
					cost,
					ProvinceBuildings.build_seasons(gd, kind, int(c.level)),
					int(rw.contribution),
					str(sect.name)
				]
			)
		]
	}


func _finish_great_project_action(res: Dictionary, log_type: String = "", place_id: String = "") -> Dictionary:
	if not bool(res.get("ok", false)):
		return res
	sync_player()
	_bump_state_revision()
	if log_type != "":
		_log(log_type, {"a": player.id, "place": place_id})
	return res


## Great Projects (#49, Rule 7, Formula F3): pledges [param amount] spirit stones into the active `"funding"`
## Shared Construction Pool at [param place_id]. 0-season civic action; blocked during Look-only lock (`pending_blocker`).
## Action. Returns {ok, place_id, amount, pool_lt, target_cost, rem_lt, cp_gain, st_gain, is_patron, newly_patron, started_building, seasons_left, lines}; a frontend calls it through run() (ADR-0006).
func pledge_great_project(place_id: String, amount: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_great_project_action(
		GreatProjects.pledge_player(gd, db, player, place_id, amount, season_index(), year, season),
		"player_pledge_great_project",
		place_id
	)


## Great Projects (#49, Rule 7, UX B1 canonical 3-arg signature): opens a `"stage"`, `"refinement"`, or `"repair"`
## funding order at [param place_id]; [param kind] is required only when founding Stage 1 on an unbuilt site.
## Action. Returns {ok, place_id, work_mode, kind, target_cost, free_level, lines}; a frontend calls it through run() (ADR-0006).
func start_great_project_work(place_id: String, work_mode: String, kind: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_great_project_action(
		GreatProjects.start_work_order(gd, db, player, place_id, work_mode, kind, year, season, sheet()),
		"player_start_great_project_work",
		place_id
	)


## Great Projects (#49, Rule 12, Phase 2 Own Ground): commissions Stage 1 of [param project_kind] on the player's
## home Cave Abode (Grade >= 4 & active stacked density >= 1.5) or founded minor sect seat. Enforces `Away` lock.
## Action. Returns {ok, place_id, kind, holder_id, target_cost, free_level, lines}; a frontend calls it through run() (ADR-0006).
func commission_own_great_project(project_kind: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_great_project_action(
		GreatProjects.commission_own_ground(gd, db, player, project_kind, year, season, sheet()),
		"player_commission_own_great_project",
		player.home_id
	)


## Great Projects (#49, Rule 9, Formula F5): toggles an opt-in continuous active-perk access pass at [param place_id]
## (charging conserved `great_project_fee` transfer for non-free outsiders; auto-pauses with zero debt on departure/shortfall/refusal/unpaid).
## Action. Returns {ok, place_id, enabled, fee, access_tier, reason, lines}; a frontend calls it through run() (ADR-0006).
func toggle_great_project_access(place_id: String, enabled: bool) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_great_project_action(
		GreatProjects.toggle_player_access(gd, db, player, place_id, enabled, season_index())
	)


## Passes one season. [param mode]: "cultivate", "closed_door", "travel", or "" (time passes only).
## [param travel_share]: exact fraction of this season spent travelling (0..1) for Cap #8 interval-overlap proration;
## when negative (default), falls back to [code]focus_yield_share[/code] for full-season travel.
## [param cd_warmup]: when true during `"closed_door"` (Season 1 warm-up per time-and-turn.md Rule 7 / OQ-TT-2),
## applies `1.0x` cultivation rate and `1.0x` aging instead of `closed_door_efficiency` / Cap #7.
## Returns {tu_vi, retained_tu_vi, discarded_tu_vi, stages, points, news: [event ids], died}.
func _pass_season(mode: String, travel_share: float = -1.0, cd_warmup: bool = false) -> Dictionary:
	var sh: StatSheet = sheet()
	var out := {
		"tu_vi": 0.0,
		"retained_tu_vi": 0.0,
		"discarded_tu_vi": 0.0,
		"stages": 0,
		"points": 0,
		"news": [],
		"died": false,
	}
	var standing_before: float = (
		sect_members.standing(player.sect_id, player.id)
		if (sect_members != null and player != null and player.sect_id != "")
		else 0.0
	)
	var hit_pinnacle: bool = false
	var yield_share: float = InteractionRules.focus_yield_share(season_time_used)
	var cultivating: bool = mode == "cultivate" or mode == "closed_door"
	var use_cd_bonus: bool = (mode == "closed_door") and (not cd_warmup)
	var tech_adv: Array = CongPhap.season_tick(player, gd, sh.effective("ngo_tinh", player), cultivating, db)
	out["techniques"] = tech_adv
	if not tech_adv.is_empty():
		sh = sheet()
	if knowledge != null:  # Formula M rent before Step 2 cultivation: unpaid leases downgrade before density is read
		var rent_lines: Array = _bill_residence()
		if not rent_lines.is_empty():
			_notices.append_array(rent_lines)
			sh = sheet()
	if cultivating:
		var cur_place: Dictionary = db.get_record("places", player.location_id)
		var density: float = LandQi.effective_base_density(cur_place)
		var gain: float = (
			maxf(
				0.0,
				(
					CultivationRules
					. rate_per_season(
						player,
						gd,
						db,
						sh,
						density,
						use_cd_bonus,
						cur_place.get("qi", {}),
						player.location_id,
						LandQi.divine_mult(cur_place)
					)
					. total
				)
			)
			* yield_share
		)
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, gain)
		if bool(res.get("reached_pinnacle", false)):
			hit_pinnacle = true
		var wasted_tv: float = maxf(0.0, float(res.get("wasted", 0.0)))
		var retained_tv: float = maxf(0.0, gain - wasted_tv)
		out.tu_vi = gain
		out.retained_tu_vi = retained_tv
		out.discarded_tu_vi = wasted_tv
		out.stages = res.stages
		out.points = res.tree_points
		if (
			DaoDoTree.has_effect(player, gd, DaoDoTree.EFFECT_SUN_NEVER_SETS, sh, tree)
			and player.sun_dao_tam_realm_gained < DaoDoTree.SUN_DAO_TAM_PER_REALM_CAP
		):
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
		var cur_place_t: Dictionary = db.get_record("places", player.location_id)
		var density_t: float = LandQi.effective_base_density(cur_place_t)
		var share_t: float = clampf(travel_share, 0.0, 1.0) if travel_share >= 0.0 else yield_share
		var rate_t: float = maxf(
			0.0,
			(
				CultivationRules
				. rate_per_season(
					player,
					gd,
					db,
					sh,
					density_t,
					false,
					cur_place_t.get("qi", {}),
					player.location_id,
					LandQi.divine_mult(cur_place_t)
				)
				. total
			)
		)
		var mult_t: float = clampf(float(gd.capability(8).params.rate_mult), 0.0, 1.0)
		var raw_t: float = mult_t * share_t * rate_t
		var r8: Dictionary = CultivationRules.add_tu_vi(player, gd, raw_t)
		if bool(r8.get("reached_pinnacle", false)):
			hit_pinnacle = true
		var wasted_t: float = maxf(0.0, float(r8.get("wasted", 0.0)))
		out.tu_vi = r8.gained
		out.retained_tu_vi = maxf(0.0, float(r8.gained) - wasted_t)
		out.discarded_tu_vi = wasted_t
		out.stages = r8.stages
		out.points = r8.tree_points
		if r8.stages > 0:
			sh = sheet()
	field.grow(player, sh, 1)
	if knowledge != null:  # Formula J upkeep once a season (routed to _notices so Step 13 out.news never overwrites them)
		var home_p: Dictionary = db.get_record("places", player.home_id)
		if not home_p.get("qi", {}).is_empty():  # Cave Abode rules 6, 8, 9: the grade upkeep is paid before the works'
			_notices.append_array(CaveAbode.season(gd, db, player, home_p.qi))
		_notices.append_array(CaveAbode.fade_left(gd, db, player.id))  # rule 10: arrays left behind fade
		_notices.append_array(MapWorks.upkeep(gd, db, player))
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			_notices.append_array(GreatProjects.bill_player_own_ground_upkeep(gd, db, player))
		_sect_residence()
	var d: Dictionary = gd.attributes().derived
	player.dan_doc = maxf(player.dan_doc - maxf(0.0, CharacterRules.dan_doc_decay(player, gd, sh).total), 0.0)
	player.tam_ma = maxf(player.tam_ma - maxf(0.0, float(d.tam_ma_natural_decay)), 0.0)
	player.vitality = clampf(player.vitality + maxf(0.0, float(d.injury_recovery_frac_per_season)), 0.0, 1.0)
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var aging: float = (
		clampf(float(gd.capability(7).params.age_mult), 1e-6, 1.0) if use_cd_bonus and player.has_capability(7) else 1.0
	)
	player.age += aging / float(spy)
	_latch_player_aged_old()
	# Snapshot cycled secret realms before WorldTicker advances MapChange.season() (AC-EV-45).
	var realm_was_open: Dictionary = {}
	for p in db.all("places"):
		if p.has("cycle"):
			realm_was_open[str(p.id)] = bool(p.get("open", false))
	# S0 end-of-T auto-resolve for still-"open" Periodic Auctions via MoneyLedger.new(db, player)
	# strictly BEFORE season += 1 and WorldTicker.tick() (ADR-0014, market.md Rule 10 Ch. 2C, AC-MK-13e).
	if db != null and db.count(WorldEconomy.TABLE) > 0 and db.count(_MarketAuctions.TABLE) > 0:
		var auc_money := MoneyLedger.new(db, player)
		var auc_res: Dictionary = _MarketAuctions.auto_resolve_open_auctions(
			gd, db, auc_money, player, season_index(), seed_value, builds
		)
		for raw_ar in Array(auc_res.get("results", [])):
			if raw_ar is Dictionary:
				for raw_st in Array((raw_ar as Dictionary).get("settled_lots", [])):
					if raw_st is Dictionary and str((raw_st as Dictionary).get("winner_id", "")) == player.id:
						_record_milestone("auction_lot_won")
		for nl in Array(auc_res.get("notices", [])):
			_notices.append("  " + str(nl))
		if int(auc_res.get("resolved_count", 0)) > 0:
			sync_player()
	if step_hook.is_valid(): step_hook.call("S0_auctions", db, rng, {"year": year, "season": season, "season_index": season_index(), "mode": mode})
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
	player.cap_used.erase("10_brew")  # sanitize legacy Cap #10 split-furnace save key (time-and-turn.md Rule 11)
	var s_idx: int = season_index()
	if not player.interaction_buffs.is_empty():
		player.interaction_buffs = player.interaction_buffs.filter(
			func(b): return b is Dictionary and int((b as Dictionary).get("expires_season", 0)) > s_idx
		)
	# Talismans (#18 Rule 5d): decrement active Sealing Exhaustion once per completed season rollover
	# (outgoing cultivation already read -30% cultivation_speed_pct; Drawn applies 4/2 AFTER final tick).
	if player.sealing_exhaustion_seasons > 0:
		player.sealing_exhaustion_seasons = maxi(0, player.sealing_exhaustion_seasons - 1)
	# Step 9b (Artifact Refining #16 Rule 9, ADR-0014): out-of-combat Natal Treasure nourishment tick.
	if player.natal_item_id != "" or player.natal_attuned_this_season:
		out["natal"] = Refinery.step_natal_nourishment(gd, db, player, sheet())
	# Event Engine (#23): expire flags and clear prior-season leftovers BEFORE yearly/new-season hooks enqueue.
	if db.count("event_flags") > 0: _EventStore.expire_flags(db, s_idx)
	if event_engine != null:
		event_engine.end_of_season_cleanup(year, season)
	if year_rolled:
		_yearly()
	if event_engine != null:
		event_engine.on_season_start(player, sheet(), rng, year, season, _event_extras())
		# FP-01: authored on_season_start hook scenes, queued (drained on the next interactive action) and paced by
		# hooks.on_season_start.chance; never raised inside a closed-door retreat or Phù Bảo sealing seclusion season.
		var in_seclusion_bulk: bool = (
			mode == "closed_door"
			or (_bulk_left > 0 and str(_multi_run.get("kind", "")) == "seal_phu_bao")
			or (player != null and player.sealing_job is Dictionary)
		)
		if not in_seclusion_bulk:
			_raise_event_hook("on_season_start", {"year": year, "season": season, "queue_only": true})
		var at_pinnacle: bool = (
			bool(player.player_milestones.get(CultivationRules.PINNACLE_MILESTONE, false))
			or CultivationRules.is_capped(player, gd)
		)
		var pinnacle_unseen: bool = (
			at_pinnacle
			and not bool(player.player_milestones.get("hoa_than_pinnacle_110_hooked", false))
			and not _EventStore.has_flag(db, "world", "ov_pinnacle_hoa_than_110", s_idx)
		)
		if hit_pinnacle or pinnacle_unseen:
			if hit_pinnacle:
				out["reached_pinnacle"] = true
			_on_pinnacle_reached(mode == "closed_door")
	_roll_ratings()  # rule 13, one season late: the previous season's batch applies; this season's waits a season
	db.mark_hook_dirty(player.id)  # NPC Relationships rule 15a: the player's realm and place change often
	var bonds_before_tick: Dictionary = _player_pinned_bond_snapshot()
	var known_before_tick: Dictionary = _known_people_snapshot()
	if ticker != null:
		ticker.past_ties = past_ties
	if step_hook.is_valid(): step_hook.call("S0_pre_tick", db, rng, {"year": year, "season": season, "season_index": s_idx, "year_rolled": year_rolled, "mode": mode})
	out.news = ticker.tick(rng, year, season, step_hook)
	# Reconcile player sect release and widow status written on WorldDB during ticker.tick()
	# BEFORE quest, market, benefit processing, and sync_player().
	if player != null and db != null:
		if player.sect_id != "":
			var ps_rec: Dictionary = db.peek_record("sects", player.sect_id)
			var released_sid: String = SectPolitics.last_released_player_sect_id
			if (
				(not ps_rec.is_empty() and str(ps_rec.get("status", "active")) == "fallen")
				or (released_sid != "" and released_sid == player.sect_id)
			):
				var old_sid: String = player.sect_id
				if sect_members != null:
					sect_members.leave(player, false)
				else:
					player.sect_id = ""
					player.sect_rank = ""
				player.former_sect_id = old_sid
		var p_db_after: Dictionary = db.peek_record("people", player.id)
		if not p_db_after.is_empty():
			var db_ms: String = str(p_db_after.get("marital_status", ""))
			if db_ms != "":
				player.marital_status = db_ms
			var db_ls: String = str(p_db_after.get("late_spouse", ""))
			if db_ls != "":
				player.late_spouse = db_ls
			var db_ldl: String = str(p_db_after.get("late_dao_lu", ""))
			if db_ldl != "":
				player.late_dao_lu = db_ldl
	_check_new_pinned_bond_milestone(bonds_before_tick)
	_raise_known_death_hooks(known_before_tick)
	_MarketAuctions.reconcile_player_refunds(db, player)
	if not life_over and gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
		_notices.append_array(GreatProjects.bill_player_access_toggles(gd, db, player, s_idx, year_rolled))
	# NPC Relationships rule 15a: the hook pass wrote the player's tie rows on the World DB record
	player.tie_rows = Array(db.get_record("people", player.id).get("tie_rows", [])).duplicate(true)
	# Step 13b (Spirit Beasts & Spirit Insects #19, ADR-0014): player companions tick strictly AFTER
	# WorldTicker.tick() (which opens MoneyLedger for the season and skips player beasts pre-L67).
	if not life_over and beasts != null:
		var comp_tick: Dictionary = beasts.player_season(
			player, sheet(), {"year": year, "season": season, "colonies": colonies}
		)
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
		(
			quests
			. on_season_end(
				player,
				sheet(),
				year,
				season,
				{
					"season_idx": s_idx,
					"seed": seed_value,
					"refresh_board": true,
				}
			)
		)
	elif quest_board != null and not life_over and quest_board.has_board(player.location_id):
		quest_board.refresh_place(player.location_id, player, sheet(), seed_value, s_idx)
	# FP-72a: offer a sect war-front quest when the player's sect is actively at war.
	if not life_over and quests != null and player != null and player.sect_id != "":
		_maybe_offer_sect_war_quest()
	if _bulk_left > 0:
		_bulk_left -= 1
	_start_ratings()
	# Step 17 (ADR-0013 / time-and-turn.md AC-TT-22): rebuild StatSheet fresh before old-age death check.
	if not life_over and sect_members != null and player != null and player.sect_id != "":
		var standing_after: float = sect_members.standing(player.sect_id, player.id)
		if standing_after < standing_before:
			var enf_lines: Array = _evaluate_sect_enforcement()
			if not enf_lines.is_empty():
				_notices.append_array(enf_lines)
	sh = sheet()
	if not life_over and player.age >= maxf(CultivationRules.lifespan(player, gd, sh).total, 0.0):
		_end_life("Thọ nguyên cạn kiệt ở tuổi %d" % int(player.age))
		out.died = true
	sync_player()
	_bump_state_revision()
	return out


func _yearly() -> void:
	if player.sect_id != "":
		var sect_cfg: Dictionary = Dictionary(gd.session().get("sect", {}))
		var base_stipend: int = int(
			Dictionary(sect_cfg.get("stipend_per_year_by_realm", {})).get(gd.realm(player.realm_index).id, 0)
		)
		var canon_rank: String = SectMembers.canonical_ladder_rank(player.sect_rank)
		var rank_mult_map: Dictionary = Dictionary(sect_cfg.get("stipend_rank_mult", {}))
		var rank_mult: float = maxf(0.0, float(rank_mult_map.get(canon_rank, 1.0)))
		var stipend: int = int(roundi(float(base_stipend) * rank_mult))
		var got: int = MoneyLedger.player_take(db, player, "sect:%s" % player.sect_id, stipend, "stipend")  # paid by the treasury (Formula H)
		if got < stipend:
			var l_prov: Object = _active_l10n_provider()
			if l_prov != null and l_prov.has_method(&"t"):
				_notices.append(str(l_prov.call(&"t", "ui.summary.sect_stipend_shortfall", {"p0": got, "p1": stipend})))
			else:
				_notices.append("  Your sect's treasury could pay only %d of your %d linh thạch stipend." % [got, stipend])
		if sect_members != null:
			var contrib_map: Dictionary = Dictionary(sect_cfg.get("stipend_contribution_per_year_by_rank", {}))
			var yearly_cp: int = maxi(0, int(contrib_map.get(canon_rank, 0)))
			if yearly_cp > 0:
				var mrec: Dictionary = sect_members.record(player.sect_id, player.id)
				mrec["contribution"] = int(mrec.get("contribution", 0)) + yearly_cp
				db.put(SectMembers.TABLE, mrec)
	for l in formations.pay_upkeep(player):
		_notices.append("  " + l)
		_log("player_formation_decay", {"a": player.id})
	InteractionService.yearly_attitude_drift(gd, db, db.get_record("people", player.id))
	_raise_event_hook("on_year_start", {"year": year, "season": season, "queue_only": true})


static func _active_l10n_provider() -> Object:
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object:
			return inst as Object
	return null


static func _tr_fmt(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l_prov: Object = _active_l10n_provider()
	if l_prov != null and l_prov.has_method(&"t"):
		var tr_val: String = str(l_prov.call(&"t", key, params))
		if not tr_val.is_empty() and tr_val != key and not tr_val.begins_with("[MISSING:"):
			return tr_val
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _format_rumor_line(eid: String) -> String:
	var ev_rec: Dictionary = db.get_record("events", eid)
	var l_prov: Object = _active_l10n_provider()
	var prefix: String = "[Rumour]"
	var body: String = ""
	if l_prov != null:
		if l_prov.has_method(&"t"):
			var tr_pfx: String = str(l_prov.call(&"t", "ui.summary.rumour_prefix"))
			if not tr_pfx.is_empty() and not tr_pfx.begins_with("[MISSING:"):
				prefix = tr_pfx
		if l_prov.has_method(&"render_chronicle"):
			body = str(l_prov.call(&"render_chronicle", ev_rec))
	if body.is_empty():
		var data_v: Variant = ev_rec.get("data", {})
		var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		body = str(data_d.get("text_en", "")).strip_edges()
		if body.is_empty():
			body = str(ev_rec.get("text", ""))
	return "  %s %s" % [prefix, body]


func _news_lines(news: Array, limit: int = 3) -> Array:
	var lines: Array = _notices.duplicate()
	_notices.clear()
	for eid in news.slice(-limit):
		lines.append(_format_rumor_line(str(eid)))
	return lines


## Builds structured line metadata ({kind, text}) for news/notice lines so dev tools
## (e.g., TerminalApp._style) style rumours by kind rather than prose substrings.
func _news_line_meta(news: Array, limit: int = 3, notices_snapshot: Array = []) -> Array:
	var meta: Array = []
	for n_line in notices_snapshot:
		var ns: String = str(n_line)
		var low: String = ns.to_lower()
		var kind: String = "notice"
		if low.contains("lifespan") or low.contains("thọ nguyên"):
			kind = "lifespan"
		elif low.contains("wound") or low.contains("khí huyết") or low.contains("injured"):
			kind = "wound"
		elif (
			low.contains("warning")
			or low.contains("unpaid")
			or low.contains("shortfall")
			or low.contains("cảnh báo")
			or low.contains("tâm ma")
			or low.contains("heart demon")
		):
			kind = "warning"
		meta.append({"kind": kind, "text": ns})
	for eid in news.slice(-limit):
		meta.append({"kind": "rumor", "text": _format_rumor_line(str(eid))})
	return meta


## Computes the legacy (event_engine == null) season pulse probability using Formula A + Q1 Channel 1
## with the non-negative co_duyen_pct floor (progression-edges.md Formula F3, AC-PE-14).
func _legacy_pulse_chance(bonus: float = 0.0) -> float:
	var cfg: Dictionary = gd.event_templates().random_event_chance
	var place: Dictionary = db.get_record("places", player.location_id)
	var chance: float = float(cfg.base) + float(cfg.per_danger) * float(place.get("danger", 1)) + bonus
	var cd_left: int = (
		maxi(0, ProgressionEdges.co_duyen_limit(gd, player.realm_index) - int(co_duyen_used.get(player.realm_index, 0)))
		if edge
		else 0
	)
	if edge and CultivationRules.at_bottleneck(player, gd) and cd_left > 0:
		chance += (
			float(ProgressionEdges.config(gd).player.co_duyen_bottleneck_event_bonus)
			* maxf(0.0, 1.0 + float(sheet().total("co_duyen_pct")) / 100.0)
		)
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
			var fu_tid: String = str(fu.get("template_id", ""))
			if fu_tid == "loan_collection" and player != null and player.location_id != "":
				if str(fu_npc.get("location_id", "")) != player.location_id:
					var fu_pid: String = str(fu_npc.id)
					NpcTravelResolver.clear_travel(db, fu_pid)
					fu_npc = db.get_record("people", fu_pid)
					fu_npc["location_id"] = player.location_id
					db.mark_s2_dirty(fu_pid)
					db.mark_hook_dirty(fu_pid)
			var ctx: Dictionary = event_context()
			var raw_fu: Dictionary = templates.generate_for_npc(ctx, fu_npc, rng, fu_tid)
			if not raw_fu.is_empty():
				var norm_fu: Dictionary = validator.normalize(
					raw_fu, ctx, rng, str(raw_fu.source), {"env": templates.env_from_ctx(ctx, fu_npc)}
				)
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
	if (
		DaoDoTree.can_capability_act(player, gd, 20, sheet(), tree)
		and has_pending_event()
		and rng.randf() >= float(gd.capability(20).params.hostile_mult)
	):
		if pending_event.choices.any(func(ch): return not bool(ch.get("locked", false)) and str(ch.check.type) == "combat"):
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
				var norm_c: Dictionary = validator.normalize(
					(raw_t as Dictionary).duplicate(true),
					ctx,
					rng,
					"template:" + template_id,
					{"env": templates.env_from_ctx(ctx)}
				)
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
	var retained_total: float = 0.0
	var discarded_total: float = 0.0
	var stages: int = 0
	var points: int = 0
	var news: Array = []
	var lines: Array = []
	var done: int = 0
	_bulk_begin(n)
	for i in n:
		var r: Dictionary = _pass_season("cultivate")
		done += 1
		total += float(r.tu_vi)
		retained_total += float(r.get("retained_tu_vi", r.tu_vi))
		discarded_total += float(r.get("discarded_tu_vi", 0.0))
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
	var realm_lbl: String = gd.realm_label(player.realm_index, player.stage)
	lines.push_front(
		(
			"Tu luyện %d season(s): +%.0f tu vi%s. Now %s (%.0f / %.0f)."
			% [
				done,
				total,
				(", +%d stage(s), +%d Đạo Đồ points" % [stages, points]) if stages > 0 else "",
				realm_lbl,
				player.tu_vi,
				CultivationRules.level_requirement(player, gd)
			]
		)
	)
	var line_meta: Array = []
	var turn_events: Array = []
	for li in lines.size():
		if li == 0 and stages > 0:
			line_meta.append(
				{
					"kind": "minor_stage_up",
					"text": str(lines[li]),
					"stages_gained": stages,
					"points": points,
					"realm_index": player.realm_index,
					"stage": player.stage,
					"text_key": "ui.cultivation.minor_stage_up",
					"params": {"stages": stages, "realm_label": realm_lbl, "points": points},
				}
			)
		else:
			line_meta.append({"kind": "plain", "text": str(lines[li])})
	if stages > 0:
		var msu_ev := {
			"kind": "minor_stage_up",
			"stages_gained": stages,
			"points": points,
			"realm_index": player.realm_index,
			"stage": player.stage,
			"realm_label": realm_lbl,
		}
		turn_events.append(msu_ev)
		_events.append(msu_ev.duplicate(true))
	var at_bn: bool = CultivationRules.at_bottleneck(player, gd)
	if at_bn:
		var bn_text: String = (
			"  Bình cảnh! Further tu vi is wasted. Use 'breakthrough' (a %s helps greatly)."
			% str(gd.realm(player.realm_index + 1).entry_requirement.item_tag)
		)
		lines.insert(1, bn_text)
		line_meta.insert(1, {"kind": "bottleneck", "text": bn_text})
	var notices_snap: Array = _notices.duplicate()
	var news_out: Array = _news_lines(news)
	lines.append_array(news_out)
	line_meta.append_array(_news_line_meta(news, 3, notices_snap))
	if life_over:
		var dlines: Array = death_lines()
		var dkind: String = "lifespan" if str(player.death_cause).contains("Thọ nguyên") else "failure"
		lines.append_array(dlines)
		for dl in dlines:
			line_meta.append({"kind": dkind, "text": str(dl)})
	return {
		"ok": true,
		"died": life_over,
		"bottleneck": at_bn,
		"tu_vi": total,
		"retained_tu_vi": retained_total,
		"discarded_tu_vi": discarded_total,
		"stages_gained": stages,
		"events": turn_events,
		"lines": lines,
		"line_meta": line_meta,
	}


## Bế quan for whole years: more efficient (after Season-1 warm-up), shares unified entry validation
## & opt-in wake stops with stepped `multi_begin("closed_door")`, stops cleanly on bottleneck or alerts,
## and reports retained vs discarded tu vi separately (Council P0-6, Codex #06, GP03, WB-P2-06).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func closed_door(years: int) -> Dictionary:
	var v: Dictionary = _MultiRunner.validate_retreat_entry(self, {"allow_at_bottleneck": false})
	if not bool(v.ok):
		return v
	var y: int = clampi(years, 1, int(gd.session().closed_door.max_years))
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var total: float = 0.0
	var retained_total: float = 0.0
	var discarded_total: float = 0.0
	var stages: int = 0
	var news: Array = []
	var seasons: int = y * spy
	var done: int = 0
	var auto_stops: Array = []
	var stop_reason: String = ""
	var wake_detail: Dictionary = {}
	_bulk_begin(seasons)
	_MultiRunner._init_multi_run(
		self,
		"closed_door",
		seasons,
		0,
		false,
		{
			"years": y,
			"start_age": player.age,
			"suppress_bottleneck_stop": false,
		}
	)
	for i in seasons:
		var r: Dictionary = _pass_season("closed_door", -1.0, i == 0)
		done += 1
		total += float(r.tu_vi)
		retained_total += float(r.get("retained_tu_vi", r.tu_vi))
		discarded_total += float(r.get("discarded_tu_vi", 0.0))
		stages += r.stages
		news.append_array(r.news)
		_multi_run["elapsed_seasons"] = done
		_multi_run["total_tu_vi"] = total
		_multi_run["retained_tu_vi"] = retained_total
		_multi_run["discarded_tu_vi"] = discarded_total
		if r.died or life_over or not player.alive:
			stop_reason = "death"
			break
		var c_stops: Array = Array(r.get("closed_door_stops", []))
		if not c_stops.is_empty():
			auto_stops = c_stops
			stop_reason = "companion_alert"
			break
		if CultivationRules.at_bottleneck(player, gd):
			stop_reason = "bottleneck"
			break
		if (
			has_pending_event()
			or has_pending_mercy()
			or not pending_perk_offer.is_empty()
			or has_pending_way_glimpse()
		):
			stop_reason = "blocking_event"
			break
		if done < seasons:
			var wchk: Dictionary = _MultiRunner._check_opt_in_wake_stops(self, {})
			var w_rsn: String = str(wchk.get("stop_reason", ""))
			if w_rsn != "":
				stop_reason = w_rsn
				wake_detail = Dictionary(wchk.get("wake_detail", {})).duplicate(true)
				break
	var cd_realm_lbl: String = gd.realm_label(player.realm_index, player.stage)
	var lines: Array = [
		(
			"Bế quan %.1f năm: +%.0f tu vi (x%s efficiency)%s. Now %s, age %d."
			% [
				float(done) / float(spy),
				retained_total,
				str(gd.cultivation_rules().closed_door_efficiency),
				(", +%d stage(s)" % stages) if stages > 0 else "",
				cd_realm_lbl,
				int(player.age)
			]
		)
	]
	var cd_line_meta: Array = [
		{
			"kind": "minor_stage_up" if stages > 0 else "plain",
			"text": str(lines[0]),
			"stages_gained": stages,
			"realm_index": player.realm_index,
			"stage": player.stage,
		}
	]
	var cd_events: Array = []
	if stages > 0:
		var cd_msu := {
			"kind": "minor_stage_up",
			"stages_gained": stages,
			"realm_index": player.realm_index,
			"stage": player.stage,
			"realm_label": cd_realm_lbl,
		}
		cd_events.append(cd_msu)
		_events.append(cd_msu.duplicate(true))
	if not auto_stops.is_empty():
		var cs_line: String = "  Seclusion paused early (%d companion alert(s))." % auto_stops.size()
		lines.append(cs_line)
		cd_line_meta.append({"kind": "warning", "text": cs_line})
	var hit_bn: bool = CultivationRules.at_bottleneck(player, gd)
	if hit_bn:
		var bn_cd: String = (
			"  Seclusion stopped at bình cảnh (%.0f retained, %.0f discarded tu vi)." % [retained_total, discarded_total]
		)
		lines.append(bn_cd)
		cd_line_meta.append({"kind": "bottleneck", "text": bn_cd})
	elif stop_reason != "" and stop_reason != "death" and stop_reason != "companion_alert":
		if stop_reason == "heart_demon":
			var hd_wrap := {"wake_detail": wake_detail}
			var hd_lines: Array = []
			_MultiRunner._maybe_fire_heart_demon_intrusion(self, hd_wrap, hd_lines)
			wake_detail = Dictionary(hd_wrap.get("wake_detail", wake_detail))
			for hl in hd_lines:
				lines.append(str(hl))
				cd_line_meta.append({"kind": "warning", "text": str(hl), "text_key": "ui.seclusion.wake_heart_demon"})
		var pause_cd: String = "  Seclusion paused early (%s) after %d season(s)." % [stop_reason, done]
		lines.append(pause_cd)
		cd_line_meta.append({"kind": "warning", "text": pause_cd})
	var world_line: String = "  %d things happened in the world while you were secluded; 'news' shows them." % news.size()
	lines.append(world_line)
	cd_line_meta.append({"kind": "plain", "text": world_line})
	var notices_cd: Array = _notices.duplicate()
	lines.append_array(_news_lines(news))
	cd_line_meta.append_array(_news_line_meta(news, 3, notices_cd))
	var em_fired: bool = false
	if not life_over and done >= _MultiRunner.post_seclusion_emergence_min_seasons(gd):
		var em_res: Dictionary = _MultiRunner.maybe_trigger_post_seclusion_emergence(self, done, lines)
		em_fired = bool(em_res.get("fired", false)) or not Dictionary(em_res.get("event", {})).is_empty()
	_release_transient_multi_run(false)
	if life_over:
		var dl_cd: Array = death_lines()
		var dk_cd: String = "lifespan" if str(player.death_cause).contains("Thọ nguyên") else "failure"
		lines.append_array(dl_cd)
		for dl in dl_cd:
			cd_line_meta.append({"kind": dk_cd, "text": str(dl)})
	var out_cd := {
		"ok": true,
		"lines": lines,
		"line_meta": cd_line_meta,
		"events": cd_events,
		"seasons_done": done,
		"stages_gained": stages,
		"bottleneck": hit_bn,
		"stop_reason": stop_reason,
		"auto_stopped": not auto_stops.is_empty() or stop_reason != "",
		"auto_stops": auto_stops,
		"tu_vi": total,
		"retained_tu_vi": retained_total,
		"discarded_tu_vi": discarded_total,
		"emergence_fired": em_fired,
	}
	if not wake_detail.is_empty():
		out_cd["wake_detail"] = wake_detail
	return out_cd


## Tĩnh Tâm Điều Tức (Heart-Demon Quieting Meditation, `T1-05`): spends 1 full season gaining `0 tu_vi`
## while actively purging `6..10` Heart Demon (`tam_ma`), scaled by `dao_tam` and abode sanctuary quality.
## Config-driven via `session_actions.json` -> `meditate_heart_demon` with safe defaults.
## Action. Returns {ok, tam_ma_before, tam_ma_after, tam_ma_reduced, tu_vi, seasons_spent, lines, line_meta, events};
## a frontend calls it through run() (ADR-0006).
func meditate_heart_demon() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _fail(
			str(blk.get("reason", "Locked while a blocking decision is waiting.")),
			str(blk.get("kind", "event")),
			{"code": "look_only_lock"}
		)
	if not is_safe_seclusion_location():
		return _fail(
			"You cannot meditate to quiet your heart demon here; return to your home, a settled town/city, or your sect seat.",
			"unsafe_seclusion_location",
			{"code": "unsafe_seclusion_location", "text_key": "ui.cultivation.err_meditate_unsafe_location", "params": {}}
		)
	var mcfg: Dictionary = Dictionary(gd.session().get("meditate_heart_demon", {}))
	var base_red: float = maxf(0.0, float(mcfg.get("base_reduction", 6.0)))
	var max_red: float = maxf(base_red, float(mcfg.get("max_reduction", 10.0)))
	var sh: StatSheet = sheet()
	var dt_eff: float = maxf(0.0, sh.effective("dao_tam", player))
	var dt_bonus: float = clampf(dt_eff / 100.0, 0.0, 1.0) * 2.5
	var abode_bonus: float = 0.0
	if player.location_id != "" and player.location_id == player.home_id:
		var home_p: Dictionary = db.peek_record("places", player.home_id)
		var home_qi: Dictionary = Dictionary(home_p.get("qi", {}))
		var home_rec: Dictionary = CaveAbode.home_rec(home_qi, player.id)
		var grade: int = CaveAbode.grade_of(home_rec)
		abode_bonus = 0.75 + clampf(float(grade) * 0.25, 0.0, 0.75)
	var target_red: float = clampf(base_red + dt_bonus + abode_bonus, base_red, max_red)
	var before_tm: float = float(player.tam_ma)
	player.tam_ma = maxf(0.0, before_tm - target_red)
	var active_reduced: float = before_tm - float(player.tam_ma)
	var p: Dictionary = _pass_season("")
	var after_tm: float = float(player.tam_ma)
	var total_reduced: float = maxf(0.0, before_tm - after_tm)
	var med_line: String = (
		"Tĩnh Tâm Điều Tức: you quiet your spirit for a season (tâm ma -%.1f, now %.1f; +0 tu vi)."
		% [total_reduced, after_tm]
	)
	var lines: Array = [med_line]
	var line_meta: Array = [
		{
			"kind": "notice",
			"text": med_line,
			"text_key": "ui.cultivation.meditate_heart_demon",
			"params": {
				"reduced": snappedf(total_reduced, 0.1),
				"tam_ma": snappedf(after_tm, 0.1),
			},
		}
	]
	var notices_snap: Array = _notices.duplicate()
	lines.append_array(_news_lines(p.news))
	line_meta.append_array(_news_line_meta(p.news, 3, notices_snap))
	if bool(p.died) or life_over:
		var dl_m: Array = death_lines()
		var dk_m: String = "lifespan" if str(player.death_cause).contains("Thọ nguyên") else "failure"
		lines.append_array(dl_m)
		for dl in dl_m:
			line_meta.append({"kind": dk_m, "text": str(dl)})
	var ev := {
		"kind": "meditate_heart_demon",
		"tam_ma_before": before_tm,
		"tam_ma_after": after_tm,
		"tam_ma_reduced": total_reduced,
		"active_reduction": active_reduced,
	}
	_events.append(ev.duplicate(true))
	return {
		"ok": true,
		"tu_vi": 0.0,
		"seasons_spent": 1,
		"tam_ma_before": before_tm,
		"tam_ma_after": after_tm,
		"tam_ma_reduced": total_reduced,
		"active_reduction": active_reduced,
		"died": bool(p.died) or life_over,
		"events": [ev],
		"lines": lines,
		"line_meta": line_meta,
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
	var client: String = (
		"sect:%s" % sect.id
		if not sect.is_empty() and sect.hq_place_id == player.location_id
		else "pool:%s" % MoneyLedger.market_sect_of(db, player.location_id)
	)
	var asked: int = earned
	earned = MoneyLedger.player_take(db, player, client, earned, "player_mission")
	var main_line: String = "%s: +%d linh thạch (now %d)." % [kind, earned, player.linh_thach]
	var lines: Array = [main_line]
	var line_meta: Array = [{"kind": "plain", "text": main_line}]
	var mission_events: Array = []
	if earned < asked:
		var short_line: String = "  The client could pay only %d of the %d agreed." % [earned, asked]
		lines.append(short_line)
		line_meta.append(
			{
				"kind": "warning",
				"text": short_line,
				"text_key": "ui.mission.client_shortfall",
				"params": {"earned": earned, "asked": asked},
			}
		)
	if not sect.is_empty() and sect.hq_place_id == player.location_id:
		# Sects rule 25, F10, F12: contribution and standing with the sect
		var rw: Dictionary = sect_members.mission_reward(player, earned)
		var rw_line: String = (
			"  +%d contribution (now %d), standing %+.1f (now %.0f)."
			% [
				int(rw.contribution),
				sect_members.contribution(sect.id, player.id),
				float(rw.standing),
				sect_members.standing(sect.id, player.id)
			]
		)
		lines.append(rw_line)
		line_meta.append({"kind": "plain", "text": rw_line})
	var wounded: bool = false
	if rng.randf() < float(cfg.injury_chance):
		wounded = true
		var loss_pct: int = int(cfg.injury_khi_huyet_loss_pct)
		player.vitality = maxf(player.vitality - float(loss_pct) / 100.0, 0.05)
		var wound_line: String = "  You were wounded: khí huyết -%d%%." % loss_pct
		lines.append(wound_line)
		line_meta.append(
			{
				"kind": "wound",
				"text": wound_line,
				"loss_pct": loss_pct,
				"text_key": "ui.mission.wounded",
				"params": {"loss_pct": loss_pct},
			}
		)
		var w_ev := {"kind": "wound", "source": "mission", "loss_pct": loss_pct}
		mission_events.append(w_ev)
		_events.append(w_ev.duplicate(true))
	var r: Dictionary = _pass_season("")
	var notices_m: Array = _notices.duplicate()
	lines.append_array(_news_lines(r.news))
	line_meta.append_array(_news_line_meta(r.news, 3, notices_m))
	if not r.died:
		var ev_m: Array = _maybe_event(0.0, "mission")
		lines.append_array(ev_m)
		for el in ev_m:
			line_meta.append({"kind": "event", "text": str(el)})
	else:
		var dl_m2: Array = death_lines()
		var dk_m2: String = "lifespan" if str(player.death_cause).contains("Thọ nguyên") else "failure"
		lines.append_array(dl_m2)
		for dl in dl_m2:
			line_meta.append({"kind": dk_m2, "text": str(dl)})
	return {
		"ok": true,
		"wounded": wounded,
		"events": mission_events,
		"lines": lines,
		"line_meta": line_meta,
	}


## Explore the current place for a season: small finds, lost treasures, likely events.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func explore() -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var cfg: Dictionary = gd.session().explore
	var place: Dictionary = db.get_record("places", player.location_id)
	if place.has("cycle"):  # Travel & Map rule 26: a secret realm on a cycle is entered only while open
		var st: Dictionary = MapChange.realm_state(
			place, MapChange.abs_season(year, season), str(db.get_record("world", "w_meta").get("seed", ""))
		)
		if not bool(st.open):
			return {
				"ok": false,
				"lines": ["The gate of %s is sealed. It opens in %d season(s)." % [place.name, int(st.next_open_in)]]
			}
	var b: Dictionary = EventContext.budget(player, gd, sheet())
	var yield_share_e: float = InteractionRules.focus_yield_share(season_time_used)
	var found: int = int(
		roundf(RngUtils.range_f(rng, cfg.loot_linh_thach_frac) * float(b.linh_thach_max) * yield_share_e)
	)
	# Formula K: found money is drawn from the lost stash of the market here (fed by a share of every mine)
	found = MoneyLedger.player_take(
		db, player, "stash:%s" % MoneyLedger.market_sect_of(db, player.location_id), found, "found"
	)
	var lines: Array = ["You explore %s for a season and find %d linh thạch." % [place.name, found]]
	if rng.randf() < float(cfg.get("material_find_chance", 0.0)):
		var m: Dictionary = items.random_material(rng, int(b.get("material_rarity_max", 1)))
		m["qty"] = rng.randi_range(1, int(cfg.get("material_qty_max", 1)))
		m["owner_id"] = player.id
		var mid: String = market.add_or_merge(player, m)
		lines.append("  You also gather %s." % items.describe(db.get_record("items", mid)))
	for lost in db.items_of(place.id):
		var sh: StatSheet = sheet()
		var chance: float = (
			resolver
			. stat_check_chance(player, sh, str(cfg.lost_item_check.stat), float(cfg.lost_item_check.difficulty))
			. total
		)
		if rng.randf() < chance:
			db.set_owner(lost, player.id)
			lost.erase("lost")
			lost.erase("lost_since")
			_log("player_found_lost", {"a": player.id, "item": lost.id, "place": place.id})
			lines.append(
				(
					"  !!! You sense a hidden aura and unearth %s, lost here long ago. [%s]"
					% [items.describe(lost), lost.id]
				)
			)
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


func _resolve_place_id(dest_id: String) -> String:
	if db.has_record("places", dest_id):
		return dest_id
	var named: Array = db.find("places", func(p): return str(p.name) == dest_id)
	return str(named[0].id) if not named.is_empty() else ""


func _finish_arrival(dest_id: String, dest: Dictionary, last_share: float, show_pct: bool, lines: Array) -> void:
	var left: float = 1.0 - last_share
	if left > 0.0 and not CultivationRules.at_bottleneck(player, gd):
		var eta: float = Travel.arrival_cultivation_efficiency(gd, db, dest_id)
		var rate: float = maxf(
			0.0,
			(
				CultivationRules
				. rate_per_season(
					player,
					gd,
					db,
					sheet(),
					LandQi.effective_base_density(dest),
					false,
					dest.get("qi", {}),
					dest_id,
					LandQi.divine_mult(dest)
				)
				. total
			)
		)
		var res: Dictionary = CultivationRules.add_tu_vi(player, gd, rate * left * eta)
		lines.append(
			(
				(
					"The rest of the season (%d%%) you cultivate there: +%.1f tu vi."
					% [int(round(left * 100.0)), float(res.gained)]
				)
				if show_pct
				else ("The rest of the season you cultivate there: +%.1f tu vi." % float(res.gained))
			)
		)
		if bool(res.get("reached_pinnacle", false)):
			lines.append_array(_on_pinnacle_reached(false))
	sync_player()
	if market != null:
		_ensure_market_and_pavilion(dest_id)
	if quests != null:
		for qa in quests.on_arrive_place(player, dest_id, year, season, {"season_idx": season_index()}):
			if qa is Dictionary and bool((qa as Dictionary).get("ok", false)):
				var qrec: Dictionary = Dictionary((qa as Dictionary).get("quest", {}))
				lines.append("  Quest stage completed: %s." % str(qrec.get("name", qrec.get("id", ""))))
		quests.on_reach(player, sheet(), year, season, {"season_idx": season_index()})
	if quest_board != null and quest_board.has_board(dest_id):
		quest_board.refresh_place(dest_id, player, sheet(), seed_value, season_index())


## Pure-peek preview of a travel route to [param dest_id] (place id or name) by [param how]
## (`"ground"`, `"flight"`, or `"teleport"`) with optional departure talisman toggles
## `{use_suc_dia: bool, use_an_than: bool}`. When [param talisman_opts] is null, reads current
## transient travel toggles (default both OFF). Never mutates WorldDB or rng (`ADR-0002`, `ADR-0006`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_travel(
	dest_id: String, how: String = "ground", talisman_opts: Variant = null, safe_roads: bool = false
) -> Dictionary:
	if db == null or player == null:
		return {"ok": false, "code": "no_game", "reason": "No game in progress."}
	var target_id: String = _resolve_place_id(dest_id)
	if target_id == "":
		return {"ok": false, "code": "unknown_place", "reason": "No place '%s'." % dest_id}
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	if not eff_opts.has("current_abs_season"):
		eff_opts["current_abs_season"] = season_index()
	if safe_roads:
		eff_opts["safe_roads"] = true
	return Travel.preview(gd, db, player, sheet(), target_id, how, eff_opts)


## Travel to a linked place. Takes the link's seasons (faster with travel_speed_pct).
## Travels to [param dest_id] (a place id or name), any reachable place, by the quickest way (Travel & Map rules
## 9-13, Formulas D-E; Talismans #18 Rule 5c & F7; user decision 2026-11-20). On the continent the trip is a tile path:
## roads, rivers by boat, sea lanes and the wilderness, or flight when [param how] is "flight" (Foundation Establishment
## and up); in an old generated world it follows the links. Optional [param talisman_opts] (`{use_suc_dia, use_an_than}`,
## default both false) applies `suc_dia` piecewise FIRST then `an_than` hazard scaling SECOND and rolls departure `p_keep`
## in fixed order `(1) suc_dia -> (2) an_than`. Pass [param safe_roads] == true (or `talisman_opts.safe_roads`) to prefer
## lower-hazard routes. A trip of T seasons spends ceil(T) seasons and the rest of the last season
## cultivates at the destination; each season of the trip may draw one encounter (Formula E).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func travel(
	dest_id: String, how: String = "ground", talisman_opts: Variant = null, safe_roads: bool = false
) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _fail(
			str(blk.get("reason", "Locked while a blocking decision is waiting.")),
			str(blk.get("kind", "event")),
			{"code": "look_only_lock"}
		)
	var here: Dictionary = db.get_record("places", player.location_id)
	var resolved_dest: String = _resolve_place_id(dest_id)
	if resolved_dest == "":
		return _fail("No place '%s'. Use 'map' to see roads." % dest_id)
	dest_id = resolved_dest
	if dest_id == player.location_id:
		return _fail("You are already at %s." % here.name)
	if knowledge != null and not knowledge.knows_place(dest_id) and not _map_clue_for(dest_id):
		return _fail("You have not heard of such a place.")
	var sh: StatSheet = sheet()
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	if not eff_opts.has("current_abs_season"):
		eff_opts["current_abs_season"] = season_index()
	if safe_roads:
		eff_opts["safe_roads"] = true
	var plan: Dictionary = Travel.plan(gd, db, player, sh, dest_id, how, eff_opts)
	if not bool(plan.ok):
		return _fail(
			str(plan.get("reason", "Cannot travel.")), str(plan.get("reason", "")), {"code": str(plan.get("code", ""))}
		)
	var dep_tal: Dictionary = Travel.commit_departure_talismans(
		gd, db, player, sh, rng, bool(plan.get("use_suc_dia", false)), bool(plan.get("use_an_than", false))
	)
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	var dest: Dictionary = db.get_record("places", dest_id)
	var stretches: Array = Array(plan.get("stretches", []))
	var path_tiles: Array = Array(plan.get("path_tiles", []))
	var flown: float = float(plan.get("flown", 0.0))
	if str(plan.get("route_kind", "")) == "links":
		for pid in Array(plan.get("route_path", [])):
			if not player.visited.has(pid):
				player.visited.append(pid)
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_eff: float = maxf(0.0, float(plan.seasons)) + used_before
	var split: Dictionary = Travel.split(t_eff)
	var seasons: int = int(split.seasons)
	var news: Array = []
	var died: bool = false
	var encounter: Dictionary = {}
	var comp_guard_tr: Dictionary = Ties.companion_travel_guard(db, player.id)
	var comp_hazard_mult: float = clampf(float(comp_guard_tr.get("hazard_mult", 1.0)), 0.1, 1.0)
	_bulk_begin(seasons)
	for i in seasons:
		var r: Dictionary = _pass_season("travel", maxf(0.0, minf(float(i + 1), t_eff) - maxf(float(i), used_before)))
		news.append_array(r.news)
		if r.died:
			died = true
			break
		if encounter.is_empty() and i < stretches.size():
			var stretch_chance: float = clampf(float(stretches[i].chance) * comp_hazard_mult, 0.0, 1.0)
			if rng.randf() < stretch_chance:
				encounter = stretches[i]
	_bulk_end()
	if died:
		return {"ok": true, "lines": ["You die on the road."] + death_lines()}
	player.location_id = dest_id
	if not player.visited.has(dest_id):
		player.visited.append(dest_id)
	Travel.relocate_owned_beasts(db, player)
	var moved_companions: Array = Ties.sync_companions_to_location(db, player.id, dest_id)
	var lines: Array = Array(dep_tal.get("lines", [])).duplicate()
	var line_meta: Array = lines.map(func(bl): return {"kind": "plain", "text": str(bl)})
	var arr_line: String = (
		"You travel %.2f season(s) (%s) and arrive at %s; %d season(s) pass."
		% [t_eff, str(plan.get("hops", "")), dest.name, seasons]
	)
	lines.append(arr_line)
	line_meta.append({"kind": "plain", "text": arr_line})
	if knowledge != null:
		knowledge.signposts(db, dest_id)
	if knowledge != null and not path_tiles.is_empty():
		var sh_travel: StatSheet = sheet()
		var ds: float = CharacterRules.than_thuc(player, gd, sh_travel).total
		var seen: Array = knowledge.reveal_path(db, path_tiles, MapKnowledge.sight_radius(gd, ds))
		if not seen.is_empty():
			lines.append("You see %d place(s) you did not know along the way." % seen.size())
		var found_before: int = knowledge.found.size()
		lines.append_array(
			Discovery.check_path(
				gd,
				db,
				knowledge,
				rng,
				player,
				ds,
				path_tiles,
				how == "flight",
				year,
				season,
				float(sh_travel.total("co_duyen_pct"))
			)
		)
		_codex_note_knowledge_secrets()
		if knowledge.found.size() > found_before:
			lines.append_array(_raise_event_hook("on_discover", {"place_id": dest_id}))
	if str(dest.get("slot", "")) != "":
		_codex_note(Codex.BOOK_SECRETS, str(dest.slot), CodexStore.LEVEL_KNOWN)
	if flown > 0.0:
		lines.append(
			(
				"You land with %d%% of your linh lực (Formula D flight drain)."
				% int(round(float(plan.get("flight_pool_arrive", 1.0)) * 100.0))
			)
		)
	_finish_arrival(dest_id, dest, float(split.last_share), true, lines)
	var ambush_preset: String = "safe_roads" if safe_roads else ""
	var arrival_social: Dictionary = _handle_arrival_social_events(dest_id, dest, ambush_preset, lines, line_meta)
	var feud_ambush: Dictionary = Dictionary(arrival_social.get("feud_ambush", {}))
	var gratitude_aid: Dictionary = Dictionary(arrival_social.get("gratitude_aid", {}))
	lines.append_array(_news_lines(news))
	if not has_pending_event():
		if not encounter.is_empty():
			lines.append_array(_road_encounter(encounter))
		else:
			var arr_ev: Array = _raise_event_hook("on_arrive", {"place_id": dest_id})
			lines.append_array(arr_ev if not arr_ev.is_empty() else _maybe_event(0.0, "travel"))
	return {
		"ok": true,
		"lines": lines,
		"line_meta": line_meta,
		"plan": plan,
		"departure_talismans": dep_tal,
		"companions_moved": moved_companions,
		"feud_ambush": feud_ambush,
		"gratitude_aid": gratitude_aid,
	}


## Evaluates regional gratitude aid and blood-feud vendetta ambush upon travel/teleport arrival
## (`Swarm Q3a`, `Codex NEW-P2-09`). Undetected ambushes schedule a deterministic 2-choice Ambush encounter
## (Stand & Fight via Ambush Preset / Slip Away) through the existing pending-event flow; Alarm/guard-detected
## ambushes resolve as rewarding foiled-intrusion notices.
func _handle_arrival_social_events(
	dest_id: String, dest: Dictionary, ambush_preset: String, lines: Array, line_meta: Array
) -> Dictionary:
	var place_name: String = str(dest.get("name", dest_id))
	var now_s: int = season_index()
	var gratitude_aid: Dictionary = Ties.evaluate_gratitude_aid(gd, db, player, dest_id, now_s)
	if bool(gratitude_aid.get("triggered", false)):
		var g_line: String = str(
			gratitude_aid.get(
				"line",
				"%s sends word out of gratitude, warning you of local dangers." % str(gratitude_aid.get("helper_name", ""))
			)
		)
		lines.append(g_line)
		line_meta.append(
			{
				"kind": "notice",
				"text": g_line,
				"text_key": "ui.ties.gratitude_aid",
				"params": {
					"helper": str(gratitude_aid.get("helper_name", "")),
					"place": place_name,
				},
			}
		)
		_events.append(
			{
				"kind": "gratitude_aid",
				"helper_id": str(gratitude_aid.get("helper_id", "")),
				"helper_name": str(gratitude_aid.get("helper_name", "")),
				"place_id": dest_id,
			}
		)
		sync_player()
	var feud_ambush: Dictionary = Ties.evaluate_feud_vendetta_ambush(
		gd, db, player, dest_id, null, now_s, {"ambush_preset": ambush_preset, "commit_cooldown": false}, false
	)
	if bool(feud_ambush.get("triggered", false)):
		var avenger_id: String = str(feud_ambush.get("avenger_id", ""))
		var avenger_name: String = str(feud_ambush.get("avenger_name", avenger_id))
		var detected: bool = bool(feud_ambush.get("detected_early", false))
		var amb_line: String = (
			_tr_fmt(
				"ui.ties.feud_vendetta_foiled",
				"Your wards and vigilance expose {avenger}'s ambush at {place} before they can strike!",
				{"avenger": avenger_name, "place": place_name}
			)
			if detected
			else _tr_fmt(
				"ui.ties.feud_vendetta_ambush",
				"{avenger} tracks you down in {place} to settle a blood feud!",
				{"avenger": avenger_name, "place": place_name}
			)
		)
		lines.append(amb_line)
		line_meta.append(
			{
				"kind": "notice" if detected else "warning",
				"text": amb_line,
				"text_key": "ui.ties.feud_vendetta_foiled" if detected else "ui.ties.feud_vendetta_ambush",
				"params": {
					"avenger": avenger_name,
					"place": place_name,
					"detected_early": detected,
				},
			}
		)
		var encounter_scheduled: bool = false
		if not detected and avenger_id != "" and not has_pending_event() and not has_pending_mercy():
			var av_rec: Dictionary = db.peek_record("people", avenger_id)
			var av_th: float = float(Dictionary(av_rec.get("thien_phu", {})).get("than_hon", 45.0))
			var slip_diff: float = clampf(av_th + 10.0, 25.0, 140.0)
			var amb_params := {"avenger": avenger_name, "place": place_name}
			var amb_ev := {
				"id": "feud_vendetta_ambush:%s:%s:%d" % [avenger_id, dest_id, now_s],
				"template_id": "feud_vendetta_ambush",
				"source": "ties_vendetta",
				"source_domain": "relationships",
				"subs": amb_params,
				"title": _tr_fmt("ui.ties.ambush_title", "Blood-Feud Ambush: {avenger}", amb_params),
				"text": _tr_fmt(
					"ui.ties.ambush_text",
					"{avenger} springs out in {place} to settle your blood feud! Your Ambush Preset snaps into place as killing intent closes in.",
					amb_params
				),
				"situation": "ambush",
				"place_id": dest_id,
				"npc_id": avenger_id,
				"choices": [
					{
						"label": _tr_fmt("ui.ties.ambush_choice_fight", "Stand & Fight (Ambush Preset)"),
						"label_key": "ui.ties.ambush_choice_fight",
						"check": {
							"type": "combat",
							"enemy": avenger_id,
							"situation": "ambush",
							"mercy_allowed": true,
						},
						"success": {
							"text": _tr_fmt(
								"ui.ties.ambush_fight_success",
								"You repel {avenger}'s ambush in {place} and seize the upper hand.",
								amb_params
							),
							"effects": [],
						},
						"failure": {
							"text": _tr_fmt(
								"ui.ties.ambush_fight_failure",
								"{avenger} wounds you in the sudden clash before slipping into the shadows.",
								amb_params
							),
							"effects": [{"type": "khi_huyet_loss_pct", "amount": 15.0}],
						},
					},
					{
						"label": _tr_fmt("ui.ties.ambush_choice_flee", "Slip Away"),
						"label_key": "ui.ties.ambush_choice_flee",
						"check": {
							"type": "stat",
							"stat": "than_hon",
							"difficulty": slip_diff,
							"evade": true,
						},
						"success": {
							"text": _tr_fmt(
								"ui.ties.ambush_flee_success",
								"You weave out of {avenger}'s killing arc and vanish into {place}.",
								amb_params
							),
							"effects": [],
						},
						"failure": {
							"text": _tr_fmt(
								"ui.ties.ambush_flee_failure",
								"{avenger} grazes your flank as you tear free from the ambush.",
								amb_params
							),
							"effects": [{"type": "khi_huyet_loss_pct", "amount": 12.0}],
						},
					},
				],
			}
			var ev_lines: Array = _activate_engine_event(
				amb_ev,
				{"hook": "feud_vendetta_ambush", "avenger_id": avenger_id, "place_id": dest_id}
			)
			if not ev_lines.is_empty():
				encounter_scheduled = true
				lines.append_array(ev_lines)
		var should_commit_cd: bool = detected or encounter_scheduled
		if should_commit_cd:
			Ties.commit_vendetta_ambush_cooldown(player, now_s)
		feud_ambush["encounter_scheduled"] = encounter_scheduled
		feud_ambush["cooldown_committed"] = should_commit_cd
		_events.append(
			{
				"kind": "feud_vendetta_ambush",
				"avenger_id": avenger_id,
				"avenger_name": avenger_name,
				"place_id": dest_id,
				"detected_early": detected,
				"alarm_protected": bool(feud_ambush.get("alarm_protected", false)),
				"companion_guarded": bool(feud_ambush.get("companion_guarded", false)),
				"encounter_scheduled": encounter_scheduled,
			}
		)
		sync_player()
	return {"gratitude_aid": gratitude_aid, "feud_ambush": feud_ambush}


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
		var r_res: Dictionary = (
			event_engine
			. raise_hook(
				"on_travel_stretch",
				player,
				sheet(),
				rng,
				_event_extras(
					{
						"biome": biome,
						"travel_mode": str(st.mode),
						"danger": int(st.danger),
						"place_type": ptype,
						"chance_override": 1.0,
					}
				)
			)
		)
		var ev: Dictionary = Dictionary(r_res.get("event", {})) if bool(r_res.get("ok", false)) else {}
		if ev.is_empty():
			return []
		_activate_engine_event(ev, {"on_the_road": st, "hook": "on_travel_stretch"})
		return [
			"",
			(
				"*** ON THE ROAD (%s, danger %d): %s ***  (type 'event' to read, 'choose <n>' to act)"
				% [str(st.mode), int(st.danger), str(pending_event.get("title", ""))]
			)
		]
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
	var q: float = minf(
		float(hg.get("q_max", 0.5)),
		float(hg.get("q_base", 0.15)) * LandQi.effective_base_density(place) * (1.0 - float(hg.get("access_default", 0.5)))
	)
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
		item["origin_market"] = WorldEconomy.market_of_region(
			db, db.get_record("regions", str(place.get("region_id", "")))
		)  # Formula G: gathered here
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
		return {"ok": false, "code": "no_knowledge", "reason": "no_knowledge", "lines": ["There is nothing hidden to search for in this world."]}
	var place: Dictionary = db.get_record("places", player.location_id)
	var region_id: String = str(place.get("region_id", ""))
	if not Discovery.has_searchable_clues_in_region(db, knowledge, region_id):
		return _fail(
			"You hold no active searchable clues in this region; gather or corroborate rumours first.",
			"no_searchable_clues",
			{"code": "no_searchable_clues", "region_id": region_id}
		)
	var sh_search: StatSheet = sheet()
	var ds: float = CharacterRules.than_thuc(player, gd, sh_search).total
	var f: float = Travel.speed_factor(gd, sh_search.total("travel_speed_pct"))
	var cd_pct_search: float = float(sh_search.total("co_duyen_pct"))
	var found_before_s: int = knowledge.found.size()
	var res: Dictionary = Discovery.search(
		gd, db, knowledge, rng, player, ds, f, region_id, year, season, cd_pct_search
	)
	_codex_note_knowledge_secrets()
	var lines: Array = [
		"You spend a season searching the wilds of %s." % db.get_record("regions", region_id).get("name", "")
	]
	lines.append_array(res.lines)
	var r: Dictionary = _pass_season("")
	lines.append_array(_news_lines(r.news))
	if r.died:
		return {"ok": true, "lines": lines + death_lines()}
	if knowledge.found.size() > found_before_s or not Array(res.get("found", [])).is_empty():
		lines.append_array(_raise_event_hook("on_discover", {"region_id": region_id, "place_id": player.location_id}))
	var hz: Array = gd.file(Travel.RULES_FILE).get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var danger: int = clampi(int(place.get("danger", 1)) + 1, 1, hz.size())
	var chance: float = (
		1.0 - exp(-float(hz[danger - 1]) * float(gd.file(Travel.RULES_FILE).get("mode_factor", {}).get("search", 1.0)))
	)
	if not has_pending_event() and rng.randf() < chance:
		var enc_tile: Vector2i = _vec2i_from_tile(place.get("tile", [0, 0]))
		lines.append_array(_road_encounter({"tile": enc_tile, "mode": "search", "danger": danger}))
	return {"ok": true, "lines": lines}


## Corroborates a held discovery clue [param clue_id] with a local living contact [param contact_npc_id]
## (charges `corroborate_season_cost` = `0.15` `season_time_used`, Look-only locked; Council P1-8, D3a/D3b, Codex GP07).
## Action. Returns {ok, verdict, is_true, debunked, certain, accuracy, accuracy_pct, witness_count,
## season_cost, lt_spent, favor_used, clue, text_key, params, lines}; a frontend calls it through run() (ADR-0006).
func corroborate_discovery_clue(clue_id: String, contact_npc_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if knowledge == null:
		var fk: Dictionary = _fail("No discovery knowledge is active in this world.", "no_knowledge")
		fk["text_key"] = "ui.discovery.err_no_knowledge"
		fk["params"] = {}
		return fk
	var res: Dictionary = Discovery.corroborate_clue(
		db, self, clue_id, contact_npc_id, knowledge, {"gd": gd, "apply_season_cost": true, "enforce_season_cap": true}
	)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", "cannot_corroborate"))
		if not res.has("text_key") or str(res.get("text_key", "")) == "":
			res["text_key"] = "ui.discovery.err_%s" % rsn
		if not res.has("params") or not (res.get("params") is Dictionary):
			res["params"] = {}
		res["lines"] = [str(res.get("line", "Cannot corroborate this rumour right now."))]
		return res
	var acc_val: float = float(res.get("confidence", res.get("accuracy", 0.0)))
	var acc_pct: int = int(roundf(acc_val * 100.0))
	var wit_n: int = int(res.get("witness_count", 1))
	res["accuracy_pct"] = acc_pct
	res["witness_count"] = wit_n
	res["season_cost"] = float(res.get("season_cost", Discovery.CORROBORATE_SEASON_COST))
	var p_dict: Dictionary = Dictionary(res.get("params", {})).duplicate(true)
	p_dict["accuracy_pct"] = acc_pct
	p_dict["witness_count"] = wit_n
	res["params"] = p_dict
	if str(res.get("text_key", "")) == "":
		res["text_key"] = "ui.discovery.corroborated_true" if bool(res.get("is_true", false)) else "ui.discovery.corroborated_false"
	sync_player()
	_bump_state_revision()
	res["lines"] = [str(res.get("line", "Corroborated discovery clue."))]
	return res


## Alias for [method corroborate_discovery_clue].
## Action. Returns {ok, verdict, accuracy_pct, witness_count, text_key, params, lines, ...}; a frontend calls it through run() (ADR-0006).
func corroborate_clue(clue_id: String, contact_npc_id: String) -> Dictionary:
	return corroborate_discovery_clue(clue_id, contact_npc_id)


## Inquires for a regional/venue/holder rumor lead on a missing piece of multi-piece artifact set [param set_id]
## via [method Discovery.inquire_set_rumor] (Council D3b — Set Rumor Tracking; conserved MoneyLedger payment).
## Action. Returns {ok, set_id, piece_id, lead_kind, region_id, venue_place_id, text_key, params, lines, ...};
## a frontend calls it through run() (ADR-0006).
func track_set_rumor(set_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var eff_opts: Dictionary = opts.duplicate(true)
	if not eff_opts.has("enforce_season_cap"):
		eff_opts["enforce_season_cap"] = true
	if bool(eff_opts.get("enforce_season_cap", true)) and bool(eff_opts.get("apply_season_cost", true)):
		var disc_cfg: Dictionary = Dictionary(gd.session().get("discovery", {}))
		var set_s_cost: float = maxf(
			0.0, float(eff_opts.get("season_cost", disc_cfg.get("set_rumor_season_cost", Discovery.SET_RUMOR_SEASON_COST)))
		)
		if set_s_cost > 0.0 and season_time_used + set_s_cost > 1.0 + 1e-6:
			return _fail(
				"Not enough time left this season to trace set rumours.",
				"insufficient_season_time",
				{
					"text_key": "ui.discovery.err_insufficient_season_time",
					"params": {},
					"season_cost": set_s_cost,
				}
			)
	var res: Dictionary = Discovery.inquire_set_rumor(gd, db, self, set_id, knowledge, eff_opts)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", "cannot_track_set"))
		if str(res.get("text_key", "")) == "":
			res["text_key"] = "ui.discovery.err_%s" % rsn
		if not (res.get("params") is Dictionary):
			res["params"] = {}
		res["lines"] = [str(res.get("line", "Cannot trace rumours for that artifact set right now."))]
		return res
	if str(res.get("text_key", "")) == "":
		res["text_key"] = "ui.discovery.set_rumor_%s" % str(res.get("lead_kind", "rumor"))
	if not (res.get("params") is Dictionary) or (res.get("params") as Dictionary).is_empty():
		if res.get("text_params") is Dictionary and not (res.get("text_params") as Dictionary).is_empty():
			res["params"] = (res["text_params"] as Dictionary).duplicate(true)
		else:
			res["params"] = {
				"set": str(res.get("set_name", set_id)),
				"piece": str(res.get("piece_name", res.get("piece_id", ""))),
				"venue": str(res.get("venue_name", "")),
				"region": str(res.get("region_name", "")),
				"holder_kind": str(res.get("holder_kind", "")).replace("_", " "),
			}
	sync_player()
	_bump_state_revision()
	_events.append(
		{
			"kind": "set_rumor_tracked",
			"set_id": str(res.get("set_id", set_id)),
			"piece_id": str(res.get("piece_id", "")),
			"lead_kind": str(res.get("lead_kind", "")),
		}
	)
	res["lines"] = [str(res.get("line", "Gathered a rumour lead for your artifact set."))]
	return res


## Discards a held discovery clue [param clue_id] from [member knowledge] (0 seasons, Look-only locked; Council P1-8).
## Action. Returns {ok, removed, clue_id, clue, text_key, params, lines}; a frontend calls it through run() (ADR-0006).
func discard_discovery_clue(clue_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if knowledge == null:
		var fk: Dictionary = _fail("No discovery knowledge is active in this world.", "no_knowledge")
		fk["text_key"] = "ui.discovery.err_no_knowledge"
		fk["params"] = {}
		return fk
	var res: Dictionary = Discovery.discard_clue(self, clue_id, knowledge, db)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", "clue_not_found"))
		if not res.has("text_key") or str(res.get("text_key", "")) == "":
			res["text_key"] = "ui.discovery.err_%s" % rsn
		if not res.has("params") or not (res.get("params") is Dictionary):
			res["params"] = {}
		res["lines"] = [str(res.get("line", "Cannot discard this rumour right now."))]
		return res
	sync_player()
	_bump_state_revision()
	res["lines"] = [str(res.get("line", "Discarded rumour."))]
	return res


## The clues the player holds, as lines (never the truth: a false clue looks like a true one).
## Read-only. Never changes the world (ADR-0006 decision 1).
func clue_lines() -> Array:
	if knowledge == null or knowledge.clues.is_empty():
		return ["You hold no clues to hidden places. Explore settlements to hear rumours."]
	var out: Array = []
	for c in knowledge.clues:
		var roll: Dictionary = Discovery.ledger(db).get(str(c.slot), {})
		var done: String = " (found)" if knowledge.found.has(str(c.slot)) else ""
		out.append(
			(
				"  %-9s %s in %s, quality %.2f%s"
				% [
					str(c.kind),
					Discovery._kind_words(str(roll.get("kind", ""))),
					db.get_record("regions", str(c.region)).get("name", "?"),
					float(c.quality),
					done
				]
			)
		)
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
	if db == null or gd == null or player == null:
		return {}
	var here: Dictionary = db.get_record("places", player.location_id)
	var dest: Dictionary = db.get_record("places", dest_id)
	if not bool(here.get("array", false)) or not bool(dest.get("array", false)) or dest_id == player.location_id:
		return {}
	var tp: Dictionary = gd.file(Travel.RULES_FILE).get("teleport", {})
	var d: int = maxi(absi(int(here.tile[0]) - int(dest.tile[0])), absi(int(here.tile[1]) - int(dest.tile[1])))
	var frac: float = minf(
		float(tp.get("fee_base_frac", 0.05)) + float(tp.get("fee_per_tile_frac", 0.0005)) * float(d),
		float(tp.get("fee_frac_max", 0.3))
	)
	var lt_max: float = float(gd.realm_budget(player.realm_index).get("linh_thach_max", 0))
	return {
		"fee": int(round(lt_max * frac * float(tp.get("owner_mult", 1.0)))),
		"tiles": d,
		"seasons": float(tp.get("jump_seasons", 0.05))
	}


## Jumps through the teleport array here to the one at [param dest_id] (a place id or name).
## Refuses `use_suc_dia == true` (`code: "teleport_forbidden"`, Talismans Rule 5c & F7).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func teleport(dest_id: String, talisman_opts: Variant = null) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _fail(
			str(blk.get("reason", "Locked while a blocking decision is waiting.")),
			str(blk.get("kind", "event")),
			{"code": "look_only_lock"}
		)
	var eff_opts: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _travel_talisman_toggles.duplicate(true)
	)
	var tval: Dictionary = Travel.validate_talisman_opts(gd, db, player, eff_opts, true)
	if not bool(tval.ok):
		return _fail(
			str(tval.get("reason", "Cannot use that talisman on a Teleport Array.")),
			str(tval.get("reason", "")),
			{"code": str(tval.get("code", ""))}
		)
	var resolved_dest: String = _resolve_place_id(dest_id)
	if resolved_dest != "":
		dest_id = resolved_dest
	var fee: Dictionary = teleport_fee(dest_id)
	if fee.is_empty():
		return _fail(
			"A jump needs a teleport array here and at the destination (the great cities that hold one: 'arrays')."
		)
	if player.linh_thach < int(fee.fee):
		return _fail("The array keepers ask %d linh thạch; you have %d." % [int(fee.fee), player.linh_thach])
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	var f_burn: float = (
		float(gd.file(WorldEconomy.FILE).get("money", {}).get("f_burn", 0.5))
		if db.count(WorldEconomy.TABLE) > 0
		else 1.0
	)
	var burned: int = int(round(int(fee.fee) * f_burn))
	MoneyLedger.player_pay(db, player, "", burned, "array_fees")
	var keeper: String = str(db.get_record("places", player.location_id).get("holder", ""))
	MoneyLedger.player_pay(db, player, "sect:%s" % keeper if keeper != "" else "", int(fee.fee) - burned, "array_fees")
	var dest: Dictionary = db.get_record("places", dest_id)
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_eff: float = maxf(0.0, float(fee.seasons)) + used_before
	var split: Dictionary = Travel.split(t_eff)
	var seasons: int = int(split.seasons)
	var news: Array = []
	var died: bool = false
	if seasons >= 2:
		_bulk_begin(seasons)
	for i in seasons:
		var r: Dictionary = _pass_season("travel", maxf(0.0, minf(float(i + 1), t_eff) - maxf(float(i), used_before)))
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
	var moved_companions: Array = Ties.sync_companions_to_location(db, player.id, dest_id)
	if knowledge != null:
		knowledge.places[dest_id] = true
	var lines: Array = [
		(
			"The array flares: %d tiles in %.2f of a season, for %d linh thạch. You arrive at %s."
			% [int(fee.tiles), float(fee.seasons), int(fee.fee), dest.name]
		)
	]
	var line_meta: Array = [{"kind": "plain", "text": str(lines[0])}]
	_finish_arrival(dest_id, dest, float(split.last_share), false, lines)
	var tp_preset: String = ""
	var arrival_social_tp: Dictionary = _handle_arrival_social_events(dest_id, dest, tp_preset, lines, line_meta)
	var feud_ambush: Dictionary = Dictionary(arrival_social_tp.get("feud_ambush", {}))
	var gratitude_aid_tp: Dictionary = Dictionary(arrival_social_tp.get("gratitude_aid", {}))
	lines.append_array(_news_lines(news))
	if not has_pending_event():
		lines.append_array(_raise_event_hook("on_arrive", {"place_id": dest_id}))
	return {
		"ok": true,
		"lines": lines,
		"line_meta": line_meta,
		"companions_moved": moved_companions,
		"feud_ambush": feud_ambush,
		"gratitude_aid": gratitude_aid_tp,
	}


## The teleport-array cities and the fee from here to each, as lines.
## Read-only. Never changes the world (ADR-0006 decision 1).
func array_lines() -> Array:
	if db == null:
		return ["No teleport arrays in this world."]
	var out: Array = []
	var ploc: String = player.location_id if player != null else ""
	var here_array: bool = ploc != "" and bool(db.get_record("places", ploc).get("array", false))
	for p in db.find("places", func(x): return bool(x.get("array", false))):
		var fee: Dictionary = teleport_fee(str(p.id))
		var note: String = (
			"(you are here)"
			if ploc != "" and str(p.id) == ploc
			else (
				"%d LT, %d tiles" % [int(fee.fee), int(fee.tiles)]
				if not fee.is_empty()
				else ("" if (here_array or player == null) else "(go to an array city to jump)")
			)
		)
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
	if db == null or player == null:
		return ["No active cultivator."]
	var place: Dictionary = db.get_record("places", player.location_id)
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return ["This ground has no land qi to work."]
	var out: Array = [
		(
			"Works at %s (layer 2 shared%s; layer 1 at your home):"
			% [place.name, ", you hold it" if MapWorks.holds(db, player, place) else ", held by others"]
		)
	]
	if float(qi.get("prebuilt", 0.0)) > 0.0:
		out.append("  the ground's own works: density +%.2f (kept up by its holder)" % float(qi.prebuilt))
	var mine: Dictionary = qi.get("layer1", {}).get(player.id, {})
	for id in MapWorks.cfg(gd).works:
		var w: Dictionary = MapWorks.work(gd, str(id))
		var store: Dictionary = qi.get("layer2", {}) if int(w.layer) == 2 else mine
		var lv: int = int(store.get(id, {}).get("level", 0))
		var wmax: int = int(w.get("max", 0))  # 0: no highest level (layer 2 since 2026-11-24)
		var next: String = (
			"max"
			if wmax > 0 and lv >= wmax
			else (
				"next %d LT, %d materials, %d season(s)"
				% [
					int(MapWorks.cost(gd, str(id), lv + 1).lt),
					int(MapWorks.cost(gd, str(id), lv + 1).materials),
					int(MapWorks.cost(gd, str(id), lv + 1).seasons)
				]
			)
		)
		out.append(
			(
				"  %-15s layer %d %-9s %-10s level %d/%s  (%s)"
				% [id, int(w.layer), str(w.kind), str(w.stat), lv, str(wmax) if wmax > 0 else "-", next]
			)
		)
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
	if (
		not tg.passable(t)
		or db.find("places", func(p): return p.has("tile") and int(p.tile[0]) == x and int(p.tile[1]) == y).size() > 0
	):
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
	var cost: int = int(
		round(
			(
				float(gd.realm_budget(player.realm_index).get("linh_thach_max", 0))
				* float(MapWorks.cfg(gd).get("abode_cost_frac", 0.05))
			)
		)
	)
	var from_tile := Vector2i(int(here.tile[0]), int(here.tile[1]))
	var spd_factor: float = Travel.speed_factor(gd, sheet().total("travel_speed_pct"))
	var travel_mode: String = "ground"
	var trip: Dictionary = tg.trip(from_tile, t, "ground", spd_factor)
	var fly_speed: float = tg.flight_speed(str(gd.realm(player.realm_index).id))
	if fly_speed > 0.0:
		var fly_trip: Dictionary = tg.trip(from_tile, t, "flight", spd_factor, fly_speed)
		if not fly_trip.is_empty() and (trip.is_empty() or float(fly_trip.get("seasons", INF)) < float(trip.get("seasons", INF))):
			trip = fly_trip
			travel_mode = "flight"
	if trip.is_empty():
		return {"ok": false, "lines": ["You cannot reach tile %d,%d." % [x, y]]}
	if player.linh_thach < cost:
		return {
			"ok": false, "lines": ["Opening a cave abode costs %d linh thạch; you have %d." % [cost, player.linh_thach]]
		}
	var used_before: float = clampf(season_time_used, 0.0, 1.0)
	var t_base: float = maxf(0.0, float(trip.seasons))
	var t_eff: float = t_base + used_before
	var travel_seasons: int = int(Travel.split(t_eff).seasons)
	var seasons: int = travel_seasons + 1
	var move_verb: String = "fly" if travel_mode == "flight" else "travel"
	var lines: Array = [
		(
			"You %s %.2f season(s) to tile %d,%d and open a cave abode there (%d linh thạch, a season's work)."
			% [move_verb, float(trip.seasons), x, y, cost]
		)
	]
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
	MoneyLedger.player_pay(db, player, "", cost, "works")  # a cave abode's opening is works (burned)
	var region_cid: int = grid.region(x, y)
	var region: Array = db.find("regions", func(r): return int(r.get("continent_id", -1)) == region_cid)
	var rec := {
		"name": "Động phủ của %s" % player.name,
		"type": "dong_phu",
		"kind": "abode",
		"region_id": str(region[0].id) if not region.is_empty() else "",
		"density": float(q.density),
		"danger": int(q.danger),
		"market": false,
		"bounties": false,
		"links": [],
		"sect_id": "",
		"tile": [x, y],
		"qi":
		{
			"shares": q.shares,
			"variants": q.variants,
			"land_density": float(q.density),
			"part": best,
			"abode":
			{"owner": player.id, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []}
		},
		"owner_id": player.id,
		"opened_year": year
	}
	WorldBuilder._climate(rec, grid)
	CaveAbode.leave(gd, player, db.get_record("places", player.home_id))  # Cave Abode rule 10: the old home is left
	GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	var pid: String = db.add("places", rec)
	if not region.is_empty():
		region[0].places.append(pid)
	knowledge.places[pid] = true
	knowledge.reveal_path(
		db, trip.tiles, MapKnowledge.sight_radius(gd, CharacterRules.than_thuc(player, gd, sheet()).total)
	)
	player.location_id = pid
	player.home_id = pid
	Travel.relocate_owned_beasts(db, player)
	Ties.sync_companions_to_location(db, player.id, pid)
	var reg_id: String = str(rec.get("region_id", ""))
	var reg_name: String = str(db.peek_record("regions", reg_id).get("name", reg_id))
	db.log_event(
		year,
		season,
		"abode_opened",
		"%s mở động phủ tại %s." % [player.name, reg_name],
		[player.id],
		[pid],
		[],
		{
			"tile": [x, y],
			"region_id": reg_id,
			"text_key": "history.abode_opened",
			"text_params": {"actor": player.name, "region": reg_name},
		}
	)
	sync_player()
	lines.append(
		(
			"Your new home: density %.2f, danger %d, land match x%.3f."
			% [float(q.density), int(q.danger), LandQi.land_match(player, gd, rec.qi).total]
		)
	)
	return {"ok": true, "place_id": pid, "travel_mode": travel_mode, "lines": lines}


## Cave Abode (user decision 2026-11-21): a home that is neither an abode nor a residence (an origin's home town) is a
## free grade-1 residence of that place: 2 slots, works up to level 3, its furnishing, no rent. Also for an older save.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func start_residence() -> void:
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.get("qi", {}).is_empty() or not CaveAbode.home_rec(home.qi, player.id).is_empty():
		return
	if str(home.qi.get("abode", {}).get("owner", "")) == player.id or str(home.get("owner_id", "")) == player.id:
		return  # the player's own cave abode (an older save without a home record gets one in load_dict)
	if player.sect_id != "" and str(db.get_record("sects", player.sect_id).get("hq_place_id", "")) == str(home.id):
		_sect_residence()  # the sect houses its member by realm (Travel & Map rule 34)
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
		return {
			"ok": false,
			"lines":
			[
				(
					"Claiming this abode costs %d linh thạch; you have %d."
					% [CaveAbode.claim_fee(gd, player.realm_index), player.linh_thach]
				)
			]
		}
	if player.home_id != str(place.id):
		CaveAbode.leave(gd, player, db.get_record("places", player.home_id))
		GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	var r: Dictionary = CaveAbode.claim(gd, db, player, place)
	if not bool(r.ok):
		return r
	player.home_id = str(place.id)
	if _owned_abode_grade_of(player) >= 5:
		_record_milestone("abode_grade")
	db.log_event(
		year,
		season,
		"abode_claimed",
		"%s chiếm động phủ %s." % [player.name, place.name],
		[player.id],
		[place.id],
		[],
		{
			"text_key": "history.abode_claimed",
			"text_params": {"actor": player.name, "place": str(place.name)},
		}
	)
	sync_player()
	var lines: Array = r.lines
	var t: Dictionary = _pass_season("")
	lines.append_array(_news_lines(t.news))
	if t.died:
		return {"ok": true, "lines": lines + death_lines()}
	if str(place.qi.abode.get("state", "")) == "claimed":
		place.qi.abode["state"] = "open"  # the claim season has passed
	return {"ok": true, "lines": lines}


## World Generation rule 8, Families: a gia_toc player has a living parent and 0 to player_siblings_max siblings in
## the clan town (people already there, renamed to the player's surname; the player is made last, so no one has seen
## them yet). Kin through NPC Relationships.
func _clan_family(home: Dictionary) -> void:
	var c: Dictionary = Families.cfg(gd)
	var ordinary: Array = db.living().filter(
		func(p):
			return (
				bool(p.get("alive", true))
				and not bool(p.get("is_player", false))
				and not bool(p.get("is_beast", false))
				and not p.has("cast_key")
				and str(p.get("parent_id", "")) == ""
				and str(p.get("sect_id", "")) == ""
			)
	)
	ordinary.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var region: String = str(home.get("region_id", ""))
	var here: Array = ordinary.filter(func(p): return str(p.get("location_id", "")) == str(home.id))
	var gap: float = float(c.get("parent_age_gap", 18))
	var elders: Array = []
	for pool in [
		here,
		ordinary.filter(
			func(p): return str(db.get_record("places", str(p.get("location_id", ""))).get("region_id", "")) == region
		),
		ordinary
	]:
		elders = pool.filter(func(p): return float(p.get("age", 0.0)) >= player.age + gap)
		if not elders.is_empty():
			break  # the clan town first, then its region, then anywhere: the family lives in the clan town
	var parent: Dictionary = {}
	if elders.is_empty():  # no loose elder anywhere (a small world): the parent is made in the clan town
		var pid: String = builds.create_person(
			rng,
			{
				"realm_index": 0,
				"stage": 0,
				"age": player.age + gap + float(rng.randi() % 20),
				"location_id": str(home.id)
			}
		)
		parent = db.get_record("people", pid)
	else:
		parent = elders[rng.randi() % elders.size()]
	parent["location_id"] = str(home.id)
	var surname: String = Families.surname_of(gd, player.name)
	var clan_id: String = (
		"clan_%s_%08x"
		% [
			str(home.id).strip_edges().to_lower(),
			int(RngUtils.stable_hash("player_clan:%s:%s:%s" % [str(seed_value), str(home.id), surname])) & 0x7FFFFFFF,
		]
	)
	parent["name"] = Families.with_surname(gd, str(parent.name), surname)
	parent["clan_id"] = clan_id
	db.put("people", parent)
	player.interaction_flags["clan_id"] = clan_id
	sync_player()
	var me: Dictionary = db.get_record("people", player.id)
	me["clan_id"] = clan_id
	db.put("people", me)
	Families.link(gd, db, me, parent, Ties.now(db), true)
	player.parent_id = str(parent.id)
	var peers: Array = ordinary.filter(
		func(p):
			return (
				str(p.id) != str(parent.id)
				and absf(float(p.get("age", 0.0)) - player.age) <= gap
				and float(parent.get("age", 0.0)) >= float(p.get("age", 0.0)) + gap
			)
	)
	for i in mini(rng.randi() % (int(c.get("player_siblings_max", 2)) + 1), peers.size()):
		peers[i]["location_id"] = str(home.id)
		peers[i]["clan_id"] = clan_id
		db.put("people", peers[i])
		Families.link(gd, db, peers[i], parent, Ties.now(db))


## Scavenges an ancient fallen-cultivator ruin abode (`npc_ruin`) at [param place_id] (defaults to player's
## current location) via [method CaveAbode.scavenge_ruin] (0 LT minting, Look-only locked).
## Action. Returns {ok, place_id, items_found, array_remnant, tu_vi_gained, note, lines, ...};
## a frontend calls it through run() (ADR-0006).
func scavenge_ruin(place_id: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var pid: String = place_id.strip_edges()
	if pid == "":
		pid = player.location_id
	if pid == "" or pid != player.location_id:
		return _fail("You must be at the ancient ruin to scavenge it.", "not_at_ruin")
	var r: Dictionary = CaveAbode.scavenge_ruin(gd, db, player, pid, season_index(), rng)
	if not bool(r.get("ok", false)):
		return r
	for raw_it in Array(r.get("items_found", [])):
		if raw_it is Dictionary:
			_codex_note_item(raw_it as Dictionary)
	var out_lines: Array = Array(r.get("lines", [])).duplicate()
	var line_meta: Array = out_lines.map(func(bl): return {"kind": "plain", "text": str(bl)})
	var out_events: Array = []
	var tv_res: Dictionary = Dictionary(r.get("tu_vi_result", {}))
	var stages_g: int = int(tv_res.get("stages", 0))
	var pts_g: int = int(tv_res.get("tree_points", 0))
	if stages_g > 0:
		var realm_lbl: String = gd.realm_label(player.realm_index, player.stage)
		var st_line: String = "  Stage up! Now %s (+%d Đạo Đồ points)." % [realm_lbl, pts_g]
		out_lines.append(st_line)
		line_meta.append(
			{
				"kind": "minor_stage_up",
				"text": st_line,
				"stages_gained": stages_g,
				"points": pts_g,
				"realm_index": player.realm_index,
				"stage": player.stage,
				"text_key": "ui.cultivation.minor_stage_up",
				"params": {"stages": stages_g, "realm_label": realm_lbl, "points": pts_g},
			}
		)
		var msu_ev := {
			"kind": "minor_stage_up",
			"stages_gained": stages_g,
			"points": pts_g,
			"realm_index": player.realm_index,
			"stage": player.stage,
			"realm_label": realm_lbl,
		}
		out_events.append(msu_ev)
		_events.append(msu_ev.duplicate(true))
		r["stages_gained"] = stages_g
		r["points"] = pts_g
	if bool(tv_res.get("bottleneck", false)):
		var bn_line: String = "  Bình cảnh reached."
		out_lines.append(bn_line)
		line_meta.append({"kind": "bottleneck", "text": bn_line})
	if bool(tv_res.get("reached_pinnacle", false)):
		var pin_lines: Array = _on_pinnacle_reached(false)
		out_lines.append_array(pin_lines)
		for pl_s in pin_lines:
			line_meta.append({"kind": "plain", "text": str(pl_s)})
	_sync_and_rate()
	var scav_ev := {
		"kind": "scavenge_ruin",
		"place_id": pid,
		"items_count": Array(r.get("items_found", [])).size(),
		"tu_vi_gained": float(r.get("tu_vi_gained", 0.0)),
	}
	out_events.append(scav_ev)
	_events.append(scav_ev.duplicate(true))
	r["lines"] = out_lines
	r["line_meta"] = line_meta
	r["events"] = out_events
	return r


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
	if db == null or player == null:
		return ["No active cultivator."]
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.get("qi", {}).is_empty():
		return ["Your home has no land qi (an old generated world)."]
	var sh: StatSheet = sheet()
	return CaveAbode.lines(gd, home.qi, player, sh.total("home_array_density"), sh.total("formation_power_pct"))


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
		return {
			"ok": false, "lines": ["Grade %d needs %s." % [grade, gd.realm(int(cfg.grade_realm_min[str(grade)])).name]]
		}
	var d_res: float = (
		float(
			LandQi.stacked_density(
				gd,
				player,
				place.qi,
				LandQi.effective_base_density(place),
				0.0,
				0.0,
				0.0,
				db,
				str(place.id),
				LandQi.divine_mult(place)
			).total
		)
		+ float(cfg.furnish_per_grade) * grade
	)
	var rent: int = MapWorks.rent(gd, player.realm_index, d_res)
	var price: int = rent * int(cfg.buy_seasons)
	var s_now: int = season_index()
	var existing_res: Dictionary = place.qi.get("residences", {}).get(player.id, {})
	var paid_this_season: int = 0
	if (
		not buy
		and player.home_id == str(place.id)
		and not existing_res.is_empty()
		and not bool(existing_res.get("own", false))
		and int(existing_res.get("rent_paid_season", -1)) == s_now
	):
		paid_this_season = int(existing_res.get("rent_paid_amount", existing_res.get("rent", 0)))
	var due_now: int = maxi(0, rent - paid_this_season)
	if buy and player.linh_thach < price:
		return {
			"ok": false,
			"lines":
			["A grade %d residence here sells for %d linh thạch; you have %d." % [grade, price, player.linh_thach]]
		}
	if not buy and player.linh_thach < due_now:
		return {
			"ok": false,
			"lines":
			[
				(
					"A grade %d residence here rents for %d linh thạch upfront (%d due now); you have %d."
					% [grade, rent, due_now, player.linh_thach]
				)
			]
		}
	if buy:  # paid to the sect that holds the place (burned where none does)
		var seller: String = str(place.get("holder", ""))
		MoneyLedger.player_pay(db, player, "sect:%s" % seller if seller != "" else "", price, "residence")
	elif due_now > 0:  # collect first season's rent upfront (or upgrade delta on same-place same-season upgrade)
		var landlord: String = str(place.get("holder", ""))
		MoneyLedger.player_pay(db, player, "sect:%s" % landlord if landlord != "" else "", due_now, "rent")
	if player.home_id != str(place.id):  # Cave Abode rule 10: the old home is left (a residence returns to its holder)
		CaveAbode.leave(gd, player, db.get_record("places", player.home_id))
		GreatProjects.on_player_leave_home(gd, db, player, player.home_id)
	if not place.qi.has("residences"):
		place.qi["residences"] = {}
	var res: Dictionary = place.qi.residences.get(player.id, {})  # merged: the works' order and dormancy survive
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
	return {
		"ok": true,
		"lines":
		[
			(
				"You %s a grade %d residence at %s%s; it is your home now."
				% [
					"buy" if buy else "rent",
					grade,
					place.name,
					(" for %d linh thạch" % price) if buy else (" for %d linh thạch a season" % rent)
				]
			)
		]
	}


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
	elif bool(cur.get("origin", false)):  # a starting residence at the seat (an older save) becomes the sect's
		cur.erase("origin")
		cur["sect"] = true
		cur["grade"] = grade
		CaveAbode.reconcile(gd, seat.qi, player)
	elif bool(cur.get("sect", false)) and int(cur.grade) != grade:
		cur["grade"] = grade  # Cave Abode rule 9: merged, so the works' order and dormancy survive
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
				MoneyLedger.player_pay(
					db, player, "sect:%s" % landlord if landlord != "" else "", int(res.rent), "rent"
				)
			res["rent_paid_season"] = s_now
			res["rent_paid_amount"] = int(res.rent)
			return []
		# Cave Abode: the home keeps a record, so its slots and ceiling hold: the rooms fall back to the free grade-1
		# terms of a starting residence (works over the slots go dormant, rule 9)
		p.qi.residences[player.id] = {
			"grade": 1,
			"own": true,
			"rent": 0,
			"origin": true,
			"order": res.get("order", []),
			"dormant": res.get("dormant", [])
		}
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
	return {
		"ok": true,
		"lines": ["You step through the mark to %s." % db.get_record("places", dest_id).get("name", dest_id)]
	}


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
			return {
				"ok": false,
				"lines":
				[
					(
						"%s needs Đan Đạo level %d (you have %d; level 0 can attempt level-1 recipes)."
						% [rec1.name, int(rec1.min_level), player.skill_level(Alchemy.SKILL)]
					)
				]
			}
		if player.skill_level(Alchemy.SKILL) + 1 < int(rec2.min_level):
			return {
				"ok": false,
				"lines":
				[
					(
						"%s needs Đan Đạo level %d (you have %d; level 0 can attempt level-1 recipes)."
						% [rec2.name, int(rec2.min_level), player.skill_level(Alchemy.SKILL)]
					)
				]
			}
		var plan1: Dictionary = alchemy.find_ingredients(player, rec1)
		if not plan1.ok:
			return {"ok": false, "lines": ["Missing for %s: %s" % [rec1.name, ", ".join(plan1.missing)]]}
		var reserved: Dictionary = {}
		for iid in plan1.items:
			reserved[iid] = true
		var plan2: Dictionary = alchemy.find_ingredients(player, rec2, reserved)
		if not plan2.ok:
			return {"ok": false, "lines": ["Missing for second furnace %s: %s" % [rec2.name, ", ".join(plan2.missing)]]}
		var batch_q: Dictionary = alchemy.quote_batch(player, [rec1, rec2])
		if not bool(batch_q.get("ok", false)):
			var total_need: int = int(batch_q.get("total_lt", alchemy.fuel(rec1) + alchemy.fuel(rec2)))
			return {
				"ok": false,
				"reason": str(batch_q.get("reason", "insufficient_linh_thach")),
				"quote": batch_q,
				"lines": [
					str(
						batch_q.get(
							"message",
							"Lighting both cauldrons costs %d linh thạch; you have %d." % [total_need, player.linh_thach]
						)
					)
				],
			}
	var r: Dictionary = alchemy.craft(player, sheet(), rng, recipe_id)
	if not r.ok:
		return {"ok": false, "lines": [r.message]}
	var brew_success: bool = bool(r.get("success", false))
	var brew_crit: bool = brew_success and str(r.get("message", "")).to_lower().contains("crit")
	var win_r: Dictionary = r if brew_success else {}
	var win_recipe: String = recipe_id if brew_success else ""
	if brew_success:
		_codex_note(Codex.BOOK_RECIPES, recipe_id, CodexStore.LEVEL_KNOWN)
		if quests != null and str(r.get("pill_id", "")) != "":
			quests.on_item_crafted(player, str(r.pill_id), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, recipe_id, CodexStore.LEVEL_SEEN)
	var lines: Array = [r.message]
	if extra_recipe_id != "":
		var r2: Dictionary = alchemy.craft(player, sheet(), rng, extra_recipe_id)
		if bool(r2.get("ok", false)):
			var s2: bool = bool(r2.get("success", false))
			if s2:
				brew_success = true
				if win_r.is_empty():
					win_r = r2
					win_recipe = extra_recipe_id
				if str(r2.get("message", "")).to_lower().contains("crit"):
					brew_crit = true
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
	if brew_success:
		alchemy_brew_count += 1
		last_alchemy_brew_crit = brew_crit
		last_alchemy_brew_season = season_index()
		_emit_event(
			"pill_brewed",
			{
				"recipe_id": win_recipe if win_recipe != "" else recipe_id,
				"extra_recipe_id": extra_recipe_id,
				"success": true,
				"crit": brew_crit,
				"pill_id": str(win_r.get("pill_id", "")),
				"quality": int(win_r.get("quality", 0)),
				"yield": int(win_r.get("yield", 0)),
			}
		)
	lines.append_array(_news_lines(t.news))
	if t.died:
		lines.append_array(death_lines())
	return {
		"ok": true,
		"success": brew_success,
		"crit": brew_crit,
		"alchemy_brew_count": alchemy_brew_count,
		"alchemy_brew_crit": brew_crit,
		"lines": lines,
	}


func _normalize_refining_opts(opts: Dictionary) -> Dictionary:
	var out: Dictionary = opts.duplicate(true)
	var raw_mats_src: Variant = null
	if out.has("materials"):
		raw_mats_src = out["materials"]
	elif out.has("mats"):
		raw_mats_src = out["mats"]
	elif out.has("selected_materials"):
		raw_mats_src = out["selected_materials"]
	if raw_mats_src is Array:
		var norm_mats: Array = []
		for m in raw_mats_src as Array:
			if m is Dictionary:
				var md: Dictionary = m as Dictionary
				norm_mats.append(
					{"id": str(md.get("id", md.get("item_id", ""))), "take": int(md.get("take", md.get("qty", 0)))}
				)
		out["materials"] = norm_mats
	if out.has("bound_mode") and not out.has("bound"):
		var bm: Variant = out["bound_mode"]
		out["bound"] = (
			bool(bm) if bm is bool else (str(bm).strip_edges().to_lower() in ["personal", "bound", "true", "1"])
		)
	out["event_waiting"] = false
	out["pending_mercy"] = false
	out["season_time_used"] = season_time_used
	return out


func _guard_refining_event() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		return g
	if has_pending_event():
		return _fail(
			(
				"An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'."
				% str(pending_event.get("title", "event"))
			),
			"event_waiting",
			{"code": "event_waiting"}
		)
	if has_pending_mercy():
		return _fail(
			(
				"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
				% str(pending_mercy.get("title", "duel"))
			),
			"event_waiting",
			{"code": "event_waiting"}
		)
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
	var active_qs: Array = (
		quests.active_quests(player.id)
		if quests != null
		else db.find(
			"quests",
			func(q):
				return str(q.get("owner_id", "")) == player.id and str(q.get("state", "")) in ["active", "orphaned"])
	)
	for raw_q in active_qs:
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q as Dictionary
		if item_id in [str(q.get("item_id", "")), str(q.get("unique_item_id", "")), str(q.get("target_item_id", ""))]:
			return true
		var slots_v: Variant = q.get("slots", null)
		if slots_v is Dictionary and (slots_v as Dictionary).values().any(func(sv): return str(sv) == item_id):
			return true
		var stage_lists: Array = []
		if q.get("stages", null) is Array:
			stage_lists.append(q["stages"])
		if q.get("plan", null) is Dictionary and (q["plan"] as Dictionary).get("stages", null) is Array:
			stage_lists.append((q["plan"] as Dictionary)["stages"])
		var done_n: int = maxi(0, int(q.get("stages_done", 0)))
		for sl in stage_lists:
			var arr: Array = sl as Array
			for idx in range(done_n, arr.size()):
				if not (arr[idx] is Dictionary):
					continue
				var st: Dictionary = arr[idx] as Dictionary
				if (
					item_id
					in [
						str(st.get("item_id", "")), str(st.get("unique_item_id", "")), str(st.get("target_item_id", ""))
					]
				):
					return true
				var ids_v: Variant = st.get("item_ids", null)
				if (
					(ids_v is Array and (ids_v as Array).has(item_id))
					or (named_id != "" and str(st.get("named_id", "")) == named_id)
				):
					return true
	return false


func _ref_fail(r: Dictionary) -> Dictionary:
	return _fail(str(r.message), str(r.get("reason", "")), {"code": str(r.get("code", ""))})


func _finish_forge(
	r: Dictionary, book_key: String, tier_fallback: int, old_lv: int, natal_before: int, is_custom: bool
) -> Dictionary:
	if bool(r.success):
		_log("player_refined", {"a": player.id, "item": r.item_id})
		_codex_note(Codex.BOOK_RECIPES, book_key, CodexStore.LEVEL_KNOWN)
		var forged_it: Dictionary = db.get_record("items", str(r.item_id))
		_codex_note_item(forged_it)
		if int(forged_it.get("tier", tier_fallback)) >= 4:
			_record_milestone("refined_t4_artifact")
		if quests != null and str(r.get("item_id", "")) != "":
			quests.on_item_crafted(player, str(r.item_id), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, book_key, CodexStore.LEVEL_SEEN)
	var lines: Array = [str(r.message)]
	_append_season_lines(lines, _pass_season(""))
	var new_lv: int = player.skill_level(refinery.skill())
	var is_crit: bool = is_custom and bool(r.get("crit", false))
	var out: Dictionary = {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": ("crit" if is_crit else "success") if bool(r.success) else "cracked_billet",
		"crit": is_crit,
		"item_id": str(r.get("item_id", "")),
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
	if is_custom:
		out["grade"] = int(r.get("grade", -1))
		out["grade_pre_crit"] = int(r.get("grade_pre_crit", -1))
		out["element"] = str(r.get("element", ""))
	else:
		out["v_struct"] = int(r.get("v_struct", 0))
		out["v_cat"] = int(r.get("v_cat", 0))
		out["rho"] = float(r.get("rho", 1.0))
	return out


func _finish_refining_upgrade(
	r: Dictionary,
	item_id: String,
	log_key: String,
	old_lv: int,
	natal_before: int,
	before_snap: Dictionary,
	extra: Dictionary,
	track_milestone: bool = false,
	is_commission: bool = false
) -> Dictionary:
	if bool(r.success) and log_key != "":
		_log(log_key, {"a": player.id, "item": item_id})
		if track_milestone:
			var it: Dictionary = db.get_record("items", item_id)
			_codex_note_item(it)
			if int(it.get("tier", r.get("to_tier", r.get("tier", 0)))) >= 4:
				_record_milestone("refined_t4_artifact")
	var after_snap: Dictionary = _artifact_snapshot(item_id)
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if bool(r.success) and player.equipped.has(item_id) and not life_over:
		_sync_and_rate()
	_append_season_lines(lines, p)
	var new_lv: int = player.skill_level(refinery.skill())
	var out: Dictionary = {
		"ok": true,
		"lines": lines,
		"success": bool(r.success),
		"outcome_kind": "success" if bool(r.success) else "safe_fail",
		"crit": false,
		"item_id": item_id,
		"tier": int(r.get("tier", 0)),
		"bound": bool(r.get("bound", false)),
		"fuel": int(r.get("fuel", 0)),
		"fuel_burned": int(r.get("fuel_base" if is_commission else "fuel", 0)),
		"commission_fee": int(r.get("commission_fee", 0)) if is_commission else 0,
		"chance": float(r.get("chance", 0.0)),
		"roll": float(r.get("roll", 0.0)),
		"levels": 0 if is_commission else int(r.get("levels", 0)),
		"xp_gained": 0.0 if is_commission else float(r.get("xp_gained", 0.0)),
		"old_level": new_lv if is_commission else old_lv,
		"new_level": new_lv,
		"leveled_up": false if is_commission else (new_lv > old_lv),
		"natal_tick_delta": player.natal_seasons - natal_before,
		"diff": {"before": before_snap, "after": after_snap},
	}
	for k in extra.keys():
		out[k] = extra[k]
	return out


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
	var r: Dictionary = refinery.custom_forge(player, sheet(), rng, base_id, t, _normalize_refining_opts(opts))
	return _finish_forge(r, base_id, t, old_lv, natal_before, true) if bool(r.ok) else _ref_fail(r)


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
	var r: Dictionary = (
		refinery
		. learn_blueprint(
			player,
			item_id,
			{
				"event_waiting": false,
				"pending_mercy": false,
				"codex": codex,
				"codex_store": codex_store,
				"cheated": cheated,
				"sandbox_tainted": is_observer_mode() or is_sandbox_mode(),
				"year": year,
			}
		)
	)
	if not bool(r.ok):
		return _ref_fail(r)
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"template": str(r.get("template", "")),
		"seasons": 0,
		"lines": [str(r.message)]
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
	var r: Dictionary = refinery.named_forge(player, sheet(), rng, named_id, t, _normalize_refining_opts(opts))
	return _finish_forge(r, named_id, t, old_lv, natal_before, false) if bool(r.ok) else _ref_fail(r)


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
	var r: Dictionary = refinery.tier_raise(player, sheet(), rng, item_id, _normalize_refining_opts(opts))
	if not bool(r.ok):
		return _ref_fail(r)
	return _finish_refining_upgrade(
		r,
		item_id,
		"player_tier_raised",
		old_lv,
		natal_before,
		before_snap,
		{
			"from_tier": int(r.get("from_tier", 0)),
			"to_tier": int(r.get("to_tier", 0)),
			"fuel_base": int(r.get("fuel_base", 0))
		},
		true
	)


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
	var r: Dictionary = refinery.commission_tier_raise(player, sheet(), rng, item_id, _normalize_refining_opts(opts))
	if not bool(r.ok):
		return _ref_fail(r)
	return _finish_refining_upgrade(
		r,
		item_id,
		"player_commissioned_tier_raise",
		0,
		natal_before,
		before_snap,
		{
			"from_tier": int(r.get("from_tier", 0)),
			"to_tier": int(r.get("to_tier", 0)),
			"fuel_base": int(r.get("fuel_base", 0)),
			"fee_payee": str(r.get("fee_payee", "")),
			"fee_cause": str(r.get("fee_cause", ""))
		},
		true,
		true
	)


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
	var r: Dictionary = refinery.temper_reroll(player, sheet(), rng, item_id, _normalize_refining_opts(opts))
	if not bool(r.ok):
		return _ref_fail(r)
	return _finish_refining_upgrade(
		r,
		item_id,
		"",
		old_lv,
		natal_before,
		before_snap,
		{
			"grade": int(r.get("grade", 0)),
			"lock_index": int(r.get("lock_index", -1)),
			"lock_affix_id": str(r.get("lock_affix_id", ""))
		}
	)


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
	var r: Dictionary = refinery.temper_elevate(player, sheet(), rng, item_id, _normalize_refining_opts(opts))
	if not bool(r.ok):
		return _ref_fail(r)
	return _finish_refining_upgrade(
		r,
		item_id,
		"",
		old_lv,
		natal_before,
		before_snap,
		{
			"from_grade": int(r.get("from_grade", 0)),
			"to_grade": int(r.get("to_grade", 0)),
			"grade": int(r.get("grade", 0)),
			"added_affix": Dictionary(r.get("added_affix", {})).duplicate(true),
		}
	)


## Alias for [method elevate_grade].
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func temper_elevate(item_id: String, opts: Dictionary = {}) -> Dictionary:
	return elevate_grade(item_id, opts)


## Re-attunes the Masterwork Art on a Grade 3+ combat artifact via [method Refinery.reattune_masterwork_art]
## (1 season, conserved fuel & materials, safe-fails without harming original art).
## Action. Returns {ok, success, item_id, old_art, new_art, lines, ...}; a frontend calls it through run() (ADR-0006).
func reattune_masterwork_art(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not bool(g.ok):
		return g
	var old_lv: int = player.skill_level(refinery.skill())
	var natal_before: int = player.natal_seasons
	var before_snap: Dictionary = _artifact_snapshot(item_id)
	var r: Dictionary = refinery.reattune_masterwork_art(player, sheet(), rng, item_id, _normalize_refining_opts(opts))
	if not bool(r.ok):
		return _ref_fail(r)
	return _finish_refining_upgrade(
		r,
		item_id,
		"",
		old_lv,
		natal_before,
		before_snap,
		{
			"grade": int(r.get("grade", 0)),
			"old_art": str(r.get("old_art", "")),
			"new_art": str(r.get("new_art", "")),
		}
	)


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
		return _fail("No artifact specified.", "invalid item id", {"code": "invalid_item"})
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != player.id or item.has("destroyed_year"):
		return _fail("You do not own %s." % item_id, "item is not owned", {"code": "invalid_item"})
	var label: String = str(item.get("name", item_id))
	if str(item.get("kind", "")) != "artifact":
		return _fail(
			"Cannot discard %s: only bound artifacts can be discarded." % label,
			"only bound artifacts can be discarded",
			{"code": "not_artifact"}
		)
	if (
		bool(item.get("quest_token", false))
		or bool(item.get("is_quest_item", false))
		or str(item.get("quest_id", "")) != ""
	):
		return _fail(
			"Cannot discard %s: quest tokens cannot be discarded." % label,
			"quest tokens cannot be discarded",
			{"code": "quest_token"}
		)
	if not bool(item.get("bound", false)):
		return _fail(
			"Cannot discard %s: only bound artifacts can be discarded." % label,
			"only bound artifacts can be discarded",
			{"code": "not_bound"}
		)
	if _is_item_required_by_active_quest(item_id, item):
		return _fail(
			"Cannot discard %s: Required by active quest." % label,
			"Required by active quest",
			{"code": "active_quest_target"}
		)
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
	SideTree.refund_item_tree(player, item_id)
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


func _tal_fail(code: String, reason: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "code": code, "reason": reason, "events": [], "lines": [msg]}
	for k in extra.keys():
		out[k] = extra[k]
	return out


func _guard_talisman_action(needs_season: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {
			"ok": false, "code": gr, "reason": gr, "seasons_spent": 0, "events": [], "lines": Array(g.get("lines", []))
		}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return _tal_fail(
			"life_ended",
			"life_ended",
			"Succession or ended life is read-only; talisman actions are locked.",
			{"seasons_spent": 0}
		)
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _tal_fail(
			"look_only_lock",
			str(blk.get("kind", "event")),
			str(blk.get("reason", "Locked while a blocking decision is waiting.")),
			{"seasons_spent": 0}
		)
	if needs_season:
		var fshare: float = InteractionRules.focus_yield_share(season_time_used)
		if fshare + 1e-6 < Talismans.FOCUS_TIME_REQUIRED:
			return _tal_fail(
				"focus_low",
				"focus_low",
				"Not enough season focus remaining (%.0f%%; requires >= 50%%)." % (fshare * 100.0),
				{"seasons_spent": 0}
			)
	return {"ok": true, "code": "", "reason": "", "lines": []}


func _guard_prep_context() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return _tal_fail("life_ended", "life_ended", "Succession or ended life is read-only.")
	var blk: Dictionary = pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind in ["life_over", "perk_pick", "mercy"]:
		return _tal_fail(
			"look_only_lock", bkind, str(blk.get("reason", "Locked while a blocking decision is waiting."))
		)
	return {"ok": true}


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
		for k in [
			"material_ids",
			"materials",
			"catalyst_id",
			"catalyst",
			"catalyst_ids",
			"current_market",
			"altar_level_eff",
			"seat_hall_success"
		]:
			if pd.has(k):
				opts[k] = pd[k]
	else:
		return _tal_fail(
			"invalid_params", "invalid draw_talisman params", "Invalid talisman draw request.", {"seasons_spent": 0}
		)
	var ev_start: int = _events.size()
	var r: Dictionary = talismans.draw(player, sheet(), rng, template_id, tier, opts)
	if not bool(r.ok):
		return _tal_fail(str(r.get("code", "")), str(r.get("reason", "")), str(r.message), {"seasons_spent": 0})
	if bool(r.get("success", false)):
		_codex_note(Codex.BOOK_RECIPES, template_id, CodexStore.LEVEL_KNOWN)
		if quests != null and str(r.get("item_id", "")) != "":
			quests.on_item_crafted(player, str(r.get("item_id", "")), season_index())
	else:
		_codex_note(Codex.BOOK_RECIPES, template_id, CodexStore.LEVEL_SEEN)
	var payload := {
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
	}
	_emit_event("talisman_drawn", payload)
	var lines: Array = [str(r.message)]
	_append_season_lines(lines, _pass_season(""))
	return payload.merged(
		{"ok": true, "code": "", "reason": "", "seasons_spent": 1, "events": _events_since(ev_start), "lines": lines}
	)


## Learns an owned `talisman_pattern` consumable (0 seasons; refused under Look-only lock when
## `pending_blocker().kind != "none"`). Records in `player.known_talisman_patterns` and `Codex`.
## Action. Returns {ok, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func learn_talisman_pattern(item_id: String) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = talismans.learn_pattern(
		player, item_id, {"sandbox_tainted": is_observer_mode() or is_sandbox_mode()}
	)
	if not bool(r.ok):
		return _tal_fail(str(r.get("code", "")), str(r.get("reason", "")), str(r.message), {"seasons_spent": 0})
	var pat_id: String = str(r.get("pattern_id", ""))
	var is_pb: bool = bool(r.get("is_phu_bao_pattern", false))
	_codex_note(Codex.BOOK_RECIPES, pat_id, CodexStore.LEVEL_KNOWN)
	_emit_event("talisman_pattern_learned", {"pattern_id": pat_id, "is_phu_bao_pattern": is_pb})
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"pattern_id": pat_id,
		"is_phu_bao_pattern": is_pb,
		"seasons": 0,
		"seasons_spent": 0,
		"events": _events_since(ev_start),
		"lines": [str(r.message)]
	}


## Resets all transient utility talisman toggles back to their defaults (Breakthrough `pha_canh`
## default ON on first pill attempt; Event Card & Travel departure toggles default OFF).
func _reset_utility_talisman_toggles() -> void:
	_breakthrough_pha_canh_override = null
	_event_talisman_toggles = {}
	_travel_talisman_toggles = {"use_suc_dia": false, "use_an_than": false}
	_fight_prep_talismans = {
		"offense_prep": {},
		"defense_prep": {},
		"phu_bao_armed": false,
		"combat_belt_pill": {},
		"combat_belt_pills": [],
		"beast_active": {},
		"deploy_overrides": {},
	}
	_fight_prep_choices = {}
	alchemy_brew_count = 0
	last_alchemy_brew_crit = false
	last_alchemy_brew_season = -1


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
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return _tal_fail(
			"life_ended", "life_ended", "Succession or ended life is read-only; utility talisman toggles are locked."
		)
	var ctx: String = str(params.get("context", "")).strip_edges().to_lower()
	var tpl: String = str(params.get("template_id", params.get("talisman_id", ""))).strip_edges()
	var on: bool = bool(params.get("on", true))
	var blk: Dictionary = pending_blocker()
	var blk_kind: String = str(blk.get("kind", "none"))
	var ev_start: int = _events.size()
	var tfail := func(code: String, reason: String, msg: String, extra: Dictionary = {}) -> Dictionary:
		return _tal_fail(code, reason, msg, {"context": ctx, "template_id": tpl, "on": false}.merged(extra, true))
	var tok := func(msg: String, extra: Dictionary = {}) -> Dictionary:
		return (
			{
				"ok": true,
				"code": "",
				"reason": "",
				"context": ctx,
				"template_id": tpl,
				"on": on,
				"events": _events_since(ev_start),
				"lines": [msg]
			}
			. merged(extra, true)
		)

	match ctx:
		"breakthrough":
			if blk_kind != "none":
				return tfail.call(
					"look_only_lock", blk_kind, str(blk.get("reason", "Locked while a blocking decision is waiting."))
				)
			if tpl != "pha_canh":
				return tfail.call(
					"invalid_talisman",
					"Only Realm-Breaking Talisman (pha_canh) applies to Breakthrough.",
					"Only Phá Cảnh Phù applies to Breakthrough."
				)
			if on:
				if player.talisman_used:
					return tfail.call(
						"already_used_this_step",
						"A Realm-Breaking Talisman has already been used on this realm step.",
						"A Phá Cảnh Phù has already been used on this realm step."
					)
				if Talismans.owned_talisman_qty(db, player.id, "pha_canh") <= 0:
					return tfail.call(
						"none_held", "No Realm-Breaking Talisman (pha_canh) held.", "No Phá Cảnh Phù held."
					)
			_breakthrough_pha_canh_override = on
			_emit_event("utility_talisman_toggled", {"context": ctx, "template_id": tpl, "on": on})
			return tok.call("Breakthrough Phá Cảnh Phù toggled %s." % ("ON" if on else "OFF"))
		"event":
			if blk_kind in ["mercy", "perk_pick", "life_over"]:
				return tfail.call(
					"look_only_lock", blk_kind, str(blk.get("reason", "Locked while a blocking decision is waiting."))
				)
			if not has_pending_event():
				return tfail.call("no_pending_event", "No active Event Card is waiting.", "No active event is waiting.")
			if tpl != "than_hanh" and tpl != "an_than":
				return tfail.call(
					"invalid_talisman",
					"Event Card toggles accept only than_hanh (flee) or an_than (hide).",
					"Only Thần Hành Phù or Ẩn Thân Phù may be toggled on an Event Card."
				)
			var choices: Array = Array(pending_event.get("choices", []))
			var choice_idx: int = int(params.get("choice_index", -1))
			if choice_idx >= choices.size():
				return tfail.call(
					"invalid_choice", "choice_index %d out of range" % choice_idx, "Invalid event choice index."
				)
			if choice_idx >= 0 and choice_idx < choices.size():
				var tgt_ch: Variant = choices[choice_idx]
				if tgt_ch is Dictionary and bool((tgt_ch as Dictionary).get("locked", false)):
					return tfail.call(
						"locked",
						"Choice %d is a locked special branch." % choice_idx,
						"That special branch is still locked.",
						{"choice_index": choice_idx}
					)
			if on:
				var matches_ch := func(cd: Dictionary) -> bool:
					var chk: Dictionary = Dictionary(cd.get("check", {"type": "none"}))
					var lbl: String = str(cd.get("label", ""))
					return (
						EventResolver.is_flee_check(chk, lbl)
						if tpl == "than_hanh"
						else EventResolver.is_hide_check(chk, lbl)
					)
				if choice_idx >= 0:
					if not matches_ch.call(choices[choice_idx] as Dictionary):
						return tfail.call(
							"check_mismatch",
							"%s does not apply to this check." % tpl,
							"%s does not apply to this event check." % tpl,
							{"choice_index": choice_idx}
						)
				elif not choices.any(
					func(rc): return rc is Dictionary and not bool(rc.get("locked", false)) and matches_ch.call(rc as Dictionary)
				):
					return tfail.call(
						"check_mismatch",
						"%s has no matching check on the active Event Card." % tpl,
						"%s does not apply to any choice on this event." % tpl,
						{"choice_index": -1}
					)
				if Talismans.owned_talisman_qty(db, player.id, tpl) <= 0:
					return tfail.call(
						"none_held", "No %s held." % tpl, "No %s held." % tpl, {"choice_index": choice_idx}
					)
			if choice_idx >= 0:
				if not (_event_talisman_toggles.get("by_choice", null) is Dictionary):
					_event_talisman_toggles["by_choice"] = {}
				var bc: Dictionary = _event_talisman_toggles["by_choice"] as Dictionary
				if not (bc.get(choice_idx, null) is Dictionary):
					bc[choice_idx] = {}
				(bc[choice_idx] as Dictionary)[tpl] = on
			else:
				_event_talisman_toggles[tpl] = on
			_emit_event(
				"utility_talisman_toggled", {"context": ctx, "template_id": tpl, "choice_index": choice_idx, "on": on}
			)
			return tok.call("Event Card %s toggled %s." % [tpl, "ON" if on else "OFF"], {"choice_index": choice_idx})
		"travel":
			if blk_kind != "none":
				return tfail.call(
					"look_only_lock", blk_kind, str(blk.get("reason", "Locked while a blocking decision is waiting."))
				)
			if tpl != "suc_dia" and tpl != "an_than":
				return tfail.call(
					"invalid_talisman",
					"Travel departure toggles accept only suc_dia or an_than.",
					"Only Súc Địa Phù or Ẩn Thân Phù may be toggled on departure."
				)
			if int(params.get("count", 1)) > 1:
				return tfail.call(
					"max_one_per_departure",
					"At most 1 %s may be armed per departure." % tpl,
					"At most 1 %s may be armed per departure." % tpl
				)
			var is_tp: bool = (
				bool(params.get("is_teleport", false)) or str(params.get("how", params.get("mode", ""))) == "teleport"
			)
			if tpl == "suc_dia" and on and is_tp:
				return tfail.call(
					"teleport_forbidden",
					"Earth-Shrinking Talisman (suc_dia) cannot be used on Teleport Array routes.",
					"Súc Địa Phù cannot be used on Teleport Arrays."
				)
			if on and Talismans.owned_talisman_qty(db, player.id, tpl) <= 0:
				return tfail.call("none_held", "No %s held." % tpl, "No %s held." % tpl)
			_travel_talisman_toggles["use_" + tpl] = on
			_emit_event("utility_talisman_toggled", {"context": ctx, "template_id": tpl, "on": on})
			return tok.call(
				"Travel %s toggled %s." % [tpl, "ON" if on else "OFF"],
				{"toggles": _travel_talisman_toggles.duplicate(true)}
			)
		_:
			return tfail.call(
				"invalid_context", "Unknown utility talisman context '%s'." % ctx, "Unknown utility talisman context."
			)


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
	var finish_slot := func(ev_payload: Dictionary, slot_out: Dictionary, msg: String) -> Dictionary:
		sync_player()
		_bump_state_revision()
		_emit_event("talisman_loadout_updated", ev_payload)
		return {
			"ok": true, "code": "", "reason": "", "slot": slot_out, "events": _events_since(ev_start), "lines": [msg]
		}
	if is_unslot:
		if is_pb or str(params.get("slot_id", "")) == "phu_bao":
			if not bool(Talismans.unslot_phu_bao(player, "manual").ok):
				return _tal_fail("not_slotted", "no Phù Bảo slotted", "No Phù Bảo is currently slotted.")
			return finish_slot.call(
				{"action": "unslot", "is_phu_bao": true}, {}, "Unslotted Phù Bảo from Combat Pouch."
			)
		if not bool(Talismans.unslot_combat_talisman(player, tpl_id, "manual").ok):
			return _tal_fail(
				"not_slotted", "talisman '%s' is not slotted" % tpl_id, "Talisman '%s' is not slotted." % tpl_id
			)
		return finish_slot.call(
			{"action": "unslot", "template_id": tpl_id}, {}, "Unslotted %s from Combat Pouch." % tpl_id
		)
	var sl_opts: Dictionary = {"lock_active": false}
	if params.has("guard_spec"):
		sl_opts["guard_spec"] = params["guard_spec"]
	if params.has("free_slot"):
		sl_opts["free_slot"] = bool(params["free_slot"])
	if is_pb:
		if params.has("blind_auto_arm"):
			sl_opts["blind_auto_arm"] = bool(params["blind_auto_arm"])
		var r_pb: Dictionary = Talismans.slot_phu_bao(db, player, item_id, sl_opts)
		if not bool(r_pb.ok):
			return _tal_fail(
				"slot_refused", str(r_pb.get("reason", "")), str(r_pb.get("reason", "Cannot slot Phù Bảo."))
			)
		return finish_slot.call(
			{"action": "slot", "is_phu_bao": true, "item_id": item_id},
			Dictionary(r_pb.get("slot", {})).duplicate(true),
			"Slotted Phù Bảo in Combat Pouch."
		)
	var tier_val: int = int(params.get("tier", -1))
	if tier_val < 0 and item_id != "":
		tier_val = int(db.get_record("items", item_id).get("tier", 0))
	tier_val = maxi(0, tier_val)
	var r_sl: Dictionary = Talismans.slot_combat_talisman(db, player, gd, tpl_id, tier_val, sl_opts)
	if not bool(r_sl.ok):
		return _tal_fail("slot_refused", str(r_sl.get("reason", "")), str(r_sl.get("reason", "Cannot slot talisman.")))
	return finish_slot.call(
		{"action": "slot", "template_id": tpl_id, "tier": tier_val},
		Dictionary(r_sl.get("slot", {})).duplicate(true),
		"Slotted %s (T%d) in Combat Pouch." % [tpl_id, tier_val]
	)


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
			return _tal_fail("invalid_guard", "guard_spec must be an Array", "Invalid talisman guard specification.")
		new_guard = (params["guard_spec"] as Array).duplicate(true)
	elif params.has("guard_text"):
		new_guard = Talismans.parse_default_guard(str(params["guard_text"]))
	else:
		return _tal_fail("invalid_guard", "missing guard_spec or guard_text", "Missing guard specification.")
	var is_pb: bool = bool(params.get("is_phu_bao", false)) or str(params.get("slot_id", "")) == "phu_bao"
	var ev_payload: Dictionary = {"field": "guard_spec"}
	var msg: String = ""
	if is_pb:
		if player.slotted_phu_bao.is_empty() or str(player.slotted_phu_bao.get("item_id", "")) == "":
			return _tal_fail("not_slotted", "no Phù Bảo slotted", "No Phù Bảo is currently slotted.")
		player.slotted_phu_bao["guard_spec"] = new_guard.duplicate(true)
		ev_payload["is_phu_bao"] = true
		msg = "Updated Phù Bảo guard condition."
	else:
		var target_tpl: String = str(params.get("template_id", params.get("slot_id", ""))).strip_edges()
		var found_idx: int = -1
		for i in player.slotted_talismans.size():
			if (
				player.slotted_talismans[i] is Dictionary
				and str((player.slotted_talismans[i] as Dictionary).get("template", "")) == target_tpl
			):
				found_idx = i
				break
		if found_idx < 0:
			return _tal_fail(
				"not_slotted", "talisman '%s' is not slotted" % target_tpl, "Talisman '%s' is not slotted." % target_tpl
			)
		(player.slotted_talismans[found_idx] as Dictionary)["guard_spec"] = new_guard.duplicate(true)
		ev_payload["template_id"] = target_tpl
		msg = "Updated guard condition for %s." % target_tpl
	sync_player()
	_bump_state_revision()
	_emit_event("talisman_loadout_updated", ev_payload)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"guard_spec": new_guard.duplicate(true),
		"events": _events_since(ev_start),
		"lines": [msg]
	}


## Toggles persistent `blind_auto_arm` on the player's slotted Phù Bảo (0 seasons;
## refused under Look-only lock when `pending_blocker().kind != "none"`).
## Action. Returns {ok, code, reason, blind_auto_arm, events, lines}; a frontend calls it through run() (ADR-0006).
func set_phu_bao_blind_auto_arm(enabled_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard_talisman_action(false)
	if not bool(g.ok):
		return g
	var enabled: bool = (
		bool(enabled_or_params.get("enabled", enabled_or_params.get("blind_auto_arm", true)))
		if enabled_or_params is Dictionary
		else bool(enabled_or_params)
	)
	var ev_start: int = _events.size()
	var r: Dictionary = Talismans.set_phu_bao_blind_auto_arm(db, player, enabled, {"lock_active": false})
	if not bool(r.ok):
		return _tal_fail("not_slotted", str(r.get("reason", "")), str(r.get("reason", "No Phù Bảo slotted.")))
	sync_player()
	_bump_state_revision()
	_emit_event("talisman_loadout_updated", {"field": "blind_auto_arm", "blind_auto_arm": enabled})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"blind_auto_arm": enabled,
		"events": _events_since(ev_start),
		"lines": ["Phù Bảo Blind-Fight Auto-Arm set to %s." % ("ON" if enabled else "OFF")]
	}


## Sets or clears an opt-in Fight-Start Preparation talisman (`offense_prep` / `defense_prep`) for the
## upcoming Foreseen or Ambush encounter / Heavenly Tribulation (0 seasons; explicitly ALLOWED in-context
## when `pending_blocker().kind == "event"`, refused on `life_over` / `perk_pick` / `mercy`).
## Action. Returns {ok, code, reason, prep, events, lines}; a frontend calls it through run() (ADR-0006).
func set_fight_prep_talisman(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var slot_kind: String = str(params.get("kind", params.get("slot", ""))).strip_edges().to_lower()
	if slot_kind == "offense" or slot_kind == "prep_offense":
		slot_kind = "offense_prep"
	elif slot_kind == "defense" or slot_kind == "prep_defense":
		slot_kind = "defense_prep"
	if slot_kind != "offense_prep" and slot_kind != "defense_prep":
		return _tal_fail("invalid_kind", "kind must be offense_prep or defense_prep", "Invalid Fight Prep slot kind.")
	var ev_start: int = _events.size()
	var item_id: String = str(params.get("item_id", "")).strip_edges()
	var tpl_id: String = str(params.get("template_id", params.get("template", ""))).strip_edges()
	var tier_val: int = int(params.get("tier", -1))
	if item_id != "":
		var rec: Dictionary = db.get_record("items", item_id)
		if rec.is_empty() or str(rec.get("owner_id", "")) != player.id:
			return _tal_fail("invalid_item", "prep talisman item not owned", "Fight Prep talisman not owned.")
		if tpl_id == "":
			tpl_id = str(rec.get("template", ""))
		if tier_val < 0:
			tier_val = int(rec.get("tier", 0))
	if (tpl_id == "" and item_id == "") or (params.has("on") and not bool(params["on"])):
		_fight_prep_talismans[slot_kind] = {}
		tribulation_prep[slot_kind] = {}
		_bump_state_revision()
		_emit_event("fight_prep_updated", {"slot": slot_kind, "armed": false})
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"prep": _fight_prep_talismans.duplicate(true),
			"events": _events_since(ev_start),
			"lines": ["Cleared %s." % slot_kind]
		}
	tier_val = maxi(0, tier_val)
	var test_prep: Dictionary = {
		"situation": str(params.get("situation", "foreseen")), slot_kind: {"template": tpl_id, "tier": tier_val}
	}
	var chk: Dictionary = Talismans.validate_fight_prep(
		db, player, gd, test_prep, bool(params.get("has_shield_ward", _player_has_slotted_shield_ward()))
	)
	if not bool(chk.ok):
		return _tal_fail(
			"prep_refused", str(chk.get("reason", "")), str(chk.get("reason", "Fight Prep selection refused."))
		)
	var entry := {"template": tpl_id, "tier": tier_val, "item_id": item_id}
	_fight_prep_talismans[slot_kind] = entry
	tribulation_prep[slot_kind] = entry.duplicate(true)
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"slot": slot_kind, "template_id": tpl_id, "tier": tier_val, "armed": true})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"prep": _fight_prep_talismans.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Armed %s (T%d) for Fight Preparation." % [tpl_id, tier_val]]
	}


## Sets or clears opt-in Combat Belt Pills (up to `combat_belt_slot_cap`, default OFF) for the upcoming encounter
## (0 seasons; allowed in-context during Fight Preparation; MP-30 / Council P1 #10).
## Accepts either multi-pill `{"pills": [{item_id, recipe_id, quality}, ...]}` or legacy single-pill
## `{"item_id", "recipe_id", "quality", "on"}`.
## Action. Returns {ok, code, reason, prep, events, lines}; a frontend calls it through run() (ADR-0006).
func set_combat_belt_pill(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	if params.has("pills") and params["pills"] is Array:
		var cap: int = maxi(1, FighterCompiler.combat_belt_slot_cap(player, gd, db, null))
		var validated: Array = []
		var claimed_qty: Dictionary = {}
		var names: Array[String] = []
		for raw_p in params["pills"] as Array:
			if validated.size() >= cap:
				break
			if not (raw_p is Dictionary):
				continue
			var pdict: Dictionary = raw_p as Dictionary
			var pid_i: String = str(pdict.get("item_id", "")).strip_edges()
			if pid_i == "":
				continue
			var rec_i: Dictionary = db.get_record("items", pid_i)
			var avail_i: int = int(rec_i.get("qty", 1)) - int(claimed_qty.get(pid_i, 0))
			if (
				rec_i.is_empty()
				or str(rec_i.get("owner_id", "")) != player.id
				or str(rec_i.get("kind", "")) != "pill"
				or bool(rec_i.get("reserved", false))
				or avail_i <= 0
			):
				return _tal_fail("invalid_item", "combat belt pill not available", "Combat Belt Pill not available.")
			var tpl_i: String = str(rec_i.get("template", "")).strip_edges()
			if tpl_i == "" or FighterCompiler.combat_belt_recipe_spec(gd, tpl_i).is_empty():
				return _tal_fail("invalid_item", "pill not eligible for combat belt", "This pill cannot be carried on the Combat Belt.")
			claimed_qty[pid_i] = int(claimed_qty.get(pid_i, 0)) + 1
			var qual_i: int = clampi(int(rec_i.get("quality", int(pdict.get("quality", 0)))), 0, 3)
			validated.append({"item_id": pid_i, "recipe_id": tpl_i, "quality": qual_i})
			names.append(str(rec_i.get("name", tpl_i)))
		_fight_prep_talismans["combat_belt_pills"] = validated
		_fight_prep_talismans["combat_belt_pill"] = (validated[0] as Dictionary).duplicate(true) if not validated.is_empty() else {}
		_bump_state_revision()
		var first_d: Dictionary = validated[0] as Dictionary if not validated.is_empty() else {}
		_emit_event(
			"fight_prep_updated",
			{
				"slot": "combat_belt_pill",
				"item_id": str(first_d.get("item_id", "")),
				"recipe_id": str(first_d.get("recipe_id", "")),
				"count": validated.size(),
				"armed": not validated.is_empty(),
			}
		)
		var line_txt: String = (
			"Cleared Combat Belt Pill."
			if validated.is_empty()
			else "Armed %s on Combat Belt." % ", ".join(names)
		)
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"prep": _fight_prep_talismans.duplicate(true),
			"events": _events_since(ev_start),
			"lines": [line_txt]
		}
	var item_id: String = str(params.get("item_id", "")).strip_edges()
	var recipe_id: String = str(params.get("recipe_id", params.get("template", ""))).strip_edges()
	var quality: int = int(params.get("quality", 0))
	var turn_on: bool = bool(params.get("on", item_id != ""))
	if not turn_on or item_id == "":
		_fight_prep_talismans["combat_belt_pill"] = {}
		_fight_prep_talismans["combat_belt_pills"] = []
		_bump_state_revision()
		_emit_event("fight_prep_updated", {"slot": "combat_belt_pill", "armed": false})
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"prep": _fight_prep_talismans.duplicate(true),
			"events": _events_since(ev_start),
			"lines": ["Cleared Combat Belt Pill."]
		}
	var rec: Dictionary = db.get_record("items", item_id)
	if (
		rec.is_empty()
		or str(rec.get("owner_id", "")) != player.id
		or str(rec.get("kind", "")) != "pill"
		or bool(rec.get("reserved", false))
		or int(rec.get("qty", 1)) <= 0
	):
		return _tal_fail("invalid_item", "combat belt pill not available", "Combat Belt Pill not available.")
	var rec_tpl: String = str(rec.get("template", "")).strip_edges()
	if rec_tpl == "" or FighterCompiler.combat_belt_recipe_spec(gd, rec_tpl).is_empty():
		return _tal_fail("invalid_item", "pill not eligible for combat belt", "This pill cannot be carried on the Combat Belt.")
	recipe_id = rec_tpl
	quality = clampi(int(rec.get("quality", quality)), 0, 3)
	var entry := {"item_id": item_id, "recipe_id": recipe_id, "quality": quality}
	_fight_prep_talismans["combat_belt_pill"] = entry
	_fight_prep_talismans["combat_belt_pills"] = [entry.duplicate(true)]
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"slot": "combat_belt_pill", "item_id": item_id, "recipe_id": recipe_id, "armed": true})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"prep": _fight_prep_talismans.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Armed %s on Combat Belt." % str(rec.get("name", recipe_id))]
	}


## Multi-pill alias for [method set_combat_belt_pill] (Council P1 #10).
func set_combat_belt_pills(params: Dictionary) -> Dictionary:
	return set_combat_belt_pill(params)


## Sets the per-fight Phù Bảo Safety Latch (`SAFE` = false, `ARMED` = true) on Fight Preparation
## (0 seasons; explicitly ALLOWED in-context when `pending_blocker().kind == "event"`, refused on
## `life_over` / `perk_pick` / `mercy`).
## Action. Returns {ok, code, reason, armed, events, lines}; a frontend calls it through run() (ADR-0006).
func set_phu_bao_safety_latch(armed_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var armed: bool = (
		bool(armed_or_params.get("armed", armed_or_params.get("on", false)))
		if armed_or_params is Dictionary
		else bool(armed_or_params)
	)
	var ev_start: int = _events.size()
	if armed:
		if player.slotted_phu_bao.is_empty() or str(player.slotted_phu_bao.get("item_id", "")) == "":
			return _tal_fail("no_phu_bao", "no Phù Bảo slotted", "No Phù Bảo is slotted to arm.")
		var pb_it: Dictionary = db.get_record("items", str(player.slotted_phu_bao.get("item_id", "")))
		if pb_it.is_empty() or int(pb_it.get("charges", 0)) <= 0:
			return _tal_fail(
				"no_charges", "slotted Phù Bảo has 0 charges remaining", "Slotted Phù Bảo has no charges left."
			)
	_fight_prep_talismans["phu_bao_armed"] = armed
	tribulation_prep["phu_bao_armed"] = armed
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "phu_bao_armed", "armed": armed})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"armed": armed,
		"events": _events_since(ev_start),
		"lines": ["Phù Bảo Safety Latch set to %s." % ("ARMED" if armed else "SAFE")]
	}


func _pending_event_allows_foreseen_prep() -> bool:
	if not has_pending_event():
		return true
	var choices: Array = Array(pending_event.get("choices", []))
	for i in choices.size():
		var info: Dictionary = EventResolver.effective_choice_situation(player, db, pending_event, i)
		if bool(info.get("is_combat", false)) and str(info.get("situation", "")) == "foreseen":
			return true
	return false


## Clears all transient one-fight Fight Preparation overrides (`offense_prep`, `defense_prep`,
## `phu_bao_armed`, `combat_belt_pill(s)`, `beast_active`, `deploy_overrides`, and transient
## `_fight_prep_choices`) on fight settlement or explicit Fight Prep cancellation (0 seasons).
## Action. Returns {ok, prep, events, lines}; a frontend calls it through run() (ADR-0006).
func clear_fight_prep() -> Dictionary:
	var ev_start: int = _events.size()
	_fight_prep_talismans = {
		"offense_prep": {},
		"defense_prep": {},
		"phu_bao_armed": false,
		"combat_belt_pill": {},
		"combat_belt_pills": [],
		"beast_active": {},
		"deploy_overrides": {},
	}
	_fight_prep_choices = {}
	tribulation_prep.erase("offense_prep")
	tribulation_prep.erase("defense_prep")
	tribulation_prep.erase("phu_bao_armed")
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"cleared": true})
	return {
		"ok": true,
		"prep": _fight_prep_talismans.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Cleared temporary Fight Preparation overrides."],
	}


## Per-fight Foreseen War Room override toggling an owned Spirit Beast active/benched (0 seasons;
## WB-P1-02). Allowed during `"foreseen"` pending events (refused on `"ambush"` / `"blind"` or
## invalid/unowned beast). Stored on `_fight_prep_talismans["beast_active"]` and cleared on settlement.
## Action. Returns {ok, code, reason, beast_id, active, beast_active, prep, events, lines}; call through run().
func set_fight_prep_beast_active(beast_id: String, active: bool) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	if not _pending_event_allows_foreseen_prep():
		return _tal_fail(
			"not_foreseen_prep",
			"not_foreseen_prep",
			"Companion fight-prep overrides are only available during Foreseen preparation."
		)
	var rec: Dictionary = db.peek_record("people", beast_id)
	if (
		rec.is_empty()
		or not bool(rec.get("is_beast", false))
		or not bool(rec.get("alive", false))
		or str(rec.get("owner_id", "")) != player.id
		or not player.beasts.has(beast_id)
	):
		return _tal_fail("not_owned", "not_owned", "Beast %s is not an active owned Spirit Beast." % beast_id)
	var ev_start: int = _events.size()
	var beast_ov: Dictionary = Dictionary(_fight_prep_talismans.get("beast_active", {})).duplicate(true)
	var deploy_ov: Dictionary = Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).duplicate(true)
	if active:
		if player.has_capability(17):
			for raw_other in player.beasts:
				var obid: String = str(raw_other)
				if obid != beast_id:
					beast_ov[obid] = false
			for raw_col in player.insect_colonies:
				if raw_col is Dictionary:
					var ocid: String = str((raw_col as Dictionary).get("id", ""))
					if ocid != "":
						deploy_ov[ocid] = 0
		elif int(rec.get("realm_index", 0)) > player.realm_index:
			for raw_other in player.beasts:
				var obid: String = str(raw_other)
				if obid == beast_id:
					continue
				var orec: Dictionary = db.peek_record("people", obid)
				if orec.is_empty() or not bool(orec.get("alive", false)) or str(orec.get("owner_id", "")) != player.id:
					continue
				var eff_act: bool = bool(beast_ov[obid]) if beast_ov.has(obid) else bool(orec.get("active_in_combat", true))
				if eff_act and int(orec.get("realm_index", 0)) > player.realm_index:
					return _tal_fail(
						"cross_realm_beast_cap_reached",
						"cross_realm_beast_cap_reached",
						"Only one cross-realm (+1) Spirit Beast may be active in combat at once."
					)
	beast_ov[beast_id] = active
	_fight_prep_talismans["beast_active"] = beast_ov
	_fight_prep_talismans["deploy_overrides"] = deploy_ov
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "beast_active", "beast_id": beast_id, "active": active})
	var bname: String = str(rec.get("nickname", ""))
	if bname == "":
		bname = str(rec.get("name", beast_id))
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"beast_id": beast_id,
		"active": active,
		"beast_active": beast_ov.duplicate(true),
		"prep": _fight_prep_talismans.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Fight prep: %s set to %s." % [bname, "active" if active else "benched"]],
	}


## Per-fight Foreseen War Room override setting a Spirit Insect colony's combat deploy count (0 seasons;
## WB-P1-02). Allowed during `"foreseen"` pending events (refused on `"ambush"` / `"blind"`, dormant,
## heirloom-locked, or missing colony). Stored on `_fight_prep_talismans["deploy_overrides"]` and cleared on settlement.
## Action. Returns {ok, code, reason, colony_id, deploy_count, deploy_overrides, prep, events, lines}; call through run().
func set_fight_prep_colony_deploy(colony_id: String, count: int) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	if not _pending_event_allows_foreseen_prep():
		return _tal_fail(
			"not_foreseen_prep",
			"not_foreseen_prep",
			"Companion fight-prep overrides are only available during Foreseen preparation."
		)
	var col: Dictionary = colonies.find_colony(player, colony_id) if colonies != null else {}
	if col.is_empty():
		return _tal_fail("not_found", "not_found", "Colony %s not found." % colony_id)
	var max_cnt: int = maxi(0, int(col.get("count", 0)))
	var clamped: int = clampi(count, 0, max_cnt)
	if clamped > 0:
		if bool(col.get("heirloom_locked", false)) or int(col.get("tier", 0)) > player.realm_index + 1:
			return _tal_fail("heirloom_locked", "heirloom_locked", "Heirloom colony exceeds your realm and cannot deploy yet.")
		if str(col.get("mode", "maintain")) == "dormant":
			return _tal_fail("colony_dormant", "colony_dormant", "Cannot deploy a dormant colony in Fight Preparation.")
	var ev_start: int = _events.size()
	var beast_ov: Dictionary = Dictionary(_fight_prep_talismans.get("beast_active", {})).duplicate(true)
	var deploy_ov: Dictionary = Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).duplicate(true)
	if clamped > 0 and player.has_capability(17):
		for raw_other in player.beasts:
			var obid: String = str(raw_other)
			if obid != "":
				beast_ov[obid] = false
		for raw_col in player.insect_colonies:
			if raw_col is Dictionary:
				var ocid: String = str((raw_col as Dictionary).get("id", ""))
				if ocid != "" and ocid != colony_id:
					deploy_ov[ocid] = 0
	deploy_ov[colony_id] = clamped
	_fight_prep_talismans["beast_active"] = beast_ov
	_fight_prep_talismans["deploy_overrides"] = deploy_ov
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "deploy_overrides", "colony_id": colony_id, "deploy_count": clamped})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"colony_id": colony_id,
		"deploy_count": clamped,
		"deploy_overrides": deploy_ov.duplicate(true),
		"prep": _fight_prep_talismans.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Fight prep: colony %s deploy count set to %d." % [colony_id, clamped]],
	}


## Builds the effective `fight_prep` Dictionary passed to `FighterCompiler.compile()` for [param situation]
## (`"foreseen"`, `"ambush"`, or `"blind"`), merging armed talismans, per-fight Foreseen companion overrides,
## validated R8 preparation choices (`player.prep_choice_presets` overridden by `_fight_prep_choices`),
## `stored_jade_art`, and `si_chosen_tag`.
func _effective_fight_prep(situation: String = "foreseen") -> Dictionary:
	var out: Dictionary = _fight_prep_talismans.duplicate(true)
	if player == null or gd == null:
		return out
	var sit: String = situation.strip_edges().to_lower()
	if sit != "" and sit != "foreseen":
		out.erase("beast_active")
		out.erase("deploy_overrides")
	var active_choices: Dictionary = effective_prep_choices("foreseen" if sit == "" else sit)
	if not active_choices.is_empty():
		out["prep_choices"] = active_choices
	if player.stored_jade_art != "":
		out["stored_jade_art"] = player.stored_jade_art
	if player.si_chosen_tag != "":
		out["si_chosen_tag"] = player.si_chosen_tag
	return out


## Resolves the active, validated R8 pre-fight preparation choices for [param situation]
## (`player.prep_choice_presets` overridden by transient `_fight_prep_choices`, clamped to unlocked specs).
## Read-only. Never changes the world (ADR-0006 decision 1).
func effective_prep_choices(situation: String = "foreseen") -> Dictionary:
	var out: Dictionary = {}
	if player == null or gd == null:
		return out
	for raw_spec in DaoWay.available_prep_choices(player, gd, situation.strip_edges().to_lower()):
		var spec: Dictionary = raw_spec as Dictionary
		var sid: String = str(spec.get("id", ""))
		if sid == "":
			continue
		var candidate: Variant = (
			_fight_prep_choices[sid]
			if _fight_prep_choices.has(sid)
			else (player.prep_choice_presets[sid] if player.prep_choice_presets.has(sid) else spec.get("default"))
		)
		var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, candidate)
		if bool(chk.get("ok", false)):
			out[sid] = chk["value"]
		else:
			var mode_s: String = str(spec.get("mode", "single"))
			if mode_s == "int_range" and (candidate is int or candidate is float):
				out[sid] = clampi(int(candidate), int(spec.get("min", 0)), int(spec.get("max", 0)))
			elif mode_s == "multi" and candidate is Array:
				var chk2: Dictionary = DaoWay.validate_prep_choice_value(
					spec, (candidate as Array).slice(0, maxi(1, int(spec.get("max_picks", 1))))
				)
				out[sid] = chk2["value"] if bool(chk2.get("ok", false)) else spec.get("default", [])
			else:
				out[sid] = spec.get("default")
	return out


## Sets or clears a persistent R8 Pre-Fight Preparation Choice preset (`player.prep_choice_presets[source_id]`)
## and updates the active encounter choice override (0 seasons; allowed in-context when `pending_blocker().kind == "event"`).
## Pass `null` (or `""` on single-select) to clear the preset back to default.
## Action. Returns `{ok, code, reason, source_id, value, presets, events, lines}`; call through `run()` (ADR-0006).
func set_prep_choice_preset(source_id: String, choice_id: Variant) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var sid: String = source_id.strip_edges()
	if sid == "":
		return _tal_fail("invalid_source", "source_id is required", "Preparation choice source is required.")
	var spec: Dictionary = DaoWay.prep_choice_spec(player, gd, sid, "all")
	if spec.is_empty():
		return _tal_fail(
			"prep_choice_locked",
			"Preparation choice '%s' is not unlocked." % sid,
			"Preparation choice '%s' is not unlocked." % sid
		)
	var ev_start: int = _events.size()
	if (
		(choice_id == null)
		or (
			str(spec.get("mode", "single")) == "single"
			and choice_id is String
			and (choice_id as String).strip_edges() == ""
		)
	):
		player.prep_choice_presets.erase(sid)
		_fight_prep_choices.erase(sid)
		sync_player()
		_bump_state_revision()
		_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "cleared": true})
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"source_id": sid,
			"value": null,
			"presets": player.prep_choice_presets.duplicate(true),
			"events": _events_since(ev_start),
			"lines": ["Cleared preparation choice preset '%s'." % sid]
		}
	var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, choice_id)
	if not bool(chk.get("ok", false)):
		var err_r: String = str(chk.get("reason", "Invalid preparation choice value."))
		return _tal_fail("invalid_choice", err_r, err_r)
	var norm_val: Variant = chk["value"]
	player.prep_choice_presets[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	_fight_prep_choices[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "value": norm_val})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"source_id": sid,
		"value": norm_val,
		"presets": player.prep_choice_presets.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Set preparation choice '%s' = %s." % [sid, str(norm_val)]]
	}


## UI-friendly entry point for R8 Fight Preparation Choice updates: accepts either `(source_id, value)` or
## a single `{source_id, value, persist: bool = true}` Dictionary (matching `FightScreen.fight_prep_changed`).
## Action. Returns `{ok, code, reason, source_id, value, presets, events, lines}`; call through `run()` (ADR-0006).
func set_fight_prep_choice(source_id_or_params: Variant, value: Variant = null) -> Dictionary:
	var sid: String = (
		str(source_id_or_params.get("source_id", source_id_or_params.get("id", ""))).strip_edges()
		if source_id_or_params is Dictionary
		else str(source_id_or_params).strip_edges()
	)
	var val: Variant = (
		source_id_or_params.get("value", source_id_or_params.get("choice_id", null))
		if source_id_or_params is Dictionary
		else value
	)
	if bool(source_id_or_params.get("persist", true)) if source_id_or_params is Dictionary else true:
		return set_prep_choice_preset(sid, val)
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		var gr: String = _guard_reason(g)
		return {"ok": false, "code": gr, "reason": gr, "events": [], "lines": Array(g.get("lines", []))}
	var spec: Dictionary = DaoWay.prep_choice_spec(player, gd, sid, "all")
	if spec.is_empty():
		return _tal_fail(
			"prep_choice_locked",
			"Preparation choice '%s' is not unlocked." % sid,
			"Preparation choice '%s' is not unlocked." % sid
		)
	var chk: Dictionary = DaoWay.validate_prep_choice_value(spec, val)
	if not bool(chk.get("ok", false)):
		var err_r: String = str(chk.get("reason", "Invalid preparation choice value."))
		return _tal_fail("invalid_choice", err_r, err_r)
	var ev_start: int = _events.size()
	var norm_val: Variant = chk["value"]
	_fight_prep_choices[sid] = norm_val.duplicate(true) if norm_val is Array else norm_val
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "prep_choice", "source_id": sid, "value": norm_val})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"source_id": sid,
		"value": norm_val,
		"presets": player.prep_choice_presets.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Set encounter preparation choice '%s' = %s." % [sid, str(norm_val)]]
	}


## Applies Advisor's conservative R8 preparation preset for [param situation_or_params] (`"foreseen"`, `"ambush"`,
## or `"blind"`) to both `_fight_prep_choices` and `player.prep_choice_presets`.
## Action. Returns `{ok, code, reason, situation, presets, applied, events, lines}`; call through `run()` (ADR-0006).
func apply_advisor_prep_preset(situation_or_params: Variant = "foreseen") -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var sit: String = (
		(
			str(situation_or_params.get("situation", "foreseen"))
			if situation_or_params is Dictionary
			else str(situation_or_params)
		)
		. strip_edges()
		. to_lower()
	)
	if sit == "":
		sit = "foreseen"
	var rec: Dictionary = Advisor.recommend_prep_choices(player, gd, db, sit)
	var ev_start: int = _events.size()
	for sid in rec.keys():
		var v: Variant = rec[sid]
		player.prep_choice_presets[str(sid)] = v.duplicate(true) if v is Array else v
		_fight_prep_choices[str(sid)] = v.duplicate(true) if v is Array else v
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "advisor_preset", "situation": sit, "count": rec.size()})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"situation": sit,
		"presets": player.prep_choice_presets.duplicate(true),
		"applied": rec.duplicate(true),
		"events": _events_since(ev_start),
		"lines": ["Applied Advisor preparation preset (%d choice(s))." % rec.size()]
	}


## Sets or clears Si Đạo *Forget the Self* chosen tag (`player.si_chosen_tag`; R37).
## Allowed in-context during preparation; pass `""` to clear.
## Action. Returns `{ok, code, reason, tag, events, lines}`; call through `run()` (ADR-0006).
func set_si_chosen_tag(tag_or_params: Variant) -> Dictionary:
	var g: Dictionary = _guard_prep_context()
	if not bool(g.ok):
		return g
	var tag: String = (
		(str(tag_or_params.get("tag", "")) if tag_or_params is Dictionary else str(tag_or_params))
		. strip_edges()
		. to_lower()
	)
	if tag != "" and not DaoWay.held_effects(player, gd).has("Forget the Self"):
		return _tal_fail(
			"effect_not_held", "Requires Si Đạo node 'Forget the Self'.", "Requires Si Đạo node 'Forget the Self'."
		)
	var ev_start: int = _events.size()
	player.si_chosen_tag = tag
	sync_player()
	_bump_state_revision()
	_emit_event("fight_prep_updated", {"field": "si_chosen_tag", "tag": tag})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"tag": tag,
		"events": _events_since(ev_start),
		"lines": ["Set Si Đạo chosen tag to '%s'." % tag if tag != "" else "Cleared Si Đạo chosen tag."]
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
	if bool(ch.get("locked", false)):
		return {"ok": false, "code": "locked", "locked": true, "reason": "That special branch is still locked."}
	var chk: Dictionary = Dictionary(ch.get("check", {"type": "none"}))
	var lbl: String = str(ch.get("label", ""))
	var ev_kind: String = EventResolver.evade_check_kind(chk, lbl)
	var toggles: Dictionary = (
		(talisman_opts as Dictionary).duplicate(true)
		if talisman_opts is Dictionary
		else _effective_event_toggles_for(index)
	)
	var use_th: bool = (
		bool(toggles.get("than_hanh", false))
		and EventResolver.is_flee_check(chk, lbl)
		and Talismans.owned_talisman_qty(db, player.id, "than_hanh") > 0
	)
	var use_at: bool = (
		bool(toggles.get("an_than", false))
		and EventResolver.is_hide_check(chk, lbl)
		and Talismans.owned_talisman_qty(db, player.id, "an_than") > 0
	)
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
		"can_use_than_hanh":
		EventResolver.is_flee_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "than_hanh") > 0,
		"can_use_an_than":
		EventResolver.is_hide_check(chk, lbl) and Talismans.owned_talisman_qty(db, player.id, "an_than") > 0,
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
	for k in [
		"pattern_id",
		"material_ids",
		"materials",
		"catalyst_id",
		"catalyst",
		"catalyst_ids",
		"current_market",
		"art_def",
		"altar_level_eff",
		"seat_hall_success"
	]:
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
	if db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active cultivator."]}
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
	return _MultiRunner.multi_begin(self, kind, params)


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
	var has_boundary: bool = (
		opts.has("boundary_event")
		and opts["boundary_event"] is Dictionary
		and not (opts["boundary_event"] as Dictionary).is_empty()
	)
	var prev_boundary: bool = _boundary_event_pending
	if has_boundary:
		_boundary_event_pending = true
	var res: Dictionary = _MultiRunner.multi_step(self, opts)
	_boundary_event_pending = prev_boundary
	return res


## Resumes a paused stepped multi-season run (`retreat_until_ripe` or `seal_phu_bao`) or a detached
## persisted `sealing_job` after reload (time-and-turn.md Rules 7 & 8, talismans.md Rule 5d).
## Preserves edge-trigger latches and never re-triggers closed-door Season-1 warm-up.
## Action. Returns {ok, done, paused, stop_reason, seasons_spent, ...}; a frontend calls it through run() (ADR-0006).
func multi_continue() -> Dictionary:
	return _MultiRunner.multi_continue(self)


## Explicitly cancels an active Phù Bảo `sealing_job` (works whether `_multi_run` is attached OR
## detached after save/reload, including at `pending_resolution == true` BEFORE `Drawn`).
## Transitions to `Cancelled`: restores `reserved_ink` onto both `player.linh_thach` and
## `p_rec["linh_thach"]`, unflags & re-merges `reserved_items` by `stack_key`, clears `sealing_job = null`,
## burns `0` ink, and applies `0` `Sealing Exhaustion`.
## Action. Returns {ok, restored_ink, restored_items, seasons_spent: 0, lines, events};
## a frontend calls it through run() (ADR-0006).
func cancel_sealing_job(opts: Dictionary = {}) -> Dictionary:
	return _MultiRunner.cancel_sealing_job(self, opts)


func _analyze_retreat_until_ripe(recipe_id: String, is_preview: bool) -> Dictionary:
	return _MultiRunner.analyze_retreat_until_ripe(self, recipe_id, is_preview)


## W1 Root Death-Cleanup Hook (talismans.md Rule 5d, AC-TL-12b, EPIC.md W1):
## invoked by `_end_life()` immediately after `sync_player()` and `p_rec = db.get_record("people", player.id)`
## and strictly BEFORE `_settle_player_purse()`, `db.items_on_death()`, and Continue-mode estate holding.
## Restores `reserved_ink` onto BOTH `player.linh_thach` and `p_rec["linh_thach"]`, unflags/re-merges
## `reserved_items` by `stack_key`, clears `sealing_job = null`, burns 0 ink, and applies 0 exhaustion.
func _cancel_sealing_job_on_death(p_rec: Dictionary) -> void:
	_MultiRunner.cancel_sealing_job_on_death(self, p_rec)


func _finish_sealing_step(ev_start: int, seasons_spent: int, base_lines: Array, bchk: Dictionary = {}) -> Dictionary:
	return _MultiRunner.finish_sealing_step(self, ev_start, seasons_spent, base_lines, bchk)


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


func _comp_fail(reason: String, msg: String) -> Dictionary:
	return {
		"ok": false, "reason": _normalize_companion_reason(reason), "seasons_spent": 0, "events": [], "lines": [msg]
	}


func _comp_ok_instant(ev_start: int, msg: String, extra: Dictionary = {}, sync_mode: int = 2) -> Dictionary:
	if sync_mode == 2:
		_sync_and_rate()
	elif sync_mode == 1:
		sync_player()
	_bump_state_revision()
	return {"ok": true, "reason": "", "seasons_spent": 0, "events": _events_since(ev_start), "lines": [msg]}.merged(
		extra, true
	)


func _comp_ok_season(ev_start: int, msg: String, extra: Dictionary = {}, milestone_eid: String = "") -> Dictionary:
	var lines: Array = [msg]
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
	return {"ok": true, "reason": "", "seasons_spent": 1, "events": _events_since(ev_start), "lines": lines}.merged(
		extra, true
	)


## Shared companion action guard (Spirit Beasts #19 Rule 2, AC-SB-14a):
## refuses all 0-season and 1-season companion actions during ended/succession life, blocking modal events,
## or Mercy decisions (`event_waiting`), and refuses 1-season actions (`needs_season == true`)
## when `focus_yield_share < 0.50` in `0` seasons with `{ok: false, reason: "focus_low"}`.
func _guard_companion_action(needs_season: bool) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not bool(g.ok):
		return {
			"ok": false,
			"reason": _guard_reason(g),
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", []))
		}
	if playthrough_status == KarmicRules.STATUS_SUCCESSION or playthrough_status == KarmicRules.STATUS_ENDED:
		return _comp_fail("life_ended", "Succession or ended life is read-only; companion actions are locked.")
	if has_pending_event():
		return _comp_fail(
			"event_waiting",
			(
				"An event is waiting: '%s'. Use 'event' to read it and 'choose <n>'."
				% str(pending_event.get("title", "event"))
			)
		)
	if has_pending_mercy():
		return _comp_fail(
			"event_waiting",
			(
				"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
				% str(pending_mercy.get("title", "duel"))
			)
		)
	if needs_season:
		var fshare: float = InteractionRules.focus_yield_share(season_time_used)
		if fshare + 1e-6 < 0.50:
			return _comp_fail(
				"focus_low", "Not enough season focus remaining (%.0f%%; requires >= 50%%)." % (fshare * 100.0)
			)
	return {"ok": true, "reason": "", "lines": []}


## Toggles an owned Spirit Beast between combat-active and benched (0 seasons; enforces Rule 5 single
## active `+1` realm beast cap and Cap #17 1-click radio swap emitting `companion_auto_benched`).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func toggle_beast_active(beast_id: String, active: bool) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var rec: Dictionary = db.get_record("people", beast_id)
	if (
		rec.is_empty()
		or not bool(rec.get("is_beast", false))
		or not bool(rec.get("alive", false))
		or str(rec.get("owner_id", "")) != player.id
		or not player.beasts.has(beast_id)
	):
		return _comp_fail("not_owned", "Beast %s is not an active owned Spirit Beast." % beast_id)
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
				if (
					not orec.is_empty()
					and bool(orec.get("alive", false))
					and str(orec.get("owner_id", "")) == player.id
					and bool(orec.get("active_in_combat", true))
					and int(orec.get("realm_index", 0)) > player.realm_index
				):
					return _comp_fail(
						"cross_realm_beast_cap_reached",
						"Only one cross-realm (+1) Spirit Beast may be active in combat at once."
					)
	rec["active_in_combat"] = active
	db.sync_purse(beast_id)
	db.put("people", rec)
	BeastKeeper.enforce_combined_roster_guard(player, gd, db)
	_emit_event("companion_toggled", {"target_kind": "beast", "beast_id": beast_id, "active": active})
	var bname: String = str(rec.get("nickname", ""))
	if bname == "":
		bname = str(rec.get("name", beast_id))
	return _comp_ok_instant(
		ev_start,
		"%s is now %s." % [bname, "active in combat" if active else "benched"],
		{"beast_id": beast_id, "active": active, "auto_benched": auto_benched.duplicate(true)}
	)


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
	if (
		rec.is_empty()
		or not bool(rec.get("is_beast", false))
		or not bool(rec.get("alive", false))
		or str(rec.get("owner_id", "")) != player.id
		or not player.beasts.has(beast_id)
	):
		return _comp_fail("not_owned", "Beast %s is not an active owned Spirit Beast." % beast_id)
	if bool(rec.get("is_authored", false)) or str(rec.get("key", "")) != "" or str(rec.get("cast_key", "")) != "":
		return _comp_fail("authored_beast", "Authored Spirit Beasts cannot be renamed.")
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
	_emit_event("beast_renamed", {"beast_id": beast_id, "nickname": clean, "display_name": display_name})
	return _comp_ok_instant(
		ev_start,
		"Reset %s to its species name." % display_name if clean == "" else "Renamed Spirit Beast to %s." % clean,
		{"beast_id": beast_id, "nickname": clean, "display_name": display_name},
		0
	)


## Lets an owned linh thú go (0 seasons; immediate Violent Severance if Natal).
## Action. Returns {ok, reason, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func release_beast(beast_id: String, confirm_violent: bool = true) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var brec: Dictionary = db.get_record("people", beast_id)
	if not confirm_violent and not brec.is_empty() and bool(brec.get("is_natal", false)):
		return _comp_fail(
			"confirm_violent_required",
			"Releasing a Natal Spirit Beast triggers Violent Severance; pass confirm_violent=true to proceed."
		)
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.release_beast(player, sheet(), beast_id)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "not_owned")), str(r.get("message", "")))
	var was_natal: bool = bool(r.get("was_natal", false))
	_emit_event("beast_released", {"beast_id": beast_id, "was_natal": was_natal})
	if was_natal:
		_emit_event(
			"natal_severed",
			{
				"beast_id": beast_id,
				"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
				"tu_vi_lost": float(r.get("tu_vi_lost", 0.0))
			}
		)
	return _comp_ok_instant(
		ev_start,
		str(r.get("message", "")),
		{
			"was_natal": was_natal,
			"tam_ma_added": float(r.get("tam_ma_added", 0.0)),
			"tu_vi_lost": float(r.get("tu_vi_lost", 0.0))
		}
	)


## Switches an owned Spirit Insect colony's seasonal care mode (`"breed"`, `"maintain"`, `"dormant"`, 0 seasons).
## Action. Returns {ok, reason, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_mode(colony_id: String, new_mode: String, confirm_wake: bool = true) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	BeastKeeper.unlock_eligible_heirloom_colonies(player)
	var col: Dictionary = colonies.find_colony(player, colony_id)
	if not confirm_wake and not col.is_empty() and str(col.get("mode", "")) == "dormant" and new_mode != "dormant":
		return _comp_fail(
			"confirm_wake_required", "Waking a dormant colony charges upfront maintain feed; confirm to proceed."
		)
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_colony_mode(player, colony_id, new_mode)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var wake_fee: int = int(r.get("wake_fee_paid", 0))
	if wake_fee > 0 and player.has_capability(17) and int(col.get("deploy_count", 0)) > 0:
		var guard_res: Dictionary = BeastKeeper.enforce_cap17_auto_bench(player, gd, db)
		for b_cid in Array(guard_res.get("benched_colonies", [])):
			var s_cid: String = str(b_cid)
			var sid_b: String = str(colonies.find_colony(player, s_cid).get("species_id", s_cid))
			var sdef_b: Dictionary = colonies.species_def(sid_b)
			_emit_event(
				"companion_auto_benched",
				{
					"benched_kind": "colony",
					"benched_id": s_cid,
					"name": str(sdef_b.get("name_vi", sdef_b.get("name", sid_b))),
					"replaced_by_kind": str(guard_res.get("kept_kind", "")),
					"replaced_by_id": str(guard_res.get("kept_id", "")),
				}
			)
	_emit_event(
		"colony_mode_changed",
		{"colony_id": colony_id, "mode": str(r.get("mode", new_mode)), "changed": bool(r.get("changed", false))}
	)
	if wake_fee > 0:
		_emit_event(
			"colony_woken",
			{
				"colony_id": colony_id,
				"wake_fee_paid": wake_fee,
				"prepaid_feed_lt": int(r.get("prepaid_feed_lt", wake_fee))
			}
		)
	return _comp_ok_instant(
		ev_start, str(r.get("message", "")), {"mode": str(r.get("mode", new_mode)), "wake_fee_paid": wake_fee}
	)


## Moves an owned Spirit Insect colony by [param delta] (`-1` up / `+1` down) in priority order (0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func reorder_colony(colony_id: String, delta: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var idx: int = colonies.find_colony_index(player, colony_id)
	if idx < 0:
		return _comp_fail("not_found", "Colony %s not found." % colony_id)
	var ev_start: int = _events.size()
	var target: int = clampi(idx + delta, 0, maxi(0, player.insect_colonies.size() - 1))
	var r: Dictionary = colonies.reorder_colony(player, colony_id, target)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var to_i: int = int(r.get("index", target))
	_emit_event("colony_reordered", {"colony_id": colony_id, "from_index": idx, "to_index": to_i, "delta": delta})
	return _comp_ok_instant(
		ev_start, "Colony priority updated to #%d." % (to_i + 1), {"colony_id": colony_id, "index": to_i}
	)


## Sets an owned Spirit Insect colony's combat deployment count `deploy_count` (0 seasons; enforces
## `heirloom_locked`, `colony_dormant`, and Cap #17 1-click radio swap emitting `companion_auto_benched`).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_deploy(colony_id: String, deploy_count: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var col: Dictionary = colonies.find_colony(player, colony_id)
	if col.is_empty():
		return _comp_fail("not_found", "Colony %s not found." % colony_id)
	if deploy_count > 0:
		if bool(col.get("heirloom_locked", false)) or int(col.get("tier", 0)) > player.realm_index + 1:
			return _comp_fail("heirloom_locked", "Heirloom colony exceeds your realm and cannot deploy yet.")
		if str(col.get("mode", "maintain")) == "dormant":
			return _comp_fail("colony_dormant", "Wake the colony before deploying insects to combat.")
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_deploy_count(player, colony_id, deploy_count)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var clamped: int = int(r.get("deploy_count", 0))
	var auto_benched: Array = []
	if clamped > 0 and player.has_capability(17):
		auto_benched = _cap17_radio_bench_others("colony", colony_id)
		BeastKeeper.enforce_combined_roster_guard(player, gd, db)
	_emit_event("colony_deploy_changed", {"colony_id": colony_id, "deploy_count": clamped})
	return _comp_ok_instant(
		ev_start,
		"Colony deploy count set to %d." % clamped,
		{"colony_id": colony_id, "deploy_count": clamped, "auto_benched": auto_benched.duplicate(true)}
	)


## Sets an owned Spirit Insect colony's `breed_target` (`>= 0`; `0` disables auto-stop; 0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_breed_target(colony_id: String, target: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_breed_target(player, colony_id, target)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var v: int = int(r.get("breed_target", 0))
	_emit_event("colony_breed_target_changed", {"colony_id": colony_id, "breed_target": v})
	return _comp_ok_instant(
		ev_start, "Colony breed target set to %d." % v, {"colony_id": colony_id, "breed_target": v}, 1
	)


## Toggles `stone_substitute` (`3.5×` emergency diet shortfall payment) on an owned colony (0 seasons).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func set_colony_stone_substitute(colony_id: String, enabled: bool) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.set_stone_substitute(player, colony_id, enabled)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	_emit_event("colony_substitute_changed", {"colony_id": colony_id, "enabled": enabled})
	return _comp_ok_instant(
		ev_start,
		"Colony stone substitute %s." % ("enabled" if enabled else "disabled"),
		{"colony_id": colony_id, "stone_substitute": enabled},
		1
	)


## Culls surplus insects from an owned Spirit Insect colony down to [param keep_count] (0 seasons, 0 refund).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func cull_colony(colony_id: String, keep_count: int) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.cull_colony(player, colony_id, keep_count)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var cnt: int = int(r.get("count", keep_count))
	var dep: int = int(r.get("deploy_count", 0))
	_emit_event("colony_culled", {"colony_id": colony_id, "count": cnt, "deploy_count": dep})
	return _comp_ok_instant(
		ev_start,
		str(r.get("message", "")),
		{"colony_id": colony_id, "count": cnt, "deploy_count": dep, "refund_lt": 0, "refund_items": 0}
	)


## Permanently disbands an owned Spirit Insect colony (0 seasons, 0 stones / 0 items refunded).
## Action. Returns {ok, reason, events, lines, ...}; a frontend calls it through run() (ADR-0006).
func disband_colony(colony_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.disband_colony(player, colony_id)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	_emit_event("colony_disbanded", {"colony_id": colony_id})
	return _comp_ok_instant(
		ev_start, str(r.get("message", "")), {"colony_id": colony_id, "refund_lt": 0, "refund_items": 0}
	)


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
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var iid: String = str(r.get("item_id", ""))
	var price: int = int(r.get("price", 0))
	_emit_event(
		"sect_starter_companion_bought", {"sect_id": sect_id, "offer_kind": offer_kind, "item_id": iid, "price": price}
	)
	return _comp_ok_instant(
		ev_start,
		str(r.get("message", "")),
		{"sect_id": sect_id, "offer_kind": offer_kind, "item_id": iid, "price": price, "paid": int(r.get("paid", 0))},
		1
	)


## Hatches an owned `beast_egg` item into a Spirit Beast (1 season; Group 3 focus >= 50%; AC-SB-14a, AC-SB-16).
## Job. One at a time, off the main thread (ADR-0006).
func hatch_beast(egg_item_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.hatch_beast(
		player, sheet(), egg_item_id, {"tree": tree, "year": year, "sandbox_tainted": is_observer_mode() or is_sandbox_mode()}
	)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	if str(r.get("codex_entry", "")) != "":
		_codex_note(Codex.BOOK_BEASTS, str(r.get("codex_entry", "")), CodexStore.LEVEL_KNOWN)
	_record_milestone("beasts")
	var extra := {
		"beast_id": str(r.get("beast_id", "")),
		"family_id": str(r.get("family_id", "")),
		"auto_benched": bool(r.get("auto_benched", false))
	}
	_emit_event("beast_hatched", extra)
	return _comp_ok_season(ev_start, str(r.get("message", "")), extra)


## Attempts active 1-season deterministic Beast Advancement (Thú Đột Phá; Group 3 focus >= 50%; AC-SB-04, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func advance_beast(beast_id: String, material_selection: Array, ctx_override: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var ctx := {"game_seed": seed_value, "season_index": season_index(), "year": year}.merged(ctx_override, true)
	var r: Dictionary = beasts.advance_beast(player, sheet(), beast_id, material_selection, ctx)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var milestone_eid: String = ""
	var succeeded: bool = bool(r.get("success", false))
	var t_realm: int = int(r.get("target_realm", 0))
	var fuel_paid: int = int(r.get("fuel_paid", 0))
	if succeeded:
		_record_milestone("player_beast_advance")
		milestone_eid = _log("player_beast_advance", {"a": player.id, "b": beast_id})
		if milestone_eid != "":
			var ev_rec: Dictionary = db.get_record("events", milestone_eid)
			if not ev_rec.is_empty() and str(ev_rec.get("text", "")) == "player_beast_advance":
				ev_rec["text"] = str(r.get("message", ""))
		_emit_event(
			"beast_advanced",
			{"beast_id": beast_id, "target_realm": t_realm, "fuel_paid": fuel_paid, "milestone_event_id": milestone_eid}
		)
	else:
		_emit_event(
			"beast_advance_failed",
			{
				"beast_id": beast_id,
				"target_realm": t_realm,
				"fuel_paid": fuel_paid,
				"insight_pp": float(r.get("insight_pp", 0.0))
			}
		)
	return _comp_ok_season(
		ev_start,
		str(r.get("message", "")),
		{"success": succeeded, "beast_id": beast_id, "target_realm": t_realm, "fuel_paid": fuel_paid},
		milestone_eid
	)


## Forges a lifelong Blood-Soul Contract (Huyết Khế) with an owned Spirit Beast (1 season; focus >= 50%; AC-SB-05, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func bind_natal_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.bind_natal_beast(player, beast_id)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	_record_milestone("natal_beast_bound")
	_emit_event("natal_beast_bound", {"beast_id": beast_id})
	return _comp_ok_season(ev_start, str(r.get("message", "")), {"beast_id": beast_id})


## Safely dissolves a Blood-Soul Contract without losing the beast (1 season; focus >= 50%; AC-SB-05, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func unbind_natal_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.unbind_natal_beast(player, sheet(), beast_id)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var tm: float = float(r.get("tam_ma_added", 0.0))
	_emit_event("natal_beast_unbound", {"beast_id": beast_id, "tam_ma_added": tm})
	return _comp_ok_season(ev_start, str(r.get("message", "")), {"beast_id": beast_id, "tam_ma_added": tm})


## Treats an injured or low-loyalty owned Spirit Beast (1 season; focus >= 50%; AC-SB-11b, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func tend_beast(beast_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = beasts.tend_beast(player, beast_id)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var cost: int = int(r.get("cost", 0))
	_emit_event("beast_tended", {"beast_id": beast_id, "cost": cost, "loyalty": int(r.get("loyalty", 0))})
	return _comp_ok_season(ev_start, str(r.get("message", "")), {"beast_id": beast_id, "cost": cost})


## Feeds surplus monster cores (*Yêu Đan*) or matching-element Spirit Herbs directly to an owned living
## Spirit Beast via [method BeastKeeper.feed_beast_core] (0 seasons, zero LT minting).
## Action. Returns {ok, beast_id, item_id, qty_consumed, seasons_credited, prepaid_feed_seasons, loyalty_gain, loyalty, lines};
## a frontend calls it through run() (ADR-0006).
func feed_beast_core(beast_id: String, item_id: String, qty: int = 1) -> Dictionary:
	var g: Dictionary = _guard_companion_action(false)
	if not bool(g.ok):
		return g
	var r: Dictionary = beasts.feed_beast_core(player, beast_id, item_id, qty)
	if not bool(r.get("ok", false)):
		var rl: Array = Array(r.get("lines", []))
		return _comp_fail(str(r.get("reason", "cannot_feed")), str(rl[0]) if not rl.is_empty() else "Cannot feed beast.")
	_sync_and_rate()
	_emit_event(
		"beast_core_fed",
		{
			"beast_id": beast_id,
			"item_id": item_id,
			"qty_consumed": int(r.get("qty_consumed", 0)),
			"seasons_credited": int(r.get("seasons_credited", 0)),
			"loyalty": int(r.get("loyalty", 0)),
		}
	)
	return r


## Hatches an owned `insect_brood` item into a Spirit Insect Colony (1 season; focus >= 50%; AC-SB-07, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func hatch_insect(brood_item_id: String) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var r: Dictionary = colonies.hatch_insect(
		player,
		brood_item_id,
		{"season_index": season_index(), "year": year, "sandbox_tainted": is_observer_mode() or is_sandbox_mode()}
	)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	if str(r.get("codex_entry", "")) != "":
		_codex_note(Codex.BOOK_BEASTS, str(r.get("codex_entry", "")), CodexStore.LEVEL_KNOWN)
	_record_milestone("insect_colonies")
	var extra := {
		"colony_id": str(r.get("colony_id", "")),
		"species_id": str(r.get("species_id", "")),
		"auto_benched": bool(r.get("auto_benched", false))
	}
	_emit_event("insect_hatched", extra)
	return _comp_ok_season(ev_start, str(r.get("message", "")), extra)


## Performs active 1-season Devouring Evolution on a non-dormant Insect Colony (focus >= 50%; AC-SB-08, AC-SB-14a).
## Job. One at a time, off the main thread (ADR-0006).
func evolve_swarm(colony_id: String, material_selection: Array, ctx_override: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_companion_action(true)
	if not bool(g.ok):
		return g
	var ev_start: int = _events.size()
	var ctx := {"game_seed": seed_value, "season_index": season_index(), "year": year}.merged(ctx_override, true)
	var r: Dictionary = colonies.evolve_swarm(player, sheet(), colony_id, material_selection, ctx)
	if not bool(r.get("ok", false)):
		return _comp_fail(str(r.get("reason", "")), str(r.get("message", "")))
	var milestone_eid: String = ""
	var succeeded: bool = bool(r.get("success", false))
	var sov_awakened: bool = bool(r.get("sovereign_awakened", false))
	var t_tier: int = int(r.get("target_tier", 0))
	if sov_awakened:
		_record_milestone("player_swarm_sovereign")
		milestone_eid = _log("player_swarm_sovereign", {"a": player.id})
		if milestone_eid != "":
			var ev_rec: Dictionary = db.get_record("events", milestone_eid)
			if not ev_rec.is_empty() and str(ev_rec.get("text", "")) == "player_swarm_sovereign":
				ev_rec["text"] = "Trùng đàn của %s thức tỉnh Trùng Vương!" % player.name
	if succeeded:
		_emit_event(
			"swarm_evolved",
			{
				"colony_id": colony_id,
				"target_tier": t_tier,
				"count": int(r.get("count", 0)),
				"sovereign_awakened": sov_awakened,
				"milestone_event_id": milestone_eid
			}
		)
		if sov_awakened:
			_emit_event(
				"sovereign_awakened",
				{"colony_id": colony_id, "target_tier": t_tier, "milestone_event_id": milestone_eid}
			)
	else:
		_emit_event(
			"swarm_evolve_failed",
			{
				"colony_id": colony_id,
				"target_tier": t_tier,
				"count": int(r.get("count", 0)),
				"insight_pp": float(r.get("insight_pp", 0.0))
			}
		)
	return _comp_ok_season(
		ev_start,
		str(r.get("message", "")),
		{"success": succeeded, "colony_id": colony_id, "target_tier": t_tier, "sovereign_awakened": sov_awakened},
		milestone_eid
	)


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
		var young: Array = plots.filter(
			func(p): return float(planted[p].age) < float(gd.herb(planted[p].template).get("mature_years", 0.0))
		)
		for p in young:
			lines.append(
				(
					"Plot %d: %s is not mature yet (%.1f / %.0f năm); left in the ground. Use 'harvest %d' to force."
					% [
						int(p),
						planted[p].name,
						float(planted[p].age),
						float(gd.herb(planted[p].template).mature_years),
						int(p)
					]
				)
			)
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


## 1-click Harvest & Replant (`P2-4`): harvests [param plot_idx] and immediately replants the same herb
## template into that plot if a matching seed is owned or purchasable at the open home market (conserved via
## MoneyLedger). If replanting cannot occur, the harvest still succeeds cleanly.
## Action. Returns {ok, harvested, replanted, plot, herb_id, harvested_item_id, replanted_item_id, replant_reason, lines};
## a frontend calls it through run() (ADR-0006).
func harvest_and_replant(plot_idx: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if plot_idx < 0:
		return _fail("Specify a valid plot index to harvest and replant.", "invalid_plot")
	var planted: Dictionary = field.planted(player)
	if not planted.has(plot_idx):
		return _fail("Plot %d is empty." % plot_idx, "empty_plot")
	var herb_tpl: String = str(Dictionary(planted.get(plot_idx, {})).get("template", ""))
	var hr: Dictionary = field.harvest(player, plot_idx)
	if not bool(hr.get("ok", false)):
		return {
			"ok": false,
			"harvested": false,
			"replanted": false,
			"plot": plot_idx,
			"herb_id": herb_tpl,
			"harvested_item_id": "",
			"replanted_item_id": "",
			"replant_reason": str(hr.get("message", "")),
			"lines": [str(hr.get("message", "Cannot harvest plot."))],
		}
	if herb_tpl != "":
		_codex_note(Codex.BOOK_HERBS, herb_tpl, CodexStore.LEVEL_KNOWN)
	var harvested_id: String = str(hr.get("item_id", ""))
	var lines: Array = [str(hr.get("message", "Harvested plot %d." % plot_idx))]
	var replanted: bool = false
	var replanted_id: String = ""
	var replant_reason: String = ""
	if herb_tpl != "":
		var owned_seed: Dictionary = {}
		for raw_it in db.items_of(player.id):
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) == "seed" and str(it.get("template", "")) == herb_tpl:
				owned_seed = it
				break
		if not owned_seed.is_empty():
			var hf_rp: Dictionary = HerbFit.fit(gd, gd.herb(herb_tpl), db.get_record("places", player.home_id), db)
			if bool(hf_rp.get("plantable", false)):
				var s_qty: int = maxi(1, int(owned_seed.get("qty", 1)))
				if s_qty <= 1:
					db.remove("items", str(owned_seed.id))
				else:
					owned_seed["qty"] = s_qty - 1
					db.put("items", owned_seed)
				var new_herb: Dictionary = items.herb(herb_tpl, 0.0)
				new_herb["owner_id"] = player.id
				new_herb["plot"] = plot_idx
				replanted_id = db.add("items", new_herb)
				replanted = true
				lines.append("Replanted %s in plot %d from owned seed." % [str(gd.herb(herb_tpl).get("name", herb_tpl)), plot_idx])
			else:
				replant_reason = "not_plantable"
		else:
			var mkt_chk: Dictionary = field.home_market_access(player, market)
			if bool(mkt_chk.get("ok", false)):
				var pr: Dictionary = field.plant_seed(player, sheet(), herb_tpl, plot_idx)
				if bool(pr.get("ok", false)):
					replanted = true
					replanted_id = str(pr.get("item_id", ""))
					lines.append(str(pr.get("message", "")))
				else:
					replant_reason = str(pr.get("message", "cannot_replant"))
					lines.append(replant_reason)
			else:
				replant_reason = str(mkt_chk.get("reason", "market_closed"))
				lines.append(str(mkt_chk.get("message", "Home market unavailable to replant seed.")))
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"harvested": true,
		"replanted": replanted,
		"plot": plot_idx,
		"herb_id": herb_tpl,
		"harvested_item_id": harvested_id,
		"replanted_item_id": replanted_id,
		"replant_reason": replant_reason,
		"lines": lines,
	}


## Atomically applies [method Advisor.plant_plan]'s `recommended_steps` (guidance-layer.md Rule 4.6,
## AC-GL-14b, Scenario Warning W2; time-and-turn.md Rules 2 & 3). Pre-validates EVERY step (blocking
## modal guard, `can_apply_now`, W2 `seed_rarity_by_realm` + open-home-market gates, total
## `linh_thach >= seed_cost_lt`, plot bounds/occupancy sequence, item ownership, and `HerbFit.plantable`)
## strictly before mutating any plot or deducting any spirit stones via [MoneyLedger].
## Action. Returns {ok, reason, recipe_id, steps_applied, seed_cost_lt, lines}; a frontend calls it through run() (ADR-0006).
func apply_plant_plan(recipe_id: String = "") -> Dictionary:
	var fail_pp := func(reason: String, msg: Variant, rid: String = recipe_id, cost: int = 0) -> Dictionary:
		return {
			"ok": false,
			"reason": reason,
			"recipe_id": rid,
			"steps_applied": 0,
			"seed_cost_lt": cost,
			"lines": msg if msg is Array else [str(msg)]
		}
	var g: Dictionary = _guard_mutating()
	if not bool(g.ok):
		return fail_pp.call(_guard_reason(g), Array(g.get("lines", [])))
	if bool(gd.session().field.must_be_home) and player.location_id != player.home_id and not player.has_capability(14):
		return fail_pp.call(
			"not_at_home", "You must be at your động phủ (or hold Portable Cave Abode) to apply the plant plan."
		)
	var plan: Dictionary = Advisor.plant_plan(self, recipe_id)
	var resolved_rid: String = str(plan.get("recipe_id", recipe_id))
	if resolved_rid == "":
		return fail_pp.call("no_recipe", "No target breakthrough recipe available for a plant plan.", "")
	if bool(plan.get("w2_blocked", false)):
		var w2_r: String = str(plan.get("w2_block_reason", "market_closed"))
		return fail_pp.call(w2_r, "Cannot apply plant plan: seed purchase blocked (%s)." % w2_r, resolved_rid)
	var steps: Array = Array(plan.get("recommended_steps", []))
	if steps.is_empty():
		return fail_pp.call("nothing_to_apply", "Nothing to harvest or plant for the current plant plan.", resolved_rid)
	var sh: StatSheet = sheet()
	var n_plots: int = field.plot_count(player, sh)
	var home_place: Dictionary = db.get_record("places", player.home_id)
	var mkt_access: Dictionary = field.home_market_access(player, market)
	var sim_planted: Dictionary = {}
	var cur_planted: Dictionary = field.planted(player)
	for p_idx in cur_planted.keys():
		sim_planted[int(p_idx)] = str(cur_planted[p_idx].get("id", ""))
	var sim_harvested: Dictionary = {}
	var sim_used: Dictionary = {}
	var total_seed_cost: int = 0
	for raw_st in steps:
		if not (raw_st is Dictionary):
			return fail_pp.call("invalid_step", "Invalid plant plan step.", resolved_rid)
		var st: Dictionary = raw_st as Dictionary
		var op: String = str(st.get("op", ""))
		var plot: int = int(st.get("plot", -1))
		var tid: String = str(st.get("target_id", ""))
		if op == "harvest":
			if not sim_planted.has(plot):
				return fail_pp.call("plot_empty", "Plot %d is empty." % plot, resolved_rid)
			var cur_id: String = str(sim_planted[plot])
			if tid != "" and cur_id != tid:
				return fail_pp.call("plot_mismatch", "Plot %d does not hold item %s." % [plot, tid], resolved_rid)
			sim_planted.erase(plot)
			sim_harvested[cur_id] = true
		elif op == "plant_item" or op == "plant_seed":
			if plot < 0 or plot >= n_plots:
				return fail_pp.call("invalid_plot", "Plot %d is out of range." % plot, resolved_rid)
			if sim_planted.has(plot):
				return fail_pp.call("plot_occupied", "Plot %d is already occupied." % plot, resolved_rid)
			if op == "plant_item":
				if sim_used.has(tid):
					return fail_pp.call("duplicate_item", "Item %s referenced twice in plan." % tid, resolved_rid)
				var it: Dictionary = db.get_record("items", tid)
				if it.is_empty() or str(it.get("owner_id", "")) != player.id or str(it.get("kind", "")) != "herb":
					return fail_pp.call("invalid_item", "You do not own herb item %s." % tid, resolved_rid)
				if int(it.get("plot", -1)) >= 0 and not sim_harvested.has(tid):
					return fail_pp.call("item_already_planted", "Herb %s is already planted." % tid, resolved_rid)
				if not bool(HerbFit.fit(gd, gd.herb(str(it.get("template", ""))), home_place).get("plantable", false)):
					return fail_pp.call(
						"unplantable", "%s cannot grow at home." % str(it.get("name", tid)), resolved_rid
					)
				sim_planted[plot] = tid
				sim_used[tid] = true
			else:
				var hdef: Dictionary = gd.herb(tid)
				if hdef.is_empty():
					return fail_pp.call("unknown_herb", "Unknown herb '%s'." % tid, resolved_rid)
				if not field.is_seed_allowed_at_realm(tid, player.realm_index):
					return fail_pp.call(
						"seed_rarity_blocked",
						"%s seeds exceed your realm's rarity limit." % str(hdef.get("name", tid)),
						resolved_rid
					)
				if not bool(mkt_access.get("ok", false)):
					return fail_pp.call(
						str(mkt_access.get("reason", "market_closed")),
						str(mkt_access.get("message", "Home market is closed for seed purchases.")),
						resolved_rid
					)
				if not bool(HerbFit.fit(gd, hdef, home_place).get("plantable", false)):
					return fail_pp.call(
						"unplantable", "%s cannot grow at home." % str(hdef.get("name", tid)), resolved_rid
					)
				total_seed_cost += int(hdef.get("seed_price", 0))
				sim_planted[plot] = "__seed__"
		else:
			return fail_pp.call("invalid_step", "Unsupported plant plan op '%s'." % op, resolved_rid)
	if player.linh_thach < total_seed_cost:
		return fail_pp.call(
			"insufficient_linh_thach",
			"Plant plan seeds cost %d linh thạch; you have %d." % [total_seed_cost, player.linh_thach],
			resolved_rid,
			total_seed_cost
		)
	var lines: Array = []
	for raw_st in steps:
		var st: Dictionary = raw_st as Dictionary
		var op: String = str(st.get("op", ""))
		var plot: int = int(st.get("plot", -1))
		var tid: String = str(st.get("target_id", ""))
		if op == "harvest":
			var tpl_h: String = str(field.planted(player).get(plot, {}).get("template", ""))
			var hr: Dictionary = field.harvest(player, plot)
			lines.append(str(hr.message))
			if bool(hr.ok) and tpl_h != "":
				_codex_note(Codex.BOOK_HERBS, tpl_h, CodexStore.LEVEL_KNOWN)
		elif op == "plant_item":
			lines.append(str(field.transplant(player, sh, tid, plot).message))
		elif op == "plant_seed":
			lines.append(str(field.plant_seed(player, sh, tid, plot).message))
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "",
		"recipe_id": resolved_rid,
		"steps_applied": steps.size(),
		"seed_cost_lt": total_seed_cost,
		"lines": lines
	}


## Eats a pill or uses a treasure. [param element] is the player's pick for a Linh Căn Quả;
## without a valid one the fruit is kept and the answer lists the choices.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func use_item(item_id: String, element: String = "") -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var raw_item: Dictionary = db.get_record("items", item_id)
	if raw_item.get("kind", "") == "treasure":
		var tpl_id: String = str(raw_item.get("template", ""))
		var t: Dictionary = TreasureEffects.use(
			player, gd, db, rng, item_id, element, {"abs_season": season_index()}
		)
		if t.has("unseal_item"):
			return _fail("The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired).")
		if t.has("dao_glimpse_slip"):
			return _use_dao_glimpse_slip(Dictionary(t["dao_glimpse_slip"]))
		if t.has("dao_slip_mode"):
			var slip_lines: Array = [str(t.get("message", ""))]
			var slip_wid: String = str(t.get("way_id", ""))
			var tv_res_v: Variant = t.get("tu_vi_res", null)
			if tv_res_v is Dictionary:
				var tv_res: Dictionary = tv_res_v as Dictionary
				if int(tv_res.get("stages", 0)) > 0:
					slip_lines.append(
						(
							"  Stage up! Now %s (+%d Đạo Đồ points)."
							% [gd.realm_label(player.realm_index, player.stage), int(tv_res.get("tree_points", 0))]
						)
					)
				if bool(tv_res.get("bottleneck", false)):
					slip_lines.append("  Bình cảnh reached.")
			_record_milestone("dao_slip_resonance")
			db.log_event(
				year,
				season,
				"dao_slip_resonance",
				"%s resonated with a Dao Comprehension Slip." % player.name,
				[player.id],
				[player.location_id] if player.location_id != "" else [],
				[],
				{
					"way_id": slip_wid,
					"mode": str(t.get("dao_slip_mode", "")),
					"text_key": "history.dao_slip_resonance",
					"text_params": {"actor": player.name},
				}
			)
			_sync_and_rate()
			var out_res := {
				"ok": true, "dao_slip_mode": str(t.get("dao_slip_mode", "")), "way_id": slip_wid, "lines": slip_lines
			}
			if t.has("tree_points"):
				out_res["tree_points"] = int(t["tree_points"])
			if t.has("tu_vi"):
				out_res["tu_vi"] = float(t["tu_vi"])
			return out_res
		if t.get("needs_element", false):
			return {
				"ok": false,
				"needs_element": true,
				"options": t.options,
				"lines":
				TreasureEffects.preview_lines(
					player,
					gd,
					t.options,
					item_id,
					str(t.get("preview_kind", "add_element")),
					Dictionary(t.get("preview_fx", {}))
				)
			}
		var out_lines: Array = [t.message]
		if t.ok:
			_log_root_changes("player_linh_can_changed", t.changes)
			if not Array(t.get("changes", [])).is_empty():
				_record_milestone("player_linh_can_changed")
			_codex_note_player_variants()
			if tpl_id != "":
				_codex_note(Codex.BOOK_ITEMS, tpl_id, CodexStore.LEVEL_KNOWN)
			if float(t.get("tu_vi", 0.0)) > 0.0:
				var tres: Dictionary = CultivationRules.add_tu_vi(player, gd, float(t.tu_vi))
				if int(tres.get("stages", 0)) > 0:
					out_lines.append(
						(
							"  Stage up! Now %s (+%d Đạo Đồ points)."
							% [gd.realm_label(player.realm_index, player.stage), int(tres.get("tree_points", 0))]
						)
					)
				if bool(tres.get("bottleneck", false)):
					out_lines.append("  Bình cảnh reached.")
				if bool(tres.get("reached_pinnacle", false)):
					out_lines.append_array(_on_pinnacle_reached(false))
		_sync_and_rate()
		var out_t := {"ok": t.ok, "lines": out_lines}
		if t.has("reason"):
			out_t["reason"] = str(t["reason"])
		if t.has("tu_vi"):
			out_t["tu_vi"] = float(t["tu_vi"])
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
			lines.append(
				(
					"  Stage up! Now %s (+%d Đạo Đồ points)."
					% [gd.realm_label(player.realm_index, player.stage), res.tree_points]
				)
			)
		if res.bottleneck:
			lines.append("  Bình cảnh reached.")
		if bool(res.get("reached_pinnacle", false)):
			lines.append_array(_on_pinnacle_reached(false))
	_sync_and_rate()
	return {"ok": r.ok, "lines": lines}


## Resolves a Dao Comprehension Slip (`dao_slip`) glimpse handoff from [TreasureEffects]:
## rolls a keyed offer pinning [code]way_id[/code] as Card #1 (`0` draws on `session.rng`),
## consumes the slip, opens [member pending_way_glimpse], and logs the WorldDB event.
func _use_dao_glimpse_slip(spec: Dictionary, focus_category: String = "") -> Dictionary:
	var item_id: String = str(spec.get("item_id", ""))
	var item_name: String = str(spec.get("item_name", "Đạo Giản"))
	var way_id: String = str(spec.get("way_id", "")).strip_edges()
	var eff_focus: String = focus_category.strip_edges()
	if eff_focus == "":
		eff_focus = str(spec.get("focus_category", "")).strip_edges()
	var slot_key: String = str(spec.get("slot_key", "")).strip_edges()
	if slot_key == "":
		slot_key = DaoWay.glimpse_slot_key(player, gd)
	if slot_key == "":
		return _fail(
			"Your Dao Glimpse (Ngộ Đạo) for this realm is already spent; keep %s for your next realm." % item_name,
			"glimpse_already_used"
		)
	var offer_ids: Array = _roll_slip_glimpse_offer(slot_key, way_id, eff_focus)
	if offer_ids.is_empty():
		return _fail("No eligible Ways remain to glimpse with %s." % item_name, "no_eligible_ways")
	db.remove("items", item_id)
	var src_ev: String = ("dao_slip:" + way_id) if way_id != "" else "dao_slip"
	var glimpse_payload := {"realm": player.realm_index, "offer": offer_ids.duplicate(), "source_event": src_ev}
	if slot_key == DaoWay.AVATAR_GLIMPSE_KEY:
		glimpse_payload["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
	if eff_focus != "":
		glimpse_payload["focus_category"] = eff_focus
	pending_way_glimpse = glimpse_payload.duplicate(true)
	db.log_event(
		year,
		season,
		"dao_glimpse_slip",
		"%s studied %s, drawing a Dao Glimpse." % [player.name, item_name],
		[player.id],
		[player.location_id] if player.location_id != "" else [],
		[],
		{
			"way_id": way_id,
			"offer": offer_ids.duplicate(),
			"realm": player.realm_index,
			"text_key": "history.dao_glimpse_slip",
			"text_params": {"actor": player.name, "item": item_name},
		}
	)
	_events.append(glimpse_payload.merged({"kind": "dao_glimpse"}, true))
	_sync_and_rate()
	var offer_names: Array = offer_ids.map(func(wid): return str(DaoWay.way(gd, str(wid)).get("name", wid)))
	return {
		"ok": true,
		"dao_glimpse": pending_way_glimpse.duplicate(true),
		"lines": ["You study %s. Glimpse of The Way (Ngộ Đạo): %s" % [item_name, ", ".join(offer_names)]]
	}


## Rolls a deterministic keyed glimpse offer (`0` draws on `session.rng`), delegating to
## [method DaoWay.roll_glimpse_offer] with `preferred_ways` and optional `focus_category` attunement
## (`T2-06`) when supported, and otherwise pinning [param way_id] as Card #1 via keyed Fisher-Yates.
func _roll_slip_glimpse_offer(slot_key: String, way_id: String, focus_category: String = "") -> Array:
	var seed_str: String = str(seed_value)
	var fcat: String = focus_category.strip_edges()
	var pref_idx: int = -1
	var slot_idx: int = -1
	var db_idx: int = -1
	var focus_idx: int = -1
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
					elif aname == "db":
						db_idx = i
					elif aname == "focus_category":
						focus_idx = i
				break
	if way_id == "":
		if dao_script != null and slot_idx == 6 and db_idx == 7 and focus_idx == 8:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [], "", slot_key, db, fcat))
		if dao_script != null and slot_idx == 6 and db_idx == 7:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [], "", slot_key, db))
		if dao_script != null and slot_idx == 6:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [], "", slot_key))
		if dao_script != null and slot_idx == 4:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, slot_key))
		if dao_script != null:
			return Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0))
		return DaoWay.roll_glimpse_offer(player, gd, seed_str, 0)
	if dao_script != null and pref_idx == 4 and slot_idx == 6 and db_idx == 7 and focus_idx == 8:
		var res8: Array = Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [way_id], "", slot_key, db, fcat))
		if not res8.is_empty():
			return res8
	elif dao_script != null and pref_idx == 4 and slot_idx == 6 and db_idx == 7:
		var res7: Array = Array(dao_script.call("roll_glimpse_offer", player, gd, seed_str, 0, [way_id], "", slot_key, db))
		if not res7.is_empty():
			return res7
	elif dao_script != null and pref_idx == 4 and slot_idx == 6:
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
		(
			lines
			. append(
				(
					"  Warning: it is past your extra slots (%d); it adds nothing until a slot frees up (thần thức %.0f opens the next)."
					% [p.extra_limit, EquipSlots.next_slot_than_thuc(player, gd, sheet())]
				)
			)
		)
	return {"ok": true, "lines": lines}


## Attunes an active equipped non-0/0 pháp bảo as the player's Natal Treasure (Bản Mệnh Pháp Bảo; Artifact Refining rule 9).
## Consumes 1 season (Group 3 focus >= 50%; 0 RNG draws from attunement itself) and skips Step 9b during the attunement
## season so natal_seasons == 0 immediately after attunement. Switching replaces the old bond and resets natal_seasons to 0
## with +0 heart_demon.
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func attune_natal(item_id: String) -> Dictionary:
	var g: Dictionary = _guard_refining_event()
	if not g.ok:
		return g
	var r: Dictionary = refinery.attune_natal(
		player, sheet(), item_id, {"event_waiting": false, "pending_mercy": false, "season_time_used": season_time_used}
	)
	if not bool(r.ok):
		return _ref_fail(r)
	_record_milestone("natal_attuned")
	var lines: Array = [str(r.message)]
	var p: Dictionary = _pass_season("")
	if not life_over:
		_sync_and_rate()
	_append_season_lines(lines, p)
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
	if not item.is_empty() and item.owner_id == player.id and item.kind == "diagram_manual":  # a formation manual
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
	var before: Dictionary = {
		"main": player.main_tech, "second": player.second_tech, "aux": player.aux_tech.duplicate()
	}
	var r: Dictionary = CongPhap.set_slot(player, gd, slot, index, key)
	if not r.ok:
		return {"ok": false, "lines": [r.reason]}
	var cap: float = CultivationRules.lifespan(player, gd, sheet()).total
	if cap <= player.age and not confirm:
		player.main_tech = before.main
		player.second_tech = before.second
		player.aux_tech = before.aux
		return {
			"ok": false,
			"needs_confirm": true,
			"lines": ["Your lifespan falls to %d; you are %d: you will die of old age." % [int(cap), int(player.age)]]
		}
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


func _save_diagram_layout(diagram_id: String, norm_slot: String, placement: Array) -> void:
	if player == null or diagram_id == "" or not (placement is Array):
		return
	for i in player.known_diagrams.size():
		if not (player.known_diagrams[i] is Dictionary):
			continue
		var kd: Dictionary = player.known_diagrams[i] as Dictionary
		if str(kd.get("id", "")) != diagram_id:
			continue
		var saved: Dictionary = Dictionary(kd.get("saved_placements", {})).duplicate(true)
		saved[norm_slot] = placement.duplicate(true)
		kd["saved_placements"] = saved
		kd["saved_placement"] = placement.duplicate(true)
		player.known_diagrams[i] = kd
		return


func _load_diagram_layout(diagram_id: String, norm_slot: String, rec: Dictionary, l_eff: int) -> Dictionary:
	if player == null or diagram_id == "" or rec.is_empty():
		return {"found": false, "placement": []}
	var raw_saved: Variant = null
	for kd_v in player.known_diagrams:
		if not (kd_v is Dictionary):
			continue
		var kd: Dictionary = kd_v as Dictionary
		if str(kd.get("id", "")) != diagram_id:
			continue
		var by_slot: Variant = kd.get("saved_placements", null)
		if by_slot is Dictionary and (by_slot as Dictionary).has(norm_slot) and (by_slot as Dictionary)[norm_slot] is Array:
			raw_saved = (by_slot as Dictionary)[norm_slot]
		elif kd.get("saved_placement", null) is Array:
			raw_saved = kd["saved_placement"]
		break
	if not (raw_saved is Array):
		return {"found": false, "placement": []}
	var pool_ids: Dictionary = {}
	for pa in _diagram_pool():
		if pa is Dictionary:
			pool_ids[str((pa as Dictionary).get("id", ""))] = true
	var nodes: Array = Array(rec.get("nodes", []))
	var src: Array = raw_saved as Array
	var out: Array = []
	out.resize(nodes.size())
	var seen_arts: Dictionary = {}
	for ni in nodes.size():
		var aid: String = str(src[ni]) if ni < src.size() and src[ni] != null else ""
		if (
			aid != ""
			and Diagrams.is_open(nodes[ni] as Dictionary, l_eff)
			and pool_ids.has(aid)
			and not seen_arts.has(aid)
		):
			out[ni] = aid
			seen_arts[aid] = true
		else:
			out[ni] = ""
	return {"found": true, "placement": out}


## Q4b (guidance-layer.md Rule 6, formations.md Rule 9 / OQ #8, AC-GL-16; `T2-02`): sets the player's
## `"foreseen"` or `"ambush"` combat formation diagram preset to known diagram [param id] ("" clears to Plain Row).
## Persists and restores per-diagram custom art placements on `player.known_diagrams` across swaps, and passes
## `placed_arts_count` to `diagram_check()` so partial-fill diagrams are supported cleanly.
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
	var existing_preset: Dictionary = (
		Diagrams.player_foreseen_preset(player)
		if norm_slot == "foreseen"
		else Diagrams.player_ambush_preset(player)
	)
	var prev_id: String = str(existing_preset.get("id", ""))
	if id == "":
		if prev_id != "" and existing_preset.get("placement", null) is Array:
			_save_diagram_layout(prev_id, norm_slot, existing_preset["placement"] as Array)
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
	var l_eff: int = Diagrams.level_eff(
		gd, level, player.skill_level("tran_phap"), player.has_capability(15), int(rec.get("max_level", 99))
	)
	var preserve_custom: bool = (
		prev_id == id
		and existing_preset.get("placement", null) is Array
	)
	var pl: Array = []
	if preserve_custom:
		pl = (existing_preset["placement"] as Array).duplicate(true)
	else:
		var restored: Dictionary = _load_diagram_layout(id, norm_slot, rec, l_eff)
		if bool(restored.get("found", false)):
			pl = Array(restored.get("placement", [])).duplicate(true)
			preserve_custom = true
		else:
			pl = Array(Diagrams.place(rec, _diagram_pool(), l_eff).placement)
	var placed_override: int = Diagrams.placed_count(rec, pl, l_eff)
	var check: Dictionary = diagram_check(rec, level, placed_override)
	if not bool(check.ok):
		return {"ok": false, "lines": [str(check.reason)]}
	# Persist outgoing & incoming saved layouts strictly AFTER replacement validation succeeds (Codex NEW-P3-03).
	if prev_id != "" and prev_id != id and existing_preset.get("placement", null) is Array:
		_save_diagram_layout(prev_id, norm_slot, existing_preset["placement"] as Array)
	_save_diagram_layout(id, norm_slot, pl)
	if norm_slot == "foreseen":
		var lay: bool = (
			bool(lay_opt)
			if lay_opt != null
			else bool(player.diagram_preset_foreseen.get("lay", player.diagram.get("lay", true)))
		)
		player.diagram_preset_foreseen = {"id": id, "level": level, "placement": pl, "lay": lay}
		player.diagram = player.diagram_preset_foreseen.duplicate(true)
		_sync_and_rate()
		_bump_state_revision()
	else:
		player.diagram_preset_ambush = {"id": id, "level": level, "placement": pl, "lay": false}
		sync_player()
		_bump_state_revision()
	return {
		"ok": true,
		"preset": norm_slot,
		"restored_layout": preserve_custom,
		"placed_arts_count": placed_override,
		"lines": ["%s set as your %s formation." % [str(rec.get("name", id)), norm_slot]]
	}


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
## raise_cost(grade, target) linh thạch (its materials are not in the game yet).
## Read-only. Never changes the world (ADR-0006 decision 1).
func diagram_raise_check(id: String) -> Dictionary:
	if gd == null or player == null:
		return {"ok": false, "reason": "No active cultivator.", "cost": 0, "target": 0, "cap": 0}
	var rec: Dictionary = Diagrams.record_of(gd, id)
	var known: Array = player.known_diagrams.filter(func(k): return str(k.id) == id)
	if rec.is_empty() or known.is_empty():
		return {"ok": false, "reason": "You do not know that formation.", "cost": 0, "target": 0, "cap": 0}
	var level: int = int(known[0].get("level", 1))
	var own: int = int(rec.get("max_level", 5))
	var cap: int = mini(
		(
			mini(int(Diagrams.cfg(gd).strength.max_level), player.skill_level("tran_phap") + 1)
			+ (2 if player.has_capability(15) else 0)
		),
		own
	)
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
	return {
		"ok": true,
		"lines": ["%s raised to level %d (%d linh thạch)." % [str(rec.get("name", id)), int(chk.target), int(chk.cost)]]
	}


## Formations rule 8 and Sects rule 19a: whether the player's sect teaches them formation [param id] now. {ok, reason,
## cost, rank}: it must be on the sect's list (sects_teaching.json), the player's rank must reach the one it needs, their
## realm and Trận Pháp skill must meet the formation's, and they must hold its contribution.
## Read-only. Never changes the world (ADR-0006 decision 1).
func sect_teach_check(id: String) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "No active cultivator.", "cost": 0, "rank": ""}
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
## Read-only. Never changes the world (ADR-0006 decision 1).
func diagram_check(rec: Dictionary, level: int, placed_arts_count: int = -1) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "No active cultivator."}
	var sh: StatSheet = sheet()
	var l_eff: int = Diagrams.level_eff(
		gd, level, player.skill_level("tran_phap"), player.has_capability(15), int(rec.get("max_level", 99))
	)
	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sh)
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = int(sl[clampi(player.realm_index, 0, sl.size() - 1)]) + int(sh.total("bonus_slots"))
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	return Diagrams.can_set(
		rec, slots, 0.0 if prof == null else prof.reserved, sh.total("reserve_eff_pct"), k.reserve_cap, l_eff, placed_arts_count
	)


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
	var target_d: Dictionary = (
		player.diagram_preset_foreseen if norm_slot == "foreseen" else player.diagram_preset_ambush
	)
	if target_d.is_empty() and norm_slot == "foreseen" and not player.diagram.is_empty():
		target_d = player.diagram
	var rec: Dictionary = Diagrams.record_of(gd, str(target_d.get("id", "")))
	if rec.is_empty():
		return {"ok": false, "lines": ["No formation is set: the Plain Row has no nodes."]}
	var nodes: Array = rec.get("nodes", [])
	if node < 1 or node > nodes.size():
		return {"ok": false, "lines": ["No such node."]}
	var level: int = Diagrams.level_eff(
		gd,
		int(target_d.get("level", 1)),
		player.skill_level("tran_phap"),
		player.has_capability(15),
		int(rec.get("max_level", 99))
	)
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
	_save_diagram_layout(str(target_d.get("id", "")), norm_slot, pl)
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
	var target_d: Dictionary = (
		player.diagram_preset_foreseen if not player.diagram_preset_foreseen.is_empty() else player.diagram
	)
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


## Read-only. Returns a deep copy of the player's persisted regular-art guard predicates (`art_id -> Array[Dictionary]`).
func player_art_guards() -> Dictionary:
	if player == null:
		return {}
	var raw: Variant = player.interaction_flags.get("art_guards", {})
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}


## Read-only. Returns a copy of the player's persisted Plain-Row regular-art priority order (`Array[String]`).
func player_plain_art_order() -> Array[String]:
	var out: Array[String] = []
	if player == null:
		return out
	var raw: Variant = player.interaction_flags.get("plain_order", [])
	if raw is Array:
		for raw_id in raw as Array:
			var aid: String = str(raw_id).strip_edges()
			if aid != "" and not out.has(aid):
				out.append(aid)
	return out


## Updates the persisted firing guard predicate for regular combat art [param art_id] (0 seasons; empty [param guard_spec]
## resets the art to Always). Stored on `player.interaction_flags["art_guards"]` and synced to WorldDB.
## Action. Returns {ok, art_id, guard_spec, art_guards, lines}; a frontend calls it through run() (ADR-0006).
func set_art_guard(art_id: String, guard_spec: Array = []) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var aid: String = art_id.strip_edges()
	if aid == "":
		return _fail("Art ID is required.", "invalid_art")
	if aid == "phu_bao" or aid.begins_with("tal:"):
		return _fail("Talismans and Phù Bảo do not support regular art guards.", "art_not_regular")
	var prof_ag: FighterProfile = FighterCompiler.compile(player, gd, db, sheet())
	var found_art: ArtDef = null
	if prof_ag != null:
		for a_def in prof_ag.arts:
			if a_def != null and str(a_def.id).strip_edges() == aid:
				found_art = a_def
				break
	if found_art == null:
		return _fail("You have no such art in your slots.", "art_not_in_pool")
	if found_art.is_talisman or found_art.talisman_free_slot or found_art.free_slot_kind != "":
		return _fail("Talismans and free-slot arts do not support regular art guards.", "art_not_regular")
	var val_chk: Dictionary = FighterCompiler.validate_art_guard_spec(gd, guard_spec)
	if not bool(val_chk.get("ok", false)):
		return _fail(
			str(val_chk.get("reason", "Invalid guard specification.")),
			str(val_chk.get("code", "invalid_guard_spec"))
		)
	var clean_spec: Array = Array(val_chk.get("stored_spec", [])).duplicate(true)
	var guards: Dictionary = player_art_guards()
	if clean_spec.is_empty():
		guards.erase(aid)
	else:
		guards[aid] = clean_spec.duplicate(true)
	player.interaction_flags["art_guards"] = guards
	_sync_and_rate()
	_bump_state_revision()
	var cleared: bool = clean_spec.is_empty()
	var tkey: String = "ui.formation.guard_cleared" if cleared else "ui.formation.guard_updated"
	var tparams: Dictionary = {"art_id": aid} if cleared else {"art_id": aid, "count": clean_spec.size()}
	return {
		"ok": true,
		"art_id": aid,
		"guard_spec": clean_spec.duplicate(true),
		"art_guards": guards.duplicate(true),
		"text_key": tkey,
		"params": tparams,
		"lines": [
			(
				"Cleared guard condition for %s (Always)." % aid
				if cleared
				else "Updated guard condition for %s." % aid
			)
		],
	}


## Moves regular combat art [param art_id] by [param delta] (-1 up / +1 down) in the player's persisted Plain-Row
## firing priority order (0 seasons). Stored on `player.interaction_flags["plain_order"]` and synced to WorldDB.
## Action. Returns {ok, art_id, delta, plain_order, text_key, params, lines}; a frontend calls it through run() (ADR-0006).
func reorder_plain_art(art_id: String, delta: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var aid: String = art_id.strip_edges()
	if aid == "":
		return _fail("Art ID is required.", "invalid_art")
	if aid == "phu_bao" or aid.begins_with("tal:"):
		return _fail("Talismans and Phù Bảo cannot be reordered in Plain-Row priority.", "art_not_regular")
	var pool_ids: Array[String] = []
	var matched_non_regular := false
	var prof_po: FighterProfile = FighterCompiler.compile(player, gd, db, sheet())
	if prof_po != null:
		for a_def in prof_po.arts:
			if a_def == null:
				continue
			var pid: String = str(a_def.id).strip_edges()
			if pid == "":
				continue
			var is_reg: bool = (
				pid != "phu_bao"
				and not pid.begins_with("tal:")
				and not a_def.is_talisman
				and not a_def.talisman_free_slot
				and a_def.free_slot_kind == ""
			)
			if not is_reg:
				if pid == aid:
					matched_non_regular = true
				continue
			if not pool_ids.has(pid):
				pool_ids.append(pid)
	if matched_non_regular:
		return _fail("Talismans and free-slot arts cannot be reordered in Plain-Row priority.", "art_not_regular")
	if not pool_ids.has(aid):
		return _fail("You have no such art in your slots.", "art_not_in_pool")
	var order: Array[String] = []
	for prev_id in player_plain_art_order():
		if pool_ids.has(prev_id) and not order.has(prev_id):
			order.append(prev_id)
	for pid in pool_ids:
		if not order.has(pid):
			order.append(pid)
	var cur_i: int = order.find(aid)
	var next_i: int = clampi(cur_i + delta, 0, order.size() - 1)
	if cur_i >= 0 and next_i != cur_i:
		var tmp: String = order[cur_i]
		order[cur_i] = order[next_i]
		order[next_i] = tmp
	player.interaction_flags["plain_order"] = order.duplicate()
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"art_id": aid,
		"delta": delta,
		"plain_order": order.duplicate(),
		"text_key": "ui.formation.plain_order_updated",
		"params": {"art_id": aid, "delta": delta, "index": next_i},
		"lines": ["Updated Plain-Row priority order for %s." % aid],
	}


## Local spiritual qi: the place's density plus density_bonus, the same sum the rate uses.
## The density the player would cultivate at in [param place_id] (Formula B's stack for them there, density_bonus
## included; the place's density in an old generated world).
## Read-only. Never changes the world (ADR-0006 decision 1).
func place_density(place_id: String) -> float:
	if db == null or gd == null:
		return 1.0
	var p: Dictionary = db.get_record("places", place_id)
	var base_d: float = LandQi.effective_base_density(p)
	if player == null:
		return base_d
	var bonus: float = sheet().total("density_bonus")
	if p.get("qi", {}).is_empty():
		return base_d + bonus + sheet().total("home_array_density")
	return float(
		(
			LandQi
			. stacked_density(
				gd,
				player,
				p.qi,
				base_d,
				bonus,
				sheet().total("home_array_density"),
				sheet().total("formation_power_pct"),
				db,
				place_id,
				LandQi.divine_mult(p)
			)
			. total
		)
	)


## Read-only. Never changes the world (ADR-0006 decision 1).
func local_density(sh: StatSheet) -> float:
	if db == null or gd == null or player == null or sh == null:
		return 1.0
	var here: Dictionary = db.get_record("places", player.location_id)
	var base_d: float = LandQi.effective_base_density(here)
	if here.get("qi", {}).is_empty():
		return base_d + sh.total("density_bonus") + sh.total("home_array_density")
	return float(
		(
			LandQi
			. stacked_density(
				gd,
				player,
				here.qi,
				base_d,
				sh.total("density_bonus"),
				sh.total("home_array_density"),
				sh.total("formation_power_pct"),
				db,
				player.location_id,
				LandQi.divine_mult(here)
			)
			. total
		)
	)


## True if a Realm-Breaking Talisman (`pha_canh`) may be armed on this realm step: at least 1
## non-reserved slip held and none used yet this realm step (`not player.talisman_used`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func talisman_available() -> bool:
	if db == null or player == null:
		return false
	return Talismans.owned_talisman_qty(db, player.id, "pha_canh") > 0 and not player.talisman_used


## Pure-peek Breakthrough Preview (Talismans #18 Rule 5c, AC-TL-10, AC-TL-14a; ADR-0006).
## Always allowed read-only even under `Look-only lock` (`pending_blocker().kind != "none"`),
## returning deep copies with 0 WorldDB mutations and 0 RNG draws.
## Defaults `use_pha_canh` ON on the realm step's first pill attempt when held and unused.
## Read-only. Never changes the world (ADR-0006 decision 1).
func breakthrough_preview() -> Dictionary:
	if db == null or player == null or gd == null:
		return {"ok": false, "code": "no_game", "reason": "No game in progress."}
	var blk: Dictionary = pending_blocker()
	var blk_kind: String = str(blk.get("kind", "none"))
	var held_qty: int = Talismans.owned_talisman_qty(db, player.id, "pha_canh")
	var avail: bool = held_qty > 0 and not player.talisman_used
	var out := {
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
		"look_only_locked": blk_kind != "none",
		"blocker_kind": blk_kind,
		"chance": 0.0,
		"breakdown": {},
	}
	if player.realm_index >= gd.realms().size() - 1:
		return out
	var next: Dictionary = gd.realm(player.realm_index + 1)
	var sh: StatSheet = sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(player, gd, local_density(sh))
	var pill: Dictionary = Advisor.best_pill(self, str(next.entry_requirement.item_tag))
	var is_pill: bool = not pill.is_empty() and bool(cond.met)
	var use_pc: bool = (
		is_pill
		and avail
		and (true if _breakthrough_pha_canh_override == null else bool(_breakthrough_pha_canh_override))
	)
	var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, player, player.location_id)
	var gp_bt_fee: int = int(gp_bt.fee) if bool(gp_bt.active) else 0
	var use_gp_bt: bool = bool(gp_bt.active) and (gp_bt_fee <= 0 or player.linh_thach >= gp_bt_fee)
	var prot: Dictionary = Ties.breakthrough_protector_bonus(db, player)
	var bd: Breakdown = CultivationRules.breakthrough_chance(
		player, gd, sh, int(pill.quality) if is_pill else -1, use_pc, db if use_gp_bt else null, player.location_id
	)
	return (
		out
		. merged(
			{
				"at_bottleneck": CultivationRules.at_bottleneck(player, gd),
				"is_pill": is_pill,
				"is_bare": not is_pill,
				"condition": cond.duplicate(true),
				"pill": pill.duplicate(true),
				"talisman_default_on": is_pill and avail,
				"use_pha_canh": use_pc,
				"talisman_tau": CultivationRules.talisman_value(gd) if use_pc else 0.0,
				"gp_pavilion_active": use_gp_bt,
				"gp_fee": gp_bt_fee if use_gp_bt else 0,
				"protector": prot.duplicate(true),
				"chance": bd.total,
				"breakdown": bd.to_dict(),
			},
			true
		)
	)


func _protector_mitigation_summary(prot_info: Dictionary, res: Dictionary) -> Dictionary:
	var none := {
		"active": false,
		"protector_id": "",
		"protector_name": "",
		"bond_kind": "",
		"tu_vi_saved": 0.0,
		"tam_ma_saved": 0.0,
		"breakthrough_chance_delta": 0.0,
	}
	if bool(res.get("success", false)) or not bool(prot_info.get("active", false)):
		return none
	if not bool(res.get("protector_mitigation_applied", false)):
		return none
	return {
		"active": true,
		"protector_id": str(prot_info.get("protector_id", "")),
		"protector_name": str(prot_info.get("protector_name", "")),
		"bond_kind": str(prot_info.get("bond_kind", "")),
		"tu_vi_saved": float(res.get("protector_tu_vi_saved", 0.0)),
		"tam_ma_saved": float(res.get("protector_tam_ma_saved", 0.0)),
		"breakthrough_chance_delta": 0.0,
	}


func _breakthrough_verdict_meta(res: Dictionary, next_name: String, is_retry: bool = false) -> Dictionary:
	var roll_f: float = float(res.get("roll", 0.0))
	var chance_f: float = float(res.get("chance", 0.0))
	var chance_pct: float = snappedf(chance_f * 100.0, 0.1)
	var roll_pct: int = int(roundf(roll_f * 100.0))
	var succeeded: bool = bool(res.get("success", false))
	var near_miss: bool = (not succeeded) and (roll_f < chance_f + 0.12)
	var text_key: String
	var text: String
	if succeeded:
		text_key = "ui.breakthrough.verdict_retry_success" if is_retry else "ui.breakthrough.verdict_success"
		text = (
			"Your burning lifespan shatters the final gate into %s."
			% next_name
			if is_retry
			else "Heaven and earth resonate as your dantian pierces the barrier toward %s." % next_name
		)
	elif near_miss:
		text_key = "ui.breakthrough.verdict_near_miss"
		text = "The %s barrier cracks by a hair's breadth, yet seals shut before your spirit can cross." % next_name
	else:
		text_key = "ui.breakthrough.verdict_fail"
		text = "The heavens reject your assault on %s; turbulent qi rebounds through your meridians." % next_name
	return {
		"kind": "breakthrough",
		"text": text,
		"breakthrough_roll": roll_f,
		"breakthrough_chance_pct": chance_pct,
		"roll_pct": roll_pct,
		"text_key": text_key,
		"params": {
			"realm": next_name,
			"chance_pct": chance_pct,
			"roll_pct": roll_pct,
			"is_retry": is_retry,
		},
	}


## Alias for [method breakthrough] (`T1-03`).
## Action. Returns {ok, lines, line_meta, ...}; a frontend calls it through run() (ADR-0006).
func attempt_breakthrough(
	confirm_bare: bool = false, use_talisman: Variant = null, burn_life: bool = false, tk_prep: Dictionary = {}
) -> Dictionary:
	return breakthrough(confirm_bare, use_talisman, burn_life, tk_prep)


## Attempts the great breakthrough (Realms rules 7-11; Talismans #18 Rule 5c, AC-TL-10, AC-TL-14a).
## The best matching pill and (when armed on a pill attempt) Realm-Breaking Talisman (`pha_canh`)
## apply; `pha_canh` rolls F4 `p_keep` and deducts via universal multi-stack order, setting
## `player.talisman_used_this_breakthrough = true` even when preserved by `p_keep`.
## With a pill held but the condition unmet the attempt would be bare: that needs [param confirm_bare].
## [param use_talisman]: `null` reads the Breakthrough Preview toggle (defaults ON on first pill attempt),
## or an explicit `bool` overrides it. [param burn_life] commits capability #23's extra roll if this pill
## attempt fails. Refused under `Look-only lock` (`pending_blocker().kind != "none"`).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func breakthrough(
	confirm_bare: bool = false, use_talisman: Variant = null, burn_life: bool = false, tk_prep: Dictionary = {}
) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		if str(g.get("reason", "")) == "event_waiting":
			g["code"] = "look_only_lock"
		return g
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _fail(
			str(blk.get("reason", "Locked while a blocking decision is waiting.")),
			str(blk.get("kind", "event")),
			{"code": "look_only_lock"}
		)
	if not CultivationRules.at_bottleneck(player, gd):
		return _fail(
			(
				"You are not at a bottleneck (%s, %.0f / %.0f tu vi)."
				% [
					gd.realm_label(player.realm_index, player.stage),
					player.tu_vi,
					CultivationRules.level_requirement(player, gd)
				]
			)
		)
	var next: Dictionary = gd.realm(player.realm_index + 1)
	var pill: Dictionary = Advisor.best_pill(self, str(next.entry_requirement.item_tag))
	if not pill.is_empty():
		pill = db.get_record("items", str(pill.id))
	var sh: StatSheet = sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(player, gd, local_density(sh))
	var is_pill: bool = not pill.is_empty() and bool(cond.met)
	if not is_pill and not CultivationRules.bare_attempt_left(player, gd):
		return _fail("Bare attempts used up for this breakthrough.")
	if not pill.is_empty() and not bool(cond.met) and not confirm_bare:
		var cap: int = int(gd.ladder().bare_attempt_cap)
		var bare: float = CultivationRules.breakthrough_chance(player, gd, sh, -1).total
		return _fail(
			(
				"Condition not met: %s. This would be a bare attempt at %.3f%%, burning no pill and using 1 of the %d of %d bare attempts left."
				% [cond.text, 100.0 * bare, cap - player.bare_attempts, cap]
			),
			"",
			{"needs_confirm": true, "chance": bare}
		)
	var rank: int = int(pill.quality) if is_pill else -1
	var want_tal: bool = (
		(true if _breakthrough_pha_canh_override == null else bool(_breakthrough_pha_canh_override))
		if use_talisman == null
		else bool(use_talisman)
	)
	var talisman: bool = is_pill and want_tal and talisman_available()
	var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, player, player.location_id)
	var gp_bt_fee: int = int(gp_bt.fee) if bool(gp_bt.active) else 0
	var use_gp_bt: bool = bool(gp_bt.active) and (gp_bt_fee <= 0 or player.linh_thach >= gp_bt_fee)
	var gp_fee_paid: int = 0
	if use_gp_bt and gp_bt_fee > 0:
		var gp_charge: Dictionary = GreatProjects.charge_per_use_perk_fee(
			gd, db, player, player.location_id, "tinh_that", false
		)
		if bool(gp_charge.get("ok", false)):
			gp_fee_paid = int(gp_charge.get("paid", 0))
		else:
			use_gp_bt = false
	var bt_db: WorldDB = db if use_gp_bt else null
	var chance: Breakdown = CultivationRules.breakthrough_chance(
		player, gd, sh, rank, talisman, bt_db, player.location_id
	)
	var odds: float = chance.total
	var lines: Array = Array(chance.lines())
	var step_used: bool = player.cap_used.has("22") or player.cap_used.has("23")
	var left: float = CultivationRules.lifespan(player, gd, sh).total - player.age
	var tau: float = CultivationRules.talisman_value(gd) * CultivationRules.gate_factor(player, gd) if talisman else 0.0
	var held: int = int(pill.get("qty", 0)) if is_pill else 0
	if is_pill and player.has_capability(22) and not step_used and left < float(gd.capability(22).params.years_left):
		odds = (
			CultivationRules.q_desperate(
				gd, odds - tau, tau, CultivationRules.guard_success(player, gd, held, odds - tau)
			)
			+ tau
		)
		player.cap_used["22"] = true
		step_used = true
		lines.append("  Hồi Quang Phản Chiếu lifts this attempt to %.1f%%." % (odds * 100.0))
	var tal_res: Dictionary = {}
	if talisman:
		tal_res = Talismans.consume_utility(player, gd, db, sh, rng, "pha_canh")
		player.talisman_used = true
		lines.push_front(
			(
				"You burn %s%s."
				% [str(tal_res.get("name", "Phá Cảnh Phù")), " (preserved)" if bool(tal_res.get("kept", false)) else ""]
			)
		)
	if is_pill:
		pill["qty"] = int(pill.qty) - 1
		if int(pill.qty) <= 0:
			db.remove("items", pill.id)
		lines.append("  Consumed 1 %s." % pill.name)
	var tk_step: Dictionary = TribulationRules.step_for(gd, player.realm_index)
	var tk_on: bool = TribulationRules.should_trigger(gd, player.realm_index, tribulation_enabled)
	_latch_player_aged_old()
	var next_name: String = str(next.get("name", ""))
	var prot_info: Dictionary = Ties.breakthrough_protector_bonus(db, player) if db != null else {}
	var res: Dictionary = CultivationRules.resolve_attempt(
		player, gd, sh, rng, odds, is_pill, tk_on, bt_db, player.location_id, rank, -1.0, prot_info
	)
	var line_meta: Array = lines.map(func(bl): return {"kind": "plain", "text": str(bl)})
	var push_meta := func(arr: Array, kind: String, extra_meta: Dictionary = {}) -> void:
		lines.append_array(arr)
		for s_line in arr:
			var m_entry: Dictionary = {"kind": kind, "text": str(s_line)}
			for ek in extra_meta.keys():
				m_entry[ek] = extra_meta[ek]
			line_meta.append(m_entry)
	var prot_mit: Dictionary = _protector_mitigation_summary(prot_info, res)
	var verdict_meta: Dictionary = _breakthrough_verdict_meta(res, next_name, false)
	lines.append(str(verdict_meta.text))
	line_meta.append(verdict_meta)
	var burn_life_used: bool = false
	var burn_life_years: float = 0.0
	if not res.success and not res.died and player.alive and is_pill and burn_life and player.has_capability(23) and not step_used:
		var burn: float = CultivationRules.burn_cost(player, gd)
		if CultivationRules.lifespan(player, gd, sheet()).total - player.age > burn:
			player.age += burn
			_latch_player_aged_old()
			player.cap_used["23"] = true
			burn_life_used = true
			burn_life_years = burn
			var sh_retry: StatSheet = sheet()
			var q: float = (
				CultivationRules.breakthrough_chance(player, gd, sh_retry, rank, false, bt_db, player.location_id).total
			)
			var retry: float = CultivationRules.q_retry(
				gd,
				q,
				CultivationRules.failure_insight(gd, player.failed_pills),
				CultivationRules.guard_success(player, gd, maxi(held - 1, 0), q),
				CultivationRules.gate_factor(player, gd)
			)
			var retry_line: String = (
				"Thiêu Thọ Phá Cảnh: you ignite %.0f years of lifespan to force a second assault on %s."
				% [burn, next_name]
			)
			push_meta.call(
				[retry_line],
				"breakthrough",
				{
					"breakthrough_chance_pct": snappedf(retry * 100.0, 0.1),
					"text_key": "ui.breakthrough.burn_life_retry",
					"params": {"years": int(roundf(burn)), "realm": next_name, "chance_pct": snappedf(retry * 100.0, 0.1)},
				}
			)
			res = CultivationRules.resolve_attempt(
				player, gd, sh_retry, rng, retry, true, tk_on, bt_db, player.location_id, rank, -1.0, prot_info
			)
			var retry_mit: Dictionary = _protector_mitigation_summary(prot_info, res)
			if bool(retry_mit.get("active", false)):
				if bool(prot_mit.get("active", false)):
					prot_mit["tu_vi_saved"] = float(prot_mit.get("tu_vi_saved", 0.0)) + float(retry_mit.get("tu_vi_saved", 0.0))
					prot_mit["tam_ma_saved"] = float(prot_mit.get("tam_ma_saved", 0.0)) + float(retry_mit.get("tam_ma_saved", 0.0))
				else:
					prot_mit = retry_mit
			verdict_meta = _breakthrough_verdict_meta(res, next_name, true)
			lines.append(str(verdict_meta.text))
			line_meta.append(verdict_meta)
	if res.success and tk_on:
		var tk_lines: Array = _run_tribulation(tk_step, next, sh, tk_prep)
		push_meta.call(
			tk_lines,
			"breakthrough_success" if not life_over else "breakthrough_fail",
			{
				"breakthrough_roll": float(res.roll),
				"breakthrough_chance_pct": snappedf(float(res.chance) * 100.0, 0.1),
			}
		)
	elif res.success:
		_log("player_breakthrough", {"a": player.id, "realm": next.name})
		var suc_realm_lbl: String = gd.realm_label(player.realm_index, player.stage)
		var suc_ls: float = CultivationRules.lifespan(player, gd, sheet()).total
		push_meta.call(
			[
				(
					"*** BREAKTHROUGH! You are now %s. +%d Đạo Đồ points. Lifespan rises to %.0f. ***"
					% [suc_realm_lbl, res.points, suc_ls]
				)
			],
			"breakthrough_success",
			{
				"breakthrough_roll": float(res.roll),
				"breakthrough_chance_pct": snappedf(float(res.chance) * 100.0, 0.1),
				"text_key": "ui.breakthrough.succeeded",
				"params": {
					"realm_label": suc_realm_lbl,
					"points": int(res.points),
					"lifespan": int(roundf(suc_ls)),
				},
			}
		)
		push_meta.call(_on_breakthrough_succeeded(), "breakthrough_success")
	else:
		_log("player_breakthrough_fail", {"a": player.id, "realm": next.name})
		if bool(prot_mit.get("active", false)):
			var prot_line: String = (
				"  Hộ Pháp (%s) steadies your meridians, shielding %.0f tu vi and %.1f tâm ma from backlash."
				% [
					str(prot_mit.get("protector_name", "")),
					float(prot_mit.get("tu_vi_saved", 0.0)),
					float(prot_mit.get("tam_ma_saved", 0.0)),
				]
			)
			push_meta.call(
				[prot_line],
				"breakthrough",
				{
					"text_key": "ui.breakthrough.protector_shield",
					"params": {
						"protector": str(prot_mit.get("protector_name", "")),
						"tu_vi_saved": int(roundf(float(prot_mit.get("tu_vi_saved", 0.0)))),
						"tam_ma_saved": snappedf(float(prot_mit.get("tam_ma_saved", 0.0)), 0.1),
					},
				}
			)
		push_meta.call(
			[
				(
					"Breakthrough failed: -%.0f tu vi, tâm ma +%.1f, khí huyết now %d%%."
					% [res.tu_vi_lost, res.tam_ma_gained, int(player.vitality * 100.0)]
				)
			],
			"breakthrough_fail",
			{
				"breakthrough_roll": float(res.roll),
				"breakthrough_chance_pct": snappedf(float(res.chance) * 100.0, 0.1),
				"text_key": "ui.breakthrough.failed",
				"params": {
					"tu_vi_lost": int(roundf(float(res.tu_vi_lost))),
					"tam_ma_gained": snappedf(float(res.tam_ma_gained), 0.1),
					"vitality_pct": int(player.vitality * 100.0),
				},
			}
		)
		if res.backlash:
			push_meta.call(["  Tẩu hỏa nhập ma! Your meridians convulse."], "qi_deviation")
		if res.died:
			_end_life(player.death_cause, "", "backlash")
			push_meta.call(death_lines(), "qi_deviation")
	_sync_and_rate()
	var t: Dictionary = _pass_season("") if not life_over else {"died": false, "news": []}
	var notices_snap: Array = _notices.duplicate()
	lines.append_array(_news_lines(t.news))
	line_meta.append_array(_news_line_meta(t.news, 3, notices_snap))
	if t.died:
		push_meta.call(death_lines(), "lifespan" if str(player.death_cause).contains("Thọ nguyên") else "failure")
	elif not life_over:
		if bool(res.success) and event_engine != null:
			event_engine.queue_realm_milestone(
				"on_breakthrough", player.realm_index, year, season, {"success": true}
			)
			event_engine.queue_realm_milestone("on_realm_enter", player.realm_index, year, season, {})
			push_meta.call(_drain_realm_milestones(), "plain")
		else:
			push_meta.call(
				_raise_event_hook("on_breakthrough", {"success": bool(res.success), "realm_index": player.realm_index}),
				"plain"
			)
			if bool(res.success) and not has_pending_event():
				push_meta.call(_raise_event_hook("on_realm_enter", {"realm_index": player.realm_index}), "plain")
	return {
		"ok": true,
		"success": bool(res.success),
		"chance": float(res.chance),
		"breakthrough_roll": float(res.roll),
		"breakthrough_chance_pct": snappedf(float(res.chance) * 100.0, 0.1),
		"verdict_meta": verdict_meta.duplicate(true),
		"burn_life_used": burn_life_used,
		"burn_life_years": burn_life_years,
		"protector_active": bool(prot_mit.get("active", false)),
		"protector_id": str(prot_mit.get("protector_id", "")),
		"protector_name": str(prot_mit.get("protector_name", "")),
		"protector_bond": str(prot_mit.get("bond_kind", "")),
		"protector_tu_vi_saved": float(prot_mit.get("tu_vi_saved", 0.0)),
		"protector_tam_ma_saved": float(prot_mit.get("tam_ma_saved", 0.0)),
		"backlash": bool(res.backlash),
		"tu_vi_lost": float(res.get("tu_vi_lost", 0.0)),
		"tam_ma_gained": float(res.get("tam_ma_gained", 0.0)),
		"overflow_pp": float(res.get("overflow_pp", 0.0)),
		"backlash_mitigation_frac": float(res.get("backlash_mitigation_frac", 0.0)),
		"pill_rank": rank,
		"talisman_applied": talisman,
		"talisman_kept": bool(tal_res.get("kept", false)),
		"talisman_deducted": int(tal_res.get("deducted", 0)),
		"gp_pavilion_used": use_gp_bt,
		"gp_fee_paid": gp_fee_paid,
		"lines": lines,
		"line_meta": line_meta,
	}


## Read-only. Previews the Heavenly Tribulation step, boss pool with weights, player setup,
## and escape-art warning without rolling or calling the wave draw (AC-TK-80, AC-TK-81).
func tribulation_preview() -> Dictionary:
	if player == null or gd == null:
		return {
			"enabled": false,
			"active": false,
			"step_id": "",
			"wave_count": 0,
			"pool": [],
			"setup": {},
			"has_escape_art": false,
			"escape_warning": ""
		}
	var enabled: bool = tribulation_enabled
	var step: Dictionary = TribulationRules.step_for(gd, player.realm_index)
	var step_id: String = str(step.get("id", ""))
	var cfg: Dictionary = TribulationRules.config(gd)
	var pool_views: Array = []
	if step_id != "":
		for b in TribulationRules.bosses_for_step(gd, step_id):
			var rew: Dictionary = b.get("reward", {}) if b.get("reward") is Dictionary else {}
			var art_names: Array = []
			for ra in Array(b.get("build", {}).get("arts", [])):
				if ra is Dictionary:
					art_names.append(str((ra as Dictionary).get("lib", (ra as Dictionary).get("id", ""))))
			var eff_names: Array = []
			for raw_ef in Array(b.get("build", {}).get("effects", [])):
				if raw_ef is String and not (raw_ef as String).is_empty():
					var s_ef: String = (raw_ef as String).strip_edges()
					if not s_ef.begins_with("tk_") and not s_ef.begins_with("tk:"):
						eff_names.append(s_ef)
				elif raw_ef is Dictionary:
					var ed: Dictionary = raw_ef as Dictionary
					var ename: String = str(ed.get("name", ed.get("id", ""))).strip_edges()
					if ename != "" and not ename.begins_with("tk_") and not ename.begins_with("tk:"):
						eff_names.append(ename)
			(
				pool_views
				. append(
					{
						"id": str(b.get("id", "")),
						"name": str(b.get("name", "")),
						"lore": str(b.get("lore", "")),
						"tactical_note": str(b.get("tactical_note", "")),
						"main_kind": str(b.get("main_kind", "")),
						"weight": float(b.get("weight", 1.0)),
						"boss_pool_mult": float(b.get("boss_pool_mult", 1.0)),
						"off_estimate": float(b.get("off_estimate", 0.0)),
						"ehp_estimate": float(b.get("ehp_estimate", 0.0)),
						"off_shares": Dictionary(b.get("off_shares", {})).duplicate(true),
						"resist": Dictionary(b.get("resist", {})).duplicate(true),
						"arts": art_names,
						"effects": eff_names,
						"reward_label": str(rew.get("label", str(rew.get("template", "")))),
						"reward_boss_id": str(b.get("id", "")),
						"provisional": bool(b.get("provisional", false)),
					}
				)
			)
	var sh: StatSheet = sheet()
	var prof: FighterProfile = FighterCompiler.compile(player, gd, db, sh)
	if prof != null:
		Diagrams.compile_read(gd, db, player, prof, sh)
	var has_escape: bool = TribulationRules.has_escape_art(prof)
	return {
		"enabled": enabled,
		"active": enabled and not step.is_empty(),
		"step_id": step_id,
		"step_name": str(step.get("name", "")),
		"step_lore": str(step.get("lore", "")),
		"baseline_ref": TribulationRules.step_baseline_ref(cfg, step).duplicate(true) if not step.is_empty() else {},
		"tempered_buff_w": TribulationRules.step_tempered_buff_w(cfg, step) if not step.is_empty() else 0.0,
		"from_realm": str(step.get("from_realm", "")),
		"to_realm": str(step.get("to_realm", "")),
		"wave_count": int(step.get("wave_count", cfg.get("wave_count", 3))) if not step.is_empty() else 0,
		"pool": pool_views,
		"setup":
		{
			"realm_index": player.realm_index,
			"realm_label": gd.realm_label(player.realm_index, player.stage),
			"vitality": player.vitality,
			"diagram_id": str(player.diagram.get("id", "")),
			"place_id": player.location_id,
			"place_tags": _tribulation_place_tags(),
			"arts": [] if prof == null else prof.arts.map(func(a): return str(a.id)),
			"talismans": _tribulation_talisman_stock(),
		},
		"has_escape_art": has_escape,
		"escape_warning":
		"Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation." if has_escape else "",
	}


## Action. Claims one survival reward choice by 0-based [param choice_idx] after clearing a Heavenly Tribulation
## (AC-TK-51, AC-TK-52). Returns {ok, lines, item_id, choice}; a frontend calls it through run() (ADR-0006).
func claim_tribulation_reward(choice_idx: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if pending_tribulation_reward.is_empty():
		return _fail("No tribulation reward is waiting.")
	var choices: Array = Array(pending_tribulation_reward.get("choices", []))
	if choice_idx < 0 or choice_idx >= choices.size():
		return _fail("Choose a reward between 1 and %d." % choices.size())
	var choice: Dictionary = Dictionary(choices[choice_idx]).duplicate(true)
	var item: Dictionary = _create_tribulation_reward_item(choice)
	if item.is_empty():
		return _fail("Could not materialize reward '%s'." % str(choice.get("label", choice.get("template", "?"))))
	item["owner_id"] = player.id
	var iid: String = db.add("items", item)
	_codex_note_item(item)
	pending_tribulation_reward = {}
	_sync_and_rate()
	return {
		"ok": true,
		"lines": ["Claimed tribulation reward: %s [%s]." % [str(choice.get("label", items.describe(item))), iid]],
		"item_id": iid,
		"choice": choice
	}


## Action. Alias for [method claim_tribulation_reward]. Returns {ok, lines, item_id, choice}.
func choose_tribulation_reward(index: int) -> Dictionary:
	return claim_tribulation_reward(index)


func _run_tribulation(tk_step: Dictionary, next_realm: Dictionary, sh: StatSheet, tk_prep: Dictionary = {}) -> Array:
	var lines: Array = []
	var merged_prep: Dictionary = tribulation_prep.duplicate(true).merged(tk_prep, true)
	tribulation_prep = {}
	var fight_prep: Dictionary = {
		"situation": "foreseen", "phu_bao_armed": bool(merged_prep.get("phu_bao_armed", false))
	}
	var eff_prep_choices: Dictionary = effective_prep_choices("foreseen")
	if not eff_prep_choices.is_empty():
		fight_prep["prep_choices"] = eff_prep_choices
	if player.stored_jade_art != "":
		fight_prep["stored_jade_art"] = player.stored_jade_art
	if player.si_chosen_tag != "":
		fight_prep["si_chosen_tag"] = player.si_chosen_tag
	if not Dictionary(_fight_prep_talismans.get("beast_active", {})).is_empty():
		fight_prep["beast_active"] = Dictionary(_fight_prep_talismans.get("beast_active", {})).duplicate(true)
	if not Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).is_empty():
		fight_prep["deploy_overrides"] = Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).duplicate(true)
	for pk in ["offense_prep", "defense_prep"]:
		if merged_prep.get(pk) is Dictionary and not (merged_prep[pk] as Dictionary).is_empty():
			fight_prep[pk] = (merged_prep[pk] as Dictionary).duplicate(true)
	if merged_prep.has("sealed_art_def"):
		fight_prep["sealed_art_def"] = merged_prep["sealed_art_def"]
	var prep_chk: Dictionary = Talismans.validate_fight_prep(
		db, player, gd, fight_prep, FighterCompiler.has_slotted_shield_ward(player, gd, db, fight_prep)
	)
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
	clear_fight_prep()
	var fuel_due: Array = []
	var diagram_apply_fn: Callable = func(wp: FighterProfile, wave_k: int) -> void:
		Diagrams.compile_for(
			gd, db, player, wp, sh, FightRequest.Situation.FORESEEN, -1, fuel_due if wave_k == 1 else []
		)
	var stock_norm: Dictionary = {}
	var stock: Dictionary = _tribulation_talisman_stock()
	for sk in stock.keys():
		stock_norm[str(sk)] = int(stock[sk])
	var prep := {
		"ward": str(player.diagram.get("id", "")),
		"diagram_level": int(player.diagram.get("level", 0)),
		"diagram_placement": Array(player.diagram.get("placement", [])).map(func(dp): return str(dp)),
		"diagram_lay": bool(player.diagram.get("lay", true)),
		"place_id": str(player.location_id),
		"consumable_stock": stock_norm,
		"run_remaining": _tribulation_run_remaining(),
		"run_pb_charges": _tribulation_pb_charges(),
		"fight_stock_cap": Talismans.fight_stock_cap(sh, gd),
		"phu_bao_armed": bool(fight_prep.get("phu_bao_armed", false)),
		"offense_prep": valid_off_prep,
		"defense_prep": valid_def_prep,
	}
	var tk: Dictionary = (
		TribulationRunner
		. run(
			{
				"world_seed": seed_value,
				"char_id": player.id,
				"step": tk_step,
				"step_id": str(tk_step.get("id", "")),
				"player_profile": prof,
				"prep": prep,
				"place_tags": _tribulation_place_tags(),
				"start_vitality": player.vitality,
				"abs_season": season_index(),
				"log_enabled": true,
				"diagram_apply_fn": diagram_apply_fn,
			},
			gd,
			tribulation_fight_fn
		)
	)
	last_tribulation = tk
	if not bool(tk.get("ok", false)):
		lines.append("Heavenly Tribulation error: %s" % str(tk.get("error", "unknown")))
		return lines
	var end_m: Dictionary = Dictionary(tk.get("end_meters", {}))
	if not end_m.is_empty():
		player.save_fight_meters(end_m)
	for due in fuel_due:
		Diagrams.pay_fuel(db, due[0], int(due[1]))
	tk["talisman_settlement"] = TribulationRunner.settle_talismans(db, player, gd, sh, tk, seed_value)
	sync_player()
	for w in Array(tk.get("waves", [])):
		lines.append(str(w.get("header", "")))
		(
			lines
			. append(
				(
					"  -> %s (%s, %.1f s | HP %.0f/%.0f, Qi %.0f/%.0f)"
					% [
						"CLEARED" if bool(w.get("cleared", false)) else "FAILED",
						str(w.get("ending", "")),
						float(w.get("seconds", 0.0)),
						float(w.get("health_end", 0.0)),
						float(w.get("health_max", 0.0)),
						float(w.get("qi_end", 0.0)),
						float(w.get("qi_max", 0.0)),
					]
				)
			)
		)
	if beasts != null and (not player.beasts.is_empty() or not player.insect_colonies.is_empty()):
		tk["companion_outcomes"] = beasts.apply_tribulation_outcomes(
			player,
			sh,
			bool(tk.get("survived", false)),
			{"game_seed": seed_value, "tribulation_id": tk.get("tribulation_id", str(tk.get("step_id", "")))}
		)
	if bool(tk.get("survived", false)):
		_record_milestone("player_tribulation_survived")
		_latch_player_aged_old()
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
		var surv_text: String = (
			str(
				gd.world_gen().history.texts.get(
					"player_tribulation_survived", "{a} vượt qua Thiên Kiếp ({waves} đợt), tấn cấp {realm}."
				)
			)
			. replace("{a}", player.name)
			. replace("{waves}", str(int(tk.waves_cleared)))
			. replace("{realm}", str(next_realm.name))
		)
		db.log_event(
			year,
			season,
			"player_tribulation_survived",
			surv_text,
			[player.id],
			[player.location_id],
			[],
			{
				"step_id": str(tk.step_id),
				"bosses": boss_ids,
				"waves_cleared": int(tk.waves_cleared),
				"cause": "tribulation",
				"text_key": "history.player_tribulation_survived",
				"text_params": {
					"a": player.name,
					"waves": int(tk.waves_cleared),
					"realm_index": player.realm_index,
					"realm": str(next_realm.name),
				},
			}
		)
		_log("player_breakthrough", {"a": player.id, "realm": next_realm.name})
		var choices: Array = Array(tk.get("reward_choices", [])).duplicate(true)
		if not choices.is_empty():
			pending_tribulation_reward = {"step_id": str(tk.step_id), "choices": choices, "buff": tb.duplicate(true)}
		(
			lines
			. append(
				(
					"*** HEAVENLY TRIBULATION CLEARED (%d/%d)! You are now %s. +%d Đạo Đồ points. Lifespan rises to %.0f. ***"
					% [
						int(tk.waves_cleared),
						int(tk.wave_count),
						gd.realm_label(player.realm_index, player.stage),
						pts,
						CultivationRules.lifespan(player, gd, sheet()).total
					]
				)
			)
		)
		lines.append_array(_on_breakthrough_succeeded())
		if event_engine != null:
			event_engine.queue_realm_milestone(
				"on_tribulation_end",
				player.realm_index,
				year,
				season,
				{
					"survived": true,
					"step_id": str(tk.step_id),
					"waves_cleared": int(tk.waves_cleared),
				}
			)
			lines.append_array(_drain_realm_milestones())
		else:
			lines.append_array(
				_raise_event_hook(
					"on_tribulation_end",
					{
						"survived": true,
						"step_id": str(tk.step_id),
						"waves_cleared": int(tk.waves_cleared),
						"realm_index": player.realm_index
					}
				)
			)
		_events.append(
			{
				"kind": "tribulation",
				"survived": true,
				"step_id": str(tk.step_id),
				"waves_cleared": int(tk.waves_cleared),
				"needs_reward": not choices.is_empty()
			}
		)
	else:
		var fb: Dictionary = Dictionary(tk.get("fatal_boss", {}))
		var fw: int = int(tk.get("fatal_wave", int(tk.get("waves_cleared", 0)) + 1))
		var fb_name: String = str(fb.get("name", str(fb.get("id", "?"))))
		var fail_text: String = (
			str(
				gd.world_gen().history.texts.get(
					"player_tribulation_failed", "{a} vẫn lạc dưới Thiên Kiếp tại đợt {wave} trước {boss}."
				)
			)
			. replace("{a}", player.name)
			. replace("{wave}", str(fw))
			. replace("{boss}", fb_name)
		)
		(
			db
			. log_event(
				year,
				season,
				"player_tribulation_failed",
				fail_text,
				[player.id],
				[player.location_id],
				[],
				{
					"step_id": str(tk.step_id),
					"cause": "tribulation",
					"waves_cleared": int(tk.waves_cleared),
					"fatal_wave": fw,
					"fatal_boss": str(fb.get("id", "")),
					"fail_reason": str(tk.get("fail_reason", "")),
					"text_key": "history.player_tribulation_failed",
					"text_params": {"a": player.name, "wave": fw, "boss": fb_name},
				}
			)
		)
		_end_life("Thiên Kiếp (%s, đợt %d)" % [fb_name, fw], "", "tribulation")
		_events.append(
			{
				"kind": "tribulation",
				"survived": false,
				"step_id": str(tk.step_id),
				"waves_cleared": int(tk.waves_cleared),
				"fatal_wave": fw,
				"fatal_boss": fb_name
			}
		)
		lines.append("Heavenly Tribulation failed on wave %d against %s." % [fw, fb_name])
		lines.append_array(death_lines())
	return lines


## Pure read-only Sanctuary (`tinh_that`) quote for Ascension Tribulation (Codex #08, Opus P3-6).
## Derives `{eligible, mult, fee_lt, affordable, source}` strictly from live Great Project entitlement,
## location, and purse — never trusting arbitrary caller `sanctuary_prep_mult` overrides.
## Optional test-only seam: `opts._test_sanctuary_mult` (float clamped 1.0..1.5) for isolated unit tests.
static func quote_ascension_sanctuary(s: Object, opts: Dictionary = {}) -> Dictionary:
	if opts.has("_test_sanctuary_mult"):
		var tm: float = clampf(float(opts["_test_sanctuary_mult"]), 1.0, 1.5)
		return {
			"eligible": tm > 1.0,
			"mult": tm,
			"fee_lt": 0.0,
			"affordable": true,
			"source": "test_override" if tm > 1.0 else "none",
		}
	if s == null or s.gd == null or s.db == null or s.player == null or s.player.location_id == "":
		return {"eligible": false, "mult": 1.0, "fee_lt": 0.0, "affordable": false, "source": "none"}
	if s.gd.registry == null or not s.gd.registry.has_file(GreatProjects.DATA_FILE):
		return {"eligible": false, "mult": 1.0, "fee_lt": 0.0, "affordable": false, "source": "none"}
	var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(s.gd, s.db, s.player, s.player.location_id)
	if not bool(gp_bt.get("active", false)):
		return {"eligible": false, "mult": 1.0, "fee_lt": 0.0, "affordable": false, "source": "none"}
	var fee_lt: float = float(maxi(0, int(gp_bt.get("fee", 0))))
	var affordable: bool = fee_lt <= 0.0 or float(s.player.linh_thach) >= fee_lt
	var b_mult: float = clampf(float(gp_bt.get("backlash_mult", 1.0)), 0.5, 1.0)
	var raw_mult: float = clampf(1.0 + (1.0 - b_mult), 1.0, 1.5)
	return {
		"eligible": true,
		"mult": raw_mult if affordable else 1.0,
		"potential_mult": raw_mult,
		"fee_lt": fee_lt,
		"affordable": affordable,
		"source": "tinh_that" if affordable else "tinh_that_unaffordable",
	}


func _escrow_ascension_victory_rewards(tk: Dictionary, tk_prep: Dictionary = {}) -> Array:
	if playthrough_mode != KarmicRules.MODE_CONTINUE:
		return []
	var raw_choices: Array = Array(tk.get("reward_choices", []))
	if raw_choices.is_empty():
		return []
	var selected_choices: Array = []
	if tk_prep.has("reward_choice_index"):
		var ridx: int = int(tk_prep["reward_choice_index"])
		if ridx >= 0 and ridx < raw_choices.size() and raw_choices[ridx] is Dictionary:
			selected_choices.append(Dictionary(raw_choices[ridx]).duplicate(true))
	if selected_choices.is_empty():
		# Prefer highest-wave pinnacle rewards first, up to 2 distinct earned Ascension rewards.
		var seen_keys: Dictionary = {}
		for i in range(raw_choices.size() - 1, -1, -1):
			if selected_choices.size() >= 2:
				break
			if not (raw_choices[i] is Dictionary):
				continue
			var ch: Dictionary = Dictionary(raw_choices[i]).duplicate(true)
			var ck: String = "%s:%s" % [str(ch.get("kind", "")), str(ch.get("template", ""))]
			if ck == ":" or seen_keys.has(ck):
				continue
			seen_keys[ck] = true
			selected_choices.append(ch)
	var created_ids: Array = []
	for ch in selected_choices:
		var item: Dictionary = _create_tribulation_reward_item(ch)
		if item.is_empty():
			continue
		item["owner_id"] = ""
		var iid: String = db.add("items", item)
		if iid != "":
			created_ids.append(iid)
			_codex_note_item(item)
	if created_ids.is_empty():
		return []
	var esc_res: Dictionary = _Succession.escrow_ascension_heirlooms(self, created_ids)
	var esc_ids: Array = Array(esc_res.get("escrowed_ids", [])).duplicate()
	var esc_set: Dictionary = {}
	for eid in esc_ids:
		esc_set[str(eid)] = true
	for cid in created_ids:
		if not esc_set.has(str(cid)):
			db.remove("items", str(cid))
	return esc_ids


## Player-initiated Lv 110 Ascension Ritual (`Cửu Thiên Phi Thăng Kiếp`; Council P0-10, Codex #04, #08, #09).
## Honors [member tribulation_enabled] and immutable Great Project Sanctuary (`tinh_that`) quote.
## Atomic per ADR-0006: stages run before committing prep clear, sanctuary fee transfer, or `last_tribulation`.
## Commits `"ascended"` ending ONLY on 4-wave survival or disabled ritual; materializes & escrows
## Continue-mode Ascension victory rewards BEFORE `_end_life("ascended", ...)`.
## Action. Returns {ok, ascended, final_ending, tribulation_enabled, ritual_bypassed, sanctuary_prep_mult, ...};
## a frontend calls it through run() (ADR-0006).
func attempt_ascension(tk_prep: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if not TribulationRules.can_attempt_ascension(player, gd):
		var req_lv: int = int(TribulationRules.ascension_step(gd).get("required_level", gd.ladder().level_cap))
		return _fail(
			"You must reach Lv %d pinnacle before attempting Ascension." % req_lv,
			"not_at_pinnacle",
			{"code": "not_at_pinnacle", "required_level": req_lv, "current_level": player.level}
		)
	var sh: StatSheet = sheet()
	var lines: Array = []
	# Stage on immutable sanctuary quote & merged prep (ADR-0006: zero mutations before runner accepts).
	var merged_prep: Dictionary = tribulation_prep.duplicate(true).merged(tk_prep, true)
	var sanc_quote: Dictionary = quote_ascension_sanctuary(self, tk_prep)
	var sanctuary_mult: float = float(sanc_quote.get("mult", 1.0))
	var sanc_fee_reserved: int = (
		int(round(float(sanc_quote.get("fee_lt", 0.0))))
		if (
			bool(sanc_quote.get("eligible", false))
			and bool(sanc_quote.get("affordable", false))
			and float(sanc_quote.get("fee_lt", 0.0)) > 0.0
			and str(sanc_quote.get("source", "")) == "tinh_that"
		)
		else 0
	)
	var fight_prep: Dictionary = {
		"situation": "foreseen", "phu_bao_armed": bool(merged_prep.get("phu_bao_armed", false))
	}
	if not Dictionary(_fight_prep_talismans.get("beast_active", {})).is_empty():
		fight_prep["beast_active"] = Dictionary(_fight_prep_talismans.get("beast_active", {})).duplicate(true)
	if not Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).is_empty():
		fight_prep["deploy_overrides"] = Dictionary(_fight_prep_talismans.get("deploy_overrides", {})).duplicate(true)
	var eff_prep_choices: Dictionary = effective_prep_choices("foreseen")
	if not eff_prep_choices.is_empty():
		fight_prep["prep_choices"] = eff_prep_choices
	if player.stored_jade_art != "":
		fight_prep["stored_jade_art"] = player.stored_jade_art
	if player.si_chosen_tag != "":
		fight_prep["si_chosen_tag"] = player.si_chosen_tag
	for pk in ["offense_prep", "defense_prep"]:
		if merged_prep.get(pk) is Dictionary and not (merged_prep[pk] as Dictionary).is_empty():
			fight_prep[pk] = (merged_prep[pk] as Dictionary).duplicate(true)
	if merged_prep.has("sealed_art_def"):
		fight_prep["sealed_art_def"] = merged_prep["sealed_art_def"]
	var prep_chk: Dictionary = Talismans.validate_fight_prep(
		db, player, gd, fight_prep, FighterCompiler.has_slotted_shield_ward(player, gd, db, fight_prep)
	)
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
		var saved_lt: int = player.linh_thach
		if sanc_fee_reserved > 0:
			player.linh_thach = maxi(0, saved_lt - sanc_fee_reserved)
		Diagrams.compile_for(
			gd, db, player, wp, sh, FightRequest.Situation.FORESEEN, -1, fuel_due if wave_k == 1 else []
		)
		player.linh_thach = saved_lt
	var stock_norm: Dictionary = {}
	var stock: Dictionary = _tribulation_talisman_stock()
	for sk in stock.keys():
		stock_norm[str(sk)] = int(stock[sk])
	var prep := {
		"ward": str(player.diagram.get("id", "")),
		"diagram_level": int(player.diagram.get("level", 0)),
		"diagram_placement": Array(player.diagram.get("placement", [])).map(func(dp): return str(dp)),
		"diagram_lay": bool(player.diagram.get("lay", true)),
		"place_id": str(player.location_id),
		"consumable_stock": stock_norm,
		"run_remaining": _tribulation_run_remaining(),
		"run_pb_charges": _tribulation_pb_charges(),
		"fight_stock_cap": Talismans.fight_stock_cap(sh, gd),
		"phu_bao_armed": bool(fight_prep.get("phu_bao_armed", false)),
		"offense_prep": valid_off_prep,
		"defense_prep": valid_def_prep,
		"sanctuary_prep_mult": sanctuary_mult,
	}
	var asc_step: Dictionary = TribulationRules.ascension_step(gd)
	var run_params := {
		"world_seed": seed_value,
		"char_id": player.id,
		"step": asc_step,
		"step_id": str(asc_step.get("id", TribulationRules.ASCENSION_STEP_ID)),
		"player_profile": prof,
		"prep": prep,
		"place_tags": _tribulation_place_tags(),
		"start_vitality": player.vitality,
		"abs_season": season_index(),
		"log_enabled": true,
		"diagram_apply_fn": diagram_apply_fn,
		"tribulation_enabled": tribulation_enabled,
		"sanctuary_prep_mult": sanctuary_mult,
	}
	if tk_prep.has("_test_pool") and tk_prep["_test_pool"] is Array:
		run_params["pool"] = tk_prep["_test_pool"]
	var tk: Dictionary = TribulationRunner.run_ascension(run_params, gd, tribulation_fight_fn)
	if not bool(tk.get("ok", false)):
		return _fail(
			"Ascension Tribulation error: %s" % str(tk.get("error", "unknown")),
			str(tk.get("error", "ascension_error"))
		)
	# --- COMMIT POINT: runner accepted; now clear prep, charge sanctuary fee, store result ---
	tribulation_prep = {}
	clear_fight_prep()
	last_tribulation = tk
	var gp_fee_paid: int = 0
	var bypassed: bool = bool(tk.get("ritual_bypassed", false))
	if not bypassed:
		if sanc_fee_reserved > 0:
			var gp_charge: Dictionary = GreatProjects.charge_per_use_perk_fee(
				gd, db, player, player.location_id, "tinh_that", false
			)
			if bool(gp_charge.get("ok", false)):
				gp_fee_paid = int(gp_charge.get("paid", 0))
		var end_m: Dictionary = Dictionary(tk.get("end_meters", {}))
		if not end_m.is_empty():
			player.save_fight_meters(end_m)
		for due in fuel_due:
			Diagrams.pay_fuel(db, due[0], int(due[1]))
		tk["talisman_settlement"] = TribulationRunner.settle_talismans(db, player, gd, sh, tk, seed_value)
		for w in Array(tk.get("waves", [])):
			lines.append(str(w.get("header", "")))
			lines.append(
				"  -> %s (%s, %.1f s | HP %.0f/%.0f, Qi %.0f/%.0f)"
				% [
					"CLEARED" if bool(w.get("cleared", false)) else "FAILED",
					str(w.get("ending", "")),
					float(w.get("seconds", 0.0)),
					float(w.get("health_end", 0.0)),
					float(w.get("health_max", 0.0)),
					float(w.get("qi_end", 0.0)),
					float(w.get("qi_max", 0.0)),
				]
			)
	var ascended: bool = bool(tk.get("ascended", false))
	var final_ending: String = str(tk.get("final_ending", "ascended" if ascended else "failed"))
	var escrowed_reward_ids: Array = []
	if ascended:
		_record_milestone("player_ascended")
		if not bypassed and playthrough_mode == KarmicRules.MODE_CONTINUE:
			escrowed_reward_ids = _escrow_ascension_victory_rewards(tk, tk_prep)
		if bypassed:
			lines.append("*** ASCENSION RITUAL COMPLETE! You step through the Heavenly Gate into the Upper Realm. ***")
		else:
			lines.append(
				"*** NINE HEAVENS ASCENSION CLEARED (%d/%d)! You shatter the vault of heaven and ascend! ***"
				% [int(tk.get("waves_cleared", 0)), int(tk.get("wave_count", 4))]
			)
			if not escrowed_reward_ids.is_empty():
				lines.append(
					"  Escrowed %d Ascension treasure(s) into your lineage heirloom pool for Continue succession."
					% escrowed_reward_ids.size()
				)
		_end_life("ascended", "", "ascended")
		lines.append_array(death_lines())
		_events.append(
			{
				"kind": "ascension",
				"ascended": true,
				"final_ending": final_ending,
				"ritual_bypassed": bypassed,
				"waves_cleared": int(tk.get("waves_cleared", 0)),
				"ascension_heirlooms_escrowed": escrowed_reward_ids.duplicate(),
			}
		)
	else:
		var fb: Dictionary = Dictionary(tk.get("fatal_boss", {}))
		var fw: int = int(tk.get("fatal_wave", int(tk.get("waves_cleared", 0)) + 1))
		var fb_name: String = str(fb.get("name", str(fb.get("id", "?"))))
		db.log_event(
			year,
			season,
			"player_tribulation_failed",
			"%s vẫn lạc dưới Cửu Thiên Phi Thăng Kiếp tại đợt %d trước %s." % [player.name, fw, fb_name],
			[player.id],
			[player.location_id],
			[],
			{
				"step_id": str(tk.get("step_id", TribulationRules.ASCENSION_STEP_ID)),
				"cause": "tribulation",
				"ascension": true,
				"waves_cleared": int(tk.get("waves_cleared", 0)),
				"fatal_wave": fw,
				"fatal_boss": str(fb.get("id", "")),
				"fail_reason": str(tk.get("fail_reason", "")),
				"text_key": "history.player_tribulation_failed",
				"text_params": {"a": player.name, "wave": fw, "boss": fb_name},
			}
		)
		_end_life("Cửu Thiên Phi Thăng Kiếp (%s, đợt %d)" % [fb_name, fw], "", "tribulation")
		lines.append("Ascension Tribulation failed on wave %d against %s." % [fw, fb_name])
		lines.append_array(death_lines())
		_events.append(
			{
				"kind": "ascension",
				"ascended": false,
				"final_ending": "failed",
				"ritual_bypassed": false,
				"waves_cleared": int(tk.get("waves_cleared", 0)),
				"fatal_wave": fw,
				"fatal_boss": fb_name,
			}
		)
	sync_player()
	_bump_state_revision()
	return {
		"ok": true,
		"ascended": ascended,
		"final_ending": final_ending,
		"status": playthrough_status,
		"tribulation_enabled": tribulation_enabled,
		"ritual_bypassed": bypassed,
		"sanctuary_prep_mult": sanctuary_mult,
		"sanctuary_quote": sanc_quote,
		"gp_fee_paid": gp_fee_paid,
		"waves_cleared": int(tk.get("waves_cleared", 0)),
		"wave_count": int(tk.get("wave_count", 0)),
		"ascension_heirlooms_escrowed": escrowed_reward_ids,
		"tribulation": tk,
		"lines": lines,
	}


## Concludes a Lv 110 pinnacle life peacefully without ascending (*An nhiên tọa hóa*; Council P0-10).
## Distinct non-ascension ending: does not set `ascended_upper_realm` or grant ascension karma bonus.
## Action. Returns {ok, ascended, final_ending, cause, lines}; a frontend calls it through run() (ADR-0006).
func retire_peacefully() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if not TribulationRules.can_attempt_ascension(player, gd):
		var req_lv: int = int(TribulationRules.ascension_step(gd).get("required_level", gd.ladder().level_cap))
		return _fail(
			"Peaceful pinnacle retirement (*An nhiên tọa hóa*) opens at Lv %d pinnacle." % req_lv,
			"not_at_pinnacle",
			{"code": "not_at_pinnacle", "required_level": req_lv, "current_level": player.level}
		)
	var cause_s: String = "An nhiên tọa hóa ở tuổi %d" % int(player.age)
	_record_milestone("player_peaceful_retirement")
	db.log_event(
		year,
		season,
		"player_peaceful_retirement",
		"%s viên mãn công đức, an nhiên tọa hóa ở tuổi %d." % [player.name, int(player.age)],
		[player.id],
		[player.location_id],
		[],
		{
			"newsworthy": true,
			"cause": "peaceful_retirement",
			"text_key": "history.player_peaceful_retirement",
			"text_params": {"a": player.name, "age": int(player.age)},
		}
	)
	_end_life(cause_s, "", "peaceful_retirement")
	_events.append({"kind": "peaceful_retirement", "ascended": false, "final_ending": "peaceful_retirement"})
	sync_player()
	_bump_state_revision()
	var lines: Array = [
		"You release worldly attachments and pass peacefully in serene meditation (*An nhiên tọa hóa*, age %d)."
		% int(player.age)
	]
	lines.append_array(death_lines())
	return {
		"ok": true,
		"ascended": false,
		"final_ending": "peaceful_retirement",
		"cause": cause_s,
		"lines": lines,
	}


## Latches [member Character.aged_old] once the player crosses >= 92% of their current realm's lifespan.
func _latch_player_aged_old() -> void:
	if player == null or gd == null or player.aged_old:
		return
	if player.age >= 0.92 * maxf(1.0, CultivationRules.lifespan(player, gd, sheet()).total):
		player.aged_old = true


## The player-only breakthrough_succeeded event: Mutation Awakening when capability #24 is held
## (linh-can.md rule 10). Only a formed variant is recorded.
func _on_breakthrough_succeeded() -> Array:
	_breakthrough_pha_canh_override = null
	if player != null and player.is_player:
		if not player.breakthrough_ages.has(player.realm_index):
			player.breakthrough_ages[player.realm_index] = maxf(0.0, float(player.age))
		if (
			gd != null
			and player.realm_index == gd.realm_index("hoa_than")
			and player.hoa_than_root_tier == 0
			and player.linh_can != null
		):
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
		return {
			"ok": false,
			"failed_node_id": node_id,
			"reason": "insufficient_points",
			"reason_code": "no_points",
			"text_key": "ui.dao_do.err_no_points",
			"params": {"needed": targets.size(), "have": player.tree_points},
			"lines": ["The route costs %d points; you have %d." % [targets.size(), player.tree_points]],
		}
	if targets.is_empty():
		return {
			"ok": false,
			"failed_node_id": node_id,
			"reason": "unreachable",
			"reason_code": "not_connected",
			"text_key": "ui.dao_do.err_not_connected",
			"params": {"node_id": node_id},
			"lines": ["This Dao Mark cannot be reached from your currently open marks."],
		}
	if targets.size() > player.tree_points:
		return {
			"ok": false,
			"failed_node_id": node_id,
			"reason": "insufficient_points",
			"reason_code": "no_points",
			"text_key": "ui.dao_do.err_no_points",
			"params": {"needed": targets.size(), "have": player.tree_points},
			"lines": ["Path needs %d points; you have %d." % [targets.size(), player.tree_points]],
		}
	return allocate_dao_do_plan(targets, [])


static func _map_dao_do_allocate_error(nid: int, nd_name: String, raw_reason: String) -> Dictionary:
	var low: String = raw_reason.strip_edges().to_lower()
	var code: String = "cannot_allocate"
	var tkey: String = "ui.dao_do.err_cannot_allocate"
	var clean_msg: String = "Cannot open this Dao Mark right now."
	var extra_params: Dictionary = {}
	if low.contains("not connected"):
		code = "not_connected"
		tkey = "ui.dao_do.err_not_connected"
		clean_msg = "This Dao Mark must connect to an already-open mark."
	elif low.contains("no unspent points"):
		code = "no_points"
		tkey = "ui.dao_do.err_no_points"
		clean_msg = "You have no unspent Dao Points."
	elif low.contains("already open"):
		code = "already_allocated"
		tkey = "ui.dao_do.err_already_allocated"
		clean_msg = "That Dao Mark is already open."
	elif low.contains("no such"):
		code = "unknown_node"
		tkey = "ui.dao_do.err_unknown_node"
		clean_msg = "That Dao Mark does not exist."
	elif low.contains("chaos land"):
		code = "chaos_gate"
		tkey = "ui.dao_do.err_chaos_gate"
		clean_msg = "The Chaos region requires Primordial Chaos or five-element purity."
	elif low.contains("capability notable needs"):
		code = "realm_too_low"
		tkey = "ui.dao_do.err_realm_too_low"
		var cap_prefix := "capability notable needs"
		var cap_idx: int = low.find(cap_prefix)
		var req_realm: String = raw_reason.substr(cap_idx + cap_prefix.length()).strip_edges() if cap_idx >= 0 else ""
		if req_realm != "":
			extra_params["realm"] = req_realm
			clean_msg = "Requires %s to open this capability notable." % req_realm
		else:
			clean_msg = "Your cultivation realm is too low for that capability notable."
	elif low.contains("mutually exclusive"):
		code = "mutually_exclusive"
		tkey = "ui.dao_do.err_mutually_exclusive"
		clean_msg = "That capability conflicts with an already-held capability."
	var out_params: Dictionary = {"node_id": nid, "name": nd_name}
	for k in extra_params:
		out_params[k] = extra_params[k]
	return {
		"reason_code": code,
		"text_key": tkey,
		"params": out_params,
		"line": ("%s: %s" % [nd_name, clean_msg]) if nd_name != "" else clean_msg,
	}


static func _map_dao_do_mastery_error(m_sim: Dictionary) -> Dictionary:
	var code: String = str(m_sim.get("reason_code", "invalid_mastery")).strip_edges()
	var tkey: String = "ui.dao_do.err_mastery_invalid"
	var fallback: String = "Cannot apply that Cluster Mastery selection."
	var params: Dictionary = {}
	if m_sim.has("failed_cluster_id"):
		params["cluster_id"] = int(m_sim.get("failed_cluster_id", -1))
	if m_sim.has("failed_mastery_id"):
		params["mastery_id"] = str(m_sim.get("failed_mastery_id", ""))
	if m_sim.has("reallocate_fee_lt"):
		params["fee_lt"] = int(m_sim.get("reallocate_fee_lt", 0))
	if m_sim.has("reallocated_count"):
		params["count"] = int(m_sim.get("reallocated_count", 0))
	match code:
		"missing_context":
			tkey = "ui.dao_do.err_mastery_missing_context"
			fallback = "Đạo Đồ mastery data is currently unavailable."
		"catalog_missing":
			tkey = "ui.dao_do.err_mastery_catalog_missing"
			fallback = "Cluster Mastery records are not loaded."
		"invalid_cluster":
			tkey = "ui.dao_do.err_mastery_invalid_cluster"
			fallback = "That cluster does not support Cluster Mastery."
		"invalid_option":
			tkey = "ui.dao_do.err_mastery_invalid_option"
			fallback = "That Cluster Mastery option is unrecognized."
		"invalid_pick":
			tkey = "ui.dao_do.err_mastery_invalid_pick"
			fallback = "Invalid Cluster Mastery selection."
		"empty_picks":
			tkey = "ui.dao_do.err_mastery_empty_picks"
			fallback = "No Cluster Mastery options were selected."
		"duplicate_cluster_in_batch":
			tkey = "ui.dao_do.err_mastery_duplicate_cluster"
			fallback = "Only one Mastery may be chosen per cluster."
		"group_mismatch":
			tkey = "ui.dao_do.err_mastery_group_mismatch"
			fallback = "That Mastery does not match the cluster's affinity group."
		"cluster_already_allocated":
			tkey = "ui.dao_do.err_mastery_cluster_already_allocated"
			fallback = "That cluster already holds an allocated Mastery."
		"already_chosen":
			tkey = "ui.dao_do.err_mastery_already_chosen"
			fallback = "That cluster already holds the selected Mastery."
		"cluster_locked":
			tkey = "ui.dao_do.err_mastery_cluster_locked"
			fallback = "Allocate a notable in that cluster before claiming its Mastery."
		"insufficient_points":
			tkey = "ui.dao_do.err_mastery_insufficient_points"
			fallback = "Not enough Mastery Points remaining."
		"already_taken_globally":
			tkey = "ui.dao_do.err_mastery_already_taken_globally"
			fallback = "That Mastery option is already active in another cluster."
		"insufficient_linh_thach":
			tkey = "ui.dao_do.err_mastery_insufficient_stones"
			fallback = "Not enough Spirit Stones ({fee_lt} required) to reallocate Cluster Masteries."
		_:
			code = "invalid_mastery"
	return {
		"reason_code": code,
		"text_key": tkey,
		"params": params,
		"line": _tr_fmt(tkey, fallback, params),
	}


## Atomically validates and applies a staged Đạo Đồ plan of [param node_ids] and optional
## [param mastery_picks] (`Array` or `Dictionary`) against a cloned [Character] (`T2-02`, `Codex P2-08`).
## If ANY mark or mastery step fails validation, returns `{ok: false, failed_node_id, reason, lines}`
## with ZERO state mutation and ZERO rating refreshes; on success, commits every mark + mastery
## together with ONE single `_sync_and_rate()` call.
## Action. Returns {ok, failed_node_id, reason, opened_nodes, masteries_applied, points_left, lines, ...};
## a frontend calls it through run() (ADR-0006).
func allocate_dao_do_plan(node_ids: Array, mastery_picks: Variant = []) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if playthrough_status != KarmicRules.STATUS_ACTIVE:
		return {
			"ok": false,
			"failed_node_id": -1,
			"reason": "life_ended",
			"reason_code": "life_ended",
			"text_key": "ui.dao_do.err_life_ended",
			"params": {},
			"lines": ["This life has ended."],
		}
	var has_masteries: bool = (
		(mastery_picks is Array and not (mastery_picks as Array).is_empty())
		or (mastery_picks is Dictionary and not (mastery_picks as Dictionary).is_empty())
	)
	if node_ids.is_empty() and not has_masteries:
		return {
			"ok": false,
			"failed_node_id": -1,
			"reason": "empty_plan",
			"reason_code": "empty_plan",
			"text_key": "ui.dao_do.err_empty_plan",
			"params": {},
			"lines": ["Nothing in the staged Đạo Đồ plan to apply."],
		}
	# Phase 1: atomic dry-run on a cloned Character (zero DB or player mutations).
	var sim: Character = Character.from_dict(player.to_dict())
	var clean_nodes: Array = []
	for raw_nid in node_ids:
		var nid: int = int(raw_nid)
		var check: Dictionary = tree.can_allocate(sim, nid, gd)
		if not bool(check.get("ok", false)):
			var rsn: String = str(check.get("reason", "cannot_allocate"))
			var nd_name: String = str(tree.node(nid).get("name", ""))
			var mapped: Dictionary = _map_dao_do_allocate_error(nid, nd_name, rsn)
			return {
				"ok": false,
				"failed_node_id": nid,
				"reason": str(mapped.reason_code),
				"reason_code": str(mapped.reason_code),
				"text_key": str(mapped.text_key),
				"params": Dictionary(mapped.params),
				"lines": [str(mapped.line)],
			}
		tree.open_node(sim, nid, gd)
		clean_nodes.append(nid)
	if has_masteries:
		var m_sim: Dictionary = DaoDoMastery.apply_masteries(sim, gd, tree, mastery_picks, null)
		if not bool(m_sim.get("ok", false)):
			var m_mapped: Dictionary = _map_dao_do_mastery_error(m_sim)
			return {
				"ok": false,
				"failed_node_id": -1,
				"reason": str(m_mapped.reason_code),
				"reason_code": str(m_mapped.reason_code),
				"text_key": str(m_mapped.text_key),
				"params": Dictionary(m_mapped.params),
				"lines": [str(m_mapped.line)],
			}
	# Phase 2: commit all marks + masteries atomically onto live player, then one single _sync_and_rate().
	var lines: Array = []
	for nid_v in clean_nodes:
		var nid: int = int(nid_v)
		var opened: Dictionary = tree.open_node(player, nid, gd)
		var nd: Dictionary = tree.node(nid)
		if (
			(bool(nd.get("gated", false)) or int(nd.get("area_kind", -1)) == DaoDoTree.AREA_CHAOS)
			and str(nd.get("kind", "")) != "start"
			and nid != 0
		):
			_record_milestone("dao_do_chaos_opened")
		lines.append("Opened #%d %s: %s" % [nid, nd.name, tree.describe_mods(nid, player.linh_can, gd)])
		for id in opened.road:
			lines.append(
				(
					"  %s purity +%s (now %s)."
					% [
						gd.element_label(str(id)),
						LinhCan.fmt(float(opened.road[id])),
						LinhCan.fmt(player.linh_can.purity(str(id)))
					]
				)
			)
		if int(opened.cap) > 0:
			lines.append(
				(
					"  Capability gained: %s. %s"
					% [gd.capability(int(opened.cap)).name, gd.capability(int(opened.cap)).desc]
				)
			)
	var applied_masteries: Array = []
	var mastery_eid: String = ""
	if has_masteries:
		var m_res: Dictionary = DaoDoMastery.apply_masteries(player, gd, tree, mastery_picks, db)
		applied_masteries = Array(m_res.get("applied", [])).duplicate(true)
		lines.append_array(Array(m_res.get("lines", [])))
		var names_arr := PackedStringArray()
		for st_v in applied_masteries:
			if st_v is Dictionary:
				names_arr.append(str((st_v as Dictionary).get("name", (st_v as Dictionary).get("mastery_id", ""))))
		var mast_str: String = ", ".join(names_arr)
		mastery_eid = db.log_event(
			year,
			season,
			"dao_do_mastery",
			"%s attuned Cluster Mastery: %s." % [player.name, mast_str],
			[player.id],
			[player.location_id] if player.location_id != "" else [],
			[],
			{
				"applied": applied_masteries,
				"batch_spent": int(m_res.get("spent", applied_masteries.size())),
				"text_key": "history.dao_do_mastery",
				"text_params": {"actor": player.name, "masteries": mast_str},
			}
		)
		_events.append({"kind": "dao_do_mastery", "applied": applied_masteries, "world_event_id": mastery_eid})
	_sync_and_rate()
	return {
		"ok": true,
		"failed_node_id": -1,
		"reason": "",
		"opened_nodes": clean_nodes,
		"masteries_applied": applied_masteries,
		"points_left": player.tree_points,
		"mastery_points_left": DaoDoMastery.points_unspent(player, gd),
		"world_event_id": mastery_eid,
		"lines": lines,
	}


## Atomically allocates [param node_ids] on the main Đạo Đồ via [method allocate_dao_do_plan] (`T2-02`).
## Action. Returns {ok, failed_node_id, reason, opened_nodes, points_left, lines, ...};
## a frontend calls it through run() (ADR-0006).
func allocate_dao_do_nodes(node_ids: Array) -> Dictionary:
	return allocate_dao_do_plan(node_ids, [])


## The starts the player's root may pick (Đạo Đồ rule 3), as {id, key, name, current}.
## Read-only. Never changes the world (ADR-0006 decision 1).
func tree_starts() -> Array:
	if gd == null or tree == null or player == null:
		return []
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
		return {
			"ok": false, "lines": ["Your root may start at: %s." % ", ".join(tree_starts().map(func(x): return x.key))]
		}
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
	var fail_tm := func(err_msg: String, reason: String, extra: Dictionary = {}) -> Dictionary:
		var b: int = DaoDoMastery.points_total(player, gd) if (player != null and gd != null) else 0
		var sp: int = DaoDoMastery.points_spent(player) if player != null else 0
		var rem: int = maxi(0, b - sp)
		var out := {
			"ok": false,
			"error": err_msg,
			"reason": reason,
			"reason_code": reason,
			"applied": [],
			"budget": b,
			"spent": sp,
			"remaining": rem,
			"mastery_points_left": rem,
			"masteries": player.dao_do_masteries.duplicate(true) if player != null else {},
			"lines": [err_msg],
		}
		return out.merged(extra, true)
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		var g_lines: Array = Array(g.get("lines", []))
		var g_err: String = str(g_lines[0]) if not g_lines.is_empty() else "Action not allowed."
		return fail_tm.call(g_err, _guard_reason(g), {"lines": g_lines if not g_lines.is_empty() else [g_err]})
	if playthrough_status != KarmicRules.STATUS_ACTIVE:
		return fail_tm.call("This life has ended. Use 'new' to begin another.", "life_ended")
	var res: Dictionary = DaoDoMastery.apply_masteries(player, gd, tree, picks, db)
	var budget_now: int = DaoDoMastery.points_total(player, gd)
	var spent_now: int = DaoDoMastery.points_spent(player)
	var rem_now: int = DaoDoMastery.points_unspent(player, gd)
	if not bool(res.get("ok", false)):
		var err_msg: String = str(res.get("reason", "Invalid Cluster Mastery pick."))
		var fail_out: Dictionary = (
			res
			. duplicate(true)
			. merged(
				{
					"ok": false,
					"error": err_msg,
					"applied": [],
					"budget": budget_now,
					"spent": spent_now,
					"remaining": rem_now,
					"mastery_points_left": rem_now,
					"masteries": player.dao_do_masteries.duplicate(true),
				},
				true
			)
		)
		if not (fail_out.get("lines", null) is Array) or (fail_out["lines"] as Array).is_empty():
			fail_out["lines"] = [err_msg]
		return fail_out
	var applied_steps: Array = Array(res.get("applied", [])).duplicate(true)
	var batch_spent: int = int(res.get("spent", applied_steps.size()))
	var names_arr := PackedStringArray()
	for st_v in applied_steps:
		if st_v is Dictionary:
			names_arr.append(str((st_v as Dictionary).get("name", (st_v as Dictionary).get("mastery_id", ""))))
	var mast_str: String = ", ".join(names_arr)
	var eid: String = db.log_event(
		year,
		season,
		"dao_do_mastery",
		"%s attuned Cluster Mastery: %s." % [player.name, mast_str],
		[player.id],
		[player.location_id] if player.location_id != "" else [],
		[],
		{
			"applied": applied_steps,
			"batch_spent": batch_spent,
			"text_key": "history.dao_do_mastery",
			"text_params": {"actor": player.name, "masteries": mast_str},
		}
	)
	_sync_and_rate()
	_events.append({"kind": "dao_do_mastery", "applied": applied_steps, "world_event_id": eid})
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


## Unallocates a single connectivity-safe leaf node on the main Đạo Đồ via Linh Thạch or Tẩy Mạch Đan (MP-16b).
## Action. Returns {ok, reason, reason_code, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func tree_unallocate(node_id: int, use_pill: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if tree == null:
		return _fail("Đạo Đồ respec is unavailable.", "respec_unavailable")
	var res: Dictionary = tree.unallocate_node(player, node_id, gd, db, use_pill)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = player.tree_points
	return res


## Unallocates a single connectivity-safe leaf node on a Technique Side Tree via Linh Thạch or Tẩy Mạch Đan (MP-16b).
## Action. Returns {ok, reason, reason_code, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func side_tree_unallocate(tree_id: String, node_id: String, use_pill: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = SideTree.unallocate_node(player, gd, db, tree_id, node_id, use_pill)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = player.tree_points
	return res


## Unallocates a single Cluster Mastery via Linh Thạch or Tẩy Mạch Đan (Council P1-3).
## Action. Returns {ok, reason, reason_code, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func unallocate_mastery(target_id: Variant, use_pill: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = DaoDoMastery.unallocate_mastery(player, target_id, gd, db, use_pill, tree)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = DaoDoMastery.points_unspent(player, gd)
	return res


## Atomically unallocates a connected main Đạo Đồ subtree rooted at [param root_node_id] (Council P1-3).
## Action. Returns {ok, reason, reason_code, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func respec_subtree(root_node_id: int, use_pill: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if tree == null:
		return _fail("Đạo Đồ respec is unavailable.", "respec_unavailable")
	var res: Dictionary = tree.respec_subtree(player, root_node_id, gd, db, use_pill)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = player.tree_points
	return res


## Unallocates a single connectivity-safe Dao Way leaf node via Linh Thạch or Tẩy Mạch Đan (Council P1-3).
## Action. Returns {ok, reason, reason_code, points_left, lines, ...}; a frontend calls it through run() (ADR-0006).
func unallocate_way_node(way_id: String, node_id: int, use_pill: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = DaoWay.unallocate_way_node(player, way_id, node_id, gd, db, use_pill)
	if not bool(res.get("ok", false)):
		return res
	_sync_and_rate()
	_bump_state_revision()
	res["points_left"] = player.tree_points
	return res


## Rerolls the pending Dao Way Glimpse offer once (`rerolls_used < 1`, 0 session.rng draws; MP-16c).
## Action. Returns {ok, offer, rerolls_used, lines}; a frontend calls it through run() (ADR-0006).
## Opens a Realm / Avatar Dao Way Glimpse offer with optional [param focus_category] attunement (`T2-06`).
## Deterministic keyed offer (`0` draws on `session.rng`), gated by `DaoWay.can_glimpse()`.
## Action. Returns {ok, dao_glimpse, offer, focus_category, lines, ...}; a frontend calls it through run() (ADR-0006).
func glimpse_dao_way(focus_category: String = "", way_id: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if not DaoWay.can_glimpse(player, gd):
		return _fail("No Dao Way Glimpse slot is currently available.", "glimpse_unavailable")
	var fcat: String = focus_category.strip_edges()
	if fcat != "" and not DaoWay.is_valid_category(gd, fcat):
		return _fail("Unknown Dao Way focus category '%s'." % fcat, "invalid_focus_category")
	var slot_key: String = DaoWay.glimpse_slot_key(player, gd)
	if slot_key == "":
		return _fail("No Dao Way Glimpse slot is currently available.", "glimpse_unavailable")
	var offer_ids: Array = _roll_slip_glimpse_offer(slot_key, way_id.strip_edges(), fcat)
	if offer_ids.is_empty():
		return _fail("No eligible Dao Ways remain to glimpse.", "no_eligible_ways")
	var payload := {
		"realm": player.realm_index,
		"offer": offer_ids.duplicate(),
		"source_event": "dao_glimpse_meditation",
		"slot_key": slot_key,
		"focus_category": fcat,
	}
	pending_way_glimpse = payload.duplicate(true)
	_events.append(payload.merged({"kind": "dao_glimpse"}, true))
	_sync_and_rate()
	var offer_names: Array = offer_ids.map(func(wid): return str(DaoWay.way(gd, str(wid)).get("name", wid)))
	return {
		"ok": true,
		"offer": offer_ids.duplicate(),
		"focus_category": fcat,
		"dao_glimpse": pending_way_glimpse.duplicate(true),
		"lines": ["Glimpse of The Way (Ngộ Đạo): %s" % ", ".join(offer_names)],
	}


## Rerolls the active Realm / Avatar Dao Way Glimpse offer once per glimpse, with optional [param focus_category] attunement (`T2-06`).
## Action. Returns {ok, offer, rerolls_used, focus_category, lines}; a frontend calls it through run() (ADR-0006).
func way_reroll_glimpse(focus_category: String = "") -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.", "no_game")
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return _fail("This life has ended. Use 'new' to begin another.", "life_ended")
	if pending_way_glimpse.is_empty():
		return _fail("No Way Glimpse offer is waiting.", "no_pending_way_glimpse")
	var used: int = int(pending_way_glimpse.get("rerolls_used", 0))
	if used >= 1:
		return _fail("This Way Glimpse has already been rerolled.", "reroll_exhausted")
	var fcat: String = focus_category.strip_edges()
	if fcat == "":
		fcat = str(pending_way_glimpse.get("focus_category", "")).strip_edges()
	if fcat != "" and not DaoWay.is_valid_category(gd, fcat):
		return _fail("Unknown Dao Way focus category '%s'." % fcat, "invalid_focus_category")
	var realm_i: int = int(pending_way_glimpse.get("realm", player.realm_index))
	var slot_key: String = str(pending_way_glimpse.get("slot_key", str(realm_i))).strip_edges()
	if slot_key == "":
		slot_key = str(realm_i)
	var prev_offer: Array = Array(pending_way_glimpse.get("offer", [])).duplicate()
	var next_offer: Array = DaoWay.reroll_glimpse_offer(
		player, gd, str(seed_value), slot_key, prev_offer, 0, used + 1, db, fcat
	)
	if next_offer.is_empty():
		return _fail("No alternate Dao Ways available to reroll.", "no_alternate_ways")
	pending_way_glimpse["offer"] = next_offer.duplicate()
	pending_way_glimpse["rerolls_used"] = used + 1
	pending_way_glimpse["focus_category"] = fcat
	_sync_and_rate()
	_bump_state_revision()
	return {
		"ok": true,
		"offer": next_offer.duplicate(),
		"rerolls_used": used + 1,
		"focus_category": fcat,
		"lines": ["You shift your meditation and glimpse %d new Dao Ways." % next_offer.size()],
	}


## Alias for [method way_reroll_glimpse] with optional [param focus_category] attunement (`T2-06`).
## Action. Returns {ok, offer, rerolls_used, focus_category, lines}; a frontend calls it through run() (ADR-0006).
func reroll_dao_way(focus_category: String = "") -> Dictionary:
	return way_reroll_glimpse(focus_category)


## Commits a Way Glimpse pick (or `""` to decline) from [member pending_way_glimpse]
## (design/gdd/dao.md Rules 5-6, Edge Cases, AC-DAO-14, AC-DAO-17; ADR-0016 Decision 3).
## Validates active life and pending offer directly (bypassing `_guard`), opens the chosen Way with
## free `start_id = 0` and writes one WorldDB event, or declines on `""` consuming the realm's
## allowance while leaving offered Ways eligible in future realms.
## Action. Returns {ok, way_id, declined, realm, lines, events, ...}; a frontend calls it through run() (ADR-0006).
func way_pick_glimpse(way_id: String) -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.", "no_game")
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return _fail("This life has ended. Use 'new' to begin another.", "life_ended")
	if pending_way_glimpse.is_empty():
		return _fail("No Way Glimpse offer is waiting.", "no_pending_way_glimpse")
	var realm_i: int = int(pending_way_glimpse.get("realm", player.realm_index))
	var offer: Array = Array(pending_way_glimpse.get("offer", []))
	var slot_key: String = str(pending_way_glimpse.get("slot_key", "")).strip_edges()
	if slot_key == "":
		slot_key = str(realm_i)
	var is_avatar_slot: bool = slot_key == DaoWay.AVATAR_GLIMPSE_KEY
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
			"events": [dec_ev]
		}
	if not offer.has(way_id):
		return _fail("'%s' is not among the offered Ways." % way_id, "invalid_way")
	var w: Dictionary = DaoWay.way(gd, way_id)
	if w.is_empty():
		return _fail("Unknown Way '%s'." % way_id, "unknown_way")
	if player.ways_unlocked.has(way_id):
		return _fail("You have already glimpsed %s." % str(w.get("name", way_id)), "already_unlocked")
	var way_cap: int = DaoWay.max_ways(player, gd)
	if player.ways_unlocked.size() >= way_cap:
		return _fail("You have reached your maximum of %d Ways." % way_cap, "way_cap_reached")
	player.ways_unlocked.append(way_id)
	player.way_nodes_open[way_id] = [int(w.get("start_id", 0))]
	player.way_glimpses_used[slot_key] = true
	if is_avatar_slot:
		player.avatar_way_id = way_id
	pending_way_glimpse = {}
	var way_name: String = str(w.get("name", way_id))
	var ev_data := {
		"way_id": way_id,
		"way_name": way_name,
		"realm": realm_i,
		"text_key": "history.dao_glimpse",
		"text_params": {"actor": player.name, "way_name": way_name, "way_id": way_id},
	}
	if is_avatar_slot:
		ev_data["slot_key"] = slot_key
		ev_data["is_avatar"] = true
	var eid: String = db.log_event(
		year,
		season,
		"dao_glimpse",
		"%s glimpsed %s." % [player.name, way_name],
		[player.id],
		[player.location_id] if player.location_id != "" else [],
		[],
		ev_data
	)
	_sync_and_rate()
	var pick_ev := {"kind": "way_glimpsed", "way_id": way_id, "realm": realm_i, "world_event_id": eid}
	if is_avatar_slot:
		pick_ev["slot_key"] = slot_key
		pick_ev["is_avatar"] = true
	_events.append(pick_ev)
	var title_s: String = str(w.get("title", ""))
	return {
		"ok": true,
		"way_id": way_id,
		"declined": false,
		"realm": realm_i,
		"slot_key": slot_key,
		"is_avatar": is_avatar_slot,
		"world_event_id": eid,
		"lines": ["You glimpsed %s (%s)." % [way_name, title_s] if title_s != "" else "You glimpsed %s." % way_name],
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
		s += (
			" Before opening a Dao mark you may move it: 'tree start <%s>'."
			% "|".join(others.map(func(x): return x.key))
		)
	return s


func _check_natal_removed_if_gone(item_id: String = "") -> void:
	var tid: String = item_id if item_id != "" else player.natal_item_id
	if tid == "" or player.natal_item_id != tid:
		return
	var it: Dictionary = db.get_record("items", tid)
	if it.is_empty() or str(it.get("owner_id", "")) != player.id:
		Refinery.handle_natal_item_removed(gd, player, tid, false)


func _finish_market_result(r: Dictionary, deep: bool = true) -> Dictionary:
	if bool(r.get("ok", false)):
		_bump_state_revision()
	sync_player()
	var out: Dictionary = r.duplicate(deep)
	out["lines"] = [str(r.get("message", ""))]
	return out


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
	if bool(r.get("ok", false)):
		_codex_note_item(db.get_record("items", str(r.get("item_id", item_id))))
	return _finish_market_result(r, false)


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
		_check_natal_removed_if_gone(item_id)
	return _finish_market_result(r, false)


## Sells an unbound, `charges >= 1` *Phù Bảo* via exact 3-branch collector resale (market.md F4, AC-MK-08b;
## 0 seasons, Look-only locked via `_guard_mutating`).
## Action. Returns {ok, reason, branch, paid, offer_raw, capped_offer, lines, ...}; a frontend calls it through run() (ADR-0006).
func sell_phu_bao_collector(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = market.sell_phu_bao_collector(player, player.location_id, item_id, opts)
	if bool(r.get("ok", false)):
		_check_natal_removed_if_gone(item_id)
	return _finish_market_result(r, false)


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
	var r: Dictionary = _MarketPavilion.pawn_item(
		gd, db, player, player.location_id, item_id, year, confirmed_flags, season
	)
	if bool(r.get("ok", false)):
		SideTree.refund_item_tree(player, item_id)
		_check_natal_removed_if_gone(item_id)
	return _finish_market_result(r)


## Buys an appraised Tier-2 treasure from the *Vạn Bảo Lâu* Showcase here at 1.80× V_appraised
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b).
## Action. Returns {ok, reason, item_id, price, v_appraised, origin_market, lines, ...};
## a frontend calls it through run() (ADR-0006).
func buy_showcase(item_id: String, confirmed: Variant = true) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketPavilion.buy_showcase(gd, db, player, player.location_id, item_id, confirmed)
	if bool(r.get("ok", false)):
		_codex_note_item(db.get_record("items", str(r.get("item_id", item_id))))
	return _finish_market_result(r)


## Fences one unit of an owned item at a *Hắc Thị* Shadow Desk (`market.fence_item`; 0 seasons,
## strictly MoneyLedger-conserved, bypasses Sect Embargo, rolls scandal risk).
## Action. Returns {ok, paid, scandal, lines, ...}; a frontend calls it through run() (ADR-0006).
func fence_shadow_item(item_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var eff_opts: Dictionary = opts.duplicate(true)
	if not eff_opts.has("year"):
		eff_opts["year"] = year
	if not eff_opts.has("season"):
		eff_opts["season"] = season
	if not eff_opts.has("game_seed"):
		eff_opts["game_seed"] = seed_value
	var r: Dictionary = market.fence_item(player, player.location_id, item_id, eff_opts)
	if bool(r.get("ok", false)):
		_check_natal_removed_if_gone(item_id)
	return _finish_market_result(r)


## Buys an illicit Shadow Showcase lot [param lot_id] at a *Hắc Thị* Shadow Desk (`market.buy_shadow_lot`;
## 0 seasons, strictly MoneyLedger-conserved, bypasses Sect Embargo, rolls scandal risk).
## Action. Returns {ok, item_id, lot_id, paid, scandal, lines, ...}; a frontend calls it through run() (ADR-0006).
func buy_shadow_lot(lot_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var eff_opts: Dictionary = opts.duplicate(true)
	if not eff_opts.has("game_seed"):
		eff_opts["game_seed"] = seed_value
	var r: Dictionary = market.buy_shadow_lot(player, player.location_id, lot_id, year, season, eff_opts)
	if bool(r.get("ok", false)):
		_codex_note_item(db.get_record("items", str(r.get("item_id", ""))))
	return _finish_market_result(r)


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
		gd, db, player, npc_id, player_ids, npc_ids, boot_dir, boot_amt, year, season, seed_value, confirmed, builds
	)
	if bool(r.get("ok", false)):
		for gid in Array(r.get("given_ids", [])):
			if str(gid) != "":
				SideTree.refund_item_tree(player, str(gid))
		for rid in Array(r.get("received_ids", [])):
			if str(rid) != "":
				_codex_note_item(db.get_record("items", str(rid)))
		_check_natal_removed_if_gone()
	return _finish_market_result(r)


## Consigns one unit (`qty == 1` split) of an owned Tier-2 treasure to an announced Periodic Auction
## (0 seasons, Look-only locked via `_guard_mutating`; market.md Rule 10 Ch. 2C, AC-MK-13d).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func consign_auction_item(
	auction_id: String, item_id: String, reserve: int, confirmed_flags: Dictionary = {}
) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_market_result(
		_MarketAuctions.consign_item(
			gd,
			db,
			player,
			player.location_id,
			auction_id,
			item_id,
			reserve,
			season_index(),
			seed_value,
			confirmed_flags,
			builds
		)
	)


## Sets or clears the persistent `watched` flag on Periodic Auction [param auction_id] so seclusion/retreat
## wake stops fire before bidding opens (0 seasons; Council P0-6, Codex GP15).
## Action. Returns {ok, auction_id, watched, reason, lines}; a frontend calls it through run() (ADR-0006).
func watch_auction(auction_id: String, watched: bool = true) -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.", "no_game")
	if life_over or playthrough_status != KarmicRules.STATUS_ACTIVE or not player.alive:
		return _fail("This life has ended. Use 'new' to begin another.", "life_ended")
	var r: Dictionary = _MarketAuctions.set_watched(db, auction_id, watched)
	if not r.has("lines"):
		var msg_w: String = str(r.get("message", ""))
		r["lines"] = [msg_w] if msg_w != "" else []
	if bool(r.get("ok", false)):
		_bump_state_revision()
	return r


## Updates opt-in / default-ON retreat wake preferences for stepped multi-season runs (0 seasons; Council P0-6).
## Action. Returns {ok, retreat_wake_prefs, lines}; a frontend calls it through run() (ADR-0006).
func set_retreat_wake_prefs(prefs: Dictionary) -> Dictionary:
	if db == null or player == null:
		return _fail("No game in progress. Use 'new'.", "no_game")
	for k in DEFAULT_RETREAT_WAKE_PREFS.keys():
		if prefs.has(k):
			retreat_wake_prefs[k] = bool(prefs[k])
	_bump_state_revision()
	return {
		"ok": true,
		"retreat_wake_prefs": retreat_wake_prefs.duplicate(),
		"lines": ["Updated retreat wake preferences."],
	}


## Cancels a pending player consignment before the Auction opens (`0` penalty, refunds deposit; 0 seasons).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func cancel_auction_consignment(auction_id: String, item_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_market_result(_MarketAuctions.cancel_consignment(db, player, auction_id, item_id))


## Enters an `"open"` Periodic Auction at the player's current settlement in `0` seasons (AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_enter(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	return _finish_market_result(_MarketAuctions.auction_enter(gd, db, player, auction_id, season_index(), builds))


## Submits a turn-stepped English bid in an attended `"open"` Auction (0 seasons; market.md F8, AC-MK-13d).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_bid(auction_id: String, bid_amount: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_bid(
		gd, db, MoneyLedger.new(db, player), player, auction_id, bid_amount, season_index(), builds
	)
	if bool(r.get("ok", false)) and bool(r.get("lot_settled", false)):
		var st: Dictionary = r.get("settlement", {}) as Dictionary
		if str(st.get("winner_id", "")) == player.id:
			_record_milestone("auction_lot_won")
			if str(st.get("item_id", "")) != "":
				_codex_note_item(db.get_record("items", str(st.get("item_id", ""))))
	return _finish_market_result(r)


## Submits a Jump Bid (`+15%` / `+30%`) in an attended `"open"` Auction (0 seasons, strictly MoneyLedger-conserved).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_jump_bid(auction_id: String, jump_pct: float) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_jump_bid(
		gd, db, MoneyLedger.new(db, player), player, auction_id, jump_pct, season_index(), builds
	)
	if bool(r.get("ok", false)) and bool(r.get("lot_settled", false)):
		var st: Dictionary = r.get("settlement", {}) as Dictionary
		if str(st.get("winner_id", "")) == player.id:
			_record_milestone("auction_lot_won")
			if str(st.get("item_id", "")) != "":
				_codex_note_item(db.get_record("items", str(st.get("item_id", ""))))
	return _finish_market_result(r)


## Submits a Proxy Max Bid up to [param max_lt] in an attended `"open"` Auction (0 seasons, strictly MoneyLedger-conserved).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_proxy_bid(auction_id: String, max_lt: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_proxy_bid(
		gd, db, MoneyLedger.new(db, player), player, auction_id, max_lt, season_index(), builds
	)
	if bool(r.get("ok", false)) and bool(r.get("lot_settled", false)):
		var st: Dictionary = r.get("settlement", {}) as Dictionary
		if str(st.get("winner_id", "")) == player.id:
			_record_milestone("auction_lot_won")
			if str(st.get("item_id", "")) != "":
				_codex_note_item(db.get_record("items", str(st.get("item_id", ""))))
	return _finish_market_result(r)


## Passes on the active lot (or advances a Consignor Spectator lot) in an attended Auction (0 seasons).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_pass(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_pass(
		gd, db, MoneyLedger.new(db, player), player, auction_id, season_index(), builds
	)
	if (
		bool(r.get("ok", false))
		and bool(r.get("lot_settled", false))
		and str((r.get("settlement", {}) as Dictionary).get("winner_id", "")) == player.id
	):
		_record_milestone("auction_lot_won")
	return _finish_market_result(r)


## Leaves an attended `"open"` Auction early (`Back to map`), clearing remaining lots immediately via
## `MoneyLedger.new(db, player)` (0 seasons; AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func auction_leave(auction_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.auction_leave(
		gd, db, MoneyLedger.new(db, player), player, auction_id, season_index(), builds
	)
	if bool(r.get("ok", false)):
		for raw_st in Array(r.get("settled_lots", [])):
			if raw_st is Dictionary and str((raw_st as Dictionary).get("winner_id", "")) == player.id:
				_record_milestone("auction_lot_won")
	return _finish_market_result(r)


## Collects items from the non-decaying Place Claim Box (`"claim:<place_id>:<player_id>"`) in `0` seasons
## (allowed even when market is Embargoed/Closed; enforces `AC-TG-45` carry capacity; AC-MK-13e).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func collect_claim_box(place_id: String = "", item_ids: Array = []) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var r: Dictionary = _MarketAuctions.collect_claim_box(
		gd, db, player, place_id if place_id != "" else player.location_id, item_ids
	)
	if bool(r.get("ok", false)):
		for cid in Array(r.get("collected_ids", [])):
			if str(cid) != "":
				_codex_note_item(db.get_record("items", str(cid)))
	return _finish_market_result(r)


## NPC Traits F3: at the player's first meeting with [param npc], its attitude to the player starts at att0 (its
## opinion of the player from traits, ties and sect, plus a quarter of the player's standing with its sect). Later
## meetings change nothing here (Quests' attitude rules take over).
## Internal: a frontend never calls it (ADR-0006 decision 2).
func meet(npc: Dictionary) -> void:
	if Ties.enabled(gd):  # NPC Relationships rule 6: the met list; someone pushed off it is tested at the next S8b
		var m: Dictionary = Ties.met_after(gd, player.met_list, str(npc.id))
		player.met_list = m.list
		for x in m.dropped:
			TieTick.enqueue(db, {"kind": "notability", "pid": str(x)})
		sync_player()
	elif str(npc.get("id", "")) != "" and not player.met_list.has(str(npc.id)):
		player.met_list.append(str(npc.id))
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
		return _fail(
			(
				"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
				% str(pending_mercy.get("title", "duel"))
			),
			"event_waiting"
		)
	var bonds_before: Dictionary = _player_pinned_bond_snapshot()
	var prev_sect_id: String = player.sect_id
	var prev_sect_rank: String = player.sect_rank
	var st_before: float = (
		sect_members.standing(player.sect_id, player.id)
		if (sect_members != null and player.sect_id != "")
		else 0.0
	)
	var res: Dictionary = interactions.execute(self, person_id, verb_id, opts)
	if bool(res.get("ok", false)):
		if player.sect_id != "" and prev_sect_id != player.sect_id:
			player.ever_joined_sect = true
		if player.sect_rank == "tong_chu" and prev_sect_rank != "tong_chu":
			_record_milestone("sect_leader_or_founded")
		_check_new_pinned_bond_milestone(bonds_before)
		if is_mutating_trade and bool(res.get("accepted", false)):
			var t_act: String = str(opts.get("trade_action", ""))
			if t_act == "buy" and str(res.get("item_id", "")) != "":
				_codex_note_item(db.get_record("items", str(res.get("item_id", ""))))
			elif t_act == "barter":
				for rid in Array(res.get("received_ids", [])):
					if str(rid) != "":
						_codex_note_item(db.get_record("items", str(rid)))
		SideTree.reconcile_orphaned_item_trees(player, db)
		_check_natal_removed_if_gone()
		if sect_members != null and player.sect_id != "" and prev_sect_id == player.sect_id:
			if sect_members.standing(player.sect_id, player.id) < st_before:
				var enf_i: Array = _evaluate_sect_enforcement()
				if not enf_i.is_empty():
					res["lines"] = Array(res.get("lines", [])) + enf_i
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
		return {
			"ok": false,
			"reason": "event_waiting",
			"lines":
			[
				(
					"An event is waiting: '%s' (Mercy decision). Use 'choose_mercy' to spare or kill."
					% str(pending_mercy.get("title", "duel"))
				)
			]
		}
	var npc: Dictionary = db.get_record("people", npc_id)
	if npc.is_empty() or not npc.alive or npc.get("is_player", false):
		return {"ok": false, "lines": ["No living person %s." % npc_id]}
	if str(npc.location_id) != player.location_id:
		return {"ok": false, "lines": ["%s is not here." % npc.name]}
	if npc.get("is_beast", false):
		return {"ok": false, "lines": ["%s only growls." % npc.name]}
	if int(npc.get("last_talk_season", -1)) == season_index():
		return {"ok": false, "lines": ["You already spoke with %s this season." % npc.name]}
	meet(npc)  # before the talk is noted: a past talk counts as a meeting
	npc["last_talk_season"] = season_index()
	var ctx: Dictionary = event_context()
	var l_prov: Object = _active_l10n_provider()
	if l_prov != null:
		if l_prov.has_method(&"active_locale"):
			var act_loc: String = str(l_prov.call(&"active_locale")).strip_edges()
			if act_loc != "":
				ctx["locale"] = act_loc
		if l_prov.has_method(&"load_overlay_document"):
			var dlg_v: Variant = l_prov.call(&"load_overlay_document", "npc_dialogue_lines")
			if dlg_v is Dictionary and not (dlg_v as Dictionary).is_empty():
				ctx["raw_lines"] = dlg_v
	var r: Dictionary = narrator.talk(npc, ctx, player_line, rng)
	var cfg: Dictionary = gd.session().talk
	var change: int = clampi(int(r.attitude_change), -int(cfg.attitude_change_max), int(cfg.attitude_change_max))
	npc["attitude"] = clampi(int(npc.get("attitude", 0)) + change, int(cfg.relationship_min), int(cfg.relationship_max))
	var lines: Array = [r.reply]
	if r.rumor_id != "":
		var ent: Dictionary = db.lookup(r.rumor_id)
		lines.append(
			(
				"  (hint: %s %s — 'db show %s')"
				% [r.rumor_id, str(ent.get("name", ent.get("text", ""))).substr(0, 60), r.rumor_id]
			)
		)
	lines.append(
		(
			"  [%s | attitude %+d -> %d]%s"
			% [r.source, change, int(npc.attitude), (" " + r.error) if r.error != "" else ""]
		)
	)
	return {"ok": true, "lines": lines}


## Resolves the pending event with choice [param index] (0-based).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func choose(index: int) -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	if not has_pending_event():
		return {"ok": false, "lines": ["No event is waiting."]}
	if event_engine != null and not event_engine.is_event_dao_lu_eligible(pending_event, player):
		pending_event = {}
		pending_meta = {}
		_event_talisman_toggles = {}
		var suppressed_lines: Array = []
		if not has_pending_mercy() and not has_pending_way_glimpse() and not life_over:
			var next_after_drop: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
			if not next_after_drop.is_empty():
				suppressed_lines.append_array(_activate_engine_event(next_after_drop, {"queued": true}))
		_sync_and_rate()
		return {
			"ok": false,
			"blocked": true,
			"suppressed": true,
			"reason": "dao_lu_ineligible",
			"lines": suppressed_lines,
		}
	var check: Dictionary = resolver.can_choose(player, pending_event, index)
	if not check.ok:
		return {"ok": false, "lines": ["Cannot choose that: %s." % check.reason]}
	var event: Dictionary = pending_event
	var ev_src_pre: String = str(event.get("source", ""))
	var meta_src_pre: String = str(pending_meta.get("source", ""))
	var ev_toggles: Dictionary = _effective_event_toggles_for(index)
	var sh: StatSheet = sheet()
	var beasts_before: int = player.beasts.size()
	var player_realm_before: int = player.realm_index
	var saved_pending_meta: Dictionary = pending_meta.duplicate(true)
	var prev_sect_id: String = player.sect_id
	var prev_sect_rank: String = player.sect_rank
	var st_before: float = (
		sect_members.standing(player.sect_id, player.id)
		if (sect_members != null and player.sect_id != "")
		else 0.0
	)
	var bonds_before: Dictionary = _player_pinned_bond_snapshot()
	var combat_enemy_realm: int = -1
	var combat_sit: String = "foreseen"
	var choice_combat_info: Dictionary = EventResolver.effective_choice_situation(player, db, event, index)
	var is_combat_choice: bool = bool(choice_combat_info.get("is_combat", false))
	if is_combat_choice:
		combat_sit = str(choice_combat_info.get("situation", "foreseen")).strip_edges().to_lower()
		var enemy_id_chk: String = str(choice_combat_info.get("enemy_id", ""))
		if enemy_id_chk != "" and db.has_record("people", enemy_id_chk):
			combat_enemy_realm = int(db.get_record("people", enemy_id_chk).get("realm_index", -1))
	var fight_seq_before: int = int(resolver.get("last_fight_seq")) if (resolver != null and "last_fight_seq" in resolver) else 0
	var result: Dictionary
	var story: Dictionary
	var resolve_opts := {
		"event_talisman_toggles": ev_toggles,
		"fight_prep": _effective_fight_prep(combat_sit),
		"game_seed": str(seed_value),
		"tribulation_enabled": tribulation_enabled,
	}
	_active_choose_index = index
	if event_engine != null:
		resolve_opts["map_knowledge"] = knowledge
		resolve_opts["emit_fight_end_hook"] = (
			ev_src_pre != "template:provoke_duel" and not ev_src_pre.begins_with("interaction:")
		)
		result = event_engine.resolve_event(player, sh, rng, event, index, year, season, resolve_opts)
		_active_choose_index = -1
		if bool(result.get("blocked", false)):
			pending_event = {}
			pending_meta = {}
			_event_talisman_toggles = {}
			var blocked_lines: Array = []
			if not has_pending_mercy() and not has_pending_way_glimpse() and not life_over:
				var next_after_blk: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
				if not next_after_blk.is_empty():
					blocked_lines.append_array(_activate_engine_event(next_after_blk, {"queued": true}))
			_sync_and_rate()
			return {
				"ok": false,
				"blocked": true,
				"reason": str(result.get("reason", "dao_lu_ineligible")),
				"lines": blocked_lines,
			}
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
		result = resolver.resolve(player, sh, rng, event, index, resolve_opts)
		_active_choose_index = -1
		story = narrator.narrate(event, index, result)
		var people: Array = [player.id] + ([event.npc_id] if str(event.get("npc_id", "")) != "" else [])
		var ev_title_s: String = str(event.title)
		var ch_label_s: String = str(event.choices[index].label)
		db.log_event(
			year,
			season,
			"story",
			"%s — %s: %s" % [ev_title_s, ch_label_s, "thành công" if result.success else "thất bại"],
			people,
			[event.place_id],
			result.items,
			{
				"narration": story.text,
				"effects": result.lines,
				"source": pending_meta.get("source", ""),
				"text_key": "history.story_choice_success" if bool(result.success) else "history.story_choice_failure",
				"text_params": {
					"template_id": str(event.get("template_id", "")),
					"title": ev_title_s,
					"choice": ch_label_s,
				},
			}
		)
	if bool(result.get("co_duyen_granted", false)):
		co_duyen_used[player_realm_before] = int(co_duyen_used.get(player_realm_before, 0)) + 1
		_log("player_co_duyen", {"a": player.id, "place": player.location_id})
	if (
		combat_enemy_realm >= player_realm_before + 1
		and bool(result.get("success", false))
		and not bool(result.get("died", false))
	):
		_record_milestone("cross_realm_win")
	if player.sect_id != "" and prev_sect_id != player.sect_id:
		player.ever_joined_sect = true
	if player.sect_rank == "tong_chu" and prev_sect_rank != "tong_chu":
		_record_milestone("sect_leader_or_founded")
	_check_new_pinned_bond_milestone(bonds_before)
	for raw_cid in Array(result.get("uncovered_chronicles", [])):
		if str(raw_cid) != "" and codex != null:
			_codex_note(Codex.BOOK_HISTORY, str(raw_cid), CodexStore.LEVEL_KNOWN)
	if player.beasts.size() > beasts_before:
		_record_milestone("beasts")
		for bi in range(beasts_before, player.beasts.size()):
			var brec: Dictionary = db.get_record("people", str(player.beasts[bi]))
			_codex_note(Codex.BOOK_BEASTS, str(brec.get("cast_key", brec.get("species", ""))), CodexStore.LEVEL_KNOWN)
	for gained_iid in Array(result.get("items", [])):
		_codex_note_item(db.get_record("items", str(gained_iid)))
	var ev_src: String = str(event.get("source", ""))
	if ev_src == "interaction:mercy_choice" or str(pending_meta.get("source", "")) == "interaction:mercy_choice":
		_events.append({"kind": "mercy", "killed": index == 1})
	if ev_src == "template:loan_collection" and index == 0 and bool(result.success):
		InteractionService.mark_loans_repaid(db, player.id, str(event.npc_id))
	elif (
		ev_src.begins_with("template:tien_kiep_")
		and index == 0
		and bool(result.success)
		and str(event.get("npc_id", "")) != ""
		and Ties.enabled(gd)
	):
		TieTick.enqueue(
			db,
			{
				"kind": "soft",
				"holder": str(event.npc_id),
				"other": player.id,
				"sk": "rival" if ev_src == "template:tien_kiep_cuu_thu" else "friend",
				"delta": 25,
				"cause": {"kind": "past_life"}
			}
		)
	var lines: Array = ["> " + str(event.choices[index].label), "", story.text, ""]
	for l in result.lines:
		lines.append("  " + l)
	if story.error != "":
		lines.append("  (%s)" % story.error)
	var qid_ev: String = str(event.get("quest_id", ""))
	if qid_ev != "" and quests != null and not bool(result.died):
		var q_res: Dictionary = quests.trigger_stage_event(
			player,
			sheet(),
			rng,
			qid_ev,
			{"event_result": bool(result.success), "year": year, "season": season, "season_idx": season_index()}
		)
		if bool(q_res.get("stage_completed", false)):
			lines.append("  Quest stage advanced (%s)." % qid_ev)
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
				"title": str(event.get("title", ""))
			}
	else:
		pending_event = {}
		pending_meta = {}
	_event_talisman_toggles = {}
	var asc_merged: Dictionary = {}
	if bool(result.get("ascension_requires_tribulation", false)) and not bool(result.died):
		var asc_res: Dictionary = attempt_ascension()
		if not bool(asc_res.get("ok", false)):
			if not life_over:
				pending_event = event
				pending_meta = saved_pending_meta
			lines.append_array(Array(asc_res.get("lines", [])))
			_sync_and_rate()
			return {
				"ok": false,
				"code": str(asc_res.get("code", asc_res.get("reason", "ascension_refused"))),
				"reason": str(asc_res.get("reason", asc_res.get("code", "ascension_refused"))),
				"ascended": false,
				"status": playthrough_status,
				"ascension": asc_res,
				"lines": lines,
			}
		asc_merged = asc_res
		lines.append_array(Array(asc_res.get("lines", [])))
	var glimpse_res: Dictionary = Dictionary(result.get("dao_glimpse", {}))
	if not glimpse_res.is_empty() and not bool(result.died) and not life_over:
		pending_way_glimpse = glimpse_res.duplicate(true)
		for rev_ev in Array(result.get("events", [])):
			if rev_ev is Dictionary:
				_events.append((rev_ev as Dictionary).duplicate(true))
	if result.died and not life_over:
		var killer_id: String = str(event.get("npc_id", "")) if str(event.choices[index].check.type) == "combat" else ""
		_end_life(player.death_cause, killer_id, "duel" if killer_id != "" else "event")
		lines.append_array(death_lines())
	elif (
		not life_over
		and not has_pending_event()
		and not has_pending_mercy()
		and not has_pending_way_glimpse()
		and event_engine != null
		and meta_src_pre != "boundary_trigger"
	):
		var next_ev: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
		if not next_ev.is_empty():
			lines.append_array(_activate_engine_event(next_ev, {"queued": true}))
	var live_fight_view: Dictionary = {}
	var fight_ran_in_choose: bool = (
		resolver != null
		and resolver.has_method(&"has_last_fight_since")
		and bool(resolver.call(&"has_last_fight_since", fight_seq_before))
	)
	if fight_ran_in_choose:
		live_fight_view = GameQuery.fight_view_from_snapshot(self, Dictionary(resolver.call(&"last_fight_snapshot")))
	if fight_ran_in_choose or is_combat_choice:
		clear_fight_prep()
	SideTree.reconcile_orphaned_item_trees(player, db)
	if (
		not life_over
		and sect_members != null
		and player != null
		and player.sect_id != ""
		and prev_sect_id == player.sect_id
		and sect_members.standing(player.sect_id, player.id) < st_before
	):
		var enf_c: Array = _evaluate_sect_enforcement()
		if not enf_c.is_empty():
			lines.append_array(enf_c)
	_sync_and_rate()
	var out_choose := {
		"ok": true,
		"lines": lines,
		"status": playthrough_status,
		"dao_glimpse": pending_way_glimpse.duplicate(true),
		"talisman_used": Array(result.get("talisman_used", [])),
		"talisman_unslotted": Array(result.get("talisman_unslotted", []))
	}
	if not asc_merged.is_empty():
		for ak in [
			"ascended",
			"final_ending",
			"tribulation",
			"tribulation_enabled",
			"ritual_bypassed",
			"waves_cleared",
			"wave_count",
			"sanctuary_prep_mult",
			"sanctuary_quote",
			"ascension_heirlooms_escrowed",
		]:
			if asc_merged.has(ak):
				out_choose[ak] = asc_merged[ak]
		out_choose["ascension_result"] = asc_merged
	elif bool(result.get("ascended", false)):
		out_choose["ascended"] = true
		out_choose["final_ending"] = "ascended"
		out_choose["tribulation_enabled"] = tribulation_enabled
		out_choose["ritual_bypassed"] = not tribulation_enabled
	if bool(live_fight_view.get("ok", false)):
		out_choose["fight_view"] = live_fight_view
	return out_choose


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
		return _fail("No mercy decision is waiting.")
	var mercy_ev: Dictionary = Dictionary(pending_mercy.get("event", {})).duplicate(true)
	var mercy_cidx: int = int(pending_mercy.get("choice_index", -1))
	var target_id: String = str(pending_mercy.get("target_id", ""))
	var victim_pre: Dictionary = db.peek_record("people", target_id) if target_id != "" else {}
	var victim_sect: String = str(victim_pre.get("sect_id", ""))
	_suppress_kill_cb_enforcement = true
	var mres: Dictionary = resolver.resolve_mercy(player, target_id, kill, year, season)
	_suppress_kill_cb_enforcement = false
	pending_mercy = {}
	if event_engine != null and not has_pending_event():
		event_engine.busy = false
	var lines: Array = Array(mres.get("lines", [])).duplicate()
	if not life_over and sect_members != null and player != null and player.sect_id != "":
		var same_sect_kill: bool = (
			bool(mres.get("killed", false))
			and victim_sect != ""
			and victim_sect == player.sect_id
			and _is_sect_murder_witnessed(target_id, victim_sect)
		)
		if same_sect_kill:
			if _is_victim_initiated_duel(mercy_ev, target_id, mercy_cidx):
				sect_members.change_standing(player.sect_id, player.id, -15.0)
				var enf_sd: Array = _evaluate_sect_enforcement()
				if not enf_sd.is_empty():
					lines.append_array(enf_sd)
			else:
				var enf_m: Array = _evaluate_sect_enforcement(
					{"witnessed_sect_murder": true, "victim_id": target_id}
				)
				if not enf_m.is_empty():
					lines.append_array(enf_m)
	if not has_pending_event() and event_engine != null and not life_over:
		var next_ev: Dictionary = event_engine.drain_queue(player, sheet(), rng, year, season, _event_extras())
		if not next_ev.is_empty():
			lines.append_array(_activate_engine_event(next_ev, {"queued": true}))
	_sync_and_rate()
	return {
		"ok": bool(mres.get("ok", true)),
		"killed": bool(mres.get("killed", false)),
		"target_id": target_id,
		"lines": lines
	}


# --- Template Quests (#31) Actions (ADR-0006) ----------------------------------------


func _quest_guard(needs_time: bool, extra: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard(needs_time)
	if not g.ok:
		return g
	return _fail("Quest service is unavailable.", "quests_unavailable", extra) if quests == null else {"ok": true}


func _finish_quest_instant(res: Dictionary, ok_msg: String, fail_verb: String, quest_id: String) -> Dictionary:
	_sync_and_rate()
	res["lines"] = [
		(
			ok_msg
			if bool(res.get("ok", false))
			else "Cannot %s quest '%s': %s." % [fail_verb, quest_id, str(res.get("reason", "unknown"))]
		)
	]
	return res


## Accepts an offered or board quest [param quest_id] (Quests Rule 7, AC-QS-01, AC-QS-44).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_accept(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(false)
	if not g.ok:
		return g
	var res: Dictionary = quests.accept(
		player, quest_id, season_index(), {"year": year, "place_id": player.location_id}
	)
	var q: Dictionary = Dictionary(res.get("quest", {}))
	return _finish_quest_instant(
		res, "Accepted quest: %s [%s]." % [str(q.get("name", quest_id)), str(q.get("id", quest_id))], "accept", quest_id
	)


## Declines an open person/sect quest offer [param quest_id] (Quests Rule 7, AC-QS-45..47).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_decline(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(false)
	if not g.ok:
		return g
	return _finish_quest_instant(
		quests.decline(quest_id, season_index(), year), "Declined quest offer '%s'." % quest_id, "decline", quest_id
	)


## Abandons an active quest [param quest_id] (or drops an orphaned quest with no penalty; AC-QS-49, AC-QS-53).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_abandon(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(false)
	if not g.ok:
		return g
	var st_before: float = (
		sect_members.standing(player.sect_id, player.id)
		if (sect_members != null and player != null and player.sect_id != "")
		else 0.0
	)
	var out: Dictionary = _finish_quest_instant(
		quests.abandon(player, quest_id, year, season, {"season_idx": season_index()}),
		"Abandoned quest '%s'." % quest_id,
		"abandon",
		quest_id
	)
	if bool(out.get("ok", false)) and sect_members != null and player != null and player.sect_id != "":
		if sect_members.standing(player.sect_id, player.id) < st_before:
			var enf_q: Array = _evaluate_sect_enforcement()
			if not enf_q.is_empty():
				out["lines"] = Array(out.get("lines", [])) + enf_q
	return out


## Drops an orphaned quest [param quest_id] cleanly with no penalty (Quests Rule 10, AC-QS-53).
## Action. Returns {ok, lines, quest, reason}; a frontend calls it through run() (ADR-0006).
func quest_drop(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(false)
	if not g.ok:
		return g
	return _finish_quest_instant(
		quests.drop_orphaned(player, quest_id, year, season, {"season_idx": season_index()}),
		"Dropped orphaned quest '%s'." % quest_id,
		"drop",
		quest_id
	)


## Submits [param item_id] (or linh thạch when empty) for a [code]deliver[/code] quest stage (0 seasons; Council P0-5).
## Action. Returns {ok, lines, seasons_spent, ...}; a frontend calls it through run() (ADR-0006).
func quest_deliver(quest_id: String, item_id: String = "") -> Dictionary:
	var g: Dictionary = _quest_guard(false)
	if not g.ok:
		return g
	var res: Dictionary = quests.submit_deliver(player, quest_id, item_id, year, season, {"season_idx": season_index()})
	if not bool(res.get("ok", false)):
		res["lines"] = ["Cannot deliver for quest '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
		return res
	if item_id != "":
		var delivered_rec: Dictionary = db.peek_record("items", item_id)
		if delivered_rec.is_empty() or str(delivered_rec.get("owner_id", "")) != player.id:
			SideTree.refund_item_tree(player, item_id)
	else:
		SideTree.reconcile_orphaned_item_trees(player, db)
	_sync_and_rate()
	_bump_state_revision()
	res["seasons_spent"] = 0
	res["action_spent"] = false
	res["lines"] = ["Delivered item for quest '%s'." % quest_id]
	return res


## Spends one season on a quest's [code]mission[/code] stage with [code]mission_income = 0[/code] (AC-QS-62, AC-QS-69).
## Action. Returns {ok, lines, mission_income, ...}; a frontend calls it through run() (ADR-0006).
func quest_mission(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(true, {"mission_income": 0})
	if not g.ok:
		return g
	var res: Dictionary = quests.run_mission_stage(player, quest_id, year, season, {"season_idx": season_index()})
	if not bool(res.get("ok", false)):
		res["lines"] = ["Cannot work mission stage for '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
		return res
	var lines: Array = [
		(
			"Worked quest mission stage (%d/%d season(s), 0 mission income)."
			% [int(res.get("seasons_done", 1)), int(res.get("seasons_needed", 1))]
		)
	]
	_append_season_lines(lines, _pass_season(""))
	_sync_and_rate()
	res["mission_income"] = 0
	res["lines"] = lines
	return res


## Starts the current [code]event[/code] or [code]defeat[/code] stage of [param quest_id] (1 season).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func quest_start_stage(quest_id: String) -> Dictionary:
	var g: Dictionary = _quest_guard(true)
	if not g.ok:
		return g
	var q: Dictionary = quests.get_quest(quest_id)
	if q.is_empty() or not (str(q.get("state", "")) in ["active", "orphaned"]):
		return _fail("Quest '%s' is not active." % quest_id, "quest_not_active")
	var plan_q: Dictionary = Dictionary(q.get("plan", q))
	var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
	if stages.is_empty():
		return _fail("Quest '%s' has no stages." % quest_id, "no_stages")
	var st: Dictionary = Dictionary(stages[clampi(int(q.get("stage", 1)) - 1, 0, maxi(0, stages.size() - 1))])
	var kind: String = str(st.get("kind", ""))
	if kind == "event":
		var res: Dictionary = quests.trigger_stage_event(
			player,
			sheet(),
			rng,
			quest_id,
			{"auto_pass": false, "year": year, "season": season, "season_idx": season_index()}
		)
		if not bool(res.get("ok", false)):
			res["lines"] = ["Cannot start event stage for '%s': %s." % [quest_id, str(res.get("reason", "unknown"))]]
			return res
		var lines: Array = []
		var raw_ev: Dictionary = Dictionary(res.get("event", {}))
		if bool(res.get("pending", false)) and not raw_ev.is_empty():
			var cstat: String = str(raw_ev.get("check_stat", st.get("check_stat", "")))
			var cdiff: float = float(raw_ev.get("check_difficulty", st.get("check_difficulty", 50.0)))
			var ev_id: String = str(raw_ev.get("id", "qev_%s" % quest_id))
			var sid_ev: String = str(raw_ev.get("story_id", q.get("story_id", "")))
			var ev_obj := {
				"id": ev_id,
				"template_id": ev_id,
				"source": "quest:%s" % quest_id,
				"kind": "story",
				"quest_id": quest_id,
				"story_instance_id": sid_ev,
				"story_id": sid_ev,
				"story_name": str(q.get("name", quest_id)),
				"story_stage": "stage_%d" % int(q.get("stage", 1)),
				"chain_id": str(raw_ev.get("chain_id", q.get("chain_id", ""))),
				"title": str(raw_ev.get("title", q.get("name", "Sự kiện ủy thác"))),
				"text": str(raw_ev.get("text", st.get("description", "Bạn bắt tay xử lý bước ủy thác này."))),
				"place_id": str(raw_ev.get("place_id", st.get("place_id", player.location_id))),
				"npc_id": str(raw_ev.get("target_id", st.get("target_id", ""))),
				"choices":
				[
					{
						"label": "Thực hiện",
						"check":
						{"type": "stat", "stat": cstat, "difficulty": cdiff} if cstat != "" else {"type": "none"},
						"always": [],
						"success": {"text": "Bạn hoàn tất bước ủy thác thuận lợi.", "effects": []},
						"failure": {"text": "Mọi việc không suôn sẻ như dự tính.", "effects": []}
					},
					{
						"label": "Tạm lùi chờ thời cơ",
						"check": {"type": "none"},
						"always": [],
						"success": {"text": "Bạn tạm rút lui để chuẩn bị lại.", "effects": []},
						"failure": {"text": "", "effects": []}
					},
				],
			}
			lines.append_array(_activate_engine_event(ev_obj, {"quest_id": quest_id}))
		_append_season_lines(lines, _pass_season(""))
		_sync_and_rate()
		res["lines"] = lines
		return res
	if kind == "defeat":
		var defeat_fight_fn: Callable = Callable()
		var tid: String = str(st.get("target_id", ""))
		var player_realm_before: int = player.realm_index
		var target_realm_before: int = (
			int(db.get_record("people", tid).get("realm_index", -1))
			if (tid != "" and db.has_record("people", tid))
			else -1
		)
		if (
			bool(gd.combat().get("fight_engine", {}).get("enabled", false))
			and tid != ""
			and db.has_record("people", tid)
			and bool(db.get_record("people", tid).get("alive", true))
		):
			defeat_fight_fn = func(_q: Dictionary, stage_d: Dictionary, pl: Character) -> Variant:
				var trec: Dictionary = db.get_record("people", str(stage_d.get("target_id", tid)))
				if trec.is_empty() or not bool(trec.get("alive", true)):
					return ""
				var sit_raw: Variant = stage_d.get("situation", FightRequest.Situation.FORESEEN)
				var sit: int = (
					int(sit_raw)
					if (sit_raw is int or sit_raw is float)
					else EventResolver._parse_situation(str(sit_raw))
				)
				var quest_gtags: Array = Array(stage_d.get("ground_tags", []))
				var quest_sits: Dictionary = EventResolver.effective_situations(
					pl, db, sit, quest_gtags, str(stage_d.get("place_id", pl.location_id))
				)
				var quest_fp: Dictionary = _effective_fight_prep(EventResolver.situation_name(int(quest_sits.a)))
				var fought: Dictionary = resolver.fight_check(
					pl,
					sheet(),
					Character.from_dict(trec),
					rng,
					sit,
					quest_gtags,
					bool(stage_d.get("no_heal", false)),
					quest_fp,
					{},
					str(stage_d.get("place_id", pl.location_id))
				)
				if not bool(fought.get("ran", false)):
					return ""
				return {"A": "knockout", "B": "down", "flight": "flight"}.get(str(fought.get("code", "draw")), "draw")
		var fight_seq_before_q: int = int(resolver.get("last_fight_seq")) if (resolver != null and "last_fight_seq" in resolver) else 0
		var dres: Dictionary = quests.run_defeat_stage(
			player,
			sheet(),
			rng,
			quest_id,
			defeat_fight_fn,
			{"year": year, "season": season, "season_idx": season_index()}
		)
		if not bool(dres.get("ok", false)):
			clear_fight_prep()
			dres["lines"] = ["Cannot start defeat stage for '%s': %s." % [quest_id, str(dres.get("reason", "unknown"))]]
			return dres
		var live_quest_fv: Dictionary = {}
		if resolver != null and resolver.has_method(&"has_last_fight_since") and bool(resolver.call(&"has_last_fight_since", fight_seq_before_q)):
			live_quest_fv = GameQuery.fight_view_from_snapshot(self, Dictionary(resolver.call(&"last_fight_snapshot")))
		clear_fight_prep()
		if str(dres.get("result", "")) == "knockout" and target_realm_before >= player_realm_before + 1:
			_record_milestone("cross_realm_win")
		var lines_d: Array = ["Quest combat resolved: %s." % str(dres.get("result", "done"))]
		if bool(dres.get("action_spent", false)) and not life_over:
			_append_season_lines(lines_d, _pass_season(""))
		_sync_and_rate()
		dres["lines"] = lines_d
		if bool(live_quest_fv.get("ok", false)):
			dres["fight_view"] = live_quest_fv
		return dres
	return _fail("Current stage '%s' cannot be started via quest_start_stage." % kind, "stage_not_startable")


## Asks [param npc_id] for work through the Dialogue #30 [code]work[/code] bridge (Quests Rule 2, AC-QS-154).
## Action. Returns {ok, lines, ...}; a frontend calls it through run() (ADR-0006).
func quest_ask_work(npc_id: String) -> Dictionary:
	return interact(npc_id, "work")


# --- Death & Succession (Codex & Karmic Carryover #12) -------------------------------


func _end_life(cause: String, killer_id: String = "", cause_key: String = "") -> void:
	_Succession.end_life(self, cause, killer_id, cause_key)


## Read-only. Returns the succession choices available after death in Continue mode
## (heirs with karma costs, lineage rebirth status, free origins, epitaph, karma).
func succession_options() -> Dictionary:
	return _Succession.succession_options(self)


## Action. Continues a dead Continue-mode playthrough as eligible heir [param heir_id]
## (Rule 4-6, AC-CK-04, 05, 07, 20). [param opts]: perk_extra (int), perk / chosen_perk_id (String).
## Returns {ok, lines, karma_spent, karma_left, offered_perks}; a frontend calls it through run() (ADR-0006).
func succeed_heir(heir_id: String, opts: Dictionary = {}) -> Dictionary:
	return _Succession.succeed_heir(self, heir_id, opts)


## Action. Advances the same world by 64 seasons (16 years) and enters as a newly born age-16 cultivator
## (Rules 4-6, AC-CK-06, 07, 11, 22). [param opts]: name, gender, origin, mode ("roll"|"custom"),
## birth_mode, lineage_kind (""|"sect"|"clan"), perk_extra (int), perk (String), thien_phu, purities, variants, start,
## optional on_mid_gap (Callable for tests).
## Returns {ok, lines, seasons_passed, news, lineage_refunded, refund_amount, karma_left, offered_perks}.
func succeed_rebirth(opts: Dictionary = {}) -> Dictionary:
	return _Succession.succeed_rebirth(self, opts)


## Action. Ends a Continue-mode playthrough from the succession screen (Rule 3).
## Returns {ok, lines, status}; a frontend calls it through run() (ADR-0006).
func end_playthrough() -> Dictionary:
	return _Succession.end_playthrough(self)


func _settle_continue_heir_estate(dead_id: String, heir_id: String) -> void:
	_Succession.settle_continue_heir_estate(self, dead_id, heir_id)


func _advance_world_only(seasons_n: int, on_mid_gap: Callable = Callable()) -> Array:
	return _Succession.advance_world_only(self, seasons_n, on_mid_gap)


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
	return func() -> Dictionary: return Advisor.event_choice_preview(self, ev_copy, index, ov_copy)


## Returns a read-only [Callable] for [BackgroundCall.start] that precomputes all combat choice previews on
## [member pending_event] with optional [param preset_override] off the main thread (ADR-0006, Q4a, AC-GL-30f).
## Read-only. Never changes the world (ADR-0006 decision 1).
func precompute_pending_event_previews_job(preset_override: Dictionary = {}) -> Callable:
	var ov_copy: Dictionary = preset_override.duplicate(true)
	return func() -> Dictionary: return precompute_pending_event_previews(ov_copy)


## Job. Runs [param action] (a bound action method of this session, e.g. [code]session.cultivate.bind(1)[/code]) and
## returns its result with [code]events[/code]: what happened during it that a frontend reacts to
## ([code]{kind: "breakthrough", realm_index}[/code], [code]{kind: "life_ended", summary}[/code]). A shipped frontend
## calls actions through this, off the main thread, one at a time (ADR-0006 decisions 6 and 7).
func run(action: Callable) -> Dictionary:
	_events = []
	var r: Variant = action.call()
	var out: Dictionary = r if r is Dictionary else {"ok": false, "lines": ["The action gave no result."]}
	var earned: Array = []
	var earned_ids: Dictionary = {}
	if out.has("newly_earned_achievements") and out["newly_earned_achievements"] is Array:
		for raw_a in out["newly_earned_achievements"] as Array:
			if raw_a is Dictionary:
				var aid: String = str((raw_a as Dictionary).get("id", ""))
				if aid != "" and not earned_ids.has(aid):
					earned_ids[aid] = true
					earned.append(raw_a)
	for raw_ev in _events:
		if raw_ev is Dictionary and str((raw_ev as Dictionary).get("kind", "")) == "achievement":
			var ach: Variant = (raw_ev as Dictionary).get("achievement", null)
			if ach is Dictionary:
				var aid: String = str((ach as Dictionary).get("id", ""))
				if aid != "" and not earned_ids.has(aid):
					earned_ids[aid] = true
					earned.append((ach as Dictionary).duplicate(true))
	var extra: Array = _check_achievements()
	for raw_ex in extra:
		if raw_ex is Dictionary:
			var aid: String = str((raw_ex as Dictionary).get("id", ""))
			if aid != "" and not earned_ids.has(aid):
				earned_ids[aid] = true
				earned.append(raw_ex)
	out["newly_earned_achievements"] = earned
	out["events"] = _events.duplicate(true)
	_events = []
	if (
		(bool(out.get("ok", false)) and not bool(out.get("noop", false)))
		or not Array(out["events"]).is_empty()
		or not earned.is_empty()
	):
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
	if player != null and str(player.death_cause) == "ascended":
		return [
			"",
			"======== %s ========" % "PHI THĂNG THƯỢNG GIỚI",
			epitaph_text,
			"",
			"You have ascended to the Upper Realm. 'chronicle' shows your legend; 'new' begins another life."
		]
	return [
		"",
		"======== %s ========" % "ĐẠO TIÊU THÂN VẪN",
		epitaph_text,
		"",
		"Your life is over. 'chronicle' shows your story; 'new' begins another life."
	]


# --- Sects: the member's side ----------------------------------------------------


## The player's sect, rank, standing and contribution, the next promotion's needs, and any other sect's standing
## with the player (Sects rules 19-22). Returns {ok, lines}.
## Read-only. Never changes the world (ADR-0006 decision 1).
func sect_status() -> Dictionary:
	var g: Dictionary = _guard(false)
	if not g.ok:
		return g
	var lines: Array = []
	if player.sect_id == "":
		lines.append("You are a loose cultivator (tán tu).")
		var here: Dictionary = db.get_record(
			"sects", str(db.get_record("places", player.location_id).get("sect_id", ""))
		)
		if not here.is_empty():
			var cj: Dictionary = sect_members.can_join(player, here)
			lines.append(
				(
					"  %s [%s] has its seat here: %s"
					% [
						here.name,
						here.id,
						"you may join ('join')" if cj.ok else "cannot join: " + "; ".join(cj.reasons)
					]
				)
			)
	else:
		var s: Dictionary = db.get_record("sects", player.sect_id)
		lines.append(
			(
				"%s [%s], %s. Standing %.0f, contribution %d."
				% [
					s.get("name", player.sect_id),
					player.sect_id,
					sect_members.rank_name(player.sect_rank),
					sect_members.standing(player.sect_id, player.id),
					sect_members.contribution(player.sect_id, player.id)
				]
			)
		)
		var need: Dictionary = sect_members.promotion_needs(player)
		if (need.missing as Array).is_empty():
			lines.append(
				(
					"  You may be promoted to %s ('promote'): %d contribution."
					% [sect_members.rank_name(str(need.rank)), int(need.gate.contribution)]
				)
			)
		else:
			lines.append(
				(
					"  Next rank %s: %s."
					% [sect_members.rank_name(str(need.rank)) if need.rank != "" else "-", "; ".join(need.missing)]
				)
			)
	for rec in db.all(SectMembers.TABLE):
		if str(rec.person) == player.id and str(rec.sect) != player.sect_id and float(rec.standing) != 0.0:
			lines.append(
				(
					"  %s: standing %.0f%s"
					% [
						db.get_record("sects", str(rec.sect)).get("name", rec.sect),
						float(rec.standing),
						" (hostile)" if sect_members.hostile(str(rec.sect), player.id) else ""
					]
				)
			)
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
	var r: Dictionary = sect_members.leave(player, desert, season_index())
	if r.ok:
		_sync_and_rate()
		var ev_l: Array = _raise_event_hook("on_leave_sect", {"sect_id": old_sect, "desert": desert})
		if not ev_l.is_empty():
			r["lines"] = Array(r.get("lines", [])) + ev_l
	return r


## Read-only. True when the player belongs to a sect that is currently engaged in an active war (FP-72a).
func is_player_sect_at_war() -> bool:
	if db == null or player == null or player.sect_id == "":
		return false
	return SectPolitics.is_sect_at_war(db, player.sect_id)


## Read-only. Returns the war-front quest templates (`requires_sect_war == true`) when the player's
## sect is actively at war, or an empty Array during peacetime (FP-72a).
func eligible_war_quest_templates() -> Array:
	if gd == null or not is_player_sect_at_war():
		return []
	var doc: Dictionary = gd.file("quest_templates")
	var out: Array = []
	for raw_t in Array(doc.get("templates", [])):
		if raw_t is Dictionary and bool((raw_t as Dictionary).get("requires_sect_war", false)):
			out.append(raw_t)
	return out


## Offers a sect war-front mission (`qt_p3_war_*`) when the player's sect is actively at war (FP-72a).
## Returns `{ok, quest, reason, ...}` without perturbing normal peacetime quest generation.
func offer_sect_war_quest(opts: Dictionary = {}) -> Dictionary:
	if db == null or gd == null or player == null or quests == null:
		return {"ok": false, "reason": "missing_context", "quest": {}}
	if player.sect_id == "" or not is_player_sect_at_war():
		return {"ok": false, "reason": "sect_not_at_war", "quest": {}}
	if sect_members != null and sect_members.hostile(player.sect_id, player.id):
		return {"ok": false, "reason": "sect_hostile", "quest": {}}
	var war_tpls: Array = eligible_war_quest_templates()
	if war_tpls.is_empty():
		return {"ok": false, "reason": "no_war_templates", "quest": {}}
	var wars: Array = SectPolitics.active_wars_for(db, player.sect_id)
	if wars.is_empty():
		return {"ok": false, "reason": "sect_not_at_war", "quest": {}}
	var srec: Dictionary = db.peek_record("sects", player.sect_id)
	var place_id: String = str(opts.get("place_id", ""))
	if place_id == "" or not db.has_record("places", place_id):
		place_id = str(srec.get("hq_place_id", ""))
	if place_id == "" or not db.has_record("places", place_id):
		place_id = str(player.location_id)
	if place_id == "" or not db.has_record("places", place_id):
		return {"ok": false, "reason": "unknown_place", "quest": {}}
	var w0: Dictionary = wars[0] as Dictionary
	var opp_id: String = str(w0.get("opponent_id", ""))
	var s_idx: int = season_index()
	var war_key: String = str(w0.get("war_id", ""))
	if war_key == "":
		war_key = "%s_%s" % [player.sect_id, opp_id]
	var war_prefix: String = "war_front_%s" % war_key
	var has_custom_fact: bool = (
		opts.get("source_fact") is Dictionary and not (opts["source_fact"] as Dictionary).is_empty()
	)
	if not has_custom_fact:
		const _WAR_QUEST_REOFFER_COOLDOWN := 2
		for raw_q in quests.all_quests(player.id):
			if not (raw_q is Dictionary):
				continue
			var qd: Dictionary = raw_q as Dictionary
			var sfid: String = str(qd.get("source_fact_id", ""))
			if sfid != war_prefix and not sfid.begins_with(war_prefix + "_s"):
				continue
			var qst: String = str(qd.get("state", ""))
			if qst in ["active", "offered", "orphaned"]:
				return {"ok": false, "reason": "war_quest_already_active", "quest": {}}
			if qst != "withdrawn":
				var last_s: int = maxi(int(qd.get("ended_season", -999999)), int(qd.get("offered_season", -999999)))
				if s_idx - last_s < _WAR_QUEST_REOFFER_COOLDOWN:
					return {"ok": false, "reason": "war_quest_cooldown", "quest": {}}
	var war_fact: Dictionary = (
		Dictionary(opts.get("source_fact", {}))
		if has_custom_fact
		else {
			"id": "%s_s%d" % [war_prefix, s_idx],
			"type": "sect_war",
			"year": year,
			"season": season,
			"people": [],
			"sects": [player.sect_id, opp_id] if opp_id != "" else [player.sect_id],
			"places": [place_id],
			"data": {
				"sect_id": player.sect_id,
				"adversary_id": opp_id,
				"war_id": str(w0.get("war_id", "")),
			},
		}
	)
	var gen_opts: Dictionary = opts.duplicate(true)
	gen_opts["templates"] = war_tpls
	gen_opts["source_fact"] = war_fact
	if not gen_opts.has("ignore_season_offer_limit"):
		gen_opts["ignore_season_offer_limit"] = true
	return quests.offer_from_sect(player, sheet(), player.sect_id, place_id, seed_value, s_idx, gen_opts)


func _maybe_offer_sect_war_quest() -> void:
	if not is_player_sect_at_war() or quests == null or player == null:
		return
	for raw_q in quests.active_quests(player.id) + quests.offered_quests(player.id):
		if raw_q is Dictionary and str((raw_q as Dictionary).get("template_id", "")).begins_with("qt_p3_war_"):
			return
	offer_sect_war_quest()


## Executes a player-initiated Elder/Master or war-front sect diplomacy action (`propose_truce`,
## `rally_war_banner`, or `send_pact_envoy`; FP-72b), with optional inline Sovereign Treasury Co-Pay
## (`use_treasury_copay: bool`, conserved 50/50 split via MoneyLedger; Swarm P0-2 / Codex NEW-P1-02).
## [param params] carries `{action, target_sect_id, use_treasury_copay?}`.
## Action. Returns `{ok, lines, ...}`; a frontend calls it through run() (ADR-0006).
func sect_diplomacy_action(params: Dictionary) -> Dictionary:
	var g: Dictionary = _guard(true)
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	var kind: String = str(params.get("action", params.get("kind", ""))).strip_edges()
	var target_sid: String = str(params.get("target_sect_id", params.get("target_id", ""))).strip_edges()
	var use_copay: bool = bool(params.get("use_treasury_copay", false))
	var res: Dictionary
	match kind:
		SectPolitics.DIPLOMACY_ACTION_TRUCE:
			res = SectPolitics.propose_truce(gd, db, sect_members, player, target_sid, year, season, use_copay)
		SectPolitics.DIPLOMACY_ACTION_RALLY:
			res = SectPolitics.rally_war_banner(gd, db, sect_members, player, target_sid, year, season, use_copay)
		SectPolitics.DIPLOMACY_ACTION_ENVOY:
			res = SectPolitics.send_pact_envoy(gd, db, sect_members, player, target_sid, year, season, use_copay)
		_:
			return _fail("Unknown sect diplomacy action '%s'." % kind, "unknown_diplomacy_action")
	res = _decorate_diplomacy_copay_result(kind, res)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_events.append(
			{
				"kind": "sect_diplomacy",
				"action": kind,
				"target_sect_id": str(res.get("target_sect_id", target_sid)),
				"treasury_copay_used": bool(res.get("treasury_copay_used", false)),
			}
		)
	return res


## Decorates a completed `SectPolitics` diplomacy or strategic-lever result with normalized
## Sovereign Treasury Co-Pay metadata and event emission after `SectPolitics` executes the
## unified 50/50 MoneyLedger split payment (`F-P1-2`, `Codex NEW-P1-02`).
func _decorate_diplomacy_copay_result(action_key: String, res: Dictionary) -> Dictionary:
	if not bool(res.get("ok", false)):
		return res
	var copay_used: bool = bool(res.get("copay_used", false))
	var copay_lt: int = int(res.get("copay_lt", 0))
	var stone_cost: int = maxi(0, int(res.get("stone_cost", 0)))
	var player_lt: int = int(res.get("player_stone_paid", maxi(0, stone_cost - copay_lt)))
	res["treasury_copay_used"] = copay_used
	res["copay_lt"] = copay_lt
	res["player_lt"] = player_lt
	if copay_used and copay_lt > 0:
		var sid: String = player.sect_id if player != null else ""
		var srec: Dictionary = db.peek_record("sects", sid) if (db != null and sid != "") else {}
		if not srec.is_empty():
			res["treasury_after"] = float(srec.get("treasury", 0.0))
			res["next_eligible_season"] = int(srec.get("sovereign_copay_next_season", 0))
		var lines_out: Array = Array(res.get("lines", [])).duplicate()
		lines_out.append(
			"Sect Treasury co-pay covered %d Spirit Stones (%d personal)." % [copay_lt, player_lt]
		)
		res["lines"] = lines_out
		_events.append(
			{
				"kind": "sovereign_treasury_copay",
				"sect_id": sid,
				"action_kind": action_key,
				"copay_lt": copay_lt,
				"player_lt": player_lt,
			}
		)
	return res


## Sovereign Sect Head (`tong_chu`) lever: pins a Top-5 Wonder ([param wonder_id]) or SectWorks focus
## ([param work_key]), or clears the pinned priority when both are empty (`SectPolitics.pin_sovereign_priority`).
## Action. Returns {ok, sect_id, pin_kind, pinned_wonder_id, pinned_work_key, lines};
## a frontend calls it through run() (ADR-0006).
func pin_sovereign_priority(wonder_id: String = "", work_key: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var wid: String = wonder_id.strip_edges()
	var wkey: String = work_key.strip_edges()
	var pin_kind: String = "clear"
	var target_id: String = ""
	if wid != "":
		pin_kind = "wonder"
		target_id = wid
	elif wkey != "":
		pin_kind = "work"
		target_id = wkey
	var res: Dictionary = SectPolitics.pin_sovereign_priority(gd, db, player, pin_kind, target_id, year, season)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_events.append(
			{
				"kind": "sovereign_priority_pinned",
				"sect_id": str(res.get("sect_id", player.sect_id)),
				"pin_kind": pin_kind,
				"pinned_wonder_id": str(res.get("pinned_wonder_id", "")),
				"pinned_work_key": str(res.get("pinned_work_key", "")),
			}
		)
	return res


## Deprecated standalone Treasury Co-Pay endpoint (`Swarm P0-2`, `Codex NEW-P1-02`).
## Refuses standalone sample market-pool payments; enable `use_treasury_copay: true` directly on
## validated sect diplomacy (`propose_truce`, `rally_war_banner`, `send_pact_envoy`) or lever actions instead.
## Action. Returns {ok: false, reason, text_key, params, lines}; a frontend calls it through run() (ADR-0006).
func use_sovereign_treasury_copay(action_kind: String, amount_lt: int, dest_account: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var _ignored := [action_kind, amount_lt, dest_account]
	return _fail(
		"Treasury co-pay cannot be invoked standalone; enable it directly on a sect diplomacy or lever action.",
		"deprecated_standalone_copay",
		{"text_key": "ui.sect.err_standalone_copay_deprecated", "params": {}}
	)


## Relocates and links a living Dao Companion (`dao_lu`) [param npc_id] (or current `dao_lu` when empty)
## to co-reside at the player's abode via `Ties.co_reside_dao_lu()` / `CaveAbode.sync_co_residing_dao_lu()`.
## Action. Returns {ok, spouse_id, home_id, co_located, daolu_cult_pct, lines}; a frontend calls it through run() (ADR-0006).
func co_reside_dao_lu(npc_id: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var abode_id: String = player.home_id if player.home_id != "" else player.location_id
	var nid: String = npc_id.strip_edges()
	var res: Dictionary = (
		Ties.co_reside_dao_lu(gd, db, player, nid, abode_id)
		if nid != ""
		else CaveAbode.sync_co_residing_dao_lu(gd, db, player, abode_id)
	)
	if bool(res.get("ok", false)):
		if nid != "" and abode_id != "":
			CaveAbode.sync_co_residing_dao_lu(gd, db, player, abode_id)
		_sync_and_rate()
		_events.append(
			{
				"kind": "co_reside_dao_lu",
				"spouse_id": str(res.get("spouse_id", nid)),
				"home_id": str(res.get("home_id", abode_id)),
			}
		)
	return res


## Dispatches a living disciple (`su_do`) [param npc_id] on a regional errand of [param kind] via
## [method InteractionService.dispatch_disciple_errand] (conserved MoneyLedger stipend transfer).
## Action. Returns {ok, disciple_id, errand_kind, cost, budget, reward_item_id, reward_item_name, lines};
## a frontend calls it through run() (ADR-0006).
func dispatch_disciple_errand(npc_id: String, kind: String = "") -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if interactions == null:
		return _fail("Interaction service is unavailable.", "interaction_unavailable")
	var res: Dictionary = interactions.dispatch_disciple_errand(player, npc_id, rng, season_index())
	if bool(res.get("ok", false)):
		res["errand_kind"] = kind.strip_edges()
		var rid: String = str(res.get("reward_item_id", ""))
		if rid != "":
			_codex_note_item(db.get_record("items", rid))
		_sync_and_rate()
		_events.append(
			{
				"kind": "disciple_errand",
				"disciple_id": npc_id,
				"errand_kind": str(res.get("errand_kind", "")),
				"cost": int(res.get("cost", 0)),
				"reward_item_id": rid,
			}
		)
	return res


## Calls a living sworn sibling (`ket_nghia`) [param npc_id] for emergency aid via
## [method InteractionService.call_sworn_sibling_help] (strictly MoneyLedger-conserved).
## Action. Returns {ok, answered, p_help, favour_set, aid_lt, lines}; a frontend calls it through run() (ADR-0006).
func call_sworn_sibling_help(npc_id: String, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if interactions == null:
		return _fail("Interaction service is unavailable.", "interaction_unavailable")
	var res: Dictionary = interactions.call_sworn_sibling_help(player, npc_id, rng, season_index(), opts)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_events.append(
			{
				"kind": "sworn_sibling_help",
				"sibling_id": npc_id,
				"answered": bool(res.get("answered", false)),
				"aid_lt": int(res.get("aid_lt", 0)),
			}
		)
	return res


func _is_at_player_sect(sect: Dictionary) -> bool:
	if player == null or sect.is_empty() or player.location_id == "":
		return false
	var hq_id: String = str(sect.get("hq_place_id", ""))
	if hq_id != "" and player.location_id == hq_id:
		return true
	var pl: Dictionary = db.peek_record("places", player.location_id)
	var sid: String = str(sect.get("id", ""))
	if sid != "" and not pl.is_empty():
		if str(pl.get("sect_id", "")) == sid or str(pl.get("holder", "")) == sid:
			var pkind: String = str(pl.get("kind", ""))
			if pkind in ["great_seat", "minor_seat", "sect_hall"]:
				return true
	return false


## Acquires and learns an eligible Công Pháp manual from the player's Sect Scripture Pavilion (`Tàng Kinh Các`;
## 0 seasons, Look-only locked; Council P0-9, Opus P1-05, WB-P2-09).
## Action. Returns {ok, tech_id, name, contribution_spent, manual, lines}; a frontend calls it through run() (ADR-0006).
func learn_sect_cong_phap(manual_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	if player.sect_id == "":
		return _fail("You do not belong to a sect.", "not_in_sect")
	var clean_id: String = manual_id.strip_edges()
	if clean_id == "":
		return _fail("No Scripture Pavilion manual specified.", "invalid_manual")
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	if sect.is_empty():
		return _fail("Your sect record is unavailable.", "sect_missing")
	if not _is_at_player_sect(sect):
		return _fail(
			"You must be at %s's headquarters or sect hall to study in the Scripture Pavilion." % str(sect.get("name", player.sect_id)),
			"not_at_sect"
		)
	var catalog: Array = SectMembers.pavilion_manuals_for(player, sect, gd, db)
	var chosen: Dictionary = {}
	for raw_e in catalog:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		if str(ed.get("tech_id", "")) == clean_id:
			chosen = ed
			break
	if chosen.is_empty():
		for raw_e in catalog:
			if raw_e is Dictionary and str((raw_e as Dictionary).get("name", "")).to_lower() == clean_id.to_lower():
				chosen = raw_e as Dictionary
				break
	if chosen.is_empty():
		return _fail("Manual '%s' is not in your sect's Scripture Pavilion." % clean_id, "manual_not_found")
	if not bool(chosen.get("can_acquire", false)):
		var rlist: Array = Array(chosen.get("reasons", []))
		return _fail(
			"Cannot learn %s: %s." % [str(chosen.get("name", clean_id)), "; ".join(rlist)],
			"ineligible",
			{"reasons": rlist, "tech_id": str(chosen.get("tech_id", ""))}
		)
	var cost_cp: int = maxi(0, int(chosen.get("contribution_cost", 0)))
	var mrec: Dictionary = sect_members.record(player.sect_id, player.id)
	var have_cp: int = int(mrec.get("contribution", 0))
	if have_cp < cost_cp:
		return _fail("Need %d contribution (have %d)." % [cost_cp, have_cp], "insufficient_contribution")
	var manual_dict: Dictionary = Dictionary(chosen.get("manual", {})).duplicate(true)
	if not CongPhap.learn(player, manual_dict):
		return _fail(
			"You already know %s or could not study it." % str(chosen.get("name", clean_id)),
			"already_known"
		)
	mrec["contribution"] = maxi(0, have_cp - cost_cp)
	db.put(SectMembers.TABLE, mrec)
	var tech_id: String = str(chosen.get("tech_id", ""))
	var mname: String = str(chosen.get("name", tech_id))
	_sync_and_rate()
	_bump_state_revision()
	_events.append(
		{
			"kind": "sect_pavilion_learned",
			"sect_id": player.sect_id,
			"tech_id": tech_id,
			"contribution_spent": cost_cp,
		}
	)
	return {
		"ok": true,
		"tech_id": tech_id,
		"name": mname,
		"contribution_spent": cost_cp,
		"contribution_left": int(mrec["contribution"]),
		"manual": manual_dict,
		"lines": ["Studied %s from the Scripture Pavilion (-%d contribution)." % [mname, cost_cp]],
	}


## Purchases a rotating seasonal slot [param slot_idx] from the player's Sect Treasury using Contribution
## plus conserved [MoneyLedger] Spirit Stone payment into the sect treasury (0 seasons; Council P0-9, Opus P1-05).
## Action. Returns {ok, slot_idx, slot_id, item_id, name, contribution_spent, stone_spent, item, lines};
## a frontend calls it through run() (ADR-0006).
func buy_sect_treasury_item(slot_idx: int) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	if player.sect_id == "":
		return _fail("You do not belong to a sect.", "not_in_sect")
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	if sect.is_empty():
		return _fail("Your sect record is unavailable.", "sect_missing")
	if not _is_at_player_sect(sect):
		return _fail(
			"You must be at %s's headquarters or sect hall to access the Sect Treasury." % str(sect.get("name", player.sect_id)),
			"not_at_sect"
		)
	var s_idx: int = season_index()
	var stock: Array = SectEconomy.treasury_stock_for(sect, s_idx, gd, db)
	if slot_idx < 0 or slot_idx >= stock.size():
		return _fail("Invalid Sect Treasury slot %d (available: %d)." % [slot_idx, stock.size()], "invalid_slot")
	var slot: Dictionary = stock[slot_idx] as Dictionary
	var slot_id: String = str(slot.get("slot_id", "%s:%d:%d" % [player.sect_id, s_idx, slot_idx]))
	var mrec: Dictionary = sect_members.record(player.sect_id, player.id)
	var hostile_thr: float = float(sect_members.config().get("hostile_threshold", -30.0))
	if bool(mrec.get("expelled_from_sect", false)) or float(mrec.get("standing", 0.0)) <= hostile_thr:
		return _fail("Your sect bars hostile or expelled members from the Treasury.", "hostile_or_expelled")
	var min_rank: String = str(slot.get("min_rank", "ngoai_mon"))
	var canon_rank: String = SectMembers.canonical_ladder_rank(player.sect_rank)
	if not Diagrams.rank_reaches(canon_rank, min_rank):
		return _fail(
			"This Treasury item requires %s rank." % SectMembers.rank_title(gd, min_rank, str(sect.get("name", ""))),
			"rank_too_low"
		)
	var bought_slots: Array = (
		Array(mrec.get("treasury_bought_slots", [])).duplicate()
		if int(mrec.get("treasury_bought_season", -1)) == s_idx
		else []
	)
	if bought_slots.has(slot_id):
		return _fail("You already claimed that seasonal Treasury stock slot.", "already_purchased")
	var contrib_cost: int = maxi(0, int(slot.get("contribution_cost", 0)))
	var stone_cost: int = maxi(0, int(slot.get("stone_cost", 0)))
	var have_cp: int = int(mrec.get("contribution", 0))
	if have_cp < contrib_cost:
		return _fail("Need %d contribution (have %d)." % [contrib_cost, have_cp], "insufficient_contribution")
	if player.linh_thach < stone_cost:
		return _fail("Need %d Spirit Stones (have %d)." % [stone_cost, player.linh_thach], "insufficient_stones")
	var item_rec: Dictionary = Dictionary(slot.get("item", {})).duplicate(true)
	var item_wt: int = Market.item_weight(gd, item_rec)
	var cur_wt: int = Market.cargo_weight(gd, db, player.id)
	var cap_wt: int = Market.cargo_capacity(gd, db, player.id)
	if item_wt > 0 and cur_wt + item_wt > cap_wt:
		return _fail(
			"Not enough cargo capacity (%d/%d; item weighs %d)." % [cur_wt, cap_wt, item_wt],
			"over_cargo_capacity",
			{"cargo_weight": cur_wt, "cargo_capacity": cap_wt, "item_weight": item_wt}
		)
	var paid_lt: int = 0
	if stone_cost > 0:
		paid_lt = MoneyLedger.player_pay(db, player, "sect:%s" % player.sect_id, float(stone_cost), "sect_treasury")
		if paid_lt < stone_cost:
			return _fail("Spirit Stone payment to sect treasury failed.", "payment_failed")
	mrec["contribution"] = maxi(0, have_cp - contrib_cost)
	bought_slots.append(slot_id)
	mrec["treasury_bought_season"] = s_idx
	mrec["treasury_bought_slots"] = bought_slots
	db.put(SectMembers.TABLE, mrec)
	item_rec["owner_id"] = player.id
	var new_item_id: String = market.add_or_merge(player, item_rec) if market != null else db.add("items", item_rec)
	var delivered_rec: Dictionary = db.peek_record("items", new_item_id)
	if not delivered_rec.is_empty():
		item_rec = delivered_rec.duplicate(true)
	else:
		item_rec["id"] = new_item_id
	_codex_note_item(item_rec)
	_sync_and_rate()
	_bump_state_revision()
	_events.append(
		{
			"kind": "sect_treasury_purchase",
			"sect_id": player.sect_id,
			"slot_idx": slot_idx,
			"slot_id": slot_id,
			"item_id": new_item_id,
			"contribution_spent": contrib_cost,
			"stone_spent": paid_lt,
		}
	)
	var iname: String = str(slot.get("name", item_rec.get("name", new_item_id)))
	return {
		"ok": true,
		"slot_idx": slot_idx,
		"slot_id": slot_id,
		"item_id": new_item_id,
		"name": iname,
		"contribution_spent": contrib_cost,
		"stone_spent": paid_lt,
		"contribution_left": int(mrec["contribution"]),
		"item": item_rec,
		"lines": ["Claimed %s from the Sect Treasury (-%d contribution, -%d linh thạch)." % [iname, contrib_cost, paid_lt]],
	}


## Claims a genuinely vacant/uncontested Rule 28 Sect Head seat (`leader_id == ""` and no living `contender_id`;
## WB-P1-12). When a living caretaker/incumbent or contender holds the seat, refuses and directs to
## [method challenge_for_sect_head].
## Action. Returns {ok, new_rank, title, contribution_spent, lines, ...}; a frontend calls it through run() (ADR-0006).
func claim_sect_head_succession() -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	if player.sect_id == "":
		return _fail("You do not belong to a sect.", "not_in_sect")
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	if sect.is_empty():
		return _fail("Your sect record is unavailable.", "sect_missing")
	var lid: String = str(sect.get("leader_id", "")).strip_edges()
	var living_leader_id: String = ""
	if lid != "" and lid != player.id:
		var lrec: Dictionary = db.peek_record("people", lid)
		if not lrec.is_empty() and bool(lrec.get("alive", false)):
			living_leader_id = lid
	var pend: Dictionary = Dictionary(sect.get("pending_head_succession", {}))
	var cid: String = str(pend.get("contender_id", "")).strip_edges()
	var living_contender_id: String = ""
	if cid != "" and cid != player.id:
		var crec: Dictionary = db.peek_record("people", cid)
		if not crec.is_empty() and bool(crec.get("alive", false)):
			living_contender_id = cid
	if living_leader_id != "" or living_contender_id != "":
		var opp_id: String = living_contender_id if living_contender_id != "" else living_leader_id
		return _fail(
			"The Sect Head seat is contested by a living contender; use challenge_for_sect_head() to prove yourself in a trial duel.",
			"contested_seat",
			{"code": "contested_seat", "contender_id": opp_id, "use_action": "challenge_for_sect_head"}
		)
	var opts := {"year": year, "season": season, "season_idx": season_index(), "method": "head_succession"}
	var res: Dictionary = SectMembers.promote_to_head(player, sect, db, gd, opts)
	if bool(res.get("ok", false)):
		_record_milestone("sect_leader_or_founded")
		_sync_and_rate()
		_bump_state_revision()
		var ev_l: Array = _raise_event_hook("on_rank_change", {"sect_id": player.sect_id, "rank": player.sect_rank})
		if not ev_l.is_empty():
			res["lines"] = Array(res.get("lines", [])) + ev_l
	return res


## Challenges the top NPC contender (or living incumbent) in a real nonlethal FightCore duel for Sect Headship
## and settles via [method SectMembers.resolve_head_trial] (Council P0-8, Opus P1-05).
## Action. Returns {ok, won, promoted, contender_id, fight_summary, lines, ...}; a frontend calls it through run() (ADR-0006).
func challenge_for_sect_head() -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	if player.sect_id == "":
		return _fail("You do not belong to a sect.", "not_in_sect")
	var sect: Dictionary = db.get_record("sects", player.sect_id)
	if sect.is_empty():
		return _fail("Your sect record is unavailable.", "sect_missing")
	var s_idx: int = season_index()
	var trial_opts := {
		"allow_challenge_incumbent": true,
		"year": year,
		"season": season,
		"season_idx": s_idx,
		"method": "head_trial",
	}
	var chk: Dictionary = SectMembers.can_challenge_for_head(player, sect, gd, db, s_idx, trial_opts)
	if not bool(chk.get("ok", false)):
		var rlist: Array = Array(chk.get("reasons", []))
		return _fail(
			"Cannot challenge for Sect Head: %s." % "; ".join(rlist),
			"ineligible",
			{"reasons": rlist}
		)
	var opp_id: String = str(chk.get("contender_id", ""))
	if opp_id == "":
		var lid: String = str(sect.get("leader_id", ""))
		if lid != "" and lid != player.id:
			var lrec: Dictionary = db.peek_record("people", lid)
			if not lrec.is_empty() and bool(lrec.get("alive", false)):
				opp_id = lid
	var won: bool = true
	var fight_summary: Dictionary = {}
	var duel_fight_view: Dictionary = {}
	if opp_id != "":
		var opp_rec: Dictionary = db.get_record("people", opp_id)
		if not opp_rec.is_empty() and bool(opp_rec.get("alive", false)):
			var fight_seed: int = RngUtils.stable_hash(
				"sect_head_trial:%d:%d:%s:%s:%s" % [seed_value, s_idx, player.sect_id, player.id, opp_id]
			)
			var duel: Dictionary = _run_nonlethal_fight_core_duel(opp_rec, fight_seed)
			if not bool(duel.get("ok", false)):
				return _fail(str(duel.get("reason", "head_trial_duel_failed")), "duel_failed")
			won = bool(duel.get("player_won", false))
			fight_summary = Dictionary(duel.get("summary", {}))
			duel_fight_view = Dictionary(duel.get("fight_view", {}))
	var res: Dictionary = SectMembers.resolve_head_trial(player, sect, db, gd, won, trial_opts)
	res["contender_id"] = opp_id
	res["fight_summary"] = fight_summary
	if not duel_fight_view.is_empty():
		res["fight_view"] = duel_fight_view
	if bool(res.get("promoted", false)):
		_record_milestone("sect_leader_or_founded")
		var ev_l: Array = _raise_event_hook("on_rank_change", {"sect_id": player.sect_id, "rank": player.sect_rank})
		if not ev_l.is_empty():
			res["lines"] = Array(res.get("lines", [])) + ev_l
	else:
		var enf_l: Array = _evaluate_sect_enforcement()
		if not enf_l.is_empty():
			res["lines"] = Array(res.get("lines", [])) + enf_l
	_sync_and_rate()
	_bump_state_revision()
	return res


## Strategic Elder/Head Lever 1: issues a vassal decree (`"soothe"` or `"press"`) passing live year & season,
## with optional inline Sovereign Treasury Co-Pay on `"soothe"` (`Swarm P0-2`, `Codex NEW-P1-02`).
## Action. Returns {ok, lever, vassal_id, mode, lines, ...}; a frontend calls it through run() (ADR-0006).
func use_sect_lever_vassal(vassal_key: String, mode: String, use_treasury_copay: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var is_press: bool = mode.strip_edges().to_lower() == "press"
	var res: Dictionary = _decorate_diplomacy_copay_result(
		SectPolitics.LEVER_VASSAL_DECREE,
		SectPolitics.lever_vassal_decree(db, player, vassal_key, mode, gd, year, season, use_treasury_copay and not is_press)
	)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_bump_state_revision()
		_events.append({"kind": "sect_lever", "lever": SectPolitics.LEVER_VASSAL_DECREE, "mode": mode})
	return res


## Strategic Elder/Head Lever 2: nudges one of the sect's 5 stance dials by +1 or -1 passing live year & season,
## with optional inline Sovereign Treasury Co-Pay (`Swarm P0-2`, `Codex NEW-P1-02`).
## Action. Returns {ok, lever, dial, old_value, new_value, lines, ...}; a frontend calls it through run() (ADR-0006).
func use_sect_lever_dial(dial_key: String, direction: int, use_treasury_copay: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = _decorate_diplomacy_copay_result(
		SectPolitics.LEVER_NUDGE_DIAL,
		SectPolitics.lever_nudge_dial(db, player, dial_key, direction, gd, year, season, use_treasury_copay)
	)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_bump_state_revision()
		_events.append({"kind": "sect_lever", "lever": SectPolitics.LEVER_NUDGE_DIAL, "dial": dial_key})
	return res


## Strategic Elder/Head Lever 3: petitions Thiên Xu Tông against an aggressor Great Sect passing live year & season,
## with optional inline Sovereign Treasury Co-Pay (`Swarm P0-2`, `Codex NEW-P1-02`).
## Action. Returns {ok, lever, target_sect_id, lines, ...}; a frontend calls it through run() (ADR-0006).
func use_sect_lever_petition_thien_xu(target_key: String, use_treasury_copay: bool = false) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var res: Dictionary = _decorate_diplomacy_copay_result(
		SectPolitics.LEVER_PETITION_THIEN_XU,
		SectPolitics.lever_petition_thien_xu(db, player, target_key, gd, year, season, use_treasury_copay)
	)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_bump_state_revision()
		_events.append({"kind": "sect_lever", "lever": SectPolitics.LEVER_PETITION_THIEN_XU, "target": target_key})
	return res


## Executes Enforcement Hall atonement for an expelled cultivator with [param sect_id] (Council P0-8, Opus P1-05).
## Action. Returns {ok, sect_id, stone_cost, new_standing, lines, ...}; a frontend calls it through run() (ADR-0006).
func atone_sect_expulsion(sect_id: String) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	if sect_members == null:
		return _fail("Sect system is unavailable.", "sect_unavailable")
	var res: Dictionary = sect_members.atone_expulsion(player, sect_id, season_index(), year, season)
	if bool(res.get("ok", false)):
		_sync_and_rate()
		_bump_state_revision()
		_events.append({"kind": "sect_atonement", "sect_id": sect_id, "stone_cost": int(res.get("stone_cost", 0))})
	return res


## Enters the active Evergreen Great Sect Tournament 1v1 nonlethal challenge at its venue using a real FightCore
## duel on a dedicated seed (0 seasons; Council P0-7, Codex #08/#20).
## Action. Returns {ok, nonlethal, player_won, result, tournament, fight_seed, fight_summary, lines, ...};
## a frontend calls it through run() (ADR-0006).
func enter_evergreen_tournament() -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var s_idx: int = season_index()
	var chk: Dictionary = EvergreenWorldCycles.can_enter_tournament(db, player, s_idx)
	if not bool(chk.get("ok", false)):
		var rsn: String = str(chk.get("reason", "cannot_enter_tournament"))
		return _fail(
			"Cannot enter Great Sect Tournament: %s." % rsn,
			rsn,
			{"tournament": Dictionary(chk.get("tournament", {})), "at_venue": bool(chk.get("at_venue", false))}
		)
	var inc_id: String = str(chk.get("incumbent_id", ""))
	var inc_rec: Dictionary = db.get_record("people", inc_id)
	if inc_rec.is_empty() or not bool(inc_rec.get("alive", false)):
		return _fail("Tournament incumbent champion is unavailable.", "no_incumbent")
	var fight_seed: int = RngUtils.stable_hash(
		"evergreen_tournament:%d:%d:%s:%s" % [seed_value, s_idx, player.id, inc_id]
	)
	var duel: Dictionary = _run_nonlethal_fight_core_duel(inc_rec, fight_seed)
	if not bool(duel.get("ok", false)):
		return _fail(str(duel.get("reason", "tournament_duel_failed")), "duel_failed")
	var res: Dictionary = EvergreenWorldCycles.resolve_player_tournament_challenge(
		db, gd, player, year, season, duel.get("fight_result", null)
	)
	if not bool(res.get("ok", false)):
		return _fail(str(res.get("reason", "tournament_resolve_failed")), str(res.get("reason", "resolve_failed")))
	res["fight_seed"] = fight_seed
	res["fight_summary"] = Dictionary(duel.get("summary", {}))
	if duel.get("fight_view") is Dictionary and not (duel["fight_view"] as Dictionary).is_empty():
		res["fight_view"] = (duel["fight_view"] as Dictionary).duplicate(true)
	if not res.has("lines"):
		res["lines"] = [
			(
				"You defeated %s in the Great Sect Tournament (+%d renown)!"
				% [str(chk.get("incumbent_name", inc_id)), int(res.get("renown_gained", 0))]
			) if bool(res.get("player_won", false)) else (
				"You sparred valiantly against %s in the Great Sect Tournament, but the incumbent held the arena."
				% str(chk.get("incumbent_name", inc_id))
			)
		]
	_sync_and_rate()
	_bump_state_revision()
	_events.append(
		{
			"kind": "evergreen_tournament",
			"player_won": bool(res.get("player_won", false)),
			"incumbent_id": inc_id,
			"fight_seed": fight_seed,
		}
	)
	return res


func _is_sect_murder_witnessed(victim_id: String, victim_sect_id: String) -> bool:
	if db == null or player == null or player.location_id == "" or victim_sect_id == "":
		return false
	var place: Dictionary = db.peek_record("places", player.location_id)
	if str(place.get("sect_id", "")) == victim_sect_id or str(place.get("holder", "")) == victim_sect_id:
		return true
	for p in db.living():
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		if str(pd.get("location_id", "")) != player.location_id:
			continue
		var pid: String = str(pd.get("id", ""))
		if (
			pid != ""
			and pid != player.id
			and pid != victim_id
			and bool(pd.get("alive", false))
			and not bool(pd.get("is_beast", false))
			and str(pd.get("sect_id", "")) == victim_sect_id
		):
			return true
	return false


func _is_victim_initiated_duel(ev: Dictionary, victim_id: String, choice_idx: int = -1) -> bool:
	if ev.is_empty():
		return false
	if bool(ev.get("victim_initiated", false)) or bool(ev.get("self_defense", false)):
		return true
	var init_id: String = str(ev.get("duel_initiator", ev.get("initiator_id", "")))
	if init_id != "" and init_id == victim_id:
		return true
	var ev_tags: Array = Array(ev.get("tags", []))
	if ev_tags.has("self_defense") or ev_tags.has("victim_initiated") or ev_tags.has("ambush"):
		return true
	var choices: Array = Array(ev.get("choices", []))
	if choice_idx >= 0 and choice_idx < choices.size() and choices[choice_idx] is Dictionary:
		var chk: Dictionary = Dictionary((choices[choice_idx] as Dictionary).get("check", {}))
		var sit: String = str(chk.get("situation", "")).strip_edges().to_lower()
		if sit == "ambush" or sit == "blind":
			return true
	return false


func _evaluate_sect_enforcement(extra_opts: Dictionary = {}) -> Array:
	if sect_members == null or player == null or player.sect_id == "":
		return []
	var opts := {"season_idx": season_index(), "year": year, "season": season}
	opts.merge(extra_opts, true)
	var enf: Dictionary = sect_members.evaluate_enforcement(player, opts)
	var lines: Array = Array(enf.get("lines", [])).duplicate()
	var st_tag: String = str(enf.get("status", "clear"))
	if st_tag == "warning" or st_tag == "expelled":
		_events.append(
			{
				"kind": "sect_enforcement",
				"status": st_tag,
				"sect_id": str(enf.get("sect_id", player.sect_id)),
				"standing": float(enf.get("standing", 0.0)),
			}
		)
	return lines


## Pure-arena 1v1 FightCore odds preview matching [method _run_nonlethal_fight_core_duel]
## (`exclude_consumables: true`, `lay: false` on both sides) with `0.0%` drift, zero DB writes,
## and zero RNG draws on [member rng] (`Swarm P0-7`).
## Read-only. Never changes the world (ADR-0006 decision 1).
func preview_pure_arena_odds(enemy_id: String, samples: int = -1) -> Dictionary:
	if db == null or gd == null or player == null or enemy_id == "":
		return {}
	var enemy_rec: Dictionary = db.peek_record("people", enemy_id)
	if enemy_rec.is_empty() or not bool(enemy_rec.get("alive", true)):
		return {}
	var fe: Dictionary = gd.combat().get("fight_engine", {})
	if not bool(fe.get("enabled", false)):
		var synth_ev := {
			"id": "prep_preview:pure_arena:%s" % enemy_id,
			"situation": "foreseen",
			"choices": [{"label": "Fight", "check": {"type": "combat", "enemy": enemy_id, "situation": "foreseen"}}],
		}
		var prev_fb: Dictionary = Advisor.event_choice_preview(
			self,
			synth_ev,
			0,
			{
				"preset_override": {"lay": false},
				"fight_prep": {
					"pure_arena": true,
					"exclude_consumables": true,
					"exclude_dao_prep": true,
					"prep_choices": {},
				},
				"phu_bao_armed": false,
				"prep_offense_id": "",
				"prep_defense_id": "",
				"combat_belt_pills": [],
				"combat_belt_pill": {},
			}
		)
		var fo_fb: Dictionary = Dictionary(prev_fb.get("fight_odds", {})).duplicate(true)
		if not fo_fb.is_empty():
			if fo_fb.has("chance") and float(fo_fb.get("chance", -1.0)) >= 0.0 and not fo_fb.has("p_hat"):
				fo_fb["p_hat"] = float(fo_fb.get("chance", 0.5))
			fo_fb["pure_arena"] = true
			fo_fb["exclude_consumables"] = true
			fo_fb["lay"] = false
		return fo_fb
	var enemy: Character = Character.from_dict(enemy_rec.duplicate(true))
	var sh_a: StatSheet = sheet()
	var sh_b: StatSheet = builds.sheet_of(enemy) if builds != null else StatSheet.build(enemy, gd, db, null)
	var fp_a: Dictionary = _effective_fight_prep("foreseen")
	fp_a["situation"] = "foreseen"
	fp_a["pure_arena"] = true
	fp_a["exclude_consumables"] = true
	fp_a["exclude_dao_prep"] = true
	fp_a["prep_choices"] = {}
	fp_a["phu_bao_armed"] = false
	fp_a.erase("offense_prep")
	fp_a.erase("defense_prep")
	fp_a.erase("combat_belt_pill")
	fp_a.erase("combat_belt_pills")
	var fp_b: Dictionary = {
		"situation": "foreseen",
		"pure_arena": true,
		"exclude_consumables": true,
		"exclude_dao_prep": true,
		"prep_choices": {},
	}
	var prof_a: FighterProfile = FighterCompiler.compile(player, gd, db, sh_a, [], [], fp_a)
	var prof_b: FighterProfile = FighterCompiler.compile(enemy, gd, db, sh_b, [], [], fp_b)
	if prof_a == null or prof_b == null:
		return {}
	var pf_a: Dictionary = Diagrams.player_foreseen_preset(player).duplicate(true)
	var diag_a_id: String = ""
	if not pf_a.is_empty():
		pf_a["lay"] = false
		diag_a_id = str(pf_a.get("id", ""))
		Diagrams.compile_for(gd, db, player, prof_a, sh_a, FightRequest.Situation.FORESEEN, -1, [], pf_a)
	var pf_b: Dictionary = enemy.diagram.duplicate(true)
	if not pf_b.is_empty():
		pf_b["lay"] = false
		Diagrams.compile_for(gd, db, enemy, prof_b, sh_b, FightRequest.Situation.FORESEEN, -1, [], pf_b)
	var n: int = maxi(1, samples if samples > 0 else int(fe.get("odds_samples", 24)))
	var seed_odds: int = RngUtils.stable_hash(
		"pure_arena_odds:%d:%d:%s:%s:%s:%s"
		% [
			seed_value,
			season_index(),
			player.id,
			enemy_id,
			diag_a_id,
			JSON.stringify(fp_a.get("beast_active", {})) + JSON.stringify(fp_a.get("deploy_overrides", {})),
		]
	)
	var keyed := RandomNumberGenerator.new()
	keyed.seed = seed_odds
	var svc := CombatService.new(CombatConstants.from_game_data(gd))
	var wins: int = 0
	for _i in n:
		var req := FightRequest.new()
		req.situation = FightRequest.Situation.FORESEEN
		req.a = prof_a
		req.b = prof_b
		req.fight_seed = keyed.randi()
		req.log_enabled = false
		var r: FightResult = svc.resolve(req)
		if r != null and r.win_code() == "A":
			wins += 1
	var fmt: Dictionary = EventResolver.format_trial_odds(wins, n)
	var ch_p: float = float(fmt.chance)
	return {
		"ok": true,
		"mode": "trial_fights",
		"enemy_id": enemy_id,
		"enemy_name": str(enemy_rec.get("name", enemy_id)),
		"situation": "foreseen",
		"chance": ch_p,
		"p_hat": ch_p,
		"ci_half_width": float(fmt.ci_half_width),
		"ci_pct": int(fmt.ci_pct),
		"wins": int(fmt.wins),
		"samples": int(fmt.samples),
		"wilson_floor_pct": int(fmt.wilson_floor_pct),
		"wilson_ceil_pct": int(fmt.wilson_ceil_pct),
		"display_pct": str(fmt.display_pct),
		"display_key": "odds.foreseen.trial",
		"tooltip_text": str(fmt.tooltip_text),
		"preset_used": diag_a_id,
		"seed_odds": seed_odds,
		"pure_arena": true,
		"exclude_consumables": true,
		"lay": false,
	}


## Runs a real, strictly nonlethal pure-arena 1v1 FightCore duel between [member player] and
## [param opponent_rec] on a dedicated [param fight_seed] without modifying [member rng] (WB-P1-10, Codex #10).
## Pure-arena rules: `exclude_consumables: true` (no free pills/talismans/Phù Bảo), carried diagrams only (`lay: false`),
## real `StatSheet.build(enemy, ...)` fallback when `builds == null`, and attached `fight_view` DTO.
func _run_nonlethal_fight_core_duel(
	opponent_rec: Dictionary, fight_seed: int, ground_tags: Array = []
) -> Dictionary:
	if db == null or gd == null or player == null or opponent_rec.is_empty():
		return {"ok": false, "reason": "missing_duel_context"}
	var enemy: Character = Character.from_dict(opponent_rec)
	if not enemy.alive:
		return {"ok": false, "reason": "opponent_dead"}
	var sh_a: StatSheet = sheet()
	var sh_b: StatSheet = builds.sheet_of(enemy) if builds != null else StatSheet.build(enemy, gd, db, null)
	var errors: Array = []
	var fp_a: Dictionary = _effective_fight_prep("foreseen")
	fp_a["situation"] = "foreseen"
	fp_a["pure_arena"] = true
	fp_a["exclude_consumables"] = true
	fp_a["exclude_dao_prep"] = true
	fp_a["prep_choices"] = {}
	fp_a["phu_bao_armed"] = false
	fp_a.erase("offense_prep")
	fp_a.erase("defense_prep")
	fp_a.erase("combat_belt_pill")
	fp_a.erase("combat_belt_pills")
	var fp_b: Dictionary = {
		"situation": "foreseen",
		"pure_arena": true,
		"exclude_consumables": true,
		"exclude_dao_prep": true,
		"prep_choices": {},
	}
	var prof_a: FighterProfile = FighterCompiler.compile(player, gd, db, sh_a, [], errors, fp_a)
	var prof_b: FighterProfile = FighterCompiler.compile(enemy, gd, db, sh_b, [], errors, fp_b)
	if prof_a == null or prof_b == null:
		return {"ok": false, "reason": "compile_failed: %s" % "; ".join(errors)}
	var pf_a: Dictionary = Diagrams.player_foreseen_preset(player).duplicate(true)
	if not pf_a.is_empty():
		pf_a["lay"] = false
		Diagrams.compile_for(gd, db, player, prof_a, sh_a, FightRequest.Situation.FORESEEN, -1, [], pf_a)
	var pf_b: Dictionary = enemy.diagram.duplicate(true)
	if not pf_b.is_empty():
		pf_b["lay"] = false
		Diagrams.compile_for(gd, db, enemy, prof_b, sh_b, FightRequest.Situation.FORESEEN, -1, [], pf_b)
	var req := FightRequest.new()
	req.situation = FightRequest.Situation.FORESEEN
	var typed_tags: Array[StringName] = []
	for tg in ground_tags:
		typed_tags.append(StringName(str(tg)))
	req.ground_tags = typed_tags
	req.a = prof_a
	req.b = prof_b
	req.fight_seed = fight_seed
	req.log_enabled = true
	var svc := CombatService.new(CombatConstants.from_game_data(gd))
	var fres: FightResult = svc.resolve(req)
	clear_fight_prep()
	if fres == null:
		return {"ok": false, "reason": "combat_refused: %s" % "; ".join(svc.errors)}
	var win_code: String = fres.win_code()
	var player_won: bool = win_code == "A"
	var fight_view: Dictionary = GameQuery.serialize_fight_view(
		self,
		player,
		enemy,
		prof_a,
		prof_b,
		sh_a,
		sh_b,
		fres,
		fp_a,
		{
			"situation": "foreseen",
			"nonlethal": true,
			"pure_arena": true,
			"exclude_consumables": true,
			"fight_seed": fight_seed,
		}
	)
	return {
		"ok": true,
		"player_won": player_won,
		"win_code": win_code,
		"fight_result": fres,
		"fight_view": fight_view,
		"summary": {
			"win_code": win_code,
			"player_won": player_won,
			"fight_seed": fight_seed,
			"opponent_id": enemy.id,
			"opponent_name": enemy.name,
			"seconds": float(fres.seconds),
			"nonlethal": true,
			"pure_arena": true,
			"exclude_consumables": true,
		},
	}


## Read-only. Lists eligible living NPCs whom the player may formally adopt as a child (`"adopted"`),
## applying the exact same lineage, age, realm, and living-parent safeguards as [method Families.register_player_child]
## (Codex #20, Opus P2-7, WB-P2-07). Pure peek; never mutates WorldDB or RNG.
func adoptable_child_candidates() -> Array:
	var out: Array = []
	if db == null or gd == null or player == null or not player.alive or life_over:
		return out
	var seen: Dictionary = {}
	var cand_ids: Array = []
	# Direct living disciples first (even if currently travelling elsewhere).
	var inh_by_master: Dictionary = db.inheritance_index().get("by_master", {}) as Dictionary
	for raw_p in Array(inh_by_master.get(player.id, [])):
		if raw_p is Dictionary:
			var pid: String = str((raw_p as Dictionary).get("id", ""))
			if pid != "" and not seen.has(pid):
				seen[pid] = true
				cand_ids.append(pid)
	for t in db.ties_of(player.id):
		if str(Dictionary(t.get("pin", {})).get("su_do", "")) == player.id:
			var other: String = str(t.get("b", "")) if str(t.get("a", "")) == player.id else str(t.get("a", ""))
			if other != "" and not seen.has(other):
				seen[other] = true
				cand_ids.append(other)
	# Living locals at player's current place and met contacts.
	if player.location_id != "":
		for raw_loc in db.living():
			if raw_loc is Dictionary and str((raw_loc as Dictionary).get("location_id", "")) == player.location_id:
				var lid: String = str((raw_loc as Dictionary).get("id", ""))
				if lid != "" and not seen.has(lid):
					seen[lid] = true
					cand_ids.append(lid)
	for raw_m in player.met_list:
		var mid: String = str(raw_m)
		if mid != "" and not seen.has(mid):
			seen[mid] = true
			cand_ids.append(mid)
	for cid in cand_ids:
		var chk: Dictionary = Families.can_register_player_child(db, player, str(cid), "adopted", gd)
		if not bool(chk.get("ok", false)):
			continue
		var rec: Dictionary = db.peek_record("people", str(cid))
		if rec.is_empty():
			continue
		var r_idx: int = int(rec.get("realm_index", 0))
		var stg: int = int(rec.get("stage", 0))
		out.append(
			{
				"id": str(cid),
				"name": str(rec.get("name", cid)),
				"age": float(rec.get("age", 0.0)),
				"realm_index": r_idx,
				"stage": stg,
				"realm_label": gd.realm_label(r_idx, stg),
				"is_disciple": bool(chk.get("is_disciple", false)),
				"is_orphan": bool(chk.get("is_orphan", false)),
				"location_id": str(rec.get("location_id", "")),
				"attitude": int(rec.get("attitude", 0)),
			}
		)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.is_disciple) != bool(b.is_disciple):
				return bool(a.is_disciple)
			if int(a.attitude) != int(b.attitude):
				return int(a.attitude) > int(b.attitude)
			return str(a.id) < str(b.id)
	)
	return out


## Formally adopts an eligible living disciple or unparented orphan [param npc_id] as the player's child
## (0 seasons; Codex #20, Opus P2-7, WB-P2-07). Enforces all lineage, age-gap, realm-cap, and living-parent
## guards atomically via [method Families.register_player_child].
## Action. Returns {ok, reason, child_id, parent_id, kind, lines}; a frontend calls it through run() (ADR-0006).
func adopt_disciple_as_child(npc_id: String, keep_name: bool = true) -> Dictionary:
	var g: Dictionary = _guard_mutating()
	if not g.ok:
		return g
	var cid: String = npc_id.strip_edges()
	var res: Dictionary = Families.register_player_child(db, player, cid, "adopted", gd, season_index(), keep_name)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", "ineligible"))
		return _fail("Cannot adopt '%s': %s." % [cid, rsn], rsn, {"child_id": cid})
	var child_rec: Dictionary = db.peek_record("people", cid)
	var cname: String = str(child_rec.get("name", cid))
	db.log_event(
		year,
		season,
		"player_adopted_child",
		"%s chính thức nhận %s làm nghĩa tử." % [player.name, cname],
		[player.id, cid],
		[player.location_id] if player.location_id != "" else [],
		[],
		{
			"child_id": cid,
			"kind": "adopted",
			"text_key": "history.player_adopted_child",
			"text_params": {"parent": player.name, "child": cname},
		}
	)
	_sync_and_rate()
	_bump_state_revision()
	_events.append({"kind": "child_adopted", "child_id": cid, "parent_id": player.id, "adopt_kind": "adopted"})
	return {
		"ok": true,
		"reason": "",
		"child_id": cid,
		"parent_id": player.id,
		"co_parent_id": str(res.get("co_parent_id", "")),
		"kind": "adopted",
		"lines": ["You formally adopted %s as your child." % cname],
	}


# --- Power Rankings ---------------------------------------------------------------


## Evicts all static per-WorldDB caches keyed by [param db_id] via [SessionTeardown] (ADR-0012, ADR-0014),
## including pruning/lineage/rating/dynamic-age caches so reloaded sessions release old worlds cleanly.
static func evict_all_caches(db_id: int) -> void:
	if db_id == 0:
		return
	_SessionTeardown.evict_all(db_id)
	NpcWorldPullFast.evict_db_cache(db_id)
	DaoLineages.evict_db_cache(db_id)
	NpcMilestones.evict_db_cache(db_id)
	if DynamicAgesEngine._places_cache_db_id == db_id:
		DynamicAgesEngine._places_cache_db_id = -1; DynamicAgesEngine._places_cache_ver = -1; DynamicAgesEngine._places_cache_cnt = -1
		DynamicAgesEngine._places_cache_sites = {}; DynamicAgesEngine._places_cache_site_ids = []; DynamicAgesEngine._places_cache_dyn_qi_ids = []
	for p_path in ["res://src/gameplay/world/world_pruning_index.gd", "res://src/gameplay/world/world_pruning_fast.gd"]:
		var sc: Script = load(p_path) as Script
		if sc != null: sc.call("evict_db_cache", db_id)
	for ek in RatingBgCompile._eph_extra_cache.keys():
		var ea_v: Variant = RatingBgCompile._eph_extra_cache[ek]
		if not (ea_v is Array) or (ea_v as Array).size() < 2 or int((ea_v as Array)[1]) == db_id or ((ea_v as Array)[0] is WeakRef and ((ea_v as Array)[0] as WeakRef).get_ref() == null):
			RatingBgCompile._eph_extra_cache.erase(ek)
	for pk in RatingNatalPatch._prov_lut_cache.keys():
		var pa_v: Variant = RatingNatalPatch._prov_lut_cache[pk]
		if not (pa_v is Array) or (pa_v as Array).is_empty() or ((pa_v as Array)[0] is WeakRef and ((pa_v as Array)[0] as WeakRef).get_ref() == null):
			RatingNatalPatch._prov_lut_cache.erase(pk)
	BuildGeneratorCanonCache.prune_all()


## Releases transient per-session caches (read/catalog DTO caches, rating profile caches, stale
## per-GameData geometry/factory caches, and registered per-WorldDB static caches).
## Safe across `new_game`, post-commit `load_dict`, `shutdown`, and multi-stage smoke harnesses.
func release_transient_caches(extra_db_id: int = 0) -> void:
	_read_cache.clear(); _ap_cat_cache.clear(); _last_story_auto_pause_season = -99999; _last_story_trigger_pause_season = {}
	last_rating_batch = {}; last_divine_checkpoint_meta = {}; _divine_checkpoint_uid = ""; last_tribulation = {}; tribulation_prep = {}
	if ratings != null:
		var r_id: int = ratings.get_instance_id()
		ratings.clear_caches()
		RatingBgCompile._eph_extra_cache.erase(r_id); RatingNatalPatch._prov_lut_cache.erase(r_id)
	var target_db_id: int = extra_db_id if extra_db_id != 0 else (db.get_instance_id() if db != null else 0)
	if target_db_id != 0: evict_db_caches(target_db_id)
	if gd != null:
		var gd_id: int = gd.get_instance_id()
		CaveAbode._grid_cache.erase(gd_id)
		var afh_sc: Script = load("res://src/gameplay/economy/auction_fast_helpers.gd") as Script
		if afh_sc != null and int(afh_sc.get("_if_gd_id")) == gd_id:
			afh_sc.set("_if_gd_id", 0); afh_sc.set("_if_inst", null)
	_NpcArcEngine._cached_fam_doc_ref = {}; _NpcArcEngine._cached_agency_doc_ref = {}; _NpcArcEngine._cached_fam_idx = {}
	for gk in CaveAbode._grid_cache.keys():
		if not is_instance_id_valid(int(gk)): CaveAbode._grid_cache.erase(gk)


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


## Evicts [param db_id] caches immediately on the main thread (flushing any queued off-thread
## evictions first), or queues [param db_id] for deferred main-thread eviction when called off-thread.
static func evict_db_caches(db_id: int) -> void:
	if db_id == 0:
		return
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		flush_pending_cache_evictions()
		evict_all_caches(db_id)
	else:
		enqueue_cache_eviction(db_id)


static func _evict_db_caches(db_id: int) -> void:
	evict_db_caches(db_id)


## Read-only. Returns the monotonic ephemeral state revision (ADR-0006).
func get_state_revision() -> int:
	return state_revision


## Action. Signals any in-flight Power Rankings rating batches to stop early (thread-safe before joining worker jobs).
func cancel_ratings() -> void:
	_multi_stop_latched = true
	for b in [_rating_prev, _rating_batch, _rating_mirror_prev, _rating_mirror_batch]:
		if b != null:
			b.cancel()


## Call before the program exits or the session is dropped: releases transient bulk handles and waits for a
## season batch still running on its background thread (a process quitting under a running batch hangs) and drops it unapplied.
## Job. One at a time, off the main thread (ADR-0006, ADR-0011).
func shutdown() -> void:
	_release_transient_multi_run(false)
	_finish_ratings(false)
	_pending_sandbox_death = false
	_read_cache.clear()
	_notices.clear()
	_events.clear()
	last_rating_batch = {}
	last_tribulation = {}
	tribulation_prep = {}
	if resolver != null:
		resolver.last_fight = null
		resolver.last_fight_names = []
		resolver.last_fight_meta = {}
		resolver.last_resolve_meta = {}
		resolver.last_fight_request = {}
		resolver.last_diagram_lines = []
		resolver.rating_clock = Callable()
		resolver.kill_npc_fn = Callable()
		resolver.session_ref = null
		resolver.ascension_fn = Callable()
	if ratings != null:
		ratings.sheet_fn = Callable()
	release_transient_caches()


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
		var bs: Array = [_rating_prev, _rating_batch, _rating_mirror_prev, _rating_mirror_batch]
		_rating_prev = null
		_rating_batch = null
		_rating_mirror_prev = null
		_rating_mirror_batch = null
		for b in bs:
			if b != null:
				(b as SeasonBatch).cancel()
		for b in bs:
			if b != null:
				(b as SeasonBatch).finish()
		var dying_db: WorldDB = db
		db = null
		if dying_db != null:
			evict_db_caches(dying_db.get_instance_id())


## Passive transient handle release used by persistence (`to_dict` / `load_dict`) and `shutdown()` (Codex #07).
## NEVER triggers gameplay emergence or draws from [member rng].
func _release_transient_multi_run(replan: bool = false) -> void:
	_MultiRunner.release_transient_multi_run(self, replan)


## Action. Releases any active transient stepped multi-season bulk counters and `_multi_run` handle
## WITHOUT cancelling persisted Phù Bảo `sealing_job` by default (ADR-0011 Section 4, time-and-turn.md Rule 7).
## Pass `{"cancel_sealing": true}` to explicitly cancel an active `sealing_job` (`Cancelled` before `Drawn`),
## or `{"replan_ratings": true}` on early abort outside save/shutdown to replan ratings at full budget.
func multi_end(opts: Dictionary = {}) -> Dictionary:
	return _MultiRunner.multi_end(self, opts)


static func _mint_playthrough_id() -> String:
	var ts: int = int(Time.get_unix_time_from_system())
	var crypto := Crypto.new()
	var nonce: String = crypto.generate_random_bytes(8).hex_encode()
	return "pt_%d_%s" % [ts, nonce]


## True when Power Rankings runs (combat_rankings.json "enabled").
## Read-only. Never changes the world (ADR-0006 decision 1).
func ratings_on() -> bool:
	return ratings != null and ratings.enabled()


func _observer_rating_stride() -> int:
	return maxi(1, int(Dictionary((gd.observer_mode() if gd != null else {}).get("ratings", {})).get("observer_rating_stride", 4)))


func _use_full_stride_overlap() -> bool:
	if player != null or not is_observer_mode() or _observer_rating_stride() < 4:
		return false
	return observer_full_stride_overlap


## Plans this season's rating batch and, with [member ratings_background], starts it (Formula I & Formula J).
func _start_ratings() -> void:
	if not ratings_on() or (life_over and not is_observer_mode()):
		return
	SeasonBatch.cancel_and_finish_all([_rating_batch, _rating_mirror_batch])
	_rating_batch = null
	_rating_mirror_batch = null
	if player == null:
		SeasonBatch.start_observer_ratings(self, season_index(), _use_full_stride_overlap())
		return
	sync_player()
	var budget: int = -1
	if _bulk_left > 0:
		budget = _bulk_share + (1 if _bulk_rem > 0 else 0)
		_bulk_rem = maxi(0, _bulk_rem - 1)
	elif _bulk_overshoot:
		budget = 0
	_rating_batch = ratings.plan_season(seed_value, season_index(), year, season, player, sheet(), budget)
	SeasonBatch.launch_if_bg(_rating_batch, ratings_background)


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


## The season-end step of rule 13 (one season late, or full-stride when opt-in Observer overlap is active).
func _roll_ratings() -> void:
	SeasonBatch.roll_session_ratings(self, _use_full_stride_overlap(), _observer_rating_stride())


## Completes every pending batch and applies them, oldest first ([param apply] false stops and drops them instead).
func _finish_ratings(apply: bool = true) -> void:
	var bs: Array = [_rating_mirror_prev, _rating_mirror_batch, _rating_prev, _rating_batch]
	_rating_prev = null
	_rating_batch = null
	_rating_mirror_prev = null
	_rating_mirror_batch = null
	if not apply:
		SeasonBatch.cancel_and_finish_all(bs)
		return
	for b in bs:
		if b != null:
			_apply_batch(b as SeasonBatch)


## Completes [param b] (waits for its background run, or runs it now) and applies it.
func _apply_batch(b: SeasonBatch) -> void:
	_complete_batch(b)
	if ratings != null:
		ratings.apply_batch(b)
		var is_mirror_only: bool = b.panels.is_empty() and b.pairs.is_empty()
		if not is_mirror_only:
			last_rating_batch = {
				"season": b.season,
				"budget": b.budget,
				"panels": b.panels.filter(func(p): return not p.result.is_empty()).size(),
				"queued": b.waiting,
				"panel_fights": b.panel_fights,
				"pair_fights": b.pair_fights,
				"pairs": b.pairs.size()
			}
		if (
			db != null
			and db.has_record("world", OBSERVER_STATE_RECORD_ID)
			and (b.budget > 0 or not is_mirror_only)
		):
			var st: Dictionary = _ensure_observer_state_shallow()
			var rc: Dictionary = Dictionary(st.get("rating_cursor", {})).duplicate(false)
			rc["applied_season"] = b.season
			st["rating_cursor"] = rc
			db.put("world", st)
		if player != null and player.is_player and not life_over and ratings_on():
			var peek: Dictionary = ratings.peek_person(player.to_dict())
			if str(peek.get("state", "")) == RatingService.RATED:
				_record_milestone("van_dinh_rank")


## Waits for [param b]'s background run, or runs it now when it was not started (a restored batch has already run).
func _complete_batch(b: SeasonBatch) -> void:
	b.finish()
	if not b.ran:
		b.run(true)


## The player's shown power (Power Rankings rule 10): pure-peek via [method RatingService.peek_person] when ratings
## run (never runs panels or mutates WorldDB; PROVISIONAL and STALE ratings carry "?"), else chiến lực.
## Returns {value, text, provisional, stale}.
## Read-only. Never changes the world (ADR-0006 decision 1).
func player_power() -> Dictionary:
	if db == null or gd == null or player == null:
		return {"value": 0.0, "text": "", "provisional": false, "stale": false}
	if not ratings_on():
		var cl: float = CombatPower.compute(player, gd, db, sheet()).total
		return {"value": cl, "text": "Chiến lực %.0f" % cl, "provisional": false, "stale": false}
	return power_of_person(player.id)


## After an action that can change the player's build or realm (ADR-0006 decision 1; power-rankings.md Edge Cases):
## syncs the player's record, refreshes its rating and, when it is Stale, runs the player's panel (once per build, on
## the action's thread). The season pass does not call it: there the season batch plans the player's panel (rule 14).
func _sync_and_rate() -> void:
	sync_player()
	if player == null or life_over or not ratings_on():
		return
	var rec: Dictionary = ratings.refresh_person(db.get_record("people", player.id))
	if str(rec.state) == RatingService.STALE:
		ratings.run_panel(player, sheet(), seed_value, season_index())


## A person's shown power: {value, text, provisional, stale} (the power number when ratings run, else chiến lực).
## Read-only. Never changes the world (ADR-0006 decision 1).
func power_of_person(id: String) -> Dictionary:
	if db == null or gd == null or id == "":
		return {"value": 0.0, "text": "", "provisional": false, "stale": false}
	var p: Dictionary = db.get_record("people", id)
	if not ratings_on():
		return {
			"value": float(p.get("power", 0.0)),
			"text": "chiến lực %.0f" % float(p.get("power", 0.0)),
			"provisional": false,
			"stale": false
		}
	if player != null and id == player.id:
		p = player.to_dict()  # the player as it is now, which its record may not show until the next action syncs it
	var rec: Dictionary = ratings.peek_person(p)
	var n: int = ratings.ladder.power_number(float(rec.base) + float(rec.offset))
	var prov: bool = str(rec.state) == RatingService.PROVISIONAL
	var stale: bool = str(rec.state) == RatingService.STALE
	var unc: bool = prov or stale
	return {
		"value": float(n),
		"text": "power %s%s" % [_thousands(n), "?" if unc else ""],
		"provisional": prov,
		"stale": stale
	}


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
	return _Persistence.to_dict(self, copy_tables)


## Job. Serializes this session directly to [param store] under [param slot] using zero-copy
## `to_dict(false)` (ADR-0011 D4). Optional [param extra_fields] (e.g. `"frontend"`) are
## attached to the transient outer envelope only; live table records are never mutated.
## Returns [constant OK] or a Godot [enum Error].
func save_to_store(store: SaveStore, slot: String, extra_fields: Dictionary = {}) -> int:
	return _Persistence.save_to_store(self, store, slot, extra_fields)


## Job. Reads [param slot] from [param store] and restores it via zero-copy `load_dict(parsed, true)`
## because [method SaveStore.read] hands over a freshly parsed JSON tree owned exclusively by this load (ADR-0011 D4).
func load_from_store(store: SaveStore, slot: String) -> Dictionary:
	return _Persistence.load_from_store(self, store, slot)


## Restores a session saved by [method to_dict] with strict pre-mutation validation (ADR-0011 Sections 3-5).
## Returns {ok, lines}. On failure, no session fields are mutated and running rating batches are untouched.
## Defaults [param owns_dict] to false so caller mutations cannot alias live WorldDB records; disk-load paths
## handing over a freshly JSON-parsed dictionary owned exclusively by this load may pass true (ADR-0011 D4).
## Defaults [param skip_validation] to false so production saves always validate; trusted in-process test
## snapshots may pass true to skip redundant table validation.
## Job. One at a time, off the main thread (ADR-0006).
func load_dict(d: Variant, owns_dict: bool = false, skip_validation: bool = false) -> Dictionary:
	var old_db_id_ld: int = db.get_instance_id() if db != null else 0
	var old_ratings_ld: RatingService = ratings
	var res: Dictionary = _Persistence.load_dict(self, d, owns_dict, skip_validation)
	if bool(res.get("ok", false)):
		_read_cache.clear()
		_ap_cat_cache.clear()
		_last_story_auto_pause_season = -99999
		_last_story_trigger_pause_season = {}
		if old_ratings_ld != null and old_ratings_ld != ratings:
			old_ratings_ld.clear_caches()
		if old_db_id_ld != 0 and (db == null or db.get_instance_id() != old_db_id_ld):
			evict_db_caches(old_db_id_ld)
		_divine_checkpoint_uid = ""
		last_divine_checkpoint_meta = {}
		last_divine_checkpoint_meta = get_latest_divine_checkpoint_meta()
		if db != null:
			db.set_sim_clock(year, season)
	return res


## Rule 19: a people record from the generated map (no `tree_baseline`) is migrated once: every open node but the old
## root comes back as an unspent point, its hidden-cluster state is dropped, and it takes the start of its strongest
## element (the player may move it with [method tree_choose_start] before opening a Dao mark). A record on the
## current baseline is left alone. Returns true if it migrated.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func migrate_tree_record(rec: Dictionary) -> bool:
	return _Persistence.migrate_tree_record(self, rec)


## A layout edit on the v5 map (design/dao-do/layout/v5-layout-2026-11-20.json) may remove Dao marks; ids are never
## reused (rule 19). A saved record that has one open drops it and gets its point back, unspent; the marks around a
## removed one were re-linked, so the rest of the build stays connected. Returns how many it dropped.
## Internal: a frontend never calls it (ADR-0006 decision 2).
func prune_removed_tree_nodes(rec: Dictionary) -> int:
	return _Persistence.prune_removed_tree_nodes(self, rec)


# --- Helpers ------------------------------------------------------------------------


## Callback invoked by [EventResolver] when a post-duel kill choice executes; routes through [WorldTicker]
## without holding a cyclic lambda reference.
func _kill_npc_from_event(npc_id: String, cause: String) -> void:
	var rec: Dictionary = db.get_record("people", npc_id)
	if rec.is_empty() or not bool(rec.get("alive", false)):
		return
	var victim_sect: String = str(rec.get("sect_id", ""))
	ticker.npc_death(
		rec,
		year,
		season,
		cause,
		"duel",
		player.id,
		"tick_duel_kill",
		{"a": player.id, "b": npc_id, "place": player.location_id}
	)
	if quests != null and player != null:
		quests.on_person_death(npc_id, player.id, year, season, {"player": player, "season_idx": season_index()})
	if (
		not _suppress_kill_cb_enforcement
		and not life_over
		and sect_members != null
		and player != null
		and player.sect_id != ""
		and victim_sect == player.sect_id
		and _is_sect_murder_witnessed(npc_id, victim_sect)
	):
		if _is_victim_initiated_duel(pending_event, npc_id, _active_choose_index):
			sect_members.change_standing(player.sect_id, player.id, -15.0)
			var enf_sd: Array = _evaluate_sect_enforcement()
			if not enf_sd.is_empty():
				_notices.append_array(enf_sd)
		else:
			var enf_k: Array = _evaluate_sect_enforcement(
				{"witnessed_sect_murder": true, "victim_id": npc_id, "reason": "witnessed_sect_murder"}
			)
			if not enf_k.is_empty():
				_notices.append_array(enf_k)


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
		var ch_data: Dictionary = ch.duplicate(true) if ch is Dictionary else {}
		ch_data["text_key"] = "history." + type
		ch_data["text_params"] = {"a": player.name}
		db.log_event(
			year,
			season,
			type,
			str(gd.world_gen().history.texts.get(type, type)).replace("{a}", player.name),
			[player.id],
			[],
			[],
			ch_data
		)


func _log(type: String, refs: Dictionary) -> String:
	var text: String = str(gd.world_gen().history.texts.get(type, type))
	var people: Array = []
	var places: Array = []
	var its: Array = []
	var resolved_params: Dictionary = {}
	for key in refs.keys():
		var v: String = str(refs[key])
		var rec: Dictionary = db.lookup(v)
		var disp: String = str(rec.get("name", v)) if not rec.is_empty() else v
		text = text.replace("{%s}" % key, disp)
		resolved_params[str(key)] = disp
		match db.table_of(v):
			"people", "sects":
				people.append(v)
			"places":
				places.append(v)
			"items":
				its.append(v)
	return db.log_event(
		year,
		season,
		type,
		text,
		people,
		places,
		its,
		{"refs": refs, "text_key": "history." + type, "text_params": resolved_params}
	)


# --- Tribulation & Codex Helpers --------------------------------------------------


func _codex_note(book: String, entry_id: String, level: String) -> void:
	var tainted: bool = is_observer_mode() or is_sandbox_mode()
	if tainted:
		return
	if (
		codex != null
		and player != null
		and entry_id != ""
		and codex.record(book, entry_id, level, player, cheated, year, tainted)
	):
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
		_codex_note(Codex.BOOK_SECRETS, str(clue.get("slot", "")), CodexStore.LEVEL_SEEN)
	for slot_f in knowledge.found.keys():
		_codex_note(Codex.BOOK_SECRETS, str(slot_f), CodexStore.LEVEL_KNOWN)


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
	if (
		(ptype == "linh_mach" or str(place.get("kind", "")) == "spirit_vein" or bool(place.get("vein", false)))
		and not tags.has("vein")
	):
		tags.append("vein")
	if ptype != "" and not tags.has(ptype):
		tags.append(ptype)
	return tags


func _tribulation_talisman_stock() -> Dictionary:
	var stock: Dictionary = {}
	if db == null or player == null:
		return stock
	for it in db.items_of(player.id):
		if (
			str(it.get("kind", "")) == "talisman"
			and not bool(it.get("is_phu_bao", false))
			and not bool(it.get("reserved", false))
		):
			var tpl: String = str(it.get("template", ""))
			if tpl != "":
				stock[tpl] = int(stock.get(tpl, 0)) + maxi(1, int(it.get("qty", 1)))
	return stock


func _tribulation_run_remaining() -> Dictionary:
	var out: Dictionary = {}
	if db == null or player == null:
		return out
	for raw_st in player.slotted_talismans:
		if raw_st is Dictionary:
			var st: Dictionary = raw_st as Dictionary
			var tpl: String = str(st.get("template", ""))
			var tier: int = int(st.get("tier", 0))
			if tpl != "":
				out["tal:%s:t%d" % [tpl, tier]] = Talismans.owned_talisman_qty(db, player.id, tpl, tier)
	return out


func _tribulation_pb_charges() -> int:
	if db == null or player == null or player.slotted_phu_bao.is_empty():
		return 0
	var pb_id: String = str(player.slotted_phu_bao.get("item_id", ""))
	var pb_it: Dictionary = db.get_record("items", pb_id) if pb_id != "" else {}
	if pb_it.is_empty() or str(pb_it.get("owner_id", "")) != player.id or not bool(pb_it.get("is_phu_bao", false)):
		return 0
	return maxi(0, int(pb_it.get("charges", 0)))


func _create_tribulation_reward_item(choice: Dictionary) -> Dictionary:
	var tpl: String = str(choice.get("template", ""))
	if tpl == "":
		return {}
	var qty: int = maxi(1, int(choice.get("qty", 1)))
	var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
	var default_tier: int = clampi(player.realm_index if player != null else 0, 0, max_r)
	match str(choice.get("kind", "")):
		"material":
			if gd.material(tpl).is_empty():
				return {}
			return items.material(tpl, qty)
		"treasure":
			if gd.treasure(tpl).is_empty():
				return {}
			var tr_opts: Dictionary = {}
			var way_id: String = str(choice.get("way_id", "")).strip_edges()
			if way_id != "":
				tr_opts["way_id"] = way_id
			return items.treasure(tpl, tr_opts)
		"talisman":
			if Talismans.def_of(gd, tpl).is_empty():
				return {}
			var tal_tier: int = clampi(int(choice.get("tier", default_tier)), 0, max_r)
			return items.talisman(tpl, qty, tal_tier)
		"pill":
			if gd.recipe(tpl).is_empty():
				return {}
			return items.pill(tpl, clampi(int(choice.get("quality", 1)), 0, 3), qty)
		"herb":
			var hdef: Dictionary = gd.herb(tpl)
			if hdef.is_empty():
				return {}
			var default_age: float = float(hdef.get("mature_years", 10.0))
			return items.herb(tpl, float(choice.get("age", default_age)))
		"artifact":
			var art_tier: int = clampi(int(choice.get("tier", default_tier)), 0, max_r)
			var named_tpl: Dictionary = gd.named_item(tpl)
			if not named_tpl.is_empty():
				var na: Dictionary = items.named_artifact(tpl, art_tier, db, year)
				if not na.is_empty():
					return na
				var base_id: String = str(named_tpl.get("base", ""))
				if not gd.artifact_base(base_id).is_empty():
					return items.artifact(
						rng,
						art_tier,
						int(named_tpl.get("grade", choice.get("grade", 3))),
						str(named_tpl.get("element", choice.get("element", ""))),
						base_id
					)
				return {}
			if gd.artifact_base(tpl).is_empty():
				return {}
			return items.artifact(rng, art_tier, int(choice.get("grade", 3)), str(choice.get("element", "")), tpl)
		"cong_phap":
			var cp_doc: Dictionary = gd.file("items_cong_phap")
			var cp_list: Array = Array(cp_doc.get("templates", []))
			if cp_list.is_empty():
				cp_list = Array(cp_doc.get("techniques", []))
			for cp in cp_list:
				if cp is Dictionary and (str(cp.get("id", "")) == tpl or str(cp.get("tech_id", "")) == tpl):
					return items.manual_from_template(cp as Dictionary)
			return {}
	return {}


# --- Achievements & Durable Milestones (#32, ADR-0006 / ADR-0011 / ADR-0014) ------


## Records a durable player-only milestone flag on [member player] (immune to S11 event pruning).
func _record_milestone(milestone_id: String) -> void:
	if player != null and player.is_player and milestone_id != "":
		player.player_milestones[milestone_id] = true


## Evaluates newly unlocked achievements for the active player (0 session.rng draws, 0 per-NPC work),
## appends `{"kind": "achievement", "achievement": summary}` to `_events`, and returns formatted
## 9-key summary dicts (`{id, name, desc, category, one_life, requires_tribulation, life, year, age}`).
func _check_achievements() -> Array:
	if achievements == null or player == null or not player.is_player or is_observer_mode() or is_sandbox_mode():
		return []
	_sync_player_passive_milestones()
	var fresh_raw: Array = achievements.check(self)
	var out: Array = []
	for raw_a in fresh_raw:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		var info: Dictionary = Dictionary(achievement_store.earned.get(aid, {})) if achievement_store != null else {}
		var summary := {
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
			if (
				raw_q is Dictionary
				and str((raw_q as Dictionary).get("state", "")) == "completed"
				and str((raw_q as Dictionary).get("tier", "")) == "legendary"
			):
				_record_milestone("legendary_quest_completed")
				break
	if (
		not is_heir_life
		and db != null
		and player.sect_id != ""
		and not bool(player.player_milestones.get("sect_leader_or_founded", false))
	):
		if str(db.get_record("sects", player.sect_id).get("founder_id", "")) == player.id:
			_record_milestone("sect_leader_or_founded")
	if db != null and not bool(player.player_milestones.get("great_project_completed", false)):
		for raw_ev in db.events_of(player.id):
			if raw_ev is Dictionary and str((raw_ev as Dictionary).get("type", "")) == "great_project_completed":
				_record_milestone("great_project_completed")
				break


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
			if not seen_ks.has(nid):
				seen_ks[nid] = true
				if str(tree.node(nid).get("kind", "")) == "keystone":
					ks_count += 1
	var vd_rank: int = 0
	var top_r: Array = RatingService.top_realms(gd)
	if ratings != null and ratings_on() and db != null and top_r.has(player.realm_index):
		var rows: Array = ratings.ranking(top_r, player.id)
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


## Canonical #47 Cave Abode grade for [param c] (both `"open"` and `"claimed"` abodes; 0 for rented/sect residences).
func _owned_abode_grade_of(c: Character) -> int:
	if db == null or c == null or c.home_id == "":
		return 0
	var qi: Variant = db.get_record("places", c.home_id).get("qi", {})
	if not (qi is Dictionary):
		return 0
	var rec: Dictionary = CaveAbode.home_rec(qi as Dictionary, c.id)
	return CaveAbode.grade_of(rec) if CaveAbode.is_abode(rec) else 0


## Records `equipped_full_set` when all `>= 2` pieces of any multi-piece Artifact Set in `items_sets.json`
## are actively worn in base/extra slots (excluding partial 2-piece bonuses on 3-/4-piece sets).
func _check_full_artifact_set_milestone() -> void:
	if (
		player == null
		or not player.is_player
		or gd == null
		or db == null
		or gd.registry == null
		or not gd.registry.has_file("items_sets")
	):
		return
	var sets_raw: Variant = gd.file("items_sets").get("sets", [])
	if not (sets_raw is Array) or (sets_raw as Array).is_empty():
		return
	var assign: Dictionary = EquipSlots.assign(player, gd, db, sheet())
	var worn_named: Dictionary = {}
	for iid in Array(assign.get("base", [])) + Array(assign.get("extra", [])):
		var nid: String = str(db.get_record("items", str(iid)).get("named", ""))
		if nid != "":
			worn_named[nid] = true
	if worn_named.size() < 2:
		return
	for raw_s in sets_raw as Array:
		if not (raw_s is Dictionary):
			continue
		var pieces_raw: Variant = (raw_s as Dictionary).get("pieces", [])
		if (
			pieces_raw is Array
			and (pieces_raw as Array).size() >= 2
			and (pieces_raw as Array).all(func(p): return str(p) != "" and worn_named.has(str(p)))
		):
			_record_milestone("equipped_full_set")
			return


## Snapshots existing qualifying player pinned-bond tie IDs (`pin.dao_lu == true` OR `pin.su_do == player.id`).
func _player_pinned_bond_snapshot() -> Dictionary:
	var out: Dictionary = {}
	if db == null or player == null or player.id == "":
		return out
	for raw_t in db.ties_of(player.id):
		if raw_t is Dictionary:
			var pin: Variant = (raw_t as Dictionary).get("pin", {})
			if (
				pin is Dictionary
				and (
					bool((pin as Dictionary).get("dao_lu", false))
					or str((pin as Dictionary).get("su_do", "")) == player.id
				)
			):
				out[str((raw_t as Dictionary).get("id", ""))] = true
	return out


## Records `bond_companion_or_disciple` when a NEW qualifying pinned tie forms on [member player]
## (`pin.dao_lu == true` OR `pin.su_do == player.id`; explicitly excludes becoming an NPC's disciple).
func _check_new_pinned_bond_milestone(before: Dictionary) -> void:
	if player == null or not player.is_player or db == null:
		return
	for tid in _player_pinned_bond_snapshot().keys():
		if not before.has(tid):
			_record_milestone("bond_companion_or_disciple")
			return


# --- Observer Mode & Sandbox Lifecycle (ADR-0017) ---------------------------------


func _default_observer_state() -> Dictionary:
	return {
		"id": OBSERVER_STATE_RECORD_ID,
		"session_mode": MODE_MORTAL_PLAY,
		"detached_origin": "",
		"sandbox_latched": false,
		"rating_cursor": {
			"observer_rating_anchor": -1,
			"planned_season": -1,
			"pending_season": -1,
			"applied_season": -1,
		},
		"watchlist_npcs": [],
		"observer_watch_auto_ids": [],
		"watchlist_sects": [],
		"watchlist_arcs": [],
		"memorials": [],
		"spotlight_npcs": [],
		"replay_descriptors": [],
		"pinned_replays": [],
		"intervention_log": [],
		"intervention_count": 0,
		"god_created_count": 0,
		"divine_checkpoints": [],
	}


func _normalize_observer_state(raw: Dictionary) -> Dictionary:
	var out: Dictionary = _default_observer_state()
	if raw.is_empty():
		return out
	var mode_s: String = str(raw.get("session_mode", MODE_MORTAL_PLAY))
	out["session_mode"] = mode_s if VALID_SESSION_MODES.has(mode_s) else MODE_MORTAL_PLAY
	var orig_s: String = str(raw.get("detached_origin", ""))
	out["detached_origin"] = orig_s if VALID_DETACHED_ORIGINS.has(orig_s) else ""
	out["sandbox_latched"] = bool(raw.get("sandbox_latched", false))
	var raw_rc: Variant = raw.get("rating_cursor", null)
	if raw_rc is Dictionary:
		var rcd: Dictionary = raw_rc as Dictionary
		var rc: Dictionary = out["rating_cursor"] as Dictionary
		rc["observer_rating_anchor"] = int(rcd.get("observer_rating_anchor", -1))
		rc["planned_season"] = int(rcd.get("planned_season", -1))
		rc["pending_season"] = int(rcd.get("pending_season", -1))
		rc["applied_season"] = int(rcd.get("applied_season", -1))
		if bool(rcd.get("observer_full_stride_overlap", false)):
			rc["observer_full_stride_overlap"] = true
	for ak in [
		"watchlist_npcs",
		"observer_watch_auto_ids",
		"watchlist_sects",
		"watchlist_arcs",
		"memorials",
		"spotlight_npcs",
		"replay_descriptors",
		"pinned_replays",
		"intervention_log",
		"divine_checkpoints",
	]:
		var av: Variant = raw.get(ak, null)
		if av is Array:
			out[ak] = (av as Array).duplicate(true)
	out["intervention_count"] = maxi(0, int(raw.get("intervention_count", 0)))
	out["god_created_count"] = maxi(0, int(raw.get("god_created_count", 0)))
	var cp_uid: String = str(raw.get("divine_checkpoint_uid", "")).strip_edges()
	if cp_uid != "":
		out["divine_checkpoint_uid"] = cp_uid
	return out


func _ensure_observer_state() -> Dictionary:
	if db == null:
		return _default_observer_state()
	var existing: Dictionary = db.get_record("world", OBSERVER_STATE_RECORD_ID)
	var norm: Dictionary = _normalize_observer_state(existing)
	if existing.is_empty():
		db.put("world", norm)
	return norm


func _observer_cap(cap_key: String, fallback: int) -> int:
	if gd == null:
		return fallback
	var cfg: Dictionary = gd.observer_mode()
	var caps: Variant = cfg.get("caps", null)
	if caps is Dictionary and (caps as Dictionary).has(cap_key):
		return maxi(1, int((caps as Dictionary)[cap_key]))
	return fallback


## Read-only. Canonical 5-state session mode (`MORTAL_PLAY`, `OBSERVER_READONLY`, `POST_DEATH_OBSERVER`,
## `OBSERVER_GOD`, or `POSSESSED_SANDBOX`) read from `world:w_observer_state` without mutating WorldDB.
func session_mode() -> String:
	if db == null:
		return MODE_MORTAL_PLAY
	var rec: Dictionary = db.observer_state()
	if rec.is_empty():
		return MODE_MORTAL_PLAY
	var m: String = str(rec.get("session_mode", MODE_MORTAL_PLAY))
	return m if VALID_SESSION_MODES.has(m) else MODE_MORTAL_PLAY


## Read-only. Alias of [method session_mode] (ADR-0017 Key Interfaces).
func get_session_mode() -> String:
	return session_mode()


## Read-only. True when the session is in a detached Observer Mode (`OBSERVER_READONLY`,
## `POST_DEATH_OBSERVER`, or `OBSERVER_GOD`) with `player == null`.
func is_observer_mode() -> bool:
	return DETACHED_OBSERVER_MODES.has(session_mode())


## Read-only. True once `sandbox_latched` has been permanently latched on this save.
func is_sandbox_mode() -> bool:
	if db == null:
		return false
	var rec: Dictionary = db.observer_state()
	if rec.is_empty():
		return false
	return bool(rec.get("sandbox_latched", false))


func _ensure_observer_state_shallow() -> Dictionary:
	if db == null:
		return _default_observer_state()
	var existing_v: Variant = db.table_view("world").get(OBSERVER_STATE_RECORD_ID, null)
	if existing_v is Dictionary and not (existing_v as Dictionary).is_empty():
		var ex: Dictionary = (existing_v as Dictionary).duplicate(false)
		ex["id"] = OBSERVER_STATE_RECORD_ID
		if not (ex.get("rating_cursor", null) is Dictionary):
			ex["rating_cursor"] = _default_observer_state()["rating_cursor"]
		return ex
	var norm: Dictionary = _default_observer_state()
	db.put("world", norm)
	return norm


## Read-only. Lightweight normalized snapshot of `world:w_observer_state` avoiding deep-copies
## of large `replay_descriptors`, `pinned_replays`, `intervention_log`, and `divine_checkpoints`.
func observer_state_summary() -> Dictionary:
	var out := {
		"id": OBSERVER_STATE_RECORD_ID,
		"session_mode": MODE_MORTAL_PLAY,
		"detached_origin": "",
		"sandbox_latched": false,
		"rating_cursor": {
			"observer_rating_anchor": -1,
			"planned_season": -1,
			"pending_season": -1,
			"applied_season": -1,
		},
		"watchlist_npcs": [],
		"observer_watch_auto_ids": [],
		"watchlist_sects": [],
		"watchlist_arcs": [],
		"memorials": [],
		"spotlight_npcs": [],
		"intervention_count": 0,
		"god_created_count": 0,
		"replay_count": 0,
		"pinned_replay_count": 0,
	}
	if db == null:
		return out
	var raw_v: Variant = db.table_view("world").get(OBSERVER_STATE_RECORD_ID, null)
	if not (raw_v is Dictionary) or (raw_v as Dictionary).is_empty():
		return out
	var raw: Dictionary = raw_v as Dictionary
	var mode_s: String = str(raw.get("session_mode", MODE_MORTAL_PLAY))
	out["session_mode"] = mode_s if VALID_SESSION_MODES.has(mode_s) else MODE_MORTAL_PLAY
	var orig_s: String = str(raw.get("detached_origin", ""))
	out["detached_origin"] = orig_s if VALID_DETACHED_ORIGINS.has(orig_s) else ""
	out["sandbox_latched"] = bool(raw.get("sandbox_latched", false))
	var raw_rc: Variant = raw.get("rating_cursor", null)
	if raw_rc is Dictionary:
		var rcd: Dictionary = raw_rc as Dictionary
		var rc: Dictionary = out["rating_cursor"] as Dictionary
		rc["observer_rating_anchor"] = int(rcd.get("observer_rating_anchor", -1))
		rc["planned_season"] = int(rcd.get("planned_season", -1))
		rc["pending_season"] = int(rcd.get("pending_season", -1))
		rc["applied_season"] = int(rcd.get("applied_season", -1))
		if bool(rcd.get("observer_full_stride_overlap", false)):
			rc["observer_full_stride_overlap"] = true
	for ak in ["watchlist_npcs", "observer_watch_auto_ids", "watchlist_sects", "watchlist_arcs", "memorials", "spotlight_npcs"]:
		var av: Variant = raw.get(ak, null)
		if av is Array:
			out[ak] = (av as Array).duplicate(true)
	out["intervention_count"] = maxi(0, int(raw.get("intervention_count", 0)))
	out["god_created_count"] = maxi(0, int(raw.get("god_created_count", 0)))
	var rd_v: Variant = raw.get("replay_descriptors", null)
	out["replay_count"] = (rd_v as Array).size() if rd_v is Array else 0
	var pr_v: Variant = raw.get("pinned_replays", null)
	out["pinned_replay_count"] = (pr_v as Array).size() if pr_v is Array else 0
	return out


## Read-only. Returns a deep-copied normalized snapshot of `world:w_observer_state`.
func observer_state() -> Dictionary:
	if db == null:
		return _default_observer_state()
	return _normalize_observer_state(db.observer_state())


## Read-only. Strictly display-only rating freshness snapshot for Observer Mode pauses and HUD readouts.
## NEVER calls `_finish_ratings(true)` or mutates the live rating table (ADR-0017 Decision 3.3).
func observer_refresh_ratings(obs_override: Dictionary = {}) -> Dictionary:
	var obs: Dictionary = obs_override if not obs_override.is_empty() else observer_state_summary()
	var rc: Dictionary = Dictionary(obs.get("rating_cursor", {}))
	var applied_s: int = int(rc.get("applied_season", -1))
	var planned_s: int = int(rc.get("planned_season", -1))
	var pending_s: int = int(rc.get("pending_season", -1))
	var anchor_s: int = int(rc.get("observer_rating_anchor", -1))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var applied_year: int = int(applied_s / spy) if applied_s >= 0 else -1
	var applied_season: int = posmod(applied_s, spy) if applied_s >= 0 else -1
	var s_names: Array = Array(gd.world_gen().get("season_names", [])) if gd != null else []
	var applied_label: String = ""
	if applied_s >= 0:
		var sn: String = (
			str(s_names[applied_season])
			if (applied_season >= 0 and applied_season < s_names.size())
			else str(applied_season)
		)
		applied_label = "Y%d %s" % [applied_year, sn]
	var obs_cfg: Dictionary = gd.observer_mode() if gd != null else {}
	var stride: int = maxi(1, int(Dictionary(obs_cfg.get("ratings", {})).get("observer_rating_stride", 4)))
	return {
		"ok": true,
		"display_only": true,
		"ratings_on": ratings_on(),
		"current_season": season_index(),
		"observer_rating_anchor": anchor_s,
		"observer_rating_stride": stride,
		"planned_season": planned_s,
		"pending_season": pending_s,
		"applied_season": applied_s,
		"applied_year": applied_year,
		"applied_season_in_year": applied_season,
		"freshness_label": applied_label,
		"seasons_since_applied": (season_index() - applied_s) if applied_s >= 0 else -1,
		"last_batch": last_rating_batch.duplicate(true),
		"table_version": ratings.table_version if ratings != null else 0,
	}


## Action. Explicit sandbox consent commit: permanently latches `sandbox_latched = true` and `cheated = true`,
## switching `OBSERVER_READONLY`/`POST_DEATH_OBSERVER` -> `OBSERVER_GOD` or `MORTAL_PLAY` -> `POSSESSED_SANDBOX`.
func enable_sandbox_mode() -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var st: Dictionary = _ensure_observer_state()
	var prev_mode: String = str(st.get("session_mode", MODE_MORTAL_PLAY))
	var already: bool = bool(st.get("sandbox_latched", false))
	st["sandbox_latched"] = true
	cheated = true
	if prev_mode == MODE_OBSERVER_READONLY or prev_mode == MODE_POST_DEATH_OBSERVER:
		st["session_mode"] = MODE_OBSERVER_GOD
		playthrough_status = STATUS_OBSERVER
	elif prev_mode == MODE_MORTAL_PLAY:
		st["session_mode"] = MODE_POSSESSED_SANDBOX
		if not life_over and player != null and player.alive:
			playthrough_status = KarmicRules.STATUS_ACTIVE
	var next_mode: String = str(st.get("session_mode", prev_mode))
	db.put("world", st)
	if not already or next_mode != prev_mode:
		_emit_event("sandbox_enabled", {"session_mode": next_mode, "prev_mode": prev_mode})
		_bump_state_revision()
	return {
		"ok": true,
		"session_mode": next_mode,
		"sandbox_mode": true,
		"already_enabled": already,
		"lines": ["Sandbox mode enabled."],
	}


func _god_mode_ops_script() -> Script:
	if _god_mode_ops_cache != null:
		return _god_mode_ops_cache
	if ResourceLoader.exists(_GOD_MODE_OPS_PATH):
		var loaded: Resource = load(_GOD_MODE_OPS_PATH)
		if loaded is Script:
			_god_mode_ops_cache = loaded as Script
	return _god_mode_ops_cache


## Read-only. Returns the clamped `world:w_storyteller_rules` snapshot without mutating WorldDB.
func storyteller_rules() -> Dictionary:
	return StorytellerRules.get_rules(db, gd).duplicate(true)


## Action. Applies a valid named Storyteller preset cleanly at Year 1200 startup (`elapsed_seasons <= 4`)
## WITHOUT calling [method enable_sandbox_mode], keeping Observer read-only purity intact.
func set_initial_storyteller_preset(preset_id: String) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var start_year: int = 1200
	if gd != null and gd.registry != null and gd.registry.has_file(WorldBuilder.HISTORY_FILE):
		start_year = int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var elapsed_seasons: int = (year - start_year) * spy + season
	if elapsed_seasons > 4:
		return _fail(
			"Initial Storyteller preset can only be set at world startup (within the first 4 seasons).",
			"startup_window_closed"
		)
	var clean_preset: String = preset_id.strip_edges().to_lower()
	if clean_preset == "" or not StorytellerRules.has_preset(clean_preset, gd):
		return _fail("Unknown Storyteller preset '%s'." % preset_id, "invalid_preset")
	var rules: Dictionary = StorytellerRules.apply_rules(db, {"preset": clean_preset}, gd)
	_bump_state_revision()
	return {
		"ok": true,
		"preset": clean_preset,
		"rules": rules.duplicate(true),
		"sandbox_mode": is_sandbox_mode(),
		"session_mode": get_session_mode(),
		"lines": ["Storyteller preset set to '%s'." % clean_preset],
	}


## Read-only. Returns all 25 supported sandbox deity operation IDs from [GodModeOps].
func god_mode_supported_ops() -> PackedStringArray:
	var ops_script: Script = _god_mode_ops_script()
	if ops_script != null and ops_script.has_method("supported_ops"):
		var raw_ops: Variant = ops_script.call("supported_ops")
		if raw_ops is PackedStringArray:
			return (raw_ops as PackedStringArray).duplicate()
	return PackedStringArray()


## Read-only. Previews a curated Story Seed composition without mutating WorldDB or RNG.
func story_seed_preview(seed_id: String, params: Dictionary = {}) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var ops_script: Script = _god_mode_ops_script()
	if ops_script == null or not ops_script.has_method("compose_story_seed"):
		return _fail("God Mode operations module is unavailable.", "god_mode_unavailable")
	var raw_res: Variant = ops_script.call("compose_story_seed", self, seed_id, params)
	return (raw_res as Dictionary).duplicate(true) if raw_res is Dictionary else _fail("Invalid Story Seed preview.", "invalid_result")


## Action. Applies a sandbox deity intervention via [GodModeOps] (`ADR-0017` Decision 2, 25 ops).
## Rejects with `needs_sandbox_consent` when `sandbox_latched == false` and `stale_target` on
## mismatched `expected_state_revision` (zero taint, zero mutation, zero revision bump).
func god_mode_op(op: String, params: Dictionary = {}) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	if not is_sandbox_mode():
		return _fail(
			"Sandbox mode consent is required before using God Mode interventions.",
			"needs_sandbox_consent"
		)
	if params.has("expected_state_revision"):
		var expected_rev: int = int(params["expected_state_revision"])
		if expected_rev != state_revision:
			var stale := _fail("Session state changed before intervention could apply.", "stale_target")
			stale["expected_state_revision"] = expected_rev
			stale["actual_state_revision"] = state_revision
			return stale
	var ops_script: Script = _god_mode_ops_script()
	if ops_script == null:
		return _fail("God Mode operations module is unavailable.", "god_mode_unavailable")
	var rev_before: int = state_revision
	var ev_start: int = _events.size()
	var raw_res: Variant = ops_script.call("apply", self, op, params)
	var res: Dictionary = (
		raw_res as Dictionary
		if raw_res is Dictionary
		else _fail("Invalid God Mode operation result.", "invalid_result")
	)
	if bool(res.get("ok", false)) and not bool(res.get("noop", false)):
		var existing_ev_sigs: Dictionary = {}
		for i in range(ev_start, _events.size()):
			var ex_v: Variant = _events[i]
			if ex_v is Dictionary:
				existing_ev_sigs[JSON.stringify(ex_v, "", false, true)] = true
		var raw_ret_events: Variant = res.get("events", null)
		if raw_ret_events is Array:
			for raw_ev in raw_ret_events as Array:
				if raw_ev is Dictionary:
					var ev_d: Dictionary = (raw_ev as Dictionary).duplicate(true)
					if not ev_d.has("kind") and ev_d.has("type"):
						ev_d["kind"] = str(ev_d.get("type", ""))
					var sig: String = JSON.stringify(ev_d, "", false, true)
					if not existing_ev_sigs.has(sig):
						existing_ev_sigs[sig] = true
						_events.append(ev_d)
		elif _events.size() == ev_start and str(res.get("intervention_id", "")) != "":
			_emit_event(
				"divine_intervention",
				{"op": op, "intervention_id": str(res.get("intervention_id", ""))}
			)
		if bool(res.get("needs_finalize_sandbox_death", false)) and bool(params.get("auto_finalize", true)):
			var fin_res: Dictionary = finalize_sandbox_death()
			res["sandbox_death"] = true
			res["finalize_result"] = fin_res
			if bool(fin_res.get("ok", false)):
				res["session_mode"] = str(fin_res.get("session_mode", MODE_OBSERVER_GOD))
				res["playthrough_status"] = str(fin_res.get("playthrough_status", STATUS_OBSERVER))
		elif bool(res.get("finalized", false)) and bool(res.get("fatal", false)):
			res["sandbox_death"] = true
			if not res.has("session_mode"):
				res["session_mode"] = get_session_mode()
			if not res.has("playthrough_status"):
				res["playthrough_status"] = playthrough_status
		if state_revision == rev_before:
			_bump_state_revision()
		else:
			_read_cache.clear()
		_attach_cooldown_undo_warning(res, op)
	return res


## Action. Executes one of the 10 curated Story Seeds via [GodModeOps] (`ADR-0017` Addendum).
## Rejects with `needs_sandbox_consent` when `sandbox_latched == false` and `stale_target` on
## mismatched `expected_state_revision` (zero mutation).
func run_story_seed(seed_id: String, params: Dictionary = {}) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	if not is_sandbox_mode():
		return _fail(
			"Sandbox mode consent is required before running Story Seeds.",
			"needs_sandbox_consent"
		)
	if params.has("expected_state_revision"):
		var expected_rev: int = int(params["expected_state_revision"])
		if expected_rev != state_revision:
			var stale := _fail("Session state changed before Story Seed could execute.", "stale_target")
			stale["expected_state_revision"] = expected_rev
			stale["actual_state_revision"] = state_revision
			return stale
	var ops_script: Script = _god_mode_ops_script()
	if ops_script == null or not ops_script.has_method("run_story_seed"):
		return _fail("God Mode operations module is unavailable.", "god_mode_unavailable")
	var rev_before: int = state_revision
	var ev_start: int = _events.size()
	var raw_res: Variant = ops_script.call("run_story_seed", self, seed_id, params)
	var res: Dictionary = (
		raw_res as Dictionary
		if raw_res is Dictionary
		else _fail("Invalid Story Seed result.", "invalid_result")
	)
	if int(res.get("completed", 0)) > 0:
		var existing_ev_sigs: Dictionary = {}
		for i in range(ev_start, _events.size()):
			var ex_v: Variant = _events[i]
			if ex_v is Dictionary:
				existing_ev_sigs[JSON.stringify(ex_v, "", false, true)] = true
		var raw_ret_events: Variant = res.get("events", null)
		if raw_ret_events is Array:
			for raw_ev in raw_ret_events as Array:
				if raw_ev is Dictionary:
					var ev_d: Dictionary = (raw_ev as Dictionary).duplicate(true)
					if not ev_d.has("kind") and ev_d.has("type"):
						ev_d["kind"] = str(ev_d.get("type", ""))
					var sig: String = JSON.stringify(ev_d, "", false, true)
					if not existing_ev_sigs.has(sig):
						existing_ev_sigs[sig] = true
						_events.append(ev_d)
		if state_revision == rev_before:
			_bump_state_revision()
		else:
			_read_cache.clear()
		_attach_cooldown_undo_warning(res, seed_id)
	return res


## Action. Incarnates into living NPC [param pid] in `POSSESSED_SANDBOX` mode (`ADR-0017` Decision 1.4,
## Story 2.2). Validates target and sandbox consent strictly pre-mutation with zero taint on rejection.
func possess_npc(pid: String, confirm_sandbox: bool = false) -> Dictionary:
	# --- Strict Pre-Mutation & Pre-Taint Validation (zero taint / zero mutation on any failure) ---
	if db == null:
		return _fail("No world loaded.", "no_world")
	if player != null:
		return _fail("Detach to Observer Mode before possessing another cultivator.", "already_embodied")
	var clean_pid: String = pid.strip_edges()
	if clean_pid == "":
		return _fail("Target cultivator not found.", "missing_target")
	var rec_peek: Dictionary = db.peek_record("people", clean_pid)
	if rec_peek.is_empty():
		return _fail("Target cultivator '%s' not found." % clean_pid, "missing_target")
	if (
		bool(rec_peek.get("compacted", false))
		or bool(rec_peek.get("archived_stub", false))
		or str(rec_peek.get("name", "")).strip_edges() == ""
	):
		return _fail("Cannot possess a compacted archive stub.", "target_compacted_stub")
	if not bool(rec_peek.get("alive", true)):
		return _fail("Cannot possess a deceased cultivator.", "target_dead")
	if bool(rec_peek.get("is_beast", false)):
		return _fail("Cannot possess a Spirit Beast.", "target_is_beast")
	if not is_sandbox_mode() and not confirm_sandbox:
		return _fail(
			"Sandbox mode consent is required before possessing a cultivator.",
			"needs_sandbox_consent"
		)

	# --- Pre-Taint Side-Effect-Free Hydration Validation (zero taint if hydration fails) ---
	var new_p: Character = _Succession.hydrate_player_from_record(self, clean_pid)
	if new_p == null:
		return _fail("Failed to hydrate cultivator '%s'." % clean_pid, "hydrate_failed")

	# --- ATOMIC COMMIT SEQUENCE ---
	# 1. Latch sandbox mode permanently when consent was explicitly confirmed.
	if not is_sandbox_mode():
		enable_sandbox_mode()
	cheated = true

	# 2. Flush deferred purse and age buffers on target before purse handoff.
	db.sync_purse(clean_pid)
	db.sync_age(clean_pid)

	# 3. Open MoneyLedger delta conservation window when economy markets exist.
	var has_econ: bool = db.count(WorldEconomy.TABLE) > 0
	var win: Dictionary = (
		MoneyLedger.new(db, null).begin_intervention_window()
		if has_econ
		else {"market_enabled": false}
	)

	# 4. Clear active NPC travel, resolve active emergent arcs to FALLBACK_RESOLVED,
	#    and release any remaining agency claims cleanly on the DB record before mortal takeover.
	db.sync_purse(clean_pid)
	db.sync_age(clean_pid)
	var db_rec: Dictionary = db.get_record("people", clean_pid)
	if not db_rec.is_empty():
		var ag_v: Variant = db_rec.get("agent", null)
		if ag_v is Dictionary:
			var ag_d: Dictionary = (ag_v as Dictionary).duplicate(true)
			if ag_d.has("travel"):
				ag_d.erase("travel")
				db_rec["agent"] = ag_d
				db.put("people", db_rec)
	if db.has_record("world", "w_npc_arcs"):
		_NpcArcEngine.on_actor_possessed(db, gd, clean_pid, season_index(), seed_value)
		var arcs_rec: Dictionary = db.get_record("world", "w_npc_arcs")
		var claims_v: Variant = arcs_rec.get("actor_claims", null)
		if claims_v is Dictionary and (claims_v as Dictionary).has(clean_pid):
			var claims_d: Dictionary = (claims_v as Dictionary).duplicate(true)
			claims_d.erase(clean_pid)
			arcs_rec["actor_claims"] = claims_d
			db.put("world", arcs_rec)

	# 6. Purse handoff BEFORE flipping rec["is_player"] = true (conserves M & routes <1.0 dust).
	_Succession._promote_heir_purse(self, new_p, clean_pid, "possess", "possess_rounding")

	# 7. Bind live player and ticker reference.
	player = new_p
	if ticker != null:
		ticker.player = new_p

	# 8. Flip rec["is_player"] = true, rec["alive"] = true via sync_player() preserving NPC metadata.
	sync_player(false)
	if db.player_id() != clean_pid:
		push_warning("possess_npc: db.player_id() mismatch ('%s' != '%s')" % [db.player_id(), clean_pid])

	# 9. Execute all 5 shipped succeed_heir() lifecycle init steps without karma/perk/generation side effects.
	# (1) home_id fallback.
	if player.home_id == "":
		player.home_id = player.location_id
	# (2) MapKnowledge init.
	knowledge = MapKnowledge.start(gd, db, player) if db.has_record("world", "w_meta") else null
	# (3) Residence & local market/pavilion bootstrap.
	start_residence()
	if market != null:
		_ensure_market_and_pavilion(player.location_id)
	# (4) Starter diagram & Dao Do origin guards (without wiping existing NPC builds).
	if player.known_diagrams.is_empty() and gd != null and tree != null:
		_teach_starter_diagram()
	if player.tree_nodes.is_empty() and tree != null and player.linh_can != null:
		_choose_start("")
	# (5) Transient session state reset (including unconditional pending_tribulation_reward clear).
	season_time_used = 0.0
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = []
	pending_perk_context = ""
	pending_way_glimpse = {}
	pending_tribulation_reward = {}
	last_tribulation = {}
	tribulation_prep = {}
	epitaph_text = ""
	if has_meta(&"_last_death_memorial"):
		remove_meta(&"_last_death_memorial")
	_multi_run = {}
	_multi_stop_latched = false
	_reset_utility_talisman_toggles()
	life_over = false
	_pending_sandbox_death = false

	# 10. Update w_observer_state (preserving observer_rating_anchor unchanged) & rebind ratings context.
	var st: Dictionary = _ensure_observer_state()
	st["session_mode"] = MODE_POSSESSED_SANDBOX
	st["detached_origin"] = ""
	st["sandbox_latched"] = true
	db.put("world", st)
	playthrough_status = KarmicRules.STATUS_ACTIVE
	_sync_and_rate()

	# 11. Verify conservation window, emit event, bump revision, clear read cache.
	var wcheck: Dictionary = (
		MoneyLedger.new(db, player).check_intervention_window(win)
		if has_econ
		else {"ok": true, "market_enabled": false, "gap_w": 0.0}
	)
	_emit_event(
		"possessed_npc",
		{"person_id": clean_pid, "name": player.name, "session_mode": MODE_POSSESSED_SANDBOX}
	)
	_bump_state_revision()
	return {
		"ok": true,
		"pid": clean_pid,
		"person_id": clean_pid,
		"name": player.name,
		"session_mode": get_session_mode(),
		"playthrough_status": playthrough_status,
		"linh_thach": player.linh_thach,
		"conservation": wcheck,
		"lines": ["Possessed %s." % player.name],
	}


## Read-only. Returns any deterministic Year-1201 opening flashpoints persisted on `world:w_wars`.
func get_opening_flashpoints() -> Array:
	if db == null:
		return []
	var w_rec: Dictionary = db.peek_record("world", SectPolitics.WARS)
	if w_rec.is_empty():
		return []
	var raw_fp: Variant = w_rec.get("opening_flashpoints", null)
	return (raw_fp as Array).duplicate(true) if raw_fp is Array else []


## Resolves the minimum game-season interval between rolling non-destructive divine checkpoints
## from `assets/data/observer_mode.json` (`caps.divine_checkpoint_min_interval_seasons`, default `4`).
static func resolve_divine_checkpoint_min_interval_seasons(obs_cfg: Dictionary) -> int:
	var caps_v: Variant = obs_cfg.get("caps", null)
	if caps_v is Dictionary and (caps_v as Dictionary).has("divine_checkpoint_min_interval_seasons"):
		return maxi(0, int((caps_v as Dictionary).get("divine_checkpoint_min_interval_seasons", 4)))
	return 4


func _attach_cooldown_undo_warning(res: Dictionary, op_reason: String) -> void:
	if db == null or res.is_empty():
		return
	var norm_op: String = op_reason.strip_edges().to_lower()
	if DESTRUCTIVE_DECREE_REASONS.has(norm_op):
		res["forced_destructive"] = true
		return
	var latest: Dictionary = get_latest_divine_checkpoint_meta()
	if latest.is_empty():
		return
	var obs_cfg: Dictionary = gd.observer_mode() if gd != null else {}
	var min_seasons: int = resolve_divine_checkpoint_min_interval_seasons(obs_cfg)
	var cur_abs_s: int = season_index()
	var latest_abs_s: int = int(latest.get("abs_season", int(latest.get("year", 0)) * 4 + int(latest.get("season", 0))))
	if min_seasons > 0 and (cur_abs_s - latest_abs_s) < min_seasons:
		res["cooldown_seasons"] = min_seasons
		res["remaining_seasons"] = maxi(1, min_seasons - maxi(0, cur_abs_s - latest_abs_s))
		res["forced_destructive"] = false
		res["will_also_undo_decree"] = str(latest.get("decree_label", latest.get("reason", "")))
		res["earliest_undone_year"] = int(latest.get("year", year))
		res["earliest_undone_season"] = int(latest.get("season", season))


## Resolves the minimum wall-clock interval (in seconds) between rolling divine checkpoints from
## `assets/data/observer_mode.json` (`caps.divine_checkpoint_min_interval_sec`, with legacy fallback
## to `god_mode.checkpoint_min_interval_sec` and default `120` s).
static func resolve_divine_checkpoint_min_interval_sec(obs_cfg: Dictionary) -> int:
	var caps_v: Variant = obs_cfg.get("caps", null)
	if caps_v is Dictionary and (caps_v as Dictionary).has("divine_checkpoint_min_interval_sec"):
		return maxi(0, int((caps_v as Dictionary).get("divine_checkpoint_min_interval_sec", 120)))
	var gm_v: Variant = obs_cfg.get("god_mode", null)
	if gm_v is Dictionary and (gm_v as Dictionary).has("checkpoint_min_interval_sec"):
		return maxi(0, int((gm_v as Dictionary).get("checkpoint_min_interval_sec", 120)))
	return 120


const _HASH_DEAD_STUB_FALSE_BOOL_KEYS := {
	"ever_joined_sect": true,
	"is_beast": true,
	"aged_old": true,
	"is_player": true,
}
const _HASH_DEAD_STUB_ZERO_INT_KEYS := {
	"sealing_exhaustion_seasons": true,
	"attitude": true,
}
const _HASH_DEAD_STUB_EMPTY_STR_KEYS := {
	"parent_id": true,
	"master_id": true,
	"co_parent_id": true,
	"dao_lineage_id": true,
	"nickname": true,
	"location_id": true,
	"sect_id": true,
	"sect_rank": true,
}
const _HASH_DEAD_STUB_EMPTY_DICT_KEYS := {
	"diagram_preset_foreseen": true,
	"diagram_preset_ambush": true,
	"pill_uses": true,
	"stone_boost": true,
	"quest_boons": true,
	"interaction_flags": true,
	"active_visits": true,
	"interaction_buffs": true,
	"tribulation_buffs": true,
	"gp_access_toggles": true,
	"breakthrough_ages": true,
	"techniques": true,
}
const _HASH_DEAD_STUB_EMPTY_ARR_KEYS := {
	"slotted_talismans": true,
	"slotted_phu_bao": true,
	"known_diagrams": true,
	"known_blueprints": true,
	"known_talisman_patterns": true,
	"beasts": true,
	"insect_colonies": true,
	"formations": true,
	"met_list": true,
	"visited": true,
	"memories": true,
	"life_ledger": true,
	"aux_tech": true,
}


static func _canonicalize_for_hash(v: Variant) -> Variant:
	var t: int = typeof(v)
	if t == TYPE_INT:
		var iv: int = int(v)
		if abs(iv) >= 9007199254740992:
			return "%.6e" % float(iv)
		return iv
	if t == TYPE_FLOAT:
		var f: float = float(v)
		if not is_finite(f):
			return 0
		var af: float = absf(f)
		if af < 1e9:
			# Snap 1-ULP IEEE-754 drift around dyadic midpoints (e.g. 99.93749999999999 vs 99.9375)
			# before rounding to 1e-3 so in-memory dicts and JSON-parsed saves hash bit-identically.
			var f_clean: float = round(f * 1000000.0) / 1000000.0
			var scaled: float = round(f_clean * 1000.0)
			if is_equal_approx(scaled, round(f_clean) * 1000.0):
				return int(round(f_clean))
			return "%.3f" % (scaled / 1000.0)
		if af < 9007199254740992.0 and floor(f) == f:
			return int(f)
		return "%.6e" % f
	if t == TYPE_STRING_NAME:
		return str(v)
	if t == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		var is_dead_stub: bool = (
			d.has("alive")
			and typeof(d["alive"]) == TYPE_BOOL
			and not bool(d["alive"])
			and (bool(d.get("compacted", false)) or bool(d.get("cast_compacted", false)))
		)
		var out_d: Dictionary = {}
		for k in d.keys():
			var ks: String = str(k)
			var cv: Variant = _canonicalize_for_hash(d[k])
			if (
				ks == "tree_baseline"
				or ks == "divine_checkpoint_uid"
				or (is_dead_stub and (
					ks == "level"
					or (ks == "sealing_job" and cv == null)
					or (_HASH_DEAD_STUB_FALSE_BOOL_KEYS.has(ks) and typeof(cv) == TYPE_BOOL and not bool(cv))
					or (_HASH_DEAD_STUB_ZERO_INT_KEYS.has(ks) and typeof(cv) == TYPE_INT and int(cv) == 0)
					or (_HASH_DEAD_STUB_EMPTY_STR_KEYS.has(ks) and typeof(cv) == TYPE_STRING and str(cv) == "")
					or (_HASH_DEAD_STUB_EMPTY_DICT_KEYS.has(ks) and typeof(cv) == TYPE_DICTIONARY and (cv as Dictionary).is_empty())
					or (_HASH_DEAD_STUB_EMPTY_ARR_KEYS.has(ks) and typeof(cv) == TYPE_ARRAY and (cv as Array).is_empty())
				))
				or (ks == "natal_seasons" and typeof(cv) == TYPE_INT and int(cv) == 0)
				or (ks == "natal_base_seasons" and typeof(cv) == TYPE_INT and int(cv) == 0)
				or (ks == "natal_anchor_season" and typeof(cv) == TYPE_INT and int(cv) == -1)
				or (ks == "natal_paused" and typeof(cv) == TYPE_BOOL and not bool(cv))
				or (ks == "natal_item_id" and typeof(cv) == TYPE_STRING and str(cv) == "")
			):
				continue
			out_d[ks] = cv
		return out_d
	if t == TYPE_ARRAY:
		var a: Array = v as Array
		var out_a: Array = []
		out_a.resize(a.size())
		for i in a.size():
			out_a[i] = _canonicalize_for_hash(a[i])
		return out_a
	if t in [
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY,
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY,
	]:
		var pa: Array = Array(v)
		var out_pa: Array = []
		out_pa.resize(pa.size())
		for i in pa.size():
			out_pa[i] = _canonicalize_for_hash(pa[i])
		return out_pa
	return v


## Computes a deterministic canonical SHA-256 hash of a serialized session dictionary (normalizing
## JSON float/int whole numbers so in-memory saves and reloaded JSON saves match bit-identically).
static func compute_dict_state_hash(state_dict: Dictionary) -> String:
	var nat_h: String = _WorldSimBackendExt.canonical_sha256(state_dict, true)
	if nat_h != "":
		return nat_h
	var clean: Dictionary = state_dict
	if state_dict.has("frontend"):
		clean = state_dict.duplicate(false)
		clean.erase("frontend")
	var canon: Variant = _canonicalize_for_hash(clean)
	return JSON.stringify(canon, "", true, true).sha256_text()


## Read-only. Computes the deterministic canonical SHA-256 `state_hash` of the current session state.
func compute_state_hash() -> String:
	if db == null:
		return ""
	return compute_dict_state_hash(to_dict(false))


## Parses the 1-based rotating slot index (`1..3`) from a divine checkpoint slot name
## (e.g., `divine_checkpoint_<scope>_2` -> `2`, `divine_checkpoint_1` -> `1`, else `0`).
static func parse_divine_checkpoint_slot_index(slot_name: String) -> int:
	var clean: String = slot_name.strip_edges().to_lower()
	if clean == "":
		return 0
	var last_u: int = clean.rfind("_")
	if last_u >= 0 and last_u + 1 < clean.length():
		var suf: String = clean.substr(last_u + 1)
		if suf.is_valid_int():
			return maxi(0, int(suf))
	if clean.is_valid_int():
		return maxi(0, int(clean))
	return 0


## Read-only. Returns all valid world-scoped divine checkpoints (up to 3), sorted newest first.
## Each entry contains `{slot: int (1..3), slot_name: String, path: String, year: int, season: int,
## unix: int, created_at_ms: int, reason: String, decree_label: String, state_hash: String}`.
func list_divine_checkpoints() -> Array:
	if db == null:
		return []
	var cap: int = maxi(1, _observer_cap("divine_checkpoint_slots", 3))
	var scope_tag: String = divine_checkpoint_world_scope().to_lower()
	var scoped_pref: String = "divine_checkpoint_%s_" % scope_tag
	var st: Dictionary = observer_state()
	var raw_list: Array = []
	for raw_e in Array(st.get("divine_checkpoints", [])):
		if raw_e is Dictionary:
			raw_list.append(raw_e as Dictionary)
	if not last_divine_checkpoint_meta.is_empty():
		raw_list.append(last_divine_checkpoint_meta)

	var by_slot_name: Dictionary = {}
	for ed in raw_list:
		var slot_s: String = str(ed.get("slot_name", ed.get("slot", ""))).strip_edges()
		if slot_s == "":
			continue
		var slot_low: String = slot_s.to_lower()
		# Keep world-scoped checkpoints matching this world OR legacy unscoped `divine_checkpoint_<N>`
		# recorded directly on this session; filter out foreign-world scoped slots.
		if slot_low.begins_with("divine_checkpoint_") and not slot_low.begins_with(scoped_pref):
			var rest: String = slot_low.substr("divine_checkpoint_".length())
			if not rest.is_valid_int():
				continue
		var slot_idx: int = parse_divine_checkpoint_slot_index(slot_s)
		if slot_idx <= 0:
			continue
		var cur_u: int = int(ed.get("unix", 0))
		var cur_ms: int = int(ed.get("created_at_ms", 0))
		if by_slot_name.has(slot_s):
			var prev: Dictionary = by_slot_name[slot_s] as Dictionary
			var prev_u: int = int(prev.get("unix", 0))
			var prev_ms: int = int(prev.get("created_at_ms", 0))
			if cur_u < prev_u or (cur_u == prev_u and cur_ms < prev_ms):
				continue
		var reason_s: String = str(ed.get("reason", ""))
		var decree_s: String = str(ed.get("decree_label", reason_s)).strip_edges()
		if decree_s == "":
			decree_s = slot_s
		by_slot_name[slot_s] = {
			"slot": slot_idx,
			"slot_name": slot_s,
			"path": sanitize_divine_checkpoint_path(str(ed.get("path", "")), slot_s),
			"year": int(ed.get("year", 0)),
			"season": int(ed.get("season", 0)),
			"unix": cur_u,
			"created_at_ms": cur_ms,
			"reason": reason_s,
			"decree_label": decree_s,
			"state_hash": str(ed.get("state_hash", "")).strip_edges(),
		}

	var out: Array = []
	for k in by_slot_name:
		out.append((by_slot_name[k] as Dictionary).duplicate(true))
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ua: int = int(a.get("unix", 0))
			var ub: int = int(b.get("unix", 0))
			if ua != ub:
				return ua > ub
			var ma: int = int(a.get("created_at_ms", 0))
			var mb: int = int(b.get("created_at_ms", 0))
			if ma != mb:
				return ma > mb
			var sa: int = int(a.get("year", 0)) * 4 + int(a.get("season", 0))
			var sb: int = int(b.get("year", 0)) * 4 + int(b.get("season", 0))
			if sa != sb:
				return sa > sb
			return int(a.get("slot", 0)) > int(b.get("slot", 0))
	)
	if out.size() > cap:
		out = out.slice(0, cap)
	return out


## Read-only. Returns the most recent divine checkpoint metadata dictionary (`{slot, path, year,
## season, unix, created_at_ms, reason, decree_label, state_hash}`), or `{}` when none exists.
func get_latest_divine_checkpoint_meta() -> Dictionary:
	if not last_divine_checkpoint_meta.is_empty() and str(last_divine_checkpoint_meta.get("slot", "")) != "":
		return last_divine_checkpoint_meta.duplicate(true)
	if db == null:
		return {}
	var st: Dictionary = observer_state()
	var cps: Array = Array(st.get("divine_checkpoints", []))
	if cps.is_empty():
		return {}
	var latest: Dictionary = {}
	var latest_unix: int = -1
	for raw_e in cps:
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			var eu: int = int(ed.get("unix", 0))
			if latest.is_empty() or eu >= latest_unix:
				latest_unix = eu
				latest = ed
	return latest.duplicate(true)


## Sanitizes a divine checkpoint path so ONLY portable `user://...` (or `res://...`) virtual paths
## are ever persisted in save metadata — NEVER an OS absolute path containing a username.
static func sanitize_divine_checkpoint_path(
	raw_path: String, slot_name: String, saves_dir: String = "user://saves"
) -> String:
	var clean_raw: String = raw_path.strip_edges()
	if (
		(clean_raw.begins_with("user://") or clean_raw.begins_with("res://"))
		and not clean_raw.contains("..")
	):
		return clean_raw
	var clean_dir: String = saves_dir.strip_edges()
	if (
		clean_dir == ""
		or (not clean_dir.begins_with("user://") and not clean_dir.begins_with("res://"))
		or clean_dir.contains("..")
	):
		clean_dir = "user://saves"
	var clean_slot: String = SaveStore.normalize_slot(slot_name)
	return clean_dir.path_join(clean_slot + ".json")


## Read-only. Returns a stable per-world scope token (`<world_seed>_<uid8>`) used to isolate rolling divine
## checkpoint filenames (`divine_checkpoint_<scope>_1..3`) across worlds and playthroughs.
func divine_checkpoint_world_scope() -> String:
	var raw_seed: String = str(seed_value)
	if db != null and db.has_record("world", "w_meta"):
		var ms: String = str(db.get_record("world", "w_meta").get("seed", "")).strip_edges()
		if ms != "":
			raw_seed = ms
	var seed_clean: String = TextNorm.safe_slot_stem(raw_seed, 16)
	if seed_clean == "":
		seed_clean = "0"
	if _divine_checkpoint_uid == "":
		var st: Dictionary = observer_state() if db != null else {}
		var persisted_uid: String = str(st.get("divine_checkpoint_uid", "")).strip_edges()
		if persisted_uid != "":
			_divine_checkpoint_uid = TextNorm.safe_slot_stem(persisted_uid, 12)
	if _divine_checkpoint_uid == "" and db != null:
		var st2: Dictionary = observer_state()
		var cps2: Array = Array(st2.get("divine_checkpoints", []))
		for raw_e in cps2:
			if raw_e is Dictionary:
				var sl: String = str((raw_e as Dictionary).get("slot", "")).strip_edges().to_lower()
				var seed_pref: String = "divine_checkpoint_%s_" % seed_clean.to_lower()
				if sl.begins_with(seed_pref):
					var rest: String = sl.substr(seed_pref.length())
					var last_u: int = rest.rfind("_")
					if last_u > 0 and rest.substr(last_u + 1).is_valid_int():
						_divine_checkpoint_uid = TextNorm.safe_slot_stem(rest.substr(0, last_u), 12)
						break
	if _divine_checkpoint_uid == "":
		_divine_cp_uid_seq += 1
		var uid_src: String = "%s:%d:%d:%d:%d" % [
			seed_clean,
			Time.get_unix_time_from_system(),
			Time.get_ticks_usec(),
			_divine_cp_uid_seq,
			get_instance_id(),
		]
		_divine_checkpoint_uid = uid_src.sha256_text().substr(0, 8)
	return TextNorm.safe_slot_stem("%s_%s" % [seed_clean, _divine_checkpoint_uid], 28)


## Action. Updates rolling Divine Checkpoint rotation metadata (`divine_checkpoint_<scope>_1..3`) inside
## `world:w_observer_state.divine_checkpoints` (`{slot, path, year, season, unix, created_at_ms,
## reason, decree_label, state_hash}`) (`ADR-0017` Decision 6.2).
func record_divine_checkpoint_meta(slot_name: String, meta: Dictionary = {}) -> void:
	var clean_slot: String = slot_name.strip_edges()
	if db == null or clean_slot == "":
		return
	var st: Dictionary = _ensure_observer_state()
	var cap: int = _observer_cap("divine_checkpoint_slots", 3)
	var existing: Array = Array(st.get("divine_checkpoints", []))
	var kept: Array = []
	for raw_e in existing:
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if str(ed.get("slot", "")) != clean_slot:
				kept.append(ed.duplicate(true))
	var reason_s: String = str(meta.get("reason", ""))
	var decree_s: String = str(meta.get("decree_label", reason_s)).strip_edges()
	if decree_s == "":
		decree_s = clean_slot
	var safe_path: String = sanitize_divine_checkpoint_path(str(meta.get("path", "")), clean_slot)
	var entry := {
		"slot": clean_slot,
		"path": safe_path,
		"year": int(meta.get("year", year)),
		"season": int(meta.get("season", season)),
		"abs_season": int(meta.get("abs_season", int(meta.get("year", year)) * 4 + int(meta.get("season", season)))),
		"unix": int(meta.get("unix", int(Time.get_unix_time_from_system()))),
		"created_at_ms": int(meta.get("created_at_ms", Time.get_ticks_msec())),
		"reason": reason_s,
		"decree_label": decree_s,
		"state_hash": str(meta.get("state_hash", "")),
	}
	kept.append(entry)
	while kept.size() > cap:
		kept.pop_front()
	st["divine_checkpoints"] = kept
	if _divine_checkpoint_uid != "":
		st["divine_checkpoint_uid"] = _divine_checkpoint_uid
	db.put("world", st)
	last_divine_checkpoint_meta = entry.duplicate(true)
	_read_cache.clear()


## Action. Creates a rotating world-scoped divine checkpoint on disk respecting game-season cooldown
## `caps.divine_checkpoint_min_interval_seasons` (default `4` seasons). Destructive decrees
## (`shatter_sect`, `force_era_shift`) ALWAYS force a fresh pre-decree checkpoint regardless of
## cooldown. Returns `{ok, created, skipped_cooldown, cooldown_seasons, remaining_seasons,
## forced_destructive, will_also_undo_decree, earliest_undone_year, earliest_undone_season,
## cooldown_sec, remaining_sec, active_checkpoint, checkpoint}`.
func create_divine_checkpoint(
	saves_dir: String,
	decree_label: String,
	reason: String = "",
	force: bool = false,
	now_unix: int = -1
) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var obs_cfg: Dictionary = gd.observer_mode() if gd != null else {}
	var min_iv_sec: int = resolve_divine_checkpoint_min_interval_sec(obs_cfg)
	var min_seasons: int = resolve_divine_checkpoint_min_interval_seasons(obs_cfg)
	var ts_now: int = now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var cur_abs_s: int = season_index()
	var norm_reason: String = reason.strip_edges().to_lower()
	var is_destructive: bool = DESTRUCTIVE_DECREE_REASONS.has(norm_reason)
	var latest: Dictionary = get_latest_divine_checkpoint_meta()
	var slots_cap: int = maxi(1, _observer_cap("divine_checkpoint_slots", 3))
	if not latest.is_empty() and not force and not is_destructive and min_seasons > 0:
		var latest_abs_s: int = int(latest.get("abs_season", int(latest.get("year", 0)) * 4 + int(latest.get("season", 0))))
		var elapsed_seasons: int = cur_abs_s - latest_abs_s
		if elapsed_seasons >= 0 and elapsed_seasons < min_seasons:
			var rem_seasons: int = maxi(1, min_seasons - elapsed_seasons)
			return {
				"ok": true,
				"created": false,
				"skipped_cooldown": true,
				"cooldown_seasons": min_seasons,
				"remaining_seasons": rem_seasons,
				"forced_destructive": false,
				"will_also_undo_decree": str(latest.get("decree_label", latest.get("reason", ""))),
				"earliest_undone_year": int(latest.get("year", year)),
				"earliest_undone_season": int(latest.get("season", season)),
				"cooldown_sec": min_iv_sec,
				"remaining_sec": 0,
				"active_checkpoint": latest.duplicate(true),
				"checkpoint": {},
				"lines": [],
			}
	var scope_tag: String = divine_checkpoint_world_scope()
	var slot_prefix: String = "divine_checkpoint_%s_" % scope_tag
	var next_idx: int = 1
	if not latest.is_empty():
		var lslot: String = str(latest.get("slot", "")).strip_edges().to_lower()
		var lower_pref: String = slot_prefix.to_lower()
		if lslot.begins_with(lower_pref):
			var suf: String = lslot.substr(lower_pref.length())
			if suf.is_valid_int():
				next_idx = (int(suf) % slots_cap) + 1
	var slot_name: String = "%s%d" % [slot_prefix, next_idx]
	var store := SaveStore.new(saves_dir)
	var snap_dict: Dictionary = to_dict(false)
	var state_hash: String = compute_dict_state_hash(snap_dict)
	var err: int = store.write(slot_name, snap_dict)
	if err != OK:
		return _fail("Could not write divine checkpoint '%s' (err %d)." % [slot_name, err], "checkpoint_write_failed")
	var virtual_path: String = sanitize_divine_checkpoint_path("", slot_name, saves_dir)
	var meta := {
		"slot": slot_name,
		"path": virtual_path,
		"year": year,
		"season": season,
		"abs_season": cur_abs_s,
		"unix": ts_now,
		"created_at_ms": Time.get_ticks_msec(),
		"reason": reason if reason != "" else decree_label,
		"decree_label": decree_label if decree_label != "" else reason,
		"state_hash": state_hash,
	}
	record_divine_checkpoint_meta(slot_name, meta)
	return {
		"ok": true,
		"created": true,
		"skipped_cooldown": false,
		"cooldown_seasons": min_seasons,
		"remaining_seasons": 0,
		"forced_destructive": is_destructive,
		"will_also_undo_decree": "",
		"earliest_undone_year": -1,
		"earliest_undone_season": -1,
		"cooldown_sec": min_iv_sec,
		"remaining_sec": 0,
		"active_checkpoint": meta.duplicate(true),
		"checkpoint": meta.duplicate(true),
		"lines": [],
	}


## Action. Reloads the most recent divine checkpoint from disk cleanly into this session, strictly
## verifying `expected_state_hash` BEFORE calling `load_dict()` so corrupted or foreign-world slots
## NEVER mutate the live session.
func rollback_last_divine_checkpoint(saves_dir: String = "") -> Dictionary:
	var latest: Dictionary = get_latest_divine_checkpoint_meta()
	if latest.is_empty():
		return _fail("No divine checkpoint available for rollback.", "no_checkpoint")
	return _rollback_divine_checkpoint_entry(latest, saves_dir)


## Action. Reloads the specific rotating world-scoped divine checkpoint slot (`1..3`) from disk
## cleanly into this session, strictly verifying `expected_state_hash` BEFORE calling `load_dict()`.
func rollback_divine_checkpoint_by_slot(slot: int, saves_dir: String = "") -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	if slot < 1:
		var bad_slot_r: Dictionary = _fail("Invalid divine checkpoint slot %d." % slot, "no_checkpoint")
		bad_slot_r["slot_index"] = slot
		bad_slot_r["hash_matched"] = false
		return bad_slot_r
	var cps: Array = list_divine_checkpoints()
	var target: Dictionary = {}
	for raw_cp in cps:
		if raw_cp is Dictionary and int((raw_cp as Dictionary).get("slot", 0)) == slot:
			target = raw_cp as Dictionary
			break
	if target.is_empty():
		var miss_slot_r: Dictionary = _fail("No divine checkpoint found for slot %d." % slot, "no_checkpoint")
		miss_slot_r["slot_index"] = slot
		miss_slot_r["hash_matched"] = false
		return miss_slot_r
	return _rollback_divine_checkpoint_entry(target, saves_dir)


func _rollback_divine_checkpoint_entry(cp_entry: Dictionary, saves_dir: String = "") -> Dictionary:
	var slot_name: String = str(cp_entry.get("slot_name", cp_entry.get("slot", ""))).strip_edges()
	var slot_idx: int = (
		int(cp_entry.get("slot", 0))
		if cp_entry.get("slot") is int
		else parse_divine_checkpoint_slot_index(slot_name)
	)
	var cp_path: String = str(cp_entry.get("path", "")).strip_edges()
	var expected_hash: String = str(cp_entry.get("state_hash", "")).strip_edges()
	if expected_hash == "":
		var miss_r: Dictionary = _fail(
			"Rollback aborted: checkpoint belongs to a different timeline or was overwritten.",
			"checkpoint_hash_missing"
		)
		miss_r["slot"] = slot_name
		miss_r["slot_index"] = slot_idx
		miss_r["path"] = cp_path
		miss_r["expected_state_hash"] = ""
		miss_r["state_hash"] = ""
		miss_r["hash_matched"] = false
		return miss_r
	var parsed: Variant = null
	if saves_dir.strip_edges() != "" and slot_name != "":
		parsed = SaveStore.new(saves_dir).read(slot_name)
	if not (parsed is Dictionary) and cp_path != "" and slot_name != "":
		var cp_dir: String = cp_path.get_base_dir()
		if cp_dir != "":
			parsed = SaveStore.new(cp_dir).read(slot_name)
	if not (parsed is Dictionary):
		var read_r: Dictionary = _fail("Could not read divine checkpoint '%s'." % slot_name, "checkpoint_read_failed")
		read_r["slot"] = slot_name
		read_r["slot_index"] = slot_idx
		read_r["path"] = cp_path
		read_r["expected_state_hash"] = expected_hash
		read_r["state_hash"] = ""
		read_r["hash_matched"] = false
		return read_r
	var parsed_hash: String = compute_dict_state_hash(parsed as Dictionary)
	if parsed_hash != expected_hash:
		var bad_r: Dictionary = _fail(
			"Rollback aborted: checkpoint belongs to a different timeline or was overwritten.",
			"checkpoint_hash_mismatch"
		)
		bad_r["slot"] = slot_name
		bad_r["slot_index"] = slot_idx
		bad_r["path"] = cp_path
		bad_r["expected_state_hash"] = expected_hash
		bad_r["state_hash"] = parsed_hash
		bad_r["hash_matched"] = false
		return bad_r
	var load_res: Dictionary = load_dict(parsed, true)
	if not bool(load_res.get("ok", false)):
		return _fail(
			"Could not restore divine checkpoint '%s'." % slot_name,
			"checkpoint_load_failed"
		)
	var restored_hash: String = compute_state_hash()
	last_divine_checkpoint_meta = {}
	last_divine_checkpoint_meta = get_latest_divine_checkpoint_meta()
	return {
		"ok": true,
		"slot": slot_name,
		"slot_index": slot_idx,
		"path": cp_path,
		"year": year,
		"season": season,
		"decree_label": str(cp_entry.get("decree_label", cp_entry.get("reason", slot_name))),
		"expected_state_hash": expected_hash,
		"state_hash": restored_hash,
		"hash_matched": expected_hash != "" and restored_hash == expected_hash,
		"lines": Array(load_res.get("lines", [])),
	}


## Action. Transitions the session into detached Observer Mode (`reason` in `{"detach", "post_death"}`).
func enter_observer_mode(reason: String = "detach", replace_pid: String = "") -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var norm_reason: String = reason.strip_edges().to_lower()
	match norm_reason:
		"detach":
			return _detach_to_observer_internal(replace_pid)
		"post_death":
			return _enter_post_death_observer_internal()
		_:
			return _fail("Unrecognized observer entry reason '%s'." % reason, "invalid_reason")


## Action. Releases an embodied mortal or possessed body back into `WorldDB` as an autonomous NPC and
## enters detached Observer Mode (`OBSERVER_READONLY` or `OBSERVER_GOD`).
func detach_to_observer(replace_pid: String = "") -> Dictionary:
	return enter_observer_mode("detach", replace_pid)


func _detach_to_observer_internal(replace_pid: String) -> Dictionary:
	if is_observer_mode():
		return _fail("Already in Observer Mode.", "already_observer")
	if player == null:
		return _fail("No active cultivator to detach.", "no_player")
	if not _multi_run.is_empty():
		return _fail("Finish or cancel the active multi-season action before detaching.", "multi_action_active")
	var blk: Dictionary = pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _fail(
			str(blk.get("reason", "Resolve pending decisions before detaching.")), str(blk.get("kind", "blocked"))
		)
	if not pending_tribulation_reward.is_empty():
		return _fail(
			"Claim your pending Heavenly Tribulation reward before detaching.", "pending_tribulation_reward"
		)
	var prev_id: String = player.id
	var obs_peek: Dictionary = observer_state_summary()
	var w_cap: int = _observer_cap("watchlist_npcs", 32)
	var already_watched: bool = _is_in_watchlist_npcs(obs_peek, prev_id)
	var w_npcs_peek: Array = Array(obs_peek.get("watchlist_npcs", []))
	var clean_replace: String = replace_pid.strip_edges()
	if not already_watched and w_npcs_peek.size() >= w_cap:
		if clean_replace == "" or not _is_in_watchlist_npcs(obs_peek, clean_replace):
			return _fail(
				"Watchlist is full (%d/%d). Choose a cultivator to replace before detaching."
				% [w_npcs_peek.size(), w_cap],
				"watchlist_full"
			)

	# --- COMMIT POINT: all pre-mutation checks passed ---
	var has_econ: bool = db.count(WorldEconomy.TABLE) > 0
	var win: Dictionary = (
		MoneyLedger.new(db, player).begin_intervention_window()
		if has_econ
		else {"market_enabled": false}
	)

	# Pre-Detach Cleanup: cancel sealing_job (checked), clear pending tribulation reward, sweep auctions/claims.
	if player.sealing_job is Dictionary:
		if not (player.sealing_job as Dictionary).is_empty():
			var cancel_res: Dictionary = _MultiRunner._cancel_sealing_job_internal(self, "detach")
			if not bool(cancel_res.get("ok", false)):
				var cerr: String = str(cancel_res.get("code", "sealing_cancel_failed"))
				return _fail(
					str(cancel_res.get("reason", "Failed to cancel active sealing job before detaching.")),
					cerr,
					{"error": cerr}
				)
		else:
			player.sealing_job = null
	pending_tribulation_reward = {}
	var money_cleanup: MoneyLedger = MoneyLedger.new(db, player) if has_econ else null
	_MarketAuctions.cleanup_for_detach(db, player, gd, money_cleanup, season_index(), builds)

	# Step 1: sync_player() with closed-set Character.OWNED_OPTIONAL_KEYS blocklist.
	sync_player(false)

	# Step 2: snapshot player_lt & Natal state, mark prior player with zero_purse=true, re-anchor Natal Treasure.
	var player_lt: int = maxi(0, int(player.linh_thach))
	var prev_natal_seasons: int = maxi(0, int(player.natal_seasons))
	var prev_natal_paused: bool = bool(player.natal_paused)
	_Succession._mark_prior_player(self, prev_id, false, true)
	var old_rec: Dictionary = db.get_record("people", prev_id)
	if not old_rec.is_empty() and str(old_rec.get("natal_item_id", "")) != "":
		db.sync_purse(prev_id)
		db.sync_age(prev_id)
		old_rec["natal_base_seasons"] = prev_natal_seasons
		old_rec["natal_anchor_season"] = -1 if prev_natal_paused else season_index()
		old_rec["natal_seasons"] = 0
		db.put("people", old_rec)

	# Step 3: symmetric market / marketless purse handoff while player is still bound.
	if has_econ:
		if player_lt > 0:
			var ledger := MoneyLedger.new(db, player)
			var moved_lt: float = ledger.transfer(MoneyLedger.PLAYER, "npc:" + prev_id, float(player_lt), "detach")
			if moved_lt + 0.5 < float(player_lt):
				push_warning(
					"detach_to_observer: MoneyLedger.transfer moved %.2f of %d LT for %s"
					% [moved_lt, player_lt, prev_id]
				)
		else:
			player.linh_thach = 0
	else:
		db.sync_purse(prev_id)
		db.sync_age(prev_id)
		var m_rec: Dictionary = db.get_record("people", prev_id)
		if not m_rec.is_empty():
			m_rec["linh_thach"] = float(player_lt)
			db.put("people", m_rec)
		player.linh_thach = 0
	var wcheck: Dictionary = (
		MoneyLedger.new(db, null).check_intervention_window(win)
		if has_econ
		else {"ok": true, "market_enabled": false, "gap_w": 0.0}
	)

	# Step 4: null player/ticker/knowledge, update w_observer_state, auto-watch prev_id.
	player = null
	if ticker != null:
		ticker.player = null
	knowledge = null
	season_time_used = 0.0
	_multi_run = {}
	_multi_stop_latched = false
	_reset_utility_talisman_toggles()
	life_over = false
	_pending_sandbox_death = false

	var st: Dictionary = _ensure_observer_state()
	var next_mode: String = MODE_OBSERVER_GOD if bool(st.get("sandbox_latched", false)) else MODE_OBSERVER_READONLY
	st["session_mode"] = next_mode
	st["detached_origin"] = "detach"
	var rc: Dictionary = st.get("rating_cursor", {}) as Dictionary
	if int(rc.get("observer_rating_anchor", -1)) < 0:
		rc["observer_rating_anchor"] = season_index()
	st["rating_cursor"] = rc

	var w_npcs: Array = st.get("watchlist_npcs", []) as Array
	if not already_watched:
		if w_npcs.size() >= w_cap and clean_replace != "":
			_remove_from_watchlist_npcs(st, clean_replace)
			if not _is_in_memorials(st, clean_replace):
				db.set_person_flag_raw(clean_replace, "observer_watched", false)
		w_npcs = st.get("watchlist_npcs", []) as Array
		w_npcs.append({"pid": prev_id, "star": 2, "star_level": 2})
		st["watchlist_npcs"] = w_npcs
	db.set_person_flag_raw(prev_id, "observer_watched", true)
	db.put("world", st)
	playthrough_status = STATUS_OBSERVER
	_emit_event("detached_to_observer", {"person_id": prev_id, "session_mode": next_mode})
	_bump_state_revision()
	return {
		"ok": true,
		"person_id": prev_id,
		"session_mode": next_mode,
		"playthrough_status": STATUS_OBSERVER,
		"conservation": wcheck,
		"lines": ["Detached into Observer Mode."],
	}


func _enter_post_death_observer_internal() -> Dictionary:
	if is_observer_mode():
		return _fail("Already in Observer Mode.", "already_observer")
	var can_enter: bool = (
		life_over
		or playthrough_status == KarmicRules.STATUS_SUCCESSION
		or playthrough_status == KarmicRules.STATUS_ENDED
		or (player != null and not player.alive)
	)
	if not can_enter:
		return _fail("Post-death Observer Mode is only available after the current life ends.", "life_not_over")

	# Write NO new Codex, karma, or achievement records; settle held Continue escrow & archive deceased player.
	var dead_id: String = _Succession.settle_post_death_for_observer(self)

	player = null
	if ticker != null:
		ticker.player = null
	knowledge = null
	life_over = false
	_pending_sandbox_death = false
	season_time_used = 0.0
	_multi_run = {}
	_multi_stop_latched = false
	_reset_utility_talisman_toggles()
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = []
	pending_perk_context = ""
	pending_way_glimpse = {}
	pending_tribulation_reward = {}
	playthrough_status = STATUS_OBSERVER

	var st: Dictionary = _ensure_observer_state()
	var next_mode: String = MODE_OBSERVER_GOD if bool(st.get("sandbox_latched", false)) else MODE_POST_DEATH_OBSERVER
	st["session_mode"] = next_mode
	st["detached_origin"] = "post_death"
	var rc: Dictionary = st.get("rating_cursor", {}) as Dictionary
	if int(rc.get("observer_rating_anchor", -1)) < 0:
		rc["observer_rating_anchor"] = season_index()
	st["rating_cursor"] = rc
	db.put("world", st)

	_start_ratings()
	_emit_event("entered_observer_mode", {"reason": "post_death", "person_id": dead_id, "session_mode": next_mode})
	_bump_state_revision()
	return {
		"ok": true,
		"reason": "post_death",
		"person_id": dead_id,
		"session_mode": next_mode,
		"playthrough_status": STATUS_OBSERVER,
		"lines": ["Continuing to watch the continent in Observer Mode."],
	}


## Action. Finalizes a possessed sandbox host death after [method SessionSuccession.end_life] returns,
## asserting settled purse, detaching player/ticker/knowledge, clearing `life_over`, and entering `OBSERVER_GOD`
## (ADR-0017 Decision 1.4, AC-OG-02(c)).
func finalize_sandbox_death() -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	if not is_sandbox_mode():
		return _fail("Sandbox mode is not active.", "not_sandbox")
	if player != null and player.alive and not life_over and not _pending_sandbox_death:
		return _fail("Current possessed host is still alive.", "host_alive")
	if player != null and int(player.linh_thach) != 0:
		return _fail(
			"Possessed host purse was not settled before finalization.",
			"purse_not_zero",
			{"error": "purse_not_zero"}
		)
	# Join any running background rating threads while preserving in-flight batch objects (CL-P2-1).
	for b in [_rating_prev, _rating_batch, _rating_mirror_prev, _rating_mirror_batch]:
		if b != null:
			(b as SeasonBatch).finish()

	var prev_id: String = player.id if player != null else _last_death_player_id
	if prev_id != "":
		_Succession._mark_prior_player(self, prev_id, false, true)
	player = null
	if ticker != null:
		ticker.player = null
	knowledge = null
	pending_tribulation_reward = {}
	pending_event = {}
	pending_meta = {}
	pending_mercy = {}
	pending_perk_offer = []
	pending_perk_context = ""
	pending_way_glimpse = {}
	life_over = false
	_pending_sandbox_death = false
	season_time_used = 0.0
	_multi_run = {}
	_multi_stop_latched = false
	_reset_utility_talisman_toggles()

	var st: Dictionary = _ensure_observer_state()
	st["session_mode"] = MODE_OBSERVER_GOD
	st["detached_origin"] = "post_death"
	st["sandbox_latched"] = true
	var rc: Dictionary = st.get("rating_cursor", {}) as Dictionary
	if int(rc.get("observer_rating_anchor", -1)) < 0:
		rc["observer_rating_anchor"] = season_index()
	st["rating_cursor"] = rc
	db.put("world", st)
	playthrough_status = STATUS_OBSERVER
	_emit_event("sandbox_death_finalized", {"person_id": prev_id, "session_mode": MODE_OBSERVER_GOD})
	_bump_state_revision()
	return {
		"ok": true,
		"person_id": prev_id,
		"session_mode": MODE_OBSERVER_GOD,
		"playthrough_status": STATUS_OBSERVER,
		"lines": ["Returned to Observer Mode (Sandbox)."],
	}


func _has_t2_announced_auction(abs_s: int) -> bool:
	if db == null or db.count(_MarketAuctions.TABLE) <= 0:
		return false
	var target_fire: int = abs_s + 2
	var auc_tbl: Dictionary = db.table_view(_MarketAuctions.TABLE)
	var items_tbl: Dictionary = db.table_view("items")
	for raw_k in auc_tbl:
		var raw_auc: Variant = auc_tbl[raw_k]
		if raw_auc is Dictionary:
			var auc: Dictionary = raw_auc as Dictionary
			if str(auc.get("status", "")) == "announced" and int(auc.get("fire_season", -1)) == target_fire:
				var lots_v: Variant = auc.get("lots", null)
				if lots_v is Array:
					for raw_lot in lots_v as Array:
						if raw_lot is Dictionary and str((raw_lot as Dictionary).get("status", "pending")) == "pending":
							var it_v: Variant = items_tbl.get(str((raw_lot as Dictionary).get("item_id", "")), null)
							if it_v is Dictionary and str((it_v as Dictionary).get("kind", "")) == "artifact":
								return true
	return false


func _pass_world_only_season() -> Dictionary:
	var out: Dictionary = {"news": [], "year_rolled": false, "auctions_resolved": {}}
	if db == null or gd == null:
		return out
	# 1. Pre-advance: auto-resolve already-open auctions strictly before season += 1.
	if db.count(WorldEconomy.TABLE) > 0 and db.count(_MarketAuctions.TABLE) > 0:
		out["auctions_resolved"] = _MarketAuctions.auto_resolve_open_auctions(
			gd, db, MoneyLedger.new(db, null), null, season_index(), seed_value, builds
		)
	if step_hook.is_valid(): step_hook.call("S0_auctions", db, rng, {"year": year, "season": season, "season_index": season_index(), "world_only": true})
	# 2. Rollover & world housekeeping (NEVER calls _yearly() or player-anchored _pass_season() hooks).
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	season += 1
	if season >= spy:
		season = 0
		year += 1
		out["year_rolled"] = true
	var s_idx: int = season_index()
	if db.count("event_flags") > 0: _EventStore.expire_flags(db, s_idx)
	if event_engine != null:
		event_engine.end_of_season_cleanup(year, season)
	# 3. Ratings & World Tick (every-season _roll_ratings -> ticker.tick -> par manuals -> pavilion leaks -> _start_ratings).
	_roll_ratings()
	if step_hook.is_valid(): step_hook.call("S0_pre_tick", db, rng, {"year": year, "season": season, "season_index": s_idx, "year_rolled": bool(out["year_rolled"]), "world_only": true})
	if ticker != null:
		ticker.player = null
		ticker.past_ties = past_ties
		out["news"] = ticker.tick(rng, year, season, step_hook)
	if market != null:
		var par_news: Array = market.check_par_manuals_season(year, season, "", "")
		if not par_news.is_empty():
			(out["news"] as Array).append_array(par_news)
		if db.has_record("world", _MarketPavilion.LEAK_WORLD_RECORD):
			var leak_news: Array = _MarketPavilion.tick_manual_leaks(gd, db, year, season, seed_value)
			if not leak_news.is_empty():
				(out["news"] as Array).append_array(leak_news)
	_start_ratings()
	_bump_state_revision()
	return out


func _is_in_watchlist_npcs(st: Dictionary, pid: String) -> bool:
	if pid == "":
		return false
	for raw_e in Array(st.get("watchlist_npcs", [])):
		if raw_e is Dictionary and str((raw_e as Dictionary).get("pid", "")) == pid:
			return true
		if raw_e is String and str(raw_e) == pid:
			return true
	return false


func _remove_from_watchlist_npcs(st: Dictionary, pid: String) -> bool:
	var kept: Array = []
	var removed: bool = false
	for raw_e in Array(st.get("watchlist_npcs", [])):
		var e_pid: String = str((raw_e as Dictionary).get("pid", "")) if raw_e is Dictionary else str(raw_e)
		if e_pid == pid:
			removed = true
		else:
			kept.append(raw_e)
	st["watchlist_npcs"] = kept
	var kept_spot: Array = []
	for raw_s in Array(st.get("spotlight_npcs", [])):
		if str(raw_s) != pid:
			kept_spot.append(raw_s)
	st["spotlight_npcs"] = kept_spot
	return removed


func _is_in_memorials(st: Dictionary, pid: String) -> bool:
	if pid == "":
		return false
	for raw_m in Array(st.get("memorials", [])):
		if raw_m is Dictionary and str((raw_m as Dictionary).get("pid", "")) == pid:
			return true
		if raw_m is String and str(raw_m) == pid:
			return true
	return false


func _migrate_watched_npc_to_memorial(
	st: Dictionary, pid: String, abs_s: int, star_level: int = 2
) -> Dictionary:
	_remove_from_watchlist_npcs(st, pid)
	var memorials: Array = st.get("memorials", []) as Array
	for raw_m in memorials:
		if raw_m is Dictionary and str((raw_m as Dictionary).get("pid", "")) == pid:
			db.set_person_flag_raw(pid, "observer_watched", true)
			return raw_m as Dictionary
	var prec: Dictionary = _table_rec_readonly("people", pid)
	var d_year: int = int(prec.get("death_year", prec.get("died_year", year)))
	var d_season: int = int(prec.get("death_season", prec.get("died_season", season)))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var d_abs_s: int = abs_s if (d_year == year and d_season == season) else (d_year * spy + d_season)
	var mem: Dictionary = {
		"pid": pid,
		"name": str(prec.get("name", pid)),
		"death_year": d_year,
		"death_season": d_season,
		"death_abs_season": d_abs_s,
		"death_cause": str(prec.get("death_cause", "")),
		"realm_index": int(prec.get("realm_index", 0)),
		"sect_id": str(prec.get("sect_id", "")),
		"star_level": clampi(star_level, 1, 2),
	}
	memorials.append(mem)
	db.set_person_flag_raw(pid, "observer_watched", true)
	var mem_cap: int = _observer_cap("memorials", 64)
	while memorials.size() > mem_cap:
		var evicted: Variant = memorials.pop_front()
		var ev_pid: String = str((evicted as Dictionary).get("pid", "")) if evicted is Dictionary else str(evicted)
		if ev_pid != "" and not _is_in_watchlist_npcs(st, ev_pid) and not _is_in_memorials(st, ev_pid):
			db.set_person_flag_raw(ev_pid, "observer_watched", false)
	st["memorials"] = memorials
	return mem


## Picks a deterministic living successor for an expired auto-assigned watched slot without touching RNG or sim state (`ADR-0002`).
## Priority: dead record `heir_id` -> top living disciple -> living rival -> living dao_lu/kin -> highest-realm same-sect member.
func _pick_auto_watch_successor(dead_pid: String, dead_rec: Dictionary, st_mut: Dictionary) -> String:
	if db == null or dead_pid == "":
		return ""
	var blocked: Dictionary = {dead_pid: true}
	for raw_w in Array(st_mut.get("watchlist_npcs", [])):
		var wp: String = str((raw_w as Dictionary).get("pid", "")) if raw_w is Dictionary else str(raw_w)
		if wp != "":
			blocked[wp] = true
	for raw_m in Array(st_mut.get("memorials", [])):
		var mp: String = str((raw_m as Dictionary).get("pid", "")) if raw_m is Dictionary else str(raw_m)
		if mp != "":
			blocked[mp] = true
	var people_view: Dictionary = db.table_view("people")
	var is_eligible := func(cid: String) -> bool:
		if cid == "" or blocked.has(cid):
			return false
		var cv: Variant = people_view.get(cid, null)
		if not (cv is Dictionary):
			return false
		var cd: Dictionary = cv as Dictionary
		return (
			bool(cd.get("alive", false))
			and not bool(cd.get("is_beast", false))
			and not bool(cd.get("is_player", false))
		)
	var better := func(cid: String, best_id: String) -> bool:
		if best_id == "":
			return true
		var c: Dictionary = people_view[cid] as Dictionary
		var b: Dictionary = people_view[best_id] as Dictionary
		var cr: int = int(c.get("realm_index", 0))
		var br: int = int(b.get("realm_index", 0))
		if cr != br:
			return cr > br
		var cp: float = float(c.get("power", 0.0))
		var bp: float = float(b.get("power", 0.0))
		if not is_equal_approx(cp, bp):
			return cp > bp
		return cid < best_id

	# Tier 1: explicit heir_id on the deceased record.
	var explicit_heir: String = str(dead_rec.get("heir_id", "")).strip_edges()
	if is_eligible.call(explicit_heir):
		return explicit_heir

	# Tiers 2-4: scan direct ties deterministically (top disciple -> rival -> dao_lu / kin).
	var best_disciple: String = ""
	var best_rival: String = ""
	var best_family: String = ""
	for raw_t in db.ties_of_any(dead_pid):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		var oid: String = tb if ta == dead_pid else (ta if tb == dead_pid else "")
		if not is_eligible.call(oid):
			continue
		var pin_v: Variant = td.get("pin", null)
		var pin_d: Dictionary = pin_v as Dictionary if pin_v is Dictionary else {}
		var su_do_master: String = str(pin_d.get("su_do", ""))
		if su_do_master == dead_pid and oid != dead_pid:
			if better.call(oid, best_disciple):
				best_disciple = oid
		if (
			pin_d.has("rival")
			or pin_d.has("nemesis")
			or pin_d.has("grudge")
			or str(td.get("kind", "")) in ["rival", "nemesis", "grudge"]
		):
			if better.call(oid, best_rival):
				best_rival = oid
		if pin_d.has("dao_lu") or pin_d.has("kin"):
			if better.call(oid, best_family):
				best_family = oid
	if best_disciple == "":
		for raw_kd in people_view.keys():
			var cid_d: String = str(raw_kd)
			if not is_eligible.call(cid_d):
				continue
			if str((people_view[cid_d] as Dictionary).get("master_id", "")).strip_edges() == dead_pid and better.call(cid_d, best_disciple):
				best_disciple = cid_d
	if best_disciple != "":
		return best_disciple
	if best_rival != "":
		return best_rival
	if best_family != "":
		return best_family

	# Tier 5: living same-sect highest-realm member so auto-assigned cohort stays populated across centuries.
	var dead_sect: String = str(dead_rec.get("sect_id", "")).strip_edges()
	var best_sect: String = ""
	if dead_sect != "":
		for raw_k in people_view.keys():
			var cid_s: String = str(raw_k)
			if not is_eligible.call(cid_s):
				continue
			var cd_s: Dictionary = people_view[cid_s] as Dictionary
			if str(cd_s.get("sect_id", "")).strip_edges() == dead_sect and better.call(cid_s, best_sect):
				best_sect = cid_s
	return best_sect


## Action. Pins or unpins an NPC (`cap 32`, `star_level 1|2`, non-perturbing `WorldDB.set_person_flag_raw`),
## Sect (`cap 8`), Arc (`cap 16`), Spotlight (`cap 4`), or Memorial (`cap 64` FIFO) entry.
## When [param is_auto] is `true` for an NPC, the slot is tracked in `observer_watch_auto_ids` so death
## automatically hands that slot to a living heir, top disciple, or rival (user-pinned slots are never replaced).
func observer_set_watch(
	kind: String, entity_id: String, watched: bool, star_level: int = 2, is_auto: bool = false
) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var norm_kind: String = kind.strip_edges().to_lower()
	var eid: String = entity_id.strip_edges()
	if eid == "":
		return _fail("Entity id is required.", "invalid_entity_id")
	var st: Dictionary = _ensure_observer_state()
	var routed_from: String = ""
	match norm_kind:
		"npc":
			var eff_star: int = clampi(star_level, 1, 2)
			var w_npcs: Array = st.get("watchlist_npcs", []) as Array
			var auto_ids: Array = Array(st.get("observer_watch_auto_ids", [])).duplicate()
			if watched:
				var prec_n: Dictionary = _table_rec_readonly("people", eid)
				if prec_n.is_empty():
					return _fail("Cultivator '%s' not found." % eid, "not_found")
				if not bool(prec_n.get("alive", true)):
					# Route already-dead NPC cleanly into memorials so it never enters active watchlist_npcs.
					auto_ids.erase(eid)
					st["observer_watch_auto_ids"] = auto_ids
					_migrate_watched_npc_to_memorial(st, eid, season_index(), eff_star)
					routed_from = "npc"
					norm_kind = "memorial"
				else:
					var found_idx: int = -1
					for i in w_npcs.size():
						var raw_e: Variant = w_npcs[i]
						var ep: String = str((raw_e as Dictionary).get("pid", "")) if raw_e is Dictionary else str(raw_e)
						if ep == eid:
							found_idx = i
							break
					if found_idx >= 0:
						w_npcs[found_idx] = {"pid": eid, "star": eff_star, "star_level": eff_star}
					else:
						var cap_n: int = _observer_cap("watchlist_npcs", 32)
						if w_npcs.size() >= cap_n:
							return _fail("NPC watchlist is full (%d/%d)." % [w_npcs.size(), cap_n], "watchlist_full")
						w_npcs.append({"pid": eid, "star": eff_star, "star_level": eff_star})
					if is_auto:
						if not auto_ids.has(eid):
							auto_ids.append(eid)
					else:
						auto_ids.erase(eid)
					st["watchlist_npcs"] = w_npcs
					st["observer_watch_auto_ids"] = auto_ids
					db.set_person_flag_raw(eid, "observer_watched", true)
			else:
				_remove_from_watchlist_npcs(st, eid)
				auto_ids.erase(eid)
				st["observer_watch_auto_ids"] = auto_ids
				if not _is_in_memorials(st, eid):
					db.set_person_flag_raw(eid, "observer_watched", false)
		"memorial":
			if watched:
				var prec_m: Dictionary = _table_rec_readonly("people", eid)
				if prec_m.is_empty():
					return _fail("Cultivator '%s' not found." % eid, "not_found")
				if bool(prec_m.get("alive", true)):
					return _fail(
						"Cultivator '%s' is still alive." % eid,
						"npc_still_alive",
						{"error": "npc_still_alive"}
					)
				_migrate_watched_npc_to_memorial(st, eid, season_index(), clampi(star_level, 1, 2))
			else:
				var kept_m: Array = []
				for raw_m in Array(st.get("memorials", [])):
					var mp: String = str((raw_m as Dictionary).get("pid", "")) if raw_m is Dictionary else str(raw_m)
					if mp != eid:
						kept_m.append(raw_m)
				st["memorials"] = kept_m
				if not _is_in_watchlist_npcs(st, eid):
					db.set_person_flag_raw(eid, "observer_watched", false)
		"sect":
			var w_sects: Array = st.get("watchlist_sects", []) as Array
			if watched:
				if not db.has_record("sects", eid):
					return _fail("Sect '%s' not found." % eid, "not_found")
				if not w_sects.has(eid):
					var cap_s: int = _observer_cap("watchlist_sects", 8)
					if w_sects.size() >= cap_s:
						return _fail("Sect watchlist is full (%d/%d)." % [w_sects.size(), cap_s], "watchlist_full")
					w_sects.append(eid)
			else:
				w_sects.erase(eid)
			st["watchlist_sects"] = w_sects
		"arc":
			var w_arcs: Array = st.get("watchlist_arcs", []) as Array
			if watched:
				if not w_arcs.has(eid):
					var cap_a: int = _observer_cap("watchlist_arcs", 16)
					if w_arcs.size() >= cap_a:
						return _fail("Arc watchlist is full (%d/%d)." % [w_arcs.size(), cap_a], "watchlist_full")
					w_arcs.append(eid)
			else:
				w_arcs.erase(eid)
			st["watchlist_arcs"] = w_arcs
		"spotlight":
			var spots: Array = st.get("spotlight_npcs", []) as Array
			if watched:
				if not db.has_record("people", eid):
					return _fail("Cultivator '%s' not found." % eid, "not_found")
				if not spots.has(eid):
					var cap_sp: int = _observer_cap("spotlight_npcs", 4)
					if spots.size() >= cap_sp:
						return _fail("Spotlight strip is full (%d/%d)." % [spots.size(), cap_sp], "spotlight_full")
					spots.append(eid)
			else:
				spots.erase(eid)
			st["spotlight_npcs"] = spots
		_:
			return _fail("Unrecognized watch kind '%s'." % kind, "invalid_watch_kind")
	db.put("world", st)
	_bump_state_revision()
	var res_watch := {
		"ok": true,
		"kind": norm_kind,
		"entity_id": eid,
		"watched": watched,
		"star_level": clampi(star_level, 1, 2),
		"lines": [],
	}
	if routed_from != "":
		res_watch["routed_from"] = routed_from
	return res_watch


## Appends a pre-settlement spectator fight replay descriptor to `w_observer_state.replay_descriptors`
## (bounded by `caps.replay_ring`, default 32 FIFO). Internal helper; never draws from `rng`.
func record_spectator_replay(desc: Dictionary) -> void:
	if db == null or desc.is_empty():
		return
	var st: Dictionary = _ensure_observer_state()
	var ring: Array = st.get("replay_descriptors", []) as Array
	ring.append(desc.duplicate(true))
	var cap_r: int = _observer_cap("replay_ring", 32)
	while ring.size() > cap_r:
		ring.pop_front()
	st["replay_descriptors"] = ring
	db.put("world", st)


## Action. Pins or unpins a spectator fight replay (`pinned_replays`, max 8 exempt from 32-entry ring eviction).
func observer_pin_replay(replay_id: String, pinned: bool) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	var rid: String = replay_id.strip_edges()
	if rid == "":
		return _fail("Replay id is required.", "invalid_replay_id")
	var st: Dictionary = _ensure_observer_state()
	var pinned_arr: Array = st.get("pinned_replays", []) as Array
	if pinned:
		for raw_p in pinned_arr:
			if raw_p is Dictionary and str((raw_p as Dictionary).get("replay_id", "")) == rid:
				return {
					"ok": true,
					"replay_id": rid,
					"pinned": true,
					"already_pinned": true,
					"pinned_count": pinned_arr.size(),
					"lines": [],
				}
		var found: Dictionary = {}
		for raw_d in Array(st.get("replay_descriptors", [])):
			if raw_d is Dictionary and str((raw_d as Dictionary).get("replay_id", "")) == rid:
				found = (raw_d as Dictionary).duplicate(true)
				break
		if found.is_empty():
			return _fail("Replay '%s' not found." % rid, "replay_not_found")
		var pin_cap: int = _observer_cap("pinned_replays", 8)
		if pinned_arr.size() >= pin_cap:
			return _fail("Pinned replays limit reached (%d/%d)." % [pinned_arr.size(), pin_cap], "pinned_replays_full")
		pinned_arr.append(found)
		st["pinned_replays"] = pinned_arr
	else:
		var kept: Array = []
		for raw_p in pinned_arr:
			if not (raw_p is Dictionary) or str((raw_p as Dictionary).get("replay_id", "")) != rid:
				kept.append(raw_p)
		st["pinned_replays"] = kept
	db.put("world", st)
	_bump_state_revision()
	return {
		"ok": true,
		"replay_id": rid,
		"pinned": pinned,
		"pinned_count": (st["pinned_replays"] as Array).size(),
		"lines": [],
	}


func _effective_auto_pause_prefs(raw_prefs: Dictionary) -> Dictionary:
	var out: Dictionary = FRONTEND_AUTO_PAUSE_DEFAULTS.duplicate(true)
	var preset_name: String = str(raw_prefs.get("preset", "story"))
	if not FRONTEND_AUTO_PAUSE_PRESETS.has(preset_name):
		preset_name = "story"
	out["preset"] = preset_name
	if preset_name == "quiet":
		out["era_shift"] = true
		out["great_power_shift"] = false
		out["watched_betrayal"] = false
		out["watched_milestone"] = false
	if gd != null and preset_name != "custom":
		var presets_v: Variant = gd.observer_mode().get("presets", null)
		if presets_v is Dictionary and (presets_v as Dictionary).has(preset_name):
			var pmap: Dictionary = Dictionary((presets_v as Dictionary)[preset_name])
			for tk in FRONTEND_AUTO_PAUSE_TRIGGER_KEYS:
				if pmap.has(tk) and pmap[tk] is bool:
					out[tk] = bool(pmap[tk])
	for tk in FRONTEND_AUTO_PAUSE_TRIGGER_KEYS:
		if raw_prefs.has(tk) and raw_prefs[tk] is bool:
			out[tk] = bool(raw_prefs[tk])
	if raw_prefs.has("spoiler_safe_duels") and raw_prefs["spoiler_safe_duels"] is bool:
		out["spoiler_safe_duels"] = bool(raw_prefs["spoiler_safe_duels"])
	return out


func _table_rec_readonly(table: String, rec_id: String) -> Dictionary:
	if db == null or rec_id == "":
		return {}
	var rec_v: Variant = db.table_view(table).get(rec_id, null)
	return rec_v as Dictionary if rec_v is Dictionary else {}


static func _has_world_eras_payload(data: Dictionary) -> bool:
	var we_v: Variant = data.get("world_eras", null)
	if we_v is Array:
		return not (we_v as Array).is_empty()
	if we_v is Dictionary:
		var we_d: Dictionary = we_v as Dictionary
		for wk in we_d:
			var wval: Variant = we_d[wk]
			if wval is int and int(wval) > 0:
				return true
			if wval is float and float(wval) > 0.0:
				return true
			if wval is String and not str(wval).strip_edges().is_empty():
				return true
			if wval is bool and bool(wval):
				return true
			if wval is Array and not (wval as Array).is_empty():
				return true
			if wval is Dictionary and not (wval as Dictionary).is_empty():
				return true
	return false


func _extract_event_realm_index(ev: Dictionary) -> int:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
	var r1: Variant = data.get("realm_index", null)
	if typeof(r1) in [TYPE_INT, TYPE_FLOAT]:
		return int(r1)
	var refs_v: Variant = data.get("refs", null)
	if refs_v is Dictionary:
		var r2: Variant = (refs_v as Dictionary).get("realm_index", null)
		if typeof(r2) in [TYPE_INT, TYPE_FLOAT]:
			return int(r2)
	var tp_v: Variant = data.get("text_params", null)
	if tp_v is Dictionary:
		var r3: Variant = (tp_v as Dictionary).get("realm_index", null)
		if typeof(r3) in [TYPE_INT, TYPE_FLOAT]:
			return int(r3)
	var ppl: Array = Array(ev.get("people", []))
	if not ppl.is_empty() and db != null:
		var p0: String = str(ppl[0])
		if p0 != "":
			var prec: Dictionary = _table_rec_readonly("people", p0)
			if not prec.is_empty() and prec.has("realm_index"):
				return int(prec.get("realm_index", -1))
	return -1


func _event_matches_auto_pause(
	ev: Dictionary,
	cat: Dictionary,
	watched_npcs_star: Dictionary,
	watched_sects: Dictionary,
	watched_arcs: Dictionary
) -> Dictionary:
	var tkey_v: Variant = cat.get("key", "")
	var tkey: String = tkey_v as String if tkey_v is String else str(tkey_v)
	var ev_type_v: Variant = ev.get("type", "")
	var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
	var types_v: Variant = cat.get("event_types", null)
	var has_type: bool = types_v is Array and (types_v as Array).has(ev_type)
	var data_v: Variant = ev.get("data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	if not has_type:
		var is_era_scripted: bool = tkey == "world_era_change" and _has_world_eras_payload(data)
		var is_arc_lethal_death: bool = (
			tkey == "watched_npc_death"
			and (ev_type == "arc_duel" or ev_type == "arc_climax")
			and bool(data.get("lethal", false))
		)
		var is_arc_climax_duel: bool = (
			tkey == "watched_npc_duel"
			and ev_type == "arc_climax"
			and (
				bool(data.get("has_duel", false))
				or bool(data.get("duel", false))
				or str(data.get("winner", data.get("winner_id", ""))) != ""
			)
		)
		if not is_era_scripted and not is_arc_lethal_death and not is_arc_climax_duel:
			return {}
	var refs_v: Variant = data.get("refs", null)
	var refs: Dictionary = refs_v as Dictionary if refs_v is Dictionary else {}
	var ppl_v: Variant = ev.get("people", null)
	var ppl: Array = ppl_v as Array if ppl_v is Array else []

	match tkey:
		"watched_npc_death":
			# Deceased-actor filter (ADR-0017 Decision 3.4 Row 1): never fire when watched NPC wins a lethal duel.
			if ev_type in ["tick_duel_kill", "arc_duel", "arc_climax"]:
				var loser_id: String = str(refs.get("b", data.get("loser", data.get("loser_id", ""))))
				if loser_id == "" and ev_type == "tick_duel_kill" and ppl.size() >= 2:
					loser_id = str(ppl[1])
				if loser_id == "":
					for raw_p in ppl:
						var p_cand: String = str(raw_p)
						var rec_c: Dictionary = _table_rec_readonly("people", p_cand)
						if not rec_c.is_empty() and not bool(rec_c.get("alive", true)):
							loser_id = p_cand
							break
				if loser_id == "" or int(watched_npcs_star.get(loser_id, 0)) < 2:
					return {}
				var lrec: Dictionary = _table_rec_readonly("people", loser_id)
				if lrec.is_empty() or bool(lrec.get("alive", true)):
					return {}
				return {"matched": true, "person_id": loser_id}
			var cand_pids: Array = []
			for raw_p in ppl:
				cand_pids.append(str(raw_p))
			for rk in ["a", "b"]:
				var rv: String = str(refs.get(rk, ""))
				if rv != "" and not cand_pids.has(rv):
					cand_pids.append(rv)
			for dk in ["person_id", "pid", "victim_id", "dead_id"]:
				var dv: String = str(data.get(dk, ""))
				if dv != "" and not cand_pids.has(dv):
					cand_pids.append(dv)
			for pid in cand_pids:
				if int(watched_npcs_star.get(pid, 0)) < 2:
					continue
				var prec: Dictionary = _table_rec_readonly("people", pid)
				if not prec.is_empty() and not bool(prec.get("alive", true)):
					return {"matched": true, "person_id": pid}
			return {}
		"watched_npc_duel":
			if ev_type == "cast_life":
				var cat_s: String = str(data.get("category", ""))
				var out_s: String = str(data.get("outcome", "")).to_lower()
				if (
					cat_s != "war"
					and not out_s.contains("duel")
					and not bool(data.get("duel", false))
					and str(data.get("replay_id", "")) == ""
				):
					return {}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid}
			return {}
		"world_realm_ascension_hoa_than_plus":
			if ev_type == "player_ascended":
				return {"matched": true}
			if ev_type == "divine_intervention" and str(data.get("op", "")) != "advance_realm":
				return {}
			var min_r: int = int(cat.get("min_realm_index", 4))
			if _extract_event_realm_index(ev) >= min_r:
				return {"matched": true}
			return {}
		"watched_sect_war_or_treaty":
			for sid in _event_sect_ids(ppl, refs, data, false):
				if watched_sects.has(sid):
					return {"matched": true, "sect_id": sid}
			return {}
		"watched_sect_succession_or_rebellion":
			for sid in _event_sect_ids(ppl, refs, data, true):
				if watched_sects.has(sid):
					return {"matched": true, "sect_id": sid}
			return {}
		"world_catastrophe_or_cycle":
			if ev_type == "divine_intervention" and str(data.get("op", "")) != "trigger_world_cycle":
				return {}
			return {"matched": true}
		"watched_betrayal":
			if ev_type == "tie_end":
				var b_reason: String = str(data.get("reason", data.get("end_reason", ""))).strip_edges().to_lower()
				var b_tkey: String = str(data.get("text_key", "")).strip_edges().to_lower()
				var is_betray_end: bool = (
					b_reason in ["betrayed", "betrayal"]
					or bool(data.get("betrayed", false))
					or b_tkey.ends_with(".betrayed")
					or b_tkey.ends_with(".betrayal")
				)
				if not is_betray_end:
					return {}
			elif ev_type in ["arc_climax", "arc_resolved"]:
				var arc_fam_b: String = str(data.get("family", data.get("arc_family", ""))).strip_edges().to_lower()
				if arc_fam_b != "mentor_betrayal" and not bool(data.get("betrayal", false)):
					return {}
			elif ev_type == "npc_agency":
				var prose_v: Variant = data.get("prose", null)
				var prose_d: Dictionary = prose_v as Dictionary if prose_v is Dictionary else {}
				var comp_id: String = str(prose_d.get("comp_id", "")).strip_edges().to_lower()
				var slots_v: Variant = prose_d.get("slots", null)
				var slots_d: Dictionary = slots_v as Dictionary if slots_v is Dictionary else {}
				var b_out: String = str(slots_d.get("outcome", data.get("outcome", ""))).strip_edges().to_lower()
				var b_kind: String = str(data.get("kind", "")).strip_edges().to_lower()
				var is_coloc_betrayal: bool = (
					(comp_id == "coloc_betrayal" and b_out == "betrayal")
					or (b_kind == "coloc_betrayal" and (b_out == "" or b_out == "betrayal"))
				)
				if not is_coloc_betrayal:
					return {}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid}
			return {}
		"watched_milestone":
			var ms_out: String = str(data.get("outcome", data.get("reason", ""))).strip_edges().to_lower()
			if ms_out in ["aborted", "cancelled", "canceled"]:
				return {}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid}
			return {}
		"watched_npc_arc_climax":
			var aid: String = str(data.get("arc_id", ""))
			if aid != "" and watched_arcs.has(aid):
				return {"matched": true, "arc_id": aid}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid, "arc_id": aid}
			return {}
		"watched_npc_realm_breakthrough":
			if ev_type == "divine_intervention" and str(data.get("op", "")) != "advance_realm":
				return {}
			var min_r8: int = int(cat.get("min_realm_index", 1))
			if _extract_event_realm_index(ev) < min_r8:
				return {}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid}
			return {}
		"watched_npc_major_bond":
			if ev_type == "tie_end":
				var te_reason: String = str(data.get("reason", data.get("end_reason", ""))).strip_edges().to_lower()
				var te_tkey: String = str(data.get("text_key", "")).strip_edges().to_lower()
				if (
					te_reason in ["faded", "timeout", "decay", "decayed", "evicted"]
					or te_tkey.ends_with(".faded")
					or te_tkey.ends_with(".timeout")
				):
					return {}
			if ev_type == "tie_formed":
				var tk_s: String = str(data.get("tie_kind", ""))
				if not (tk_s in ["dao_lu", "ket_nghia", "su_do", "feud"]):
					return {}
			for pid in _event_person_ids(ppl, refs, data):
				if int(watched_npcs_star.get(pid, 0)) >= 2:
					return {"matched": true, "person_id": pid}
			return {}
		"watched_arc_stage_advance":
			var aid10: String = str(data.get("arc_id", ""))
			if aid10 != "" and watched_arcs.has(aid10):
				return {"matched": true, "arc_id": aid10}
			return {}
		"world_artifact_forged_or_claimed":
			return {"matched": true}
		"world_era_change":
			return {"matched": true}
		"era_shift":
			return {"matched": true}
		"great_power_shift":
			var gp_kind: String = str(data.get("kind", data.get("shift_kind", ""))).strip_edges().to_lower()
			if gp_kind == "":
				var prose_v: Variant = data.get("prose", null)
				if prose_v is Dictionary and (prose_v as Dictionary).get("slots") is Dictionary:
					gp_kind = str(((prose_v as Dictionary)["slots"] as Dictionary).get("kind", "")).strip_edges().to_lower()
			var gp_triggers: bool = (
				bool(data.get("is_major", false))
				or bool(data.get("is_hegemon_change", false))
				or gp_kind in ["hegemon_changed", "hegemon_change", "sect_shattered", "sect_schism"]
			)
			if not gp_triggers:
				return {}
			var gp_sid: String = str(data.get("sect_id", refs.get("s1", "")))
			return {"matched": true, "sect_id": gp_sid}
		_:
			return {}


func _event_person_ids(ppl: Array, refs: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for raw_p in ppl:
		var ps: String = str(raw_p)
		if ps != "" and not seen.has(ps):
			seen[ps] = true
			out.append(ps)
	for rk in ["a", "b"]:
		var rv: String = str(refs.get(rk, ""))
		if rv != "" and not seen.has(rv):
			seen[rv] = true
			out.append(rv)
	for dk in ["person_id", "pid", "a_id", "b_id", "betrayer", "betrayed", "victim_id", "actor_id", "target_id"]:
		var dv: String = str(data.get(dk, ""))
		if dv != "" and not seen.has(dv):
			seen[dv] = true
			out.append(dv)
	var ppl_tbl: Dictionary = db.table_view("people") if db != null else {}
	for dk2 in ["a", "b", "lead_a", "lead_b", "survivor", "fallen"]:
		var dv2: String = str(data.get(dk2, ""))
		if dv2 != "" and not seen.has(dv2) and (db == null or ppl_tbl.has(dv2)):
			seen[dv2] = true
			out.append(dv2)
	return out


func _event_sect_ids(ppl: Array, refs: Dictionary, data: Dictionary, include_person_sects: bool) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for dk in ["sect_id", "a_sid", "b_sid", "vassal_sid", "lord_sid", "attacker_id", "defender_id"]:
		var dv: String = str(data.get(dk, ""))
		if dv != "" and not seen.has(dv):
			seen[dv] = true
			out.append(dv)
	for rk in ["s1", "s2", "a", "b"]:
		var rv: String = str(refs.get(rk, ""))
		if rv != "" and not seen.has(rv) and db != null and db.table_of(rv) == "sects":
			seen[rv] = true
			out.append(rv)
	for raw_p in ppl:
		var ps: String = str(raw_p)
		if ps == "":
			continue
		if db != null and db.table_of(ps) == "sects":
			if not seen.has(ps):
				seen[ps] = true
				out.append(ps)
		elif include_person_sects and db != null and db.table_of(ps) == "people":
			var prec: Dictionary = _table_rec_readonly("people", ps)
			var psid: String = str(prec.get("sect_id", ""))
			if psid != "" and not seen.has(psid):
				seen[psid] = true
				out.append(psid)
	return out


func _event_place_ids(ev: Dictionary, refs: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for raw_pl in Array(ev.get("places", [])):
		var pls: String = str(raw_pl).strip_edges()
		if pls != "" and not seen.has(pls):
			seen[pls] = true
			out.append(pls)
	for pk in ["place_id", "location_id", "target_place_id"]:
		var pv: String = str(ev.get(pk, data.get(pk, ""))).strip_edges()
		if pv != "" and not seen.has(pv):
			seen[pv] = true
			out.append(pv)
	for rk in ["place", "place_id", "l", "l1", "l2"]:
		var rv: String = str(refs.get(rk, "")).strip_edges()
		if rv != "" and not seen.has(rv) and db != null and db.table_of(rv) == "places":
			seen[rv] = true
			out.append(rv)
	return out


static func _polish_observer_headline_tokens(text: String, is_vi: bool) -> String:
	var out: String = text
	if not out.contains("_"):
		return out
	const KNOWN_PARENS := {
		"(partner_died)": ["(partner passed away)", "(đối phương qua đời)"],
		"(old_age)": ["(old age)", "(tuổi già)"],
		"(tribulation_death)": ["(heavenly tribulation)", "(thiên kiếp)"],
		"(duel_kill)": ["(slain in duel)", "(tử chiến)"],
	}
	for k in KNOWN_PARENS:
		if out.contains(k):
			var pair: Array = KNOWN_PARENS[k]
			out = out.replace(k, str(pair[1] if is_vi else pair[0]))
	if out.contains("(") and out.contains("_"):
		var re := RegEx.new()
		if re.compile("\\(([a-z0-9]+(?:_[a-z0-9]+)+)\\)") == OK:
			var matches: Array[RegExMatch] = re.search_all(out)
			for i in range(matches.size() - 1, -1, -1):
				var mm: RegExMatch = matches[i]
				var raw_tok: String = mm.get_string(1)
				var pretty: String = raw_tok.replace("_", " ")
				out = out.substr(0, mm.get_start(1)) + pretty + out.substr(mm.get_end(1))
	return out


func _format_observer_event_headline(ev: Dictionary, tkey: String, m: Dictionary) -> String:
	var ev_type: String = str(ev.get("type", "")).strip_edges()
	var ev_data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
	var ev_refs: Dictionary = Dictionary(ev_data.get("refs", {})) if ev_data.get("refs", null) is Dictionary else {}
	var ev_ppl: Array = Array(ev.get("people", []))
	var l_prov: Object = _active_l10n_provider()
	var is_vi: bool = false
	if l_prov != null and l_prov.has_method(&"active_locale"):
		is_vi = str(l_prov.call(&"active_locale")).to_lower().begins_with("vi")
	if l_prov != null and l_prov.has_method(&"render_chronicle"):
		var rendered: String = str(l_prov.call(&"render_chronicle", ev)).strip_edges()
		if rendered != "" and not rendered.begins_with("[MISSING:"):
			return _polish_observer_headline_tokens(rendered, is_vi)
	var direct_txt: String = str(ev.get("text", "")).strip_edges()
	if direct_txt != "":
		return _polish_observer_headline_tokens(direct_txt, is_vi)
	var data_txt: String = str(ev_data.get("text_en" if not is_vi else "text_vi", ev_data.get("text", ""))).strip_edges()
	if data_txt != "":
		return _polish_observer_headline_tokens(data_txt, is_vi)

	# Resolve entity names strictly read-only (zero WorldDB writes, zero RNG draws).
	var pnames: Array[String] = []
	var seen_p: Dictionary = {}
	var pid_list: Array = _event_person_ids(ev_ppl, ev_refs, ev_data)
	var m_pid: String = str(m.get("person_id", "")).strip_edges()
	if m_pid != "" and not pid_list.has(m_pid):
		pid_list.push_front(m_pid)
	for raw_pid in pid_list:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "" or seen_p.has(pid):
			continue
		seen_p[pid] = true
		var prec: Dictionary = _table_rec_readonly("people", pid)
		var pnm: String = str(prec.get("name", "")).strip_edges()
		if pnm != "":
			pnames.append(pnm)

	var snames: Array[String] = []
	var seen_s: Dictionary = {}
	var sid_list: Array = _event_sect_ids(ev_ppl, ev_refs, ev_data, false)
	var m_sid: String = str(m.get("sect_id", "")).strip_edges()
	if m_sid != "" and not sid_list.has(m_sid):
		sid_list.push_front(m_sid)
	for raw_sid in sid_list:
		var sid: String = str(raw_sid).strip_edges()
		if sid == "" or seen_s.has(sid):
			continue
		seen_s[sid] = true
		var srec: Dictionary = _table_rec_readonly("sects", sid)
		var snm: String = str(srec.get("name", "")).strip_edges()
		if snm != "":
			snames.append(snm)

	var pl0: String = ""
	for raw_pl in _event_place_ids(ev, ev_refs, ev_data):
		var plid: String = str(raw_pl).strip_edges()
		if plid == "":
			continue
		var plrec: Dictionary = _table_rec_readonly("places", plid)
		var plnm: String = str(plrec.get("name", "")).strip_edges()
		if plnm != "":
			pl0 = plnm
			break

	var p0: String = pnames[0] if pnames.size() >= 1 else ""
	var p1: String = pnames[1] if pnames.size() >= 2 else ""
	var s0: String = snames[0] if snames.size() >= 1 else ""
	var s1: String = snames[1] if snames.size() >= 2 else ""
	var at_place: String = ((" tại " + pl0) if is_vi else (" at " + pl0)) if pl0 != "" else ""

	match ev_type:
		"tie_formed", "tick_npc_marriage", "dao_lu", "cast_courtship", "tie_end":
			var tk: String = str(ev_data.get("tie_kind", "dao_lu" if ev_type in ["tick_npc_marriage", "dao_lu"] else "")).strip_edges()
			if ev_type == "tie_end":
				if p0 != "" and p1 != "":
					return (
						("%s và %s cắt đứt duyên phận" % [p0, p1])
						if is_vi
						else ("%s and %s severed their bond" % [p0, p1])
					)
				if p0 != "":
					return ("%s cắt đứt nhân duyên" % p0) if is_vi else ("%s severed a major bond" % p0)
			else:
				var bond_en: String = "formed a major bond"
				var bond_vi: String = "kết nên nhân duyên"
				match tk:
					"dao_lu":
						bond_en = "became Dao Companions"
						bond_vi = "kết làm đạo lữ"
					"ket_nghia":
						bond_en = "swore a sworn-kin bond"
						bond_vi = "kết nghĩa kim lan"
					"su_do":
						bond_en = "forged a master–disciple bond"
						bond_vi = "kết duyên sư đồ"
					"feud":
						bond_en = "ignited a blood feud"
						bond_vi = "kết thành huyết thù"
					"rival":
						bond_en = "became sworn rivals"
						bond_vi = "trở thành kình địch"
					"friend", "companion":
						bond_en = "formed a close bond"
						bond_vi = "kết giao bằng hữu"
				var bp: String = bond_vi if is_vi else bond_en
				if p0 != "" and p1 != "":
					return (
						("%s và %s %s%s" % [p0, p1, bp, at_place])
						if is_vi
						else ("%s and %s %s%s" % [p0, p1, bp, at_place])
					)
				if p0 != "":
					return "%s %s%s" % [p0, bp, at_place]
		"tick_breakthrough", "realm_breakthrough", "breakthrough", "tribulation_breakthrough", "player_ascended":
			var r_idx: int = _extract_event_realm_index(ev)
			var r_lbl: String = gd.realm_label(r_idx, int(ev_data.get("stage", 0))) if (gd != null and r_idx >= 0) else ""
			if p0 != "" and r_lbl != "":
				return (
					("%s đột phá lên %s" % [p0, r_lbl])
					if is_vi
					else ("%s broke through to %s" % [p0, r_lbl])
				)
			if p0 != "":
				return ("%s đột phá cảnh giới" % p0) if is_vi else ("%s achieved a realm breakthrough" % p0)
			if r_lbl != "":
				return ("Đột phá cảnh giới %s" % r_lbl) if is_vi else ("Realm breakthrough to %s" % r_lbl)
		"tick_duel", "tick_duel_kill", "duel", "forced_duel", "coloc_duel", "arc_duel":
			if p0 != "" and p1 != "":
				return (
					("%s giao đấu với %s%s" % [p0, p1, at_place])
					if is_vi
					else ("%s clashed with %s%s" % [p0, p1, at_place])
				)
			if p0 != "":
				return (
					("%s tham gia quyết đấu%s" % [p0, at_place])
					if is_vi
					else ("%s fought a duel%s" % [p0, at_place])
				)
		"tick_death", "divine_death", "tribulation_death", "npc_agency_death", "war_death":
			var cause_s: String = str(ev_data.get("death_cause", ev_data.get("cause", ""))).strip_edges().replace("_", " ")
			if p0 != "":
				var tail: String = (" (%s)" % cause_s) if cause_s != "" else ""
				return ("%s đã ngã xuống%s" % [p0, tail]) if is_vi else ("%s fell%s" % [p0, tail])
		"sect_war", "sect_war_started", "war":
			if s0 != "" and s1 != "":
				return (
					("%s khai chiến với %s" % [s0, s1])
					if is_vi
					else ("%s and %s went to war" % [s0, s1])
				)
			if s0 != "":
				return ("%s bùng nổ tông chiến" % s0) if is_vi else ("%s entered a sect war" % s0)
		"sect_war_won", "sect_war_failed", "sect_war_ended":
			if s0 != "" and s1 != "":
				return (
					("Chiến tranh giữa %s và %s kết thúc" % [s0, s1])
					if is_vi
					else ("War between %s and %s concluded" % [s0, s1])
				)
			if s0 != "":
				return ("Tông chiến của %s đã khép lại" % s0) if is_vi else ("%s concluded a sect war" % s0)
		"sect_truce", "sect_truce_brokered", "sect_pact", "sect_pact_envoy_sealed", "sect_treaty_signed":
			if s0 != "" and s1 != "":
				return (
					("%s và %s ký kết minh ước" % [s0, s1])
					if is_vi
					else ("%s and %s sealed a treaty" % [s0, s1])
				)
			if s0 != "":
				return ("%s ký kết hiệp ước tông môn" % s0) if is_vi else ("%s sealed a sect accord" % s0)
		"sect_feud":
			if s0 != "" and s1 != "":
				return (
					("%s và %s kết thành tông thù" % [s0, s1])
					if is_vi
					else ("%s and %s declared a sect feud" % [s0, s1])
				)
		"tick_succession", "sect_head_ascended", "sect_succession":
			if p0 != "" and s0 != "":
				return (
					("%s kế vị chưởng môn %s" % [p0, s0])
					if is_vi
					else ("%s ascended as leader of %s" % [p0, s0])
				)
			if s0 != "":
				return ("%s thay đổi chưởng môn" % s0) if is_vi else ("Leadership succession in %s" % s0)
		"vassal_rebellion", "rebellion_crushed", "vassal_new_lord", "vassal_splinter_switch", "vassal_splinter_independent", "sect_fallen", "sect_founded", "sect_founded_new":
			var kind_lbl: String = ev_type.replace("_", " ").capitalize()
			if s0 != "" and s1 != "":
				return "%s · %s (%s)" % [s0, s1, kind_lbl]
			if s0 != "":
				return "%s — %s" % [s0, kind_lbl]
		"artifact_forged", "artifact_claimed", "artifact_looted", "artifact_transferred":
			var it_nm: String = str(ev_data.get("item_name", ev_data.get("name", ""))).strip_edges()
			var verb_en: String = ev_type.trim_prefix("artifact_")
			if p0 != "" and it_nm != "":
				return "%s %s %s" % [p0, verb_en, it_nm]
			if it_nm != "":
				return "%s (%s)" % [it_nm, verb_en.capitalize()]
		"arc_climax", "arc_resolved", "arc_fallback_resolved", "arc_stage_advance":
			var arc_nm: String = str(ev_data.get("arc_title", ev_data.get("title", ""))).strip_edges()
			if arc_nm != "" and p0 != "":
				return "%s · %s" % [p0, arc_nm]
			if arc_nm != "":
				return arc_nm
		"era_dao_congress", "era_apex_cultivator", "era_spirit_vein_surge", "era_frontier_omen", "dynamic_era_shift":
			if ProseComposer.has_composer_payload(ev):
				var comp_era: String = ProseComposer.compose_event(null, ev, db, "vi" if is_vi else "en")
				if not comp_era.is_empty():
					return comp_era
			var era_nm: String = str(ev_data.get("era_name", ev_data.get("title", ev_data.get("archetype_id", "")))).strip_edges()
			if era_nm != "":
				return ("Kỷ nguyên mới: %s" % era_nm) if is_vi else ("New era began: %s" % era_nm)
		"betrayal", "tie_betrayal", "npc_betrayal", "mentor_betrayal":
			if p0 != "" and p1 != "":
				return (
					("%s phản bội %s%s" % [p0, p1, at_place])
					if is_vi
					else ("%s betrayed %s%s" % [p0, p1, at_place])
				)
			if p0 != "":
				return (
					("%s vướng vào biến cố phản bội%s" % [p0, at_place])
					if is_vi
					else ("%s suffered a betrayal%s" % [p0, at_place])
				)
		"milestone_outcome", "milestone_completed", "milestone_climax", "npc_milestone_completed", "npc_milestone_outcome":
			if ProseComposer.has_composer_payload(ev):
				var comp_ms: String = ProseComposer.compose_event(null, ev, db, "vi" if is_vi else "en")
				if not comp_ms.is_empty():
					return comp_ms
			var ms_lbl: String = str(ev_data.get("milestone_title", ev_data.get("title", ev_data.get("kind", "")))).strip_edges().replace("_", " ")
			if p0 != "" and ms_lbl != "":
				return (
					("%s hoàn thành hoài bão: %s" % [p0, ms_lbl])
					if is_vi
					else ("%s completed milestone: %s" % [p0, ms_lbl])
				)
			if p0 != "":
				return (
					("%s hoàn thành hoài bão lớn" % p0)
					if is_vi
					else ("%s completed a major milestone" % p0)
				)
		"great_power_shift":
			if ProseComposer.has_composer_payload(ev):
				var comp_gp: String = ProseComposer.compose_event(null, ev, db, "vi" if is_vi else "en")
				if not comp_gp.is_empty():
					return comp_gp
			if s0 != "":
				return ("Biến động Đại Thế Lực: %s" % s0) if is_vi else ("Great Power shift: %s" % s0)
			return "Biến động Đại Thế Lực" if is_vi else "Great Power shift"

	var subj: String = p0 if p0 != "" else (s0 if s0 != "" else pl0)
	var ev_lbl: String = ev_type.replace("_", " ").capitalize() if ev_type != "" else tkey.replace("_", " ").capitalize()
	if subj != "" and ev_lbl != "":
		return "%s — %s" % [subj, ev_lbl]
	return ev_lbl if ev_lbl != "" else "World event"


static func _recap_category_for_trigger(tkey: String, cat: Dictionary = {}) -> String:
	var raw_cat: String = str(cat.get("category", "")).strip_edges()
	if raw_cat != "":
		return raw_cat
	match tkey:
		"watched_npc_death", "watched_npc_duel", "watched_betrayal", "watched_milestone", "watched_npc_realm_breakthrough", "watched_npc_major_bond":
			return "npc"
		"watched_sect_war_or_treaty", "watched_sect_succession_or_rebellion":
			return "sect"
		"watched_npc_arc_climax", "watched_arc_stage_advance":
			return "arc"
		"run_until_target_reached":
			return "clock"
		_:
			return "world"


func _auto_pause_catalog() -> Array:
	if gd != null:
		var cat_v: Variant = gd.observer_mode().get("auto_pause_catalog", null)
		if cat_v is Array and not (cat_v as Array).is_empty():
			return cat_v as Array
	# Fallback catalog mirroring assets/data/observer_mode.json for minimal test fixtures.
	return [
		{"key": "watched_npc_death", "priority": 1, "event_types": ["tick_death", "tick_duel_kill", "divine_death", "tribulation_death", "npc_agency_death", "arc_duel", "arc_climax"]},
		{"key": "watched_npc_duel", "priority": 2, "event_types": ["tick_duel", "tick_duel_kill", "duel", "cast_life", "forced_duel", "coloc_duel", "arc_duel", "arc_climax"]},
		{"key": "world_realm_ascension_hoa_than_plus", "priority": 3, "min_realm_index": 4, "event_types": ["tick_breakthrough", "realm_breakthrough", "breakthrough", "player_ascended", "tribulation_breakthrough", "divine_intervention"]},
		{"key": "watched_sect_war_or_treaty", "priority": 4, "event_types": ["sect_war", "war", "sect_war_won", "sect_war_failed", "sect_truce", "sect_truce_brokered", "sect_pact", "sect_pact_envoy_sealed", "sect_feud", "sect_war_ended", "sect_treaty_signed"]},
		{"key": "watched_sect_succession_or_rebellion", "priority": 5, "event_types": ["tick_succession", "sect_head_ascended", "vassal_rebellion", "rebellion_crushed", "vassal_new_lord", "vassal_splinter_switch", "vassal_splinter_independent", "sect_fallen", "sect_founded_new", "sect_founded", "sect_succession"]},
		{"key": "world_catastrophe_or_cycle", "priority": 6, "event_types": ["evergreen_secret_realm", "evergreen_beast_tide", "evergreen_grand_auction", "evergreen_sect_tournament", "evergreen_sect_tournament_settled", "evergreen_prodigy_wave", "crisis", "omen", "tournament", "divine_intervention"]},
		{"key": "watched_npc_arc_climax", "priority": 7, "event_types": ["arc_climax", "arc_resolved", "arc_fallback_resolved"]},
		{"key": "watched_npc_realm_breakthrough", "priority": 8, "min_realm_index": 1, "event_types": ["tick_breakthrough", "realm_breakthrough", "breakthrough", "tribulation_breakthrough", "divine_intervention"]},
		{"key": "watched_npc_major_bond", "priority": 9, "event_types": ["tick_npc_marriage", "dao_lu", "cast_courtship", "tie_end", "tie_formed"]},
		{"key": "watched_arc_stage_advance", "priority": 10, "event_types": ["arc_stage_advance"]},
		{"key": "world_artifact_forged_or_claimed", "priority": 11, "event_types": ["artifact_forged", "artifact_claimed", "artifact_looted", "artifact_transferred"]},
		{"key": "world_era_change", "priority": 12, "event_types": ["era_dao_congress", "era_apex_cultivator", "era_spirit_vein_surge", "era_frontier_omen"]},
		{"key": "run_until_target_reached", "priority": 13, "synthetic": true, "event_types": []},
		{"key": "era_shift", "priority": 14, "category": "world", "scope": "world", "default_enabled": true, "event_types": ["dynamic_era_shift"]},
		{"key": "great_power_shift", "priority": 15, "category": "world", "scope": "world", "default_enabled": true, "event_types": ["great_power_shift"]},
		{"key": "watched_betrayal", "priority": 6, "category": "npc", "scope": "npc", "default_enabled": true, "event_types": ["betrayal", "tie_betrayal", "npc_betrayal", "mentor_betrayal", "tie_end", "arc_climax", "arc_resolved", "npc_agency"]},
		{"key": "watched_milestone", "priority": 8, "category": "npc", "scope": "npc", "default_enabled": true, "event_types": ["milestone_outcome", "milestone_completed", "milestone_climax", "npc_milestone_completed", "npc_milestone_outcome"]},
	]


func _auto_pause_catalog_index() -> Dictionary:
	var raw_cat: Array = _auto_pause_catalog()
	if not _ap_cat_cache.is_empty() and is_same(_ap_cat_cache.get("_src", null), raw_cat):
		return _ap_cat_cache
	var sorted_cat: Array = raw_cat.duplicate()
	var seen_keys: Dictionary = {}
	for existing_v in sorted_cat:
		if existing_v is Dictionary:
			seen_keys[str((existing_v as Dictionary).get("key", ""))] = true
	if not seen_keys.has("era_shift"):
		sorted_cat.append({"key": "era_shift", "priority": 14, "category": "world", "scope": "world", "default_enabled": true, "event_types": ["dynamic_era_shift"]})
	if not seen_keys.has("great_power_shift"):
		sorted_cat.append({"key": "great_power_shift", "priority": 15, "category": "world", "scope": "world", "default_enabled": true, "event_types": ["great_power_shift"]})
	if not seen_keys.has("watched_betrayal"):
		sorted_cat.append({"key": "watched_betrayal", "priority": 6, "category": "npc", "scope": "npc", "default_enabled": true, "event_types": ["betrayal", "tie_betrayal", "npc_betrayal", "mentor_betrayal", "tie_end", "arc_climax", "arc_resolved", "npc_agency"]})
	if not seen_keys.has("watched_milestone"):
		sorted_cat.append({"key": "watched_milestone", "priority": 8, "category": "npc", "scope": "npc", "default_enabled": true, "event_types": ["milestone_outcome", "milestone_completed", "milestone_climax", "npc_milestone_completed", "npc_milestone_outcome"]})
	sorted_cat.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			return int((a as Dictionary).get("priority", 99)) < int((b as Dictionary).get("priority", 99))
	)
	var cat_by_key: Dictionary = {}
	var by_type: Dictionary = {}
	var era_cat: Variant = null
	for entry_v in sorted_cat:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var ck: String = str(entry.get("key", ""))
		if ck != "":
			cat_by_key[ck] = entry
		if bool(entry.get("synthetic", false)):
			continue
		if ck == "world_era_change":
			era_cat = entry
		var ev_types_v: Variant = entry.get("event_types", null)
		var seen_t: Dictionary = {}
		if ev_types_v is Array:
			for et_v in ev_types_v as Array:
				var et: String = et_v as String if et_v is String else str(et_v)
				if et != "" and not seen_t.has(et):
					seen_t[et] = true
					if not by_type.has(et):
						by_type[et] = []
					(by_type[et] as Array).append(entry)
		if ck == "watched_npc_death":
			for et_ex in ["arc_duel", "arc_climax"]:
				if not seen_t.has(et_ex):
					seen_t[et_ex] = true
					if not by_type.has(et_ex):
						by_type[et_ex] = []
					(by_type[et_ex] as Array).append(entry)
		elif ck == "watched_npc_duel":
			if not seen_t.has("arc_climax"):
				seen_t["arc_climax"] = true
				if not by_type.has("arc_climax"):
					by_type["arc_climax"] = []
				(by_type["arc_climax"] as Array).append(entry)
	_ap_cat_cache = {
		"_src": raw_cat,
		"sorted": sorted_cat,
		"by_key": cat_by_key,
		"by_type": by_type,
		"era_cat": era_cat,
	}
	return _ap_cat_cache


func _evaluate_run_until(
	run_until: Dictionary,
	season_events: Array,
	watched_npcs_star: Dictionary,
	watched_sects: Dictionary,
	watched_arcs: Dictionary,
	swept_dead_pids: Array
) -> Dictionary:
	if run_until.is_empty():
		return {"reached": false, "cap_reached": false, "kind": ""}
	var ru_kind: String = str(run_until.get("kind", "")).strip_edges().to_lower()
	if ru_kind == "":
		return {"reached": false, "cap_reached": false, "kind": ""}
	var clock_cfg: Dictionary = Dictionary(gd.observer_mode().get("clock", {})) if gd != null else {}
	var cfg_cap: int = maxi(1, int(clock_cfg.get("run_until_max_seasons", 40)))
	var max_s: int = clampi(int(run_until.get("max_seasons", cfg_cap)), 1, cfg_cap)
	var elapsed: int = int(run_until.get("seasons_elapsed", 0))
	var reached: bool = false
	var cap_reached: bool = false
	match ru_kind:
		"year_n", "target_year":
			var target_y: int = int(run_until.get("target_year", run_until.get("year", 999999)))
			reached = year >= target_y
		"next_watched_event":
			if not swept_dead_pids.is_empty():
				reached = true
			else:
				for raw_ev in season_events:
					if not (raw_ev is Dictionary):
						continue
					var ev: Dictionary = raw_ev as Dictionary
					var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
					var refs: Dictionary = Dictionary(data.get("refs", {})) if data.get("refs", null) is Dictionary else {}
					var ppl: Array = Array(ev.get("people", []))
					for pid in _event_person_ids(ppl, refs, data):
						if watched_npcs_star.has(pid):
							reached = true
							break
					if reached:
						break
					for sid in _event_sect_ids(ppl, refs, data, false):
						if watched_sects.has(sid):
							reached = true
							break
					if reached:
						break
					var aid: String = str(data.get("arc_id", ""))
					if aid != "" and watched_arcs.has(aid):
						reached = true
						break
		"next_arc_climax":
			for raw_ev in season_events:
				if raw_ev is Dictionary and str((raw_ev as Dictionary).get("type", "")) in ["arc_climax", "arc_resolved", "arc_fallback_resolved"]:
					reached = true
					break
		"npc_breakthrough_or_death", "npc_milestone_or_death":
			var target_pid: String = str(run_until.get("person_id", run_until.get("pid", "")))
			if target_pid != "":
				var prec: Dictionary = _table_rec_readonly("people", target_pid)
				if not prec.is_empty() and not bool(prec.get("alive", true)):
					reached = true
				else:
					for raw_ev in season_events:
						if not (raw_ev is Dictionary):
							continue
						var ev: Dictionary = raw_ev as Dictionary
						var et: String = str(ev.get("type", ""))
						if et in ["tick_breakthrough", "realm_breakthrough", "breakthrough", "tribulation_breakthrough"]:
							var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
							var refs: Dictionary = Dictionary(data.get("refs", {})) if data.get("refs", null) is Dictionary else {}
							if _event_person_ids(Array(ev.get("people", [])), refs, data).has(target_pid):
								reached = true
								break
		"next_era":
			for raw_ev in season_events:
				if not (raw_ev is Dictionary):
					continue
				var ev: Dictionary = raw_ev as Dictionary
				var et: String = str(ev.get("type", ""))
				var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
				if (
					et in ["era_dao_congress", "era_apex_cultivator", "era_spirit_vein_surge", "era_frontier_omen", "dynamic_era_shift"]
					or _has_world_eras_payload(data)
				):
					reached = true
					break
	var next_elapsed: int = elapsed + 1
	if not reached and next_elapsed >= max_s:
		reached = true
		cap_reached = true
	var reason_key: String = ""
	var reason_params: Dictionary = {}
	if reached:
		if cap_reached:
			reason_key = "ui.observer.run_until_cap_reached"
			reason_params = {"seasons": next_elapsed, "max_seasons": max_s, "kind": ru_kind}
		else:
			match ru_kind:
				"year_n", "target_year":
					reason_key = "ui.observer.run_until_year_reached"
					reason_params = {
						"year": int(run_until.get("target_year", run_until.get("year", year))),
						"kind": ru_kind,
					}
				"next_watched_event":
					reason_key = "ui.observer.run_until_watched_event_reached"
					reason_params = {"kind": ru_kind}
				"next_arc_climax":
					reason_key = "ui.observer.run_until_arc_climax_reached"
					reason_params = {"kind": ru_kind}
				"npc_breakthrough_or_death", "npc_milestone_or_death":
					var tpid: String = str(run_until.get("person_id", run_until.get("pid", "")))
					var tname: String = str(_table_rec_readonly("people", tpid).get("name", tpid))
					reason_key = "ui.observer.run_until_npc_milestone_reached"
					reason_params = {"person_id": tpid, "name": tname, "kind": ru_kind}
				"next_era":
					reason_key = "ui.observer.run_until_next_era_reached"
					reason_params = {"kind": ru_kind}
				_:
					reason_key = "ui.observer.run_until_target_reached"
					reason_params = {"kind": ru_kind}
	return {
		"reached": reached,
		"cap_reached": cap_reached,
		"kind": ru_kind,
		"reason_key": reason_key,
		"reason_params": reason_params,
		"seasons_elapsed": next_elapsed,
		"max_seasons": max_s,
	}


static func _is_duel_event_type(ev_type: String) -> bool:
	return ev_type in ["tick_duel", "tick_duel_kill", "duel", "forced_duel", "coloc_duel", "arc_duel"]


static func _find_spectator_replay_readonly(
	obs_raw: Dictionary, eid: String, ev_year: int, ev_season: int, ppl_ids: Array
) -> Dictionary:
	if obs_raw.is_empty():
		return {}
	var pools: Array = []
	var pinned_v: Variant = obs_raw.get("pinned_replays", null)
	if pinned_v is Array:
		pools.append(pinned_v as Array)
	var ring_v: Variant = obs_raw.get("replay_descriptors", null)
	if ring_v is Array:
		pools.append(ring_v as Array)
	if eid != "":
		for pool in pools:
			for raw_d in pool as Array:
				if raw_d is Dictionary and str((raw_d as Dictionary).get("cause_ref", "")) == eid:
					return raw_d as Dictionary
	if ppl_ids.is_empty():
		return {}
	for pool in pools:
		for raw_d in pool as Array:
			if not (raw_d is Dictionary):
				continue
			var desc: Dictionary = raw_d as Dictionary
			if int(desc.get("year", -1)) != ev_year or int(desc.get("season", -1)) != ev_season:
				continue
			var da: String = str(desc.get("a_id", "")).strip_edges()
			var db_id: String = str(desc.get("b_id", "")).strip_edges()
			if ppl_ids.size() >= 2:
				if da != "" and db_id != "" and ppl_ids.has(da) and ppl_ids.has(db_id):
					return desc
			else:
				var p0: String = str(ppl_ids[0])
				if p0 != "" and (da == p0 or db_id == p0):
					return desc
	return {}


func _collect_duel_linked_event_ids(
	season_events: Array, duel_eid: String, loser_id: String, extra_ids: Array = []
) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if loser_id != "":
		for raw_ev in season_events:
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var eid: String = str(ev.get("id", ""))
			if eid == "" or eid == duel_eid or seen.has(eid):
				continue
			var et: String = str(ev.get("type", ""))
			if not (et in ["tick_duel_kill", "npc_agency_death", "sect_succession", "tick_succession"]):
				continue
			var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
			var refs: Dictionary = Dictionary(data.get("refs", {})) if data.get("refs", null) is Dictionary else {}
			var ppl: Array = Array(ev.get("people", []))
			if _event_person_ids(ppl, refs, data).has(loser_id):
				seen[eid] = true
				out.append(eid)
	for raw_x in extra_ids:
		var xs: String = str(raw_x)
		if xs != "" and xs != duel_eid and not seen.has(xs):
			seen[xs] = true
			out.append(xs)
	return out


func _story_auto_pause_filters() -> Dictionary:
	var out := {
		"high_stakes_duels_only": true,
		"major_milestones_only": true,
		"major_catastrophes_only": true,
		"real_era_shift_only": true,
		"min_pause_gap_seasons": 4,
		"major_catastrophe_event_types": [
			"evergreen_beast_tide",
			"crisis",
			"demonic_incursion",
			"dynamic_era_shift",
			"era_shift",
			"world_era_change",
		],
		"major_milestone_kinds": [
			"forge_signature_art_or_relic",
			"found_branch_clan",
			"usurp_elder_seat",
			"avenge_fallen_kin",
		],
	}
	if gd != null:
		var sf_v: Variant = gd.observer_mode().get("story_filters", null)
		if sf_v is Dictionary:
			var sf: Dictionary = sf_v as Dictionary
			if sf.has("high_stakes_duels_only") and sf["high_stakes_duels_only"] is bool:
				out["high_stakes_duels_only"] = bool(sf["high_stakes_duels_only"])
			if sf.has("major_milestones_only") and sf["major_milestones_only"] is bool:
				out["major_milestones_only"] = bool(sf["major_milestones_only"])
			if sf.has("major_catastrophes_only") and sf["major_catastrophes_only"] is bool:
				out["major_catastrophes_only"] = bool(sf["major_catastrophes_only"])
			if sf.has("real_era_shifts_only") and sf["real_era_shifts_only"] is bool:
				out["real_era_shift_only"] = bool(sf["real_era_shifts_only"])
			elif sf.has("real_era_shift_only") and sf["real_era_shift_only"] is bool:
				out["real_era_shift_only"] = bool(sf["real_era_shift_only"])
			if sf.has("min_pause_gap_seasons") and typeof(sf["min_pause_gap_seasons"]) in [TYPE_INT, TYPE_FLOAT]:
				out["min_pause_gap_seasons"] = maxi(0, int(sf["min_pause_gap_seasons"]))
			if sf.has("watched_pacing") and sf["watched_pacing"] is Dictionary:
				out["watched_pacing"] = (sf["watched_pacing"] as Dictionary).duplicate(true)
			if sf.has("major_catastrophe_event_types") and sf["major_catastrophe_event_types"] is Array:
				out["major_catastrophe_event_types"] = Array(sf["major_catastrophe_event_types"]).duplicate()
			if sf.has("major_milestone_kinds") and sf["major_milestone_kinds"] is Array:
				out["major_milestone_kinds"] = Array(sf["major_milestone_kinds"]).duplicate()
	return out


static func _is_real_dynamic_age_shift(ev_type: String, ev_data: Dictionary) -> bool:
	if ev_type == "dynamic_era_shift":
		return true
	var new_era: String = str(ev_data.get("era_id", "")).strip_edges()
	var prev_era: String = str(ev_data.get("prev_era_id", "")).strip_edges()
	return new_era != "" and prev_era != "" and new_era != prev_era


func _is_high_stakes_story_duel(
	ev: Dictionary,
	ev_type: String,
	ev_data: Dictionary,
	ev_refs: Dictionary,
	ev_ppl: Array,
	season_events: Array,
	obs_raw: Dictionary
) -> bool:
	if ev_type in ["tick_duel_kill", "arc_duel", "arc_climax", "forced_duel"]:
		return true
	if bool(ev_data.get("lethal", false)) or bool(ev_data.get("upset", false)):
		return true
	var eid: String = str(ev.get("id", ""))
	var ev_pids: Array = _event_person_ids(ev_ppl, ev_refs, ev_data)
	var ev_y: int = int(ev.get("year", year))
	var ev_s: int = int(ev.get("season", season))
	var desc: Dictionary = _find_spectator_replay_readonly(obs_raw, eid, ev_y, ev_s, ev_pids)
	if bool(desc.get("lethal", false)):
		return true
	var fa_id: String = str(desc.get("a_id", "")).strip_edges()
	var fb_id: String = str(desc.get("b_id", "")).strip_edges()
	if fa_id == "":
		fa_id = str(ev_refs.get("a", ev_data.get("a_id", ev_data.get("a", ev_ppl[0] if ev_ppl.size() >= 1 else "")))).strip_edges()
	if fb_id == "":
		fb_id = str(ev_refs.get("b", ev_data.get("b_id", ev_data.get("b", ev_ppl[1] if ev_ppl.size() >= 2 else "")))).strip_edges()
	var winner_id: String = str(
		desc.get("winner_id", ev_refs.get("winner", ev_data.get("winner_id", ev_data.get("winner", ""))))
	).strip_edges()
	var loser_id: String = str(ev_data.get("loser_id", ev_data.get("loser", ""))).strip_edges()
	if loser_id == "" and winner_id != "":
		if winner_id == fa_id:
			loser_id = fb_id
		elif winner_id == fb_id:
			loser_id = fa_id
	if loser_id != "" and not _collect_duel_linked_event_ids(season_events, eid, loser_id).is_empty():
		return true
	if winner_id != "" and loser_id != "" and winner_id != loser_id:
		var w_rec: Dictionary = _table_rec_readonly("people", winner_id)
		var l_rec: Dictionary = _table_rec_readonly("people", loser_id)
		if not w_rec.is_empty() and not l_rec.is_empty():
			if int(w_rec.get("realm_index", 0)) < int(l_rec.get("realm_index", 0)):
				return true
	return false


static func _is_major_story_milestone(
	ev_type: String, ev_data: Dictionary, story_filters: Dictionary
) -> bool:
	var out_s: String = str(ev_data.get("outcome", "")).strip_edges().to_lower()
	if out_s in ["failed", "backfired", "aborted", "cancelled", "canceled"]:
		return false
	if ev_type == "milestone_climax":
		return true
	var kind_s: String = str(ev_data.get("kind", "")).strip_edges().to_lower()
	if kind_s == "":
		return false
	var major_kinds: Array = Array(story_filters.get("major_milestone_kinds", []))
	return major_kinds.has(kind_s)


static func _is_major_story_catastrophe(
	ev_type: String, ev_data: Dictionary, story_filters: Dictionary
) -> bool:
	var major_types: Array = Array(story_filters.get("major_catastrophe_event_types", []))
	if major_types.has(ev_type):
		return true
	if bool(ev_data.get("is_major", false)) or bool(ev_data.get("is_catastrophe", false)):
		return true
	var ckind: String = str(
		ev_data.get("cycle_id", ev_data.get("kind", ev_data.get("mode", "")))
	).strip_edges().to_lower()
	return ckind in ["beast_tide", "demonic_incursion", "catastrophe", "demon_tide", "dynamic_era_shift"]


func _collect_observer_auto_pause(
	season_events: Array,
	auto_pause_prefs: Dictionary,
	run_until: Dictionary,
	abs_s: int,
	pre_tick_alive_watched: Dictionary = {},
	watchlist_override: Dictionary = {}
) -> Dictionary:
	var eff_prefs: Dictionary = _effective_auto_pause_prefs(auto_pause_prefs)
	var is_story_preset: bool = str(eff_prefs.get("preset", "story")) == "story"
	var story_filters: Dictionary = _story_auto_pause_filters() if is_story_preset else {}
	var spoiler_safe: bool = bool(eff_prefs.get("spoiler_safe_duels", false))
	var obs_raw_v: Variant = db.table_view("world").get(OBSERVER_STATE_RECORD_ID, null) if db != null else null
	var obs_raw: Dictionary = obs_raw_v as Dictionary if obs_raw_v is Dictionary else {}
	var watch_src: Dictionary = watchlist_override if not watchlist_override.is_empty() else obs_raw
	var watched_npcs_star: Dictionary = {}
	var watchlist_snap: Array = Array(watch_src.get("watchlist_npcs", [])).duplicate(true)
	for raw_e in watchlist_snap:
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			var pid: String = str(ed.get("pid", ""))
			if pid != "":
				watched_npcs_star[pid] = int(ed.get("star_level", ed.get("star", 2)))
		elif raw_e is String and str(raw_e) != "":
			watched_npcs_star[str(raw_e)] = 2
	var death_watch_star: Dictionary = watched_npcs_star.duplicate(false)
	for raw_m in Array(watch_src.get("memorials", [])):
		if raw_m is Dictionary:
			var md: Dictionary = raw_m as Dictionary
			var mpid: String = str(md.get("pid", ""))
			if mpid != "" and not death_watch_star.has(mpid) and int(md.get("death_year", -1)) == year:
				death_watch_star[mpid] = int(md.get("star_level", 2))
	var watched_sects: Dictionary = {}
	for raw_s in Array(watch_src.get("watchlist_sects", [])):
		var ss: String = str(raw_s)
		if ss != "":
			watched_sects[ss] = true
	var watched_arcs: Dictionary = {}
	for raw_a in Array(watch_src.get("watchlist_arcs", [])):
		var aa: String = str(raw_a)
		if aa != "":
			watched_arcs[aa] = true

	var cat_idx: Dictionary = _auto_pause_catalog_index()
	var by_type_ap: Dictionary = cat_idx["by_type"] as Dictionary
	var era_cat_ap: Variant = cat_idx["era_cat"]
	var era_enabled_ap: bool = era_cat_ap is Dictionary and bool(eff_prefs.get("world_era_change", false))

	var matches: Array = []
	var seen_event_ids: Dictionary = {}
	var matched_death_pids: Dictionary = {}
	var duel_loser_by_match_idx: Dictionary = {}
	var seq: int = 0
	for raw_ev in season_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var eid_v: Variant = ev.get("id", "")
		var eid: String = eid_v as String if eid_v is String else str(eid_v)
		if eid != "" and seen_event_ids.has(eid):
			continue
		var ev_type_v: Variant = ev.get("type", "")
		var ev_type: String = ev_type_v as String if ev_type_v is String else str(ev_type_v)
		var cands_v: Variant = by_type_ap.get(ev_type, null)
		var ev_data_v: Variant = ev.get("data", null)
		var ev_data: Dictionary = ev_data_v as Dictionary if ev_data_v is Dictionary else {}
		var has_era_extra: bool = era_enabled_ap and _has_world_eras_payload(ev_data)
		if cands_v == null and not has_era_extra:
			continue
		var cands: Array = cands_v as Array if cands_v is Array else []
		if has_era_extra and not cands.has(era_cat_ap):
			cands = cands.duplicate()
			cands.append(era_cat_ap)
		var ev_refs_v: Variant = ev_data.get("refs", null)
		var ev_refs: Dictionary = ev_refs_v as Dictionary if ev_refs_v is Dictionary else {}
		var ev_ppl_v: Variant = ev.get("people", null)
		var ev_ppl: Array = ev_ppl_v as Array if ev_ppl_v is Array else []
		for raw_cat in cands:
			var cat: Dictionary = raw_cat as Dictionary
			var tkey_v: Variant = cat.get("key", "")
			var tkey: String = tkey_v as String if tkey_v is String else str(tkey_v)
			if not bool(eff_prefs.get(tkey, false)) and not preload("res://src/gameplay/session/observer_pacing_helper.gd").allows_zero_drought_catastrophe(is_story_preset, auto_pause_prefs, watched_npcs_star.size(), tkey, abs_s, _last_story_auto_pause_season, story_filters, int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200)) * maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if (gd != null and gd.registry != null and gd.registry.has_file(WorldBuilder.HISTORY_FILE)) else -1):
				continue
			# Under spoiler_safe_duels, let fatal arc_duel/arc_climax match watched_npc_duel (which
			# elevates to Priority 1 with [Spectate] replay & hides outcome) before watched_npc_death.
			if (
				spoiler_safe
				and tkey == "watched_npc_death"
				and bool(eff_prefs.get("watched_npc_duel", false))
				and ev_type in ["arc_duel", "arc_climax"]
				and (bool(ev_data.get("has_duel", false)) or bool(ev_data.get("duel", false)) or ev_type == "arc_duel")
			):
				continue
			var watch_map: Dictionary = death_watch_star if tkey == "watched_npc_death" else watched_npcs_star
			var m: Dictionary = _event_matches_auto_pause(ev, cat, watch_map, watched_sects, watched_arcs)
			if bool(m.get("matched", false)):
				if (
					is_story_preset
					and tkey == "watched_npc_duel"
					and bool(story_filters.get("high_stakes_duels_only", true))
					and not _is_high_stakes_story_duel(ev, ev_type, ev_data, ev_refs, ev_ppl, season_events, obs_raw)
				):
					continue
				if (
					is_story_preset
					and tkey == "watched_milestone"
					and bool(story_filters.get("major_milestones_only", true))
					and not _is_major_story_milestone(ev_type, ev_data, story_filters)
				):
					continue
				if (
					is_story_preset
					and tkey == "world_catastrophe_or_cycle"
					and bool(story_filters.get("major_catastrophes_only", true))
					and not _is_major_story_catastrophe(ev_type, ev_data, story_filters)
				):
					continue
				if (
					is_story_preset
					and tkey == "world_era_change"
					and bool(story_filters.get("real_era_shift_only", true))
					and not _is_real_dynamic_age_shift(ev_type, ev_data)
				):
					continue
				if eid != "":
					seen_event_ids[eid] = true
				var m_pid: String = str(m.get("person_id", ""))
				if tkey == "watched_npc_death" and m_pid != "":
					matched_death_pids[m_pid] = true
				var row: Dictionary = {
					"event_id": eid,
					"trigger_key": tkey,
					"priority": int(cat.get("priority", 99)),
					"seq": seq,
					"type": ev_type,
					"title": _format_observer_event_headline(ev, tkey, m),
					"person_id": m_pid,
					"sect_id": str(m.get("sect_id", "")),
					"arc_id": str(m.get("arc_id", "")),
					"synthetic": false,
				}
				var is_arc_climax_with_duel: bool = (
					ev_type == "arc_climax"
					and (
						bool(ev_data.get("has_duel", false))
						or bool(ev_data.get("duel", false))
						or str(ev_data.get("winner", ev_data.get("winner_id", ""))) != ""
					)
				)
				if tkey == "watched_npc_duel" or _is_duel_event_type(ev_type) or is_arc_climax_with_duel:
					var ev_pids: Array = _event_person_ids(ev_ppl, ev_refs, ev_data)
					var ev_y: int = int(ev.get("year", year))
					var ev_s: int = int(ev.get("season", season))
					var desc: Dictionary = _find_spectator_replay_readonly(obs_raw, eid, ev_y, ev_s, ev_pids)
					var fa_id: String = str(desc.get("a_id", "")).strip_edges()
					var fb_id: String = str(desc.get("b_id", "")).strip_edges()
					if fa_id == "":
						fa_id = str(ev_refs.get("a", ev_data.get("a_id", ev_data.get("a", ev_ppl[0] if ev_ppl.size() >= 1 else "")))).strip_edges()
					if fb_id == "":
						fb_id = str(ev_refs.get("b", ev_data.get("b_id", ev_data.get("b", ev_ppl[1] if ev_ppl.size() >= 2 else "")))).strip_edges()
					var pl_id: String = str(desc.get("place_id", "")).strip_edges()
					if pl_id == "":
						var pls_d: Array = _event_place_ids(ev, ev_refs, ev_data)
						if not pls_d.is_empty():
							pl_id = str(pls_d[0])
					var fa_name: String = str(_table_rec_readonly("people", fa_id).get("name", fa_id)) if fa_id != "" else ""
					var fb_name: String = str(_table_rec_readonly("people", fb_id).get("name", fb_id)) if fb_id != "" else ""
					var pl_name: String = str(_table_rec_readonly("places", pl_id).get("name", pl_id)) if pl_id != "" else ""
					var winner_id: String = str(
						desc.get("winner_id", ev_refs.get("winner", ev_data.get("winner_id", ev_data.get("winner", ""))))
					).strip_edges()
					var loser_id: String = ""
					if ev_type == "tick_duel_kill":
						loser_id = str(ev_refs.get("b", ev_data.get("loser_id", ev_data.get("loser", fb_id)))).strip_edges()
					elif str(ev_data.get("loser_id", ev_data.get("loser", ""))).strip_edges() != "":
						loser_id = str(ev_data.get("loser_id", ev_data.get("loser", ""))).strip_edges()
					elif winner_id != "":
						if winner_id == fa_id:
							loser_id = fb_id
						elif winner_id == fb_id:
							loser_id = fa_id
					var is_lethal: bool = (
						bool(desc.get("lethal", false))
						or ev_type == "tick_duel_kill"
						or bool(ev_data.get("lethal", false))
					)
					if not is_lethal and loser_id != "":
						if not _collect_duel_linked_event_ids(season_events, eid, loser_id).is_empty():
							is_lethal = true
					row["replay_id"] = str(desc.get("replay_id", ev_data.get("replay_id", ""))).strip_edges()
					row["fighter_a_name"] = fa_name
					row["fighter_b_name"] = fb_name
					row["place_name"] = pl_name
					row["lethal"] = is_lethal
					var linked_ids: Array = (
						_collect_duel_linked_event_ids(season_events, eid, loser_id)
						if (is_lethal and loser_id != "")
						else []
					)
					row["linked_event_ids"] = linked_ids
					if spoiler_safe and tkey == "watched_npc_duel" and is_lethal:
						row["priority"] = 1
						if loser_id != "":
							duel_loser_by_match_idx[matches.size()] = loser_id
				matches.append(row)
				seq += 1
				break

	# Post-tick <= 32-entry watchlist_npcs liveness sweep (ADR-0017 Decision 3.4 Row 1).
	# Skip live DB mutations when called in read-only audit mode (`watchlist_override` non-empty).
	var is_override_audit: bool = not watchlist_override.is_empty()
	var st_dirty: bool = false
	var st_mut: Dictionary = {}
	var swept_dead_pids: Array = []
	var swept_syn_id_by_pid: Dictionary = {}
	var people_view: Dictionary = db.table_view("people") if db != null else {}
	for raw_w in watchlist_snap:
		var w_pid: String = str((raw_w as Dictionary).get("pid", "")) if raw_w is Dictionary else str(raw_w)
		var w_star: int = (
			int((raw_w as Dictionary).get("star_level", (raw_w as Dictionary).get("star", 2)))
			if raw_w is Dictionary
			else 2
		)
		if w_pid == "":
			continue
		var prec_v: Variant = people_view.get(w_pid, {})
		var prec: Dictionary = prec_v as Dictionary if prec_v is Dictionary else {}
		if not prec.is_empty() and not bool(prec.get("alive", true)):
			if not is_override_audit:
				if not st_dirty:
					st_mut = _ensure_observer_state_shallow()
					st_dirty = true
				_migrate_watched_npc_to_memorial(st_mut, w_pid, abs_s, w_star)
				# Auto-refill auto-assigned watch slots on death (pure UI/watchlist update, zero sim/RNG touch per ADR-0002).
				var auto_ids_sw: Array = Array(st_mut.get("observer_watch_auto_ids", [])).duplicate()
				if auto_ids_sw.has(w_pid):
					auto_ids_sw.erase(w_pid)
					var w_list_sw: Array = Array(st_mut.get("watchlist_npcs", [])).duplicate(true)
					var cap_sw: int = _observer_cap("watchlist_npcs", 32)
					if w_list_sw.size() < cap_sw:
						var succ_pid: String = _pick_auto_watch_successor(w_pid, prec, st_mut)
						if succ_pid != "":
							w_list_sw.append({"pid": succ_pid, "star": w_star, "star_level": w_star})
							if not auto_ids_sw.has(succ_pid):
								auto_ids_sw.append(succ_pid)
							st_mut["watchlist_npcs"] = w_list_sw
							db.set_person_flag_raw(succ_pid, "observer_watched", true)
					st_mut["observer_watch_auto_ids"] = auto_ids_sw
			swept_dead_pids.append(w_pid)
			var d_year_v: Variant = prec.get("death_year", prec.get("died_year", null))
			var d_year: int = int(d_year_v) if (d_year_v is int or d_year_v is float) else year
			var d_season_v: Variant = prec.get("death_season", prec.get("died_season", null))
			var freshly_died: bool = bool(pre_tick_alive_watched.get(w_pid, false))
			var died_this_season: bool = freshly_died or (
				d_year == year
				and (d_season_v == null or int(d_season_v) == season)
			)
			if (
				died_this_season
				and w_star >= 2
				and bool(eff_prefs.get("watched_npc_death", true))
				and not matched_death_pids.has(w_pid)
			):
				matched_death_pids[w_pid] = true
				var syn_id: String = "war_death:%s:%d" % [w_pid, abs_s]
				swept_syn_id_by_pid[w_pid] = syn_id
				var d_cause: String = str(prec.get("death_cause", ""))
				matches.append(
					{
						"event_id": syn_id,
						"trigger_key": "watched_npc_death",
						"priority": 1,
						"seq": seq,
						"type": "war_death",
						"title": "%s fell (%s)" % [str(prec.get("name", w_pid)), d_cause if d_cause != "" else "war"],
						"person_id": w_pid,
						"death_cause": d_cause,
						"death_year": d_year,
						"synthetic": true,
					}
				)
				seq += 1
	if st_dirty:
		db.put("world", st_mut)

	if spoiler_safe and not duel_loser_by_match_idx.is_empty() and not swept_syn_id_by_pid.is_empty():
		for midx in duel_loser_by_match_idx:
			var lpid: String = str(duel_loser_by_match_idx[midx])
			if swept_syn_id_by_pid.has(lpid):
				var drow: Dictionary = matches[int(midx)] as Dictionary
				var lids: Array = Array(drow.get("linked_event_ids", []))
				var syn_l: String = str(swept_syn_id_by_pid[lpid])
				if not lids.has(syn_l):
					lids.append(syn_l)
					drow["linked_event_ids"] = lids

	var ru_res: Dictionary = _evaluate_run_until(
		run_until, season_events, watched_npcs_star, watched_sects, watched_arcs, swept_dead_pids
	)
	var ru_reached: bool = bool(ru_res.get("reached", false))
	var ru_cap: bool = bool(ru_res.get("cap_reached", false))
	if ru_reached and bool(eff_prefs.get("run_until_target_reached", true)):
		var ru_reason_key: String = str(ru_res.get("reason_key", "ui.observer.run_until_target_reached"))
		var ru_reason_params: Dictionary = Dictionary(ru_res.get("reason_params", {})).duplicate(true)
		matches.append(
			{
				"event_id": "run_until:%s:%d" % [str(ru_res.get("kind", "target")), abs_s],
				"trigger_key": "run_until_target_reached",
				"priority": 13,
				"seq": seq,
				"type": "run_until_target_reached",
				"title": ru_reason_key,
				"reason_key": ru_reason_key,
				"reason_params": ru_reason_params,
				"seasons_elapsed": int(ru_res.get("seasons_elapsed", 0)),
				"max_seasons": int(ru_res.get("max_seasons", 40)),
				"cap_reached": ru_cap,
				"synthetic": true,
			}
		)

	if is_story_preset and not matches.is_empty():
		matches = preload("res://src/gameplay/session/observer_pacing_helper.gd").filter_story_matches(matches, watched_npcs_star.size(), abs_s, _last_story_auto_pause_season, _last_story_trigger_pause_season, story_filters)

	# Coalesce clustered same-season watched NPC deaths into one grouped auto-pause row so a major
	# war battle never floods the banner with separate death rows for the same season.
	var death_rows: Array = []
	var non_death_rows: Array = []
	for raw_mr in matches:
		var mr: Dictionary = raw_mr as Dictionary
		if str(mr.get("trigger_key", "")) == "watched_npc_death":
			death_rows.append(mr)
		else:
			non_death_rows.append(mr)
	if death_rows.size() >= 2:
		var primary_death: Dictionary = (death_rows[0] as Dictionary).duplicate(true)
		var coal_pids: Array = []
		var coal_names: Array = []
		var coal_eids: Array = []
		var shared_cause: String = str(primary_death.get("death_cause", ""))
		for raw_dr in death_rows:
			var dr: Dictionary = raw_dr as Dictionary
			var dpid: String = str(dr.get("person_id", ""))
			if dpid != "" and not coal_pids.has(dpid):
				coal_pids.append(dpid)
			var deid: String = str(dr.get("event_id", ""))
			if deid != "" and not coal_eids.has(deid):
				coal_eids.append(deid)
			var drec: Dictionary = _table_rec_readonly("people", dpid) if dpid != "" else {}
			var dnm: String = str(drec.get("name", dpid if dpid != "" else str(dr.get("title", ""))))
			if dnm != "":
				coal_names.append(dnm)
			if shared_cause == "":
				shared_cause = str(dr.get("death_cause", ""))
		var first_nm: String = str(coal_names[0]) if not coal_names.is_empty() else str(primary_death.get("person_id", ""))
		var others_n: int = death_rows.size() - 1
		primary_death["grouped_death"] = true
		primary_death["coalesced_count"] = death_rows.size()
		primary_death["coalesced_person_ids"] = coal_pids
		primary_death["coalesced_names"] = coal_names
		primary_death["coalesced_event_ids"] = coal_eids
		primary_death["title"] = "%s and %d other watched cultivators fell (%s)" % [
			first_nm,
			others_n,
			shared_cause if shared_cause != "" else "war",
		]
		non_death_rows.append(primary_death)
		matches = non_death_rows

	matches.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: int = int(a.get("priority", 99))
			var pb: int = int(b.get("priority", 99))
			if pa != pb:
				return pa < pb
			return int(a.get("seq", 0)) < int(b.get("seq", 0))
	)
	var max_rows: int = _observer_cap("max_banner_rows", 8)
	var top_rows: Array = matches.slice(0, mini(matches.size(), max_rows))
	var overflow_rows: Array = matches.slice(mini(matches.size(), max_rows))
	var overflow_ids: Array = []
	var overflow_titles: Array = []
	for ov in overflow_rows:
		overflow_ids.append(str((ov as Dictionary).get("event_id", "")))
		overflow_titles.append(str((ov as Dictionary).get("title", "")))
	var pause_triggered: bool = not matches.is_empty()
	var pause_banner: Dictionary = {}
	if pause_triggered:
		pause_banner = {
			"kind": "observer_auto_pause",
			"year": year,
			"season": season,
			"abs_season": abs_s,
			"rows": top_rows.duplicate(true),
			"overflow_count": overflow_rows.size(),
			"overflow_ids": overflow_ids,
			"overflow_titles": overflow_titles,
			"total_matches": matches.size(),
			"spoiler_safe_duels": bool(eff_prefs.get("spoiler_safe_duels", true)),
		}
	return {
		"pause_triggered": pause_triggered,
		"pause_banner": pause_banner,
		"all_matches": matches,
		"run_until_reached": ru_reached,
		"run_until_cap_reached": ru_cap,
	}


func _make_recap_entry(
	rec_id: String,
	event_id: String,
	raw_title: String,
	trigger_key: String,
	category: String,
	priority: int,
	from_auto_pause: bool,
	ev: Dictionary,
	meta: Dictionary,
	watched_npcs_star: Dictionary,
	watched_sects: Dictionary,
	watched_arcs: Dictionary,
	seq: int
) -> Dictionary:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data", null) is Dictionary else {}
	var refs: Dictionary = Dictionary(data.get("refs", {})) if data.get("refs", null) is Dictionary else {}
	var ppl_raw: Array = Array(ev.get("people", []))
	var people_out: Array = []
	var seen_p: Dictionary = {}
	for pid in _event_person_ids(ppl_raw, refs, data):
		if (db == null or db.table_of(pid) == "people") and not seen_p.has(pid):
			seen_p[pid] = true
			people_out.append(pid)
	var meta_pid: String = str(meta.get("person_id", ""))
	if meta_pid != "" and not seen_p.has(meta_pid):
		seen_p[meta_pid] = true
		people_out.append(meta_pid)

	var sects_out: Array = _event_sect_ids(ppl_raw, refs, data, false)
	var meta_sid: String = str(meta.get("sect_id", ""))
	if meta_sid != "" and not sects_out.has(meta_sid):
		sects_out.append(meta_sid)
	if sects_out.is_empty() and meta_pid != "":
		var mprec: Dictionary = _table_rec_readonly("people", meta_pid)
		var mpsid: String = str(mprec.get("sect_id", ""))
		if mpsid != "":
			sects_out.append(mpsid)

	var places_out: Array = _event_place_ids(ev, refs, data)
	if places_out.is_empty() and meta_pid != "":
		var mprec2: Dictionary = _table_rec_readonly("people", meta_pid)
		var mploc: String = str(mprec2.get("location_id", ""))
		if mploc != "":
			places_out.append(mploc)

	var score: float = maxf(10.0, 130.0 - float(priority) * 8.0) if priority <= 12 else 20.0
	if from_auto_pause:
		score += 10.0
	var max_star: int = 0
	for pid in people_out:
		max_star = maxi(max_star, int(watched_npcs_star.get(str(pid), 0)))
	if max_star >= 2:
		score += 12.0
	elif max_star == 1:
		score += 6.0
	for sid in sects_out:
		if watched_sects.has(str(sid)):
			score += 8.0
			break
	var aid: String = str(meta.get("arc_id", data.get("arc_id", "")))
	if aid != "" and watched_arcs.has(aid):
		score += 8.0
	var r_idx: int = _extract_event_realm_index(ev) if not ev.is_empty() else -1
	if r_idx >= 4:
		score += 15.0
	elif r_idx == 3:
		score += 6.0

	var title: String = raw_title.strip_edges()
	if title == "":
		title = _format_observer_event_headline(ev, trigger_key, meta)
	if title == "":
		title = rec_id

	return {
		"id": rec_id,
		"event_id": event_id,
		"title": title,
		"category": category,
		"trigger_key": trigger_key,
		"priority": priority,
		"score": score,
		"year": int(ev.get("year", year)),
		"season": int(ev.get("season", season)),
		"people": people_out,
		"sects": sects_out,
		"places": places_out,
		"_seq": seq,
	}


func _build_observer_recap_delta(
	season_events: Array,
	news_ids: Array,
	matched_rows: Array,
	obs_snap: Dictionary,
	abs_s: int
) -> Array:
	var watched_npcs_star: Dictionary = {}
	for raw_e in Array(obs_snap.get("watchlist_npcs", [])):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			var pid: String = str(ed.get("pid", ed.get("person_id", ed.get("id", ""))))
			if pid != "":
				watched_npcs_star[pid] = int(ed.get("star_level", ed.get("star", 2)))
		elif raw_e is String and str(raw_e) != "":
			watched_npcs_star[str(raw_e)] = 2
	var watched_sects: Dictionary = {}
	for raw_s in Array(obs_snap.get("watchlist_sects", [])):
		var ss: String = str(raw_s)
		if ss != "":
			watched_sects[ss] = true
	var watched_arcs: Dictionary = {}
	for raw_a in Array(obs_snap.get("watchlist_arcs", [])):
		var aa: String = str(raw_a)
		if aa != "":
			watched_arcs[aa] = true

	var cat_idx_r: Dictionary = _auto_pause_catalog_index()
	var cat_by_key: Dictionary = cat_idx_r["by_key"] as Dictionary
	var by_type_r: Dictionary = cat_idx_r["by_type"] as Dictionary
	var era_cat_r: Variant = cat_idx_r["era_cat"]

	var event_by_id: Dictionary = {}
	for raw_ev in season_events:
		if raw_ev is Dictionary:
			var eid0: String = str((raw_ev as Dictionary).get("id", ""))
			if eid0 != "":
				event_by_id[eid0] = raw_ev as Dictionary
	var news_set: Dictionary = {}
	for raw_nid in news_ids:
		var nid: String = str(raw_nid)
		if nid != "":
			news_set[nid] = true

	var entries: Array = []
	var seen_ids: Dictionary = {}
	var seq: int = 0

	for raw_m in matched_rows:
		if not (raw_m is Dictionary):
			continue
		var row: Dictionary = raw_m as Dictionary
		var tkey: String = str(row.get("trigger_key", ""))
		if tkey == "run_until_target_reached":
			continue
		var eid: String = str(row.get("event_id", ""))
		var rec_id: String = eid if eid != "" else ("recap:%d:%d" % [abs_s, seq])
		if seen_ids.has(rec_id):
			continue
		seen_ids[rec_id] = true
		var ev: Dictionary = event_by_id.get(eid, {}) as Dictionary if event_by_id.has(eid) else {}
		var prio: int = int(row.get("priority", 99))
		var cat_dict: Dictionary = cat_by_key.get(tkey, {}) as Dictionary if cat_by_key.has(tkey) else {}
		entries.append(
			_make_recap_entry(
				rec_id,
				eid,
				str(row.get("title", "")),
				tkey,
				_recap_category_for_trigger(tkey, cat_dict),
				prio,
				true,
				ev,
				row,
				watched_npcs_star,
				watched_sects,
				watched_arcs,
				seq
			)
		)
		seq += 1

	for raw_ev in season_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var eid_v: Variant = ev.get("id", "")
		var eid: String = eid_v as String if eid_v is String else str(eid_v)
		var rec_id: String = eid if eid != "" else ("recap:%d:%d" % [abs_s, seq])
		if seen_ids.has(rec_id):
			continue
		var ev_type_r_v: Variant = ev.get("type", "")
		var ev_type_r: String = ev_type_r_v as String if ev_type_r_v is String else str(ev_type_r_v)
		var matched_cat: Dictionary = {}
		var matched_meta: Dictionary = {}
		var rcands_v: Variant = by_type_r.get(ev_type_r, null)
		var ev_data_rv: Variant = ev.get("data", null)
		var has_era_r: bool = era_cat_r is Dictionary and ev_data_rv is Dictionary and _has_world_eras_payload(ev_data_rv as Dictionary)
		if rcands_v != null or has_era_r:
			var rcands: Array = rcands_v as Array if rcands_v is Array else []
			if has_era_r and not rcands.has(era_cat_r):
				rcands = rcands.duplicate()
				rcands.append(era_cat_r)
			for raw_cat in rcands:
				var cat: Dictionary = raw_cat as Dictionary
				var m: Dictionary = _event_matches_auto_pause(ev, cat, watched_npcs_star, watched_sects, watched_arcs)
				if bool(m.get("matched", false)):
					matched_cat = cat
					matched_meta = m
					break
		if not matched_cat.is_empty():
			seen_ids[rec_id] = true
			var tkey: String = str(matched_cat.get("key", ""))
			var prio: int = int(matched_cat.get("priority", 99))
			entries.append(
				_make_recap_entry(
					rec_id,
					eid,
					str(ev.get("text", ev.get("type", ""))),
					tkey,
					_recap_category_for_trigger(tkey, matched_cat),
					prio,
					false,
					ev,
					matched_meta,
					watched_npcs_star,
					watched_sects,
					watched_arcs,
					seq
				)
			)
			seq += 1
		elif eid != "" and news_set.has(eid):
			seen_ids[rec_id] = true
			var ev_type: String = str(ev.get("type", ""))
			var fallback_cat: String = "world"
			if ev_type.begins_with("sect_") or ev_type.begins_with("vassal_") or ev_type == "war":
				fallback_cat = "sect"
			elif ev_type.begins_with("arc_"):
				fallback_cat = "arc"
			entries.append(
				_make_recap_entry(
					rec_id,
					eid,
					str(ev.get("text", ev_type)),
					"",
					fallback_cat,
					20,
					false,
					ev,
					{},
					watched_npcs_star,
					watched_sects,
					watched_arcs,
					seq
				)
			)
			seq += 1

	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(a.get("score", 0.0))
			var sb: float = float(b.get("score", 0.0))
			if sa != sb:
				return sa > sb
			var pa: int = int(a.get("priority", 99))
			var pb: int = int(b.get("priority", 99))
			if pa != pb:
				return pa < pb
			return int(a.get("_seq", 0)) < int(b.get("_seq", 0))
	)
	var per_season_cap: int = maxi(10, _observer_cap("recap_per_season_cap", 24))
	var out: Array = []
	for i in mini(entries.size(), per_season_cap):
		var clean: Dictionary = (entries[i] as Dictionary).duplicate(true)
		clean.erase("_seq")
		out.append(clean)
	return out


func _observer_person_row_readonly(pid: String, star_level: int, include_star_level: bool) -> Dictionary:
	var eff_star: int = clampi(star_level, 1, 2)
	var prec: Dictionary = _table_rec_readonly("people", pid)
	var r_idx: int = int(prec.get("realm_index", 0))
	var r_stage: int = int(prec.get("stage", 0))
	var r_lbl: String = gd.realm_label(r_idx, r_stage) if gd != null else ""
	var pl_id: String = str(prec.get("location_id", "")).strip_edges()
	var pl_rec: Dictionary = _table_rec_readonly("places", pl_id) if pl_id != "" else {}
	var pl_name: String = str(pl_rec.get("name", pl_id)) if not pl_rec.is_empty() else ""
	var s_id: String = str(prec.get("sect_id", "")).strip_edges()
	var s_rec: Dictionary = _table_rec_readonly("sects", s_id) if s_id != "" else {}
	var s_name: String = str(s_rec.get("name", "")) if not s_rec.is_empty() else ""
	var port: Dictionary = _QCommon.portrait_fields(gd, prec, s_rec) if (gd != null and not prec.is_empty()) else {}
	var row := {
		"pid": pid,
		"id": pid,
		"name": str(prec.get("name", pid)) if not prec.is_empty() else pid,
		"realm_index": r_idx,
		"realm_label": r_lbl,
		"place_id": pl_id,
		"place_name": pl_name,
		"sect_id": s_id,
		"sect_name": s_name,
		"alive": bool(prec.get("alive", false)) if not prec.is_empty() else false,
		"star": eff_star,
		"portrait": port,
	}
	if include_star_level:
		row["star_level"] = eff_star
	return row


static func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		return (v as float) != 0.0
	if v is String:
		return not (v as String).is_empty()
	if v is Array:
		return not (v as Array).is_empty()
	if v is Dictionary:
		return not (v as Dictionary).is_empty()
	return true


static func _season_events_dirty_borders(season_events: Array) -> bool:
	const BORDER_EVENT_TYPES := {
		"sect_war": true,
		"war": true,
		"sect_war_won": true,
		"sect_war_failed": true,
		"sect_war_ended": true,
		"sect_truce": true,
		"sect_truce_brokered": true,
		"sect_treaty_signed": true,
		"sect_pact": true,
		"sect_pact_envoy_sealed": true,
		"tick_succession": true,
		"sect_succession": true,
		"sect_head_ascended": true,
		"vassal_rebellion": true,
		"rebellion_crushed": true,
		"vassal_new_lord": true,
		"vassal_splinter_switch": true,
		"vassal_splinter_independent": true,
		"sect_fallen": true,
		"sect_founded": true,
		"sect_founded_new": true,
		"territory_transfer": true,
		"place_conquered": true,
		"place_captured": true,
		"sect_conquest": true,
		"border_change": true,
	}
	for raw_ev in season_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if BORDER_EVENT_TYPES.has(str(ev.get("type", ""))):
			return true
		var data_v: Variant = ev.get("data", null)
		if data_v is Dictionary:
			var data: Dictionary = data_v as Dictionary
			if _is_truthy(data.get("borders_dirty", false)):
				return true
			var tp_v: Variant = data.get("transferred_places", null)
			if tp_v is Array and not (tp_v as Array).is_empty():
				return true
	return false


func _collect_observer_world_markers_readonly(abs_s: int) -> Dictionary:
	var war_set: Dictionary = {}
	var cycle_set: Dictionary = {}
	var auction_set: Dictionary = {}
	if db != null:
		var world_tbl: Dictionary = db.table_view("world")
		var sects_tbl: Dictionary = db.table_view("sects")
		var wars_v: Variant = world_tbl.get("w_wars", null)
		if wars_v is Dictionary:
			for raw_w in Array((wars_v as Dictionary).get("wars", [])):
				if not (raw_w is Dictionary):
					continue
				var w: Dictionary = raw_w as Dictionary
				if str(w.get("status", "active")) == "ended":
					continue
				for sk in ["a", "d", "attacker_id", "defender_id"]:
					var sid: String = str(w.get(sk, "")).strip_edges()
					if sid != "" and sects_tbl.has(sid) and sects_tbl[sid] is Dictionary:
						var hq: String = str((sects_tbl[sid] as Dictionary).get("hq_place_id", "")).strip_edges()
						if hq != "":
							war_set[hq] = true
				for pk in ["place_id", "target_place_id"]:
					var pid_w: String = str(w.get(pk, "")).strip_edges()
					if pid_w != "":
						war_set[pid_w] = true
		var cyc_v: Variant = world_tbl.get("w_evergreen_cycles", null)
		if cyc_v is Dictionary:
			for raw_c in Array((cyc_v as Dictionary).get("active_cycles", [])):
				if not (raw_c is Dictionary):
					continue
				var c: Dictionary = raw_c as Dictionary
				var exp_s: int = int(c.get("expires_season", -1))
				if abs_s >= 0 and exp_s >= 0 and abs_s >= exp_s:
					continue
				var c_pid: String = str(c.get("place_id", "")).strip_edges()
				if c_pid == "":
					var c_sid: String = str(c.get("host_sect_id", c.get("sect_id", ""))).strip_edges()
					if c_sid != "" and sects_tbl.has(c_sid) and sects_tbl[c_sid] is Dictionary:
						c_pid = str((sects_tbl[c_sid] as Dictionary).get("hq_place_id", "")).strip_edges()
				if c_pid != "":
					cycle_set[c_pid] = true
		for raw_a in db.table_view(_MarketAuctions.TABLE).values():
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			if str(auc.get("status", "")) in ["announced", "open"]:
				var a_pid: String = str(auc.get("place_id", "")).strip_edges()
				if a_pid != "":
					auction_set[a_pid] = true
	var war_places: Array[String] = []
	for k in war_set.keys():
		war_places.append(str(k))
	war_places.sort()
	var cycle_places: Array[String] = []
	for k in cycle_set.keys():
		cycle_places.append(str(k))
	cycle_places.sort()
	var auction_places: Array[String] = []
	for k in auction_set.keys():
		auction_places.append(str(k))
	auction_places.sort()
	return {
		"war_places": war_places,
		"cycle_places": cycle_places,
		"auction_places": auction_places,
	}


## Action. Steps one world-only season in Observer Mode, evaluates the 13-key coalesced auto-pause
## collector, post-tick watchlist liveness sweep, and Run-Until stop predicate, returning an immutable
## ObserverFrameSnapshot (ADR-0017 Decision 3.1 & 3.4).
func observer_step(
	speed_id: String = "1x",
	auto_pause_prefs: Dictionary = {},
	run_until: Dictionary = {}
) -> Dictionary:
	if db == null:
		return _fail("No game in progress.", "no_game")
	if not is_observer_mode():
		return _fail("Observer step requires Observer Mode.", "not_observer_mode")
	var pre_tick_alive_watched: Dictionary = {}
	var obs_pre_v: Variant = db.table_view("world").get(OBSERVER_STATE_RECORD_ID, null)
	if obs_pre_v is Dictionary:
		for raw_w in Array((obs_pre_v as Dictionary).get("watchlist_npcs", [])):
			var wpid: String = str((raw_w as Dictionary).get("pid", "")) if raw_w is Dictionary else str(raw_w)
			if wpid != "":
				var pre_p: Dictionary = _table_rec_readonly("people", wpid)
				if not pre_p.is_empty() and bool(pre_p.get("alive", false)):
					pre_tick_alive_watched[wpid] = true
	var ev_next_before: int = db.next_id_of("events")
	db.set_sim_clock(year, season)
	var step_res: Dictionary = _pass_world_only_season()
	var abs_s: int = season_index()

	var ev_next_after: int = db.next_id_of("events")
	var ev_tbl: Dictionary = db.table_view("events")
	var season_events: Array = []
	var seen_eids: Dictionary = {}
	for eid_num in range(ev_next_before, ev_next_after):
		var eid: String = "e%d" % eid_num
		var ev_v: Variant = ev_tbl.get(eid, null)
		if ev_v is Dictionary:
			seen_eids[eid] = true
			season_events.append(ev_v as Dictionary)
	for raw_nid in Array(step_res.get("news", [])):
		var nid: String = str(raw_nid)
		if nid != "" and not seen_eids.has(nid):
			var ev_v2: Variant = ev_tbl.get(nid, null)
			if ev_v2 is Dictionary:
				seen_eids[nid] = true
				season_events.append(ev_v2 as Dictionary)

	var ap_res: Dictionary = _collect_observer_auto_pause(
		season_events, auto_pause_prefs, run_until, abs_s, pre_tick_alive_watched
	)
	var pause_triggered: bool = bool(ap_res.get("pause_triggered", false))
	var pause_banner: Dictionary = Dictionary(ap_res.get("pause_banner", {}))
	if pause_triggered:
		var eff_ap_step: Dictionary = _effective_auto_pause_prefs(auto_pause_prefs)
		if str(eff_ap_step.get("preset", "story")) == "story":
			var has_non_ru: bool = false
			for raw_mr in Array(ap_res.get("all_matches", [])):
				if raw_mr is Dictionary and str((raw_mr as Dictionary).get("trigger_key", "")) != "run_until_target_reached":
					has_non_ru = true
					break
			if has_non_ru:
				_last_story_auto_pause_season = abs_s
				for raw_mr2 in Array(ap_res.get("all_matches", [])):
					if raw_mr2 is Dictionary:
						var tk_r2: String = str((raw_mr2 as Dictionary).get("trigger_key", ""))
						if tk_r2 != "" and tk_r2 != "run_until_target_reached":
							_last_story_trigger_pause_season[tk_r2] = abs_s
		_emit_event("observer_auto_pause", pause_banner)

	var obs_snap: Dictionary = observer_state_summary()
	var rating_freshness: Dictionary = observer_refresh_ratings(obs_snap)
	var news_ids: Array = Array(step_res.get("news", [])).duplicate()
	var recap_delta: Array = _build_observer_recap_delta(
		season_events, news_ids, Array(ap_res.get("all_matches", [])), obs_snap, abs_s
	)

	var wl_npcs: Array = Array(obs_snap.get("watchlist_npcs", []))
	var star_by_pid: Dictionary = {}
	var watchlist_rows: Array = []
	var wl_row_by_pid: Dictionary = {}
	for raw_w in wl_npcs:
		if watchlist_rows.size() >= 32: break
		var wpid: String = str((raw_w as Dictionary).get("pid", "")) if raw_w is Dictionary else str(raw_w)
		if wpid == "": continue
		var wstar: int = clampi(int((raw_w as Dictionary).get("star_level", (raw_w as Dictionary).get("star", 2))), 1, 2) if raw_w is Dictionary else 2
		star_by_pid[wpid] = wstar
		var wrow: Dictionary = _observer_person_row_readonly(wpid, wstar, true)
		wl_row_by_pid[wpid] = wrow; watchlist_rows.append(wrow)

	var spot_src: Array = Array(obs_snap.get("spotlight_npcs", []))
	if spot_src.is_empty(): spot_src = wl_npcs
	var spotlight_rows: Array = []
	for raw_sp in spot_src:
		if spotlight_rows.size() >= 4: break
		var spid: String = str((raw_sp as Dictionary).get("pid", "")) if raw_sp is Dictionary else str(raw_sp)
		if spid == "": continue
		if wl_row_by_pid.has(spid):
			var wcopy: Dictionary = (wl_row_by_pid[spid] as Dictionary).duplicate(false)
			wcopy.erase("star_level"); spotlight_rows.append(wcopy)
		else:
			spotlight_rows.append(_observer_person_row_readonly(spid, int(star_by_pid.get(spid, 2)), false))

	var news_unread_seen: Dictionary = {}
	for raw_nid in news_ids:
		var ns: String = str(raw_nid)
		if ns != "":
			news_unread_seen[ns] = true
	for raw_ev in season_events:
		if not (raw_ev is Dictionary):
			continue
		var evd: Dictionary = raw_ev as Dictionary
		var eid_n: String = str(evd.get("id", ""))
		if eid_n == "" or news_unread_seen.has(eid_n):
			continue
		var data_n: Variant = evd.get("data", null)
		if data_n is Dictionary and (
			_is_truthy((data_n as Dictionary).get("news", false))
			or _is_truthy((data_n as Dictionary).get("newsworthy", false))
			or _is_truthy((data_n as Dictionary).get("chronicle", false))
		):
			news_unread_seen[eid_n] = true

	return {
		"ok": true,
		"speed_id": speed_id,
		"year": year,
		"season": season,
		"abs_season": abs_s,
		"clock_label": clock_label(),
		"date": {"year": year, "season": season, "abs_season": abs_s, "label": clock_label()},
		"session_mode": session_mode(),
		"playthrough_status": playthrough_status,
		"sandbox_mode": is_sandbox_mode(),
		"watchlist": {
			"npcs": wl_npcs,
			"sects": Array(obs_snap.get("watchlist_sects", [])),
			"arcs": Array(obs_snap.get("watchlist_arcs", [])),
			"spotlights": Array(obs_snap.get("spotlight_npcs", [])),
		},
		"spotlight_rows": spotlight_rows,
		"watchlist_rows": watchlist_rows,
		"borders_dirty": _season_events_dirty_borders(season_events),
		"world_markers": _collect_observer_world_markers_readonly(abs_s),
		"news_unread": news_unread_seen.size(),
		"watch_count": wl_npcs.size(),
		"memorials": Array(obs_snap.get("memorials", [])),
		"pause_triggered": pause_triggered,
		"pause_banner": pause_banner.duplicate(true),
		"recap_delta": recap_delta,
		"run_until_reached": bool(ap_res.get("run_until_reached", false)),
		"run_until_cap_reached": bool(ap_res.get("run_until_cap_reached", false)),
		"rating_freshness": rating_freshness,
		"ratings_freshness": rating_freshness,
		"news": news_ids,
		"state_revision": state_revision,
		"lines": _news_lines(news_ids),
	}


## Job. Replays a recorded spectator fight off-thread from pre-settlement builds ("authoritative" exact
## or "reenactment" k=0..31 outcome-conditioned match) with zero mutation to WorldDB or session.rng
## (ADR-0017 Decision 4.2, AC-OG-09).
func replay_spectator_fight(replay_id: String) -> Dictionary:
	var rid: String = replay_id.strip_edges()
	if db == null or gd == null or rid == "":
		return {"ok": false, "error": "replay_not_found", "replay_id": rid, "lines": ["Replay not found."]}
	var st: Dictionary = observer_state()
	var desc: Dictionary = {}
	for raw_p in Array(st.get("pinned_replays", [])):
		if raw_p is Dictionary and str((raw_p as Dictionary).get("replay_id", "")) == rid:
			desc = (raw_p as Dictionary).duplicate(true)
			break
	if desc.is_empty():
		for raw_d in Array(st.get("replay_descriptors", [])):
			if raw_d is Dictionary and str((raw_d as Dictionary).get("replay_id", "")) == rid:
				desc = (raw_d as Dictionary).duplicate(true)
				break
	if desc.is_empty():
		return {
			"ok": false,
			"error": "replay_not_found",
			"replay_id": rid,
			"lines": ["Replay '%s' is no longer available." % rid],
		}

	var replay_kind: String = str(desc.get("replay_kind", "reenactment"))
	var a_id: String = str(desc.get("a_id", ""))
	var b_id: String = str(desc.get("b_id", ""))
	var expected_winner: String = str(desc.get("winner_id", ""))
	var build_a: Dictionary = Dictionary(desc.get("build_a", {})) if desc.get("build_a", null) is Dictionary else {}
	var build_b: Dictionary = Dictionary(desc.get("build_b", {})) if desc.get("build_b", null) is Dictionary else {}
	if build_a.is_empty() or build_b.is_empty():
		return {
			"ok": false,
			"error": "invalid_replay_builds",
			"replay_id": rid,
			"lines": ["Replay '%s' is missing fighter build snapshots." % rid],
		}
	var errs_a: Array = []
	var errs_b: Array = []
	var prof_a: FighterProfile = FighterCompiler.from_build_file(build_a, gd, [], errs_a)
	var prof_b: FighterProfile = FighterCompiler.from_build_file(build_b, gd, [], errs_b)
	if prof_a == null or prof_b == null:
		return {
			"ok": false,
			"error": "invalid_replay_builds",
			"replay_id": rid,
			"errors": errs_a + errs_b,
			"lines": ["Replay '%s' failed to compile fighter snapshots." % rid],
		}

	var svc := CombatService.new(CombatConstants.from_game_data(gd))
	if replay_kind == "authoritative":
		var f_seed: int = int(desc.get("fight_seed", 0))
		var req := FightRequest.new()
		req.a = prof_a
		req.b = prof_b
		req.fight_seed = f_seed
		req.log_enabled = true
		var res: FightResult = svc.resolve(req)
		if res == null:
			return {
				"ok": false,
				"error": "combat_resolve_failed",
				"replay_id": rid,
				"errors": Array(svc.errors),
				"lines": ["Combat replay failed to resolve."],
			}
		var actual_w: String = (
			a_id
			if res.winner == FightResult.Winner.A
			else (b_id if res.winner == FightResult.Winner.B else "")
		)
		return {
			"ok": true,
			"replay_id": rid,
			"replay_kind": "authoritative",
			"matched": expected_winner == "" or actual_w == expected_winner,
			"fallback": false,
			"seed_used": f_seed,
			"a_id": a_id,
			"b_id": b_id,
			"winner_id": actual_w,
			"expected_winner_id": expected_winner,
			"lethal": bool(desc.get("lethal", false)),
			"result": res,
			"log_count": res.log_rows.size(),
			"descriptor": desc,
			"lines": [],
		}

	# Outcome-conditioned "reenactment" over k = 0..31 using RngUtils.stable_hash("observer_reenact:<id>:<k>").
	var max_k: int = _observer_cap("replay_seed_search_max", 32)
	for k in range(max_k):
		var cand_seed: int = int(RngUtils.stable_hash("observer_reenact:%s:%d" % [rid, k]))
		var req_s := FightRequest.new()
		req_s.a = prof_a
		req_s.b = prof_b
		req_s.fight_seed = cand_seed
		req_s.log_enabled = false
		var res_s: FightResult = svc.resolve(req_s)
		if res_s == null:
			continue
		var w_s: String = (
			a_id
			if res_s.winner == FightResult.Winner.A
			else (b_id if res_s.winner == FightResult.Winner.B else "")
		)
		if expected_winner == "" or w_s == expected_winner:
			var req_log := FightRequest.new()
			req_log.a = prof_a
			req_log.b = prof_b
			req_log.fight_seed = cand_seed
			req_log.log_enabled = true
			var res_log: FightResult = svc.resolve(req_log)
			return {
				"ok": true,
				"replay_id": rid,
				"replay_kind": "reenactment",
				"matched": true,
				"fallback": false,
				"seed_used": cand_seed,
				"search_k": k,
				"a_id": a_id,
				"b_id": b_id,
				"winner_id": w_s,
				"expected_winner_id": expected_winner,
				"lethal": bool(desc.get("lethal", false)),
				"result": res_log if res_log != null else res_s,
				"log_count": res_log.log_rows.size() if res_log != null else 0,
				"descriptor": desc,
				"lines": [],
			}

	# Deterministic summary-card fallback when all 32 reenactment seeds diverge from recorded history.
	return {
		"ok": true,
		"replay_id": rid,
		"replay_kind": "reenactment",
		"matched": false,
		"fallback": true,
		"fallback_label": "Reenactment",
		"seed_used": 0,
		"search_k": max_k,
		"a_id": a_id,
		"b_id": b_id,
		"winner_id": expected_winner,
		"expected_winner_id": expected_winner,
		"lethal": bool(desc.get("lethal", false)),
		"chance": float(desc.get("chance", 0.5)),
		"roll": float(desc.get("roll", 0.5)),
		"result": null,
		"log_count": 0,
		"descriptor": desc,
		"lines": [],
	}
