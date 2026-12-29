//! Hybrid travel cost matrix and NPC transit resolver (`npc_travel_cost_matrix.gd` parity).

use std::cmp::Ordering;
use std::collections::BinaryHeap;

use serde_json::{Map, Value, json};
use sim_core::{PersonId, PlaceId, gmath};
use sim_state::WorldDb;

use crate::agency::tier_cadence::{STATE_IDLE, STATE_TRAVELING};

/// Maximum permissible NPC travel ETA in seasons (`npc_travel_cost_matrix.gd`).
pub const DEFAULT_MAX_TRAVEL_SEASONS: i64 = 12;
/// Fallback ground road speed (tiles/season).
const DEFAULT_ROAD_SPEED: f64 = 54.0;
/// Fallback sea-lane speed (tiles/season, `travel_rules.json` `"sea": 90`).
const DEFAULT_SEA_SPEED: f64 = 90.0;
/// Fallback wilderness feeder speed (tiles/season).
const DEFAULT_WILD_SPEED: f64 = 18.0;
/// Flight speeds indexed by realm (`mode_band 1..=4`).
const DEFAULT_FLIGHT_SPEEDS: [f64; 5] = [0.0, 135.0, 200.0, 290.0, 400.0];

#[derive(Debug, Clone, Copy)]
struct LinkEdge {
    to: usize,
    base_seasons: f64,
    is_sea: bool,
}

#[derive(Debug, Clone, Copy)]
struct HeapState {
    cost: f64,
    node: usize,
}

impl PartialEq for HeapState {
    fn eq(&self, other: &Self) -> bool {
        self.node == other.node && self.cost.to_bits() == other.cost.to_bits()
    }
}
impl Eq for HeapState {}

impl Ord for HeapState {
    fn cmp(&self, other: &Self) -> Ordering {
        other
            .cost
            .total_cmp(&self.cost)
            .then_with(|| other.node.cmp(&self.node))
    }
}

