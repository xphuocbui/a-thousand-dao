//! Cave Abode & Home Works (`S6_abode`), preserving Tụ Linh layer-1 `home_array_density`,
//! free grade-1 starting room, and NPC aggregate seasonal upkeep/upgrades/ruins.
//!
//! Mirrors `src/gameplay/world/cave_abode.gd` and `assets/data/cave_abode.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SimError, SimResult, fnv1a_64_str, gmath};
use sim_data::{DataVal, GameData, PlaceRecord, RealmDef};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use crate::economy::ord_map_to_json;

pub use super::cave_abode_npc::npc_season;

/// Parsed `assets/data/cave_abode.json` configuration.
#[derive(Debug, Clone, Deserialize)]
pub struct CaveAbodeConfig {
    pub slots_by_grade: Vec<i64>,
    pub level_margin: i64,
    pub grade_cost_frac: OrdMap<String, f64>,
    pub upkeep_frac: Vec<f64>,
    pub grade_fade_seasons: i64,
    pub claim_frac: f64,
    pub top_grade_by_realm: Vec<i64>,
    pub npc_reserve_mult: f64,
    pub npc_raise_p: f64,
    pub array_fade_seasons: i64,
    pub ruin_min_grade: i64,
    pub ruin_cap: usize,
    pub ruin_search_radius: i64,
    pub grade_surcharge: f64,
}

/// Default `map_works.json` parameters needed by `CaveAbode`.
#[derive(Debug, Clone, Deserialize)]
pub(super) struct MapWorksSubset {
    #[serde(default = "default_abode_cost_frac")]
    pub(super) abode_cost_frac: f64,
    #[serde(default = "default_tho_cut")]
    pub(super) tho_upkeep_cut_per_purity: f64,
}

const fn default_abode_cost_frac() -> f64 {
    0.05
}

const fn default_tho_cut() -> f64 {
    0.004
}

static CAVE_ABODE_CFG_CACHE: OnceLock<CaveAbodeConfig> = OnceLock::new();
static MAP_WORKS_SUBSET_CACHE: OnceLock<MapWorksSubset> = OnceLock::new();
static REALM_LT_MAX_CACHE: OnceLock<[f64; 5]> = OnceLock::new();

fn default_cave_abode_config() -> CaveAbodeConfig {
    let mut grade_cost_frac = OrdMap::new();
    grade_cost_frac.insert("2".to_owned(), 0.25);
    grade_cost_frac.insert("3".to_owned(), 0.75);
    grade_cost_frac.insert("4".to_owned(), 2.0);
    grade_cost_frac.insert("5".to_owned(), 5.0);
    CaveAbodeConfig {
        slots_by_grade: vec![2, 3, 4, 5, 6],
        level_margin: 2,
        grade_cost_frac,
        upkeep_frac: vec![0.0005, 0.001, 0.0025, 0.005, 0.01],
        grade_fade_seasons: 4,
        claim_frac: 0.5,
        top_grade_by_realm: vec![3, 3, 4, 5, 5],
        npc_reserve_mult: 2.0,
        npc_raise_p: 0.05,
        array_fade_seasons: 4,
        ruin_min_grade: 3,
        ruin_cap: 40,
        ruin_search_radius: 6,
        grade_surcharge: 2.0,
    }
}

/// Parses a [`CaveAbodeConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn cave_abode_config_from_gd(gd: &GameData) -> CaveAbodeConfig {
    if gd.cave_abode.config.is_empty() {
        return default_cave_abode_config();
    }
    serde_json::from_value(ord_map_to_json(&gd.cave_abode.config))
        .unwrap_or_else(|_| default_cave_abode_config())
}

