//! Multi-season turn-verb stop receipt & open Cultivate cap helpers (`T-058`).
//! Split from `host_turn_verbs.rs` to keep `host_turn_verbs.rs <= 780` LOC.

use serde_json::Value;
use sim_api::{
    CraftOutcomeDto, Reply, SeclusionDigestDto, SeclusionSeasonReceiptDto, TurnLoopReceiptDto,
    TurnVerb, WireError,
};
use sim_core::PersonId;

use crate::host::SimHost;
use crate::ticker::turn_verbs::RetreatWakeSignals;

impl SimHost {
    pub(crate) fn apply_turn_verb_travel_opts(
        &mut self,
        route_posture: Option<&str>,
        travel_talismans: Option<&[String]>,
    ) {
        let Ok(pid) = self.session.player_id.parse::<PersonId>() else {
            return;
        };
        let mut mutated = false;
        if let Some(p) = self.db.people.get_mut(pid) {
            if let Some(posture) = route_posture.map(str::trim).filter(|s| !s.is_empty()) {
                p.extras.insert(
                    "travel_route_posture".to_owned(),
                    Value::String(posture.to_owned()),
                );
                mutated = true;
            }
            if let Some(talis) = travel_talismans {
                let vals: Vec<Value> = talis.iter().map(|s| Value::String(s.clone())).collect();
                p.extras
                    .insert("travel_talismans".to_owned(), Value::Array(vals));
                let has_speed = talis.iter().any(|s| s == "suc_dia" || s == "than_hanh");
                let has_conceal = talis.iter().any(|s| s == "an_than" || s == "an_khi");
                if has_speed {
                    p.extras
                        .insert("utility_talisman:travel".to_owned(), Value::Bool(true));
                } else {
                    p.extras.shift_remove("utility_talisman:travel");
                    p.extras.shift_remove("utility_talisman_item:travel");
                }
                if has_conceal {
                    p.extras
                        .insert("utility_talisman:conceal".to_owned(), Value::Bool(true));
                } else {
                    p.extras.shift_remove("utility_talisman:conceal");
                    p.extras.shift_remove("utility_talisman_item:conceal");
                }
                mutated = true;
            }
        }
        if mutated {
            self.recompute_sim_hash();
        }
    }
}

pub(super) fn verb_err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}

pub(super) fn mission_max_per_year(host: &SimHost) -> i64 {
    host.game_data
        .as_deref()
        .and_then(|gd| {
            gd.session_actions
                .sections
                .get("mission")?
                .get("max_per_year")?
                .as_i64()
        })
        .unwrap_or(4)
        .max(1)
}

pub(super) fn current_year_mission_count(host: &SimHost, pid: PersonId) -> i64 {
    let (prev_yr, prev_cnt) = host.db.people.get(pid).map_or((-1, 0), |p| {
        (
            p.extras
                .get("mission_year")
                .and_then(Value::as_i64)
                .unwrap_or(-1),
            p.extras
                .get("mission_count_year")
                .and_then(Value::as_i64)
                .unwrap_or(0),
        )
    });
    if prev_yr == i64::from(host.year) {
        prev_cnt
    } else {
        0
    }
}

/// Pre-step player health/tam_ma snapshot for wake-stop delta evaluation (`T-058`).
#[must_use]
pub(super) fn snapshot_wake_pre(host: &SimHost, pid: PersonId) -> (f64, f64, i64, bool) {
    host.db.people.get(pid).map_or((0.0, 1.0, 0, false), |p| {
        (
            p.tam_ma,
            p.vitality,
            p.injured_seasons.unwrap_or(0),
            p.injured_this_season == Some(true),
        )
    })
}

/// Builds a [`RetreatWakeSignals`] from pre-step snapshot and post-step `SeasonOutcome`.
#[must_use]
pub(super) fn wake_signals(
    pre: (f64, f64, i64, bool),
    out: &crate::ticker::SeasonOutcome,
) -> RetreatWakeSignals {
    RetreatWakeSignals {
        prev_tam_ma: pre.0,
        prev_vitality: pre.1,
        prev_injured_seasons: pre.2,
        prev_injured_this_season: pre.3,
        known_death_occurred: !out.known_deaths.is_empty(),
        upkeep_shortfall: out.upkeep_shortfall,
        hit_pinnacle: out.hit_pinnacle,
    }
}

/// Attaches structured `turn_receipt` (with optional `T-059` seclusion digest & per-season
/// receipts) and optional `craft_outcome` to a `Reply::SeasonReport`.
pub(super) fn attach_report_receipt(
    mut reply: Reply,
    verb: TurnVerb,
    seasons_elapsed: u32,
    requested_seasons: u32,
    stop_reason: &str,
    craft: Option<CraftOutcomeDto>,
    seclusion: (
        Option<SeclusionDigestDto>,
        Option<Vec<SeclusionSeasonReceiptDto>>,
    ),
) -> Reply {
    if let Reply::SeasonReport {
        ref blocker,
        ref mut turn_receipt,
        ref mut craft_outcome,
        ..
    } = reply
    {
        let blocker_kind = (stop_reason == "modal_blocker")
            .then(|| blocker.as_ref().map(|b| b.kind.clone()))
            .flatten();
        let mut receipt = build_turn_loop_receipt(
            verb,
            seasons_elapsed,
            requested_seasons,
            stop_reason,
            blocker_kind,
        );
        receipt.digest = seclusion.0;
        receipt.season_receipts = seclusion.1;
        *turn_receipt = Some(receipt);
        *craft_outcome = craft;
    }
    reply
}

