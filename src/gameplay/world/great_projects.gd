class_name GreatProjects
extends RefCounted
## Public facade for Great Projects (Đại Công Trình — System #49): catalogue, eligibility, simulation, and perks.

const _Catalog := preload("res://src/gameplay/world/great_projects_catalog.gd")
const _Sim := preload("res://src/gameplay/world/great_projects_sim.gd")
const _Perks := preload("res://src/gameplay/world/great_projects_perks.gd")

## DataRegistry stem (`assets/data/great_projects.json`) and WorldDB table name (`"x"` prefix).
const DATA_FILE := "great_projects"
const TABLE := "great_projects"
## Standing condition, work phase, and work mode enum values.
const STANDING_UNBUILT := "unbuilt"
const STANDING_INTACT := "intact"
const STANDING_UNPAID := "unpaid"
const STANDING_DAMAGED := "damaged"
const PHASE_IDLE := "idle"
const PHASE_FUNDING := "funding"
const PHASE_BUILDING := "building"
const MODE_NONE := ""
const MODE_STAGE := "stage"
const MODE_REFINEMENT := "refinement"
const MODE_REPAIR := "repair"
## Canonical 10 project kind keys, int overflow guard (`10^15`), upkeep priority index, and stage art manifest path.
const CANONICAL_KINDS: Array[String] = _Catalog.CANONICAL_KINDS
const DEFAULT_COST_INT_GUARD: int = _Catalog.DEFAULT_COST_INT_GUARD
const UPKEEP_PRIORITY_INDEX: int = _Catalog.UPKEEP_PRIORITY_INDEX
const STAGE_MANIFEST_PATH := "res://assets/map/places/stages/manifest.json"

static var _pending_shocks: Dictionary = _Sim.pending_shocks
static var _place_elig_cache: Dictionary = _Sim.place_elig_cache


## Clears catalogue geography/manifest caches and transient simulation caches.
static func clear_cache() -> void:
	_Catalog.clear_cache()
	_Sim.clear_sim_caches()


## Sets an injectable stage manifest loader and/or path override for tests.
static func set_stage_manifest_loader(loader: Callable = Callable(), manifest_path: String = "") -> void:
	_Catalog.set_stage_manifest_loader(loader, manifest_path)


## Resets the stage manifest cache and restores default manifest path loading.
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


## Returns the number of named visual stages `N_k` for project kind [param k].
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


## Returns the curated `starting_projects` entry for [param continent_id], or `{}` if none.
static func starting_project_entry(gd: GameData, continent_id: int) -> Dictionary:
	return _Catalog.starting_project_entry(gd, continent_id)


## Resolves the display name for Great Project [param rec] in [param locale], preferring custom Wonder names.
static func project_display_name(gd: GameData, rec: Dictionary, locale: String = "") -> String:
	return _Catalog.project_display_name(gd, rec, locale)


## Resolves the diegetic lore (or kind description fallback) for Great Project [param rec] in [param locale].
static func project_lore(gd: GameData, rec: Dictionary, locale: String = "") -> String:
	return _Catalog.project_lore(gd, rec, locale)


## Returns curated Year-0 Wonders anchored to [param sect_key] or [param seat_cid] (sorted by `continent_id`).
static func starting_wonders_for_sect(gd: GameData, sect_key: String, seat_cid: int = -1) -> Array[Dictionary]:
	return _Catalog.starting_wonders_for_sect(gd, sect_key, seat_cid)


## Returns any authored `place_overrides` kind keys for static integer [param continent_id].
static func place_overrides_for(gd: GameData, continent_id: int) -> Array[String]:
	return _Catalog.place_overrides_for(gd, continent_id)


## Validates `assets/data/great_projects.json` in [param gd]; returns empty [PackedStringArray] when valid.
static func validate_config(gd: GameData) -> PackedStringArray:
	return _Catalog.validate_config(gd)


## Returns read-only static geography fields for [param place] from runtime or weak-cached continent data.
static func place_static_geo(gd: GameData, place: Dictionary) -> Dictionary:
	return _Catalog.place_static_geo(gd, place)


## Returns read-only static geography fields for [param province] from runtime or weak-cached province data.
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


## Returns all records in `db.all("great_projects")` sorted deterministically by ascending `continent_id`.
static func sorted_records(db: WorldDB) -> Array:
	return _Catalog.sorted_records(db)