impl PartialOrd for HeapState {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

/// Compact place coordinate + road/sea-lane routing matrix supporting realm-scaled flight
/// and shortest-path ground/sea travel ETAs (`RC4B-P2-27`).
#[derive(Debug, Clone)]
pub struct TravelCostMatrix {
    coords: Vec<(bool, f64, f64)>,
    adj: Vec<Vec<LinkEdge>>,
    land_comp: Vec<u32>,
    place_region: Vec<Option<String>>,
    is_island: Vec<bool>,
    has_links: bool,
    road_speed: f64,
    sea_speed: f64,
    wild_speed: f64,
    flight_speeds: [f64; 5],
}

impl Default for TravelCostMatrix {
    fn default() -> Self {
        Self {
            coords: Vec::new(),
            adj: Vec::new(),
            land_comp: Vec::new(),
            place_region: Vec::new(),
            is_island: Vec::new(),
            has_links: false,
            road_speed: DEFAULT_ROAD_SPEED,
            sea_speed: DEFAULT_SEA_SPEED,
            wild_speed: DEFAULT_WILD_SPEED,
            flight_speeds: DEFAULT_FLIGHT_SPEEDS,
        }
    }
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
    /// Builds a coordinate & road/sea-lane routing matrix from all places currently in `db`.
    #[must_use]
    pub fn from_db(db: &WorldDb) -> Self {
        let cap = db.places.next_id() as usize + 1;
        let mut coords = vec![(false, 0.0, 0.0); cap];
        let mut place_region: Vec<Option<String>> = vec![None; cap];
        let mut is_island: Vec<bool> = vec![false; cap];
        for (pl_id, pl) in db.places.iter() {
            let idx = pl_id.as_u32() as usize;
            if coords.len() <= idx {
                coords.resize(idx + 1, (false, 0.0, 0.0));
                place_region.resize(idx + 1, None);
                is_island.resize(idx + 1, false);
            }
            place_region[idx] = pl.region_id.clone().filter(|s| !s.is_empty());
            is_island[idx] = matches!(
                pl.kind.as_deref().or(pl.place_type.as_deref()),
                Some("island")
            ) || pl.extras.get("biome").and_then(Value::as_str) == Some("island");
            if let Some(arr) = pl.tile.as_ref().and_then(Value::as_array)
                && arr.len() >= 2
                && let (Some(x), Some(y)) = (arr[0].as_f64(), arr[1].as_f64())
            {
                coords[idx] = (true, x, y);
            }
        }
        let mut adj: Vec<Vec<LinkEdge>> = vec![Vec::new(); coords.len()];
        let mut has_links = false;
        for (pl_id, pl) in db.places.iter() {
            if pl.links.is_empty() {
                continue;
            }
            let from_idx = pl_id.as_u32() as usize;
            if from_idx >= adj.len() {
                adj.resize(from_idx + 1, Vec::new());
            }
            for link in &pl.links {
                let Some(to_id) = parse_place_id(&link.to) else {
                    continue;
                };
                let to_idx = to_id.as_u32() as usize;
                if to_idx == from_idx {
                    continue;
                }
                if to_idx >= adj.len() {
                    adj.resize(to_idx + 1, Vec::new());
                }
                let is_sea = matches!(
                    link.kind.to_ascii_lowercase().as_str(),
                    "lane" | "sea" | "sea_lane"
                );
                let base_seasons = if link.seasons.is_finite() && link.seasons > 0.0 {
                    link.seasons
                } else if link.km.is_finite() && link.km > 0.0 {
                    let tiles = link.km / 25.0;
                    let spd = if is_sea {
                        DEFAULT_SEA_SPEED
                    } else {
                        DEFAULT_ROAD_SPEED
                    };
                    tiles / spd
                } else {
                    let dist = coords
                        .get(from_idx)
                        .zip(coords.get(to_idx))
                        .filter(|(a, b)| a.0 && b.0)
                        .map_or(1.0, |(a, b)| {
                            gmath::sqrt((b.1 - a.1) * (b.1 - a.1) + (b.2 - a.2) * (b.2 - a.2))
                        });
                    let spd = if is_sea {
                        DEFAULT_SEA_SPEED
                    } else {
                        DEFAULT_ROAD_SPEED
                    };
                    (dist / spd).max(0.05)
                };
                let edge = LinkEdge {
                    to: to_idx,
                    base_seasons,
                    is_sea,
                };
                if !adj[from_idx]
                    .iter()
                    .any(|e| e.to == to_idx && e.is_sea == is_sea)
                {
                    adj[from_idx].push(edge);
                }
                let rev = LinkEdge {
                    to: from_idx,
                    base_seasons,
                    is_sea,
                };
                if !adj[to_idx]
                    .iter()
                    .any(|e| e.to == from_idx && e.is_sea == is_sea)
                {
                    adj[to_idx].push(rev);
                }
                has_links = true;
            }
        }
        let land_comp = compute_land_components(&adj);
        Self {
            coords,
            adj,
            land_comp,
            place_region,
            is_island,
            has_links,
            road_speed: DEFAULT_ROAD_SPEED,
            sea_speed: DEFAULT_SEA_SPEED,
            wild_speed: DEFAULT_WILD_SPEED,
            flight_speeds: DEFAULT_FLIGHT_SPEEDS,
        }
    }

    /// Builds a coordinate matrix from `db` and loads travel speeds from `travel_rules.json`
    /// (`RC6-04-P2-29`, `RC4B-P2-27`), falling back to built-in defaults for any omitted key.
    #[must_use]
    pub fn from_db_with_rules(db: &WorldDb, rules: &sim_data::TravelRulesDef) -> Self {
        Self::from_db(db).with_travel_rules(rules)
    }

