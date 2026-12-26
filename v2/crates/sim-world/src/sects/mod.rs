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
use sim_state::{Holder, MoneyCause, WorldDb};

pub use economy::{
    SECT_TRACKS, SectEconomyConfig, TreasuryStockEntry, effective_level, free_levels_all,
    free_levels_by_sect, invest_track, level_cost, level_of, season_upkeep_and_tribute,
    seed_investment, total_cost, treasury_stock_for, upkeep,
};
pub use members::{
    PavilionManualTerms, SectActionResult, adopt_disciple, apply_sect_lever, apply_sect_lever_at,
    atone_sect_expulsion, buy_sect_item, change_standing, dispatch_disciple_errand,
    is_at_sect_seat_or_hall, join_sect, learn_sect_manual, leave_sect, pavilion_manual_terms,
    promote_member, standing_key, sync_rank_transition,
};
pub use politics::{
    FALLEN_DRIFT_BASE_CHANCE, FALLEN_DRIFT_ELDER_MULT, FALLEN_DRIFT_LEADER_MULT,
    FALLEN_DRIFT_MAX_CHANCE, FALLEN_DRIFT_PER_SEASON_STEP, FALLEN_DRIFT_TRANSFER_SHARE,
    FallenDriftConfig, FallenDriftStats, S3Config, S3Outputs, attitude_step, attitude_target,
    loyalty_state, run_s3_sects, strengths, tick_fallen_loyalist_drift,
};
pub use succession::{
    challenge_sect_head, claim_sect_succession, force_succession, pick_successor,
    record_sect_succession_change,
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

/// Applies a narrative/event effect to `sect_id`, routing treasury deltas strictly via `MoneyLedger`.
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
        db.ledger
            .mint(&Holder::Sect(sect_id), treasury_delta, cause)?;
    } else if treasury_delta < 0.0 {
        let holder = Holder::Sect(sect_id);
        let burn_amt = (-treasury_delta).min(db.ledger.balance(&holder));
        if burn_amt > 0.0 {
            db.ledger.burn(&holder, burn_amt, cause)?;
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