/// Canonical wire slug for a [`TurnVerb`].
#[must_use]
pub(super) const fn verb_slug(verb: TurnVerb) -> &'static str {
    match verb {
        TurnVerb::Cultivate => "cultivate",
        TurnVerb::ClosedDoor => "closed_door",
        TurnVerb::Explore => "explore",
        TurnVerb::Mission => "mission",
        TurnVerb::Travel => "travel",
        TurnVerb::DrawTalisman => "draw_talisman",
        TurnVerb::RetreatUntilRipe => "retreat_until_ripe",
    }
}

/// Resolves the maximum seasons for `TurnVerb::Cultivate`, honoring open-mode `target_id` tokens
/// (`"until_something_matters"` / `"until_event"` / `"until_wake"` / `"open"`) and enforcing
/// `assets/data/session_actions.json:cultivate.max_seasons_per_command` (`40`, `RC-W4R7-08`).
#[must_use]
pub(super) fn cultivate_max_steps(host: &SimHost, count: u32, target_id: Option<&str>) -> u32 {
    let max_per_cmd = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            gd.session_actions
                .sections
                .get("cultivate")?
                .get("max_seasons_per_command")?
                .as_i64()
        })
        .unwrap_or(40)
        .clamp(1, 400) as u32;
    let open_sentinel = crate::ticker::turn_verbs::is_open_cultivate_sentinel(target_id);
    if open_sentinel && count == 0 {
        max_per_cmd
    } else {
        count.clamp(1, max_per_cmd)
    }
}

/// Builds a structured [`TurnLoopReceiptDto`] with canonical `stop_reason` and readable summary.
#[must_use]
pub(super) fn build_turn_loop_receipt(
    verb: TurnVerb,
    seasons_elapsed: u32,
    requested_seasons: u32,
    stop_reason: &str,
    blocker_kind: Option<String>,
) -> TurnLoopReceiptDto {
    let v_slug = verb_slug(verb);
    let random_events_enabled = !matches!(verb, TurnVerb::ClosedDoor | TurnVerb::RetreatUntilRipe);
    let summary = match stop_reason {
        "life_over" => format!("Stopped after {seasons_elapsed} season(s): life ended."),
        "modal_blocker" => {
            let bk = super::host_turn_verbs_digest::blocker_kind_label(
                blocker_kind.as_deref(),
                crate::views::Lang::En,
            );
            format!("Stopped after {seasons_elapsed} season(s): pending {bk} requires attention.")
        }
        "breakthrough_bottleneck" => {
            format!("Stopped after {seasons_elapsed} season(s): breakthrough bottleneck reached.")
        }
        "critical_health" => {
            format!("Stopped after {seasons_elapsed} season(s): critical health or injury.")
        }
        "low_lifespan" => {
            format!("Stopped after {seasons_elapsed} season(s): low lifespan warning.")
        }
        "ripe_herb" => {
            format!("Stopped after {seasons_elapsed} season(s): spirit herb is ripe to harvest.")
        }
        "herb_batch_ready" => {
            format!("Stopped after {seasons_elapsed} season(s): herb batch is ready to brew.")
        }
        "known_death" => {
            format!("Stopped after {seasons_elapsed} season(s): a known cultivator has died.")
        }
        "quest_deadline" => {
            format!("Stopped after {seasons_elapsed} season(s): quest deadline approaching.")
        }
        "heart_demon" => {
            format!("Stopped after {seasons_elapsed} season(s): heart demon threshold crossed.")
        }
        "watched_auction" => {
            format!("Stopped after {seasons_elapsed} season(s): watched auction is now open.")
        }
        "upkeep_shortfall" => {
            format!("Stopped after {seasons_elapsed} season(s): abode upkeep shortfall.")
        }
        "open_secret_realm" => {
            format!("Stopped after {seasons_elapsed} season(s): secret realm opened.")
        }
        "travel_arrived" => {
            format!("Arrived after {seasons_elapsed} season(s) of travel.")
        }
        "mission_cap" => {
            format!("Stopped after {seasons_elapsed} season(s): annual mission cap reached.")
        }
        "craft_halted" => {
            format!("Stopped after {seasons_elapsed} season(s): crafting prerequisites exhausted.")
        }
        _ => format!("Completed {seasons_elapsed}/{requested_seasons} season(s) of {v_slug}."),
    };
    TurnLoopReceiptDto {
        verb: v_slug.to_owned(),
        seasons_elapsed,
        requested_seasons,
        stop_reason: stop_reason.to_owned(),
        blocker_kind,
        random_events_enabled,
        summary,
        digest: None,
        season_receipts: None,
    }
}
