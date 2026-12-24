//! `S4b_beasts` (reserved AC-LW-19 slot, strictly 0 RNG draws) and `S6_beasts`
//! (`BeastKeeper` + `InsectColonyKeeper` seasonal lifecycle).

use serde_json::{Map, Value};
use sim_core::PersonId;
use sim_data::GameData;
use sim_rules::character::beasts::{
    BeastRecordView, ColonyRecordView, advance_tu_vi, colony_dormancy_protected,
};
use sim_state::WorldDb;

/// Summary of one `S6_beasts` seasonal tick.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct BeastTickResult {
    pub beasts_processed: usize,
    pub beasts_orphaned: usize,
    pub beasts_advanced: usize,
    pub colonies_ticked: usize,
    pub colonies_decayed: usize,
}

/// Reserved `S4b_beasts` slot per AC-LW-19. Strictly **0 RNG draws**.
pub fn run_s4b_beasts(_db: &mut WorldDb) -> usize {
    0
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
                if cv.dormant {
                    let next_ds = cv.dormant_seasons.saturating_add(1);
                    obj.insert("dormant_seasons".to_owned(), Value::from(next_ds));
                    if !colony_dormancy_protected(gd, has_pen, next_ds) && cv.population > 0 {
                        let decay = (cv.population / 20).max(1);
                        let next_pop = cv.population.saturating_sub(decay);
                        obj.insert("population".to_owned(), Value::from(next_pop));
                        res.colonies_decayed += 1;
                    }
                } else {
                    obj.insert("dormant_seasons".to_owned(), Value::from(0_u32));
                }
            }
        }
    }

    res
}

fn colony_view(obj: &Map<String, Value>) -> ColonyRecordView {
    ColonyRecordView {
        id: obj
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned(),
        species_id: obj
            .get("species_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned(),
        realm_index: obj.get("realm_index").and_then(Value::as_i64).unwrap_or(0),
        population: obj.get("population").and_then(Value::as_u64).unwrap_or(0) as u32,
        active: obj.get("active").and_then(Value::as_bool).unwrap_or(false),
        dormant: obj.get("dormant").and_then(Value::as_bool).unwrap_or(false),
        dormant_seasons: obj
            .get("dormant_seasons")
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32,
        stat_bonuses: Default::default(),
    }
}
