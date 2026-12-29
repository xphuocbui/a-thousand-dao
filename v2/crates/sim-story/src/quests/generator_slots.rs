//! Deterministic quest parameter parsing (`params.cash_share`, `params.mission_seasons`)
//! and role/place slot resolution (`anchor_cast`, `nearest_living_calling`, `sect_mate`,
//! `archetype`, `same_region_wild`, `same_region_settled`, `max_travel`, `slot_person_place`)
//! extracted from `quests::generator` (`RC17-4B-04`).

use std::cmp::Ordering;
use std::collections::{BTreeMap, BinaryHeap};

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId};
use sim_data::DataVal;
use sim_state::WorldDb;

use crate::quests::generator::{QuestOfferParams, QuestTemplate};
use crate::quests::generator_helpers::{
    is_pair_spent, tpl_uses_target_place, unspent_alt_places_for, unspent_targets_for,
};

/// Canonical settled place kinds matching oracle `quest_generator.gd::_SETTLED_KIND_SET`.
const SETTLED_PLACE_KINDS: &[&str] = &[
    "great_seat",
    "minor_seat",
    "sect_hall",
    "city",
    "market",
    "town",
    "village",
    "thanh",
    "tran",
    "phuong_thi",
    "thon",
];

/// Default maximum travel seasons for region place slots (`quest_rules.json["template_travel_max"]`).
const DEFAULT_MAX_TRAVEL: i64 = 4;

/// Output of deterministic quest slot binding (`RC17-4B-04`).
#[derive(Debug, Default, Clone)]
pub(super) struct ResolvedQuestSlots {
    /// Bound slot IDs (`offerer`, `offer_place`, `offerer_sect`, `anchor_cast`,
    /// `target_person`, `adversary`, `target_place`, ...).
    pub slots: OrdMap<String, String>,
    /// Primary non-offerer NPC target ID (if any).
    pub target_id: String,
    /// Resolved `"target_place"` ID (defaults to `params.place_id`).
    pub target_place_id: String,
    /// Shortest-path travel seasons from `params.place_id` to `target_place_id`.
    pub travel_seasons: i64,
}

/// Parses `params.cash_share` `[lo, hi]` from `QuestTemplateDef::params`.
#[must_use]
pub(super) fn parse_cash_share_range(params: &OrdMap<String, DataVal>) -> Option<(f64, f64)> {
    let val = params.get("cash_share")?;
    if let Some(list) = val.as_list() {
        let lo = list.first().and_then(DataVal::as_f64)?;
        let hi = list.get(1).and_then(DataVal::as_f64).unwrap_or(lo);
        let a = lo.min(hi).clamp(0.0, 1.0);
        let b = lo.max(hi).clamp(a, 1.0);
        return Some((a, b));
    }
    let single = val.as_f64()?.clamp(0.0, 1.0);
    Some((single, single))
}

/// Parses `params.mission_seasons` `[lo, hi]` from `QuestTemplateDef::params`.
#[must_use]
pub(super) fn parse_mission_seasons_range(params: &OrdMap<String, DataVal>) -> Option<(u32, u32)> {
    let val = params.get("mission_seasons")?;
    if let Some(list) = val.as_list() {
        let lo = list.first().and_then(DataVal::as_i64)?.max(1);
        let hi = list.get(1).and_then(DataVal::as_i64).unwrap_or(lo).max(1);
        let a = u32::try_from(lo.min(hi)).unwrap_or(1);
        let b = u32::try_from(lo.max(hi)).unwrap_or(a);
        return Some((a, b));
    }
    let single = u32::try_from(val.as_i64()?.max(1)).unwrap_or(1);
    Some((single, single))
}

/// Converts `QuestTemplateDef::slots` (`OrdMap<String, DataVal>`) into JSON values.
#[must_use]
pub(super) fn convert_slot_defs(raw: &OrdMap<String, DataVal>) -> OrdMap<String, Value> {
    let mut out = OrdMap::with_capacity(raw.len());
    for (k, v) in raw.iter() {
        out.insert(k.clone(), crate::quests::rewards::data_val_to_json(v));
    }
    out
}

#[derive(Debug, Clone, Copy, PartialEq)]
struct DistNode {
    cost_bits: u64,
    place: PlaceId,
}

