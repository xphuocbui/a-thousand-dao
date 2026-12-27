//! Semantic per-ambition destination picker for `S8_3_agency` (`RC15-4B-P2-01`).
//!
//! Replaces uniform continent-wide hashing with ambition-aware destination pools matching
//! `npc_agency_engine.gd:2221-2275`, keeping `agency/mod.rs` well under `780` LOC.

use serde_json::Value;
use sim_core::{OrdMap, PersonId, PlaceId};
use sim_data::PersonRecord;
use sim_state::WorldDb;

use crate::agency::ambition;
use crate::agency::ambition_pull::WorldPullSnapshot;

/// Pre-collected visible/open place pools indexed once per `S8_3_agency` tick.
#[derive(Debug, Default, Clone)]
pub(crate) struct TravelTargetPools {
    pub(crate) all_visible: Vec<String>,
    pub(crate) market_places: Vec<String>,
    pub(crate) auction_or_tour_places: Vec<String>,
    pub(crate) secret_realms: Vec<String>,
    pub(crate) ruin_places: Vec<String>,
    pub(crate) safe_by_region: OrdMap<String, Vec<String>>,
    pub(crate) safe_all: Vec<String>,
    pub(crate) war_front_by_sect: OrdMap<String, Vec<String>>,
}

/// Request context for [`TravelTargetPools::pick_destination`].
pub(crate) struct DestPickCtx<'a> {
    pub(crate) person: &'a PersonRecord,
    pub(crate) pid: PersonId,
    pub(crate) goal: &'a str,
    pub(crate) pull: &'a WorldPullSnapshot,
    pub(crate) relic_lures: &'a [String],
    pub(crate) seed: u64,
    pub(crate) abs_season: i64,
}

