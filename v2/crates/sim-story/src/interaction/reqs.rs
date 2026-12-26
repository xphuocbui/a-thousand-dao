//! Requirement checks for all 36 `npc_interactions.json` verbs.

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{DataVal, InteractionVerbDef, PersonRecord};
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation, try_band_rank};
use sim_state::WorldDb;
use sim_world::ties::families::children_of;

use crate::cast_life::marriages::{
    has_living_dao_lu_tie, has_pending_dao_lu_or_ket_nghia, is_high_rank_or_celibate_blocked,
    master_id_of,
};
use crate::interaction::dialogue_voice::npc_attitude_band;

pub(super) use crate::quests::stage_items::is_item_protected_or_bound;

/// Computes effective item rarity from `rarity`, `tier`, or item catalogue (`items_artifacts`,
/// `items_treasures`, `items_cong_phap`, etc.) so `None` rarity items are not dropped (`RC04-P2-12`).
pub(super) fn effective_item_rarity(it: &sim_data::ItemRecord) -> i64 {
    if let Some(r) = it.rarity.filter(|&r| r > 0) {
        return r;
    }
    if let Some(t) = it.tier.filter(|&t| t > 0) {
        return t;
    }
    if let Some(cached) = crate::data_cache::get_cached_story_data() {
        let tpl = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| it.template.as_ref().and_then(Value::as_str))
            .unwrap_or("");
        if !tpl.is_empty() {
            if let Some(cp) = cached.facts.rules.items_cong_phap.templates.get_by_key(tpl) {
                return i64::from(cp.tier.max(1));
            }
            if let Some(tr) = cached.facts.rules.items_treasures.get_by_key(tpl) {
                return i64::from(tr.rarity.max(1));
            }
        }
    }
    1
}

const CELIBATE_ELDER_RANKS: [&str; 8] = [
    "tong_chu",
    "truong_lao",
    "thai_thuong",
    "retired_head",
    "pho_tong",
    "pho_tong_chu",
    "khach_khanh",
    "sect_head",
];

/// Player-side celibacy check (`sect.marriage_policy` only, never high-rank or elderly visage)
/// keeping `cast_life/marriages.rs` exports frozen (`IC-M2-14`, `RC6-04-P1-24`).
fn is_celibate_only_blocked(db: &WorldDb, p: &PersonRecord) -> bool {
    if p.romance_open == Some(true) {
        return false;
    }
    let Some(sid) = p.parsed_sect_id() else {
        return false;
    };
    let Some(sect) = db.sects.get(sid) else {
        return false;
    };
    let policy = sect
        .marriage_policy
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or("open")
        .trim()
        .to_ascii_lowercase();
    if matches!(
        policy.as_str(),
        "celibate_strict" | "celibate" | "forbidden"
    ) {
        return true;
    }
    if policy == "celibate_elders" {
        let rk = p
            .sect_rank
            .as_deref()
            .unwrap_or("")
            .trim()
            .to_ascii_lowercase();
        let auth_rk = p
            .authored_rank
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| p.extras.get("authored_rank").and_then(Value::as_str))
            .unwrap_or("")
            .trim()
            .to_ascii_lowercase();
        return CELIBATE_ELDER_RANKS.contains(&rk.as_str())
            || CELIBATE_ELDER_RANKS.contains(&auth_rk.as_str());
    }
    false
}

/// Enforces `trait_hook` / `source_trait` / `side` gating for all 19 trait-locked verbs
/// (`RC04-P0-07`, `RC6-04-P1-27`). Checks `vdef.source_trait` directly before consulting cache.
pub(super) fn check_trait_side(
    actor: &PersonRecord,
    npc: &PersonRecord,
    vdef: &InteractionVerbDef,
) -> bool {
    if vdef.trait_hook.is_empty() && vdef.source_trait.is_empty() {
        return true;
    }
    let cached = crate::data_cache::get_cached_story_data();
    let hook_verb = if vdef.trait_hook.starts_with("verb:") {
        vdef.trait_hook.clone()
    } else {
        format!("verb:{}", vdef.trait_hook)
    };
    let hook_id = format!("verb:{}", vdef.id);
    let person_opens = |p: &PersonRecord| {
        crate::story_facts::held_trait_ids(p).iter().any(|tid| {
            if !vdef.source_trait.is_empty() && tid == &vdef.source_trait {
                return true;
            }
            cached.as_deref().is_some_and(|c| {
                c.facts.rules.traits.get_by_key(tid).is_some_and(|td| {
                    td.opens
                        .iter()
                        .any(|o| o == &hook_verb || o == &hook_id || o == &vdef.trait_hook)
                })
            })
        })
    };
    match vdef.side.trim() {
        "other" => person_opens(npc),
        "either" => person_opens(actor) || person_opens(npc),
        _ => person_opens(actor),
    }
}