impl Eq for DistNode {}

impl Ord for DistNode {
    fn cmp(&self, other: &Self) -> Ordering {
        let a = f64::from_bits(self.cost_bits);
        let b = f64::from_bits(other.cost_bits);
        b.total_cmp(&a)
            .then_with(|| other.place.as_u32().cmp(&self.place.as_u32()))
    }
}

impl PartialOrd for DistNode {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

/// Computes shortest-path travel durations (in seasons) from `from_place` across `PlaceRecord::links`.
/// Returns `(distances, origin_has_links)`.
fn place_distances_from(db: &WorldDb, from_place: &str) -> (BTreeMap<String, f64>, bool) {
    let mut dists: BTreeMap<String, f64> = BTreeMap::new();
    let Some(start_id) = crate::data_cache::parse_place_id_any(from_place) else {
        return (dists, false);
    };
    let Some(start_pl) = db.places.get(start_id) else {
        return (dists, false);
    };
    dists.insert(start_pl.id.clone(), 0.0);
    if start_pl.links.is_empty() {
        return (dists, false);
    }

    let mut best: BTreeMap<u32, f64> = BTreeMap::new();
    let mut heap: BinaryHeap<DistNode> = BinaryHeap::new();
    best.insert(start_id.as_u32(), 0.0);
    heap.push(DistNode {
        cost_bits: 0.0_f64.to_bits(),
        place: start_id,
    });

    while let Some(DistNode { cost_bits, place }) = heap.pop() {
        let cost = f64::from_bits(cost_bits);
        if best
            .get(&place.as_u32())
            .is_some_and(|&known| cost > known + 1e-9)
        {
            continue;
        }
        let Some(pl) = db.places.get(place) else {
            continue;
        };
        for link in &pl.links {
            let Some(next_id) = crate::data_cache::parse_place_id_any(&link.to) else {
                continue;
            };
            let step = if link.seasons.is_finite() && link.seasons > 0.0 {
                link.seasons
            } else {
                1.0
            };
            let next_cost = cost + step;
            let better = best
                .get(&next_id.as_u32())
                .is_none_or(|&known| next_cost + 1e-9 < known);
            if better {
                best.insert(next_id.as_u32(), next_cost);
                if let Some(next_pl) = db.places.get(next_id) {
                    dists.insert(next_pl.id.clone(), next_cost);
                }
                heap.push(DistNode {
                    cost_bits: next_cost.to_bits(),
                    place: next_id,
                });
            }
        }
    }
    (dists, true)
}

fn is_settled_place(pl: &sim_data::PlaceRecord) -> bool {
    pl.kind
        .as_deref()
        .or(pl.place_type.as_deref())
        .is_some_and(|k| SETTLED_PLACE_KINDS.contains(&k))
}

fn find_cast_key_person(db: &WorldDb, cast_key: &str) -> Option<String> {
    if cast_key.is_empty() {
        return None;
    }
    let mut matches: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people.get(pid).is_some_and(|p| {
                p.alive && !p.is_player && !p.is_beast && p.cast_key.as_deref() == Some(cast_key)
            })
        })
        .collect();
    matches.sort_by(|a, b| a.cmp_numeric(*b));
    matches.first().map(ToString::to_string)
}

fn has_close_bond(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    if a == b {
        return true;
    }
    for pk in ["dao_lu", "ket_nghia", "su_do", "kin"] {
        if sim_world::ties::ties_ops::has_pin(db, a, b, pk) {
            return true;
        }
    }
    let (a_s, b_s) = (a.to_string(), b.to_string());
    if let Some(pa) = db.people.get(a)
        && (pa.spouse_id.as_deref() == Some(b_s.as_str())
            || pa.master_id.as_deref() == Some(b_s.as_str())
            || pa.parent_id.as_deref() == Some(b_s.as_str())
            || pa.co_parent_id.as_deref() == Some(b_s.as_str()))
    {
        return true;
    }
    if let Some(pb) = db.people.get(b)
        && (pb.spouse_id.as_deref() == Some(a_s.as_str())
            || pb.master_id.as_deref() == Some(a_s.as_str())
            || pb.parent_id.as_deref() == Some(a_s.as_str())
            || pb.co_parent_id.as_deref() == Some(a_s.as_str()))
    {
        return true;
    }
    false
}