    /// Applies data-driven road/sea/wilderness/flight speeds from `travel_rules.json`.
    #[must_use]
    pub fn with_travel_rules(mut self, rules: &sim_data::TravelRulesDef) -> Self {
        if let Some(v) = rules
            .speed
            .get("road")
            .and_then(sim_data::DataVal::as_f64)
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            self.road_speed = v;
        }
        if let Some(v) = rules
            .speed
            .get("sea")
            .and_then(sim_data::DataVal::as_f64)
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            self.sea_speed = v;
        }
        if let Some(v) = rules
            .speed
            .get("wilderness")
            .and_then(sim_data::DataVal::as_f64)
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            self.wild_speed = v;
        }
        if let Some(fl) = rules
            .speed
            .get("flight")
            .and_then(sim_data::DataVal::as_map)
        {
            for (idx, key) in [
                (1usize, "truc_co"),
                (2, "ket_dan"),
                (3, "nguyen_anh"),
                (4, "hoa_than"),
            ] {
                if let Some(v) = fl
                    .get(key)
                    .and_then(sim_data::DataVal::as_f64)
                    .filter(|v| v.is_finite() && *v > 0.0)
                {
                    self.flight_speeds[idx] = v;
                }
            }
        }
        self
    }

    /// Returns the configured sea-lane speed in tiles/season (`RC4B-P2-27`).
    #[must_use]
    pub const fn sea_speed(&self) -> f64 {
        self.sea_speed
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
        let cap_f = max_seasons.max(1) as f64;
        let raw_cost = if band >= 1 {
            dist / self.flight_speeds[band].max(1.0)
        } else if self.has_links {
            // Realm-0 ground travelers never cross oceans via `direct_wild` (`RC15-4B-P2-17`).
            let net_cost = self.ground_network_cost(oid, did, cap_f)?;
            let same_land = self.same_landmass(oid, did);
            if same_land {
                net_cost.min(dist / self.wild_speed.max(1.0))
            } else {
                net_cost
            }
        } else {
            let speed = ((self.road_speed + self.wild_speed) * 0.5).max(1.0);
            dist / speed
        };
        let raw_seasons = gmath::ceili((raw_cost - 1e-6).max(1.0));
        if raw_seasons > max_seasons.max(1) {
            None
        } else {
            Some(raw_seasons)
        }
    }

    fn same_landmass(&self, oid: usize, did: usize) -> bool {
        let oc = self.land_comp.get(oid).copied().unwrap_or(0);
        let dc = self.land_comp.get(did).copied().unwrap_or(0);
        if oc != 0 && oc == dc {
            return true;
        }
        let o_isl = self.is_island.get(oid).copied().unwrap_or(false);
        let d_isl = self.is_island.get(did).copied().unwrap_or(false);
        if o_isl || d_isl {
            return false;
        }
        let o_reg = self.place_region.get(oid).and_then(Option::as_deref);
        let d_reg = self.place_region.get(did).and_then(Option::as_deref);
        o_reg.is_some() && o_reg == d_reg
    }

    fn nearest_hub(&self, idx: usize) -> Option<(usize, f64)> {
        if self.adj.get(idx).is_some_and(|v| !v.is_empty()) {
            return Some((idx, 0.0));
        }
        if self.is_island.get(idx).copied().unwrap_or(false) {
            return None;
        }
        let &(ok, x, y) = self.coords.get(idx)?;
        if !ok {
            return None;
        }
        let my_reg = self.place_region.get(idx).and_then(Option::as_deref);
        let mut best_reg: Option<(usize, f64)> = None;
        let mut best_any: Option<(usize, f64)> = None;
        for (h_idx, edges) in self.adj.iter().enumerate() {
            if edges.is_empty() || self.is_island.get(h_idx).copied().unwrap_or(false) {
                continue;
            }
            let Some(&(hok, hx, hy)) = self.coords.get(h_idx) else {
                continue;
            };
            if !hok {
                continue;
            }
            let d = gmath::sqrt((hx - x) * (hx - x) + (hy - y) * (hy - y));
            if my_reg.is_some()
                && self.place_region.get(h_idx).and_then(Option::as_deref) == my_reg
                && best_reg.is_none_or(|(_, bd)| d < bd)
            {
                best_reg = Some((h_idx, d));
            }
            if best_any.is_none_or(|(_, bd)| d < bd) {
                best_any = Some((h_idx, d));
            }
        }
        best_reg
            .or(best_any)
            .map(|(h, d)| (h, d / self.wild_speed.max(1.0)))
    }

    fn ground_network_cost(&self, oid: usize, did: usize, cap: f64) -> Option<f64> {
        let (o_hub, o_feed) = self.nearest_hub(oid)?;
        let (d_hub, d_feed) = self.nearest_hub(did)?;
        let feeder_sum = o_feed + d_feed;
        if feeder_sum > cap + 1e-6 {
            return None;
        }
        if o_hub == d_hub {
            return Some(feeder_sum);
        }
        let budget = cap - feeder_sum + 1e-6;
        let mut dists = vec![f64::INFINITY; self.adj.len()];
        let mut heap = BinaryHeap::new();
        dists[o_hub] = 0.0;
        heap.push(HeapState {
            cost: 0.0,
            node: o_hub,
        });
        while let Some(HeapState { cost, node }) = heap.pop() {
            if cost > budget || cost > dists[node] + 1e-9 {
                continue;
            }
            if node == d_hub {
                return Some(feeder_sum + cost);
            }
            for &edge in &self.adj[node] {
                let scale = if edge.is_sea {
                    DEFAULT_SEA_SPEED / self.sea_speed.max(1.0)
                } else {
                    DEFAULT_ROAD_SPEED / self.road_speed.max(1.0)
                };
                let next_cost = cost + edge.base_seasons * scale;
                if next_cost <= budget && next_cost + 1e-9 < dists[edge.to] {
                    dists[edge.to] = next_cost;
                    heap.push(HeapState {
                        cost: next_cost,
                        node: edge.to,
                    });
                }
            }
        }
        None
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

/// Reads canonical `(dest, arrive_season)` with defensive fallback for v1 imported travel
/// records (`origin_id` / `dest_id` / `eta_seasons`, `IC-W14-M2-06`, `RC4B-P1-16`).
/// Returns `(dest, arrive_season, needs_normalization)`.
pub(crate) fn read_travel_dest_and_arrive(
    travel: &Map<String, Value>,
    abs_season: i64,
) -> (String, i64, bool) {
    let dest = travel
        .get("dest")
        .or_else(|| travel.get("dest_id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let num_i64 = |v: &Value| {
        v.as_i64()
            .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
    };
    if let Some(arr) = travel.get("arrive_season").and_then(num_i64) {
        let missing_dest = !travel.contains_key("dest") && !dest.is_empty();
        return (dest, arr, missing_dest);
    }
    if let Some(eta) = travel.get("eta_seasons").and_then(num_i64) {
        let arr = abs_season + eta.max(0);
        return (dest, arr, true);
    }
    (dest, i64::MAX, false)
}

/// Normalizes a legacy `agent["travel"]` map in place to canonical `dest`/`arrive_season` keys.
pub(crate) fn normalize_legacy_travel_in_place(
    db: &mut WorldDb,
    pid: PersonId,
    dest: &str,
    arrive_season: i64,
) {
    let Some(travel) = db
        .people
        .get_mut(pid)
        .and_then(|p| p.agent.as_mut())
        .and_then(|a| a.get_mut("travel"))
        .and_then(Value::as_object_mut)
    else {
        return;
    };
    if !dest.is_empty() && !travel.contains_key("dest") {
        travel.insert("dest".to_owned(), Value::String(dest.to_owned()));
    }
    if !travel.contains_key("origin")
        && let Some(orig) = travel
            .get("origin_id")
            .and_then(Value::as_str)
            .map(str::to_owned)
    {
        travel.insert("origin".to_owned(), Value::String(orig));
    }
    travel.insert("arrive_season".to_owned(), json!(arrive_season));
    travel.remove("eta_seasons");
}

/// Variant of [`step_travelers`] reusing a caller-provided pre-collected `living` slice.
pub fn step_travelers_for(
    db: &mut WorldDb,
    living: &[PersonId],
    abs_season: i64,
) -> TravelStepResult {
    let mut res = TravelStepResult::default();
    let mut arrivals: Vec<(PersonId, String)> = Vec::new();
    let mut to_normalize: Vec<(PersonId, String, i64)> = Vec::new();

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
        let (dest, arrive, needs_norm) = read_travel_dest_and_arrive(travel, abs_season);
        if arrive <= abs_season {
            arrivals.push((pid, dest));
        } else {
            if needs_norm {
                to_normalize.push((pid, dest, arrive));
            }
            res.still_traveling += 1;
        }
    }
    for (pid, dest, arrive) in to_normalize {
        normalize_legacy_travel_in_place(db, pid, &dest, arrive);
    }

    arrivals.sort_by(|a, b| a.0.cmp_numeric(b.0));
    for (pid, dest) in arrivals {
        if let Some(pl_id) = parse_place_id(&dest)
            && db.places.get(pl_id).is_some()
        {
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

fn compute_land_components(adj: &[Vec<LinkEdge>]) -> Vec<u32> {
    let mut comp = vec![0_u32; adj.len()];
    let mut cur_id = 0_u32;
    let mut stack = Vec::new();
    for start in 0..adj.len() {
        if comp[start] != 0 || !adj[start].iter().any(|e| !e.is_sea) {
            continue;
        }
        cur_id += 1;
        comp[start] = cur_id;
        stack.push(start);
        while let Some(u) = stack.pop() {
            for &edge in &adj[u] {
                if !edge.is_sea && edge.to < comp.len() && comp[edge.to] == 0 {
                    comp[edge.to] = cur_id;
                    stack.push(edge.to);
                }
            }
        }
    }
    comp
}

fn parse_place_id(raw: &str) -> Option<PlaceId> {
    let digits = raw.strip_prefix("pl").or_else(|| raw.strip_prefix('l'))?;
    let n: u32 = digits.parse().ok()?;
    PlaceId::from_u32(n)
}
