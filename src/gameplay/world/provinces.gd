class_name Provinces
extends RefCounted

## Provinces as live world records (design/gdd/provinces.md; ADR-0008; production/plans/provinces-runtime.md Stage 1,
## "in shadow": the province contract is published beside the region one and nothing reads it yet).
## - [method build]: world generation makes the provinces table from the static shapes (world_provinces.json) and gives
##   every place a province_id (a place outside every listed province, such as a lake, takes the province of its
##   nearest land tile).
## - [method add_value]: MapProduction adds each place's season output (base value per good) to its province, in the
##   same loop that fills the region totals, so the two sum alike by construction.
## - [method season]: after MapProduction, before the economy (ADR-0008 decision 4): F2 passes wilderness output to the
##   settlement provinces of the same region by shared border, hop by hop within wild_hops; F4 production (places +
##   wilderness share; the building term is 0 until Stage 2, no modifiers until Stage 7); F1 goods fixed at the first
##   season; F5 slots. Population stays the settlements' start value until Stage 5 (F3).
## Knobs: assets/data/provinces.json.
##
## Usage:
## [codeblock]
## Provinces.build(gd, db)                       # WorldBuilder, after the places
## Provinces.season(gd, db)                      # WorldTicker, after MapProduction.season
## var v: Dictionary = Provinces.of_place(gd, db, place)
## [/codeblock]


const FILE := "provinces"
const TABLE := "provinces"
const _Geo := preload("res://src/gameplay/world/provinces_geo.gd")
const _Events := preload("res://src/gameplay/world/provinces_events.gd")
const _Season := preload("res://src/gameplay/world/provinces_season.gd")

static var _order: Dictionary = _Geo.order_cache
static var _prov_meta: Dictionary = _Geo.prov_meta
static var _econ_cache: Dictionary = _Geo.econ_cache
static var _own_flat_cache: Dictionary = _Geo.own_flat_cache


## Returns the most recent seasonal province economy cache dictionary for [param db].
static func last_econ_cache(db: WorldDB) -> Dictionary:
	return _Geo.last_econ_cache(db)


## Returns the cached map of settlement provinces with `access < 1.0` for [param db], or `null`.
static func under_access_map(db: WorldDB) -> Variant:
	return _Geo.under_access_map(db)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_Geo.evict_db_cache(db_id)


static func _good_meta_map(gd: GameData) -> Dictionary:
	return _Geo.good_meta_map(gd)


static func _register_good(gd: GameData, gm_bundle: Dictionary, g_s: String) -> int:
	return _Geo.register_good(gd, gm_bundle, g_s)


## Returns the parsed `provinces.json` configuration dictionary.
static func cfg(gd: GameData) -> Dictionary:
	return _Geo.cfg(gd)


## The record id of continent province [param n].
static func rid(n: int) -> String:
	return _Geo.rid(n)


## The province id at tile [param t] from the province raster, "" over water or off the grid.
static func id_at_tile(gd: GameData, t: Vector2i) -> String:
	return _Geo.id_at_tile(gd, t)


## The province of a place on water: the nearest land tile's province within lake_search_radius (rings outward, the
## lowest province id on a tie), "" if none.
static func nearest_land(gd: GameData, t: Vector2i) -> String:
	return _Geo.nearest_land(gd, t)


## The province record of [param place] (its province_id, found and stored from its tile when missing), {} if none.
static func of_place(gd: GameData, db: WorldDB, place: Dictionary) -> Dictionary:
	return _Geo.of_place(gd, db, place)


## World generation: the provinces table from the shapes, every place's province_id, each province's wilderness hops
## (F2) and its start population (the settlements' P, Travel & Map H2). Call after the places and settlements exist.
static func build(gd: GameData, db: WorldDB) -> void:
	_Geo.build(gd, db)


## MapProduction's hook: adds [param value] of good [param good] produced at [param place] to its province's own value
## this season (a place with no province adds nothing here; it still counts in its region).
static func add_value(gd: GameData, db: WorldDB, place: Dictionary, good: String, value: float) -> void:
	_Geo.add_value(gd, db, place, good, value)


## Clears every province's own value before MapProduction's season fills it.
static func clear_values(db: WorldDB) -> void:
	_Geo.clear_values(db)


## Commits native `NativeWorldGeo.step_map_production` outputs into Provinces' flat cache,
## materializing `own_value` dicts immediately when `lazy_pv` is false.
static func commit_native_map_production(gd: GameData, db: WorldDB, geo_bundle: Dictionary, mp_res: Dictionary, lazy_pv: bool = false) -> Dictionary:
	return _Geo.commit_native_map_production(gd, db, geo_bundle, mp_res, lazy_pv)


