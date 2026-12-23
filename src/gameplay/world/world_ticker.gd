class_name WorldTicker
extends RefCounted
## The seasonal living-world tick: NPCs age, cultivate, break through, die of old age and fight.
## Canonical ADR-0014 S1-S11 step order on the single caller thread.

const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")
const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")
const _ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")
const _CastLifeEngine = preload("res://src/gameplay/world/cast_life_engine.gd")
const _EvergreenWorldCycles = preload("res://src/gameplay/world/evergreen_world_cycles.gd")
const _NpcAgencyEngine = preload("res://src/gameplay/world/npc_agency_engine.gd")
const _DynamicAges = preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const _Demographics = preload("res://src/gameplay/world/world_ticker_demographics.gd")
const _S2 = preload("res://src/gameplay/world/world_ticker_s2.gd")
const _Pruning = preload("res://src/gameplay/world/world_ticker_pruning.gd")
const _AgencyGuards = preload("res://src/gameplay/world/npc_agency_guards.gd")
const _EMPTY_DICT := {}
## Post-1349 deterministic Living Era Chronicle parameters (FP-73a).
const LIVING_ERA_START_YEAR := 1350
const LIVING_ERA_MIN_GAP := 25
const LIVING_ERA_MAX_GAP := 35
const LIVING_ERA_STATE_ID := "w_living_eras"
## Valid `world:w_npc_arcs.actor_claims` reservation owners (`ADR-0017` Decision 5.1 & 6.1).
const ACTOR_CLAIM_OWNERS: Dictionary = {
	"cast_life": true,
	"scripted": true,
	"evergreen": true,
	"arc": true,
}

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _demographics: _Demographics
var _s2: _S2
## Live player Character wired by GameSession so MoneyLedger can route player inheritance cleanly.
var player: Character = null:
	set(v):
		player = v
		if _demographics != null:
			_demographics.player = v
## Power Rankings (rule 11): when set and enabled, a duel uses Ratings instead of power.
var ratings: RatingService:
	set(v):
		ratings = v
		if _demographics != null:
			_demographics.ratings = v
var event_engine: _EventEngine:
	set(v):
		event_engine = v
		if event_engine != null and _db != null and _gd != null:
			_warm_event_engine_caches()
## The last season's money flows by kind (WorldMoney.season), for the harness and the economy probe.
var last_money: Dictionary = {}
## Optional per-step timing sink (Dictionary of step_key -> microseconds).
var profile_us: Variant = null
## Optional Array to record the exact step execution order (populated only when non-null).
var trace_steps: Variant = null
## Optional per-step observer Callable(step_name, db, rng, ctx); inert when invalid.
var step_hook: Callable = Callable()
## Number of old non-news events pruned during the most recent Spring S11 pass.
var last_pruned_events: int = 0
## Number of dead strangers compacted to minimal stubs during the most recent Spring S11 pass.
var last_compacted_people: int = 0
## Number of settled/cancelled historical auctions pruned during the most recent Spring S11 pass.
var last_pruned_auctions: int = 0
## Optional Rule 19 exemption list mirroring GameSession.past_ties.
var past_ties: Array = []
## Optional Rule 19 exemption set of protected person ids.
var protected_person_ids: Dictionary = {}
## Tick-owned `actor_claims` reservation context prepared before S8 for S8 / S8.3 engines (`ADR-0017`).
var _tick_claims_ctx: Dictionary = {}
## Last `S8.3` agency timing breakdown (`{eval_ms, travel_ms, coloc_ms, arcs_ms, total_s8_3_ms}`).
var last_s8_3_timing: Dictionary = {"eval_ms": 0.0, "travel_ms": 0.0, "coloc_ms": 0.0, "arcs_ms": 0.0, "total_s8_3_ms": 0.0}

var _geo_db_id: int = -1
var _geo_n_places: int = -1
var _geo_n_sects: int = -1
var _geo_n_regions: int = -1
var _geo_place_region: Dictionary = {}
var _geo_sect_ids := PackedStringArray()
var _geo_sid_to_idx: Dictionary = {}
var _geo_reg_ids := PackedStringArray()
var _geo_rid_to_idx: Dictionary = {}
var _geo_place_ridx: Dictionary = {}
## Cached per-WorldDB settled-place distribution for intake weighting.
static var _settled_cache: Dictionary = _Demographics.settled_cache
## Per-WorldDB Spring S11 exact watch-only retained dead/event sets (transient, never persisted).
static var _s11_watch_retained_by_db: Dictionary = {}


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_settled_cache.erase(db_id)
	_s11_watch_retained_by_db.erase(db_id)
	_CastLifeEngine.evict_db_cache(db_id)
	_NpcAgencyEngine.evict_db_cache(db_id)
	NpcMilestones.evict_db_cache(db_id)
	DaoLineages.evict_db_cache(db_id)


## Invalidates the cached settled-place distribution for [param db] (e.g. when a place is revealed).
static func invalidate_settled_cache(db: WorldDB) -> void:
	if db != null:
		_settled_cache.erase(db.get_instance_id())


## Returns the tick-owned `actor_claims` reservation context prepared before S8 (`ADR-0017` Decision 5.1).
func tick_claims_ctx() -> Dictionary:
	return _tick_claims_ctx


## Ensures `world:w_npc_arcs` exists in [param db] with canonical ADR-0017 schema and returns it.
static func ensure_npc_arcs(db: WorldDB) -> Dictionary:
	if db == null:
		return WorldDB.default_npc_arcs_record()
	return db.ensure_npc_arcs()


## Removes expired (`until_season < abs_season`), malformed, missing, dead (`not alive`), or
## player (`is_player == true`) entries from `world:w_npc_arcs.actor_claims` without flushing
## deferred People Sim ages. Runs strictly first before S8 / S8.3 reservations. Returns count removed.
static func cleanup_stale_actor_claims(db: WorldDB, abs_season: int) -> int:
	if db == null:
		return 0
	var arcs_rec: Dictionary = ensure_npc_arcs(db)
	var claims_v: Variant = arcs_rec.get("actor_claims", null)
	if not (claims_v is Dictionary) or (claims_v as Dictionary).is_empty():
		return 0
	var claims: Dictionary = claims_v as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	var to_remove: Array = []
	for raw_pid in claims.keys():
		var pid: String = str(raw_pid)
		var entry_v: Variant = claims[raw_pid]
		if pid == "" or not (entry_v is Dictionary):
			to_remove.append(raw_pid)
			continue
		var entry: Dictionary = entry_v as Dictionary
		var until_s: int = int(entry.get("until_season", -1))
		var owner_s: String = str(entry.get("owner", ""))
		var ref_s: String = str(entry.get("ref_id", "")).strip_edges()
		if until_s < abs_season or not ACTOR_CLAIM_OWNERS.has(owner_s) or ref_s == "":
			to_remove.append(raw_pid)
			continue
		var prec_v: Variant = people_tbl.get(pid, null)
		if not (prec_v is Dictionary):
			to_remove.append(raw_pid)
			continue
		var prec: Dictionary = prec_v as Dictionary
		if not bool(prec.get("alive", true)) or bool(prec.get("is_player", false)):
			to_remove.append(raw_pid)
	if to_remove.is_empty():
		return 0
	for rk in to_remove:
		claims.erase(rk)
	arcs_rec["actor_claims"] = claims
	db.put("world", arcs_rec)
	return to_remove.size()


## Returns `true` when [param pid] holds an active (`until_season >= abs_season`) valid claim in
## `world:w_npc_arcs.actor_claims` belonging to a living non-player actor, optionally ignoring
## claims owned by [param ignore_owner] (and matching [param ignore_ref] when non-empty).
static func is_actor_claimed(
	db: WorldDB, pid: String, abs_season: int, ignore_owner: String = "", ignore_ref: String = ""
) -> bool:
	if db == null or pid == "":
		return false
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return false
	var claims_v: Variant = (arcs_v as Dictionary).get("actor_claims", null)
	if not (claims_v is Dictionary) or not (claims_v as Dictionary).has(pid):
		return false
	var entry_v: Variant = (claims_v as Dictionary).get(pid, null)
	if not (entry_v is Dictionary):
		return false
	var entry: Dictionary = entry_v as Dictionary
	if int(entry.get("until_season", -1)) < abs_season:
		return false
	var cur_owner: String = str(entry.get("owner", ""))
	var cur_ref: String = str(entry.get("ref_id", "")).strip_edges()
	if not ACTOR_CLAIM_OWNERS.has(cur_owner) or cur_ref == "":
		return false
	var prec_v: Variant = db.table_view("people").get(pid, null)
	if not (prec_v is Dictionary):
		return false
	var prec: Dictionary = prec_v as Dictionary
	if not bool(prec.get("alive", true)) or bool(prec.get("is_player", false)):
		return false
	if ignore_owner != "" and cur_owner == ignore_owner:
		if ignore_ref == "" or cur_ref == ignore_ref:
			return false
	return true


## Atomically reserves every actor in [param pids] under `([param owner], [param ref_id])` until
## [param until_season] (inclusive). If any actor is missing, dead, `is_player == true`, or
## actively claimed by another `(owner, ref_id)` with `until_season >= abs_season`, reserves ZERO
## actors and returns `false`.
static func try_claim_actors(
	db: WorldDB, pids: Array, owner: String, ref_id: String, until_season: int, abs_season: int
) -> bool:
	if db == null or pids.is_empty() or not ACTOR_CLAIM_OWNERS.has(owner):
		return false
	var clean_ref: String = ref_id.strip_edges()
	if clean_ref == "" or until_season < abs_season:
		return false
	var unique_pids: Array[String] = []
	var seen: Dictionary = {}
	for raw_pid in pids:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "":
			return false
		if not seen.has(pid):
			seen[pid] = true
			unique_pids.append(pid)
	var people_tbl: Dictionary = db.table_view("people")
	for pid in unique_pids:
		var prec_v: Variant = people_tbl.get(pid, null)
		if not (prec_v is Dictionary):
			return false
		var prec: Dictionary = prec_v as Dictionary
		if not bool(prec.get("alive", true)) or bool(prec.get("is_player", false)):
			return false
		if is_actor_claimed(db, pid, abs_season, owner, clean_ref):
			return false
	var arcs_rec: Dictionary = ensure_npc_arcs(db)
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
	for pid in unique_pids:
		claims[pid] = {
			"owner": owner,
			"ref_id": clean_ref,
			"until_season": until_season,
		}
	arcs_rec["actor_claims"] = claims
	db.put("world", arcs_rec)
	return true


## Releases all `world:w_npc_arcs.actor_claims` entries matching `([param owner], [param ref_id])`.
## Returns the number of released actor claims.
static func release_actor_claims(db: WorldDB, owner: String, ref_id: String) -> int:
	if db == null or owner == "" or ref_id == "":
		return 0
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return 0
	var arcs_rec: Dictionary = db.get_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	var claims_v: Variant = arcs_rec.get("actor_claims", null)
	if not (claims_v is Dictionary) or (claims_v as Dictionary).is_empty():
		return 0
	var claims: Dictionary = claims_v as Dictionary
	var clean_ref: String = ref_id.strip_edges()
	var to_release: Array = []
	for raw_pid in claims.keys():
		var entry_v: Variant = claims[raw_pid]
		if entry_v is Dictionary:
			var entry: Dictionary = entry_v as Dictionary
			if str(entry.get("owner", "")) == owner and str(entry.get("ref_id", "")).strip_edges() == clean_ref:
				to_release.append(raw_pid)
	if to_release.is_empty():
		return 0
	for rk in to_release:
		claims.erase(rk)
	arcs_rec["actor_claims"] = claims
	db.put("world", arcs_rec)
	return to_release.size()


## Pre-warms pure read-only WorldDB indices, People Sim SoA, baked native geography, and static lookup caches.
static func warm_world_caches(gd: GameData, db: WorldDB) -> void:
	if gd == null or db == null:
		return
	var has_reg: bool = gd.registry != null
	var n_people: int = db.count("people")
	var n_places: int = db.count("places")
	if db.count("items") > 0:
		if not db.is_lost_index_ready():
			db.lost_items()
		if not db.is_owner_index_ready():
			db.items_of("__warm__")
	if n_people > 0:
		if not db.is_kids_index_ready():
			db.children_of("__warm__")
		if not db.is_dead_index_ready():
			db.ensure_dead_index()
		if not db.is_inheritance_index_ready():
			db.inheritance_index()
	if _WorldSimBackend.is_native_available() and n_people > 0 and has_reg and not gd.realms().is_empty():
		var cur_pl_id: String = db.player_id()
		if not db.is_people_soa_current(gd, cur_pl_id):
			db.ensure_people_soa({"gd": gd, "player_id": cur_pl_id})
		if n_places > 0 and gd.registry.has_file("world_generation") and gd.registry.has_file("character_attributes"):
			TalentPlace.place_q_packed(gd, db, TalentPlace.season_ctx(gd, db, null).q_cache)
	if (
		_WorldSimBackend.is_native_available()
		and db.count(Provinces.TABLE) > 0
		and db.has_record("world", "w_meta")
		and has_reg
		and gd.registry.has_file(MapProduction.DATA_FILE)
		and gd.registry.has_file(Provinces.FILE)
	):
		var geo_bundle: Dictionary = _WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty():
			MapProduction._prepare_native_geo_meta(gd, geo_bundle)
	if (
		db.count(Provinces.TABLE) > 0
		and has_reg
		and gd.registry.has_file(ProvinceBuildings.FILE)
		and gd.registry.has_file(MapProduction.DATA_FILE)
	):
		ProvinceBuildings.cached_bldg_stats(gd, db)
		ProvinceBuildings.cached_world_totals(gd, db)
	if has_reg and gd.registry.has_file(GreatProjects.DATA_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
		GreatProjects._geo_index(gd)
	if n_places > 0:
		_MarketAuctions._ensure_place_cache(db)
		if db.count("regions") > 0 and has_reg and gd.registry.has_file(MapProduction.DATA_FILE):
			WorldMoney._mine_places(db)
			WorldMoney._site_places_soa(gd, db)
	if (
		has_reg
		and gd.registry.has_file("items_recipes")
		and gd.registry.has_file("crafting_refining")
		and gd.registry.has_file(Talismans.CONFIG_FILE)
	):
		CraftEconomy._recipe_meta(gd)


func _ensure_geo_cache() -> void:
	var cur_db_id: int = _db.get_instance_id()
	var cur_n_places: int = _db.count("places")
	var cur_n_sects: int = _db.count("sects")
	var cur_n_regions: int = _db.count("regions")
	if (
		_geo_db_id == cur_db_id
		and _geo_n_places == cur_n_places
		and _geo_n_sects == cur_n_sects
		and _geo_n_regions == cur_n_regions
	):
		return
	_geo_place_region = WorldEconomy.place_region_map(_db)
	_geo_sect_ids = PackedStringArray()
	_geo_sid_to_idx = {}
	for s_rec in _db.all("sects"):
		var sid_k: String = str(s_rec.id)
		_geo_sid_to_idx[sid_k] = _geo_sect_ids.size()
		_geo_sect_ids.append(sid_k)
	_geo_reg_ids = PackedStringArray()
	_geo_rid_to_idx = {}
	for r_rec in _db.all("regions"):
		var rid_k: String = str(r_rec.id)
		_geo_rid_to_idx[rid_k] = _geo_reg_ids.size()
		_geo_reg_ids.append(rid_k)
	_geo_place_ridx = {}
	for pl_k in _geo_place_region:
		_geo_place_ridx[pl_k] = int(_geo_rid_to_idx.get(_geo_place_region[pl_k], -1))
	_geo_db_id = cur_db_id
	_geo_n_places = cur_n_places
	_geo_n_sects = cur_n_sects
	_geo_n_regions = cur_n_regions


func _warm_event_engine_caches() -> void:
	if event_engine == null or _db == null or _gd == null or _db.count("people") <= 256:
		return
	event_engine._sync_npc_people_index()
	if (
		event_engine._templates != null
		and _gd.registry != null
		and _gd.registry.has_file("events_templates")
		and _gd.registry.has_file("events_hooks")
	):
		event_engine._templates.npc_capable_templates()
	if _gd.registry != null and _gd.registry.has_file(NpcTraits.FILE) and _gd.registry.has_file("character_edges"):
		_EventEngine._ensure_co_duyen_cache(_gd)


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator, warm_caches: bool = true) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_demographics = _Demographics.new(gd, db, builds)
	_demographics.player = player
	_demographics.ratings = ratings
	_s2 = _S2.new(gd, db, builds, _demographics)
	if warm_caches and _gd != null and _db != null and _db.count("people") > 256:
		warm_world_caches(_gd, _db)
		var has_reg: bool = _gd.registry != null
		if (
			has_reg
			and _gd.registry.has_file("world_generation")
			and _gd.registry.has_file("character_edges")
			and _gd.registry.has_file("dao_do_capabilities")
			and _gd.registry.has_file(ProvinceBuildings.FILE)
		):
			_s2.ensure_s2_luts()
		if _db.count("places") > 0:
			_ensure_geo_cache()
			if has_reg and _gd.registry.has_file("world_generation"):
				_demographics.settled_places()