/// Evaluates every authored requirement on `vdef`, returning a refusal code when unmet.
pub(super) fn check_requirements(
    db: &WorldDb,
    actor: &PersonRecord,
    npc: &PersonRecord,
    cur_att: i64,
    bond_ties: &[String],
    vdef: &InteractionVerbDef,
    abs_season: i64,
) -> Option<&'static str> {
    let cur_band = npc_attitude_band(cur_att);
    let actor_pid = actor.id.parse::<PersonId>().ok();
    let npc_pid = npc.id.parse::<PersonId>().ok();
    let are_spouses = actor.spouse_id.as_deref() == Some(npc.id.as_str())
        || npc.spouse_id.as_deref() == Some(actor.id.as_str())
        || bond_ties.iter().any(|t| t == "dao_lu");
    let vow_only_blocked = |p: &PersonRecord| {
        matches!(
            p.marital_status.as_deref(),
            Some("vowed" | "vowed_widow" | "solitary")
        )
    };
    let vow_blocked = |p: &PersonRecord, allow_married: bool| {
        vow_only_blocked(p) || (!allow_married && p.marital_status.as_deref() == Some("married"))
    };
    let is_kin_pair = || {
        let a_kids: Vec<String> = actor_pid
            .map(|id| {
                children_of(db, id)
                    .into_iter()
                    .map(|k| k.to_string())
                    .collect()
            })
            .unwrap_or_default();
        let b_kids: Vec<String> = npc_pid
            .map(|id| {
                children_of(db, id)
                    .into_iter()
                    .map(|k| k.to_string())
                    .collect()
            })
            .unwrap_or_default();
        shares_kin_relation(
            &actor.id,
            actor,
            &npc.id,
            npc,
            bond_ties.iter().any(|t| t == "kin"),
            &a_kids,
            &b_kids,
        )
    };
    let is_su_do_pair = || {
        let a_master = actor_pid.and_then(|id| master_id_of(db, id));
        let b_master = npc_pid.and_then(|id| master_id_of(db, id));
        shares_su_do_relation(
            &actor.id,
            actor,
            &npc.id,
            npc,
            bond_ties.iter().any(|t| t == "su_do"),
            a_master.as_deref(),
            b_master.as_deref(),
        )
    };
    let is_sworn_pair = || bond_ties.iter().any(|t| t == "ket_nghia");

    // Enforce mutual exclusions for `brotherhood`, `disciple`, and `take_disciple` even when JSON omits them.
    if vdef.id == "brotherhood" {
        if are_spouses {
            return Some("dao_lu_exclusion");
        }
        if is_kin_pair() {
            return Some("kin_exclusion");
        }
        if is_su_do_pair() {
            return Some("su_do_exclusion");
        }
    } else if matches!(vdef.id.as_str(), "disciple" | "take_disciple") {
        if are_spouses {
            return Some("dao_lu_exclusion");
        }
        if is_kin_pair() {
            return Some("kin_exclusion");
        }
        if is_sworn_pair() {
            return Some("sworn_exclusion");
        }
    }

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
                if !matches!(
                    (try_band_rank(cur_band), try_band_rank(want)),
                    (Some(c), Some(w)) if c >= w
                ) {
                    return Some("attitude_too_low");
                }
            }
            "band_max" => {
                let max_b = r.get("band").and_then(DataVal::as_str).unwrap_or("close");
                if !matches!(
                    (try_band_rank(cur_band), try_band_rank(max_b)),
                    (Some(c), Some(m)) if c <= m
                ) {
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
                let a_dl = actor_pid.is_some_and(|id| has_living_dao_lu_tie(db, id));
                let n_dl = npc_pid.is_some_and(|id| has_living_dao_lu_tie(db, id));
                let pending_dao_lu = !is_sworn_pair()
                    && actor_pid
                        .zip(npc_pid)
                        .is_some_and(|(a, b)| has_pending_dao_lu_or_ket_nghia(db, a, b));
                let facts = crate::data_cache::story_data();
                if actor.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || npc.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                    || a_dl
                    || n_dl
                    || pending_dao_lu
                    || vow_blocked(actor, false)
                    || vow_blocked(npc, false)
                    || bond_ties.iter().any(|t| t == "dao_lu")
                {
                    return Some("already_has_dao_lu");
                }
                if actor.age < 18.0 || npc.age < 18.0 {
                    return Some("underage");
                }
                if crate::story_facts::is_elderly_visage(&facts.facts, npc) {
                    return Some("elderly_visage");
                }
                if is_celibate_only_blocked(db, actor) || is_high_rank_or_celibate_blocked(db, npc)
                {
                    return Some("celibate_policy");
                }
                if is_kin_pair() {
                    return Some("kin_exclusion");
                }
                if is_su_do_pair() {
                    return Some("su_do_exclusion");
                }
                if is_sworn_pair() {
                    return Some("sworn_exclusion");
                }
            }
            "romance_eligible" | "dual_cultivation_eligible" => {
                let facts = crate::data_cache::story_data();
                // Check living spouse / married status BEFORE vow_blocked so non-spouse
                // `dao_lu`, `charm`, and `propose_dual_cultivation` return `"already_has_dao_lu"` (`RC6-04-P1-24`).
                if rt == "romance_eligible"
                    && matches!(vdef.id.as_str(), "charm" | "dao_lu")
                    && are_spouses
                {
                    return Some("already_has_dao_lu");
                }
                if !are_spouses
                    && (rt == "dual_cultivation_eligible"
                        || (rt == "romance_eligible"
                            && matches!(vdef.id.as_str(), "dao_lu" | "charm")))
                    && (actor.marital_status.as_deref() == Some("married")
                        || npc.marital_status.as_deref() == Some("married")
                        || actor.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                        || npc.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                        || actor_pid.is_some_and(|id| has_living_dao_lu_tie(db, id))
                        || npc_pid.is_some_and(|id| has_living_dao_lu_tie(db, id)))
                {
                    return Some("already_has_dao_lu");
                }
                // `romance_open == Some(true)` is an opt-in override for celibate/high-rank NPCs (RC04-P0-13).
                // Check celibacy-only on `actor`, and high-rank/celibacy + elderly visage on `npc` only (`RC6-04-P1-24`).
                if actor.is_beast
                    || npc.is_beast
                    || actor.age < 18.0
                    || npc.age < 18.0
                    || vow_only_blocked(actor)
                    || vow_only_blocked(npc)
                    || (!are_spouses
                        && (is_celibate_only_blocked(db, actor)
                            || is_high_rank_or_celibate_blocked(db, npc)))
                {
                    return Some("ineligible_pair");
                }
                if !are_spouses && crate::story_facts::is_elderly_visage(&facts.facts, npc) {
                    return Some("elderly_visage");
                }
                if is_kin_pair() {
                    return Some("kin_exclusion");
                }
                if is_su_do_pair() {
                    return Some("su_do_exclusion");
                }
                if rt == "dual_cultivation_eligible" {
                    let need_b = if are_spouses { "friendly" } else { "close" };
                    if !matches!(
                        (try_band_rank(cur_band), try_band_rank(need_b)),
                        (Some(c), Some(n)) if c >= n
                    ) {
                        return Some("attitude_too_low");
                    }
                }
                let check_parity = !(rt == "dual_cultivation_eligible" && are_spouses);
                if check_parity
                    && (npc.realm_index >= 2 || npc.age >= 150.0)
                    && (actor.realm_index - npc.realm_index).abs() > 1
                    && !(npc.romance_open == Some(true)
                        && actor.realm_index >= 2
                        && npc.realm_index >= 2)
                {
                    return Some("realm_parity");
                }
                if rt == "romance_eligible"
                    && vdef.id == "dao_lu"
                    && !crate::events::materialize::dao_lu_attainable_ok(db, actor, npc)
                {
                    return Some("sect_restricted_attitude");
                }
                if rt == "dual_cultivation_eligible" && !are_spouses {
                    // Check TARGET (`npc`) sect marriage_policy per v1 `interaction_rules.gd:849` (RC04-P0-13).
                    let dual_sect = npc
                        .parsed_sect_id()
                        .and_then(|sid| db.sects.get(sid))
                        .is_some_and(|s| {
                            s.marriage_policy.as_ref().and_then(Value::as_str)
                                == Some("dual_cultivation")
                        });
                    let mutual_trait = {
                        let a_tr = crate::story_facts::held_trait_ids(actor);
                        let n_tr = crate::story_facts::held_trait_ids(npc);
                        a_tr.iter().any(|t| t == "dual_cultivator")
                            && n_tr.iter().any(|t| t == "dual_cultivator")
                    };
                    if !dual_sect && !mutual_trait {
                        return Some("dual_cultivation_locked");
                    }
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
                let direct_living = npc
                    .master_id
                    .as_deref()
                    .and_then(|mid| mid.parse::<PersonId>().ok())
                    .and_then(|pid| db.people.get(pid))
                    .is_some_and(|m| m.alive);
                let tie_living = npc_pid
                    .and_then(|np| master_id_of(db, np))
                    .and_then(|mid| mid.parse::<PersonId>().ok())
                    .and_then(|pid| db.people.get(pid))
                    .is_some_and(|m| m.alive);
                if direct_living || tie_living {
                    return Some("has_living_master");
                }
            }
            "notable_either" => {
                let (Some(ap), Some(np)) = (actor_pid, npc_pid) else {
                    return Some("person_not_found");
                };
                if !sim_world::ties::notable(db, ap) && !sim_world::ties::notable(db, np) {
                    return Some("not_notable");
                }
            }
            "has_known_other" => {
                let has_other = actor_pid.is_some_and(|ap| {
                    db.ties_by_person(ap).iter().any(|&tid| {
                        db.ties
                            .get(tid)
                            .and_then(|t| sim_world::ties::ties_ops::other_endpoint(t, ap))
                            .is_some_and(|oid| Some(oid) != npc_pid)
                    })
                });
                if !has_other {
                    return Some("no_known_other");
                }
            }
            "can_teach" => {
                if npc.realm_index < actor.realm_index
                    || (npc.realm_index == actor.realm_index
                        && crate::interaction::verb_effects::teachable_manuals(actor, npc)
                            .is_empty())
                {
                    return Some("cannot_teach");
                }
            }
            "has_open_obligation" => {
                // Strictly check debt direction + non-decayed strength OR sworn `favour` OR open/overdue `w_loans`.
                let tie_cfg = sim_world::ties::TiesConfig::default();
                let tie_opt = actor_pid
                    .zip(npc_pid)
                    .and_then(|(a, b)| db.tie_by_pair(a, b))
                    .and_then(|tid| db.ties.get(tid));
                let tie_owed = tie_opt.is_some_and(|t| {
                    let debt_ok = t.debt.as_ref().is_some_and(|d| {
                        let debtor = d.get("debtor").and_then(Value::as_str).unwrap_or("");
                        !debtor.is_empty()
                            && debtor == actor.id
                            && sim_world::ties::debt_s(&tie_cfg, t, abs_season) > 0
                    });
                    let favour_ok = t
                        .pin
                        .as_ref()
                        .and_then(Value::as_object)
                        .and_then(|p| p.get("favour"))
                        .and_then(Value::as_str)
                        .is_some_and(|f| f == actor.id)
                        || t.favour
                            .as_ref()
                            .and_then(Value::as_str)
                            .is_some_and(|f| f == actor.id);
                    debt_ok || favour_ok
                });
                let loan_owed = db
                    .world
                    .extras
                    .get("w_loans")
                    .and_then(|m| m.get("items"))
                    .and_then(Value::as_array)
                    .is_some_and(|items| {
                        items.iter().any(|l| {
                            let st = l.get("status").and_then(Value::as_str).unwrap_or("");
                            let deb = l
                                .get("debtor_id")
                                .or_else(|| l.get("borrower_id"))
                                .and_then(Value::as_str)
                                .unwrap_or("");
                            let len = l.get("lender_id").and_then(Value::as_str).unwrap_or("");
                            matches!(st, "open" | "overdue") && deb == actor.id && len == npc.id
                        })
                    });
                if !tie_owed && !loan_owed {
                    return Some("no_open_obligation");
                }
            }
            "settled_place" => {
                let settled = actor
                    .location_id
                    .as_deref()
                    .and_then(crate::data_cache::parse_place_id_any)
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
                let min_rarity = r
                    .get("rarity_min")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(if vdef.id == "trade_curio" { 2 } else { 0 });
                // For `trade_curio`, allow natal items through requirement check so `trade_curio_debt`
                // prevalidation can enforce `"natal_confirm_required"` vs `"confirm:<id>"` (`RC6-04-P1-42`).
                let check_natal = vdef.id != "trade_curio";
                let has_curio = db.items_by_owner(&actor.id).iter().any(|&iid| {
                    db.items.get(iid).is_some_and(|it| {
                        !is_item_protected_or_bound(Some(actor), it, check_natal)
                            && effective_item_rarity(it) >= min_rarity
                    })
                });
                if min_rarity >= 2 || vdef.id == "trade_curio" {
                    if !has_curio {
                        return Some("no_curio");
                    }
                } else {
                    let has_stones =
                        actor_pid.is_some_and(|ap| db.ledger.person_balance(ap) >= 1.0);
                    if !has_stones && !has_curio {
                        return Some("no_giftable");
                    }
                }
            }
            _ => return Some("requirement_unmet"),
        }
    }
    None
}