/// Seeds the cached `cave_abode` and `map_works` configs from loaded [`GameData`].
pub fn init_cave_abode_from_gd(gd: &GameData) {
    if !gd.cave_abode.config.is_empty() {
        let _ = CAVE_ABODE_CFG_CACHE.set(cave_abode_config_from_gd(gd));
    }
    if !gd.map_works.config.is_empty() {
        let abode_cost_frac = gd
            .map_works
            .config
            .get("abode_cost_frac")
            .and_then(DataVal::as_f64)
            .unwrap_or_else(default_abode_cost_frac);
        let tho_upkeep_cut_per_purity = gd
            .map_works
            .config
            .get("tho_upkeep_cut_per_purity")
            .and_then(DataVal::as_f64)
            .unwrap_or_else(default_tho_cut);
        let _ = MAP_WORKS_SUBSET_CACHE.set(MapWorksSubset {
            abode_cost_frac,
            tho_upkeep_cut_per_purity,
        });
    }
    if !gd.events_budgets.per_realm.is_empty() {
        let realms: Vec<&RealmDef> = gd.realms.iter().map(|(_, _, r)| r).collect();
        let mut budgets = REALM_LT_BUDGET_FALLBACK;
        for (idx, slot) in budgets.iter_mut().enumerate() {
            *slot = realm_budget_max(Some(gd), &realms, idx as i64);
        }
        let _ = REALM_LT_MAX_CACHE.set(budgets);
    }
}

fn cached_realm_lt_max(realm_index: i64) -> f64 {
    let idx = realm_index.clamp(0, 4) as usize;
    REALM_LT_MAX_CACHE
        .get()
        .copied()
        .unwrap_or(REALM_LT_BUDGET_FALLBACK)[idx]
}

/// Returns cached [`CaveAbodeConfig`] seeded via [`init_cave_abode_from_gd`].
#[must_use]
pub fn cave_abode_config() -> &'static CaveAbodeConfig {
    static FALLBACK: OnceLock<CaveAbodeConfig> = OnceLock::new();
    CAVE_ABODE_CFG_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_cave_abode_config))
}

pub(super) fn map_works_subset() -> &'static MapWorksSubset {
    static FALLBACK: MapWorksSubset = MapWorksSubset {
        abode_cost_frac: 0.05,
        tho_upkeep_cut_per_purity: 0.004,
    };
    MAP_WORKS_SUBSET_CACHE.get().unwrap_or(&FALLBACK)
}

/// Reads an abode work definition directly from `gd.map_works.works`.
#[must_use]
pub fn work_def<'a>(gd: &'a GameData, work_id: &str) -> Option<&'a DataVal> {
    gd.map_works.works.get(&work_id.to_owned())
}

/// Computes the build cost (in linh thach) for level `level` of `work_id` from `gd.map_works`.
#[must_use]
pub fn work_cost_lt(gd: &GameData, work_id: &str, level: i64) -> Option<f64> {
    let def = work_def(gd, work_id)?;
    let base = def.get("cost_lt").and_then(DataVal::as_f64)?;
    let growth = def
        .get("cost_growth")
        .and_then(DataVal::as_f64)
        .unwrap_or(2.0);
    let lv = level.max(1) as f64;
    Some(gmath::round(base * gmath::pow(growth, lv - 1.0)))
}

/// Realm wealth budgets (`linh_thach_max`) matching `assets/data/events_budgets.json:per_realm`.
const REALM_LT_BUDGET_FALLBACK: [f64; 5] = [80.0, 600.0, 5_000.0, 40_000.0, 300_000.0];

pub(super) fn realm_budget_max(
    gd: Option<&GameData>,
    realms: &[&RealmDef],
    realm_index: i64,
) -> f64 {
    let idx = realm_index.max(0) as usize;
    if let Some(data) = gd {
        if let Some(rdef) = realms.get(idx)
            && let Some(val) = data
                .events_budgets
                .per_realm
                .get(&rdef.id)
                .and_then(|m| m.get("linh_thach_max"))
                .and_then(DataVal::as_f64)
        {
            return val.max(1.0);
        }
        if let Some(val) = data
            .events_budgets
            .per_realm
            .get(&idx.to_string())
            .and_then(|m| m.get("linh_thach_max"))
            .and_then(DataVal::as_f64)
        {
            return val.max(1.0);
        }
    }
    REALM_LT_BUDGET_FALLBACK[idx.min(REALM_LT_BUDGET_FALLBACK.len() - 1)]
}

/// Reads Tụ Linh layer-1 `home_array_density` bonus on `place` (never dropped by abode updates).
#[must_use]
pub fn home_array_density(place: &PlaceRecord) -> f64 {
    if let Some(d) = place
        .qi
        .as_ref()
        .and_then(|q| q.get("home_array_density"))
        .and_then(Value::as_f64)
    {
        return d.max(0.0);
    }
    place
        .qi
        .as_ref()
        .and_then(|q| q.get("abode"))
        .and_then(|ab| ab.get("home_array_density"))
        .and_then(Value::as_f64)
        .or_else(|| {
            place
                .array
                .as_ref()
                .and_then(|a| a.get("home_array_density"))
                .and_then(Value::as_f64)
        })
        .unwrap_or(0.0)
        .max(0.0)
}