## Fast MapProduction hook: clears own_value and resets sparse integer-indexed province buffers in O(active_goods).
## When [param lazy_pv] is true (WorldTicker path), skips allocating 705 empty own_value dicts; call [method flush_values]
## before serializing or inspecting raw province good dicts.
static func begin_map_production(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> Dictionary:
	return _Geo.begin_map_production(gd, db, lazy_pv)


## Materializes lazy `own_value`, `production_value`, `production_class`, and `potential` dicts from packed flat buffers before saving or UI queries.
static func flush_values(db: WorldDB) -> void:
	_Geo.flush_values(db)


## One season (rule 13 steps 3 and 5 in shadow): F2 and F4 production per province from MapProduction's own values,
## F1 goods (fixed at the first season), F5 slots. Returns nothing; the records carry the contract.
static func season(gd: GameData, db: WorldDB, season_i: int = -1, year: int = 0, lazy_pv: bool = false) -> void:
	_Season.season(gd, db, season_i, year, lazy_pv)


static func _prov_meta_bundle(gd: GameData, db: WorldDB) -> Dictionary:
	return _Geo.prov_meta_bundle(gd, db)


static func _sync_bstats_packed(gd: GameData, db: WorldDB, bundle: Dictionary) -> void:
	_Geo.sync_bstats_packed(gd, db, bundle)


static func _season(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> void:
	_Season.season_raw(gd, db, lazy_pv)


static func _wild_direct_rows(gd: GameData, db: WorldDB, bundle: Dictionary = {}) -> Array:
	return _Geo.wild_direct_rows(gd, db, bundle)


## F3, once a year (Stage 5): each settlement province's population moves toward its capacity while fed and safe, falls
## in famine and war, and stays within [pop_floor P0, max(C, P (1 - f_fam))]; its settlements' workforce follows P / P0.
static func yearly(gd: GameData, db: WorldDB) -> void:
	_Events.yearly(gd, db)


static func _staple_cover(db: WorldDB, v: Dictionary) -> float:
	return _Geo.staple_cover(db, v)


## F6 (Stage 6): infrastructure from the land (infra0 by seat, road tiles, a river up to river_cap), the old roads and
## porters (infra_old, fixed at the first season to lift a province to start_access_min against its usage then) and
## its logistics buildings at their effective level; usage = the sum over raw kinds of |production - D_loc| in base
## value (D_loc: its share by population of its region's own demand last season, 0 before the first economy tick);
## access = 1 if usage <= infra, else infra / usage. Writes v.infra, v.usage, v.access.
static func _access(gd: GameData, db: WorldDB, v: Dictionary, prod: Dictionary) -> void:
	_Geo.access(gd, db, v, prod)


## Before the economy reads them: each region's settlement population units (for D_loc shares), once a season.
static func region_pop(db: WorldDB) -> void:
	_Geo.region_pop(db)


## Rule 12: the factor of province [param v]'s modifiers on [param stat] for good kind [param scope] ("" for any):
## max(0, 1 + sum of inc) x prod of max(0, 1 + more). A modifier with no scope applies to every kind.
static func mult_of(v: Dictionary, stat: String, scope: String) -> float:
	return _Geo.mult_of(v, stat, scope)


## F4's modifiers on a production dict ({good: value}): each good by its kind's production factor.
static func modified(gd: GameData, v: Dictionary, prod: Dictionary) -> Dictionary:
	return _Geo.modified(gd, v, prod)


## Whether an event modifier of [param event] is active on [param v].
static func has_event(v: Dictionary, event: String) -> bool:
	return _Geo.has_event(v, event)


## The province states (States table): any of under_connected (access below strained_access), struck (an event
## modifier active), war_touched (its holder at war); normal when none holds.
static func states(gd: GameData, db: WorldDB, v: Dictionary) -> Array:
	return _Geo.states(gd, db, v)


static func _apply_event_hits(
		gd: GameData,
		db: WorldDB,
		year: int,
		season_i: int,
		abs_s: int,
		seed_s: String,
		evc: Dictionary,
		bundle: Dictionary,
		ev_rng: RandomNumberGenerator,
		hits_i: PackedInt32Array,
		hits_e: PackedInt32Array,
		track_native_masks: bool) -> void:
	_Events.apply_event_hits(gd, db, year, season_i, abs_s, seed_s, evc, bundle, ev_rng, hits_i, hits_e, track_native_masks)


## Rolls and applies seasonal province events (beast tides, raids, natural hazards) across [param db].
static func events(gd: GameData, db: WorldDB, year: int, season_i: int, trusted_mod_flags: bool = false) -> void:
	_Events.events(gd, db, year, season_i, trusted_mod_flags)
