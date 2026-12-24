//! Hybrid travel cost matrix and NPC transit resolver (`npc_travel_cost_matrix.gd` parity).

use serde_json::{Value, json};
use sim_core::{PersonId, PlaceId, gmath};
use sim_state::WorldDb;

use crate::agency::tier_cadence::{STATE_IDLE, STATE_TRAVELING};

/// Maximum permissible NPC travel ETA in seasons (`npc_travel_cost_matrix.gd`).
pub const DEFAULT_MAX_TRAVEL_SEASONS: i64 = 12;
/// Fallback ground road speed (tiles/season).
const DEFAULT_ROAD_SPEED: f64 = 54.0;
/// Fallback wilderness feeder speed (tiles/season).
const DEFAULT_WILD_SPEED: f64 = 18.0;
/// Flight speeds indexed by realm (`mode_band 1..=4`).
const DEFAULT_FLIGHT_SPEEDS: [f64; 5] = [0.0, 135.0, 200.0, 290.0, 400.0];

/// Compact place coordinate lookup matrix supporting realm-scaled flight and ground travel ETAs.
#[derive(Debug, Default, Clone)]
pub struct TravelCostMatrix {
    coords: Vec<(bool, f64, f64)>,
}

/// Summary of one season's NPC travel step.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct TravelStepResult {
    /// Cultivators who reached their destination this season.
    pub arrived: Vec<PersonId>,
    /// Cultivators still in transit after stepping.
    pub still_traveling: usize,
}

impl TravelCostMatrix {
    /// Builds a coordinate matrix from all places currently stored in `db`.
    #[must_use]
    pub fn from_db(db: &WorldDb) -> Self {
        let mut coords = vec![(false, 0.0, 0.0); db.places.next_id() as usize + 1];
        for (pl_id, pl) in db.places.iter() {
            if let Some(arr) = pl.tile.as_ref().and_then(Value::as_array)
                && arr.len() >= 2
                && let (Some(x), Some(y)) = (arr[0].as_f64(), arr[1].as_f64())
            {
                let idx = pl_id.as_u32() as usize;
                if coords.len() <= idx {
                    coords.resize(idx + 1, (false, 0.0, 0.0));
                }
                coords[idx] = (true, x, y);
            }
        }
        Self { coords }
    }

    /// Computes travel ETA in seasons between `origin` and `dest` for `realm_index`,
    /// returning `None` if unknown or exceeding `max_seasons`.
    #[must_use]
    pub fn eta_seasons(
        &self,
        origin: &str,
        dest: &str,
        realm_index: i64,
        max_seasons: i64,
    ) -> Option<i64> {
        if origin == dest {
            return Some(0);
        }
        let oid = parse_place_id(origin)?.as_u32() as usize;
        let did = parse_place_id(dest)?.as_u32() as usize;
        let &(oh, ox, oy) = self.coords.get(oid)?;
        let &(dh, dx, dy) = self.coords.get(did)?;
        if !oh || !dh {
            return None;
        }
        let dist = gmath::sqrt((dx - ox) * (dx - ox) + (dy - oy) * (dy - oy));
        let band = realm_index.clamp(0, 4) as usize;
        let speed = if band == 0 {
            (DEFAULT_ROAD_SPEED + DEFAULT_WILD_SPEED) * 0.5
        } else {
            DEFAULT_FLIGHT_SPEEDS[band]
        };
        let raw_seasons = gmath::ceili((dist / speed).max(1.0));
        if raw_seasons > max_seasons.max(1) {
            None
        } else {
            Some(raw_seasons)
        }
    }
}

/// Starts transit for `pid` toward `dest_place_id`, refusing trips longer than `max_seasons`.
pub fn launch_travel(
    db: &mut WorldDb,
    pid: PersonId,
    dest_place_id: &str,
    goal_id: &str,
    matrix: &TravelCostMatrix,
    abs_season: i64,
    max_seasons: i64,
) -> bool {
    let (origin, realm) = {
        let Some(p) = db.people.get(pid) else {
            return false;
        };
        if !p.alive || p.is_player || p.is_beast {
            return false;
        }
        (p.location_id.clone().unwrap_or_default(), p.realm_index)
    };
    let Some(eta) = matrix.eta_seasons(&origin, dest_place_id, realm, max_seasons) else {
        return false;
    };
    let eta = eta.clamp(1, max_seasons.max(1));

    let Some(p) = db.people.get_mut(pid) else {
        return false;
    };
    let ag_val = p
        .agent
        .get_or_insert_with(|| Value::Object(serde_json::Map::new()));
    if let Some(ag) = ag_val.as_object_mut() {
        ag.insert(
            "state".to_owned(),
            Value::String(STATE_TRAVELING.to_owned()),
        );
        ag.insert(
            "travel".to_owned(),
            json!({
                "origin": origin,
                "dest": dest_place_id,
                "goal_id": goal_id,
                "depart_season": abs_season,
                "arrive_season": abs_season + eta,
            }),
        );
    }
    true
}

/// Advances all in-transit NPCs and moves arriving travelers via `WorldDb::set_person_location`.
pub fn step_travelers(
    db: &mut WorldDb,
    _matrix: &TravelCostMatrix,
    abs_season: i64,
) -> TravelStepResult {
    let living: Vec<PersonId> = db.living().to_vec();
    step_travelers_for(db, &living, abs_season)
}

/// Variant of [`step_travelers`] reusing a caller-provided pre-collected `living` slice.
pub fn step_travelers_for(
    db: &mut WorldDb,
    living: &[PersonId],
    abs_season: i64,
) -> TravelStepResult {
    let mut res = TravelStepResult::default();
    let mut arrivals: Vec<(PersonId, String)> = Vec::new();

    for &pid in living {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let Some(travel) = p
            .agent
            .as_ref()
            .and_then(|v| v.get("travel"))
            .and_then(Value::as_object)
        else {
            continue;
        };
        let arrive = travel
            .get("arrive_season")
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if arrive <= abs_season {
            let dest = travel
                .get("dest")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            arrivals.push((pid, dest));
        } else {
            res.still_traveling += 1;
        }
    }

    arrivals.sort_by(|a, b| a.0.cmp_numeric(b.0));
    for (pid, dest) in arrivals {
        if let Some(pl_id) = parse_place_id(&dest) {
            let _ = db.set_person_location(pid, Some(pl_id));
        }
        clear_travel(db, pid);
        res.arrived.push(pid);
    }
    res
}

/// Clears any active transit entry on `pid`'s `agent` map.
pub fn clear_travel(db: &mut WorldDb, pid: PersonId) -> bool {
    let Some(p) = db.people.get_mut(pid) else {
        return false;
    };
    let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) else {
        return false;
    };
    if ag.remove("travel").is_none() {
        return false;
    }
    if ag.get("state").and_then(Value::as_str) == Some(STATE_TRAVELING) {
        ag.insert("state".to_owned(), Value::String(STATE_IDLE.to_owned()));
    }
    true
}

fn parse_place_id(raw: &str) -> Option<PlaceId> {
    let digits = raw.strip_prefix("pl").or_else(|| raw.strip_prefix('l'))?;
    let n: u32 = digits.parse().ok()?;
    PlaceId::from_u32(n)
}
