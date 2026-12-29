//! `S4b_beasts` (reserved AC-LW-19 slot, strictly 0 RNG draws) and `S6_beasts`
//! (`BeastKeeper` + `InsectColonyKeeper` seasonal lifecycle).

#[path = "beasts_upkeep.rs"]
mod upkeep;

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::beasts::{
    BeastRecordView, ColonyRecordView, advance_tu_vi, colony_dormancy_protected,
};
use sim_state::{Holder, WorldDb};

use self::upkeep::{
    ColonyFeedCtx, NpcBeastFeedTables, burn_npc_feed_above_reserve, settle_npc_colony_feed,
};

/// Target wild spirit beast bounds mirroring v1 `world_ticker_demographics.gd`.
pub const WILD_BEAST_TARGET: usize = 48;
/// Hard cap on living wild spirit beasts across the continent.
pub const WILD_BEAST_CAP: usize = 60;
/// Maximum wild beasts spawned per `S4b_beasts` replenishment pass.
pub const WILD_BEAST_MAX_PER_PASS: usize = 4;
/// Minimum world places required before automatic wild replenishment fires.
pub const WILD_BEAST_MIN_PLACES: usize = 20;
const WILD_PLACE_PREFERRED: &[&str] = &["beast_lair", "forest", "volcano", "ruin"];
const WILD_PLACE_KINDS: &[&str] = &[
    "beast_lair",
    "forest",
    "volcano",
    "ruin",
    "mine",
    "spirit_vein",
    "lava_vent",
    "hot_spring",
    "gorge",
    "peak",
    "lightning_wood",
    "lake",
    "island",
];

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
        let mut wild_places: Vec<(String, u32)> = Vec::new();
        for (_, pl) in db.places.iter() {
            if let Some(k) = pl.kind.as_deref()
                && WILD_PLACE_KINDS.contains(&k)
            {
                let w = if WILD_PLACE_PREFERRED.contains(&k) {
                    3_u32
                } else {
                    1_u32
                };
                wild_places.push((pl.id.clone(), w));
            }
        }
        if wild_places.is_empty() {
            for (_, pl) in db.places.iter() {
                wild_places.push((pl.id.clone(), 1_u32));
            }
        }
        wild_places.sort_by(|a, b| a.0.cmp(&b.0));
        let total_w: u32 = wild_places.iter().map(|(_, w)| *w).sum();
        if !wild_places.is_empty() && total_w > 0 {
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
                let mut roll_w = brng.rand_bounded(total_w);
                let mut loc_id = wild_places[0].0.clone();
                for (pid_s, w) in &wild_places {
                    if roll_w < *w {
                        loc_id = pid_s.clone();
                        break;
                    }
                    roll_w -= *w;
                }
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
                    fam_ids[brng.rand_bounded(fam_ids.len() as u32) as usize].clone()
                };
                let tags = fam_tags
                    .get(&fid)
                    .cloned()
                    .unwrap_or_default()
                    .into_iter()
                    .map(Value::String)
                    .collect();
                let pref = prefixes[brng.rand_bounded(prefixes.len() as u32) as usize].clone();
                let base_n = bases[brng.rand_bounded(bases.len() as u32) as usize].clone();
                let born_yr = abs_season.div_euclid(4) - (age as i64);
                let beast_pow = gd
                    .and_then(|d| d.realms.iter().nth(r_idx.clamp(0, 4) as usize))
                    .map(|(_, _, r)| r.power_base)
                    .filter(|&v| v > 0.0)
                    .unwrap_or(match r_idx.clamp(0, 4) {
                        0 => 100.0,
                        1 => 1_000.0,
                        2 => 10_000.0,
                        3 => 100_000.0,
                        _ => 1_000_000.0,
                    });
                let rec = PersonRecord {
                    id: raw_bid.to_string(),
                    name: format!("{pref} {base_n}"),
                    alive: true,
                    is_beast: true,
                    age,
                    born_year: Some(born_yr),
                    power: Some(beast_pow),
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
                db.ledger.seed_balance(&Holder::Npc(raw_bid), 0.0);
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
    let mut lifespans = vec![150.0, 260.0, 650.0, 1_400.0, 3_000.0];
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

    let base_tu_vi = gd
        .creatures_linh_thu
        .config
        .get("beast_base_tu_vi")
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0)
        .max(0.0);
    let feed_tbl = NpcBeastFeedTables::from_game_data(gd);
    let reserves = crate::economy::reserve_by_realm();
    for bid in sorted_beasts {
        let Some((
            alive,
            owner_opt,
            realm_index,
            stage,
            tu_vi,
            loyalty,
            hatched,
            active_in_combat,
            tags,
        )) = db.people.get(bid).map(|b| {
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
                b.active_in_combat.unwrap_or(false),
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
        let Some(oid) = owner_opt else {
            // Wild beasts (`owner_id == None`) are not orphaned pets.
            continue;
        };
        let Some((owner_alive, owner_is_player, owner_realm)) = db.people.get(oid).map(|o| {
            (
                o.alive,
                o.is_player || db.ledger.player_id() == Some(oid),
                o.realm_index,
            )
        }) else {
            if let Some(b) = db.people.get_mut(bid) {
                b.owner_id = None;
                b.is_natal = Some(false);
                b.bond_years = Some(0.0);
            }
            res.beasts_orphaned += 1;
            continue;
        };
        if !owner_alive {
            if let Some(b) = db.people.get_mut(bid) {
                b.owner_id = None;
                b.is_natal = Some(false);
                b.bond_years = Some(0.0);
            }
            res.beasts_orphaned += 1;
            continue;
        }
        if !hatched {
            // Advance egg incubation toward hatching instead of bond_years (`RC03-P2-15`).
            if let Some(b) = db.people.get_mut(bid) {
                let rem = b
                    .extras
                    .get("hatch_seasons_left")
                    .and_then(Value::as_i64)
                    .unwrap_or(4)
                    - 1;
                if rem <= 0 {
                    b.hatched = Some(true);
                    b.extras.shift_remove("hatch_seasons_left");
                } else {
                    b.extras
                        .insert("hatch_seasons_left".to_owned(), Value::from(rem));
                }
            }
            continue;
        }
        // Conserved NPC beast seasonal feed upkeep strictly above `reserve_by_realm` (`RC3B-P2-07`).
        if !owner_is_player {
            let feed_cost = feed_tbl.beast_feed_cost(realm_index, owner_realm);
            burn_npc_feed_above_reserve(db, oid, owner_realm, reserves, feed_cost);
        }
        if loyalty < 20.0 {
            continue;
        }
        let view = BeastRecordView {
            id: bid.to_string(),
            name: String::new(),
            family_id: String::new(),
            alive,
            hatched,
            active_in_combat,
            realm_index,
            stage,
            tu_vi,
            loyalty,
            tags,
            mount_bonus_pct: None,
        };
        let next = advance_tu_vi(gd, &view, base_tu_vi);
        let stage_changed = next.stage != stage || next.stages_gained > 0;
        let synced_lv = if stage_changed {
            Some(sim_rules::cultivation::ladder::stage_first_level(
                gd,
                realm_index,
                next.stage,
            ))
        } else {
            None
        };
        if let Some(b) = db.people.get_mut(bid) {
            b.stage = next.stage;
            b.tu_vi = next.tu_vi;
            if let Some(lv) = synced_lv {
                b.level = lv;
                b.level_peak = b.level_peak.max(lv);
            }
            if b.is_natal == Some(true) {
                b.bond_years = Some(b.bond_years.unwrap_or(0.0) + 0.25);
            }
            if next.stages_gained > 0 {
                res.beasts_advanced += 1;
            }
        }
    }

    // Tick insect colonies on all living people with colonies (both Array and Object shapes,
    // grace window <= 8 seasons or active pen, `RC15-3B-P1-02`).
    let living: Vec<PersonId> = db.living().to_vec();
    for pid in living {
        let (has_colonies, home_id_opt, owner_is_player, owner_realm) =
            db.people.get(pid).map_or((false, None, false, 0_i64), |p| {
                let has = match p.insect_colonies.as_ref() {
                    Some(Value::Array(a)) => !a.is_empty(),
                    Some(Value::Object(m)) => !m.is_empty(),
                    _ => false,
                };
                (
                    has,
                    p.home_id.clone(),
                    p.is_player || db.ledger.player_id() == Some(pid),
                    p.realm_index,
                )
            });
        if !has_colonies || owner_is_player {
            continue;
        }
        let has_pen = owner_has_active_beast_pen(db, pid, home_id_opt.as_deref());
        // Extract colonies to avoid borrowing `db.people` across `db.ledger` feed burns.
        let mut colonies_val = db
            .people
            .get_mut(pid)
            .and_then(|p| p.insect_colonies.take());
        let decay_frac = gd
            .creatures_linh_trung
            .config
            .get("dormant_decay_frac")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.05)
            .clamp(0.0, 1.0);
        let mut tick_one_colony = |obj: &mut Map<String, Value>| {
            res.colonies_ticked += 1;
            if obj
                .get("hatched_this_season")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || obj
                    .get("evolved_this_season")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            {
                obj.insert("hatched_this_season".to_owned(), Value::Bool(false));
                obj.insert("evolved_this_season".to_owned(), Value::Bool(false));
                return;
            }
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
                    && cv.population > 1
                {
                    let old_pop = cv.population.max(1);
                    let next_pop =
                        (((old_pop as f64) * (1.0 - decay_frac) + 1e-9).floor() as u32).max(1);
                    obj.insert("population".to_owned(), Value::from(next_pop));
                    obj.insert("count".to_owned(), Value::from(next_pop));
                    let deploy =
                        obj.get("deploy_count").and_then(Value::as_u64).unwrap_or(0) as u32;
                    obj.insert("deploy_count".to_owned(), Value::from(deploy.min(next_pop)));
                    obj.insert("mode".to_owned(), Value::String("dormant".to_owned()));
                    if next_pop < old_pop {
                        res.colonies_decayed += 1;
                    }
                }
            } else {
                obj.insert("dormant_seasons".to_owned(), Value::from(0_u32));
                let mode = obj
                    .get("mode")
                    .and_then(Value::as_str)
                    .unwrap_or("maintain")
                    .to_owned();
                let mut paid_full = true;
                if cv.population > 0 {
                    let (pf, decayed) = settle_npc_colony_feed(
                        db,
                        &ColonyFeedCtx {
                            feed_tbl: &feed_tbl,
                            reserves,
                            pid,
                            owner_realm,
                            colony_realm: cv.realm_index,
                            population: cv.population,
                            mode: &mode,
                        },
                        obj,
                    );
                    paid_full = pf;
                    if decayed {
                        res.colonies_decayed += 1;
                    }
                }
                // Gate NPC `+10%` breed growth strictly on paid feed (`RC15-3B-P1-02`).
                if paid_full && mode == "breed" && cv.population > 0 {
                    let max_pop = obj
                        .get("max_population")
                        .and_then(Value::as_u64)
                        .unwrap_or(100_000)
                        .min(u64::from(u32::MAX)) as u32;
                    let target_cap = obj
                        .get("breed_target")
                        .and_then(Value::as_u64)
                        .filter(|&t| t > 0)
                        .map(|t| t.min(u64::from(u32::MAX)) as u32);
                    let eff_cap = target_cap.map_or(max_pop, |t| max_pop.min(t));
                    if cv.population < eff_cap {
                        let next_pop = cv
                            .population
                            .saturating_add((cv.population / 10).max(1))
                            .min(eff_cap);
                        obj.insert("population".to_owned(), Value::from(next_pop));
                        obj.insert("count".to_owned(), Value::from(next_pop));
                    }
                } else if obj.get("population").is_none() {
                    obj.insert("population".to_owned(), Value::from(cv.population));
                } else if obj.get("count").is_none() {
                    obj.insert("count".to_owned(), Value::from(cv.population));
                }
            }
        };
        match colonies_val.as_mut() {
            Some(Value::Array(cols)) => {
                for raw in cols.iter_mut() {
                    if let Some(obj) = raw.as_object_mut() {
                        tick_one_colony(obj);
                    }
                }
            }
            Some(Value::Object(map)) => {
                let mut keys: Vec<String> = map.keys().cloned().collect();
                keys.sort();
                for k in keys {
                    if let Some(obj) = map.get_mut(&k).and_then(Value::as_object_mut) {
                        tick_one_colony(obj);
                    }
                }
            }
            _ => {}
        }
        if let Some(p) = db.people.get_mut(pid) {
            p.insect_colonies = colonies_val;
        }
    }

    res
}

