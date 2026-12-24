//! Requirement checks for all 36 `npc_interactions.json` verbs.

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{DataVal, InteractionVerbDef, PersonRecord};
use sim_rules::interaction_rules::{band_rank, shares_su_do_relation};
use sim_state::WorldDb;

use crate::interaction::dialogue_voice::npc_attitude_band;

/// Evaluates every authored requirement on `vdef`, returning a refusal code when unmet.
pub(super) fn check_requirements(
    db: &WorldDb,
    actor: &PersonRecord,
    npc: &PersonRecord,
    cur_att: i64,
    bond_ties: &[String],
    vdef: &InteractionVerbDef,
) -> Option<&'static str> {
    let cur_band = npc_attitude_band(cur_att);
    let vow_blocked = |p: &PersonRecord| {
        matches!(
            p.marital_status.as_deref(),
            Some("vowed" | "vowed_widow" | "solitary" | "married")
        )
    };
    for r in &vdef.requirements {
        let Some(rt) = r.get("type").and_then(DataVal::as_str) else {
            continue;
        };
        match rt {
            "met" => {
                if !npc.met_player.unwrap_or(false) {
                    return Some("not_met");
                }
            }
            "not_hostile" => {
                if cur_band == "hostile" {
                    return Some("hostile");
                }
            }
            "band_min" => {
                let want = r.get("band").and_then(DataVal::as_str).unwrap_or("neutral");
                if band_rank(cur_band) < band_rank(want) {
                    return Some("attitude_too_low");
                }
            }
            "band_max" => {
                let max_b = r.get("band").and_then(DataVal::as_str).unwrap_or("close");
                if band_rank(cur_band) > band_rank(max_b) {
                    return Some("attitude_too_high");
                }
            }
            "same_sect" => {
                let same = actor.sect_id.as_deref().is_some_and(|s| !s.is_empty())
                    && actor.sect_id == npc.sect_id;
                if !same {
                    return Some("not_same_sect");
                }
            }
            "npc_in_sect" => {
                if !npc.sect_id.as_deref().is_some_and(|s| !s.is_empty()) {
                    return Some("npc_not_in_sect");
                }
            }
            "player_loose" => {
                if actor.sect_id.as_deref().is_some_and(|s| !s.is_empty()) {
                    return Some("player_in_sect");
                }
            }
            "has_spare_items" => {
                if db.items_by_owner(&npc.id).is_empty() {
                    return Some("no_spare_items");
                }
            }
            "neither_has_dao_lu" => {
                if actor.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || npc.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || vow_blocked(actor)
                    || vow_blocked(npc)
                    || bond_ties.iter().any(|t| t == "dao_lu")
                {
                    return Some("already_has_dao_lu");
                }
            }
            "romance_eligible" | "dual_cultivation_eligible" => {
                if actor.is_beast || npc.is_beast || vow_blocked(actor) || vow_blocked(npc) {
                    return Some("ineligible_pair");
                }
                if shares_su_do_relation(&actor.id, actor, &npc.id, npc, false, None, None) {
                    return Some("su_do_exclusion");
                }
            }
            "realm_above_player" => {
                if npc.realm_index <= actor.realm_index {
                    return Some("realm_too_low");
                }
            }
            "realm_below_player" => {
                if npc.realm_index >= actor.realm_index {
                    return Some("realm_too_high");
                }
            }
            "realm_at_most_player" => {
                if npc.realm_index > actor.realm_index {
                    return Some("realm_too_high");
                }
            }
            "ties_enabled" => {
                let enabled = db
                    .world
                    .w_meta
                    .as_ref()
                    .and_then(|m| m.get("ties_enabled"))
                    .and_then(Value::as_bool)
                    .unwrap_or(true);
                if !enabled {
                    return Some("ties_disabled");
                }
            }
            "target_no_living_master" => {
                if npc
                    .master_id
                    .as_deref()
                    .and_then(|mid| mid.parse::<PersonId>().ok())
                    .and_then(|pid| db.people.get(pid))
                    .is_some_and(|m| m.alive)
                {
                    return Some("has_living_master");
                }
            }
            "notable_either" => {
                let (Ok(ap), Ok(np)) = (actor.id.parse::<PersonId>(), npc.id.parse::<PersonId>())
                else {
                    return Some("person_not_found");
                };
                if !sim_world::ties::notable(db, ap) && !sim_world::ties::notable(db, np) {
                    return Some("not_notable");
                }
            }
            "has_known_other" => {
                let has_other = actor.id.parse::<PersonId>().ok().is_some_and(|ap| {
                    db.ties_by_person(ap).len() > usize::from(!bond_ties.is_empty())
                });
                if !has_other {
                    return Some("no_known_other");
                }
            }
            "can_teach" => {
                if npc.techniques.is_empty() && npc.realm_index <= actor.realm_index {
                    return Some("cannot_teach");
                }
            }
            "has_open_obligation" => {
                let has_debt = actor
                    .id
                    .parse::<PersonId>()
                    .ok()
                    .zip(npc.id.parse::<PersonId>().ok())
                    .and_then(|(a, b)| db.tie_by_pair(a, b))
                    .and_then(|tid| db.ties.get(tid))
                    .and_then(|t| t.debt.as_ref())
                    .is_some();
                if !has_debt {
                    return Some("no_open_obligation");
                }
            }
            "settled_place" => {
                let settled = actor
                    .location_id
                    .as_deref()
                    .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                    .and_then(|pl| db.places.get(pl))
                    .is_some_and(|pl| {
                        matches!(
                            pl.kind.as_deref().or(pl.place_type.as_deref()),
                            Some(
                                "city"
                                    | "town"
                                    | "market"
                                    | "sect_hall"
                                    | "great_seat"
                                    | "minor_seat"
                                    | "thanh"
                                    | "tran"
                                    | "phuong_thi"
                            )
                        )
                    });
                if !settled {
                    return Some("not_settled_place");
                }
            }
            "player_has_giftable" => {
                let has_stones = actor
                    .id
                    .parse::<PersonId>()
                    .ok()
                    .is_some_and(|ap| db.ledger.person_balance(ap) >= 1.0);
                let has_items = !db.items_by_owner(&actor.id).is_empty();
                if !has_stones && !has_items {
                    return Some("no_giftable");
                }
            }
            _ => return Some("requirement_unmet"),
        }
    }
    None
}