func _place_q_cached(place_id: String, tp_q_cache: Dictionary) -> float:
	var qv: Variant = tp_q_cache.get(place_id)
	if qv != null:
		return float(qv)
	var qf: float = 1.0
	if place_id != "" and _db.has_record("places", place_id):
		var spl: Dictionary = _db.get_record("places", place_id)
		var d4: float = LandQi.effective_base_density(spl)
		var qi_v: Variant = spl.get("qi", null)
		qf = (
			float(
				LandQi.stacked_density(
					_gd, null, qi_v as Dictionary, d4, 0.0, 0.0, 0.0, null, "", LandQi.divine_mult(spl)
				).total
			)
			if (qi_v is Dictionary and not (qi_v as Dictionary).is_empty())
			else d4
		)
	tp_q_cache[place_id] = qf
	return qf


static func _dec_death_counts(
	dp: Dictionary,
	max_realm_idx: int,
	place_region: Dictionary,
	heads_by_region: Dictionary,
	nonplayer_heads_by_region: Dictionary,
	region_pop_count: Dictionary,
	sect_realm_counts: Dictionary
) -> void:
	var drl: int = clampi(int(dp.get("realm_index", 0)), 0, max_realm_idx)
	var drid: String = str(place_region.get(str(dp.get("location_id", "")), ""))
	if drid != "":
		var dhr: Variant = heads_by_region.get(drid)
		if dhr is Array:
			(dhr as Array)[drl] = maxi(0, int((dhr as Array)[drl]) - 1)
		var dnhr: Variant = nonplayer_heads_by_region.get(drid)
		if dnhr is Array:
			(dnhr as Array)[drl] = maxi(0, int((dnhr as Array)[drl]) - 1)
		region_pop_count[drid] = maxi(0, int(region_pop_count.get(drid, 0)) - 1)
	var dsid: String = str(dp.get("sect_id", ""))
	if dsid != "":
		var dsc: Variant = sect_realm_counts.get(dsid)
		if dsc is Array:
			(dsc as Array)[drl] = maxi(0, int((dsc as Array)[drl]) - 1)


