class_name SessionTeardown
extends RefCounted
## Session-layer orchestrator for per-WorldDB static cache eviction (ADR-0014, ADR-0006).
##
## Inverts the dependency between [WorldDB] and higher-level gameplay/economy modules by
## registering all 22 static `evict_db_cache(db_id)` / dead-weakref prune callbacks into
## [WorldDB] via [method WorldDB.register_cache_evictor].

const _NativePack := preload("res://src/gameplay/combat/fight/native/native_pack.gd")
const _NpcAgencyEngine := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _NpcTravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _NpcWorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")

static var _reg_mutex: Mutex = Mutex.new()
static var _registered: bool = false


static func _evict_native_pack(_db_id: int) -> void:
	_NativePack.prune_caches()


## Idempotently registers every per-WorldDB static cache evictor with [WorldDB].
static func ensure_registered() -> void:
	_reg_mutex.lock()
	if not _registered:
		WorldDB.register_cache_evictor(&"WorldSimBackend", Callable(WorldSimBackend, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"BuildGenerator", Callable(BuildGenerator, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"WorldTicker", Callable(WorldTicker, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"Provinces", Callable(Provinces, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"ProvinceBuildings", Callable(ProvinceBuildings, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"WorldEconomy", Callable(WorldEconomy, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"SectWorks", Callable(SectWorks, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"TalentPlace", Callable(TalentPlace, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"WorldMoney", Callable(WorldMoney, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"InteractionService", Callable(InteractionService, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"MapProduction", Callable(MapProduction, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"GreatProjects", Callable(GreatProjects, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"MarketAuctions", Callable(MarketAuctions, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"MarketEval", Callable(MarketEval, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"SectPolitics", Callable(SectPolitics, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"MapChange", Callable(MapChange, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"MarketPavilion", Callable(MarketPavilion, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"EventConditions", Callable(EventConditions, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"NpcAgencyEngine", Callable(_NpcAgencyEngine, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"NpcTravelResolver", Callable(_NpcTravelResolver, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"NpcWorldPull", Callable(_NpcWorldPull, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"S8FastCache", Callable(S8FastCache, "evict_db_cache"))
		WorldDB.register_cache_evictor(&"NativePack", Callable(SessionTeardown, "_evict_native_pack"))
		_registered = true
	_reg_mutex.unlock()


## Ensures all cache evictors are registered and evicts cached entries for [param db_id].
static func evict_all(db_id: int) -> void:
	if db_id == 0:
		return
	ensure_registered()
	WorldDB.evict_all_caches(db_id)
