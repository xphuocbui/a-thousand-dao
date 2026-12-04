class_name GreatProjects
extends RefCounted
## Pure-RefCounted catalogue loader, static-geography eligibility evaluator, record factory,
## and Year-0 landmark initializer for Great Projects (Đại Công Trình — System #49;
## `design/gdd/great-projects.md`, `ADR-0008`, `ADR-0011`, `ADR-0012`, `ADR-0014`).
##
## Reads `assets/data/great_projects.json` (`schema_version: 1`) and static geography
## (`world_continent.json`, `world_provinces.json`) strictly through frozen [GameData]
## without mutating frozen containers or touching `design/`; reads the stage art manifest
## (`assets/map/places/stages/manifest.json`) once via an injectable loader seam (defaulting to [FileAccess]).
## Static geography lookups (`biome`, `elevation_km`, `land`, `elev_max`, site tiles) are
## weak-cached per `GameData` instance inside a [Mutex]-guarded index mirroring [DaoWay].
##
## Usage:
## [codeblock]
## var errs: PackedStringArray = GreatProjects.validate_config(gd)
## var eligible: Array[String] = GreatProjects.eligible_kinds(gd, db, place)
## var seeded: int = GreatProjects.init_starting_projects(gd, db)
## [/codeblock]

const _Catalog := preload("res://src/gameplay/world/great_projects_catalog.gd")
const _Sim := preload("res://src/gameplay/world/great_projects_sim.gd")
const _Perks := preload("res://src/gameplay/world/great_projects_perks.gd")

## DataRegistry stem for Great Projects configuration (`assets/data/great_projects.json`).
const DATA_FILE := "great_projects"
## WorldDB table name (22nd table, prefix `"x"`).
const TABLE := "great_projects"
## Axis 1 — Standing condition enum values (`great-projects.md` States and Transitions).
const STANDING_UNBUILT := "unbuilt"
const STANDING_INTACT := "intact"
const STANDING_UNPAID := "unpaid"
const STANDING_DAMAGED := "damaged"
## Axis 2 — Work phase enum values.
const PHASE_IDLE := "idle"
const PHASE_FUNDING := "funding"
const PHASE_BUILDING := "building"
## Axis 2 — Work mode enum values.
const MODE_NONE := ""
const MODE_STAGE := "stage"
const MODE_REFINEMENT := "refinement"
const MODE_REPAIR := "repair"
## Canonical 10 project kind keys matching `assets/map/places/stages/manifest.json`.
const CANONICAL_KINDS: Array[String] = _Catalog.CANONICAL_KINDS
## Default signed-64-bit integer overflow guard (`10^15`) applied in float64 strictly before int conversion.
const DEFAULT_COST_INT_GUARD: int = _Catalog.DEFAULT_COST_INT_GUARD
## Upkeep priority index in `SectWorks.upkeep` (strictly last, after `ProvinceBuildings.PRIORITY` indices `0..3`; R2 note #3).
const UPKEEP_PRIORITY_INDEX: int = _Catalog.UPKEEP_PRIORITY_INDEX
## Default stage art manifest resource path.
const STAGE_MANIFEST_PATH := "res://assets/map/places/stages/manifest.json"

## Per-DB pending shock queue `{db_id: Array[{province_id: String, cause: String}]}` consumed by S6 step 5.
static var _pending_shocks: Dictionary = _Sim.pending_shocks
## Per-WorldDB cached static/dynamic eligibility split for on-continent places.
static var _place_elig_cache: Dictionary = _Sim.place_elig_cache


## Facade wrapper delegating to `_Catalog.clear_cache`.
static func clear_cache() -> void:
	_Catalog.clear_cache()
	_Sim.clear_sim_caches()


## Sets an injectable stage manifest loader (`Callable(path: String) -> String` or `Dictionary`) and/or
## path override for tests, resetting the cached manifest index so the next read uses the seam.
static func set_stage_manifest_loader(loader: Callable = Callable(), manifest_path: String = "") -> void:
	_Catalog.set_stage_manifest_loader(loader, manifest_path)


## Resets the stage manifest cache and restores default `STAGE_MANIFEST_PATH` loading.
static func reset_stage_manifest_cache() -> void:
	_Catalog.reset_stage_manifest_cache()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_Sim.evict_db_cache(db_id)


## Returns the parsed root dictionary of `assets/data/great_projects.json`, or `{}` if absent.
static func cfg(gd: GameData) -> Dictionary:
	return _Catalog.cfg(gd)


## Returns the shared F1–F6 `constants` dictionary from `great_projects.json`.
static func constants(gd: GameData) -> Dictionary:
	return _Catalog.constants(gd)


## Returns the `kinds` dictionary mapping project key -> definition dictionary.
static func kinds(gd: GameData) -> Dictionary:
	return _Catalog.kinds(gd)


## Returns the ordered list of configured project kind keys.
static func kind_order(gd: GameData) -> Array[String]:
	return _Catalog.kind_order(gd)


## Returns the definition dictionary for project kind [param k], or `{}` if unknown.
static func kind_def(gd: GameData, k: String) -> Dictionary:
	return _Catalog.kind_def(gd, k)


## Returns the number of named visual stages `N_k` for project kind [param k] (arbitrary length).
static func stage_count(gd: GameData, k: String) -> int:
	return _Catalog.stage_count(gd, k)


## Alias of [method stage_count] returning `N_k` for project kind [param k].
static func max_stages(gd: GameData, k: String) -> int:
	return _Catalog.max_stages(gd, k)


## Returns true iff project kind [param k] is Upkept (`maintenance == "upkept"`).
static func is_upkept(gd: GameData, k: String) -> bool:
	return _Catalog.is_upkept(gd, k)


## Returns true iff project kind [param k] is Permanent (`maintenance == "permanent"`).
static func is_permanent(gd: GameData, k: String) -> bool:
	return _Catalog.is_permanent(gd, k)


## Returns the `starting_projects` array of curated Year-0 landmarks.
static func starting_projects_cfg(gd: GameData) -> Array:
	return _Catalog.starting_projects_cfg(gd)