/// Writes Tụ Linh layer-1 `home_array_density` onto `place.qi` without overwriting sibling fields.
pub fn set_home_array_density(place: &mut PlaceRecord, density: f64) {
    let mut qi_obj = place
        .qi
        .as_ref()
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    qi_obj.insert("home_array_density".to_owned(), json!(density.max(0.0)));
    place.qi = Some(Value::Object(qi_obj));
}

/// Maps Cave Abode Grade `g` (`1..=5`) to its anchored wealth-tier index `g - 1` (`0..=4`),
/// decoupling abode raise/upkeep budgets from owner `realm_index` (`RC-036` / `T-045`).
#[must_use]
pub fn grade_tier_index(grade: i64) -> i64 {
    grade.clamp(1, 5) - 1
}

/// F1: cost to raise an abode to `grade` (2-5), anchored to `linh_thach_max[grade - 1]`;
/// **free (`0`) for grade 1** (`RC-036`: eliminates the 3,750× realm-timing exploit).
#[must_use]
pub fn grade_cost(grade: i64, _realm_index: i64) -> i64 {
    if grade <= 1 {
        return 0;
    }
    let cfg = cave_abode_config();
    let bud = cached_realm_lt_max(grade_tier_index(grade));
    let frac = cfg
        .grade_cost_frac
        .get(&grade.to_string())
        .copied()
        .unwrap_or(0.0);
    gmath::round(bud * frac) as i64
}

/// F2: seasonal upkeep for a `grade`-`1..=5` abode anchored to `linh_thach_max[grade - 1]`
/// and discounted by Thổ purity `tho` (`RC-036`).
#[must_use]
pub fn grade_upkeep(grade: i64, _realm_index: i64, tho: f64) -> i64 {
    let cfg = cave_abode_config();
    let mw = map_works_subset();
    let bud = cached_realm_lt_max(grade_tier_index(grade));
    let idx = (grade.clamp(1, cfg.upkeep_frac.len() as i64) - 1) as usize;
    let frac = cfg.upkeep_frac[idx];
    let cut = gmath::clamp_f64(tho * mw.tho_upkeep_cut_per_purity, 0.0, 0.9);
    gmath::ceili(gmath::snappedf(bud * frac * (1.0 - cut), 0.000_001)).max(1)
}

/// F3: work slots at `grade` (1-5).
#[must_use]
pub fn slots(grade: i64) -> i64 {
    let cfg = cave_abode_config();
    let idx = (grade.clamp(1, cfg.slots_by_grade.len() as i64) - 1) as usize;
    cfg.slots_by_grade[idx]
}

/// F3: free work level at `grade` (`grade + level_margin`).
#[must_use]
pub fn free_level(grade: i64) -> i64 {
    grade + cave_abode_config().level_margin
}

/// F3: surcharge multiplier for work `level` at `grade`.
#[must_use]
pub fn price_mult(grade: i64, level: i64) -> f64 {
    let extra = (level - free_level(grade)).max(0) as f64;
    gmath::pow(cave_abode_config().grade_surcharge, extra)
}

/// Highest grade allowed for `realm_index`.
#[must_use]
pub fn top_grade(realm_index: i64) -> i64 {
    let cfg = cave_abode_config();
    let idx = realm_index.clamp(0, (cfg.top_grade_by_realm.len() as i64) - 1) as usize;
    cfg.top_grade_by_realm[idx]
}

/// F4: claim fee for an abandoned abode/ruin.
#[must_use]
pub fn claim_fee(realm_index: i64) -> i64 {
    let cfg = cave_abode_config();
    let mw = map_works_subset();
    let bud = cached_realm_lt_max(realm_index);
    gmath::round(bud * mw.abode_cost_frac * cfg.claim_frac) as i64
}

/// F4: grade restored when claiming a ruin (`min(max(1, before - 1), top_grade[realm])`).
#[must_use]
pub fn grade_after(grade_before: i64, realm_index: i64) -> i64 {
    (grade_before - 1).max(1).min(top_grade(realm_index))
}

