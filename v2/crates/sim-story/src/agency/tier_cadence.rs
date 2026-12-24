//! Formula A FNV-1a cadence phase and Formula E/I derived/sticky tiers with 80-season soft demotion.

use serde_json::{Map, Value};
use sim_core::{PersonId, fnv1a_32_str, gmath, rng::fnv1a_32_continue};
use sim_data::PersonRecord;
use sim_state::WorldDb;

/// Agent lifecycle state: idle cultivating.
pub const STATE_IDLE: &str = "IDLE_CULTIVATING";
/// Agent lifecycle state: pursuing local ambition.
pub const STATE_PURSUING_LOCAL: &str = "PURSUING_LOCAL";
/// Agent lifecycle state: in transit between places.
pub const STATE_TRAVELING: &str = "TRAVELING";
/// Agent lifecycle state: participating in an emergent arc.
pub const STATE_IN_ARC: &str = "IN_ARC";

/// Default Formula A evaluation cadences `[tier0, tier1, tier2]`.
pub const DEFAULT_CADENCES: [i64; 3] = [1, 3, 10];
/// Default Formula E idle seasons before soft-demoting `sticky_tier` by `1`.
pub const DEFAULT_DEMOTE_IDLE_SEASONS: i64 = 80;
/// Default Formula I pre-duel win probability ceiling for an upset promotion.
pub const DEFAULT_UPSET_THRESHOLD: f64 = 0.35;
/// Top-N rating ladder cutoff granting Tier-1 `derived_floor`.
pub const TOP_RATING_FLOOR_CUTOFF: usize = 50;

const SENIOR_RANKS: &[&str] = &[
    "tong_chu",
    "truong_lao",
    "thai_thuong",
    "pho_tong",
    "pho_tong_chu",
    "retired_head",
    "khach_khanh",
    "chan_truyen",
    "chap_su",
];

const DAO_BOND_MARITAL_BLOCKS: &[&str] = &["vowed_widow", "vowed", "solitary"];

/// Immutable Formula A FNV-1a cadence phase matching `NpcAgencyEngine.agent_phase_id`.
#[must_use]
pub fn agent_phase_id(pid: &str) -> u32 {
    let prefix = fnv1a_32_str("agency_phase:");
    fnv1a_32_continue(prefix, pid.as_bytes()) & 0x7fff_ffff
}

/// Formula A: returns `true` when `person` at `tier` is due on `abs_season`,
/// or was promoted on `abs_season`.
#[must_use]
pub fn should_eval_agent(
    person: &PersonRecord,
    tier: i32,
    abs_season: i64,
    cadences: [i64; 3],
) -> bool {
    let t = tier.clamp(0, 2) as usize;
    let cad = cadences[t].max(1);
    if let Some(ag) = person.agent.as_ref().and_then(Value::as_object)
        && ag.get("promoted_season").and_then(Value::as_i64) == Some(abs_season)
    {
        return true;
    }
    let phase = i64::from(agent_phase_id(&person.id));
    gmath::posmod(abs_season + phase, cad) == 0
}

/// Normalizes sect rank aliases matching `NpcAgencyEngine._DEFAULT_RANK_ALIASES`.
#[must_use]
pub fn normalize_rank(raw_rank: &str) -> String {
    let r = raw_rank.trim().to_ascii_lowercase();
    match r.as_str() {
        "sect_master" => "tong_chu",
        "grand_elder" => "thai_thuong",
        "elder" | "peak_master" => "truong_lao",
        "deacon_chief" => "chap_su",
        "core_disciple" | "successor" => "chan_truyen",
        other => other,
    }
    .to_owned()
}

/// Formula I: returns `true` when the duel winner beat `< upset_threshold` pre-duel odds.
#[must_use]
pub fn is_upset_promotion(winner_pre_chance: f64, upset_threshold: f64) -> bool {
    winner_pre_chance < upset_threshold
}