impl TravelTargetPools {
    /// Collects sorted semantic destination pools in one linear pass over `db`.
    #[must_use]
    pub(crate) fn from_db(db: &WorldDb, pull: &WorldPullSnapshot) -> Self {
        let mut pools = Self::default();
        let mut visible_ids: Vec<PlaceId> = db
            .places
            .iter()
            .filter(|(_, p)| is_visible_open(p))
            .map(|(id, _)| id)
            .collect();
        visible_ids.sort_by(|a, b| a.cmp_numeric(*b));
        let mut visible_set: OrdMap<String, ()> = OrdMap::new();
        for pl in visible_ids.into_iter().filter_map(|id| db.places.get(id)) {
            let pid_s = pl.id.clone();
            visible_set.insert(pid_s.clone(), ());
            pools.all_visible.push(pid_s.clone());
            if pl.market == Some(true) {
                pools.market_places.push(pid_s.clone());
            }
            let kind = pl.kind.as_deref().unwrap_or("");
            if kind == "secret_realm" {
                pools.secret_realms.push(pid_s.clone());
            }
            if kind == "ruin"
                || matches!(
                    pl.extras.get("status").and_then(Value::as_str),
                    Some("ruin" | "ruined" | "scarred_landmark")
                )
            {
                pools.ruin_places.push(pid_s.clone());
            }
            let reg = pl.region_id.as_deref().unwrap_or("");
            let bad = !reg.is_empty()
                && (pull.crisis_regions.contains_key(reg) || pull.war_regions.contains_key(reg));
            if !bad && pl.danger.unwrap_or(1.0) <= 2.0 {
                pools.safe_all.push(pid_s.clone());
                if !reg.is_empty() {
                    if !pools.safe_by_region.contains_key(reg) {
                        pools.safe_by_region.insert(reg.to_owned(), Vec::new());
                    }
                    if let Some(v) = pools.safe_by_region.get_mut(reg) {
                        v.push(pid_s);
                    }
                }
            }
        }
        let mut push_evt = |s: &str| {
            if visible_set.contains_key(s) && !pools.auction_or_tour_places.iter().any(|p| p == s) {
                pools.auction_or_tour_places.push(s.to_owned());
            }
        };
        for (_, a) in db.auctions.iter() {
            if matches!(
                a.status.as_str(),
                "announced" | "open" | "active" | "bidding"
            ) {
                push_evt(&a.place_id);
            }
        }
        if let Some(tp) = db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("open_tournament_meta")?.get("place_id")?.as_str())
        {
            push_evt(tp);
        }
        pools.auction_or_tour_places.sort();
        for (_, sect) in db.sects.iter() {
            if sect.status.as_deref().unwrap_or("active") != "active" {
                continue;
            }
            let Some(rel) = sect.relation.as_ref().and_then(Value::as_object) else {
                continue;
            };
            let mut fronts: Vec<String> = rel
                .iter()
                .filter(|(_, v)| v.as_str() == Some("war"))
                .filter_map(|(sid, _)| pull.sect_hq.get(sid))
                .filter(|hq| visible_set.contains_key(hq.as_str()))
                .cloned()
                .collect();
            if !fronts.is_empty() {
                fronts.sort();
                fronts.dedup();
                pools.war_front_by_sect.insert(sect.id.clone(), fronts);
            }
        }
        pools
    }

    /// Selects a deterministic destination place ID matching `req.goal`'s semantics.
    #[must_use]
    pub(crate) fn pick_destination(&self, db: &WorldDb, req: &DestPickCtx<'_>) -> Option<String> {
        let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_32_continue(h, b"agency_dest:");
        h = ambition::hash_u64_dec(h, req.seed);
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = ambition::hash_i64_dec(h, req.abs_season);
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = sim_core::rng::fnv1a_32_continue(h, req.person.id.as_bytes());
        let cur_loc = req.person.location_id.as_deref().unwrap_or("");
        let sect_id = req.person.sect_id.as_deref().unwrap_or("");
        match req.goal {
            "serve_sect" | "campaign_war_front" => {
                if !sect_id.is_empty() {
                    if let Some(c) = self
                        .war_front_by_sect
                        .get(sect_id)
                        .and_then(|f| pick_other(f, cur_loc, h))
                    {
                        return Some(c);
                    }
                    return req
                        .pull
                        .sect_hq
                        .get(sect_id)
                        .filter(|hq| hq.as_str() != cur_loc)
                        .cloned();
                }
                pick_other(&self.all_visible, cur_loc, h)
            }
            "trade_or_auction" | "attend_grand_gathering" => {
                pick_other(&self.auction_or_tour_places, cur_loc, h)
                    .or_else(|| pick_other(&self.market_places, cur_loc, h))
                    .or_else(|| pick_other(&self.all_visible, cur_loc, h))
            }
            "explore_secret_realm" => pick_other(&self.secret_realms, cur_loc, h)
                .or_else(|| pick_other(&self.all_visible, cur_loc, h)),
            "seek_treasure" | "hunt_lost_relic" => pick_other(req.relic_lures, cur_loc, h)
                .or_else(|| pick_other(&self.ruin_places, cur_loc, h))
                .or_else(|| pick_other(&self.secret_realms, cur_loc, h))
                .or_else(|| pick_other(&self.all_visible, cur_loc, h)),
            "hunt_rival" | "pursue_vendetta" => {
                let locs = collect_rival_locations(db, req.pid, cur_loc);
                pick_other(&locs, cur_loc, h).or_else(|| pick_other(&self.all_visible, cur_loc, h))
            }
            "flee_danger" => {
                let cur_reg = req
                    .pull
                    .place_region
                    .get(cur_loc)
                    .map_or("", String::as_str);
                self.safe_by_region
                    .get(cur_reg)
                    .filter(|_| !cur_reg.is_empty())
                    .and_then(|reg_safe| pick_other(reg_safe, cur_loc, h))
                    .or_else(|| pick_other(&self.safe_all, cur_loc, h))
            }
            _ => pick_other(&self.all_visible, cur_loc, h),
        }
    }
}

fn pick_other(pool: &[String], cur_loc: &str, hash: u32) -> Option<String> {
    let start = (!pool.is_empty()).then(|| (hash as usize) % pool.len())?;
    (0..pool.len())
        .map(|off| &pool[(start + off) % pool.len()])
        .find(|c| c.as_str() != cur_loc)
        .cloned()
}

fn collect_rival_locations(db: &WorldDb, pid: PersonId, cur_loc: &str) -> Vec<String> {
    let mut locs: Vec<String> = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let feud = tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty());
        let soft = tie
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str);
        if !feud && !matches!(soft, Some("rival" | "enmity")) {
            continue;
        }
        let Some(other) = sim_world::ties::ties_ops::other_endpoint(tie, pid) else {
            continue;
        };
        let Some(op) = db.people.get(other).filter(|p| p.alive && !p.is_beast) else {
            continue;
        };
        let loc = op.location_id.as_deref().unwrap_or("");
        if loc.is_empty() || loc == cur_loc || locs.iter().any(|l| l == loc) {
            continue;
        }
        if crate::data_cache::parse_place_id_any(loc)
            .and_then(|id| db.places.get(id))
            .is_some_and(is_visible_open)
        {
            locs.push(loc.to_owned());
        }
    }
    locs.sort();
    locs
}

fn is_visible_open(pl: &sim_data::PlaceRecord) -> bool {
    !pl.hidden.unwrap_or(false) && pl.open.as_ref().and_then(Value::as_bool).unwrap_or(true)
}