struct AdversaryGuard {
    att_max: i64,
    player_pid: Option<PersonId>,
    issuer_pid: Option<PersonId>,
}

impl AdversaryGuard {
    fn from_db(db: &WorldDb, issuer_id: &str) -> Self {
        let att_max = crate::quests::service::rule_i64("adversary_attitude_max", 30);
        let player_pid = db.ledger.player_id().or_else(|| {
            db.living()
                .iter()
                .copied()
                .find(|&id| db.people.get(id).is_some_and(|p| p.is_player))
        });
        let issuer_pid = issuer_id.parse::<PersonId>().ok();
        Self {
            att_max,
            player_pid,
            issuer_pid,
        }
    }

    fn allows(&self, db: &WorldDb, pid: PersonId, p: &sim_data::PersonRecord) -> bool {
        if crate::events::conditions_custom::attitude_of(p) > self.att_max {
            return false;
        }
        if self
            .player_pid
            .is_some_and(|pl| has_close_bond(db, pl, pid))
            || self
                .issuer_pid
                .is_some_and(|iss| has_close_bond(db, iss, pid))
        {
            return false;
        }
        true
    }
}

fn is_adversary_or_defeat_slot(tpl: &QuestTemplate, s_name: &str) -> bool {
    s_name == "adversary"
        || tpl.stages.iter().any(|s| {
            s.kind == "defeat"
                && (s.target_slot == s_name
                    || (s.target_slot.is_empty() && s_name == "target_person"))
        })
}

fn find_nearest_living_calling(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    tpl_id: &str,
    calling: &str,
    dists: &BTreeMap<String, f64>,
    adv_guard: Option<&AdversaryGuard>,
) -> Option<String> {
    let mut cands: Vec<(f64, PersonId)> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast || p.id == params.issuer_id {
            continue;
        }
        if adv_guard.is_some_and(|g| !g.allows(db, pid, p)) {
            continue;
        }
        if is_pair_spent(params.spent_pairs, tpl_id, &p.id) {
            continue;
        }
        let p_call = p
            .npc_traits
            .as_ref()
            .and_then(|nt| nt.calling.as_deref())
            .or_else(|| p.extras.get("calling").and_then(Value::as_str))
            .unwrap_or("");
        if !calling.is_empty() && p_call != calling {
            continue;
        }
        let loc = p.location_id.as_deref().unwrap_or("");
        let dist = if loc.is_empty() || loc == params.place_id {
            0.0
        } else {
            dists.get(loc).copied().unwrap_or(1.0)
        };
        cands.push((dist, pid));
    }
    cands.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.cmp_numeric(b.1)));
    cands.first().map(|(_, pid)| pid.to_string())
}

fn find_sect_mate(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    tpl_id: &str,
    cur_region: Option<&str>,
    adv_guard: Option<&AdversaryGuard>,
) -> Option<String> {
    if params.sect_id.is_empty() {
        return None;
    }
    let mut regional: Vec<PersonId> = Vec::new();
    let mut global: Vec<PersonId> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast || p.id == params.issuer_id {
            continue;
        }
        if adv_guard.is_some_and(|g| !g.allows(db, pid, p)) {
            continue;
        }
        if p.sect_id.as_deref() != Some(params.sect_id) {
            continue;
        }
        if is_pair_spent(params.spent_pairs, tpl_id, &p.id) {
            continue;
        }
        let same_reg = cur_region.is_some_and(|r| {
            p.location_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref())
                == Some(r)
        });
        if same_reg {
            regional.push(pid);
        }
        global.push(pid);
    }
    let pool = if !regional.is_empty() {
        &mut regional
    } else {
        &mut global
    };
    pool.sort_by(|a, b| a.cmp_numeric(*b));
    pool.first().map(ToString::to_string)
}