/// Returns `true` iff `pid` has an active (`level >= 1`, not left/ruined/dormant) `"beast_pen"`
/// work at `home_id` (`IC-M2-10` / `RC6-03-P1-30`). Never checks `"w:beast_pen"` as the work key
/// and never falls back to `abode_grade >= 2`.
#[must_use]
pub fn owner_has_active_beast_pen(db: &WorldDb, pid: PersonId, home_id: Option<&str>) -> bool {
    let Some(hid) = home_id.filter(|s| !s.is_empty()) else {
        return false;
    };
    let Some(pl_id) = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", hid) else {
        return false;
    };
    let Some(pl) = db.places.get(pl_id) else {
        return false;
    };
    let Some(qi) = pl.qi.as_ref().and_then(Value::as_object) else {
        return false;
    };
    let pid_s = pid.to_string();
    let abode_obj = qi.get("abode").and_then(Value::as_object);
    let abode_for_pid = abode_obj.filter(|ab| {
        let owner = ab
            .get("owner")
            .or_else(|| ab.get("owner_id"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let state = ab.get("state").and_then(Value::as_str).unwrap_or("open");
        (owner.is_empty() || owner == pid_s) && matches!(state, "open" | "claimed")
    });
    let res_for_pid = qi
        .get("residences")
        .and_then(Value::as_object)
        .and_then(|r| r.get(&pid_s))
        .and_then(Value::as_object);
    let pen_entry = qi
        .get("layer1")
        .and_then(Value::as_object)
        .and_then(|l1| l1.get(&pid_s))
        .and_then(Value::as_object)
        .and_then(|m| m.get("beast_pen"))
        .or_else(|| {
            let works = qi.get("works").and_then(Value::as_object)?;
            if let Some(per_pid) = works.get(&pid_s).and_then(Value::as_object)
                && let Some(entry) = per_pid.get("beast_pen")
            {
                return Some(entry);
            }
            if abode_obj.is_some() && abode_for_pid.is_none() {
                return None;
            }
            works.get("beast_pen")
        });
    let Some(wv) = pen_entry.and_then(Value::as_object) else {
        return false;
    };
    let level = wv.get("level").and_then(Value::as_i64).unwrap_or(0);
    if level < 1 {
        return false;
    }
    let left = wv.get("left").and_then(Value::as_bool).unwrap_or(false);
    let ruined = wv.get("ruined").and_then(Value::as_bool).unwrap_or(false);
    let st = wv.get("state").and_then(Value::as_str).unwrap_or("");
    if left || ruined || matches!(st, "ruined" | "cancelled") {
        return false;
    }
    let is_dormant_in = |holder: Option<&Map<String, Value>>| {
        holder
            .and_then(|h| h.get("dormant"))
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter()
                    .any(|v| matches!(v.as_str(), Some("beast_pen" | "w:beast_pen")))
            })
    };
    !(is_dormant_in(abode_for_pid) || is_dormant_in(res_for_pid) || is_dormant_in(Some(qi)))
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
        realm_index: obj
            .get("tier")
            .or_else(|| obj.get("realm_index"))
            .and_then(Value::as_i64)
            .unwrap_or(0),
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

/// Releases all living beasts owned by `owner_id`.
pub fn release_npc_beasts(db: &mut WorldDb, owner_id: PersonId) {
    let beast_ids: Vec<PersonId> = db
        .people
        .get(owner_id)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beast_ids {
        if let Some(b) = db.people.get_mut(bid) {
            b.owner_id = None;
            b.is_natal = Some(false);
            b.bond_years = Some(0.0);
        }
    }
    if let Some(owner) = db.people.get_mut(owner_id) {
        owner.beasts.clear();
    }
}
