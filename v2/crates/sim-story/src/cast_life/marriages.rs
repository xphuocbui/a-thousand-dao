//! Procedural annual marriages (`S8_marriages`).
//!
//! Strictly skips Year `1200` Season `0` worldgen ticks (`world_ticker.gd:1549`) so
//! initial worldgen marriages are never duplicated.

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::{
    tick_ctx::{NewsEntry, TickCtx},
    ties::enqueue_tie_op,
};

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
        // Never marry sworn siblings (`ket_nghia`) or existing tie blocks.
        let blocked_sworn = db
            .tie_by_pair(a, b)
            .and_then(|tid| db.ties.get(tid))
            .and_then(|t| t.pin.as_ref())
            .and_then(Value::as_object)
            .is_some_and(|pin| pin.contains_key("ket_nghia") || pin.contains_key("dao_lu"));
        if blocked_sworn {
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
        enqueue_tie_op(
            db,
            "pin_dao_lu",
            a,
            b,
            json!({ "pk": "dao_lu", "season": ctx.abs_season }),
        );
        used.insert(a, ());
        used.insert(b, ());
        res.pairs.push((a, b));

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let text = match (sim_core::fnv1a_32_str(&format!("mar:{}:{a_str}:{b_str}", ctx.year))
                as usize)
                % 6
            {
                0 => format!(
                    "{a_name} and {b_name} bound their Dao vows in {}.",
                    ctx.year
                ),
                1 => format!("{a_name} shared jade cups to wed {b_name} ({}).", ctx.year),
                2 => format!("{b_name} pledged lifelong Dao companionship to {a_name}."),
                3 => format!(
                    "{a_name} welcomed {b_name} beneath red silk in {}.",
                    ctx.year
                ),
                4 => format!(
                    "{b_name}'s lineage joined {a_name}'s house during {}.",
                    ctx.year
                ),
                _ => format!(
                    "{a_name} lit marriage lanterns beside {b_name} ({}).",
                    ctx.year
                ),
            };
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("marriage".to_owned()),
                    text: text.clone(),
                    news: Some(false),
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