fn find_by_archetype(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    tpl_id: &str,
    cur_region: Option<&str>,
    archetype: &str,
    realm_offset: i64,
    adv_guard: Option<&AdversaryGuard>,
) -> Option<String> {
    if archetype.is_empty() {
        return None;
    }
    let want_realm = (params.applicant_realm + realm_offset).clamp(0, 4);
    let mut regional: Vec<(i64, PersonId)> = Vec::new();
    let mut global: Vec<(i64, PersonId)> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast || p.id == params.issuer_id {
            continue;
        }
        if adv_guard.is_some_and(|g| !g.allows(db, pid, p)) {
            continue;
        }
        if p.archetype.as_deref() != Some(archetype) {
            continue;
        }
        if is_pair_spent(params.spent_pairs, tpl_id, &p.id) {
            continue;
        }
        let realm_diff = (p.realm_index - want_realm).abs();
        let same_reg = cur_region.is_some_and(|r| {
            p.location_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref())
                == Some(r)
        });
        if same_reg {
            regional.push((realm_diff, pid));
        }
        global.push((realm_diff, pid));
    }
    let pool = if !regional.is_empty() {
        &mut regional
    } else {
        &mut global
    };
    pool.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp_numeric(b.1)));
    pool.first().map(|(_, pid)| pid.to_string())
}

struct RegionPlaceQuery<'a> {
    tpl_id: &'a str,
    cur_region: Option<&'a str>,
    want_settled: Option<bool>,
    max_travel: i64,
    dists: &'a BTreeMap<String, f64>,
    origin_has_links: bool,
}

fn find_region_place_matching(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    query: &RegionPlaceQuery<'_>,
) -> Option<String> {
    let limit = query.max_travel.max(1) as f64 + 1e-6;
    let mut cands: Vec<(f64, String)> = Vec::new();
    for (_, pl) in db.places.iter() {
        if pl.id == params.place_id
            || pl.hidden.unwrap_or(false)
            || !pl.open.as_ref().and_then(Value::as_bool).unwrap_or(true)
        {
            continue;
        }
        if let Some(reg) = query.cur_region
            && pl.region_id.as_deref() != Some(reg)
        {
            continue;
        }
        if let Some(settled) = query.want_settled
            && is_settled_place(pl) != settled
        {
            continue;
        }
        if is_pair_spent(params.spent_pairs, query.tpl_id, &pl.id) {
            continue;
        }
        let dist = if let Some(&d) = query.dists.get(&pl.id) {
            d
        } else if query.origin_has_links {
            continue;
        } else {
            1.0
        };
        if dist <= limit {
            cands.push((dist, pl.id.clone()));
        }
    }
    cands.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
    cands.first().map(|(_, id)| id.clone())
}

fn find_continent_place(db: &WorldDb, continent_id: i64) -> Option<String> {
    if continent_id < 0 {
        return None;
    }
    let mut ids: Vec<String> = db
        .places
        .iter()
        .filter(|(_, pl)| pl.continent_id == Some(continent_id) && !pl.hidden.unwrap_or(false))
        .map(|(_, pl)| pl.id.clone())
        .collect();
    ids.sort();
    ids.into_iter().next()
}

fn pick_adversary_or_target(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    cur_region: Option<&str>,
    tpl_id: &str,
    prefer_other_sect: bool,
    lrng: &mut GodotPcg32,
) -> Option<String> {
    let pool = unspent_targets_for(db, params, cur_region, tpl_id);
    if pool.is_empty() {
        return None;
    }
    if prefer_other_sect && !params.sect_id.is_empty() {
        let other: Vec<PersonId> = pool
            .iter()
            .copied()
            .filter(|&pid| {
                db.people
                    .get(pid)
                    .is_some_and(|p| p.sect_id.as_deref() != Some(params.sect_id))
            })
            .collect();
        if !other.is_empty() {
            let idx = lrng.rand_bounded(other.len() as u32) as usize;
            return Some(other[idx].to_string());
        }
    }
    let idx = lrng.rand_bounded(pool.len() as u32) as usize;
    Some(pool[idx].to_string())
}