## Returns all Great Project records located inside [param province_id], in deterministic order.
static func province_records(db: WorldDB, province_id: String) -> Array:
	return _Catalog.province_records(db, province_id)


## Returns true iff any Great Project in [param province_id] (excluding [param exclude_place_id]) has `work_phase != "idle"`.
static func has_active_work_in_province(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return _Catalog.has_active_work_in_province(db, province_id, exclude_place_id)


## Alias of [method has_active_work_in_province].
static func province_has_active_work(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return _Catalog.province_has_active_work(db, province_id, exclude_place_id)


## Builds a canonical orthogonal Great Project record (`great-projects.md` Rule 14).
static func make_record(
	place_id: String, continent_id: int, province_id: String, kind: String, stage: int = 0, opts: Dictionary = {}
) -> Dictionary:
	return _Catalog.make_record(place_id, continent_id, province_id, kind, stage, opts)


## Idempotently coerces a Great Project record's fields back to canonical types after JSON deserialization.
static func normalize_record(rec: Dictionary) -> Dictionary:
	return _Catalog.normalize_record(rec)


## Idempotently ensures additive `gp_st_season` and `gp_st_raw_used` exist on a player `"people"` record.
static func ensure_player_gp_fields(rec: Dictionary) -> void:
	_Catalog.ensure_player_gp_fields(rec)


## Evaluates all eligible Great Project kinds for [param place_or_id] honoring predicates and `place_overrides`.
static func eligible_kinds(
	gd: GameData, db: WorldDB, place_or_id: Variant, province_or_id: Variant = null, opts: Dictionary = {}
) -> Array[String]:
	return _Catalog.eligible_kinds(gd, db, place_or_id, province_or_id, opts)


## Evaluates strictly whether [param place_or_id] satisfies the Rule 3 predicate for [param kind].
static func is_kind_eligible_by_predicate(
	gd: GameData, db: WorldDB, place_or_id: Variant, kind: String, province_or_id: Variant = null, opts: Dictionary = {}
) -> bool:
	return _Catalog.is_kind_eligible_by_predicate(gd, db, place_or_id, kind, province_or_id, opts)


## Checks dedicated monument slot availability and province concurrency (`great-projects.md` Rule 2).
static func can_host_project(
	gd: GameData,
	db: WorldDB,
	place_or_id: Variant,
	kind: String = "",
	check_province_work: bool = true,
	opts: Dictionary = {}
) -> Dictionary:
	return _Catalog.can_host_project(gd, db, place_or_id, kind, check_province_work, opts)


## Deterministically seeds the curated Year-0 `starting_projects` into `db`'s `"great_projects"` table.
static func init_starting_projects(gd: GameData, db: WorldDB) -> int:
	return _Catalog.init_starting_projects(gd, db)


## Deterministic half-up integer rounding matching Character Stats and `great-projects.md` Formulas.
static func round_half_up(x: float) -> int:
	return _Catalog.round_half_up(x)


## Returns the configured 64-bit integer overflow pre-clamp guard (`cost_int_guard`, default `10^15`).
static func cost_int_guard(gd: GameData) -> int:
	return _Catalog.cost_int_guard(gd)


## Unified exact integer cash vs in-kind split (`cash + kind == amt`).
static func split_cash_kind(amt: int, goods_frac: float = 0.5) -> Dictionary:
	return _Catalog.split_cash_kind(amt, goods_frac)


## Deterministic monument owner resolution (`""`, `"player:<id>"`, or active sect id).
static func gp_holder(db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> String:
	return _Catalog.gp_holder(db, place, province, record)


## Classifies a resolved [method gp_holder] string into `"unheld"`, `"player"`, or `"sect"`.
static func holder_kind(holder_id: String) -> String:
	return _Catalog.holder_kind(holder_id)


## Returns the holder sect's `Institutions` level.
static func institutions_level(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	return _Catalog.institutions_level(gd, db, sect)


## Computes `free_lvl = ceil(I_holder / 2)` for a sect's `Institutions` level.
static func free_level_from_institutions(i_lvl: float) -> int:
	return _Catalog.free_level_from_institutions(i_lvl)


## Resolves `free_lvl` for [param place] (player abode, wild site, or sect holder).
static func free_level_for(
	gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}
) -> int:
	return _Catalog.free_level_for(gd, db, place, province, record)


## Returns effective standing stage (`0` when unbuilt/unpaid, `stage - 1` when damaged, `stage` when intact).
static func effective_stage(rec: Dictionary) -> int:
	return _Catalog.effective_stage(rec)


## Returns effective refinement tier (`0` unless `"intact"` at `stage >= N_k`).
static func effective_refinement(gd: GameData, rec: Dictionary) -> int:
	return _Catalog.effective_refinement(gd, rec)


## True iff [param rec] is `"intact"` and has completed all `N_k` named stages.
static func is_complete_active(gd: GameData, rec: Dictionary) -> bool:
	return _Catalog.is_complete_active(gd, rec)


## Alias of [method is_complete_active].
static func is_perk_active(gd: GameData, rec: Dictionary) -> bool:
	return _Catalog.is_perk_active(gd, rec)


## Returns unsurcharged float64 `base_cost(k, e)` for step [param e].
static func base_cost(gd: GameData, k: String, e: int) -> float:
	return _Catalog.base_cost(gd, k, e)


## Formula F1: surcharged cost of step [param e] at [param free_lvl], pre-clamped against `cost_int_guard`.
static func stage_cost(gd: GameData, k: String, e: int, free_lvl: int) -> int:
	return _Catalog.stage_cost(gd, k, e, free_lvl)


## Formula F1: construction duration in seasons for step [param e].
static func build_seasons(gd: GameData, k: String, e: int) -> int:
	return _Catalog.build_seasons(gd, k, e)


## Cumulative unsurcharged `C_base(k, s, R)` in float64.
static func cumulative_base_cost(gd: GameData, k: String, s: int, r: int = 0) -> float:
	return _Catalog.cumulative_base_cost(gd, k, s, r)


## Formula F2: sect-held seasonal upkeep in spirit stones (`0` for Permanent kinds or `s == 0`).
static func upkeep_season(gd: GameData, k: String, s: int, r: int = 0) -> int:
	return _Catalog.upkeep_season(gd, k, s, r)


## Formula F2: Phase-2 Player Own Ground seasonal upkeep with Earth purity discount.
static func upkeep_player_ground(gd: GameData, k: String, s: int, r: int, tho_purity: float) -> int:
	return _Catalog.upkeep_player_ground(gd, k, s, r, tho_purity)


## Returns `{sect_id: [[rec, total_amt, cash_amt, kind_amt], ...]}` sparsely over `great_projects`.
static func upkeep_bills_by_sect(gd: GameData, db: WorldDB, goods_frac: float = 0.5) -> Dictionary:
	return _Catalog.upkeep_bills_by_sect(gd, db, goods_frac)


## Returns the total Great Project seasonal upkeep billed to [param sect_id].
static func sect_upkeep_due(gd: GameData, db: WorldDB, sect_id: String) -> float:
	return _Catalog.sect_upkeep_due(gd, db, sect_id)


## Pure Formula F3 bounded allocation math (`npc_alloc`, `gp_cash`, `gp_kind`).
static func compute_npc_allocation(
	gd: GameData, t_track: float, burned: float, goods_frac: float, rem_lt: int
) -> Dictionary:
	return _Sim.compute_npc_allocation(gd, t_track, burned, goods_frac, rem_lt)


## Pre-indexes all Great Project records once per season for `WorldMoney._treasury_rule()`.
static func build_allocation_ctx(db: WorldDB) -> Dictionary:
	return _Sim.build_allocation_ctx(db)


static func _eligible_kinds_cached(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary) -> Array[String]:
	return _Sim.eligible_kinds_cached(gd, db, place, province)


## Invoked by `WorldMoney._treasury_rule` for one investing sect to select/resume and fund a Great Project.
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
	gp_ctx: Variant = null
) -> Dictionary:
	return _Sim.plan_sect_allocation(
		gd, db, sect, t_track, burned, goods_frac, reserve_v, tr_before, year, season_i, provs_by_payer, gp_ctx
	)


## Commits a player pledge of [param amount] spirit stones into the active `"funding"` pool at [param place_id].
static func pledge_player(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	amount: int,
	s_idx: int,
	year: int = 0,
	season_i: int = 0
) -> Dictionary:
	return _Sim.pledge_player(gd, db, player, place_id, amount, s_idx, year, season_i)


## Evaluates Phase-2 Player Own Ground commissioning eligibility (`great-projects.md` Rule 12).
static func check_own_ground_eligibility(
	gd: GameData, db: WorldDB, player: Character, place: Dictionary, sheet: StatSheet = null
) -> Dictionary:
	return _Sim.check_own_ground_eligibility(gd, db, player, place, sheet)


## Opens a `"stage"`, `"refinement"`, or `"repair"` funding order at [param place_id].
static func start_work_order(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	work_mode: String,
	kind: String = "",
	year: int = 0,
	season_i: int = 0,
	sheet: StatSheet = null
) -> Dictionary:
	return _Sim.start_work_order(gd, db, player, place_id, work_mode, kind, year, season_i, sheet)


## Commissions Stage 1 of [param project_kind] on the player's own ground.
static func commission_own_ground(
	gd: GameData,
	db: WorldDB,
	player: Character,
	project_kind: String,
	year: int = 0,
	season_i: int = 0,
	sheet: StatSheet = null
) -> Dictionary:
	return _Sim.commission_own_ground(gd, db, player, project_kind, year, season_i, sheet)


## Formula F5: evaluates the 4 ordered active-perk access gates at [param place_or_id] for [param player].
static func access_check(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Sim.access_check(gd, db, player, place_or_id)


## Toggles an opt-in continuous active-perk access pass for [param player] at [param place_id].
static func toggle_player_access(
	gd: GameData, db: WorldDB, player: Character, place_id: String, enabled: bool, s_idx: int
) -> Dictionary:
	return _Sim.toggle_player_access(gd, db, player, place_id, enabled, s_idx)


## Processes seasonal/yearly renewal & zero-debt auto-pause for continuous access toggles on [param player].
static func bill_player_access_toggles(
	gd: GameData, db: WorldDB, player: Character, s_idx: int, year_rolled: bool
) -> Array:
	return _Sim.bill_player_access_toggles(gd, db, player, s_idx, year_rolled)


## Bills Phase-2 Player Own Ground Upkept monuments each season.
static func bill_player_own_ground_upkeep(gd: GameData, db: WorldDB, player: Character) -> Array:
	return _Sim.bill_player_own_ground_upkeep(gd, db, player)


## Called when the player leaves [param old_home_id] (`great-projects.md` Rule 12).
static func on_player_leave_home(gd: GameData, db: WorldDB, player: Character, old_home_id: String) -> void:
	_Sim.on_player_leave_home(gd, db, player, old_home_id)


## Called on player death (`_end_life`; Rule 12).
static func on_player_death(gd: GameData, db: WorldDB, player_id: String, home_id: String) -> void:
	_Sim.on_player_death(gd, db, player_id, home_id)


## Returns the strongest (`min`) setback mitigation multiplier from completed `ho_thanh_dai_tran` in [param province_id].
static func ward_factor_in_province(gd: GameData, db: WorldDB, province_id: String) -> float:
	return _Sim.ward_factor_in_province(gd, db, province_id)


## Returns the total effective level of ordinary `warding_wall` buildings in [param province].
static func wall_level_in_province(gd: GameData, province: Dictionary) -> int:
	return _Sim.wall_level_in_province(gd, province)


## Formula F6: war / beast-tide setback probability.
static func setback_prob(gd: GameData, cause: String, wall_lvl: int, gp_ward_factor: float = 1.0) -> float:
	return _Sim.setback_prob(gd, cause, wall_lvl, gp_ward_factor)


## Formula F6: repair cost pre-clamped at `cost_int_guard`.
static func repair_cost(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> int:
	return _Sim.repair_cost(gd, k, damaged_stage, free_lvl)


## Formula F6: repair duration `max(1, ceil(build_seasons(k, damaged_stage) / 2))`.
static func repair_seasons(gd: GameData, k: String, damaged_stage: int) -> int:
	return _Sim.repair_seasons(gd, k, damaged_stage)


## Deterministic keyed setback roll (`ADR-0002` Rule 4).
static func roll_setback(
	gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int, season_i: int, roll_override: float = -1.0
) -> bool:
	return _Sim.roll_setback(gd, db, rec, cause, year, season_i, roll_override)


## Applies Rule 10 Step A & Step B setback transitions on [param rec].
static func apply_setback(
	gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int = 0, season_i: int = 0
) -> bool:
	return _Sim.apply_setback(gd, db, rec, cause, year, season_i)


## Queues a province shock (`"beast_tide"`, `"conquest"`, `"war_raid"`) for S6 step 5.
static func enqueue_shock(db: WorldDB, province_id: String, cause: String) -> void:
	_Sim.enqueue_shock(db, province_id, cause)


## Rule 11 Conquest & Territory Transfer handler (`AC-GP-18`); returns affected `place_id`s.
static func on_holder_changed(
	gd: GameData,
	db: WorldDB,
	target_id: String,
	old_holder: String,
	new_holder: String,
	is_conquest: bool = false,
	year: int = 0,
	season_i: int = 0
) -> Array:
	return _Sim.on_holder_changed(gd, db, target_id, old_holder, new_holder, is_conquest, year, season_i)


## Sparse S6 progression step over `db.table("great_projects")`.
static func season_step(gd: GameData, db: WorldDB, year: int, season_i: int) -> Dictionary:
	return _Sim.season_step(gd, db, year, season_i)


## Formula F4: linear-to-logarithmic per-stage & refinement lever `L_eff(per_stage, s, R)`.
static func l_eff(per_stage: float, s: int, r: int = 0) -> float:
	return _Perks.l_eff(per_stage, s, r)


## Formula F4: effective scale argument `E = s_eff + ln(1 + R_eff)` for a monument record.
static func eff_scale_e(gd: GameData, rec: Dictionary) -> float:
	return _Perks.eff_scale_e(gd, rec)


## Formula F4: hyperbolic reduction multiplier `H_red(x, c) = 1 / (1 + c * x)`.
static func h_red(x: float, c: float) -> float:
	return _Perks.h_red(x, c)


## Formula F4: asymptotic bounded cap bonus `A_cap`.
static func a_cap(is_complete: bool, r: int, m_asym: float, c_a: float = 0.5) -> float:
	return _Perks.a_cap(is_complete, r, m_asym, c_a)


## Formula F4: divide-the-miss probability/fit lift `D_miss(p, c_m, x)`.
static func d_miss(p: float, c_m: float, x: float) -> float:
	return _Perks.d_miss(p, c_m, x)


## Lightweight O(K) revision signature across all standing Great Projects for cache invalidation.
static func state_signature(db: WorldDB) -> int:
	return _Perks.state_signature(db)


## Evaluates Formula F5 gates for a per-stage active lever (`effective_stage >= 1`).
static func access_check_lever(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.access_check_lever(gd, db, player, place_or_id)


## Checks whether an active Signature Landmark Perk at [param place_or_id] is usable for [param player].
static func is_active_perk_enabled(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	require_toggle_for_paid: bool = true
) -> Dictionary:
	return _Perks.is_active_perk_enabled(gd, db, player, place_or_id, expected_kind, require_toggle_for_paid)


## Charges a per-use outsider access fee (`dan_lo`, `tinh_that`) via `MoneyLedger.player_pay`.
static func charge_per_use_perk_fee(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	allow_partial_stage: bool = false
) -> Dictionary:
	return _Perks.charge_per_use_perk_fee(gd, db, player, place_or_id, expected_kind, allow_partial_stage)


## Resolves the dominant vein element (`moc`/`hoa`/`tho`/`kim`/`thuy`) for a `linh_mach_cu`.
static func vein_element_for_place(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary = {}) -> String:
	return _Perks.vein_element_for_place(gd, db, place, rec)


## Returns place-scoped Layer-2 density bonus from `tu_linh_dai_tran` or `linh_mach_cu`.
static func place_density_bonus(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.place_density_bonus(gd, db, place_or_id)


## Returns `tu_linh_dai_tran` city `settled_density_cap` lift (`< +0.30`).
static func settled_cap_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.settled_cap_lift(gd, db, place_or_id)


## Returns `linh_mach_cu` vein element share push at [param place_or_id].
static func place_element_push(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.place_element_push(gd, db, place_or_id)


## Returns `tu_linh_dai_tran` Layer-1 yearly `Tụ Linh Trận` upkeep multiplier (F5-gated).
static func layer1_array_upkeep_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.layer1_array_upkeep_mult(gd, db, player, place_or_id)


## Applies `linh_mach_cu` Living Vein Irrigation divide-the-miss `D_miss` at [param place_or_id].
static func herb_fit_apply(
	gd: GameData, db: WorldDB, place_or_id: Variant, base_fit: float, herb_element: String = ""
) -> Dictionary:
	return _Perks.herb_fit_apply(gd, db, place_or_id, base_fit, herb_element)


## Returns `linh_mach_cu` excess reserve drain multiplier for [param site_kind] (`1.0` for `linh_thach`).
static func reserve_drain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, site_kind: String) -> float:
	return _Perks.reserve_drain_mult(gd, db, province_or_id, site_kind)


## Batch O(K) map `province_id -> non-linh_thach reserve drain multiplier` for `MapProduction.season`.
static func reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.reserve_drain_by_province(gd, db)


## Sums additive `linh_dien` province herb output and mortal population capacity in [param province_or_id].
static func province_herb_out_and_cap(gd: GameData, db: WorldDB, province_or_id: Variant) -> Dictionary:
	return _Perks.province_herb_out_and_cap(gd, db, province_or_id)


## Sums additive `infra[gp]` across `thien_the`, `thuong_hoi_quan`, and `hai_de` in [param province_or_id].
static func province_infra_bonus(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.province_infra_bonus(gd, db, province_or_id)


## Batch O(K) province bonus maps `{infra, cap_b, herb_out}` for `Provinces`.
static func province_flow_maps(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.province_flow_maps(gd, db)


## Returns multiplicative shock mitigation (`min` multiplier in province) for `Provinces._apply_event_hits`.
static func province_shock_mult(gd: GameData, db: WorldDB, province_or_id: Variant, event_kind: String) -> float:
	return _Perks.province_shock_mult(gd, db, province_or_id, event_kind)


## Returns `linh_dien` Century Terrace direct `Δage` multiplier (F5-gated).
static func private_field_age_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.private_field_age_mult(gd, db, player, place_or_id)


## True if [param biome_name] is a mountain/karst/highland/gorge biome eligible for `thien_the`.
static func is_mountain_biome(biome_name: String) -> bool:
	return _Perks.is_mountain_biome(biome_name)


## Returns `thien_the` terrain cost multiplier `H_red(E, 0.15)` (`min` in province) for mountain biomes.
static func travel_terrain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, biome_name: String) -> float:
	return _Perks.travel_terrain_mult(gd, db, province_or_id, biome_name)


## Returns `thien_the` province encounter hazard multiplier `H_red(1 + R, 0.30)`.
static func travel_hazard_mult(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.travel_hazard_mult(gd, db, province_or_id)


## Returns `thien_the` arrival leftover-season cultivation multiplier at destination.
static func travel_arrival_eta_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.travel_arrival_eta_mult(gd, db, place_or_id)


## Returns `hai_de` coastal/river port route time and storm hazard multipliers.
static func port_route_mult(gd: GameData, db: WorldDB, province_or_place_id: Variant) -> Dictionary:
	return _Perks.port_route_mult(gd, db, province_or_place_id)


## Batch O(K) travel modifier lookup keyed by `province_id` and `region_id` for `Travel.plan`.
static func travel_modifier_maps(gd: GameData, db: WorldDB) -> Dictionary:
	return _Perks.travel_modifier_maps(gd, db)


## Returns `hai_de` Formula F water/port market-link transport threshold `τ` multiplier.
static func water_link_tau_mult(gd: GameData, db: WorldDB, market_a_id: String, market_b_id: String) -> float:
	return _Perks.water_link_tau_mult(gd, db, market_a_id, market_b_id)


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` in [param region_id]).
static func region_trade_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_trade_equiv(gd, db, region_id)


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` across regions served by [param market_rec]).
static func market_trade_equiv(gd: GameData, db: WorldDB, market_rec: Dictionary) -> float:
	return _Perks.market_trade_equiv(gd, db, market_rec)


## Sums additive `ho_thanh_dai_tran` Military-level equivalent into province `safe_v`.
static func province_military_safe_equiv(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	return _Perks.province_military_safe_equiv(gd, db, province_or_id)


## Returns `ho_thanh_dai_tran` Military-level equivalent for [param region_id] (`max` of province sums).
static func region_military_safe_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_military_safe_equiv(gd, db, region_id)


## Returns `thuong_hoi_quan` Guild Broker Exchange VIP terms at [param place_or_id] (F5-gated).
static func market_vip_terms(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.market_vip_terms(gd, db, player, place_or_id)


## Returns `ho_thanh_dai_tran` F8 `def` lift (`max` per region across intact completed monuments).
static func region_defense_bonus(
	gd: GameData, db: WorldDB, region_id: String, is_seat: bool = false, base_seat_def: float = 1.20
) -> Dictionary:
	return _Perks.region_defense_bonus(gd, db, region_id, is_seat, base_seat_def)


## Returns `tang_kinh_cac` sect-scoped intake tier-roll bonus and Institutions stock/board equivalent.
static func sect_scripture_bonus(gd: GameData, db: WorldDB, sect_id: String) -> Dictionary:
	return _Perks.sect_scripture_bonus(gd, db, sect_id)


## Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier (F5-gated).
static func study_mastery_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	return _Perks.study_mastery_mult(gd, db, player, place_or_id)


## Returns `tang_kinh_cac` extra manual/blueprint shelf slots at [param place_or_id] (capped at `2`).
static func archive_extra_slots(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return _Perks.archive_extra_slots(gd, db, place_or_id)


## Returns `dan_lo` regional hall-level equivalent (`max` in [param region_id]) for `CraftEconomy.ps_at`.
static func region_craft_ps_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	return _Perks.region_craft_ps_equiv(gd, db, region_id)


## Returns `dan_lo` seat craft bonuses at [param place_or_id] for [param player] (F5-gated).
static func seat_craft_bonus(
	gd: GameData, db: WorldDB, player: Character, place_or_id: Variant, is_unbound: bool = false
) -> Dictionary:
	return _Perks.seat_craft_bonus(gd, db, player, place_or_id, is_unbound)


## Returns `tinh_that` battle-scar density loss multiplier `H_red(E, 0.40)` at [param place_or_id].
static func scar_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> float:
	return _Perks.scar_mult(gd, db, place_or_id)


## Returns `tinh_that` residence `max_grade` lift (`+1` at Stage 1, `+2` at Stage 2+, capped at `5`).
static func max_grade_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	return _Perks.max_grade_lift(gd, db, place_or_id)


## Computes effective residence `max_grade` at [param place_or_id], applying `tinh_that` lift capped at `5`.
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	return _Perks.effective_max_grade(gd, db, place_or_id)


## Returns `tinh_that` Still-Mind Breakthrough Pavilion bonus at [param place_or_id] for [param player].
static func breakthrough_pavilion_bonus(
	gd: GameData, db: WorldDB, player: Character, place_or_id: Variant
) -> Dictionary:
	return _Perks.breakthrough_pavilion_bonus(gd, db, player, place_or_id)


static func _compare_records(a: Variant, b: Variant) -> bool:
	return _Catalog.compare_records(a, b)


## Maps a backend Great Projects refusal code to its canonical Tier-1 `gp.refusal.*` key.
static func refusal_loc_key(reason: String) -> String:
	return _Catalog.refusal_loc_key(reason)


## Loads `assets/map/places/stages/manifest.json` once into a read-only cache indexed by `"<cid>:<kind>:<stage>"`.
static func stage_manifest_entry(continent_id: int, kind: String, stage: int) -> Dictionary:
	return _Catalog.stage_manifest_entry(continent_id, kind, stage)


## Resolves near-map stage sprite metadata `{stage_sprite_key, has_custom_stage_art, tile, size_tiles}`.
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


## Structured Formula F2 `Breakdown.to_dict()` for seasonal upkeep.
static func upkeep_breakdown(
	gd: GameData, k: String, s: int, r: int, is_player_ground: bool, tho_purity: float = 0.0
) -> Dictionary:
	return _Perks.upkeep_breakdown(gd, k, s, r, is_player_ground, tho_purity)


## Structured Formula F4 per-stage lever breakdown list.
static func lever_breakdowns_for(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary) -> Array[Dictionary]:
	return _Perks.lever_breakdowns_for(gd, db, place, rec)


## Structured Formula F4 Signature Landmark Perk `Breakdown.to_dict()`.
static func perk_breakdown_for(
	gd: GameData, kind: String, rec: Dictionary = {}, preview_at_completion: bool = false
) -> Dictionary:
	return _Perks.perk_breakdown_for(gd, kind, rec, preview_at_completion)


## Structured Formula F5 outsider fee `Breakdown.to_dict()`.
static func fee_breakdown_for(gd: GameData, player: Character, kind: String, chk: Dictionary) -> Dictionary:
	return _Perks.fee_breakdown_for(gd, player, kind, chk)


## Structured Formula F6 setback probability `Breakdown.to_dict()` for [param province_id].
static func setback_breakdown_for(
	gd: GameData, db: WorldDB, province_id: String, cause: String = "beast_tide"
) -> Dictionary:
	return _Perks.setback_breakdown_for(gd, db, province_id, cause)
