//! `S4b_beasts` (reserved AC-LW-19 slot, strictly 0 RNG draws) and `S6_beasts`
//! (`BeastKeeper` + `InsectColonyKeeper` seasonal lifecycle).

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::beasts::{
    BeastRecordView, ColonyRecordView, advance_tu_vi, colony_dormancy_protected,
};
use sim_state::WorldDb;

/// Target wild spirit beast bounds mirroring v1 `world_ticker_demographics.gd`.
pub const WILD_BEAST_TARGET: usize = 48;
/// Hard cap on living wild spirit beasts across the continent.
pub const WILD_BEAST_CAP: usize = 60;
/// Maximum wild beasts spawned per `S4b_beasts` replenishment pass.
pub const WILD_BEAST_MAX_PER_PASS: usize = 4;
/// Minimum world places required before automatic wild replenishment fires.
pub const WILD_BEAST_MIN_PLACES: usize = 20;
const WILD_PLACE_KINDS: &[&str] = &["beast_lair", "forest", "volcano", "ruin"];

/// Summary of one `S6_beasts` seasonal tick.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct BeastTickResult {
    pub beasts_processed: usize,
    pub beasts_orphaned: usize,
    pub beasts_advanced: usize,
    pub colonies_ticked: usize,
    pub colonies_decayed: usize,
}

/// Backward-compatible `S4b_beasts` entry point (delegates to [`run_s4b_beasts_with_data`]).
/// Strictly **0 `session.rng` draws**.
pub fn run_s4b_beasts(db: &mut WorldDb) -> usize {
    run_s4b_beasts_with_data(db, None, 0, 0)
}