/// Resolves all authored `slots` bindings (`anchor_cast`, `nearest_living_calling`, `sect_mate`,
/// `archetype`, `fact_adversary`, `fact_other`, `same_region_wild`, `same_region_settled`,
/// `max_travel`, `slot_person_place`) deterministically with clean fallbacks (`RC17-4B-04`).
pub(super) fn resolve_quest_slots(
    db: &WorldDb,
    params: &QuestOfferParams<'_>,
    cur_region: Option<&str>,
    tpl: &QuestTemplate,
    needs_non_offerer_target: bool,
    lrng: &mut GodotPcg32,
) -> Option<ResolvedQuestSlots> {
    let mut slots: OrdMap<String, String> = OrdMap::new();
    if !params.issuer_id.is_empty() {
        slots.insert("offerer".to_owned(), params.issuer_id.to_owned());
    }
    if !params.place_id.is_empty() {
        slots.insert("offer_place".to_owned(), params.place_id.to_owned());
    }
    if !params.sect_id.is_empty() {
        slots.insert("offerer_sect".to_owned(), params.sect_id.to_owned());
    }

    let (dists, origin_has_links) = place_distances_from(db, params.place_id);
    let adv_guard = AdversaryGuard::from_db(db, params.issuer_id);

    // Resolve person slots first so `slot_person_place` can read them deterministically.
    let mut slot_names: Vec<String> = tpl.slots.keys().cloned().collect();
    slot_names.sort();

    for pass in 0..2 {
        for s_name in &slot_names {
            let Some(sdef) = tpl.slots.get(s_name).and_then(Value::as_object) else {
                continue;
            };
            let bind = sdef.get("bind").and_then(Value::as_str).unwrap_or("none");
            let is_place_bind = matches!(
                bind,
                "offer_place"
                    | "fact_place"
                    | "same_region_settled"
                    | "same_region_wild"
                    | "same_region"
                    | "slot_person_place"
                    | "named_continent_id"
            );
            if (pass == 0 && is_place_bind) || (pass == 1 && !is_place_bind) {
                continue;
            }
            let max_travel = sdef
                .get("max_travel")
                .and_then(Value::as_i64)
                .unwrap_or(DEFAULT_MAX_TRAVEL);
            let slot_adv = is_adversary_or_defeat_slot(tpl, s_name).then_some(&adv_guard);
            let resolved: Option<String> = match bind {
                "none" => None,
                "offerer" => (!params.issuer_id.is_empty()).then(|| params.issuer_id.to_owned()),
                "offer_place" => Some(params.place_id.to_owned()),
                "cast_key" => {
                    let key = sdef.get("key").and_then(Value::as_str).unwrap_or("");
                    find_cast_key_person(db, key)
                }
                "nearest_living_calling" => {
                    let calling = sdef.get("calling").and_then(Value::as_str).unwrap_or("");
                    find_nearest_living_calling(db, params, &tpl.id, calling, &dists, slot_adv)
                        .or_else(|| {
                            let used = tpl.stages.iter().any(|s| s.target_slot == *s_name);
                            if used {
                                pick_adversary_or_target(
                                    db, params, cur_region, &tpl.id, false, lrng,
                                )
                            } else {
                                None
                            }
                        })
                }
                "sect_mate" => {
                    find_sect_mate(db, params, &tpl.id, cur_region, slot_adv).or_else(|| {
                        let used = tpl.stages.iter().any(|s| s.target_slot == *s_name);
                        if used {
                            pick_adversary_or_target(db, params, cur_region, &tpl.id, false, lrng)
                        } else {
                            None
                        }
                    })
                }
                "new_person" => {
                    let arch = sdef.get("archetype").and_then(Value::as_str).unwrap_or("");
                    let realm_off = sdef
                        .get("realm_offset")
                        .and_then(Value::as_i64)
                        .unwrap_or(0);
                    find_by_archetype(db, params, &tpl.id, cur_region, arch, realm_off, slot_adv)
                        .or_else(|| {
                            pick_adversary_or_target(db, params, cur_region, &tpl.id, false, lrng)
                        })
                }
                "fact_adversary" => {
                    pick_adversary_or_target(db, params, cur_region, &tpl.id, true, lrng)
                }
                "fact_person" | "fact_other" => {
                    pick_adversary_or_target(db, params, cur_region, &tpl.id, false, lrng)
                }
                "same_region_settled" => find_region_place_matching(
                    db,
                    params,
                    &RegionPlaceQuery {
                        tpl_id: &tpl.id,
                        cur_region,
                        want_settled: Some(true),
                        max_travel,
                        dists: &dists,
                        origin_has_links,
                    },
                )
                .or_else(|| Some(params.place_id.to_owned())),
                "same_region_wild" => find_region_place_matching(
                    db,
                    params,
                    &RegionPlaceQuery {
                        tpl_id: &tpl.id,
                        cur_region,
                        want_settled: Some(false),
                        max_travel,
                        dists: &dists,
                        origin_has_links,
                    },
                )
                .or_else(|| Some(params.place_id.to_owned())),
                "same_region" => find_region_place_matching(
                    db,
                    params,
                    &RegionPlaceQuery {
                        tpl_id: &tpl.id,
                        cur_region,
                        want_settled: None,
                        max_travel,
                        dists: &dists,
                        origin_has_links,
                    },
                )
                .or_else(|| Some(params.place_id.to_owned())),
                "fact_place" => {
                    let alt = unspent_alt_places_for(db, params, cur_region, &tpl.id);
                    if !alt.is_empty() {
                        let pi = lrng.rand_bounded(alt.len() as u32) as usize;
                        Some(alt[pi].clone())
                    } else {
                        Some(params.place_id.to_owned())
                    }
                }
                "slot_person_place" => {
                    let ref_slot = sdef
                        .get("person_slot")
                        .and_then(Value::as_str)
                        .unwrap_or("target_person");
                    let loc = slots
                        .get(ref_slot)
                        .and_then(|pid_s| pid_s.parse::<PersonId>().ok())
                        .and_then(|pid| db.people.get(pid))
                        .and_then(|p| p.location_id.as_deref())
                        .filter(|s| {
                            !s.is_empty()
                                && crate::data_cache::parse_place_id_any(s)
                                    .and_then(|pl| db.places.get(pl))
                                    .is_some_and(|pl| !pl.hidden.unwrap_or(false))
                        })
                        .map(str::to_owned);
                    Some(loc.unwrap_or_else(|| params.place_id.to_owned()))
                }
                "named_continent_id" => {
                    let cid = sdef
                        .get("continent_id")
                        .and_then(Value::as_i64)
                        .unwrap_or(-1);
                    find_continent_place(db, cid).or_else(|| Some(params.place_id.to_owned()))
                }
                _ => None,
            };
            if let Some(val) = resolved.filter(|s| !s.is_empty()) {
                slots.insert(s_name.clone(), val);
            }
        }
    }

    // Derive primary `target_id` from bound slots or legacy fallback.
    let mut target_id = if let Some(adv) = slots.get("adversary") {
        adv.clone()
    } else if let Some(tp) = slots.get("target_person") {
        tp.clone()
    } else {
        String::new()
    };

    if target_id.is_empty() && needs_non_offerer_target {
        let picked = pick_adversary_or_target(db, params, cur_region, &tpl.id, false, lrng)?;
        target_id = picked;
    } else if target_id.is_empty() && tpl.stages.iter().any(|s| s.target_slot == "offerer") {
        target_id = params.issuer_id.to_owned();
    }

    // Derive `target_place_id` from authored slot binding or legacy fallback.
    let target_place_id = if let Some(tp) = slots.get("target_place") {
        tp.clone()
    } else if tpl_uses_target_place(tpl) {
        let target_loc = target_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .and_then(|p| p.location_id.clone())
            .filter(|s| !s.is_empty());
        let alt_places = unspent_alt_places_for(db, params, cur_region, &tpl.id);
        let alt_reg_place = if !alt_places.is_empty() {
            let pi = lrng.rand_bounded(alt_places.len() as u32) as usize;
            Some(alt_places[pi].clone())
        } else {
            None
        };
        let picked = target_loc
            .filter(|l| l != params.place_id)
            .or(alt_reg_place)
            .unwrap_or_else(|| params.place_id.to_owned());
        slots.insert("target_place".to_owned(), picked.clone());
        picked
    } else {
        params.place_id.to_owned()
    };

    let travel_seasons = if target_place_id == params.place_id {
        0
    } else if let Some(&d) = dists.get(&target_place_id) {
        (d - 1e-9).ceil().max(1.0) as i64
    } else {
        1
    };

    Some(ResolvedQuestSlots {
        slots,
        target_id,
        target_place_id,
        travel_seasons,
    })
}
