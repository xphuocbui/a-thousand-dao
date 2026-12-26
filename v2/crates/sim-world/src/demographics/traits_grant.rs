//! Shared typed `npc_traits.gained` helpers for bereavement (`S2`/`npc_death`) and duels (`S5`).
//!
//! Mirrors `src/gameplay/traits/npc_traits.gd:1776-1840` and
//! `world_ticker_demographics.gd:345-390` (`RC3B-P2-06`, `RC3B-P3-07`).

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{GainedTraitRecord, NpcTraitsRecord, PersonRecord};
use sim_state::WorldDb;

/// Default gained-trait expiry duration in seasons (`10` years = `40` seasons).
pub const DEFAULT_GAINED_FADE_SEASONS: i64 = 40;
const MAX_GAINED_SLOTS: usize = 2;

fn gained_trait_grade(id: &str) -> u8 {
    match id {
        "grieving" | "enlightened" | "scarred" | "triumphant" => 2,
        _ => 1,
    }
}

fn opposed_gained_trait(id: &str) -> Option<&'static str> {
    match id {
        "renowned" => Some("disgraced"),
        "disgraced" => Some("renowned"),
        _ => None,
    }
}

/// Grants or refreshes a timed gained trait in `p.npc_traits.gained`, honoring the 2-slot cap,
/// opposed-trait replacement, and `grieving` non-eviction (`npc_traits.gd:1776-1840`).
pub(crate) fn grant_gained_trait(
    p: &mut PersonRecord,
    id: &str,
    target: &str,
    abs_season: i64,
    fade_seasons: i64,
) -> bool {
    if id.is_empty() {
        return false;
    }
    let nt = p.npc_traits.get_or_insert_with(NpcTraitsRecord::default);
    let new_exp = if fade_seasons <= 0 {
        -1
    } else {
        abs_season.saturating_add(fade_seasons)
    };
    if let Some(existing) = nt.gained.iter_mut().find(|g| g.id == id) {
        if existing.expires >= 0 {
            existing.expires = if new_exp < 0 {
                -1
            } else {
                existing.expires.max(new_exp)
            };
        }
        if !target.is_empty() {
            existing.target = target.to_owned();
        }
        return true;
    }
    // Prune already-expired gained traits before evaluating slot limits.
    nt.gained
        .retain(|g| g.expires < 0 || g.expires > abs_season);

    let incoming_grade = gained_trait_grade(id);
    if let Some(opp) = opposed_gained_trait(id)
        && let Some(pos) = nt.gained.iter().position(|g| {
            g.id == opp
                && !(g.authored && g.expires < 0)
                && incoming_grade >= gained_trait_grade(&g.id)
        })
    {
        nt.gained.remove(pos);
    }

    if nt.gained.len() >= MAX_GAINED_SLOTS {
        // Match `npc_traits.gd`: `grieving` never evicts live non-grieving gained traits.
        if id == "grieving" {
            return false;
        }
        let victim_idx = nt
            .gained
            .iter()
            .enumerate()
            .filter(|(_, g)| {
                !g.authored && g.expires >= 0 && gained_trait_grade(&g.id) <= incoming_grade
            })
            .min_by_key(|(_, g)| g.expires)
            .map(|(i, _)| i);
        let Some(idx) = victim_idx else {
            return false;
        };
        nt.gained.remove(idx);
    }

    nt.gained.push(GainedTraitRecord {
        id: id.to_owned(),
        expires: new_exp,
        target: target.to_owned(),
        authored: false,
    });
    true
}

/// Applies timed bereavement traits (`"grieving"` and violent-kill `"grudge"`) onto living
/// non-player close pinned ties (`dao_lu`, `su_do`, `kin`, `ket_nghia`) of `dead_id`
/// (`world_ticker_demographics.gd:345-390`, `RC3B-P2-06`).
pub(crate) fn apply_bereavement_traits(
    db: &mut WorldDb,
    dead_id: PersonId,
    killer: Option<PersonId>,
    cause_key: &str,
    abs_season: i64,
) {
    let mut survivors: Vec<PersonId> = Vec::new();
    for &tid in db.ties_by_person(dead_id) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let is_close = rec
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                pin.contains_key("dao_lu")
                    || pin.contains_key("su_do")
                    || pin.contains_key("kin")
                    || pin.contains_key("ket_nghia")
            });
        if !is_close {
            continue;
        }
        if let Some(other) = crate::ties::ties_ops::other_endpoint(rec, dead_id)
            && db
                .people
                .get(other)
                .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
            && !survivors.contains(&other)
        {
            survivors.push(other);
        }
    }
    survivors.sort_by(|a, b| a.cmp_numeric(*b));
    let violent = matches!(cause_key, "duel" | "murder" | "combat");
    let killer_str = killer.map(|k| k.to_string()).unwrap_or_default();
    for spid in survivors {
        let Some(p) = db.people.get_mut(spid) else {
            continue;
        };
        if violent
            && let Some(k) = killer
            && spid != k
        {
            let _ = grant_gained_trait(
                p,
                "grudge",
                &killer_str,
                abs_season,
                DEFAULT_GAINED_FADE_SEASONS,
            );
        }
        let _ = grant_gained_trait(p, "grieving", "", abs_season, DEFAULT_GAINED_FADE_SEASONS);
    }
}