## Returns any authored `place_overrides` kind keys for static integer [param continent_id].
static func place_overrides_for(gd: GameData, continent_id: int) -> Array[String]:
	return _Catalog.place_overrides_for(gd, continent_id)


## Validates `assets/data/great_projects.json` loaded in [param gd] against schema,
## F1–F6 constants, 10 canonical kinds, R2 Note #2 (no `miasma_*` token), `place_overrides`,
## and `starting_projects`. Returns an empty [PackedStringArray] when valid.
static func validate_config(gd: GameData) -> PackedStringArray:
	return _Catalog.validate_config(gd)


## Returns read-only static geography fields (`biome`, `elevation_km`, `port`, `coast`, `river`,
## `density`, `tile`) for [param place], preferring runtime record fields and falling back to
## weak-cached `world_continent.json` indexed by `continent_id`.
static func place_static_geo(gd: GameData, place: Dictionary) -> Dictionary:
	return _Catalog.place_static_geo(gd, place)


## Returns read-only static geography fields (`land`, `elev_max`, `river_tiles`, `coast`) for
## [param province], preferring runtime fields and falling back to weak-cached
## `world_provinces.json` indexed by numeric province id (`"v83"` -> `83`) or `key`.
static func province_static_geo(gd: GameData, province: Dictionary) -> Dictionary:
	return _Catalog.province_static_geo(gd, province)


static func _geo_index(gd: GameData) -> Dictionary:
	return _Catalog.geo_index(gd)


## Returns the Great Project record anchored at [param place_id], or `{}` if none exists.
static func place_record(db: WorldDB, place_id: String) -> Dictionary:
	return _Catalog.place_record(db, place_id)


## Alias of [method place_record].
static func record_for_place(db: WorldDB, place_id: String) -> Dictionary:
	return _Catalog.record_for_place(db, place_id)


## Returns all records in `db.all("great_projects")` sorted deterministically by ascending
## numeric `continent_id` (falling back to lexicographical `place_id` for synthetic records).
static func sorted_records(db: WorldDB) -> Array:
	return _Catalog.sorted_records(db)


## Returns all Great Project records located inside [param province_id], in deterministic order.
static func province_records(db: WorldDB, province_id: String) -> Array:
	return _Catalog.province_records(db, province_id)


