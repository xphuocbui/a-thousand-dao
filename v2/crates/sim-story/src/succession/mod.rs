//! Continue-mode heir succession rules matching v1 `KarmicRules` & `session_succession.gd`.
//!
//! Enforces Karma affordability & spend (`[0, 1, 3, 6, 10]`), eligible heir filtering
//! (living children and disciples only; never beasts, dead actors, killer, or arbitrary NPCs),
//! `50%` estate tax + realm purse caps (`[200, 1200, 10000, 80000, 300000]`),
//! heirloom (`3`) & misc (`5`) item caps with breakthrough/planted/tier exclusions,
//! and conserved excess tax transfer via `MoneyLedger`.

mod abode;
mod estate;

pub use abode::{inherit_abode, settle_abode_reattune};
pub use estate::{
    EstateSettlement, settle_heir_estate, settle_heir_estate_ex, try_settle_heir_estate_ex,
    try_settle_heir_estate_with_priorities,
};

use serde_json::Value;
use sim_core::PersonId;
use sim_state::WorldDb;
use sim_world::ties::families::children_of;

/// Default Karma cost indexed by heir `realm_index` (`karmic_rules.gd:182`).
pub const DEFAULT_HEIR_KARMA_COSTS: [i64; 5] = [0, 1, 3, 6, 10];
/// Default Karma awarded by highest realm reached (`karmic_rules.gd:49`).
pub const DEFAULT_REALM_KARMA: [i64; 5] = [0, 1, 2, 4, 6];
/// Default discoveries required per discovery Karma point (`assets/data/meta_codex.json`: `6`).
pub const DEFAULT_KNOWN_PER_KARMA: i64 = 6;
/// Bonus Karma awarded for ascending in non-tainted `thien_dinh` Continue mode (`session_succession.gd:11,364`).
pub const ASCENSION_KARMA_BONUS: i64 = 25;
/// Default estate tax rate (`0.50`, `session_succession.gd:1451`).
pub const DEFAULT_ESTATE_TAX_RATE: f64 = 0.50;
/// Default heir purse cap indexed by heir `realm_index` (`session_succession.gd:1452`).
pub const DEFAULT_HEIR_PURSE_CAPS: [f64; 5] = [200.0, 1_200.0, 10_000.0, 80_000.0, 300_000.0];
/// Maximum heirloom items transferred (`session_succession.gd:1453`).
pub const DEFAULT_HEIRLOOM_MAX: usize = 3;
/// Maximum misc items transferred (`session_succession.gd:1454`).
pub const DEFAULT_MISC_ITEM_CAP: usize = 5;

/// Inputs for [`compute_death_karma`] mirroring v1 `KarmicRules.karma_earned` (`R2-06 P0-C`).
#[derive(Debug, Clone, Copy)]
pub struct DeathKarmaRequest<'a> {
    /// Playthrough mode (`"continue"` earns Karma; `"one_life"`/`"sandbox"` earn `0`).
    pub playthrough_mode: &'a str,
    /// Birth mode (`"thien_dinh"` required for Karma).
    pub birth_mode: &'a str,
    /// True when cheated, sandbox, or observer mode tainted the life.
    pub tainted: bool,
    /// Highest realm index attained during this life.
    pub r_max: i64,
    /// True when continuing as an heir (prevents re-farming starting realm Karma).
    pub is_heir_life: bool,
    /// Realm index the heir started at.
    pub start_realm: i64,
    /// New codex/world discoveries made this life.
    pub k_new: i64,
    /// Discoveries required per discovery Karma point (`meta_codex.json` default `6`).
    pub known_per_karma: i64,
    /// True when the life ended by ascension.
    pub ascended: bool,
    /// Additional fresh-achievement Karma credited for Gen 2+ lives.
    pub fresh_bonus: i64,
}

/// Computes Karma earned at death/ascension (accepting `"continue"` and `"mortal"` modes per `RC04-P0-09`).
#[must_use]
pub fn compute_death_karma(req: &DeathKarmaRequest<'_>) -> i64 {
    if !matches!(req.playthrough_mode, "continue" | "mortal")
        || req.birth_mode != "thien_dinh"
        || req.tainted
    {
        return 0;
    }
    let realm_part = if req.is_heir_life && req.r_max <= req.start_realm {
        0
    } else {
        DEFAULT_REALM_KARMA[req.r_max.clamp(0, 4) as usize]
    };
    let per = if req.known_per_karma > 0 {
        req.known_per_karma
    } else {
        DEFAULT_KNOWN_PER_KARMA
    };
    let discovery_part = req.k_new.max(0) / per;
    let asc_part = if req.ascended {
        ASCENSION_KARMA_BONUS
    } else {
        0
    };
    (realm_part + discovery_part + asc_part + req.fresh_bonus.max(0)).max(0)
}

