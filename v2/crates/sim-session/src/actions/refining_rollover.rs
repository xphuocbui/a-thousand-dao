//! Opt-in next-season focus-rollover season-budget check (`T-050`).

use sim_api::Reply;
use sim_core::PersonId;

use crate::actions::turn_cult::{
    FOCUS_FULL_YIELD_CLIFF, FocusBudgetDecision, evaluate_focus_rollover, focus_rollover_opted_in,
};
use crate::actions::{ActionCtx, err};

/// Evaluates whether a refining/crafting action costing `cost` seasons fits, refuses
/// (`"season_spent"`), or requires an opt-in next-season rollover
/// (`"focus_rollover_required"`, `T-050`).
pub(crate) fn check_refining_season_budget(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    cost: f64,
) -> Result<f64, Box<Reply>> {
    let Some(person) = ctx.db.people.get(pid) else {
        return Err(Box::new(err("no_player", "character missing")));
    };
    let spent = person
        .season_time_used
        .unwrap_or(ctx.session.season_time_used);
    let opt_in = focus_rollover_opted_in(ctx.session, person);
    match evaluate_focus_rollover(spent, cost, opt_in) {
        FocusBudgetDecision::Fits { next_used } => Ok(next_used),
        FocusBudgetDecision::Refuse { remaining_fraction } => {
            let pct = (remaining_fraction * 100.0).round() as i64;
            let msg = if spent.is_finite() && spent > FOCUS_FULL_YIELD_CLIFF {
                format!(
                    "Not enough season focus remaining ({pct}% left, <50% cliff); pass the season or opt in to Roll into Next Season."
                )
            } else {
                "Not enough season time remaining for this action.".to_owned()
            };
            Err(Box::new(err("season_spent", msg)))
        }
        FocusBudgetDecision::RollNextSeason { remaining_fraction } => {
            let pct = (remaining_fraction * 100.0).round() as i64;
            Err(Box::new(err(
                "focus_rollover_required",
                format!(
                    "Opt-in Roll into Next Season required ({pct}% focus left); advance the season before crafting at full yield."
                ),
            )))
        }
    }
}