## Returns true iff any Great Project in [param province_id] (optionally excluding
## [param exclude_place_id]) currently has `work_phase != "idle"`.
static func has_active_work_in_province(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return _Catalog.has_active_work_in_province(db, province_id, exclude_place_id)


## Alias of [method has_active_work_in_province].
static func province_has_active_work(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return _Catalog.province_has_active_work(db, province_id, exclude_place_id)


## Builds a canonical orthogonal Great Project record (`great-projects.md` Rule 14).
static func make_record(place_id: String, continent_id: int, province_id: String, kind: String, stage: int = 0, opts: Dictionary = {}) -> Dictionary:
	return _Catalog.make_record(place_id, continent_id, province_id, kind, stage, opts)


## Idempotently coerces a Great Project record's integer fields, map values, and enum defaults
## back to canonical types after JSON deserialization (`ADR-0011`). Mutates and returns [param rec].
static func normalize_record(rec: Dictionary) -> Dictionary:
	return _Catalog.normalize_record(rec)


## Idempotently ensures additive `gp_st_season: int` and `gp_st_raw_used: Dictionary`
## (`sect_id: String -> int >= 0`) exist on a player `"people"` record (`ADR-0011`).
static func ensure_player_gp_fields(rec: Dictionary) -> void:
	_Catalog.ensure_player_gp_fields(rec)


## Evaluates all eligible Great Project kinds for [param place_or_id] (a place [Dictionary]
## or runtime `place_id` [String]) in optional [param province_or_id] (resolved automatically
## via `place.province_id` when omitted). Honors both Rule 3 quantified predicates (reading
## static geography from `world_continent.json` / `world_provinces.json` via frozen [GameData])
## and `great_projects.json` `place_overrides`, returning canonical ordered kind keys.
static func eligible_kinds(gd: GameData, db: WorldDB, place_or_id: Variant, province_or_id: Variant = null, opts: Dictionary = {}) -> Array[String]:
	return _Catalog.eligible_kinds(gd, db, place_or_id, province_or_id, opts)


## Evaluates strictly whether [param place_or_id] satisfies the quantified Rule 3 predicate
## for project kind [param kind] (ignoring `place_overrides`).
static func is_kind_eligible_by_predicate(gd: GameData, db: WorldDB, place_or_id: Variant, kind: String, province_or_id: Variant = null, opts: Dictionary = {}) -> bool:
	return _Catalog.is_kind_eligible_by_predicate(gd, db, place_or_id, kind, province_or_id, opts)


## Checks dedicated monument slot availability & province concurrency (`great-projects.md` Rule 2,
## `AC-GP-02`). Ordinary province building slots (`6/6` settled or `1/1` `wild_slots`) NEVER block
## a Great Project slot; enforces max `1` monument per place and (when [param check_province_work]
## is true) max `1` active `work_phase != "idle"` order per province.
static func can_host_project(gd: GameData, db: WorldDB, place_or_id: Variant, kind: String = "", check_province_work: bool = true, opts: Dictionary = {}) -> Dictionary:
	return _Catalog.can_host_project(gd, db, place_or_id, kind, check_province_work, opts)


## Deterministically seeds the curated Year-0 `starting_projects` from `assets/data/great_projects.json`
## into `db`'s `"great_projects"` table without drawing RNG or mutating Season-0 spirit-stone mine output.
## Returns the number of landmarks initialized.
static func init_starting_projects(gd: GameData, db: WorldDB) -> int:
	return _Catalog.init_starting_projects(gd, db)


## Deterministic half-up integer rounding matching Character Stats and `great-projects.md` Formulas.
static func round_half_up(x: float) -> int:
	return _Catalog.round_half_up(x)


## Returns the configured 64-bit integer overflow pre-clamp guard (`cost_int_guard`, default `10^15`).
static func cost_int_guard(gd: GameData) -> int:
	return _Catalog.cost_int_guard(gd)


## Unified exact integer cash vs in-kind split (`cash_amt + kind_amt == amt` identically;
## `great-projects.md` Rules 7, 10, 13, F2, F3, `AC-GP-15`).
static func split_cash_kind(amt: int, goods_frac: float = 0.5) -> Dictionary:
	return _Catalog.split_cash_kind(amt, goods_frac)


## Deterministic monument owner resolution (`great-projects.md` Rule 7, `AC-GP-14`):
## 1. Phase-2 pre-sect player own ground (`record.owner_player_id != ""` and `place.sect_id == ""`) -> `"player:" + owner_player_id`.
## 2. Wilderness unheld landmark (`province.kind == "wilderness"` and `place.holder == ""`) -> `""` (never `region.holder`).
## 3. Otherwise -> active `ProvinceBuildings.payer(db, province)` (or `""` if inactive/unheld).
static func gp_holder(db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> String:
	return _Catalog.gp_holder(db, place, province, record)


## Classifies a resolved [method gp_holder] string into `"unheld"`, `"player"`, or `"sect"`.
static func holder_kind(holder_id: String) -> String:
	return _Catalog.holder_kind(holder_id)


## Returns the holder sect's `Institutions` level (`SectEconomy.effective_level` for great sects
## with `invested` data, else `sect.levels.institutions`).
static func institutions_level(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	return _Catalog.institutions_level(gd, db, sect)


## Computes `free_lvl = ceil(I_holder / 2)` for a sect's `Institutions` level (`sects.md` F2, F1).
static func free_level_from_institutions(i_lvl: float) -> int:
	return _Catalog.free_level_from_institutions(i_lvl)


## Resolves `free_lvl` for [param place]: `g_abode + 2` on Phase-2 player ground, `wild_free_level` (`3`)
## on unheld sites, or `ceil(I_holder / 2)` for sect-held monuments.
static func free_level_for(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> int:
	return _Catalog.free_level_for(gd, db, place, province, record)


## Returns effective standing stage (`0` when `"unbuilt"` or `"unpaid"`, `stage - 1` when `"damaged"`,
## full `stage` when `"intact"`).
static func effective_stage(rec: Dictionary) -> int:
	return _Catalog.effective_stage(rec)


## Returns effective refinement tier (`0` unless `"intact"` at `stage >= N_k`).
static func effective_refinement(gd: GameData, rec: Dictionary) -> int:
	return _Catalog.effective_refinement(gd, rec)


## True iff [param rec] is `"intact"` and has completed all `N_k` named stages (Signature Perk active).
static func is_complete_active(gd: GameData, rec: Dictionary) -> bool:
	return _Catalog.is_complete_active(gd, rec)


## Alias of [method is_complete_active] (Story 003 / Formula F4 contract).
static func is_perk_active(gd: GameData, rec: Dictionary) -> bool:
	return _Catalog.is_perk_active(gd, rec)


## Returns unsurcharged IEEE-754 float64 `base_cost(k, e)` for step [param e] (`1..N_k` named stages,
## `N_k + R` uncapped Refinement Tiers).
static func base_cost(gd: GameData, k: String, e: int) -> float:
	return _Catalog.base_cost(gd, k, e)


## Formula F1: surcharged cost of step [param e] (`1..inf`) at [param free_lvl], pre-clamped in float64
## against `cost_int_guard` (`10^15`) strictly BEFORE integer conversion (`AC-GP-04`).
static func stage_cost(gd: GameData, k: String, e: int, free_lvl: int) -> int:
	return _Catalog.stage_cost(gd, k, e, free_lvl)


## Formula F1: construction duration in seasons for step [param e] (`1..inf`).
static func build_seasons(gd: GameData, k: String, e: int) -> int:
	return _Catalog.build_seasons(gd, k, e)


## Cumulative unsurcharged `C_base(k, s, R)` in float64 (early-exits safely at overflow guard).
static func cumulative_base_cost(gd: GameData, k: String, s: int, r: int = 0) -> float:
	return _Catalog.cumulative_base_cost(gd, k, s, r)


## Formula F2: sect-held seasonal upkeep in spirit stones (`0` for all 6 Permanent kinds or `s == 0`),
## pre-clamped in float64 to `cost_int_guard` (`10^15`) (`AC-GP-05`).
static func upkeep_season(gd: GameData, k: String, s: int, r: int = 0) -> int:
	return _Catalog.upkeep_season(gd, k, s, r)


## Formula F2: Phase-2 Player Own Ground seasonal upkeep with Earth purity `tho_cut`,
## pre-clamped in float64 to `cost_int_guard` (`10^15`) (`AC-GP-05`).
static func upkeep_player_ground(gd: GameData, k: String, s: int, r: int, tho_purity: float) -> int:
	return _Catalog.upkeep_player_ground(gd, k, s, r, tho_purity)


## Returns `{sect_id: [[rec, total_amt, cash_amt, kind_amt], ...]}` sparsely over `db.table("great_projects")`
## sorted by ascending numeric `continent_id` (priority index `4` in `SectWorks.upkeep`, R2 note #3).
static func upkeep_bills_by_sect(gd: GameData, db: WorldDB, goods_frac: float = 0.5) -> Dictionary:
	return _Catalog.upkeep_bills_by_sect(gd, db, goods_frac)


## Returns the total Great Project seasonal upkeep (cash + in-kind) billed to [param sect_id].
static func sect_upkeep_due(gd: GameData, db: WorldDB, sect_id: String) -> float:
	return _Catalog.sect_upkeep_due(gd, db, sect_id)


## Pure Formula F3 bounded allocation math: computes `npc_alloc`, `gp_cash`, and `gp_kind` strictly bounded
## by `WorldMoney._treasury_rule`'s already-clamped `burned` cash leg (zero double-burn, zero unbacked `pool_lt`).
static func compute_npc_allocation(gd: GameData, t_track: float, burned: float, goods_frac: float, rem_lt: int) -> Dictionary:
	return _Sim.compute_npc_allocation(gd, t_track, burned, goods_frac, rem_lt)


## Pre-indexes all Great Project records once per season for `WorldMoney._treasury_rule()`
## (`sorted_recs`, `by_holder`, `busy_provs`, `occupied_places`) so `plan_sect_allocation()` avoids
## repeated `O(S * G)` table scans while preserving exact `sorted_records()` deterministic order.
static func build_allocation_ctx(db: WorldDB) -> Dictionary:
	return _Sim.build_allocation_ctx(db)


static func _eligible_kinds_cached(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary) -> Array[String]:
	return _Sim.eligible_kinds_cached(gd, db, place, province)


## Invoked by `WorldMoney._treasury_rule` for one investing sect: selects or resumes an eligible Great Project,
## queues `pending_npc_alloc` for next season's S6 step (`ADR-0008` D4 1-season lag), and returns
## `{npc_alloc, gp_cash, gp_kind, place_id}` so `_treasury_rule` splits its single `burned` leg without double-burning.
static func plan_sect_allocation(
		gd: GameData,
		db: WorldDB,
		sect: Dictionary,
		t_track: float,
		burned: float,
		goods_frac: float,
		reserve_v: float,
		tr_before: float,
		year: int = 0,
		season_i: int = 0,
		provs_by_payer: Variant = null,
		gp_ctx: Variant = null) -> Dictionary:
	return _Sim.plan_sect_allocation(gd, db, sect, t_track, burned, goods_frac, reserve_v, tr_before, year, season_i, provs_by_payer, gp_ctx)


## Commits a player pledge of [param amount] spirit stones into the active `"funding"` pool at [param place_id].
## Enforces F3 min/max bounds, non-hostile/non-war gates, `MoneyLedger` `"burn_great_project"` conservation,
## member-only `cp_gain`, persisted seasonal `gp_st_raw_used`, permanent `patron_ids` latch, and immediate
## `"funding" -> "building"` transition when `pool_lt == target_cost` (`AC-GP-07`, `AC-GP-08`).
static func pledge_player(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place_id: String,
		amount: int,
		s_idx: int,
		year: int = 0,
		season_i: int = 0) -> Dictionary:
	return _Sim.pledge_player(gd, db, player, place_id, amount, s_idx, year, season_i)


## Evaluates Phase-2 Player Own Ground commissioning eligibility (`great-projects.md` Rule 12, `AC-GP-19`):
## either (a) self-built/claimed Cave Abode Grade >= 4 AND active stacked density >= 1.5, OR (b) founded minor sect seat.
static func check_own_ground_eligibility(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place: Dictionary,
		sheet: StatSheet = null) -> Dictionary:
	return _Sim.check_own_ground_eligibility(gd, db, player, place, sheet)


## Opens a `"stage"`, `"refinement"`, or `"repair"` funding order at [param place_id]
## (canonical 3-arg contract per UX B1: `(place_id, work_mode, kind = "")`).
static func start_work_order(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place_id: String,
		work_mode: String,
		kind: String = "",
		year: int = 0,
		season_i: int = 0,
		sheet: StatSheet = null) -> Dictionary:
	return _Sim.start_work_order(gd, db, player, place_id, work_mode, kind, year, season_i, sheet)


## Commissions Stage 1 of [param project_kind] on the player's own ground (Phase 2: Grade >= 4 + active stacked
## density >= 1.5 OR founded minor sect seat; Rule 12, `AC-GP-19`). Enforces `Away` lock (`location_id == home_id`).
static func commission_own_ground(
		gd: GameData,
		db: WorldDB,
		player: Character,
		project_kind: String,
		year: int = 0,
		season_i: int = 0,
		sheet: StatSheet = null) -> Dictionary:
	return _Sim.commission_own_ground(gd, db, player, project_kind, year, season_i, sheet)


## Formula F5: evaluates the 4 ordered active-perk access gates at [param place_or_id] for [param player]
## (`AC-GP-13`, `AC-GP-14`). Never mutates balances; caller charges via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`.
static func access_check(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Sim.access_check(gd, db, player, place_or_id)


## Toggles an opt-in continuous active-perk access pass for [param player] at [param place_id].
## Charges conserved `great_project_fee` transfer when activating an outsider pass for the current season.
static func toggle_player_access(gd: GameData, db: WorldDB, player: Character, place_id: String, enabled: bool, s_idx: int) -> Dictionary:
	return _Sim.toggle_player_access(gd, db, player, place_id, enabled, s_idx)


## Processes seasonal/yearly renewal & zero-debt auto-pause for all active continuous access toggles on [param player]
## (`great-projects.md` Rule 9, `AC-GP-13`). Returns non-blocking status notice strings.
static func bill_player_access_toggles(gd: GameData, db: WorldDB, player: Character, s_idx: int, year_rolled: bool) -> Array:
	return _Sim.bill_player_access_toggles(gd, db, player, s_idx, year_rolled)


## Bills Phase-2 Player Own Ground Upkept monuments each season (`great-projects.md` Rule 12, F2).
## Applies Earth purity `tho_cut`, burns via `MoneyLedger.player_pay(..., "", up, "burn_great_project")`,
## and sets `pending_upkeep` (`1` paid / `-1` missed) for S6.
static func bill_player_own_ground_upkeep(gd: GameData, db: WorldDB, player: Character) -> Array:
	return _Sim.bill_player_own_ground_upkeep(gd, db, player)


## Called when the player leaves [param old_home_id] (`open_abode`, `claim_abode`, `take_residence`; Rule 12).
static func on_player_leave_home(gd: GameData, db: WorldDB, player: Character, old_home_id: String) -> void:
	_Sim.on_player_leave_home(gd, db, player, old_home_id)


## Called on player death (`_end_life`; Rule 12): Permanent stages remain intact on the land, while
## Upkept own-ground stages stop billing and enter the unpaid decay track unless hidden.
static func on_player_death(gd: GameData, db: WorldDB, player_id: String, home_id: String) -> void:
	_Sim.on_player_death(gd, db, player_id, home_id)


static func _player_present_for_access(player: Character, place_id: String, kind: String) -> bool:
	return _Sim.player_present_for_access_raw(player, place_id, kind)


## Returns the strongest (`min`) setback mitigation multiplier from completed intact `ho_thanh_dai_tran`
## monuments in [param province_id], or `1.0` if none exist.
static func ward_factor_in_province(gd: GameData, db: WorldDB, province_id: String) -> float:
	return _Sim.ward_factor_in_province(gd, db, province_id)


## Returns the total effective level of ordinary `warding_wall` buildings in [param province].
static func wall_level_in_province(gd: GameData, province: Dictionary) -> int:
	return _Sim.wall_level_in_province(gd, province)


## Formula F6: war / beast-tide setback probability `p_base[cause] * 1/(1 + 0.20 * wall_lvl) * gp_ward_factor` (`AC-GP-17`).
static func setback_prob(gd: GameData, cause: String, wall_lvl: int, gp_ward_factor: float = 1.0) -> float:
	return _Sim.setback_prob(gd, cause, wall_lvl, gp_ward_factor)


## Formula F6: repair cost `repair_frac * stage_cost(k, damaged_stage, free_lvl)` pre-clamped at `cost_int_guard` (`AC-GP-17`).
static func repair_cost(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> int:
	return _Sim.repair_cost(gd, k, damaged_stage, free_lvl)


## Formula F6: repair duration `max(1, ceil(build_seasons(k, damaged_stage) / 2))` (`AC-GP-17`).
static func repair_seasons(gd: GameData, k: String, damaged_stage: int) -> int:
	return _Sim.repair_seasons(gd, k, damaged_stage)


## Deterministic keyed setback roll (`ADR-0002` Rule 4, `TR-sim-002`: zero-draw on degenerate `p <= 0` or `p >= 1`).
## Supply [param roll_override] `>= 0.0` in tests to inject a deterministic uniform draw in `[0, 1)`.
static func roll_setback(
		gd: GameData,
		db: WorldDB,
		rec: Dictionary,
		cause: String,
		year: int,
		season_i: int,
		roll_override: float = -1.0) -> bool:
	return _Sim.roll_setback(gd, db, rec, cause, year, season_i, roll_override)


## Applies Rule 10 Step A & Step B setback transitions (`AC-GP-17`, `AC-GP-27`), handling single & double
## setbacks on `"damaged"` Permanent monuments and retargeting/cancelling concurrent work orders cleanly.
static func apply_setback(gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int = 0, season_i: int = 0) -> bool:
	return _Sim.apply_setback(gd, db, rec, cause, year, season_i)


## Queues a province shock (`"beast_tide"`, `"conquest"`, `"war_raid"`) to be evaluated sparsely in S6 step 5.
static func enqueue_shock(db: WorldDB, province_id: String, cause: String) -> void:
	_Sim.enqueue_shock(db, province_id, cause)


## Rule 11 Conquest & Territory Transfer handler (`AC-GP-18`):
## Completed stages, refinements, and latched `patron_ids` stay with the land; in-progress work orders
## with `player_pledged_stage > 0` survive intact for the new holder, while pure-NPC orders (`== 0`)
## cancel cleanly (`pool_lt = 0`, zero refunded minting). When [param is_conquest] is true, enqueues
## `"conquest"` setback shocks for affected provinces. Returns affected `place_id`s.
static func on_holder_changed(
		gd: GameData,
		db: WorldDB,
		target_id: String,
		old_holder: String,
		new_holder: String,
		is_conquest: bool = false,
		year: int = 0,
		season_i: int = 0) -> Array:
	return _Sim.on_holder_changed(gd, db, target_id, old_holder, new_holder, is_conquest, year, season_i)


## Sparse S6 progression step (`great-projects.md` Rule 8, `ADR-0008` D4, `ADR-0014`):
## Iterates ONLY over `db.table("great_projects")` sorted by ascending numeric `continent_id`, executing:
## (1) last season's paid/unpaid upkeep flags, (2) `unpaid_seasons` decay at `ruin_seasons`,
## (3) queued `pending_npc_alloc` pool deposits, (4) `seasons_left` countdown & completion,
## (5) deterministic keyed war/beast-tide setbacks.
static func season_step(gd: GameData, db: WorldDB, year: int, season_i: int) -> Dictionary:
	return _Sim.season_step(gd, db, year, season_i)


static func _player_standing(db: WorldDB, sect_id: String, player: Character) -> float:
	return _Sim.player_standing_raw(db, sect_id, player)


static func _is_player_at_war_with(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	return _Sim.is_player_at_war_with_raw(db, player, sect)


## Formula F4: linear-to-logarithmic per-stage & refinement lever `L_eff(per_stage, s, R) = per_stage * (s + ln(1 + R))`.
## Returns `0.0` whenever `s <= 0` or `per_stage <= 0.0`.
static func l_eff(per_stage: float, s: int, r: int = 0) -> float:
	return _Perks.l_eff(per_stage, s, r)


## Formula F4: effective scale argument `E = s_eff + ln(1 + R_eff)` for a monument record
## (`0.0` when `"unbuilt"` or `"unpaid"`, `stage - 1` when `"damaged"`, `stage + ln(1 + R)` when `"intact"`).
static func eff_scale_e(gd: GameData, rec: Dictionary) -> float:
	return _Perks.eff_scale_e(gd, rec)


## Formula F4: hyperbolic reduction multiplier `H_red(x, c) = 1 / (1 + c * x)` strictly in `(0, 1]`.
static func h_red(x: float, c: float) -> float:
	return _Perks.h_red(x, c)


## Formula F4: asymptotic bounded cap bonus `A_cap = M_asym * (c_a * (1 + R)) / (1 + c_a * (1 + R))` strictly in `[0, M_asym)`.
## Returns `0.0` whenever `is_complete` is false.
static func a_cap(is_complete: bool, r: int, m_asym: float, c_a: float = 0.5) -> float:
	return _Perks.a_cap(is_complete, r, m_asym, c_a)


## Formula F4: divide-the-miss probability/fit lift `D_miss(p, c_m, x) = 1 - (1 - p) / (1 + c_m * x)` strictly in `[0, 1]`.
static func d_miss(p: float, c_m: float, x: float) -> float:
	return _Perks.d_miss(p, c_m, x)


## Lightweight O(K) revision signature across all standing Great Projects for cache invalidation
## (ensures tests mutating `db.put("great_projects", ...)` directly are reflected immediately).
static func state_signature(db: WorldDB) -> int:
	return _Perks.state_signature(db)


## Evaluates Formula F5 gates for a per-stage active lever (e.g. `dan_lo` seat craft divider at `1 <= s_eff < N_k`),
## allowing `effective_stage >= 1` while still blocking `"unbuilt"`, `"unpaid"`, hostile/war, and `O == 0` outsiders.
static func access_check_lever(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.access_check_lever(gd, db, player, place_or_id)


## Checks whether an active Signature Landmark Perk at [param place_or_id] is usable for [param player].
## Free tiers (`unheld`, `own_ground`, `member`, `patron`, `honored`) apply automatically; paid continuous-cadence
## outsiders (`thuong_hoi_quan`, `tang_kinh_cac`, `linh_dien`, `tu_linh_dai_tran`) require an active pass in
## `player.gp_access_toggles` unless [param require_toggle_for_paid] is false.
static func is_active_perk_enabled(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	require_toggle_for_paid: bool = true
) -> Dictionary:
	return _Perks.is_active_perk_enabled(gd, db, player, place_or_id, expected_kind, require_toggle_for_paid)


## Charges a per-use outsider access fee (`dan_lo`, `tinh_that`) via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`.
## Returns `{ok, paid, fee, holder_id, access_tier, reason}`.
static func charge_per_use_perk_fee(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	allow_partial_stage: bool = false
) -> Dictionary:
	return _Perks.charge_per_use_perk_fee(gd, db, player, place_or_id, expected_kind, allow_partial_stage)


## Resolves the dominant vein element (`moc`/`hoa`/`tho`/`kim`/`thuy`) for a `linh_mach_cu` at [param place].
static func vein_element_for_place(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary = {}) -> String:
	return _Perks.vein_element_for_place(gd, db, place, rec)


## Returns place-scoped Layer-2 density bonus from `tu_linh_dai_tran` (`ΔD2u`) or `linh_mach_cu` (`ΔD2p`).
## Returns `{total, d2u, d2p, kind, label, breakdown}`.
static func place_density_bonus(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.place_density_bonus(gd, db, place_or_id)


## Returns `tu_linh_dai_tran` city `settled_density_cap` lift (`< +0.30`, `1.80 -> < 2.10`).
## Returns `{lift, active, kind, label, breakdown}`.
static func settled_cap_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.settled_cap_lift(gd, db, place_or_id)


## Returns `linh_mach_cu` vein element share push `Δs_2 = +5 * (s + ln(1+R))` at [param place_or_id].
## Returns `{element, push, kind, label}`.
static func place_element_push(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.place_element_push(gd, db, place_or_id)


## Returns `tu_linh_dai_tran` Layer-1 yearly `Tụ Linh Trận` upkeep multiplier (`H_red(1+R, 0.20)`, min `1` LT, F5-gated).
## Returns `{mult, active, min_upkeep, fee, access_tier, label, breakdown}`.
static func layer1_array_upkeep_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.layer1_array_upkeep_mult(gd, db, player, place_or_id)


## Applies `linh_mach_cu` Living Vein Irrigation divide-the-miss `D_miss(fit, 0.25, 1 + R)` at [param place_or_id].
## If [param herb_element] is non-empty, applies when it matches the vein's element (or when vein element is unset).
## Returns `{fit, base_fit, active, vein_element, label, breakdown}`.
static func herb_fit_apply(gd: GameData, db: WorldDB, place_or_id: Variant, base_fit: float, herb_element: String = "") -> Dictionary:
	return _Perks.herb_fit_apply(gd, db, place_or_id, base_fit, herb_element)


## Returns `linh_mach_cu` excess reserve drain multiplier (`min` in province) for [param site_kind].
## STRICTLY returns `1.0` for `linh_thach` (`exclude_site_kinds`, `AC-GP-11`).
static func reserve_drain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, site_kind: String) -> float:
	return _Perks.reserve_drain_mult(gd, db, province_or_id, site_kind)


## Batch O(K) map `province_id -> non-linh_thach reserve drain multiplier` for `MapProduction.season`.
static func reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.reserve_drain_by_province(gd, db)


## Sums additive `linh_dien` province herb output `out[gp, herb]` and mortal population capacity `cap_b`
## across all active `linh_dien` monuments in [param province_or_id] (`AC-GP-28`).
## Returns `{herb_out, cap_b, breakdown}`.
static func province_herb_out_and_cap(gd: GameData, db: WorldDB, province_or_id: Variant) -> Dictionary:
	return _Perks.province_herb_out_and_cap(gd, db, province_or_id)


## Sums additive `infra[gp]` across `thien_the` (`+300`), `thuong_hoi_quan` (`+350`), and `hai_de` (`+400`)
## in [param province_or_id] (`AC-GP-28`).
static func province_infra_bonus(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.province_infra_bonus(gd, db, province_or_id)


## Batch O(K) province bonus maps `{infra: {vid: float}, cap_b: {vid: float}, herb_out: {vid: float}}`
## for `Provinces._sync_bstats_packed` and `Provinces._season`.
static func province_flow_maps(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.province_flow_maps(gd, db)


## Returns multiplicative shock mitigation (`min` multiplier in province) for `Provinces._apply_event_hits`:
## - `"raid"` / `"beast_tide"`: `ho_thanh_dai_tran` `H_red(E, 0.25)`
## - `"blight"`: completed `linh_dien` `H_red(1 + R, 0.40)`
static func province_shock_mult(gd: GameData, db: WorldDB, province_or_id: Variant, event_kind: String) -> float:
	return _Perks.province_shock_mult(gd, db, province_or_id, event_kind)


## Returns `linh_dien` Century Terrace direct `Δage` multiplier `1 + A_cap(M=0.10, c_a=0.5) < 1.10` (F5-gated;
## NEVER routed through logarithmic `hgp`). Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func private_field_age_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.private_field_age_mult(gd, db, player, place_or_id)


## True if [param biome_name] is a mountain / karst / highland / gorge biome eligible for `thien_the` terrain cut.
static func is_mountain_biome(biome_name: String) -> bool:
	return _Perks.is_mountain_biome(biome_name)


## Returns `thien_the` terrain cost multiplier `H_red(E, 0.15)` (`min` in province) for mountain/karst/highland/gorge tiles.
static func travel_terrain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, biome_name: String) -> float:
	return _Perks.travel_terrain_mult(gd, db, province_or_id, biome_name)


## Returns `thien_the` province encounter hazard multiplier `H_red(1 + R, 0.30)` (`min` in province).
static func travel_hazard_mult(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.travel_hazard_mult(gd, db, province_or_id)


## Returns `thien_the` arrival leftover-season cultivation multiplier `1 + A_cap(M=0.20, c_a=0.5) < 1.20` at destination.
## Returns `{mult, bonus, active, label, breakdown}`.
static func travel_arrival_eta_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.travel_arrival_eta_mult(gd, db, place_or_id)


## Returns `hai_de` coastal/river port route time multiplier `H_red(E, 0.12)` and storm/encounter hazard multiplier
## `H_red(1 + R, 0.35)` (`min` in province / at port place). Returns `{time_mult, hazard_mult, active}`.
static func port_route_mult(gd: GameData, db: WorldDB, province_or_place_id: Variant) -> Dictionary:
	return _Perks.port_route_mult(gd, db, province_or_place_id)


## Batch O(K) travel modifier lookup keyed by `province_id` and `region_id` for `Travel.plan`.
static func travel_modifier_maps(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.travel_modifier_maps(gd, db)


## Returns `hai_de` Formula F water/port market-link transport threshold `τ` multiplier (`min` across endpoints, `AC-GP-28`).
static func water_link_tau_mult(gd: GameData, db: WorldDB, market_a_id: String, market_b_id: String) -> float:
	return _Perks.water_link_tau_mult(gd, db, market_a_id, market_b_id)


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` in [param region_id], or across a market's regions).
static func region_trade_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_trade_equiv(gd, db, region_id)


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` across all regions served by [param market_rec]).
static func market_trade_equiv(gd: GameData, db: WorldDB, market_rec: Dictionary) -> float:
	return _Perks.market_trade_equiv(gd, db, market_rec)


## Sums additive `ho_thanh_dai_tran` Military-level equivalent into province `safe_v` (`AC-GP-28`).
static func province_military_safe_equiv(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.province_military_safe_equiv(gd, db, province_or_id)


## Returns `ho_thanh_dai_tran` Military-level equivalent for [param region_id] (`max` of province additive sums).
static func region_military_safe_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_military_safe_equiv(gd, db, region_id)


## Returns `thuong_hoi_quan` Guild Broker Exchange (VIP Broker) terms at [param place_or_id] for [param player] (F5-gated).
## `bm_eff = 1.30 + 0.20 / (1 + 0.25(1+R))` MUST route strictly BEFORE `universal_buy_floor` (`0.84`, `AC-GP-10`).
## Returns `{active, dp_mult, bm_eff, universal_buy_floor, fee, access_tier, label, breakdown}`.
static func market_vip_terms(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.market_vip_terms(gd, db, player, place_or_id)


## Returns `ho_thanh_dai_tran` F8 `def` lift (`max` per region across intact completed monuments, `AC-GP-28`).
## Baseline is `1.20` in defender's seat region (`1.20 -> < 1.28`) and `1.00` in non-seat regions (`1.00 -> < 1.08`).
## Returns `{bonus, def_mult, base_def, active, label, breakdown}`.
static func region_defense_bonus(gd: GameData, db: WorldDB, region_id: String, is_seat: bool = false, base_seat_def: float = 1.20) -> Dictionary:
	return _Perks.region_defense_bonus(gd, db, region_id, is_seat, base_seat_def)


## Returns `tang_kinh_cac` sect-scoped intake tier-roll bonus and Institutions stock/board equivalent
## (`max` across all active `tang_kinh_cac` monuments held by [param sect_id], never summed, `AC-GP-28`).
## Returns `{intake_tier_bonus, institutions_equiv, active, breakdown}`.
static func sect_scripture_bonus(gd: GameData, db: WorldDB, sect_id: String) -> Dictionary:
	return _Perks.sect_scripture_bonus(gd, db, sect_id)


## Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier `1 + A_cap(M=0.25, c_a=0.5) < 1.25` (F5-gated).
## Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func study_mastery_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.study_mastery_mult(gd, db, player, place_or_id)


## Returns `tang_kinh_cac` extra manual/blueprint shelf slots at [param place_or_id]: `+1` at Stage 3, `+2` at `R >= 4`, hard-capped at `2`.
static func archive_extra_slots(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return _Perks.archive_extra_slots(gd, db, place_or_id)


## Returns `dan_lo` regional hall-level equivalent (`max` in [param region_id], `AC-GP-28`) for `CraftEconomy.ps_at` (pill & artifact).
static func region_craft_ps_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_craft_ps_equiv(gd, db, region_id)


## Returns `dan_lo` seat craft bonuses at [param place_or_id] for [param player] (F5-gated, per-use outsider fee):
## - Per-stage lever (`s_eff >= 1`): `craft_divider_pts = +4 * (s + ln(1+R))` into `alchemy_success` / `refining_success` (clamped `[0.05, 0.95]`)
## - Signature Perk (`is_perk_active`):
##   - `fuel_mult_gp = 0.70 + 0.30 / (1 + 0.25(1+R))` (`>= 0.70`) for non-breakthrough Alchemy & bound/Mode-A Refining (`1.0` for Unbound Custom Forging)
##   - `unbound_fuel_cut_bonus = A_cap(M=0.12, c_a=0.5)` (`< 0.12`) added into `fuel_cut_raw` for Unbound Custom Forging (`0.0` for bound ops)
##   - `grade_heat_bonus = A_cap(M=0.08, c_a=0.5)` (`< 0.08`) for Artifact Refining `grade_heat`
##   - `alchemy_rho_bonus = A_cap(M=0.05, c_a=0.5)` (`< 0.05`) for Alchemy surplus `ρ`
## Returns `{active, perk_active, craft_divider_pts, fuel_mult_gp, unbound_fuel_cut_bonus, grade_heat_bonus, alchemy_rho_bonus, fee, holder_id, access_tier, label, breakdown}`.
static func seat_craft_bonus(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	is_unbound: bool = false
) -> Dictionary:
	return _Perks.seat_craft_bonus(gd, db, player, place_or_id, is_unbound)


## Returns `tinh_that` battle-scar density loss multiplier `H_red(E, 0.40)` at [param place_or_id].
static func scar_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> float:
	return _Perks.scar_mult(gd, db, place_or_id)


## Returns `tinh_that` residence `max_grade` lift (`+1` at Stage 1, `+2` at Stage 2+, capped at `5`; honors `grade_realm_min`).
## Returns `{lift, cap, active}`.
static func max_grade_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.max_grade_lift(gd, db, place_or_id)


## Computes effective residence `max_grade` at [param place_or_id], applying `tinh_that` lift capped at `5`.
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return _Perks.effective_max_grade(gd, db, place_or_id)


## Returns `tinh_that` Still-Mind Breakthrough Pavilion bonus at [param place_or_id] for [param player] (F5-gated;
## free at unheld wild sites like `Place 181`).
## - `q_extras_pp = A_cap(true, R, 3.0, 0.5)` (`< 3.0 pp`; `1.00 pp` at `R = 0`, routed strictly inside `q_extras_ceiling_pp = 10 pp`)
## - `backlash_mult = H_red(1 + R, 0.25)` (`0.80` at `R = 0`, applied to `failure_tam_ma_gain` and qi-deviation chance)
## Returns `{active, q_extras_pp, backlash_mult, fee, holder_id, access_tier, label, breakdown}`.
static func breakthrough_pavilion_bonus(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.breakthrough_pavilion_bonus(gd, db, player, place_or_id)


static func _compare_records(a: Variant, b: Variant) -> bool:
	return _Catalog.compare_records(a, b)


## Maps a backend Great Projects refusal code to its canonical Tier-1 `gp.refusal.*` key (`UX A3`, `ADR-0010`).
## Explicitly maps `abode_requirements_not_met -> gp.refusal.grade_or_density_low`.
static func refusal_loc_key(reason: String) -> String:
	return _Catalog.refusal_loc_key(reason)


## Loads `assets/map/places/stages/manifest.json` once into a read-only cache indexed by `"<cid>:<kind>:<stage>"`
## (excluding `"level"` entries) so `GameQuery` precomputes stage art metadata without `FileAccess` in `src/ui/`.
static func stage_manifest_entry(continent_id: int, kind: String, stage: int) -> Dictionary:
	return _Catalog.stage_manifest_entry(continent_id, kind, stage)


## Resolves the near-map stage sprite metadata `{stage_sprite_key, has_custom_stage_art, tile, size_tiles}`
## for [param rec] (handling `"intact"`, `"damaged"` -> `stage - 1`, and `"unpaid"` -> built `stage`).
static func stage_sprite_info(rec: Dictionary, place: Dictionary = {}) -> Dictionary:
	return _Catalog.stage_sprite_info(rec, place)


## Pure read-only wrapper for player standing with [param sect_id].
static func player_standing(db: WorldDB, sect_id: String, player: Character) -> float:
	return _Sim.player_standing(db, sect_id, player)


## Pure read-only wrapper checking whether [param player]'s sect is at war with [param sect].
static func is_player_at_war_with(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	return _Sim.is_player_at_war_with(db, player, sect)


## Pure read-only wrapper checking presence rules for continuous/active perk access.
static func player_present_for_access(player: Character, place_id: String, kind: String) -> bool:
	return _Sim.player_present_for_access(player, place_id, kind)


## Pure read-only Earth purity upkeep discount fraction `clamp(tho_purity * tho_upkeep_cut_per_purity, 0, 0.9)`.
static func tho_upkeep_cut(gd: GameData, tho_purity: float) -> float:
	return _Sim.tho_upkeep_cut(gd, tho_purity)


## Pure read-only estimate of seasonal NPC allocation for a sect-held funding pool (zero mutations).
static func estimate_npc_allocation(gd: GameData, db: WorldDB, rec: Dictionary, holder_id: String) -> int:
	return _Sim.estimate_npc_allocation(gd, db, rec, holder_id)


## Structured Formula F1 `Breakdown.to_dict()` for stage/refinement step [param e] at [param free_lvl].
static func cost_breakdown(gd: GameData, k: String, e: int, free_lvl: int) -> Dictionary:
	return _Perks.cost_breakdown(gd, k, e, free_lvl)


## Structured Formula F6 `Breakdown.to_dict()` for repairing [param damaged_stage] at [param free_lvl].
static func repair_cost_breakdown(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> Dictionary:
	return _Perks.repair_cost_breakdown(gd, k, damaged_stage, free_lvl)


## Structured Formula F2 `Breakdown.to_dict()` for seasonal upkeep (sect or Earth-discounted player ground).
static func upkeep_breakdown(gd: GameData, k: String, s: int, r: int, is_player_ground: bool, tho_purity: float = 0.0) -> Dictionary:
	return _Perks.upkeep_breakdown(gd, k, s, r, is_player_ground, tho_purity)


## Structured Formula F4 per-stage lever breakdown list (`[{id, label_key, value, value_text, aggregation, breakdown, breakdown_steps}]`).
static func lever_breakdowns_for(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary) -> Array[Dictionary]:
	return _Perks.lever_breakdowns_for(gd, db, place, rec)


## Structured Formula F4 Signature Landmark Perk `Breakdown.to_dict()` (live at `r_eff` or preview at `R = 0`).
static func perk_breakdown_for(gd: GameData, kind: String, rec: Dictionary = {}, preview_at_completion: bool = false) -> Dictionary:
	return _Perks.perk_breakdown_for(gd, kind, rec, preview_at_completion)


## Structured Formula F5 outsider fee `Breakdown.to_dict()`.
static func fee_breakdown_for(gd: GameData, player: Character, kind: String, chk: Dictionary) -> Dictionary:
	return _Perks.fee_breakdown_for(gd, player, kind, chk)


## Structured Formula F6 setback probability `Breakdown.to_dict()` for [param province_id].
static func setback_breakdown_for(gd: GameData, db: WorldDB, province_id: String, cause: String = "beast_tide") -> Dictionary:
	return _Perks.setback_breakdown_for(gd, db, province_id, cause)