/// F5: keyed seasonal roll (`abode:<seed>:<pid>:<abs_season>`, zero `session.rng` draws).
#[must_use]
pub fn npc_roll(seed_s: &str, pid: &str, abs_season: i64) -> f64 {
    let key = format!("abode:{seed_s}:{pid}:{abs_season}");
    let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&key));
    rng.randf() as f64
}

/// F5: whether an NPC at grade `g` with `purse` upgrades this season given roll `u`.
#[must_use]
pub fn npc_raises(g: i64, realm_index: i64, purse: f64, u: f64) -> bool {
    let cfg = cave_abode_config();
    g < top_grade(realm_index)
        && purse >= (grade_cost(g + 1, realm_index) as f64) * cfg.npc_reserve_mult
        && u < cfg.npc_raise_p
}

/// Claims a wilderness or ruined cave abode for `person_id`, routing fee through `MoneyLedger`.
pub fn claim_abode(db: &mut WorldDb, person_id: PersonId, place_id_str: &str) -> SimResult<i64> {
    let pl_id: PlaceId =
        parse_prefixed_id("l", place_id_str).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "l",
            raw: place_id_str.to_owned(),
        })?;
    let (realm_idx, alive, loc_id, prev_home_id) = {
        let p = db.people.get(person_id).ok_or_else(|| SimError::NotFound {
            kind: "person",
            id: person_id.to_string(),
        })?;
        (
            p.realm_index,
            p.alive,
            p.location_id.clone(),
            p.home_id.clone(),
        )
    };
    if !alive {
        return Err(SimError::Invariant {
            reason: format!("{person_id} is not alive"),
        });
    }
    if loc_id.as_deref() != Some(place_id_str) {
        return Err(SimError::Invariant {
            reason: format!("{person_id} must be present at {place_id_str} to claim abode"),
        });
    }
    let (grade_before, existing_density, existing_owner, existing_state) = {
        let place = db.places.get(pl_id).ok_or_else(|| SimError::NotFound {
            kind: "place",
            id: place_id_str.to_owned(),
        })?;
        let ab = place.qi.as_ref().and_then(|q| q.get("abode"));
        let g = ab
            .and_then(|ab| ab.get("grade"))
            .and_then(Value::as_i64)
            .unwrap_or(1);
        let owner = ab
            .and_then(|ab| ab.get("owner"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let state = ab
            .and_then(|ab| ab.get("state"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        (g, home_array_density(place), owner, state)
    };
    if !matches!(existing_state.as_str(), "left" | "ruin") {
        return Err(SimError::Invariant {
            reason: format!("place {place_id_str} is not a claimable left/ruin abode"),
        });
    }
    if existing_state == "ruin" && existing_owner == person_id.to_string() {
        return Err(SimError::Invariant {
            reason: format!("cannot reclaim own ruin at {place_id_str}"),
        });
    }
    let fee = claim_fee(realm_idx) as f64;
    let holder = person_holder(db, person_id);
    if fee > 0.0 {
        db.ledger.burn(&holder, fee, &MoneyCause::Abode)?;
    }
    if let Some(old_home) = prev_home_id.as_deref()
        && !old_home.is_empty()
        && old_home != place_id_str
    {
        leave_abode(db, person_id, old_home);
    }
    let next_g = grade_after(grade_before, realm_idx);
    let pid_str = person_id.to_string();
    if let Some(place) = db.places.get_mut(pl_id) {
        let mut qi_obj = place
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let mut ab_obj = qi_obj
            .get("abode")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        // Migrate existing layer-1 works from previous owner -> claimant and clear `arrays_left`.
        let mut layer1 = qi_obj
            .get("layer1")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let mut kept = layer1
            .remove(&existing_owner)
            .and_then(|v| v.as_object().cloned())
            .unwrap_or_default();
        for work_v in kept.values_mut() {
            if let Some(w_obj) = work_v.as_object_mut() {
                w_obj.remove("left");
            }
        }
        layer1.insert(pid_str.clone(), Value::Object(kept));
        qi_obj.insert("layer1".to_owned(), Value::Object(layer1));
        if let Some(al) = qi_obj.get_mut("arrays_left").and_then(Value::as_object_mut) {
            al.remove(&existing_owner);
        }
        qi_obj.insert("home_array_density".to_owned(), json!(existing_density));
        ab_obj.insert("owner".to_owned(), json!(pid_str));
        ab_obj.insert("grade".to_owned(), json!(next_g));
        ab_obj.insert("state".to_owned(), json!("claimed"));
        ab_obj.insert("unpaid".to_owned(), json!(0));
        ab_obj.insert("pending".to_owned(), json!(0));
        ab_obj.insert("claim_season".to_owned(), Value::Bool(true));
        ab_obj.insert("order".to_owned(), json!([]));
        ab_obj.insert("dormant".to_owned(), json!([]));
        ab_obj.insert("home_array_density".to_owned(), json!(existing_density));
        qi_obj.insert("abode".to_owned(), Value::Object(ab_obj));
        place.qi = Some(Value::Object(qi_obj));
        place.owner_key = Some(Value::String(pid_str));
    }
    if let Some(person) = db.people.get_mut(person_id) {
        person.abode_grade = Some(next_g);
        person.abode_unpaid = Some(0);
        person.home_id = Some(place_id_str.to_owned());
    }
    Ok(next_g)
}

/// Raises a person's abode by 1 grade, respecting `effective_max_grade`, presence, and single
/// `pending == 0` guard (`RC6-03-P1-01`), charging `MoneyLedger`.
pub fn raise_abode(db: &mut WorldDb, person_id: PersonId, place_id_str: &str) -> SimResult<i64> {
    let (cur_g, realm_idx, home_id, loc_id, alive) = {
        let p = db.people.get(person_id).ok_or_else(|| SimError::NotFound {
            kind: "person",
            id: person_id.to_string(),
        })?;
        (
            p.abode_grade.unwrap_or(1).max(1),
            p.realm_index,
            p.home_id.clone(),
            p.location_id.clone(),
            p.alive,
        )
    };
    if !alive {
        return Err(SimError::Invariant {
            reason: format!("{person_id} is not alive"),
        });
    }
    if loc_id.as_deref() != Some(place_id_str) {
        return Err(SimError::Invariant {
            reason: "wrong_place".to_owned(),
        });
    }
    if home_id.as_deref() != Some(place_id_str) {
        return Err(SimError::Invariant {
            reason: format!("abode at {place_id_str} is not owned by {person_id}"),
        });
    }
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id_str) else {
        return Err(SimError::InvalidId {
            expected_prefix: "l",
            raw: place_id_str.to_owned(),
        });
    };
    let (is_cave_abode, owner_opt, pending_g, place_grade_opt) = db
        .places
        .get(pl_id)
        .map(|pl| {
            let ab = pl.qi.as_ref().and_then(|q| q.get("abode"));
            let owner = ab
                .and_then(|a| a.get("owner"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let pending = ab
                .and_then(|a| a.get("pending"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let grade = ab
                .and_then(|a| a.get("grade"))
                .and_then(Value::as_i64)
                .filter(|&g| g >= 1);
            (pl.kind.as_deref() == Some("abode"), owner, pending, grade)
        })
        .unwrap_or((false, None, 0, None));
    let cur_g = place_grade_opt.unwrap_or(cur_g);
    if !is_cave_abode {
        return Err(SimError::Invariant {
            reason: "not_cave_abode".to_owned(),
        });
    }
    if let Some(owner) = owner_opt
        && owner != person_id.to_string()
    {
        return Err(SimError::Invariant {
            reason: format!("abode at {place_id_str} is owned by {owner}"),
        });
    }
    if pending_g > 0 {
        return Err(SimError::Invariant {
            reason: "already_pending".to_owned(),
        });
    }
    // Cave abodes (`kind == "abode"`) are bounded strictly by `top_grade(realm_idx).min(5)`
    // (`cave_abode.gd:245`), never by settlement `effective_max_grade` (`RC3A-P1-03`).
    let max_g = top_grade(realm_idx).min(5);
    if cur_g >= max_g {
        return Err(SimError::Invariant {
            reason: format!("abode already at max grade {max_g}"),
        });
    }
    let next_g = cur_g + 1;
    let cost = grade_cost(next_g, realm_idx) as f64;
    let holder = person_holder(db, person_id);
    if cost > 0.0 {
        db.ledger.burn(&holder, cost, &MoneyCause::Abode)?;
    }
    // Queue pending upgrade to take effect next season (matching v1 `cave_abode.gd`).
    if let Some(p) = db.people.get_mut(person_id) {
        p.abode_unpaid = Some(0);
    }
    if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id_str)
        && let Some(place) = db.places.get_mut(pl_id)
    {
        let keep_d = home_array_density(place);
        let mut qi = place
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let mut ab = qi
            .get("abode")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        ab.insert("pending".to_owned(), json!(next_g));
        ab.entry("grade".to_owned()).or_insert_with(|| json!(cur_g));
        ab.entry("owner".to_owned())
            .or_insert_with(|| json!(person_id.to_string()));
        ab.entry("state".to_owned())
            .or_insert_with(|| json!("claimed"));
        ab.insert("home_array_density".to_owned(), json!(keep_d));
        qi.insert("abode".to_owned(), Value::Object(ab));
        qi.insert("home_array_density".to_owned(), json!(keep_d));
        place.qi = Some(Value::Object(qi));
    }
    Ok(next_g)
}

/// Vacates a person's abode, keeping `abode.owner` intact for `layer1` migration,
/// migrating `person.formations` into `qi["arrays_left"][pid]`, clearing `abode_works`/
/// `abode_work_levels`, and preserving `home_array_density` (`cave_abode.gd:411-432`, `IC-W14-M2-06`).
pub fn leave_abode(db: &mut WorldDb, person_id: PersonId, place_id_str: &str) {
    let pid_str = person_id.to_string();
    let formations_snapshot = db
        .people
        .get(person_id)
        .and_then(|p| p.formations.as_ref())
        .and_then(Value::as_object)
        .cloned();
    if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id_str)
        && let Some(place) = db.places.get_mut(pl_id)
    {
        let keep_density = home_array_density(place);
        if let Some(qi) = place.qi.as_mut().and_then(Value::as_object_mut) {
            qi.insert("home_array_density".to_owned(), json!(keep_density));
            if let Some(ab) = qi.get_mut("abode").and_then(Value::as_object_mut) {
                ab.insert("state".to_owned(), json!("left"));
                ab.insert("unpaid".to_owned(), json!(0));
                ab.insert("pending".to_owned(), json!(0));
                ab.insert("dormant".to_owned(), json!([]));
                ab.insert("home_array_density".to_owned(), json!(keep_density));
            }
            if let Some(my_works) = qi
                .get_mut("layer1")
                .and_then(Value::as_object_mut)
                .and_then(|l1| l1.get_mut(&pid_str))
                .and_then(Value::as_object_mut)
            {
                for work_v in my_works.values_mut() {
                    if let Some(w_obj) = work_v.as_object_mut() {
                        w_obj.insert("left".to_owned(), Value::Bool(true));
                    }
                }
            }
            if let Some(fmap) = formations_snapshot.as_ref().filter(|m| !m.is_empty()) {
                let arrays_left = qi
                    .entry("arrays_left".to_owned())
                    .or_insert_with(|| Value::Object(serde_json::Map::new()));
                if !arrays_left.is_object() {
                    *arrays_left = Value::Object(serde_json::Map::new());
                }
                if let Some(al_obj) = arrays_left.as_object_mut() {
                    let entry = al_obj
                        .entry(pid_str.clone())
                        .or_insert_with(|| Value::Object(serde_json::Map::new()));
                    if !entry.is_object() {
                        *entry = Value::Object(serde_json::Map::new());
                    }
                    if let Some(left_obj) = entry.as_object_mut() {
                        for (fid, fval) in fmap {
                            let lv = fval
                                .as_i64()
                                .or_else(|| fval.get("level").and_then(Value::as_i64))
                                .unwrap_or(1)
                                .max(1);
                            left_obj.insert(fid.clone(), json!({"level": lv, "unpaid": 0}));
                        }
                    }
                }
            }
        }
        place.owner_key = None;
    }
    if let Some(person) = db.people.get_mut(person_id) {
        if person.home_id.as_deref() == Some(place_id_str) {
            person.home_id = None;
        }
        if formations_snapshot.is_some() {
            person.formations = None;
        }
        person.extras.shift_remove("abode_works");
        person.extras.shift_remove("abode_work_levels");
    }
}

fn person_holder(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}