/// Returns `true` when `person` carries a celibacy/widowhood vow barring Dao-bond goals.
#[must_use]
pub fn is_dao_bond_blocked(person: &PersonRecord) -> bool {
    if let Some(ms) = person.marital_status.as_deref() {
        let norm = ms.trim().to_ascii_lowercase();
        if DAO_BOND_MARITAL_BLOCKS.contains(&norm.as_str()) {
            return true;
        }
    }
    person
        .extras
        .get(&"vowed_widow".to_owned())
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

/// Formula E: computes structural `derived_floor(person)` in `{0, 1, 2}`.
///
/// Strictly ignores `observer_watched`, `divine_touched`, and UI outliner pins.
#[must_use]
pub fn derived_floor(person: &PersonRecord, db: &WorldDb) -> i32 {
    if person.realm_index >= 3 {
        return 0;
    }
    let norm_rank = person
        .sect_rank
        .as_deref()
        .map(normalize_rank)
        .unwrap_or_default();
    if norm_rank == "tong_chu" {
        return 0;
    }
    let in_arc = person
        .agent
        .as_ref()
        .and_then(|v| v.get("arc_id"))
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty());
    if in_arc {
        return 0;
    }
    if person
        .extras
        .get(&"prior_player".to_owned())
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || person
            .extras
            .get(&"evergreen_prodigy".to_owned())
            .and_then(Value::as_bool)
            .unwrap_or(false)
    {
        return 0;
    }

    // Tier-1 predicates: senior/core ranks, Nascent-adjacent realm 2, relic holder, or cast member.
    if SENIOR_RANKS.contains(&norm_rank.as_str()) || person.realm_index >= 2 {
        return 1;
    }
    if person.cast_key.as_deref().is_some_and(|s| !s.is_empty()) {
        return 1;
    }
    if db.items_by_owner(&person.id).iter().any(|&iid| {
        db.items
            .get(iid)
            .is_some_and(|it| it.named.as_deref().is_some_and(|n| !n.is_empty()))
    }) {
        return 1;
    }
    2
}

/// Formula E: effective tier is `min(derived_floor, sticky_tier)`.
#[must_use]
pub fn effective_tier(person: &PersonRecord, floor_tier: i32) -> i32 {
    let sticky = person
        .agent
        .as_ref()
        .and_then(|v| v.get("sticky_tier"))
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    floor_tier.clamp(0, 2).min(sticky)
}

/// Formula E: returns `true` when a sticky-promoted agent has been idle for
/// `>= demote_idle_seasons` (default `80`) and sits strictly above `floor_tier`.
#[must_use]
pub fn should_demote(
    person: &PersonRecord,
    floor_tier: i32,
    abs_season: i64,
    demote_idle_seasons: i64,
) -> bool {
    let Some(ag) = person.agent.as_ref().and_then(Value::as_object) else {
        return false;
    };
    let sticky = ag
        .get("sticky_tier")
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    let floor_c = floor_tier.clamp(0, 2);
    if sticky >= 2 || sticky >= floor_c {
        return false;
    }
    let last_notable = ag
        .get("last_notable_season")
        .and_then(Value::as_i64)
        .unwrap_or(-1);
    if last_notable < 0 {
        return false;
    }
    (abs_season - last_notable) >= demote_idle_seasons.max(1)
}

/// Immediately promotes `pid`'s `sticky_tier` downward toward `target_tier` (`0` = highest priority).
pub fn promote_agent(
    db: &mut WorldDb,
    pid: PersonId,
    target_tier: i32,
    abs_season: i64,
    mark_milestone: bool,
) -> bool {
    let Some(person) = db.people.get_mut(pid) else {
        return false;
    };
    if !person.alive || person.is_beast {
        return false;
    }
    let mut ag: Map<String, Value> = person
        .agent
        .as_ref()
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let clamped = target_tier.clamp(0, 2);
    let cur_sticky = ag
        .get("sticky_tier")
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    let next_sticky = cur_sticky.min(clamped);
    let cur_tier = ag
        .get("tier")
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    ag.insert(
        "sticky_tier".to_owned(),
        Value::Number(i64::from(next_sticky).into()),
    );
    ag.insert(
        "tier".to_owned(),
        Value::Number(i64::from(cur_tier.min(next_sticky)).into()),
    );
    ag.insert(
        "promoted_season".to_owned(),
        Value::Number(abs_season.into()),
    );
    ag.insert(
        "last_notable_season".to_owned(),
        Value::Number(abs_season.into()),
    );
    ag.entry("state".to_owned())
        .or_insert_with(|| Value::String(STATE_IDLE.to_owned()));
    ag.remove("last_eval_season");
    person.agent = Some(Value::Object(ag));
    if mark_milestone {
        person.has_ledger_or_biography_milestone = Some(true);
    }
    true
}

/// Applies one step of Formula E soft demotion (`sticky_tier += 1`, clamped at `floor_tier`).
pub fn apply_soft_demotion(db: &mut WorldDb, pid: PersonId, floor_tier: i32) {
    let Some(person) = db.people.get_mut(pid) else {
        return;
    };
    let Some(ag) = person.agent.as_mut().and_then(Value::as_object_mut) else {
        return;
    };
    let floor_c = floor_tier.clamp(0, 2);
    let cur = ag
        .get("sticky_tier")
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    let next = (cur + 1).min(floor_c).min(2);
    ag.insert(
        "sticky_tier".to_owned(),
        Value::Number(i64::from(next).into()),
    );
    ag.insert("tier".to_owned(), Value::Number(i64::from(next).into()));
}
