//! Bounded deterministic co-location encounter resolver (`npc_colocation_resolver.gd` parity).
//!
//! Zero `session.rng` draws — uses FNV-1a keyed local RNG streams over canonically sorted IDs,
//! and enforces sworn-sibling lethal exclusion (`1fc51d585`).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::{
    demographics::{DeathRequest, npc_death},
    memories::record_memory,
    tick_ctx::{NewsEntry, TickCtx},
};

use crate::agency::arcs::is_protected_sworn_sibling_pair;
use crate::agency::tier_cadence::promote_agent;
use crate::data_cache::enqueue_story_tie_op;

/// Summary metrics for co-location encounter resolution.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ColocationResult {
    /// Total encounters resolved.
    pub encounters: usize,
    /// Total duels resolved.
    pub duels: usize,
    /// Total lethal deaths committed.
    pub deaths: usize,
    /// Logged event IDs.
    pub event_ids: Vec<EventId>,
}

/// Resolves up to `max_encounters` co-located pairs across places in deterministic order.
pub fn resolve_colocations(
    db: &mut WorldDb,
    max_encounters: usize,
    ctx: &mut TickCtx,
) -> ColocationResult {
    let mut res = ColocationResult::default();
    if max_encounters == 0 {
        return res;
    }

    let mut place_ids: Vec<sim_core::PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    if !place_ids.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        place_ids.sort_by(|a, b| a.cmp_numeric(*b));
    }
    let mut occupants: Vec<PersonId> = Vec::with_capacity(32);

    for pl_id in place_ids {
        if res.encounters >= max_encounters {
            break;
        }
        let raw_occ = db.by_place(pl_id);
        if raw_occ.len() < 2 {
            continue;
        }
        let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_32_continue(h, b"coloc:");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(pl_id.as_u32()));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_i64_dec(h, i64::from(ctx.year));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(ctx.season));
        let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));
        if lrng.randf() >= 0.12 {
            continue;
        }
        occupants.clear();
        for &pid in raw_occ {
            if db
                .people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_beast && !p.is_player)
            {
                occupants.push(pid);
            }
        }
        if occupants.len() < 2 {
            continue;
        }
        if !occupants.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
            occupants.sort_by(|a, b| a.cmp_numeric(*b));
        }
        let idx_a = lrng.rand_bounded(occupants.len() as u32) as usize;
        let mut idx_b = lrng.rand_bounded(occupants.len() as u32) as usize;
        if idx_a == idx_b {
            idx_b = (idx_a + 1) % occupants.len();
        }
        let (a, b) = if occupants[idx_a].cmp_numeric(occupants[idx_b]).is_lt() {
            (occupants[idx_a], occupants[idx_b])
        } else {
            (occupants[idx_b], occupants[idx_a])
        };

        let protected_sworn = is_protected_sworn_sibling_pair(db, a, b);
        let roll = lrng.randf();
        let outcome = if roll < 0.08 && !protected_sworn {
            "lethal"
        } else if roll < 0.45 {
            "spar"
        } else if roll < 0.80 {
            "bond"
        } else {
            "neutral"
        };

        res.encounters += 1;
        let a_str = a.to_string();
        let b_str = b.to_string();
        match outcome {
            "lethal" => {
                res.duels += 1;
                let (pa_r, pb_r) = (
                    db.people.get(a).map_or(0, |p| p.realm_index),
                    db.people.get(b).map_or(0, |p| p.realm_index),
                );
                let diff = (pa_r - pb_r) as f64;
                let chance_a = sim_core::gmath::clamp_f64(0.5 + 0.18 * diff, 0.10, 0.90);
                let (winner, loser) = if f64::from(lrng.randf()) < chance_a {
                    (a, b)
                } else {
                    (b, a)
                };
                if npc_death(
                    db,
                    &DeathRequest {
                        person_id: loser,
                        year: ctx.year,
                        season: ctx.season,
                        cause: "coloc_duel",
                        cause_key: "coloc_duel",
                        killer: Some(winner),
                        heir: None,
                        next_player_id: None,
                    },
                )
                .is_ok()
                {
                    res.deaths += 1;
                    record_memory(
                        db,
                        winner,
                        json!({ "yr": ctx.year, "kind": "duel_win", "other_id": loser.to_string() }),
                    );
                    if pa_r != pb_r
                        && ((winner == a && pa_r < pb_r) || (winner == b && pb_r < pa_r))
                    {
                        promote_agent(db, winner, 1, ctx.abs_season, true);
                    }
                }
            }
            "spar" => {
                res.duels += 1;
                record_memory(
                    db,
                    a,
                    json!({ "yr": ctx.year, "kind": "friendly_spar", "other_id": b_str }),
                );
                record_memory(
                    db,
                    b,
                    json!({ "yr": ctx.year, "kind": "friendly_spar", "other_id": a_str }),
                );
            }
            "bond" => {
                enqueue_story_tie_op(db, "soft", a, b, 10, ctx.abs_season, "colocation_bond");
            }
            _ => {}
        }

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let a_name = db
                .people
                .get(a)
                .map_or_else(|| a_str.clone(), |p| p.name.clone());
            let b_name = db
                .people
                .get(b)
                .map_or_else(|| b_str.clone(), |p| p.name.clone());
            let place_name = db.places.get(pl_id).map_or("", |p| p.name.as_str());
            let (text_vi, text_en) = sim_rules::text::ProseComposer::compose_colocation(
                outcome, &a_name, &b_name, place_name, ctx.year,
            );
            let mut tp = sim_core::OrdMap::new();
            tp.insert("vi".to_owned(), Value::String(text_vi));
            tp.insert("en".to_owned(), Value::String(text_en.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some(if outcome == "lethal" || outcome == "spar" {
                        "coloc_duel".to_owned()
                    } else {
                        "npc_agency".to_owned()
                    }),
                    kind: Some(outcome.to_owned()),
                    text: text_en.clone(),
                    text_params: Some(tp),
                    news: Some(outcome == "lethal"),
                    people: vec![Value::String(a_str.clone()), Value::String(b_str.clone())],
                    data: Some(json!({
                        "a": a_str,
                        "b": b_str,
                        "lethal": outcome == "lethal",
                        "outcome": outcome,
                    })),
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            if outcome == "lethal" {
                ctx.news.push(NewsEntry {
                    category: "duel".to_owned(),
                    text_markup: text_en,
                    entity_ids: vec![a_str, b_str],
                });
            }
        }
    }

    res
}
