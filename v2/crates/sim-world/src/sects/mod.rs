//! Sect politics, diplomacy, wars, succession, economy, works, members, and event-effect seam (`S3_sects`).
//!
//! Preserves the frozen cross-crate seam [`apply_sect_event_effect`] used by `sim-story`
//! and conquest loyalist drift (Mutation Bug #6, commit `64b8fa496`).

pub mod economy;
pub mod economy_treasury;
mod economy_treasury_cfg;
pub mod members;
pub mod politics;
pub mod succession;
pub mod wars;
mod wars_ledger;
pub mod works;
pub mod works_eval;

use sim_core::{SectId, SimError, SimResult};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

pub use economy::{
    SECT_TRACKS, SectEconomyConfig, TreasuryStockEntry, effective_level, free_levels_all,
    free_levels_by_sect, invest_track, level_cost, level_of, season_upkeep_and_tribute,
    seed_investment, total_cost, treasury_stock_for, upkeep,
};
pub use members::{
    DetachOutcome, JoinEligibility, PavilionManualTerms, SectActionResult, adopt_disciple,
    apply_sect_lever, apply_sect_lever_at, atone_sect_expulsion, buy_sect_item, change_standing,
    detach_member, dispatch_disciple_errand, evaluate_sect_join_eligibility,
    is_at_sect_seat_or_hall, join_sect, learn_sect_manual, leave_sect, lookup_standing,
    pavilion_manual_terms, promote_member, standing_key, sync_rank_transition,
};
pub use politics::{
    FALLEN_DRIFT_BASE_CHANCE, FALLEN_DRIFT_ELDER_MULT, FALLEN_DRIFT_LEADER_MULT,
    FALLEN_DRIFT_MAX_CHANCE, FALLEN_DRIFT_PER_SEASON_STEP, FALLEN_DRIFT_TRANSFER_SHARE,
    FallenDriftConfig, FallenDriftStats, S3Config, S3Outputs, attitude_step, attitude_target,
    loyalty_state, run_s3_sects, strengths, tick_fallen_loyalist_drift,
};
pub use succession::{
    challenge_sect_head, challenge_sect_head_with_duel, claim_sect_succession, force_succession,
    force_succession_from, pick_successor, record_sect_succession_change,
};
pub use wars::{
    DiplomacyAction, WarRecord, check_fall, conclude_war, conclude_war_failed, diplomacy_action,
    diplomacy_action_gated, diplomacy_action_gated_with_gd, diplomacy_action_with_gd,
    effective_war_odds, open_war, open_war_with_backer, resolve_wars,
    resolve_wars_with_stats_cfg_seeded, war_defense_mult,
};
pub use works::{
    SectWorkResult, WorkBuildCtx, WorkBuildOutcome, apply_work_action, build_best,
    build_best_with_gd, free_level, upkeep_works, upkeep_works_with_goods_frac, work_max,
};

/// Canonical active-sect predicate matching v1 `sect_members.gd` (`status` absent defaults to
/// `"active"`, while `"fallen"` state or any `fell_year` marks the sect inactive; `RC-W4R3-04`).
#[must_use]
pub fn is_sect_active(sect: &sim_data::SectRecord) -> bool {
    let st = sect
        .status
        .as_deref()
        .or(sect.state.as_deref())
        .unwrap_or("active");
    st == "active" && sect.state.as_deref() != Some("fallen") && sect.fell_year.is_none()
}

fn resolve_active_market_pool_for_sect(
    db: &WorldDb,
    sect_id: SectId,
    prefer_funded: bool,
) -> Option<MarketKey> {
    let is_active_mk = |mk: &str| {
        db.markets.get(mk).is_some_and(|m| {
            m.fields
                .get("detached")
                .and_then(serde_json::Value::as_bool)
                != Some(true)
        })
    };
    let own_s = sect_id.to_string();
    let own_mk = format!("mk:{own_s}");
    if is_active_mk(&own_mk) {
        return Some(MarketKey(own_s));
    }
    if let Some(lord_s) = db
        .sects
        .get(sect_id)
        .and_then(|s| s.lord_id.as_deref())
        .filter(|l| !l.is_empty())
    {
        let bare = lord_s.strip_prefix("mk:").unwrap_or(lord_s);
        let lmk = format!("mk:{bare}");
        if is_active_mk(&lmk) {
            return Some(MarketKey(bare.to_owned()));
        }
    }
    let mut first_active: Option<MarketKey> = None;
    for (mk, m) in db.markets.iter() {
        let Some(bare) = mk.strip_prefix("mk:") else {
            continue;
        };
        if m.fields
            .get("detached")
            .and_then(serde_json::Value::as_bool)
            == Some(true)
        {
            continue;
        }
        let key = MarketKey(bare.to_owned());
        if prefer_funded && db.ledger.balance(&Holder::Pool(key.clone())) > 0.0 {
            return Some(key);
        }
        if first_active.is_none() {
            first_active = Some(key);
        }
    }
    first_active
}

/// Applies a narrative/event effect to `sect_id`, routing treasury deltas through active market
/// pools for Formula H conservation (falling back to `mint`/`burn` only when `db.markets` is empty,
/// `RC16-3B-P3-04`).
pub fn apply_sect_event_effect(
    db: &mut WorldDb,
    sect_id: SectId,
    treasury_delta: f64,
    loyalty_delta: f64,
    cause: &MoneyCause,
) -> SimResult<()> {
    if db.sects.get(sect_id).is_none() {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    }
    if treasury_delta > 0.0 {
        if let Some(mk) = resolve_active_market_pool_for_sect(db, sect_id, true) {
            let _ = db.ledger.transfer_above_floor(
                &Holder::Pool(mk),
                &Holder::Sect(sect_id),
                treasury_delta,
                0.0,
                cause,
            )?;
        } else if db.markets.is_empty() {
            db.ledger
                .mint(&Holder::Sect(sect_id), treasury_delta, cause)?;
        }
    } else if treasury_delta < 0.0 {
        let holder = Holder::Sect(sect_id);
        let amt = (-treasury_delta).min(db.ledger.balance(&holder));
        if amt > 0.0 {
            if let Some(mk) = resolve_active_market_pool_for_sect(db, sect_id, false) {
                let _ = db.ledger.transfer(&holder, &Holder::Pool(mk), amt, cause)?;
            } else if db.markets.is_empty() {
                db.ledger.burn(&holder, amt, cause)?;
            }
        }
    }
    if loyalty_delta != 0.0
        && let Some(sect) = db.sects.get_mut(sect_id)
    {
        let next = (sect.loyalty.unwrap_or(50.0) + loyalty_delta).clamp(0.0, 100.0);
        sect.loyalty = Some(next);
    }
    Ok(())
}