/// Returns the Karma cost to continue as an heir of `realm_index`.
#[must_use]
pub fn heir_karma_cost(realm_index: i64) -> i64 {
    DEFAULT_HEIR_KARMA_COSTS[realm_index.clamp(0, 4) as usize]
}

/// Returns the purse cap for an heir of `realm_index`.
#[must_use]
pub fn heir_purse_cap(realm_index: i64) -> f64 {
    DEFAULT_HEIR_PURSE_CAPS[realm_index.clamp(0, 4) as usize]
}

/// Returns `true` when `candidate` is an eligible living heir of `dead_id`
/// (children and disciples only, including `past_su_do` cleared by `S8b_ties` death cleanup — `RC04-P0-10`).
#[must_use]
pub fn is_eligible_heir(
    db: &WorldDb,
    dead_id: PersonId,
    candidate: PersonId,
    known_killer: Option<PersonId>,
) -> bool {
    is_eligible_heir_with_disciples(db, dead_id, candidate, known_killer, &[])
}

/// Extended heir eligibility check accepting `pre_death_disciples` captured prior to `S8b_ties` cleanup.
#[must_use]
pub fn is_eligible_heir_with_disciples(
    db: &WorldDb,
    dead_id: PersonId,
    candidate: PersonId,
    known_killer: Option<PersonId>,
    pre_death_disciples: &[PersonId],
) -> bool {
    if candidate == dead_id || known_killer == Some(candidate) {
        return false;
    }
    let Some(cand) = db.people.get(candidate) else {
        return false;
    };
    if !cand.alive || cand.is_beast {
        return false;
    }
    if pre_death_disciples.contains(&candidate) {
        return true;
    }
    let dead_str = dead_id.to_string();
    if children_of(db, dead_id).contains(&candidate) {
        return true;
    }
    if cand.parent_id.as_deref() == Some(dead_str.as_str())
        || cand.master_id.as_deref() == Some(dead_str.as_str())
    {
        return true;
    }
    if cand.past_su_do.iter().any(|e| match e {
        Value::String(s) => s == dead_str.as_str(),
        Value::Object(m) => {
            let matches_id = ["master_id", "id", "other_id"]
                .iter()
                .any(|k| m.get(*k).and_then(Value::as_str) == Some(dead_str.as_str()));
            matches_id
                && !matches!(
                    m.get("reason").and_then(Value::as_str).unwrap_or(""),
                    "betrayed" | "expelled" | "parted" | "severed"
                )
        }
        _ => false,
    }) {
        return true;
    }
    if let Some(tid) = db.tie_by_pair(dead_id, candidate)
        && let Some(tie) = db.ties.get(tid)
        && let Some(pin) = tie.pin.as_ref().and_then(Value::as_object)
        && pin.get("su_do").and_then(Value::as_str) == Some(dead_str.as_str())
    {
        return true;
    }
    false
}

/// Lists all eligible living heirs of `dead_id` sorted deterministically (children and disciples).
#[must_use]
pub fn list_eligible_heirs(
    db: &WorldDb,
    dead_id: PersonId,
    known_killer: Option<PersonId>,
) -> Vec<PersonId> {
    let mut cands: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| is_eligible_heir(db, dead_id, pid, known_killer))
        .collect();
    let dead_kids = children_of(db, dead_id);
    cands.sort_by(|&a, &b| {
        let a_kid = dead_kids.contains(&a);
        let b_kid = dead_kids.contains(&b);
        b_kid
            .cmp(&a_kid)
            .then_with(|| {
                let a_age = db.people.get(a).map_or(0.0, |p| p.age);
                let b_age = db.people.get(b).map_or(0.0, |p| p.age);
                b_age.total_cmp(&a_age)
            })
            .then_with(|| a.cmp_numeric(b))
    });
    cands
}
