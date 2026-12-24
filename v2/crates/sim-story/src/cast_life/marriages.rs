//! Procedural annual marriages (`S8_marriages`).
//!
//! Strictly skips Year `1200` Season `0` worldgen ticks (`world_ticker.gd:1549`) so
//! initial worldgen marriages are never duplicated.

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::EventRecord;
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation};
use sim_state::WorldDb;
use sim_world::tick_ctx::{NewsEntry, TickCtx};

use crate::cast_life::arrivals::is_player_courting;
use crate::data_cache::enqueue_story_tie_op;

/// Canonical marriage eligibility guard (`can_pair_marry`) shared by courtships, procedural
/// marriages, and royal scripted marriages. Blocks self, beasts, dead, vowed/married, kin,
/// master-disciple (`su_do`), sworn siblings (`ket_nghia`), active feuds/enmity, and player-courted NPCs.
#[must_use]
pub fn can_pair_marry(db: &WorldDb, a: PersonId, b: PersonId, player_id: Option<PersonId>) -> bool {
    if a == b {
        return false;
    }
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return false;
    };
    if !pa.alive || !pb.alive || pa.is_beast || pb.is_beast {
        return false;
    }
    for p in [pa, pb] {
        if p.age < 18.0
            || p.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
            || !p.romance_open.unwrap_or(true)
            || matches!(
                p.marital_status.as_deref(),
                Some("married" | "vowed_widow" | "vowed" | "solitary")
            )
        {
            return false;
        }
    }
    if is_player_courting(db, a, player_id) || is_player_courting(db, b, player_id) {
        return false;
    }
    let (a_str, b_str) = (a.to_string(), b.to_string());
    if shares_kin_relation(&a_str, pa, &b_str, pb, false, &[], &[]) {
        return false;
    }
    if shares_su_do_relation(&a_str, pa, &b_str, pb, false, None, None) {
        return false;
    }
    if let Some(tid) = db.tie_by_pair(a, b)
        && let Some(t) = db.ties.get(tid)
    {
        if t.pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                ["ket_nghia", "dao_lu", "kin", "su_do"].iter().any(|k| {
                    pin.get(*k)
                        .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                })
            })
        {
            return false;
        }
        if t.feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|f| !f.is_empty())
        {
            return false;
        }
        if t.soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("enmity")
        {
            return false;
        }
    }
    true
}

/// First calendar year eligible for procedural Spring marriages (`> 1200`).
pub const MARRIAGE_FIRST_YEAR: i32 = 1201;
/// Hard cap on newly paired procedural marriages per Spring tick.
const MAX_MARRIAGES_PER_SPRING: usize = 3;

/// Result summary for `S8_marriages`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8MarriagesResult {
    /// True when skipped because of `season != 0` or `year <= 1200` worldgen guard.
    pub skipped_worldgen_guard: bool,
    /// Newly paired `(a, b)` spouse tuples.
    pub pairs: Vec<(PersonId, PersonId)>,
    /// Logged marriage event IDs.
    pub event_ids: Vec<EventId>,
}

/// Runs `S8_marriages`, strictly skipping `year <= 1200` or non-Spring (`season != 0`) ticks.
pub fn tick_s8_marriages(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
) -> S8MarriagesResult {
    let mut res = S8MarriagesResult::default();
    if ctx.season != 0 || ctx.year < MARRIAGE_FIRST_YEAR {
        res.skipped_worldgen_guard = true;
        return res;
    }

    let mut singles: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            let Some(p) = db.people.get(pid) else {
                return false;
            };
            p.alive
                && !p.is_beast
                && !p.is_player
                && p.age >= 18.0
                && p.spouse_id.as_deref().is_none_or(str::is_empty)
                && p.romance_open.unwrap_or(true)
                && !matches!(
                    p.marital_status.as_deref(),
                    Some("married" | "vowed_widow" | "vowed" | "solitary")
                )
        })
        .collect();
    singles.sort_by(|a, b| a.cmp_numeric(*b));
    if singles.len() < 2 {
        return res;
    }

    let mut used = sim_core::OrdMap::<PersonId, ()>::new();
    let max_tries = singles.len().min(MAX_MARRIAGES_PER_SPRING * 4);
    for _ in 0..max_tries {
        if res.pairs.len() >= MAX_MARRIAGES_PER_SPRING {
            break;
        }
        let i = rng.rand_bounded(singles.len() as u32) as usize;
        let j = rng.rand_bounded(singles.len() as u32) as usize;
        if i == j {
            continue;
        }
        let a = singles[i];
        let b = singles[j];
        if used.contains_key(&a) || used.contains_key(&b) {
            continue;
        }
        if !can_pair_marry(db, a, b, ctx.player_id) {
            continue;
        }
        if db
            .world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(Value::as_object)
            .is_some_and(|c| c.contains_key(&a.to_string()) || c.contains_key(&b.to_string()))
        {
            continue;
        }
        let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
            continue;
        };
        if (pa.realm_index - pb.realm_index).abs() > 1 {
            continue;
        }
        let (a_name, b_name) = (pa.name.clone(), pb.name.clone());
        let a_str = a.to_string();
        let b_str = b.to_string();
        if let Some(pa_mut) = db.people.get_mut(a) {
            pa_mut.spouse_id = Some(b_str.clone());
            pa_mut.marital_status = Some("married".to_owned());
            if pa_mut.memories.len() < 18 {
                pa_mut.memories.push(json!({
                    "yr": ctx.year,
                    "s": ctx.season,
                    "kind": "dao_lu_bond",
                    "other_id": b_str,
                }));
            }
        }
        if let Some(pb_mut) = db.people.get_mut(b) {
            pb_mut.spouse_id = Some(a_str.clone());
            pb_mut.marital_status = Some("married".to_owned());
            if pb_mut.memories.len() < 18 {
                pb_mut.memories.push(json!({
                    "yr": ctx.year,
                    "s": ctx.season,
                    "kind": "dao_lu_bond",
                    "other_id": a_str,
                }));
            }
        }
        enqueue_story_tie_op(db, "pinned", a, b, 0, ctx.abs_season, "marriage");
        used.insert(a, ());
        used.insert(b, ());
        res.pairs.push((a, b));

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let (text_vi, text) = sim_rules::text::ProseComposer::compose_marriage(
                &format!("{a_str}:{b_str}"),
                &a_name,
                &b_name,
                ctx.year,
            );
            let mut text_params = sim_core::OrdMap::new();
            text_params.insert("vi".to_owned(), Value::String(text_vi));
            text_params.insert("en".to_owned(), Value::String(text.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("marriage".to_owned()),
                    text: text.clone(),
                    text_params: Some(text_params),
                    news: Some(true),
                    people: vec![Value::String(a_str.clone()), Value::String(b_str.clone())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "marriage".to_owned(),
                text_markup: text,
                entity_ids: vec![a_str, b_str],
            });
        }
    }

    res
}