## Advances the world by one season in canonical ADR-0014 S1-S11 order on the single caller thread.
## Returns the ids of events logged.
func tick(rng: RandomNumberGenerator, year: int, season: int, hook_override: Callable = Callable()) -> Array:
	var do_prof: bool = profile_us is Dictionary
	var prof: Dictionary = profile_us if do_prof else {}
	var do_trace: bool = trace_steps is Array
	var trace: Array = trace_steps if do_trace else []
	var active_hook: Callable = hook_override if hook_override.is_valid() else step_hook
	var do_hook: bool = active_hook.is_valid()
	var hook_ctx: Dictionary = _EMPTY_DICT
	var t_total0: int = Time.get_ticks_usec() if do_prof else 0
	var t0: int = t_total0

	# --- S1: Clock & MoneyLedger open ---
	var cfg: Dictionary = _gd.world_gen().tick
	var texts: Dictionary = _gd.world_gen().history.texts
	var season_years: float = 1.0 / float(_gd.cultivation_rules().seasons_per_year)
	var news: Array = []
	var abs_season: int = MapChange.abs_season(year, season, _gd)
	Ties.set_now(_db, abs_season)
	_db.set_sim_clock(year, season)
	var money: MoneyLedger = null
	if _db.count(WorldEconomy.TABLE) > 0:
		money = MoneyLedger.new(_db, player)
		# money_in_world() uses C++ gather_money_old_purses on authoritative people.linh_thach (_purse_buf is sparse).
		money.open_season()
	var has_meta: bool = _db.has_record("world", "w_meta")
	var seed_str: String = str(_db.get_record("world", "w_meta").get("seed", "")) if has_meta else ""
	var player_id: String = _db.player_id()
	var met_set: Dictionary = {}
	if player_id != "":
		var ml_v: Variant = _db.peek_record("people", player_id).get("met_list", null)
		if ml_v is Array:
			for mid in ml_v as Array:
				met_set[str(mid)] = true
	_demographics.begin_tick(player_id, met_set, year)
	if do_trace: trace.append("S1")
	if do_prof:
		prof["S1"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook:
		hook_ctx = {"year": year, "season": season, "abs_season": abs_season, "seed_str": seed_str, "player_id": player_id}
		active_hook.call("S1", _db, rng, hook_ctx)

	# --- S2: Spring lost-item decay & TalentPlace recompute, then People pass ---
	var use_native_s2: bool = _WorldSimBackend.is_native_available()
	var s2_mort_mult: float = StorytellerRules.mult(_db, "mortality_mult", _gd)
	var s2_bt_mult: float = (
		StorytellerRules.mult(_db, "breakthrough_mult", _gd) * _DynamicAges.active_modifier(_db, "bt_mult", _gd)
	)
	var s2_cult_mult: float = _DynamicAges.active_modifier(_db, "cult_mult", _gd)
	var living_list: Array = [] if use_native_s2 else _db.living_raw()
	if season == 0:
		for item in ItemRarity.decay_lost(_gd, _db, year):
			news.append(
				_demographics.log_event(
					year,
					season,
					"tick_item_decay",
					texts,
					{"item": str(item.get("name", item.id)), "place": str(item.owner_id)}
				)
			)
	var tp_ctx: Dictionary = {}
	if season == 0:
		tp_ctx = TalentPlace.season_ctx(_gd, _db, null)
		if use_native_s2:
			tp_ctx["use_soa_living"] = true
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, null, tp_ctx)
		else:
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, living_list, tp_ctx)
	if do_trace: trace.append("S2_spring")
	if do_prof:
		prof["S2_spring"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S2_spring", _db, rng, hook_ctx)

	_s2.ensure_s2_luts()
	var cultivators: int = 0
	var has_traits_file: bool = _gd.registry.has_file(NpcTraits.FILE)
	var waning_share: float = (
		float(NpcTraits.catalogue(_gd).file.get("roll_v2", {}).get("waning_share", 0.10)) if has_traits_file else 0.10
	)
	var realm_count: int = _s2.realm_lifespans.size()
	var r_count: int = maxi(1, realm_count)
	var stage_chance_by_realm := PackedFloat64Array()
	stage_chance_by_realm.resize(r_count)
	var raw_ns: Variant = cfg.get("npc_cultivation_seasons_per_stage", 14)
	if raw_ns == null:
		raw_ns = 14
	if raw_ns is Array:
		var ns_arr: Array = raw_ns as Array
		if ns_arr.is_empty():
			stage_chance_by_realm.fill(1.0 / 14.0)
		else:
			var last_ns_i: int = ns_arr.size() - 1
			for rl in r_count:
				stage_chance_by_realm[rl] = 1.0 / maxf(1.0, float(ns_arr[mini(rl, last_ns_i)]))
	else:
		stage_chance_by_realm.fill(1.0 / maxf(1.0, float(raw_ns)))
	if not is_equal_approx(s2_cult_mult, 1.0):
		for rl_c in r_count:
			stage_chance_by_realm[rl_c] = clampf(stage_chance_by_realm[rl_c] * s2_cult_mult, 0.0, 1.0)
	var stage_chance: float = stage_chance_by_realm[0]
	var realm_lifespans: PackedFloat64Array = _s2.realm_lifespans
	var beast_lifespans: PackedFloat64Array = _s2.beast_lifespans
	var realm_max_stages: PackedInt32Array = _s2.realm_max_stages
	var realm_names: PackedStringArray = _s2.realm_names
	var stage_first_lv: PackedInt32Array = _s2.stage_first_lv
	var perk_life_pct: Dictionary = _s2.perk_life_pct
	var has_perk_life: bool = not perk_life_pct.is_empty()
	var waning_touches_slots: bool = _s2.waning_touches_slots
	var fated_bt_p: float = float(ProgressionEdges.config(_gd).npc.fated_breakthrough_per_season)
	var eff_fated_bt_p_gd: float = _S2.effective_fated_bt_prob(fated_bt_p, s2_bt_mult)
	var update_power: bool = ratings == null or not ratings.enabled()
	if tp_ctx.is_empty():
		tp_ctx = TalentPlace.season_ctx(_gd, _db, null)
	if not bool(tp_ctx.has_means):
		if use_native_s2:
			tp_ctx["use_soa_living"] = true
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, null, tp_ctx)
		else:
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, living_list, tp_ctx)
	var tp_gamma: float = float(tp_ctx.gamma)
	var tp_mean_raw: float = float(tp_ctx.mean_raw)
	var tp_inv_mean_raw: float = float(tp_ctx.inv_mean_raw)
	var tp_inv_mean_s: float = float(tp_ctx.inv_mean_s)
	var tp_is_sqrt: bool = bool(tp_ctx.is_sqrt)
	var tp_m_lo: float = float(tp_ctx.m_lo)
	var tp_m_hi: float = float(tp_ctx.m_hi)
	var tp_curve_lut: PackedFloat64Array = tp_ctx.curve_lut
	var tp_r_count: int = int(tp_ctx.r_count)
	var tp_stage_stride: int = int(tp_ctx.get("stage_stride", 4))
	var tp_n_cap: int = int(tp_ctx.n_cap)
	var max_realm_idx: int = r_count - 1
	var stage_stride: int = _s2.stage_stride
	var tp_innate_vars: Dictionary = tp_ctx.innate_vars
	var tp_n_eff_slots: PackedInt32Array = tp_ctx.n_eff_slots
	var tp_n_eff_sz: int = tp_n_eff_slots.size()
	var tp_ne_dirty: bool = false
	var tp_q_cache: Dictionary = tp_ctx.q_cache
	var tp_use_formula: bool = tp_gamma > 0.0 and tp_mean_raw > 0.0

	_ensure_geo_cache()
	var cur_n_places: int = _geo_n_places
	var cur_n_sects: int = _geo_n_sects
	var cur_n_regions: int = _geo_n_regions
	var place_region: Dictionary = _geo_place_region
	var soa_sect_ids: PackedStringArray = _geo_sect_ids
	var soa_sid_to_idx: Dictionary = _geo_sid_to_idx
	var soa_reg_ids: PackedStringArray = _geo_reg_ids
	var soa_rid_to_idx: Dictionary = _geo_rid_to_idx
	var place_ridx: Dictionary = _geo_place_ridx
	var heads_by_region: Dictionary = {}
	var nonplayer_heads_by_region: Dictionary = {}
	var region_pop_count: Dictionary = {}
	var sect_realm_counts: Dictionary = {}
	var n_regs: int = soa_reg_ids.size()
	var n_sects: int = soa_sect_ids.size()
	var reg_heads_flat := PackedInt32Array()
	var reg_np_heads_flat := PackedInt32Array()
	var reg_pop_flat := PackedInt32Array()
	var sect_heads_flat := PackedInt32Array()

	_db.ensure_person_slots()
	var pslot_map: Dictionary = _db.person_slots_view()
	var soa_recs: Array = []
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var soa_s5 := PackedInt32Array()
	var soa_r5 := PackedInt32Array()
	var soa_slot := PackedInt32Array()
	var soa_loose_recs: Array = []
	var s6_npc_beasts: Array = []
	var fam_cfg_s2: Dictionary = Families.cfg(_gd)
	var fam_share_s2: float = float(fam_cfg_s2.get("birth_share", 0.0))
	var fam_min_age_s2: float = 16.0 + float(fam_cfg_s2.get("parent_age_gap", 18))
	var fam_cap_s2: int = int(fam_cfg_s2.get("children_max", 3))
	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	var inh_idx: Variant = null
	var econ_dirty_s2: bool = _db.is_econ_dirty()
	var econ_recs: Array = _db.econ_recs_view() if econ_dirty_s2 else []
	var econ_mults: PackedFloat64Array = _db.econ_mult_view() if econ_dirty_s2 else PackedFloat64Array()
	var econ_n: int = mini(econ_recs.size(), econ_mults.size())
	var has_econ_soa: bool = econ_dirty_s2 and econ_n > 0 and econ_recs.size() == econ_mults.size()
	var tree_ref_s2: DaoDoTree = _builds.dao_do_tree() if _builds != null else null

	var ran_native_s2: bool = false
	var nat_s2: Dictionary = {}
	var soa_has_deaths: bool = false
	if use_native_s2:
		nat_s2 = _s2.run_s2_people_native(
			rng,
			year,
			season,
			abs_season,
			season_years,
			stage_chance,
			stage_chance_by_realm,
			waning_share,
			fated_bt_p,
			tp_ctx,
			tp_use_formula,
			tp_gamma,
			tp_inv_mean_raw,
			tp_inv_mean_s,
			tp_m_lo,
			tp_m_hi,
			tp_curve_lut,
			tp_q_cache,
			has_traits_file,
			waning_touches_slots,
			update_power,
			seed_str,
			player_id,
			texts,
			news,
			money,
			cur_n_places,
			cur_n_sects,
			cur_n_regions,
			n_sects,
			n_regs,
			soa_sect_ids,
			has_econ_soa,
			econ_recs,
			econ_mults,
			econ_n,
			pslot_map,
			fam_share_s2,
			fam_min_age_s2,
			tree_ref_s2
		)
		if bool(nat_s2.get("ok", false)):
			ran_native_s2 = true
			cultivators = int(nat_s2.cultivators)
			soa_recs = nat_s2.soa_recs as Array
			soa_rl = nat_s2.soa_rl as PackedInt32Array
			soa_sect = nat_s2.soa_sect as PackedInt32Array
			soa_reg = nat_s2.soa_reg as PackedInt32Array
			soa_s5 = nat_s2.soa_s5 as PackedInt32Array
			soa_r5 = nat_s2.soa_r5 as PackedInt32Array
			soa_slot = nat_s2.soa_slot as PackedInt32Array
			soa_loose_recs = nat_s2.soa_loose_recs as Array
			s6_npc_beasts = nat_s2.s6_npc_beasts as Array
			s4_fam_kids = nat_s2.s4_fam_kids as Dictionary
			s4_fam_eligible = nat_s2.s4_fam_eligible as Array
			reg_heads_flat = nat_s2.reg_heads_flat as PackedInt32Array
			reg_np_heads_flat = nat_s2.reg_np_heads_flat as PackedInt32Array
			reg_pop_flat = nat_s2.reg_pop_flat as PackedInt32Array
			sect_heads_flat = nat_s2.sect_heads_flat as PackedInt32Array
			inh_idx = nat_s2.inh_idx

	if not ran_native_s2:
		if not use_native_s2 or str(nat_s2.get("error", "")) != "s2_native_segment_failed":
			_s2.refresh_season_thermostat()
		var soa_n: int = 0
		if use_native_s2 and str(nat_s2.get("error", "")) == "s2_native_segment_failed":
			_db.flush_all_ages()
			var slot_recs_r: Array = _db.slot_records_view()
			var snap_r: PackedInt32Array = nat_s2.living_slots_snap as PackedInt32Array
			living_list = []
			for idx_r in range(int(nat_s2.resume_idx), snap_r.size()):
				var sl_r: int = snap_r[idx_r]
				if sl_r >= 0 and sl_r < slot_recs_r.size() and slot_recs_r[sl_r] is Dictionary:
					living_list.append(slot_recs_r[sl_r])
			cultivators = int(nat_s2.cultivators)
			inh_idx = nat_s2.inh_idx
			soa_has_deaths = true
			has_econ_soa = false
			reg_heads_flat = (nat_s2.reg_heads_flat as PackedInt32Array).duplicate()
			reg_np_heads_flat = (nat_s2.reg_np_heads_flat as PackedInt32Array).duplicate()
			reg_pop_flat = (nat_s2.reg_pop_flat as PackedInt32Array).duplicate()
			sect_heads_flat = (nat_s2.sect_heads_flat as PackedInt32Array).duplicate()
			soa_slot = (nat_s2.soa_slot as PackedInt32Array).duplicate()
			soa_rl = (nat_s2.soa_rl as PackedInt32Array).duplicate()
			soa_sect = (nat_s2.soa_sect as PackedInt32Array).duplicate()
			soa_reg = (nat_s2.soa_reg as PackedInt32Array).duplicate()
			soa_s5 = (nat_s2.soa_s5 as PackedInt32Array).duplicate()
			soa_r5 = (nat_s2.soa_r5 as PackedInt32Array).duplicate()
			soa_n = soa_slot.size()
			soa_recs.resize(soa_n)
			for k in soa_n:
				soa_recs[k] = slot_recs_r[soa_slot[k]]
			for sl_l in nat_s2.acc_loose_slots as PackedInt32Array:
				soa_loose_recs.append(slot_recs_r[sl_l])
			for sl_b in nat_s2.acc_beast_slots as PackedInt32Array:
				s6_npc_beasts.append(slot_recs_r[sl_b])
			if fam_share_s2 > 0.0:
				for sl_e in nat_s2.acc_fam_elig as PackedInt32Array:
					s4_fam_eligible.append(slot_recs_r[sl_e])
				var fc_arr: PackedInt32Array = nat_s2.acc_fam_child as PackedInt32Array
				var fp_arr: PackedInt32Array = nat_s2.acc_fam_parent as PackedInt32Array
				for k in fc_arr.size():
					var c_rec: Variant = slot_recs_r[fc_arr[k]]
					var p_rec: Variant = slot_recs_r[fp_arr[k]]
					if c_rec is Dictionary and p_rec is Dictionary:
						var par_id: String = str((p_rec as Dictionary)["id"])
						var child_id: String = str((c_rec as Dictionary)["id"])
						var klist: Variant = s4_fam_kids.get(par_id)
						if klist == null:
							s4_fam_kids[par_id] = [child_id]
						else:
							(klist as Array).append(child_id)
		elif use_native_s2:
			living_list = _db.living_raw()
		var sect_seat_q: Dictionary
		if tp_ctx.has("sect_seat_q"):
			sect_seat_q = tp_ctx.sect_seat_q as Dictionary
		else:
			sect_seat_q = {}
			for sid_ss in tp_ctx.sect_seat:
				var qf: float = _place_q_cached(str(tp_ctx.sect_seat[sid_ss]), tp_q_cache)
				sect_seat_q[sid_ss] = qf if qf > 0.1 else 0.1
		reg_heads_flat.resize(n_regs * r_count)
		reg_np_heads_flat.resize(n_regs * r_count)
		reg_pop_flat.resize(n_regs)
		sect_heads_flat.resize(n_sects * r_count)
		var cap_soa: int = soa_n + living_list.size()
		soa_recs.resize(cap_soa)
		soa_rl.resize(cap_soa)
		soa_sect.resize(cap_soa)
		soa_reg.resize(cap_soa)
		soa_s5.resize(cap_soa)
		soa_r5.resize(cap_soa)
		soa_slot.resize(cap_soa)
		var econ_i: int = 0
		var sect_seat_q_arr := PackedFloat64Array()
		sect_seat_q_arr.resize(n_sects)
		sect_seat_q_arr.fill(-1.0)
		for si_q in n_sects:
			var qv_s: Variant = sect_seat_q.get(soa_sect_ids[si_q])
			if qv_s != null:
				sect_seat_q_arr[si_q] = float(qv_s)
		var sect_med_bonus := {}
		var ht_cfg_gd: Dictionary = _s2.ht_dampener_config()
		var ht_bypass_gd: bool = bool(ht_cfg_gd["bypass_caps"])
		var ht_damp5_gd: float = float(ht_cfg_gd["damp_at_5"])
		var ht_damp6_gd: float = float(ht_cfg_gd["damp_at_6"])
		var living_ht_gd: int = (
			int(nat_s2.get("living_ht", -1))
			if (use_native_s2 and str(nat_s2.get("error", "")) == "s2_native_segment_failed")
			else -1
		)
		if living_ht_gd < 0:
			living_ht_gd = _S2.count_living_ht(living_list)
		var living_kd_gd: int = 0
		var total_living_np_gd: int = 0
		for raw_p_mc in living_list:
			var pmc: Dictionary = raw_p_mc as Dictionary
			if bool(pmc.get("alive", false)) and not bool(pmc.get("is_player", false)) and not bool(pmc.get("is_beast", false)):
				total_living_np_gd += 1
				if int(pmc.get("realm_index", 0)) == 2:
					living_kd_gd += 1
		var apply_live_macro_band_gd: bool = total_living_np_gd >= 2000 and not ht_bypass_gd
		var mort_rng_gd := RandomNumberGenerator.new()
		var mort_pfx_h_gd: int = (
			RngUtils.stable_hash("s2_mort:%s:%d:" % [seed_str, abs_season]) if (s2_mort_mult > 1.0 or apply_live_macro_band_gd) else 0
		)
		for raw_p in living_list:
			var p: Dictionary = raw_p as Dictionary
			if not p.get("alive", false):
				continue
			var is_beast: bool = p.get("is_beast", false)
			if p.get("is_player", false):
				if not is_beast:
					var p_ridx: int = int(place_ridx.get(str(p.get("location_id", "")), -1))
					if p_ridx >= 0:
						reg_heads_flat[p_ridx * r_count + clampi(int(p.get("realm_index", 0)), 0, max_realm_idx)] += 1
						reg_pop_flat[p_ridx] += 1
				continue
			if is_beast and player_id != "" and str(p.get("owner_id", "")) == player_id:
				continue
			var econ_mult: float = 1.0
			if has_econ_soa and not is_beast:
				while econ_i < econ_n and not (econ_recs[econ_i] as Dictionary)["alive"]:
					econ_i += 1
				if econ_i < econ_n and is_same(econ_recs[econ_i], p):
					var em_v: float = econ_mults[econ_i]
					econ_i += 1
					econ_mult = (
						em_v
						if em_v >= 0.0
						else (1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0)))
					)
				else:
					econ_mult = (1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0)))
			var new_age: float = float(p["age"]) + season_years
			p["age"] = new_age
			var nt_v: Variant = p.get("npc_traits")
			var has_nt: bool = nt_v is Dictionary and not (nt_v as Dictionary).is_empty()
			var nt: Dictionary = nt_v as Dictionary if has_nt else _EMPTY_DICT
			if has_nt:
				var need_fade: bool = false
				var gained_v: Variant = nt.get("gained")
				if gained_v is Array:
					for ge in gained_v as Array:
						if int((ge as Dictionary).get("expires", 0)) <= abs_season:
							need_fade = true
							break
				if not need_fade:
					var cop: Variant = nt.get("coping")
					if cop is Dictionary and not (cop as Dictionary).is_empty():
						var cd: Dictionary = cop as Dictionary
						if not cd.get("hardened", false) and cd.has("expires") and int(cd["expires"]) <= abs_season:
							need_fade = true
				if need_fade:
					NpcTraits.fade(p, abs_season, _gd, _db)
			var pid_v: Variant = p["id"]
			var pid_s: String = pid_v if pid_v is String else str(pid_v)
			var realm_index: int = int(p["realm_index"])
			var stage: int = int(p.get("stage", 0))
			var base_life: float = beast_lifespans[realm_index] if is_beast else realm_lifespans[realm_index]
			if not is_beast and new_age >= 0.92 * maxf(1.0, base_life):
				p["aged_old"] = true
			var lb_v: Variant = p.get("lifespan_bonus")
			var lifespan: float = (
				base_life
				if (lb_v == null or float(lb_v) == 0.0)
				else (base_life + CultivationRules.lifespan_bonus_curved(_gd, realm_index, float(lb_v)))
			)
			if has_perk_life and not is_beast:
				var pk_v: Variant = p.get("perks")
				if pk_v is Array and not (pk_v as Array).is_empty():
					var life_pct: float = 0.0
					for raw_pk in pk_v as Array:
						var lpv: Variant = perk_life_pct.get(raw_pk)
						if lpv != null:
							life_pct += float(lpv)
					if life_pct != 0.0:
						lifespan *= maxf(0.0, 1.0 + life_pct / 100.0)
			var eff_lifespan: float = _S2.effective_lifespan_for_mortality(lifespan, s2_mort_mult)
			var should_wane: bool = (eff_lifespan - new_age) <= waning_share * eff_lifespan + 1e-6
			var should_die: bool = new_age >= eff_lifespan
			if not should_die and not is_beast and mort_pfx_h_gd != 0:
				should_die = _S2.check_s2_mortality_hazard(
					mort_rng_gd, mort_pfx_h_gd, pid_s, s2_mort_mult, should_wane, lifespan, new_age, eff_lifespan, realm_index, apply_live_macro_band_gd, living_ht_gd, living_kd_gd, p
				)
			if should_die:
				if not is_beast and realm_index == 2 and living_kd_gd > 0:
					living_kd_gd -= 1
				if not is_beast and realm_index >= 4 and living_ht_gd > 0:
					living_ht_gd -= 1
				if inh_idx == null:
					inh_idx = _db.inheritance_index(living_list)
				news.append_array(old_age_death(p, year, season, living_list, inh_idx, money))
				continue
			if not is_beast and has_traits_file:
				var raw_h: Variant = nt.get("health")
				var has_waning: bool = (
					(raw_h as Array).has("waning_years")
					if raw_h is Array
					else ((raw_h as String) == "waning_years" if raw_h is String else false)
				)
				if (
					should_wane != has_waning
					and NpcTraits.update_waning(_gd, p, new_age, eff_lifespan)
					and waning_touches_slots
					and realm_index >= 2
					and str(p.get("natal_item_id", "")) != ""
				):
					BuildGenerator.sync_natal_pause(_db, _gd, tree_ref_s2, pid_s, abs_season)
			var beast_owner_rec: Dictionary = _EMPTY_DICT
			if not is_beast:
				cultivators += 1
			else:
				var b_oid: String = str(p.get("owner_id", ""))
				if b_oid == "":
					continue
				beast_owner_rec = _db.peek_record("people", b_oid)
				if beast_owner_rec.is_empty() or not bool(beast_owner_rec.get("alive", false)):
					p["owner_id"] = ""
					p["is_natal"] = false
					p["bond_years"] = 0.0
					_db.put("people", p)
					continue
			var sid_v: Variant = p.get("sect_id")
			var sid_p: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
			var loc_v: Variant = p.get("location_id")
			var loc_id: String = loc_v if loc_v is String else ("" if loc_v == null else str(loc_v))
			var s_idx: int = int(soa_sid_to_idx.get(sid_p, -1)) if sid_p != "" else -1
			var p_slot: int = int(pslot_map.get(pid_s, -1))
			if stage < realm_max_stages[realm_index]:
				var tie_pct: float = 0.0
				var tr_v: Variant = p.get("tie_rows")
				if tr_v is Array:
					for r in tr_v as Array:
						if (r as Dictionary).get("stat") == "cultivation_speed_pct":
							tie_pct += float((r as Dictionary).get("value", 0.0))
				if not is_beast:
					tie_pct += _db.s2_extra_cult_pct(p)
				var tp_mult: float = 1.0
				if not is_beast:
					if not tp_use_formula:
						tp_mult = tp_inv_mean_s
					else:
						var n_eff: int = tp_n_eff_slots[p_slot] if (p_slot >= 0 and p_slot < tp_n_eff_sz) else -1
						if n_eff < 0:
							n_eff = 0
							var lc_v: Variant = p.get("linh_can")
							if lc_v is Dictionary:
								var els_v: Variant = (lc_v as Dictionary).get("elements")
								if els_v is Dictionary:
									n_eff = (els_v as Dictionary).size()
								var vars_v: Variant = (lc_v as Dictionary).get("variants")
								if vars_v is Dictionary:
									for vv in vars_v as Dictionary:
										if tp_innate_vars.has(str(vv)):
											n_eff += 1
							n_eff = mini(n_eff, tp_n_cap)
							if p_slot >= 0 and p_slot < tp_n_eff_sz:
								tp_n_eff_slots[p_slot] = n_eff
								tp_ne_dirty = true
						var root_f: float = tp_curve_lut[
							(n_eff * tp_r_count + realm_index) * tp_stage_stride + clampi(stage, 0, tp_stage_stride - 1)
						]
						var ssq_f: float = sect_seat_q_arr[s_idx] if s_idx >= 0 else -1.0
						var q_clamped: float = ssq_f if ssq_f >= 0.0 else maxf(_place_q_cached(loc_id, tp_q_cache), 0.1)
						var ratio_tp: float = maxf(root_f * q_clamped, 1e-9) * tp_inv_mean_raw
						tp_mult = (
							clampf(sqrt(ratio_tp) if tp_is_sqrt else pow(ratio_tp, tp_gamma), tp_m_lo, tp_m_hi)
							* tp_inv_mean_s
						)
				var p_stage: float = minf(stage_chance_by_realm[clampi(realm_index, 0, r_count - 1)] * tp_mult, 1.0)
				var em_v: float = (
					econ_mult
					if (has_econ_soa and not is_beast)
					else ((1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0))))
				)
				if rng.randf() < p_stage * em_v * (1.0 + tie_pct * 0.01):
					_s2.apply_stage_up_record(p, pid_s, realm_index, stage, seed_str, abs_season, update_power)
			elif (
				realm_index
				< (
					mini(realm_count - 1, int(beast_owner_rec.get("realm_index", 0)) + 1)
					if is_beast
					else (realm_count - 1)
				)
			):
				var fate_v: Variant = p.get("bt_fate")
				var fate: Dictionary
				if fate_v is Dictionary and int((fate_v as Dictionary).get("realm", -1)) == realm_index:
					fate = fate_v as Dictionary
				else:
					var authored: Variant = null if is_beast else ProgressionEdges.authored_fate(p, realm_index)
					var step_p_gd: float = _s2.npc_step_chance_total(p, realm_index, sid_p, sect_med_bonus)
					if not is_beast and realm_index == 3 and apply_live_macro_band_gd and living_ht_gd <= 3:
						step_p_gd = clampf(step_p_gd * (4.0 if living_ht_gd <= 2 else 2.0), 0.0, 1.0)
					fate = (
						{"realm": realm_index, "ok": bool(authored), "authored": true}
						if authored != null
						else {
							"realm": realm_index,
							"ok": rng.randf() < step_p_gd
						}
					)
					p["bt_fate"] = fate
				var eff_bt_p_gd: float = eff_fated_bt_p_gd
				if not is_beast and realm_index == 1 and apply_live_macro_band_gd:
					eff_bt_p_gd = clampf(eff_fated_bt_p_gd * _S2.kd_fated_bt_mult(living_kd_gd, abs_season), 0.0, 1.0)
				elif not is_beast and realm_index == 3:
					var ht_fl_gd: float = _S2.ht_floor_bt_mult(living_ht_gd) if apply_live_macro_band_gd else 1.0
					eff_bt_p_gd = clampf(
						eff_fated_bt_p_gd * _S2.ht_breakthrough_dampener(living_ht_gd, ht_bypass_gd, ht_damp5_gd, ht_damp6_gd) * ht_fl_gd,
						0.0,
						1.0
					)
				if bool(fate.ok) and rng.randf() < eff_bt_p_gd:
					if not p.has("level_peak"):
						p["level_peak"] = int(
							p.get(
								"level", stage_first_lv[realm_index * stage_stride + clampi(stage, 0, stage_stride - 1)]
							)
						)
					realm_index += 1
					if not is_beast and realm_index == 2:
						living_kd_gd += 1
					elif not is_beast and realm_index == 3 and living_kd_gd > 0:
						living_kd_gd -= 1
					elif not is_beast and realm_index == 4:
						living_ht_gd += 1
					p["realm_index"] = realm_index
					if p_slot >= 0:
						_db.mark_s2_dirty_slot(p_slot)
					_db.mark_hook_dirty(pid_s)
					p["stage"] = 0
					p["level"] = stage_first_lv[realm_index * stage_stride]
					if is_beast:
						_builds.refresh_power(pid_s)
					else:
						_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power, 0.0)
					var bt_eid_gd: String = _demographics.log_event(
						year,
						season,
						"tick_breakthrough",
						texts,
						{"a": pid_s, "realm": realm_names[realm_index], "realm_index": realm_index}
					)
					news.append(bt_eid_gd)
					_s2.record_breakthrough_memory(p, pid_s, realm_index, bt_eid_gd, year, season)
			if is_beast:
				s6_npc_beasts.append(p)
			else:
				var final_rl: int = clampi(realm_index, 0, max_realm_idx)
				var r_idx: int = int(place_ridx.get(loc_id, -1))
				var r5_v: int = -1
				if r_idx >= 0:
					r5_v = r_idx * r_count + final_rl
					reg_heads_flat[r5_v] += 1
					reg_np_heads_flat[r5_v] += 1
					reg_pop_flat[r_idx] += 1
				var s5_v: int = 0
				if s_idx >= 0:
					var sb_i: int = s_idx * r_count + final_rl
					sect_heads_flat[sb_i] += 1
					s5_v = sb_i + 1
				else:
					soa_loose_recs.append(p)
				soa_recs[soa_n] = p
				soa_rl[soa_n] = final_rl
				soa_sect[soa_n] = s_idx
				soa_reg[soa_n] = r_idx
				soa_s5[soa_n] = s5_v
				soa_r5[soa_n] = r5_v
				soa_slot[soa_n] = p_slot
				soa_n += 1
				if fam_share_s2 > 0.0:
					var par_v_s2: Variant = p.get("parent_id")
					if par_v_s2 is String and not (par_v_s2 as String).is_empty():
						var par_s2: String = par_v_s2 as String
						var klist_s2: Variant = s4_fam_kids.get(par_s2)
						if klist_s2 == null:
							s4_fam_kids[par_s2] = [pid_s]
						else:
							(klist_s2 as Array).append(pid_s)
					if new_age >= fam_min_age_s2 and not p.has("cast_key"):
						s4_fam_eligible.append(p)
		if tp_ne_dirty:
			TalentPlace.commit_n_eff_slots(_db, tp_n_eff_slots)
		soa_recs.resize(soa_n)
		soa_rl.resize(soa_n)
		soa_sect.resize(soa_n)
		soa_reg.resize(soa_n)
		soa_s5.resize(soa_n)
		soa_r5.resize(soa_n)
		soa_slot.resize(soa_n)
	for ri in n_regs:
		var rp_cnt: int = reg_pop_flat[ri]
		if rp_cnt > 0:
			var rid_s: String = soa_reg_ids[ri]
			var br_off: int = ri * r_count
			region_pop_count[rid_s] = rp_cnt
			var h_arr: Array = []
			h_arr.resize(r_count)
			var np_arr: Array = []
			np_arr.resize(r_count)
			var np_sum: int = 0
			for rl in r_count:
				h_arr[rl] = reg_heads_flat[br_off + rl]
				var npv: int = reg_np_heads_flat[br_off + rl]
				np_arr[rl] = npv
				np_sum += npv
			heads_by_region[rid_s] = h_arr
			if np_sum > 0:
				nonplayer_heads_by_region[rid_s] = np_arr
	for si in n_sects:
		var bs_off: int = si * r_count
		var sc_arr: Array = []
		sc_arr.resize(r_count)
		var sc_sum: int = 0
		for rl in r_count:
			var cv: int = sect_heads_flat[bs_off + rl]
			sc_arr[rl] = cv
			sc_sum += cv
		if sc_sum > 0:
			sect_realm_counts[soa_sect_ids[si]] = sc_arr
	if _db.has_dirty_ages():
		_db.flush_all_ages()
	if do_trace: trace.append("S2_people")
	if do_prof:
		prof["S2_people"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S2_people", _db, rng, hook_ctx)

	# --- S3: Sects season tick ---
	if has_meta and money != null:
		news.append_array(SectPolitics.season(_gd, _db, money, year, season, seed_str, sect_realm_counts))
		cultivators = maxi(0, cultivators - SectPolitics.last_war_deaths)
		if SectPolitics.last_war_deaths > 0:
			soa_has_deaths = true
		for dp in SectPolitics.last_war_dead_recs:
			_demographics.release_npc_beasts(dp)
			_dec_death_counts(
				dp,
				max_realm_idx,
				place_region,
				heads_by_region,
				nonplayer_heads_by_region,
				region_pop_count,
				sect_realm_counts
			)
		var fp_list: Array = SectPolitics.last_founded_founders
		var fp_idx_by_id: Dictionary = {}
		var use_fp_map: bool = fp_list.size() > 1 and not soa_recs.is_empty()
		if not fp_list.is_empty():
			soa_sect_ids = soa_sect_ids.duplicate()
			soa_sid_to_idx = soa_sid_to_idx.duplicate()
			_geo_n_sects = -1
			if use_fp_map:
				for idx_i in soa_recs.size():
					var r_id: Variant = (soa_recs[idx_i] as Dictionary).get("id")
					if r_id != null and not fp_idx_by_id.has(r_id):
						fp_idx_by_id[r_id] = idx_i
		for fp in fp_list:
			_db.note_inh_sect(fp)
			var fsid: String = str(fp.get("sect_id", ""))
			if fsid != "":
				var fsi: int = int(soa_sid_to_idx.get(fsid, -1))
				if fsi < 0:
					fsi = soa_sect_ids.size()
					soa_sid_to_idx[fsid] = fsi
					soa_sect_ids.append(fsid)
				var hit_i: int = -1
				var fp_id: Variant = fp.get("id") if use_fp_map else null
				var raw_hi: int = int(fp_idx_by_id.get(fp_id, -1)) if (use_fp_map and fp_id != null) else -1
				if raw_hi >= 0 and is_same(soa_recs[raw_hi], fp):
					hit_i = raw_hi
				elif not use_fp_map or fp_id == null or raw_hi >= 0:
					for idx_i in soa_recs.size():
						if is_same(soa_recs[idx_i], fp):
							hit_i = idx_i
							break
				if hit_i >= 0:
					soa_sect[hit_i] = fsi
					soa_s5[hit_i] = fsi * r_count + soa_rl[hit_i] + 1
				var frl: int = clampi(int(fp.get("realm_index", 0)), 0, max_realm_idx)
				var fsc: Variant = sect_realm_counts.get(fsid)
				if fsc == null:
					fsc = []
					(fsc as Array).resize(r_count)
					(fsc as Array).fill(0)
					sect_realm_counts[fsid] = fsc
				(fsc as Array)[frl] = int((fsc as Array)[frl]) + 1
	if do_trace: trace.append("S3_sects")
	if do_prof:
		prof["S3_sects"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S3_sects", _db, rng, hook_ctx)

	# --- S4: Intake & Sect Admission ---
	var prebuilt_fam: Dictionary = {}
	if fam_share_s2 > 0.0 and not soa_has_deaths:
		if not (player_id != "" and str(_db.peek_record("people", player_id).get("parent_id", "")) != ""):
			prebuilt_fam = {
				"kids": s4_fam_kids, "eligible": s4_fam_eligible, "min_age": fam_min_age_s2, "cap": fam_cap_s2
			}
	var s4_born: Array = _demographics.intake(
		rng,
		cultivators,
		place_region,
		heads_by_region,
		nonplayer_heads_by_region,
		region_pop_count,
		sect_realm_counts,
		soa_recs,
		prebuilt_fam
	)
	for rec_b in s4_born:
		var brl: int = clampi(int(rec_b.get("realm_index", 0)), 0, max_realm_idx)
		var bsid: String = str(rec_b.get("sect_id", ""))
		var bsi: int = int(soa_sid_to_idx.get(bsid, -1)) if bsid != "" else -1
		var bri: int = int(soa_rid_to_idx.get(str(place_region.get(str(rec_b.get("location_id", "")), "")), -1))
		soa_recs.append(rec_b)
		soa_rl.append(brl)
		soa_sect.append(bsi)
		soa_reg.append(bri)
		soa_s5.append((bsi * r_count + brl + 1) if bsi >= 0 else 0)
		soa_r5.append((bri * r_count + brl) if bri >= 0 else -1)
		soa_slot.append(int(pslot_map.get(rec_b.id, -1)))
		if bsi < 0:
			soa_loose_recs.append(rec_b)
	if do_trace: trace.append("S4_admission")
	if do_prof:
		prof["S4_admission"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S4_admission", _db, rng, hook_ctx)

	# --- S4b: Wild beast refill (reserved trace/prof slot per AC-LW-19) ---
	if do_trace: trace.append("S4b_beasts")
	if do_prof:
		prof["S4b_beasts"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S4b_beasts", _db, rng, hook_ctx)

	# --- S5: Rare world duel ---
	if rng.randf() < float(cfg.event_chance_per_season):
		var fighters: Array = (
			soa_recs
			if not soa_has_deaths
			else _db.living_raw().filter(
				func(x):
					return (
						bool(x.get("alive", false))
						and not bool(x.get("is_player", false))
						and not bool(x.get("is_beast", false))
					))
		)
		if fighters.size() >= 2:
			var ia: int = rng.randi_range(0, fighters.size() - 1)
			var ib: int = rng.randi_range(0, fighters.size() - 2)
			if ib >= ia:
				ib += 1
			var a: Dictionary = fighters[ia]
			var b: Dictionary = fighters[ib]
			var duel: Dictionary
			var gap: float = INF
			if ratings != null and ratings.enabled():
				duel = ratings.world_fight(a, b, rng)
				gap = absf(ratings.rating_of(str(a.id)) - ratings.rating_of(str(b.id)))
			else:
				duel = CombatPower.duel(
					float(a.get("power", 1.0)),
					float(b.get("power", 1.0)),
					float(a.thien_phu.get("khi_van", 50)),
					float(b.thien_phu.get("khi_van", 50)),
					_gd,
					rng
				)
			var winner: Dictionary = a if duel.win else b
			var loser: Dictionary = b if duel.win else a
			if duel_is_underdog(winner, loser):
				_demographics.grant(loser, "humbled", year, season)
				_demographics.grant(winner, "renowned", year, season)
			var place: String = (
				str(a.location_id) if str(a.location_id) != "" else str(RngUtils.pick(rng, _db.all("places")).id)
			)
			var duel_eid: String = _demographics.log_event(
				year, season, "tick_duel", texts, {"a": a.id, "b": b.id, "winner": winner.id, "place": place}
			)
			news.append(duel_eid)
			var kp: float = duel_kill_chance(winner, loser, cfg)
			var is_lethal: bool = kp > 0.0 and not bool(loser.get("is_player", false)) and rng.randf() < kp
			if is_lethal and _AgencyGuards.is_protected_bond_pair_for_kill(_db, winner, loser, str(winner.id), str(loser.id)): is_lethal = false
			if _is_observer_watched_raw(_db, str(a.id)) or _is_observer_watched_raw(_db, str(b.id)):
				capture_spectator_replay(
					_gd,
					_db,
					_builds,
					a,
					b,
					place,
					year,
					season,
					str(winner.id),
					is_lethal,
					float(duel.get("chance", 0.5)),
					float(duel.get("roll", 0.0)),
					"world_duel",
					"reenactment",
					seed_str,
					duel_eid
				)
			if is_lethal:
				soa_has_deaths = true
				news.append_array(
					npc_death(
						loser,
						year,
						season,
						"Tử trận",
						"duel",
						str(winner.id),
						"tick_duel_kill",
						{"a": winner.id, "b": loser.id, "place": place},
						null,
						inh_idx
					)
				)
				_dec_death_counts(
					loser,
					max_realm_idx,
					place_region,
					heads_by_region,
					nonplayer_heads_by_region,
					region_pop_count,
					sect_realm_counts
				)
			if gap == INF:
				var pa: float = float(a.get("power", 1.0))
				var pb: float = float(b.get("power", 1.0))
				gap = 0.0 if minf(pa, pb) >= float(Ties.cfg(_gd).get("rival_power_ratio", 2.0)) * maxf(pa, pb) else INF
			if Ties.enabled(_gd) and gap <= float(Ties.cfg(_gd).rival_gap):
				TieTick.enqueue(
					_db,
					{
						"kind": "soft",
						"holder": str(a.id),
						"other": str(b.id),
						"sk": "rival",
						"delta": int(Ties.cfg(_gd).delta.close_fight_rival),
						"cause": {"kind": "fight", "event": str(news[-1])}
					}
				)
	if do_trace: trace.append("S5_duels")
	if do_prof:
		prof["S5_duels"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S5_duels", _db, rng, hook_ctx)

	# --- S6: MapProduction -> Provinces -> CaveAbode -> BeastKeeper -> MapChange ---
	if has_meta:
		MapProduction.season(_gd, _db, season == 0, true, region_pop_count, true)
		if do_trace: trace.append("S6_map_prod")
		if do_prof:
			prof["S6_map_prod"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S6_map_prod", _db, rng, hook_ctx)
		Provinces.season(_gd, _db, season, year, true)
		if do_trace: trace.append("S6_provinces")
		if do_prof:
			prof["S6_provinces"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S6_provinces", _db, rng, hook_ctx)
		if money != null:
			CaveAbode.npc_season(_gd, _db, money, seed_str, abs_season, soa_loose_recs)
		if do_trace: trace.append("S6_abode")
		if do_prof:
			prof["S6_abode"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S6_abode", _db, rng, hook_ctx)
		if money != null:
			BeastKeeper.npc_season(_gd, _db, money, s6_npc_beasts)
		if do_trace: trace.append("S6_beasts")
		if do_prof:
			prof["S6_beasts"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S6_beasts", _db, rng, hook_ctx)
		news.append_array(MapChange.season(_db, year, season, seed_str))
		if do_trace: trace.append("S6_map_change")
		if do_prof:
			prof["S6_map_change"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S6_map_change", _db, rng, hook_ctx)
	else:
		if do_trace: trace.append_array(["S6_map_prod", "S6_provinces", "S6_abode"])
		if do_prof:
			prof["S6_map_prod"] = 0
			prof["S6_provinces"] = 0
			prof["S6_abode"] = 0
			t0 = Time.get_ticks_usec()
		if do_hook:
			for sn in ["S6_map_prod", "S6_provinces", "S6_abode"]: active_hook.call(sn, _db, rng, hook_ctx)
		if money != null:
			BeastKeeper.npc_season(_gd, _db, money, s6_npc_beasts)
		if do_trace: trace.append_array(["S6_beasts", "S6_map_change"])
		if do_prof:
			prof["S6_beasts"] = Time.get_ticks_usec() - t0
			prof["S6_map_change"] = 0
			t0 = Time.get_ticks_usec()
		if do_hook:
			for sn in ["S6_beasts", "S6_map_change"]: active_hook.call(sn, _db, rng, hook_ctx)

	# --- S7: Regional Economy & Money ---
	if has_meta and money != null:
		WorldEconomy._sync_regions(_db)
		var shared_econ_idx: Dictionary = WorldEconomy.build_market_index(_db, heads_by_region, sect_realm_counts)
		shared_econ_idx.merge(
			{
				"regions_synced": true,
				"nonplayer_heads_by_region": nonplayer_heads_by_region,
				"soa_recs": soa_recs,
				"soa_rl": soa_rl,
				"soa_sect": soa_sect,
				"soa_reg": soa_reg,
				"soa_s5": soa_s5,
				"soa_r5": soa_r5,
				"soa_slot": soa_slot,
				"soa_sect_ids": soa_sect_ids,
				"soa_reg_ids": soa_reg_ids,
				"soa_sid_to_idx": soa_sid_to_idx,
				"soa_has_deaths": soa_has_deaths,
				"use_econ_soa": true,
				"prov_econ_cache": Provinces.last_econ_cache(_db)
			},
			true
		)
		WorldEconomy.season(_gd, _db, money, shared_econ_idx)
		if do_trace: trace.append("S7_economy")
		if do_prof:
			prof["S7_economy"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if do_hook: active_hook.call("S7_economy", _db, rng, hook_ctx)
		last_money = WorldMoney.season(_gd, _db, money, year, season, shared_econ_idx)
		if _db.is_econ_dirty():
			if _db.is_people_soa_ready():
				_db.flush_econ_fields_and_sync_s2(soa_slot, soa_recs)
				_s2.s2_saw_econ_dirty = false
			else:
				_db.flush_econ_fields()
			_db.clear_econ_mult()
			WorldMoney._soa_mult_buf = PackedFloat64Array()
		elif _db.is_people_soa_ready():
			_s2.s2_saw_econ_dirty = false
			_db.refresh_s2_prov_sb_from_soa(soa_slot, soa_recs)
		if _db.is_people_soa_ready():
			if bool(shared_econ_idx.get("has_deserted", false)):
				var des_si: Dictionary = {}
				for sid_d in shared_econ_idx.get("deserted_sects", {}):
					var si_d: int = int(soa_sid_to_idx.get(str(sid_d), -1))
					if si_d >= 0:
						des_si[si_d] = true
				for k in soa_slot.size():
					if (
						soa_rl[k] == 0
						and des_si.has(soa_sect[k])
						and str((soa_recs[k] as Dictionary).get("sect_id", "")) == ""
					):
						_db.mark_s2_dirty_slot(soa_slot[k])
		var t_s7b: int = Time.get_ticks_usec() if do_prof else 0
		if do_prof: prof["S7a_money"] = t_s7b - t0
		if do_hook: active_hook.call("S7a_money", _db, rng, hook_ctx)
		var auc_seed: int = int(seed_str) if seed_str.is_valid_int() else int(RngUtils.stable_hash(seed_str))
		news.append_array(
			_MarketAuctions.tick_world_season(
				_gd, _db, money, year, season, auc_seed, player_id, _builds, shared_econ_idx
			)
		)
		if do_trace: trace.append("S7_money")
		if do_prof:
			var t_s7_end: int = Time.get_ticks_usec()
			prof["S7b_auctions"] = t_s7_end - t_s7b
			prof["S7_money"] = t_s7_end - t0
			t0 = t_s7_end
		if do_hook: active_hook.call("S7b_auctions", _db, rng, hook_ctx)
	else:
		if do_trace: trace.append_array(["S7_economy", "S7_money"])
		if do_prof:
			prof["S7_economy"] = 0
			prof["S7a_money"] = 0
			prof["S7b_auctions"] = 0
			prof["S7_money"] = 0
			t0 = Time.get_ticks_usec()
		if do_hook:
			for sn in ["S7_economy", "S7a_money", "S7b_auctions"]: active_hook.call(sn, _db, rng, hook_ctx)

	# --- S8 Pre-pass: w_npc_arcs & actor_claims stale/dead cleanup (ADR-0017 Decision 5.1) ---
	var s8_cleaned_claims: int = cleanup_stale_actor_claims(_db, abs_season)
	var s8_arcs_rec: Dictionary = ensure_npc_arcs(_db)
	_tick_claims_ctx = {"abs_season": abs_season, "year": year, "season": season, "arcs_rec": s8_arcs_rec, "actor_claims": s8_arcs_rec.get("actor_claims", {}), "cleaned_stale": s8_cleaned_claims}
	if do_hook: active_hook.call("S8_claims_prepass", _db, rng, hook_ctx)

	# --- S8: NPC Interaction housekeeping & EventEngine off-screen NPC season ---
	var s8_t0: int = Time.get_ticks_usec() if do_prof else 0
	var s8_events: Array = InteractionService.tick_world_season(_gd, _db, abs_season, year, season, player_id)
	if do_prof:
		prof["S8_interaction"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	news.append_array(s8_events)
	if do_hook: active_hook.call("S8_interaction", _db, rng, hook_ctx)
	if event_engine != null:
		var seed_for_ev: String = seed_str if seed_str != "" else "0"
		var game_seed: int = int(seed_for_ev) if seed_for_ev.is_valid_int() else int(RngUtils.stable_hash(seed_for_ev))
		var ev_ids: Array = event_engine.run_npc_season(rng, year, season, game_seed, player_id)
		news.append_array(ev_ids)
		s8_events.append_array(ev_ids)
	if do_prof:
		prof["S8_event_engine"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S8_event_engine", _db, rng, hook_ctx)
	var swe_ids: Array = _ScriptedWorldEvents.tick_season(_db, _gd, rng, year, season, news, _builds)
	if do_prof:
		prof["S8_scripted"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	if not swe_ids.is_empty(): s8_events.append_array(swe_ids)
	if do_hook: active_hook.call("S8_scripted", _db, rng, hook_ctx)
	var cl_ids: Array = _CastLifeEngine.tick_season(_db, _gd, rng, year, season, news, _builds, ratings, player_id)
	if do_prof:
		prof["S8_cast_life"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	if not cl_ids.is_empty(): s8_events.append_array(cl_ids)
	if do_hook: active_hook.call("S8_cast_life", _db, rng, hook_ctx)
	var era_eid: String = _tick_living_era_chronicle(year, season, seed_str, news)
	if era_eid != "": s8_events.append(era_eid)
	if do_hook: active_hook.call("S8_living_era", _db, rng, hook_ctx)
	var eg_ids: Array = _EvergreenWorldCycles.tick_season(_db, _gd, year, season, seed_str, news, _builds, player_id)
	if not eg_ids.is_empty(): s8_events.append_array(eg_ids)
	if do_prof:
		prof["S8_evergreen"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S8_evergreen", _db, rng, hook_ctx)
	# Procedural annual marriages start on the first live gameplay Spring (Year 1201+);
	# Year 1200 Season 0 already ran worldgen pair_worldgen_marriages and must keep Tick 0 S2 deferred ages intact.
	if season == 0 and year > 1200:
		var pm_news: Array = []
		var pm_ids: Array = _demographics.tick_procedural_marriages(year, season, seed_str, pm_news)
		if not pm_ids.is_empty(): s8_events.append_array(pm_ids)
		for peid in pm_news:
			var pev: Dictionary = _db.peek_record("events", str(peid))
			var pdata: Variant = pev.get("data", {})
			var is_pm_news: bool = bool(
				pev.get("news", pdata.get("news", false) if pdata is Dictionary else false)
			)
			if is_pm_news: news.append(peid)
	if do_prof:
		prof["S8_marriages"] = Time.get_ticks_usec() - s8_t0
		s8_t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S8_marriages", _db, rng, hook_ctx)

	# --- S8.3: All-Agent NPC Agency, Travel & Co-Location Encounters (ADR-0017 Decision 5.1) ---
	last_s8_3_timing = {"eval_ms": 0.0, "travel_ms": 0.0, "coloc_ms": 0.0, "arcs_ms": 0.0, "total_s8_3_ms": 0.0}
	var has_agency_cfg: bool = (
		_gd != null
		and _gd.registry != null
		and _gd.registry.has_file("npc_agency")
		and not _gd.npc_agency().is_empty()
	)
	if has_agency_cfg:
		var seed_for_ag: String = seed_str if seed_str != "" else "0"
		var ag_seed: int = int(seed_for_ag) if seed_for_ag.is_valid_int() else int(RngUtils.stable_hash(seed_for_ag))
		var s8_3_ctx: Dictionary = {"year": year, "season": season, "player_id": player_id, "ticker": self, "ratings": ratings, "money": money, "actor_claims": _tick_claims_ctx.get("actor_claims", {}), "arcs_rec": _tick_claims_ctx.get("arcs_rec", {})}
		var s8_3_res: Dictionary = _NpcAgencyEngine.tick_season(_db, _gd, abs_season, ag_seed, s8_3_ctx)
		var s8_3_eids_v: Variant = s8_3_res.get("event_ids", null)
		if s8_3_eids_v is Array and not (s8_3_eids_v as Array).is_empty():
			var ev_tbl_s8: Dictionary = _db.table_view("events")
			for raw_s8_eid in s8_3_eids_v as Array:
				var ev_s8_v: Variant = ev_tbl_s8.get(raw_s8_eid, null)
				if ev_s8_v is Dictionary:
					var ev_s8_t: String = str((ev_s8_v as Dictionary).get("type", ""))
					if ev_s8_t == "npc_agency" or ev_s8_t == "milestone_intent" or ev_s8_t == "milestone_outcome":
						continue
				s8_events.append(raw_s8_eid)
		var s8_3_timing_v: Variant = s8_3_res.get("timing", null)
		if s8_3_timing_v is Dictionary:
			last_s8_3_timing = (s8_3_timing_v as Dictionary).duplicate()
		else:
			last_s8_3_timing = {}
		last_s8_3_timing["arrived_count"] = int(s8_3_res.get("arrived_count", 0))
		last_s8_3_timing["traveled_started"] = int(s8_3_res.get("traveled_started", 0))
		last_s8_3_timing["encounters"] = int(s8_3_res.get("encounters", 0))
		last_s8_3_timing["duels"] = int(s8_3_res.get("duels", 0))
		last_s8_3_timing["deaths"] = int(s8_3_res.get("deaths", 0))
		last_s8_3_timing["milestones_started"] = int(s8_3_res.get("milestones_started", 0))
		last_s8_3_timing["milestones_resolved"] = int(s8_3_res.get("milestones_resolved", 0))
		if do_prof:
			prof["S8_3_agency"] = Time.get_ticks_usec() - s8_t0
			prof["S8_3_eval_us"] = int(roundf(float(last_s8_3_timing.get("eval_ms", 0.0)) * 1000.0))
			prof["S8_3_travel_us"] = int(roundf(float(last_s8_3_timing.get("travel_ms", 0.0)) * 1000.0))
			prof["S8_3_coloc_us"] = int(roundf(float(last_s8_3_timing.get("coloc_ms", 0.0)) * 1000.0))
			prof["S8_3_arcs_us"] = int(roundf(float(last_s8_3_timing.get("arcs_ms", 0.0)) * 1000.0))
			prof["S8_3_timing"] = last_s8_3_timing.duplicate()
			s8_t0 = Time.get_ticks_usec()
	elif do_prof:
		prof["S8_3_agency"] = 0
		prof["S8_3_timing"] = last_s8_3_timing.duplicate()
	if do_hook: active_hook.call("S8_3_agency", _db, rng, hook_ctx)

	if not s8_events.is_empty():
		var s8_seen := {}
		var ev_tbl_nat: Dictionary = _db.table_view("events")
		var tree_ref: DaoDoTree = _builds.dao_do_tree() if _builds != null else null
		for raw_eid in s8_events:
			var ev_nat_v: Variant = ev_tbl_nat.get(raw_eid if raw_eid is String else str(raw_eid), null)
			if not (ev_nat_v is Dictionary):
				continue
			var ev_nat: Dictionary = ev_nat_v as Dictionary
			if str(ev_nat.get("type", "")) == "npc_agency":
				continue
			var ev_ppl_v: Variant = ev_nat.get("people")
			if ev_ppl_v is Array:
				for raw_pid in ev_ppl_v as Array:
					var spid: String = raw_pid if raw_pid is String else str(raw_pid)
					if spid == "" or s8_seen.has(spid):
						continue
					s8_seen[spid] = true
					var prec: Dictionary = _db.peek_record("people", spid)
					if int(prec.get("realm_index", 0)) >= 2 and str(prec.get("natal_item_id", "")) != "":
						BuildGenerator.sync_natal_pause(_db, _gd, tree_ref, spid, abs_season)
	if do_prof: prof["S8_natal_sync"] = Time.get_ticks_usec() - s8_t0
	if do_trace: trace.append("S8_interact_events")
	if do_prof:
		prof["S8_interact_events"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S8_natal_sync", _db, rng, hook_ctx)

	# --- S8b: NPC Relationships ---
	news.append_array(TieTick.run(_gd, _db, abs_season))
	if do_trace: trace.append("S8b_ties")
	if do_prof:
		prof["S8b_ties"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S8b_ties", _db, rng, hook_ctx)

	# --- S9 / S10 ---
	if do_trace: trace.append("S9_traits")
	if do_prof:
		prof["S9_traits"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S9_traits", _db, rng, hook_ctx)
	if do_trace: trace.append("S10_news")
	if do_prof:
		prof["S10_news"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S10_news", _db, rng, hook_ctx)

	# --- S10b: Dynamic Ages, Great Powers, Ruins & Annual Series (#52 Rule 24) ---
	if has_meta:
		var season_eids: Array = []
		season_eids.append_array(news)
		season_eids.append_array(s8_events)
		var s10b_acc: Dictionary = _DynamicAges.collect_season_stats_and_ht_falls(
			_db,
			year,
			season,
			s4_born.size(),
			SectPolitics.last_war_deaths,
			SectPolitics.last_war_dead_recs,
			int(last_s8_3_timing.get("deaths", 0)),
			season_eids,
			last_money,
			money,
			_gd
		)
		var ht_ruin_eids: Array = s10b_acc.get("event_ids", []) as Array
		if not ht_ruin_eids.is_empty():
			news.append_array(ht_ruin_eids)
		_DynamicAges.accumulate_season(_db, s10b_acc.get("stats", {}) as Dictionary)
		if season == 0:
			var s10b_pre := {
				"heads_by_region": heads_by_region,
				"sect_realm_counts": sect_realm_counts,
				"s8_events": s8_events,
			}
			var s10b_events: Array = _DynamicAges.tick_annual_spring(_db, year, money, _gd, s10b_pre)
			if not s10b_events.is_empty():
				news.append_array(s10b_events)
	if do_prof:
		var s10b_us: int = Time.get_ticks_usec() - t0
		prof["S10b_ages"] = s10b_us
		prof["S10b_dynamic_ages"] = s10b_us
		t0 = Time.get_ticks_usec()
	if do_hook: active_hook.call("S10b_dynamic_ages", _db, rng, hook_ctx)

	# --- S11: Staggered 4-season compaction & pruning (Cycle 9 #10, ADR-0014 Rule 19) ---
	# Spring (0): dead-stranger stubbing, event pruning, watch-retained snapshot.
	# Summer (1): dead/unowned mundane item GC & expired event-state cleanup.
	# Autumn (2): living-NPC unequipped item clutter compaction (4-year sharded) & dead-kids sweep.
	# Winter (3): dead cast/history record slimming (4-year sharded) & old auction pruning.
	last_pruned_events = 0
	last_compacted_people = 0
	last_pruned_auctions = 0
	if season == 0:
		var s11_ctx := {}
		last_compacted_people = _Pruning.compact_dead_strangers(
			_db,
			year,
			player_id,
			int(cfg.get("retain_full_years", 10)),
			_demographics.tick_met_set,
			past_ties,
			protected_person_ids,
			s11_ctx,
			30,
			false
		)
		var agency_keep_years: int = int(cfg.get("npc_agency_keep_years", 10))
		if _gd != null and _gd.registry != null and _gd.registry.has_file("npc_agency"):
			var agency_cfg: Dictionary = _gd.file("npc_agency")
			if agency_cfg.has("npc_agency_keep_years"):
				agency_keep_years = int(agency_cfg.get("npc_agency_keep_years", agency_keep_years))
		agency_keep_years = maxi(1, agency_keep_years)
		last_pruned_events = _Pruning.prune_old_events(
			_db,
			year,
			player_id,
			int(cfg.get("news_keep_years", 50)),
			_demographics.tick_met_set,
			past_ties,
			protected_person_ids,
			s11_ctx,
			agency_keep_years
		)
		_record_s11_watch_retained(
			_db, year, player_id, int(cfg.get("news_keep_years", 50)), agency_keep_years, int(cfg.get("retain_full_years", 10)), s11_ctx
		)
	elif season == 1:
		var lost_decay_yrs_s1: int = 30
		if _gd != null and _gd.registry != null and _gd.registry.has_file("items_rarity"):
			lost_decay_yrs_s1 = maxi(1, int(_gd.file("items_rarity").get("lost_decay_years", 30)))
		_db.gc_mundane_dead_and_unowned_items(year, lost_decay_yrs_s1)
		_Pruning.prune_expired_event_state(_db, abs_season, player_id)
	elif season == 2:
		var clutter_shard: int = posmod(year, _Pruning._S11_SHARD_BUCKETS)
		_Pruning.compact_living_npc_item_clutter(
			_db,
			player_id,
			_Pruning._LIVING_NPC_UNEQUIPPED_CAP,
			_Pruning._LIVING_CAST_UNEQUIPPED_CAP,
			clutter_shard,
			_Pruning._S11_SHARD_BUCKETS
		)
		_db.sweep_dead_kids_index()
	elif season == 3:
		_db.ensure_dead_index()
		var dead_uncomp_sz: int = _db.dead_uncompacted_view().size()
		var cast_shard: int = posmod(year, _Pruning._S11_SHARD_BUCKETS) if dead_uncomp_sz >= _Pruning._S11_SHARD_MIN_SIZE else -1
		_Pruning.compact_dead_cast_records(
			_db,
			year,
			maxi(int(cfg.get("retain_full_years", 10)), _Pruning._DEAD_CAST_RETAIN_YEARS),
			{},
			cast_shard,
			_Pruning._S11_SHARD_BUCKETS if cast_shard >= 0 else 1
		)
		last_pruned_auctions = _Pruning.prune_old_auctions(_gd, _db, abs_season)
	if do_trace: trace.append("S11_prune")
	if do_prof:
		prof["S11_prune"] = Time.get_ticks_usec() - t0
		prof["TOTAL"] = Time.get_ticks_usec() - t_total0
	if do_hook: active_hook.call("S11_prune", _db, rng, hook_ctx)
	_demographics.end_tick()
	return news


## Returns true if [param winner] is weaker than [param loser] (`defeated_by_lesser` -> `"humbled"` trait).
func duel_is_underdog(winner: Dictionary, loser: Dictionary) -> bool:
	if ratings != null and ratings.enabled():
		return ratings.rating_of(str(winner.id)) < ratings.rating_of(str(loser.id))
	return float(winner.get("power", 0.0)) < float(loser.get("power", 0.0))


## Computes the world-duel kill probability for [param winner] defeating [param loser].
func duel_kill_chance(winner: Dictionary, loser: Dictionary, cfg: Dictionary = {}) -> float:
	var tick_cfg: Dictionary = cfg if not cfg.is_empty() else _gd.world_gen().tick
	var base_p: float = float(tick_cfg.get("duel_kill_p", 0.0))
	var max_p: float = float(tick_cfg.get("duel_kill_p_max", 0.25))
	if base_p <= 0.0:
		return 0.0
	if ratings != null and ratings.enabled():
		var delta_r: float = ratings.rating_of(str(winner.id)) - ratings.rating_of(str(loser.id))
		return minf(
			base_p * pow(10.0, clampf(delta_r / maxf(float(tick_cfg.get("elo_kill_scale", 800.0)), 1e-6), -2.0, 2.0)),
			max_p
		)
	return minf(base_p * float(winner.get("power", 1.0)) / maxf(float(loser.get("power", 1.0)), 1.0), max_p)


## The cultivation_speed_pct an NPC record's tie rows give (0 for most people).
static func tie_cult_pct(p: Dictionary) -> float:
	var v: float = 0.0
	for r in p.get("tie_rows", []):
		if str(r.get("stat", "")) == "cultivation_speed_pct":
			v += float(r.get("value", 0.0))
	return v


## Deterministic post-1349 living-era schedule (FP-73a).
## Returns the scheduled era index (>= 0) when [param year] is a scheduled living-era year
## for [param seed_str] (first era in 1355..1365, then every 25..35 years), else -1.
## Zero RNG calls; purely hashed from [param seed_str].
static func living_era_index_for_year(seed_str: String, year: int) -> int:
	if year < LIVING_ERA_START_YEAR:
		return -1
	var s_key: String = seed_str if seed_str != "" else "default"
	var span: int = LIVING_ERA_MAX_GAP - LIVING_ERA_MIN_GAP + 1
	var cur_y: int = LIVING_ERA_START_YEAR + 5 + int(RngUtils.stable_hash("%s:era_gap:0" % s_key) % span)
	var idx: int = 0
	while cur_y < year:
		idx += 1
		cur_y += LIVING_ERA_MIN_GAP + int(RngUtils.stable_hash("%s:era_gap:%d" % [s_key, idx]) % span)
	return idx if cur_y == year else -1


## Returns the next scheduled post-1349 living-era year strictly after [param after_year] for [param seed_str].
static func next_living_era_year(seed_str: String, after_year: int) -> int:
	var s_key: String = seed_str if seed_str != "" else "default"
	var span: int = LIVING_ERA_MAX_GAP - LIVING_ERA_MIN_GAP + 1
	var cur_y: int = LIVING_ERA_START_YEAR + 5 + int(RngUtils.stable_hash("%s:era_gap:0" % s_key) % span)
	var idx: int = 0
	while cur_y <= after_year:
		idx += 1
		cur_y += LIVING_ERA_MIN_GAP + int(RngUtils.stable_hash("%s:era_gap:%d" % [s_key, idx]) % span)
	return cur_y


func _tick_living_era_chronicle(year: int, season: int, seed_str: String, news: Array) -> String:
	if season != 0 or year < LIVING_ERA_START_YEAR or _db == null or _gd == null:
		return ""
	var era_idx: int = living_era_index_for_year(seed_str, year)
	if era_idx < 0:
		return ""
	var state_rec: Dictionary = _db.get_record("world", LIVING_ERA_STATE_ID)
	var fired: Dictionary = Dictionary(state_rec.get("fired", {})).duplicate(true) if not state_rec.is_empty() else {}
	var yr_k: String = str(year)
	if fired.has(yr_k):
		return ""
	var s_key: String = seed_str if seed_str != "" else "default"
	var start_kind: int = (int(RngUtils.stable_hash("%s:era_offset" % s_key) % 4) + era_idx) % 4
	var payload: Dictionary = {}
	for attempt in 4:
		var k_i: int = (start_kind + attempt) % 4
		match k_i:
			0:
				payload = _build_era_dao_congress(year, season)
			1:
				payload = _build_era_apex_cultivator(year, season)
			2:
				payload = _build_era_spirit_vein_surge(year, season, s_key, era_idx)
			3:
				payload = _build_era_frontier_omen(year, season, s_key, era_idx)
		if not payload.is_empty():
			break
	if payload.is_empty():
		return ""
	var ev_type: String = str(payload.type)
	var tkey: String = str(payload.text_key)
	var tparams: Dictionary = Dictionary(payload.text_params)
	var eid: String = _db.log_event(
		year,
		season,
		ev_type,
		str(payload.text),
		Array(payload.people),
		Array(payload.places),
		[],
		{
			"news": true,
			"newsworthy": true,
			"era_index": era_idx,
			"text_key": tkey,
			"text_params": tparams,
		}
	)
	var ev_rec: Dictionary = _db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = tkey
		ev_rec["text_params"] = tparams.duplicate(true)
	fired[yr_k] = ev_type
	_db.put("world", {"id": LIVING_ERA_STATE_ID, "fired": fired})
	WorldLedgers.record_era(_db, {
		"source_id": "w_living_eras:%d:%s" % [year, ev_type],
		"era_id": "%s_%d" % [ev_type, year],
		"kind": ev_type,
		"year": year,
		"season": season,
		"start_year": year,
		"end_year": year,
		"people": Array(payload.people),
		"places": Array(payload.places),
		"event_id": eid,
		"tier": "living_era",
		"title": str(payload.text),
		"text": str(payload.text),
		"text_vi": str(payload.text),
		"text_en": str(payload.text),
	})
	if news != null:
		news.append(eid)
	return eid


func _build_era_dao_congress(year: int, season: int) -> Dictionary:
	var sect_scores: Dictionary = {}
	for raw_p in _db.living():
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("is_beast", false)):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid == "":
			continue
		var rl: int = int(p.get("realm_index", 0))
		sect_scores[sid] = int(sect_scores.get(sid, 0)) + 10 + (40 if rl >= 3 else (15 if rl >= 2 else 0))
	var best_great: Dictionary = {}
	var best_great_score: int = -1
	var best_any: Dictionary = {}
	var best_any_score: int = -1
	var sects_sorted: Array = _db.all("sects")
	sects_sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	for s_rec in sects_sorted:
		if str(s_rec.get("status", "active")) != "active":
			continue
		var sid: String = str(s_rec.get("id", ""))
		var sc: int = int(sect_scores.get(sid, 0))
		if str(s_rec.get("kind", "")) == "great":
			if sc > best_great_score:
				best_great_score = sc
				best_great = s_rec
		if sc > best_any_score:
			best_any_score = sc
			best_any = s_rec
	var chosen: Dictionary = best_great if not best_great.is_empty() else best_any
	if chosen.is_empty():
		return {}
	var chosen_id: String = str(chosen.get("id", ""))
	var chosen_name: String = str(chosen.get("name", chosen_id))
	var hq_id: String = str(chosen.get("hq_place_id", ""))
	var hq_rec: Dictionary = _db.get_record("places", hq_id) if hq_id != "" else {}
	var place_name: String = str(hq_rec.get("name", hq_id)) if not hq_rec.is_empty() else chosen_name
	return {
		"type": "era_dao_congress",
		"text_key": "history.era_dao_congress",
		"text_params": {
			"year": year,
			"season": season,
			"sect": chosen_name,
			"sect_id": chosen_id,
			"place": place_name,
			"place_id": hq_id,
		},
		"text": "Năm %d, %s mở Đại Hội Luận Đạo tại %s, quy tụ trưởng lão khắp Cửu Châu cùng biện luận đại đạo." % [year, chosen_name, place_name],
		"people": [],
		"places": [hq_id] if hq_id != "" else [],
	}


func _build_era_apex_cultivator(year: int, season: int) -> Dictionary:
	var best_p: Dictionary = {}
	var best_rank: int = -1
	var best_pow: float = -1.0
	var best_id: String = ""
	for raw_p in _db.living():
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		var rl: int = int(p.get("realm_index", 0))
		var st: int = int(p.get("stage", 0))
		var rk: int = rl * 100 + st
		var pw: float = float(p.get("power", 0.0))
		if rk > best_rank or (rk == best_rank and (pw > best_pow or (is_equal_approx(pw, best_pow) and (best_id == "" or pid < best_id)))):
			best_rank = rk
			best_pow = pw
			best_id = pid
			best_p = p
	if best_p.is_empty():
		return {}
	var actor_name: String = str(best_p.get("name", best_id))
	var realm_lbl: String = _gd.realm_label(int(best_p.get("realm_index", 0)), int(best_p.get("stage", 0)))
	var loc_id: String = str(best_p.get("location_id", ""))
	var loc_rec: Dictionary = _db.get_record("places", loc_id) if loc_id != "" else {}
	var place_name: String = str(loc_rec.get("name", loc_id)) if not loc_rec.is_empty() else "Cửu Châu"
	return {
		"type": "era_apex_cultivator",
		"text_key": "history.era_apex_cultivator",
		"text_params": {
			"year": year,
			"season": season,
			"actor": actor_name,
			"actor_id": best_id,
			"realm": realm_lbl,
			"place": place_name,
			"place_id": loc_id,
		},
		"text": "Năm %d, uy áp chấn động thiên hạ của %s (%s) dâng trào tại %s, khai mở khí tượng một bậc trụ cột mới." % [year, actor_name, realm_lbl, place_name],
		"people": [best_id],
		"places": [loc_id] if loc_id != "" else [],
	}


func _build_era_spirit_vein_surge(year: int, season: int, s_key: String, era_idx: int) -> Dictionary:
	var vis: Array = []
	for pl in _db.all("places"):
		if not bool((pl as Dictionary).get("hidden", false)):
			vis.append(pl)
	if vis.is_empty():
		return {}
	vis.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var picked: Dictionary = vis[int(RngUtils.stable_hash("%s:era_vein:%d" % [s_key, era_idx]) % vis.size())] as Dictionary
	var pl_id: String = str(picked.get("id", ""))
	var pl_name: String = str(picked.get("name", pl_id))
	var reg_id: String = str(picked.get("region_id", ""))
	var reg_rec: Dictionary = _db.get_record("regions", reg_id) if reg_id != "" else {}
	var reg_name: String = str(reg_rec.get("name", reg_id)) if not reg_rec.is_empty() else "Cửu Châu"
	return {
		"type": "era_spirit_vein_surge",
		"text_key": "history.era_spirit_vein_surge",
		"text_params": {
			"year": year,
			"season": season,
			"place": pl_name,
			"place_id": pl_id,
			"region": reg_name,
			"region_id": reg_id,
		},
		"text": "Năm %d, linh mạch cổ xưa tại %s thuộc %s bỗng bộc phát linh triều, khơi dậy làn sóng tranh đoạt và thám hiểm mới." % [year, pl_name, reg_name],
		"people": [],
		"places": [pl_id],
	}


func _build_era_frontier_omen(year: int, season: int, s_key: String, era_idx: int) -> Dictionary:
	var regs: Array = _db.all("regions")
	if regs.is_empty():
		return {}
	regs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var reg: Dictionary = regs[int(RngUtils.stable_hash("%s:era_omen:%d" % [s_key, era_idx]) % regs.size())] as Dictionary
	var reg_id: String = str(reg.get("id", ""))
	var reg_name: String = str(reg.get("name", reg_id))
	var reg_places: Array = []
	for pl in _db.all("places"):
		var pd: Dictionary = pl as Dictionary
		if not bool(pd.get("hidden", false)) and str(pd.get("region_id", "")) == reg_id:
			reg_places.append(pd)
	var pl_id: String = ""
	var pl_name: String = reg_name
	if not reg_places.is_empty():
		reg_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		var pl_pick: Dictionary = reg_places[int(RngUtils.stable_hash("%s:era_omen_pl:%d" % [s_key, era_idx]) % reg_places.size())] as Dictionary
		pl_id = str(pl_pick.get("id", ""))
		pl_name = str(pl_pick.get("name", pl_id))
	return {
		"type": "era_frontier_omen",
		"text_key": "history.era_frontier_omen",
		"text_params": {
			"year": year,
			"season": season,
			"region": reg_name,
			"region_id": reg_id,
			"place": pl_name,
			"place_id": pl_id,
		},
		"text": "Năm %d, dị tượng hư không rung chuyển biên cảnh %s quanh %s, dấy lên lời đồn về một hồi biên cương kiếp nạn sắp giáng lâm." % [year, reg_name, pl_name],
		"people": [],
		"places": [pl_id] if pl_id != "" else [],
	}


## Advances the living world by [param count] seasons without a player. Returns `{year, season, news}`.
func advance_seasons(rng: RandomNumberGenerator, start_year: int, start_season: int, count: int) -> Dictionary:
	var spy: int = maxi(1, int(_gd.cultivation_rules().seasons_per_year))
	var y: int = start_year
	var s: int = start_season
	var news: Array = []
	for _i in maxi(0, count):
		s += 1
		if s >= spy:
			s = 0
			y += 1
		news.append_array(tick(rng, y, s))
	return {"year": y, "season": s, "news": news}


## An NPC dies of old age: delegates to [WorldTickerDemographics].
func old_age_death(
	p: Dictionary,
	year: int,
	season: int,
	living_list: Variant = null,
	inh_idx: Variant = null,
	money_opt: MoneyLedger = null
) -> Array:
	return _demographics.old_age_death(p, year, season, living_list, inh_idx, money_opt)


## An NPC dies of [param cause_key]: delegates to [WorldTickerDemographics].
func npc_death(
	p: Dictionary,
	year: int,
	season: int,
	cause: String,
	cause_key: String,
	killer: String,
	text_id: String,
	args: Dictionary,
	living_list: Variant = null,
	inh_idx: Variant = null,
	money_opt: MoneyLedger = null
) -> Array:
	return _demographics.npc_death(
		p, year, season, cause, cause_key, killer, text_id, args, living_list, inh_idx, money_opt
	)


## Public entry for sect leader succession when a player or NPC sect leader dies (Tick rule 9).
func settle_sect_leader(dead: Dictionary) -> String:
	return _demographics.settle_sect_leader(dead)


## Public entry for bereaving close living ties of [param dead] before S8b removes the dead's ties.
func bereave_close_ties(dead: Dictionary, year: int, season: int) -> void:
	_demographics.bereave_close_ties(dead, year, season)


## Living World Tick Formulas D: splits [param pool_size] across [param sects] given per-sect demands.
static func allocate_claims(sects: Array, demands: Dictionary, pool_size: int) -> Dictionary:
	return _Demographics.allocate_claims(sects, demands, pool_size)


## One new Qi Refining cultivator, age 16.
func new_cultivator(rng: RandomNumberGenerator, parent: Dictionary = {}, idx: Dictionary = {}) -> void:
	_demographics.new_cultivator(rng, parent, idx)


func _intake(
	rng: RandomNumberGenerator,
	cultivators: int,
	place_region: Dictionary = {},
	heads_by_region: Dictionary = {},
	nonplayer_heads_by_region: Dictionary = {},
	region_pop_count: Dictionary = {},
	sect_realm_counts: Dictionary = {},
	living_opt: Array = [],
	prebuilt_fam: Dictionary = {}
) -> Array:
	return _demographics.intake(
		rng,
		cultivators,
		place_region,
		heads_by_region,
		nonplayer_heads_by_region,
		region_pop_count,
		sect_realm_counts,
		living_opt,
		prebuilt_fam
	)


func _prune_old_auctions(abs_season: int) -> int:
	return _Pruning.prune_old_auctions(_gd, _db, abs_season)


func _ensure_s2_luts() -> void:
	_s2.ensure_s2_luts()


func _settled_places() -> Dictionary:
	return _demographics.settled_places()


func _is_home_ground(sect: Dictionary, person: Dictionary) -> bool:
	return _demographics.is_home_ground(sect, person)


func _is_sect_kin(sect: Dictionary, person: Dictionary) -> bool:
	return _demographics.is_sect_kin(sect, person)


func _log(year: int, season: int, type: String, texts: Dictionary, refs: Dictionary) -> String:
	return _demographics.log_event(year, season, type, texts, refs)


func _succeed_leader(dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	return _demographics.succeed_leader(dead, living_list, inh_idx)


func _run_s2_people_native(
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	abs_season: int,
	season_years: float,
	stage_chance: float,
	stage_chance_by_realm: PackedFloat64Array,
	waning_share: float,
	fated_bt_p: float,
	tp_ctx: Dictionary,
	tp_use_formula: bool,
	tp_gamma: float,
	tp_inv_mean_raw: float,
	tp_inv_mean_s: float,
	tp_m_lo: float,
	tp_m_hi: float,
	tp_curve_lut: PackedFloat64Array,
	tp_q_cache: Dictionary,
	has_traits_file: bool,
	waning_touches_slots: bool,
	update_power: bool,
	seed_str: String,
	player_id: String,
	texts: Dictionary,
	news: Array,
	money: MoneyLedger,
	cur_n_places: int,
	cur_n_sects: int,
	cur_n_regions: int,
	n_sects: int,
	n_regs: int,
	soa_sect_ids: PackedStringArray,
	has_econ_soa: bool,
	econ_recs: Array,
	econ_mults: PackedFloat64Array,
	econ_n: int,
	pslot_map: Dictionary,
	fam_share_s2: float,
	fam_min_age_s2: float,
	tree_ref_s2: DaoDoTree,
	batch_runner: Callable = Callable()
) -> Dictionary:
	return _s2.run_s2_people_native(
		rng,
		year,
		season,
		abs_season,
		season_years,
		stage_chance,
		stage_chance_by_realm,
		waning_share,
		fated_bt_p,
		tp_ctx,
		tp_use_formula,
		tp_gamma,
		tp_inv_mean_raw,
		tp_inv_mean_s,
		tp_m_lo,
		tp_m_hi,
		tp_curve_lut,
		tp_q_cache,
		has_traits_file,
		waning_touches_slots,
		update_power,
		seed_str,
		player_id,
		texts,
		news,
		money,
		cur_n_places,
		cur_n_sects,
		cur_n_regions,
		n_sects,
		n_regs,
		soa_sect_ids,
		has_econ_soa,
		econ_recs,
		econ_mults,
		econ_n,
		pslot_map,
		fam_share_s2,
		fam_min_age_s2,
		tree_ref_s2,
		batch_runner
	)


## Non-perturbing raw check for whether [param pid] is currently watched in Observer Mode.
## Reads `db.table_view` directly so it never triggers `sync_age_slot` or `db.put`.
static func _is_observer_watched_raw(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	var p_raw: Variant = db.table_view("people").get(pid, null)
	if p_raw is Dictionary and bool((p_raw as Dictionary).get("observer_watched", false)):
		return true
	var obs_raw: Variant = db.table_view("world").get("w_observer_state", null)
	if obs_raw is Dictionary:
		var obs_d: Dictionary = obs_raw as Dictionary
		for list_key in ["watchlist_npcs", "memorials"]:
			var wl: Variant = obs_d.get(list_key, null)
			if wl is Array:
				for raw_entry in wl as Array:
					if _extract_observer_person_id(raw_entry) == pid:
						return true
			elif wl is Dictionary and (wl as Dictionary).has(pid):
				return true
	return false


static func _sha256_hex_string(payload: String) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(payload.to_utf8_buffer())
	return hc.finish().hex_encode()


static func _compile_replay_build(
	gd: GameData, db: WorldDB, builds: BuildGenerator, person: Dictionary
) -> Dictionary:
	if (
		gd != null
		and gd.registry != null
		and gd.registry.has_file("combat_engine")
		and gd.registry.has_file("combat_library")
	):
		var c: Character = Character.from_dict(person)
		var tree: DaoDoTree = builds.dao_do_tree() if builds != null else null
		var sh: StatSheet = StatSheet.build_combat(c, gd, db, tree)
		var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, [], {"for_ranking": true})
		var pay: Dictionary = Diagrams.panel_payload(gd, c, sh)
		if not pay.is_empty():
			bf["diagram"] = pay
		return bf.duplicate(true)
	return {
		"id": str(person.get("id", "")),
		"name": str(person.get("name", "")),
		"realm_index": int(person.get("realm_index", 0)),
		"stage": int(person.get("stage", 0)),
		"power": float(person.get("power", 1.0)),
		"equipped": Array(person.get("equipped", [])).duplicate(true),
	}


## Captures an immutable pre-settlement spectator replay descriptor into `world:w_observer_state.replay_descriptors`
## (ring-buffer capped at 32 / `observer_mode.json` `caps.replay_ring`) without consuming any `rng` draw
## or modifying any simulation table or combat outcome (ADR-0017 Decision 4).
static func capture_spectator_replay(
	gd: GameData,
	db: WorldDB,
	builds: BuildGenerator,
	a: Dictionary,
	b: Dictionary,
	place_id: String,
	year: int,
	season: int,
	winner_id: String,
	lethal: bool,
	chance: float,
	roll: float,
	situation: String = "world_duel",
	replay_kind: String = "reenactment",
	seed_str: String = "",
	cause_ref: String = ""
) -> Dictionary:
	if db == null or a.is_empty() or b.is_empty():
		return {}
	var a_id: String = str(a.get("id", "")).strip_edges()
	var b_id: String = str(b.get("id", "")).strip_edges()
	if a_id == "" or b_id == "":
		return {}
	var build_a: Dictionary = _compile_replay_build(gd, db, builds, a)
	var build_b: Dictionary = _compile_replay_build(gd, db, builds, b)
	var build_fp_a: String = _sha256_hex_string(JSON.stringify(build_a, "", true, true))
	var build_fp_b: String = _sha256_hex_string(JSON.stringify(build_b, "", true, true))
	var seed_key: String = "%s|%s|%d|%d|%s|%s|%s" % [seed_str, situation, year, season, a_id, b_id, cause_ref]
	var fight_seed: int = int(RngUtils.stable_hash("replay_fight:" + seed_key))
	var replay_id: String = "rep_%d_%d_%s" % [year, season, str(RngUtils.stable_hash("replay_id:" + seed_key))]
	var desc := {
		"replay_id": replay_id,
		"replay_kind": replay_kind,
		"situation": situation,
		"a_id": a_id,
		"b_id": b_id,
		"place_id": place_id,
		"year": year,
		"season": season,
		"winner_id": winner_id,
		"lethal": lethal,
		"chance": chance,
		"roll": roll,
		"fight_seed": fight_seed,
		"build_a": build_a,
		"build_b": build_b,
		"build_fp_a": build_fp_a,
		"build_fp_b": build_fp_b,
		"cause_ref": cause_ref,
	}
	var ring_cap: int = 32
	if gd != null and gd.registry != null and gd.registry.has_file("observer_mode"):
		var caps_v: Variant = gd.file("observer_mode").get("caps", null)
		if caps_v is Dictionary:
			ring_cap = maxi(1, int((caps_v as Dictionary).get("replay_ring", 32)))
	var existing_obs_v: Variant = db.table_view("world").get("w_observer_state", null)
	var obs: Dictionary = (
		(existing_obs_v as Dictionary).duplicate()
		if existing_obs_v is Dictionary
		else {"id": "w_observer_state"}
	)
	obs["id"] = "w_observer_state"
	var descs: Array = Array(obs.get("replay_descriptors", [])).duplicate()
	descs.append(desc)
	if descs.size() > ring_cap:
		descs = descs.slice(descs.size() - ring_cap)
	obs["replay_descriptors"] = descs
	db.put("world", obs)
	return desc.duplicate(true)


static func _extract_observer_person_id(entry: Variant) -> String:
	return _Pruning.extract_observer_person_id(entry)


static func _collect_watched_or_memorial_ids(world_view: Dictionary, people_view: Dictionary, db: WorldDB = null) -> Dictionary:
	return _Pruning._PruningFast.collect_watched_people_fast(db, world_view, people_view)


static func _collect_non_watch_protected_entities_readonly(
	db: WorldDB, world_view: Dictionary, people_view: Dictionary, player_id: String
) -> Dictionary:
	var out: Dictionary = {}
	if player_id != "":
		out[player_id] = true
		_Pruning._add_met_list(out, people_view.get(player_id, null))
	var prior_ids: Dictionary = {}
	for w_key in world_view:
		if str(w_key) == "w_observer_state":
			continue
		var wrec_v: Variant = world_view[w_key]
		if not (wrec_v is Dictionary):
			continue
		var wrec: Dictionary = wrec_v as Dictionary
		var ld_id: String = str(wrec.get("last_death_player_id", ""))
		if ld_id != "":
			out[ld_id] = true
			prior_ids[ld_id] = true
		for pk in ["prior_player_ids", "prior_players", "prior_lives", "lives", "ancestors", "past_players"]:
			if wrec.get(pk, null) is Array:
				for entry in wrec[pk] as Array:
					_Pruning._mark_past_tie_entity(out, entry)
					_Pruning._mark_past_tie_entity(prior_ids, entry)
		if wrec.get("past_ties", null) is Array:
			for entry in wrec["past_ties"] as Array:
				_Pruning._mark_past_tie_entity(out, entry)
	for ppid in prior_ids:
		_Pruning._add_met_list(out, people_view.get(ppid, null))
	for pid_k in people_view:
		var prec_v: Variant = people_view[pid_k]
		if not (prec_v is Dictionary):
			continue
		var prec: Dictionary = prec_v as Dictionary
		if (
			bool(prec.get("is_player", false))
			or bool(prec.get("prior_player", false))
			or bool(prec.get("prior_life", false))
			or bool(prec.get("was_player", false))
		):
			var spid: String = str(pid_k)
			out[spid] = true
			_Pruning._add_met_list(out, prec)
	for raw_q in db.table_view("quests").values():
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q as Dictionary
		if str(q.get("status", "")) in ["completed", "failed", "expired", "abandoned", "cancelled"]:
			continue
		for fk in ["offerer_id", "target_id", "npc_id", "root_id"]:
			var fv: String = str(q.get(fk, ""))
			if fv != "":
				out[fv] = true
		_Pruning._add_scopes(out, q)
	for raw_st in db.table_view("event_stories").values():
		if not (raw_st is Dictionary) or str((raw_st as Dictionary).get("status", "")) != "active":
			continue
		var srec: Dictionary = raw_st as Dictionary
		var rid: String = str(srec.get("root_id", ""))
		if rid != "":
			out[rid] = true
		_Pruning._add_scopes(out, srec)
	for raw_fl in db.table_view("event_flags").values():
		if not (raw_fl is Dictionary):
			continue
		var sc_id: String = str((raw_fl as Dictionary).get("scope_id", ""))
		if sc_id != "" and sc_id != "world":
			out[sc_id] = true
	_Pruning._collect_world_ledger_person_ids(db, out)
	return out


static func _collect_tie_cause_events_readonly(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	for raw_t in db.table_view("ties").values():
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var soft_v: Variant = t.get("soft", null)
		if typeof(soft_v) == TYPE_DICTIONARY and not (soft_v as Dictionary).is_empty():
			_Pruning._mark_cause_event(out, soft_v)
		var debt_v: Variant = t.get("debt", null)
		if typeof(debt_v) == TYPE_DICTIONARY and not (debt_v as Dictionary).is_empty():
			_Pruning._mark_cause_event(out, debt_v)
		var feud_v: Variant = t.get("feud", null)
		if feud_v is Dictionary:
			for fk in feud_v as Dictionary:
				_Pruning._mark_cause_event(out, (feud_v as Dictionary)[fk])
		var hist_v: Variant = t.get("history", null)
		if hist_v is Array:
			for h in hist_v as Array:
				_Pruning._mark_cause_event(out, h)
		var causes_v: Variant = t.get("causes", null)
		if causes_v is Array:
			for raw_c in causes_v as Array:
				_Pruning._mark_cause_event(out, raw_c)
	return out


static func _collect_active_arc_refs_readonly(world_view: Dictionary) -> Dictionary:
	return _Pruning.collect_active_arc_refs_from_world(world_view)


static func _is_watch_only_retained_event(
	ev: Dictionary,
	eid: String,
	cur_year: int,
	news_keep_years: int,
	npc_agency_keep_years: int,
	player_id: String,
	watched_or_memorial: Dictionary,
	people_view: Dictionary,
	tie_cause_events: Dictionary,
	non_watch_protected: Dictionary,
	active_arc_ids: Dictionary,
	active_arc_event_ids: Dictionary
) -> bool:
	return _Pruning.is_watch_only_retained_event(
		ev,
		eid,
		cur_year,
		news_keep_years,
		npc_agency_keep_years,
		player_id,
		watched_or_memorial,
		people_view,
		tie_cause_events,
		non_watch_protected,
		active_arc_ids,
		active_arc_event_ids
	)


static func _collect_tied_people_readonly(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	for raw_t in db.table_view("ties").values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		if ta != "":
			out[ta] = true
		if tb != "":
			out[tb] = true
	return out


static func _collect_chronicle_or_bio_people_readonly(
	events_view: Dictionary, player_id: String
) -> Dictionary:
	var out: Dictionary = {}
	for raw_ev in events_view.values():
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var ev_people_v: Variant = ev.get("people", null)
		if not (ev_people_v is Array) or (ev_people_v as Array).is_empty():
			continue
		if _Pruning._is_event_chronicle_or_bio(ev, player_id):
			for raw_p in ev_people_v as Array:
				var sp: String = raw_p as String if raw_p is String else str(raw_p)
				if sp != "":
					out[sp] = true
	return out


static func _record_s11_watch_retained(
	db: WorldDB, year: int, player_id: String, _news_keep_years: int, _npc_agency_keep_years: int, dead_retain_full_years: int, s11_ctx: Dictionary = {}
) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	var world_view: Dictionary = db.table_view("world")
	var people_view: Dictionary = db.table_view("people")
	var watched_or_memorial: Dictionary = _collect_watched_or_memorial_ids(world_view, people_view, db)
	if watched_or_memorial.is_empty():
		_s11_watch_retained_by_db.erase(db_id)
		return
	var dead_watch_cands: Array[String] = []
	var ctx_prot: Dictionary = s11_ctx.get("protected_entities", {}) as Dictionary if s11_ctx.get("protected_entities") is Dictionary else {}
	if dead_retain_full_years > 0:
		for w_pid_v in watched_or_memorial:
			var w_pid: String = w_pid_v as String if w_pid_v is String else str(w_pid_v)
			if ctx_prot.has(w_pid):
				continue
			var prec_v: Variant = people_view.get(w_pid, null)
			if not (prec_v is Dictionary):
				continue
			var prec: Dictionary = prec_v as Dictionary
			if (
				bool(prec.get("alive", true)) or bool(prec.get("compacted", false))
				or bool(prec.get("is_player", false)) or bool(prec.get("prior_player", false))
				or bool(prec.get("prior_life", false)) or bool(prec.get("was_player", false))
			):
				continue
			var dy_v: Variant = prec.get("death_year", prec.get("died_year", null))
			if dy_v == null or not (dy_v is int or dy_v is float) or year - int(dy_v) <= dead_retain_full_years:
				continue
			if (
				str(prec.get("cast_key", "")) != "" or bool(prec.get("fixed", false))
				or str(prec.get("created_by", "")) in ["cast", "history"]
				or bool(prec.get("met_player", false)) or int(prec.get("attitude", 0)) != 0
				or bool(prec.get("divine_touched", false)) or _Pruning._has_durable_milestones(prec)
			):
				continue
			dead_watch_cands.append(w_pid)
	if dead_watch_cands.is_empty():
		_s11_watch_retained_by_db[db_id] = {"ref": weakref(db), "year": year, "dead": {}, "events": {}}
		return
	var use_tie_ix: bool = db.is_tie_index_ready()
	var use_ev_ix: bool = db.is_event_index_ready()
	var tied_people: Dictionary = {} if use_tie_ix else _collect_tied_people_readonly(db)
	var chronicle_bio_people: Dictionary = {} if use_ev_ix else _collect_chronicle_or_bio_people_readonly(db.table_view("events"), player_id)
	var survivors: Array[String] = []
	for w_pid in dead_watch_cands:
		if (tied_people.has(w_pid) if not use_tie_ix else (_Pruning._PruningFast.first_live_tie_rid(db, w_pid) != "")):
			continue
		if (chronicle_bio_people.has(w_pid) if not use_ev_ix else (_Pruning._PruningFast.classify_event_blocker(db, w_pid, player_id) != "")):
			continue
		survivors.append(w_pid)
	var watch_dead: Dictionary = {}
	if not survivors.is_empty():
		var non_watch_protected: Dictionary = _collect_non_watch_protected_entities_readonly(db, world_view, people_view, player_id)
		for w_pid in survivors:
			if not non_watch_protected.has(w_pid):
				watch_dead[w_pid] = true
	_s11_watch_retained_by_db[db_id] = {"ref": weakref(db), "year": year, "dead": watch_dead, "events": {}}


## Computes the canonical logical-age SHA-256 simulation projection hash for [param db] (ADR-0017).
## Strictly read-only: reads `table_view` and SoA logical age / deferred purse accessors without
## flushing dirty flags or mutating live dictionaries. Excludes `world:w_observer_state`, person
## `observer_watched` flags, lazy `aged_old`, `replay_descriptors`, dead records retained *solely*
## due to `watchlist_npcs` / `memorials` / `observer_watched` past S11 `dead_retain_full_years`,
## and old events retained solely due to `watchlist_npcs` / `memorials` / `observer_watched`.
static func sim_projection_hash(
	db: WorldDB,
	news_keep_years: int = 50,
	npc_agency_keep_years: int = 10,
	dead_retain_full_years: int = 10
) -> String:
	if db == null:
		return ""
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)

	var world_view: Dictionary = db.table_view("world")
	var people_view: Dictionary = db.table_view("people")
	var events_view: Dictionary = db.table_view("events")
	var player_id: String = db.player_id()

	var watched_or_memorial: Dictionary = _collect_watched_or_memorial_ids(world_view, people_view, db)
	var cur_year: int = 0
	var clock_v: Variant = world_view.get("w_clock", null)
	var ties_meta_v: Variant = world_view.get("w_ties", null)
	if clock_v is Dictionary and int((clock_v as Dictionary).get("season", 0)) > 0:
		@warning_ignore("integer_division")
		cur_year = int(int((clock_v as Dictionary).get("season", 0)) / 4)
	elif ties_meta_v is Dictionary and int((ties_meta_v as Dictionary).get("now", 0)) > 0:
		@warning_ignore("integer_division")
		cur_year = int(int((ties_meta_v as Dictionary).get("now", 0)) / 4)
	else:
		for ev_v in events_view.values():
			if ev_v is Dictionary:
				cur_year = maxi(cur_year, int((ev_v as Dictionary).get("year", 0)))

	var tie_cause_events: Dictionary = {}
	var non_watch_protected: Dictionary = {}
	var active_arc_ids: Dictionary = {}
	var active_arc_event_ids: Dictionary = {}
	var watch_only_retained_dead: Dictionary = {}
	var use_exact_s11_watch: bool = false
	var exact_s11_watch_events: Dictionary = {}
	var db_id_h: int = db.get_instance_id()
	if _s11_watch_retained_by_db.has(db_id_h):
		var s11_entry: Dictionary = _s11_watch_retained_by_db[db_id_h] as Dictionary
		var s11_wr: Variant = s11_entry.get("ref", null)
		if (
			s11_wr is WeakRef
			and is_same((s11_wr as WeakRef).get_ref(), db)
			and int(s11_entry.get("year", -1)) == cur_year
		):
			use_exact_s11_watch = true
			watch_only_retained_dead = s11_entry.get("dead", {}) as Dictionary
			exact_s11_watch_events = s11_entry.get("events", {}) as Dictionary
	if not use_exact_s11_watch and not watched_or_memorial.is_empty():
		tie_cause_events = _collect_tie_cause_events_readonly(db)
		non_watch_protected = _collect_non_watch_protected_entities_readonly(db, world_view, people_view, player_id)
		var arc_refs: Dictionary = _collect_active_arc_refs_readonly(world_view)
		active_arc_ids = arc_refs.get("arc_ids", {}) as Dictionary
		active_arc_event_ids = arc_refs.get("event_ids", {}) as Dictionary
		if dead_retain_full_years > 0:
			var tied_people: Dictionary = _collect_tied_people_readonly(db)
			var chronicle_bio_people: Dictionary = _collect_chronicle_or_bio_people_readonly(events_view, player_id)
			for w_pid_v in watched_or_memorial:
				var w_pid: String = str(w_pid_v)
				var prec_v: Variant = people_view.get(w_pid, null)
				if not (prec_v is Dictionary):
					continue
				var prec: Dictionary = prec_v as Dictionary
				if (
					bool(prec.get("alive", true))
					or bool(prec.get("compacted", false))
					or bool(prec.get("is_player", false))
					or bool(prec.get("prior_player", false))
					or bool(prec.get("prior_life", false))
					or bool(prec.get("was_player", false))
				):
					continue
				var dy_v: Variant = prec.get("death_year", prec.get("died_year", null))
				if dy_v == null or not (dy_v is int or dy_v is float) or cur_year - int(dy_v) <= dead_retain_full_years:
					continue
				if (
					str(prec.get("cast_key", "")) != ""
					or bool(prec.get("fixed", false))
					or str(prec.get("created_by", "")) in ["cast", "history"]
					or bool(prec.get("met_player", false))
					or int(prec.get("attitude", 0)) != 0
					or bool(prec.get("divine_touched", false))
					or _Pruning._has_durable_milestones(prec)
					or non_watch_protected.has(w_pid)
					or tied_people.has(w_pid)
					or chronicle_bio_people.has(w_pid)
				):
					continue
				watch_only_retained_dead[w_pid] = true

	var has_dirty_ages: bool = db.has_dirty_ages()
	var soa_ready: bool = db.is_people_soa_ready()
	var slots_ready: bool = db.are_person_slots_ready()
	var pslot_view: Dictionary = db.person_slots_view() if slots_ready else _EMPTY_DICT
	var has_dirty_purses: bool = db.has_dirty_purses()

	var table_names: Array = WorldDB.TABLES.keys()
	table_names.sort()
	for tbl_v in table_names:
		var tbl: String = str(tbl_v)
		var view: Dictionary = db.table_view(tbl)
		hc.update(("T:%s\n" % tbl).to_utf8_buffer())
		if view.is_empty():
			continue
		var ids: Array = view.keys()
		ids.sort_custom(func(x: Variant, y: Variant) -> bool: return str(x) < str(y))
		for raw_id in ids:
			var rid: String = str(raw_id)
			var rec_v: Variant = view.get(raw_id, null)
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			if tbl == "world":
				if rid == "w_observer_state":
					continue
				hc.update(("R:%s\n" % rid).to_utf8_buffer())
				hc.update((JSON.stringify(rec, "", true, true) + "\n").to_utf8_buffer())
			elif tbl == "people":
				var proj: Dictionary = {}
				if watch_only_retained_dead.has(rid):
					proj = {"id": rid, "alive": false, "compacted": true}
					for k in _Pruning._STUB_KEEP_KEYS:
						if rec.has(k):
							proj[k] = rec[k]
					proj["id"] = rid
					proj["alive"] = false
					proj["compacted"] = true
				else:
					proj = rec.duplicate()
					proj.erase("observer_watched")
					proj.erase("aged_old")
					if (
						has_dirty_ages
						and soa_ready
						and slots_ready
						and bool(rec.get("alive", false))
						and not bool(rec.get("is_player", false))
					):
						var sl_v: Variant = pslot_view.get(rid, null)
						if sl_v != null:
							var s2_a: float = db.get_s2_age_slot(int(sl_v))
							if s2_a > float(proj.get("age", 0.0)):
								proj["age"] = s2_a
					if has_dirty_purses and bool(rec.get("alive", false)):
						proj["linh_thach"] = db.peek_purse(rid)
				hc.update(("R:%s\n" % rid).to_utf8_buffer())
				hc.update((JSON.stringify(proj, "", true, true) + "\n").to_utf8_buffer())
			elif tbl == "ratings":
				if watch_only_retained_dead.has(rid):
					continue
				hc.update(("R:%s\n" % rid).to_utf8_buffer())
				hc.update((JSON.stringify(rec, "", true, true) + "\n").to_utf8_buffer())
			elif tbl == "events":
				if use_exact_s11_watch:
					if exact_s11_watch_events.has(rid):
						continue
				elif _is_watch_only_retained_event(
					rec,
					rid,
					cur_year,
					news_keep_years,
					npc_agency_keep_years,
					player_id,
					watched_or_memorial,
					people_view,
					tie_cause_events,
					non_watch_protected,
					active_arc_ids,
					active_arc_event_ids
				):
					continue
				hc.update(("R:%s\n" % rid).to_utf8_buffer())
				hc.update((JSON.stringify(rec, "", true, true) + "\n").to_utf8_buffer())
			else:
				hc.update(("R:%s\n" % rid).to_utf8_buffer())
				hc.update((JSON.stringify(rec, "", true, true) + "\n").to_utf8_buffer())

	return hc.finish().hex_encode()