/// Executes `S4b_beasts` wild spirit beast ecology and beast-tide readiness tracking
/// using a keyed deterministic RNG (strictly **0 `session.rng` draws**).
///
/// Mirrors v1 `world_ticker_demographics.gd::replenish_wild_beasts` (FP-54): keeps living
/// wild beasts gently replenished toward `WILD_BEAST_TARGET` (48, cap 60, max 4 per pass)
/// using `gd.creatures_linh_thu` families and lifespans.
pub fn run_s4b_beasts_with_data(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    seed: u64,
    abs_season: i64,
) -> usize {
    let dirty = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("wild_beasts_dirty"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let living_wild: usize = db
        .living()
        .iter()
        .filter(|&&pid| {
            db.people.get(pid).is_some_and(|p| {
                p.alive && p.is_beast && p.owner_id.as_deref().unwrap_or("").is_empty()
            })
        })
        .count();
    let place_count = db.places.len();
    let mut tide_ready = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("beast_tide_pressure"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    // Gentle ecological beast-tide pressure proportional to wild population density.
    let density_ratio = (living_wild as f64) / (WILD_BEAST_TARGET as f64).max(1.0);
    tide_ready = (tide_ready + (density_ratio - 0.5) * 0.04).clamp(0.0, 1.0);

    let mut spawned = 0_usize;
    let should_refill =
        place_count >= WILD_BEAST_MIN_PLACES && (dirty || abs_season.rem_euclid(4) == 0);
    if should_refill && living_wild < WILD_BEAST_TARGET.min(WILD_BEAST_CAP) {
        let mut wild_places: Vec<String> = Vec::new();
        for (_, pl) in db.places.iter() {
            if pl
                .kind
                .as_deref()
                .is_some_and(|k| WILD_PLACE_KINDS.contains(&k))
            {
                wild_places.push(pl.id.clone());
            }
        }
        if wild_places.is_empty() {
            for (_, pl) in db.places.iter() {
                wild_places.push(pl.id.clone());
            }
        }
        wild_places.sort();
        if !wild_places.is_empty() {
            let to_spawn =
                (WILD_BEAST_TARGET.min(WILD_BEAST_CAP) - living_wild).min(WILD_BEAST_MAX_PER_PASS);
            let (fam_ids, fam_tags, lifespans, prefixes, bases) = beast_spawn_tables(gd);
            let mut brng = GodotPcg32::keyed(
                seed,
                &format!(
                    "wild_beast_refill:{seed}:{abs_season}:{living_wild}:{}",
                    db.people.len()
                ),
            );
            for _ in 0..to_spawn {
                let Some(raw_bid) = PersonId::from_raw(db.alloc_id("people")) else {
                    break;
                };
                let place_idx = (brng.randi() as usize) % wild_places.len();
                let loc_id = wild_places[place_idx].clone();
                let r_roll = brng.randf();
                let r_idx: i64 = if r_roll >= 0.96 {
                    3
                } else if r_roll >= 0.82 {
                    2
                } else if r_roll >= 0.48 {
                    1
                } else {
                    0
                };
                let life = lifespans
                    .get(r_idx as usize)
                    .copied()
                    .unwrap_or(150.0)
                    .max(40.0);
                let age_lo = (life * 0.06).max(6.0);
                let age_hi = (life * 0.30).max(age_lo + 4.0);
                let age = age_lo + f64::from(brng.randf()) * (age_hi - age_lo);
                let fid = if fam_ids.is_empty() {
                    String::new()
                } else {
                    fam_ids[(brng.randi() as usize) % fam_ids.len()].clone()
                };
                let tags = fam_tags
                    .get(&fid)
                    .cloned()
                    .unwrap_or_default()
                    .into_iter()
                    .map(Value::String)
                    .collect();
                let pref = prefixes[(brng.randi() as usize) % prefixes.len()].clone();
                let base_n = bases[(brng.randi() as usize) % bases.len()].clone();
                let rec = PersonRecord {
                    id: raw_bid.to_string(),
                    name: format!("{pref} {base_n}"),
                    alive: true,
                    is_beast: true,
                    age,
                    species: (!fid.is_empty()).then_some(fid.clone()),
                    family_id: (!fid.is_empty()).then_some(fid),
                    location_id: Some(loc_id),
                    owner_id: None,
                    realm_index: r_idx,
                    stage: 0,
                    tu_vi: 0.0,
                    loyalty: Some(0.0),
                    hatched: Some(true),
                    is_natal: Some(false),
                    active_in_combat: Some(false),
                    created_by: Some("wild_refill".to_owned()),
                    tags,
                    ..PersonRecord::default()
                };
                db.upsert_person(raw_bid, rec);
                spawned += 1;
            }
        }
    }

    let meta = db.world.w_meta.get_or_insert_with(OrdMap::new);
    meta.insert("wild_beasts_dirty".to_owned(), Value::Bool(false));
    meta.insert(
        "wild_beast_count".to_owned(),
        Value::from((living_wild + spawned) as i64),
    );
    meta.insert("beast_tide_pressure".to_owned(), Value::from(tide_ready));
    meta.insert(
        "beast_tide_ready".to_owned(),
        Value::Bool(tide_ready >= 0.85 && living_wild + spawned >= WILD_BEAST_TARGET / 2),
    );
    spawned
}

type BeastTables = (
    Vec<String>,
    OrdMap<String, Vec<String>>,
    Vec<f64>,
    Vec<String>,
    Vec<String>,
);

fn beast_spawn_tables(gd: Option<&GameData>) -> BeastTables {
    let mut fam_ids = Vec::new();
    let mut fam_tags: OrdMap<String, Vec<String>> = OrdMap::new();
    let mut lifespans = vec![150.0, 300.0, 650.0, 1_400.0, 2_600.0];
    let mut prefixes = vec![
        "Hắc Phong".to_owned(),
        "Xích Mục".to_owned(),
        "Thiết Bối".to_owned(),
        "Băng Lân".to_owned(),
        "Kim Giác".to_owned(),
        "Độc Nhãn".to_owned(),
    ];
    let mut bases = vec![
        "Lang".to_owned(),
        "Hổ".to_owned(),
        "Mãng".to_owned(),
        "Ưng".to_owned(),
        "Hùng".to_owned(),
        "Giao".to_owned(),
    ];
    if let Some(data) = gd {
        if let Some(DataVal::Map(fams)) = data.creatures_linh_thu.config.get("beast_families") {
            for (k, v) in fams.iter() {
                fam_ids.push(k.clone());
                let tags = v
                    .get("tags")
                    .and_then(DataVal::as_list)
                    .map(|l| {
                        l.iter()
                            .filter_map(DataVal::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_default();
                fam_tags.insert(k.clone(), tags);
            }
            fam_ids.sort();
        }
        if let Some(ls) = data
            .creatures_linh_thu
            .config
            .get("beast_lifespan")
            .and_then(DataVal::as_list)
        {
            let parsed: Vec<f64> = ls.iter().filter_map(DataVal::as_f64).collect();
            if !parsed.is_empty() {
                lifespans = parsed;
            }
        }
        if let Some(ps) = data
            .combat_rules
            .beast
            .get("name_prefixes")
            .and_then(DataVal::as_list)
        {
            let parsed: Vec<String> = ps
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect();
            if !parsed.is_empty() {
                prefixes = parsed;
            }
        }
        if let Some(bs) = data
            .combat_rules
            .beast
            .get("name_bases")
            .and_then(DataVal::as_list)
        {
            let parsed: Vec<String> = bs
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect();
            if !parsed.is_empty() {
                bases = parsed;
            }
        }
    }
    (fam_ids, fam_tags, lifespans, prefixes, bases)
}

/// Executes `S6_beasts`: updates owned NPC/player spirit beasts and insect colonies
/// using pure rules from `sim_rules::character::beasts`. Strictly 0 `session.rng` draws.
pub fn run_s6_beasts(db: &mut WorldDb, gd: &GameData, npc_beasts: &[PersonId]) -> BeastTickResult {
    let mut res = BeastTickResult::default();
    let mut sorted_beasts = npc_beasts.to_vec();
    sorted_beasts.sort_by(|a, b| a.cmp_numeric(*b));

    for bid in sorted_beasts {
        let Some((alive, owner_opt, realm_index, stage, tu_vi, loyalty, hatched, tags)) =
            db.people.get(bid).map(|b| {
                let tags = b
                    .tags
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect::<Vec<_>>();
                (
                    b.alive,
                    b.owner_id
                        .as_deref()
                        .and_then(|s| s.parse::<PersonId>().ok()),
                    b.realm_index,
                    b.stage,
                    b.tu_vi,
                    b.loyalty.unwrap_or(50.0),
                    b.hatched.unwrap_or(true),
                    tags,
                )
            })
        else {
            continue;
        };
        if !alive {
            continue;
        }
        res.beasts_processed += 1;
        let owner_alive = owner_opt.is_some_and(|oid| db.people.get(oid).is_some_and(|o| o.alive));
        if !owner_alive {
            if let Some(b) = db.people.get_mut(bid) {
                b.owner_id = None;
                b.is_natal = Some(false);
                b.bond_years = Some(0.0);
            }
            res.beasts_orphaned += 1;
            continue;
        }
        if !hatched || loyalty < 20.0 {
            if let Some(b) = db.people.get_mut(bid) {
                b.bond_years = Some(b.bond_years.unwrap_or(0.0) + 0.25);
            }
            continue;
        }
        let view = BeastRecordView {
            id: bid.to_string(),
            name: String::new(),
            family_id: String::new(),
            alive,
            hatched,
            active_in_combat: true,
            realm_index,
            stage,
            tu_vi,
            loyalty,
            tags,
            mount_bonus_pct: None,
        };
        let next = advance_tu_vi(gd, &view, 5.0);
        if let Some(b) = db.people.get_mut(bid) {
            b.stage = next.stage;
            b.tu_vi = next.tu_vi;
            b.bond_years = Some(b.bond_years.unwrap_or(0.0) + 0.25);
            if next.stages_gained > 0 {
                res.beasts_advanced += 1;
            }
        }
    }

    // Tick insect colonies on all living people with colonies (grace window <= 8 seasons or active pen).
    let living: Vec<PersonId> = db.living().to_vec();
    for pid in living {
        let has_colonies = db.people.get(pid).is_some_and(
            |p| matches!(p.insect_colonies.as_ref(), Some(Value::Array(a)) if !a.is_empty()),
        );
        if !has_colonies {
            continue;
        }
        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        let has_pen = p.abode_grade.unwrap_or(0) >= 2;
        if let Some(Value::Array(cols)) = p.insect_colonies.as_mut() {
            for raw in cols.iter_mut() {
                let Some(obj) = raw.as_object_mut() else {
                    continue;
                };
                res.colonies_ticked += 1;
                let cv = colony_view(obj);
                let heirloom_locked = obj
                    .get("heirloom_locked")
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                if cv.dormant {
                    let next_ds = cv.dormant_seasons.saturating_add(1);
                    obj.insert("dormant_seasons".to_owned(), Value::from(next_ds));
                    if !heirloom_locked
                        && !colony_dormancy_protected(gd, has_pen, next_ds)
                        && cv.population > 0
                    {
                        let decay_frac = gd
                            .creatures_linh_trung
                            .config
                            .get("dormant_decay_frac")
                            .and_then(DataVal::as_f64)
                            .unwrap_or(0.05)
                            .clamp(0.0, 1.0);
                        let decay = ((cv.population as f64) * decay_frac).ceil().max(1.0) as u32;
                        let next_pop = cv.population.saturating_sub(decay);
                        obj.insert("population".to_owned(), Value::from(next_pop));
                        obj.insert("count".to_owned(), Value::from(next_pop));
                        obj.insert("mode".to_owned(), Value::String("dormant".to_owned()));
                        res.colonies_decayed += 1;
                    }
                } else {
                    obj.insert("dormant_seasons".to_owned(), Value::from(0_u32));
                    let mode = obj
                        .get("mode")
                        .and_then(Value::as_str)
                        .unwrap_or("maintain");
                    if mode == "breed" && cv.population > 0 {
                        let next_pop = cv.population.saturating_add((cv.population / 10).max(1));
                        obj.insert("population".to_owned(), Value::from(next_pop));
                        obj.insert("count".to_owned(), Value::from(next_pop));
                    } else if obj.get("population").is_none() {
                        obj.insert("population".to_owned(), Value::from(cv.population));
                    } else if obj.get("count").is_none() {
                        obj.insert("count".to_owned(), Value::from(cv.population));
                    }
                }
            }
        }
    }

    res
}

fn colony_view(obj: &Map<String, Value>) -> ColonyRecordView {
    let population = obj
        .get("population")
        .or_else(|| obj.get("count"))
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let mode = obj.get("mode").and_then(Value::as_str).unwrap_or("");
    let dormant = obj
        .get("dormant")
        .and_then(Value::as_bool)
        .unwrap_or(mode == "dormant");
    let active = obj.get("active").and_then(Value::as_bool).unwrap_or(
        !dormant
            && (mode == "breed"
                || mode == "deploy"
                || obj.get("deployed").and_then(Value::as_bool) == Some(true)),
    );
    ColonyRecordView {
        id: obj
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned(),
        species_id: obj
            .get("species_id")
            .or_else(|| obj.get("species"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned(),
        realm_index: obj.get("realm_index").and_then(Value::as_i64).unwrap_or(0),
        population,
        active,
        dormant,
        dormant_seasons: obj
            .get("dormant_seasons")
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32,
        stat_bonuses: Default::default(),
    }
}
