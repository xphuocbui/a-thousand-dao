//! Multi-season turn-verb stop receipt & open Cultivate cap helpers (`T-058`).
//! Split from `host_turn_verbs.rs` to keep `host_turn_verbs.rs <= 780` LOC.

use serde_json::{Value, json};
use sim_api::{
    CraftOutcomeDto, Reply, SeclusionDigestDto, SeclusionSeasonReceiptDto, TurnLoopReceiptDto,
    TurnVerb, WireError,
};
use sim_core::{PersonId, PlaceId};
use sim_data::DataVal;
use sim_state::{Holder, MarketKey, MoneyCause, parse_prefixed_id};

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
        fight_id: None,
        way_mastery_way_id: None,
        selected_target_id: None,
    }
}

/// Pays a sectless wanderer (or visitor at a bounty board) from the local market pool (`RC5A-P1-01`),
/// scaling injury chance by `injury_mult` (`RC-W6AR2-08`).
pub(crate) fn exec_sectless_bounty_mission_with_mult(host: &mut SimHost, injury_mult: f64) -> bool {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return false;
    };
    let max_per_year = mission_max_per_year(host);
    let cur_cnt = current_year_mission_count(host, pid);
    if cur_cnt >= max_per_year {
        return false;
    }
    let max_r = host
        .game_data
        .as_deref()
        .map_or(4_usize, |gd| gd.realms.len().saturating_sub(1));
    let Some(person_snap) = host.db.people.get(pid).cloned() else {
        return false;
    };
    let realm_idx = (person_snap.realm_index.max(0) as usize).min(max_r);
    let loc = person_snap.location_id.clone().unwrap_or_default();
    let scales = [1.0, 8.0, 60.0, 400.0, 3_000.0];
    let (base_income, scale, injury_p, loss_pct) = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            let m = gd.session_actions.sections.get("mission")?;
            let slug = gd
                .realms
                .iter()
                .nth(realm_idx)
                .map(|(_, _, r)| r.id.as_str())
                .unwrap_or("luyen_khi");
            Some((
                m.get("bounty_base_income")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(8.0),
                m.get("income_realm_scale")
                    .and_then(|s| s.get(slug))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(scales[realm_idx]),
                m.get("injury_chance")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.1),
                m.get("injury_khi_huyet_loss_pct")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(20.0),
            ))
        })
        .unwrap_or((8.0, scales[realm_idx], 0.1, 20.0));
    let has_market = |s: &str| !s.is_empty() && host.db.markets.contains_key(&format!("mk:{s}"));
    let pool_key = parse_prefixed_id::<PlaceId>("l", &loc)
        .and_then(|lid| host.db.places.get(lid))
        .and_then(|pl| {
            pl.sect_id
                .as_deref()
                .filter(|s| has_market(s))
                .map(str::to_owned)
                .or_else(|| {
                    pl.holder
                        .as_ref()
                        .and_then(Value::as_str)
                        .filter(|s| has_market(s))
                        .map(str::to_owned)
                })
                .or_else(|| {
                    let rid = pl.region_id.as_deref().filter(|s| !s.is_empty())?;
                    let reg_holder = parse_prefixed_id::<sim_core::RegionId>("r", rid)
                        .and_then(|r| host.db.regions.get(r))
                        .and_then(|reg| reg.holder.as_ref().and_then(Value::as_str))
                        .filter(|s| has_market(s))
                        .map(str::to_owned);
                    if reg_holder.is_some() {
                        return reg_holder;
                    }
                    let mk_id = sim_world::economy::market_of_region(&host.db, rid);
                    if let Some(ms) = mk_id.strip_prefix("mk:")
                        && host.db.markets.contains_key(&mk_id)
                    {
                        return Some(ms.to_owned());
                    }
                    host.db
                        .markets
                        .iter()
                        .find(|(_, m)| match m.fields.get("regions") {
                            Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(rid)),
                            Some(Value::Object(map)) => map.contains_key(rid),
                            _ => false,
                        })
                        .and_then(|(k, _)| k.strip_prefix("mk:").map(str::to_owned))
                })
        });
    let income_mult = host.game_data.as_deref().map_or(1.0, |gd| {
        let cache_arc = std::sync::Arc::clone(&host.graph_cache);
        let graphs = crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: cache_arc.dao_graph(),
            mastery_idx: cache_arc.mastery_index(),
            way_catalog: cache_arc.way_catalog_if_loaded(),
            ..Default::default()
        };
        let sheet = crate::views::fight::fight_compile::build_full_sheet(
            &person_snap,
            &host.db,
            gd,
            graphs,
        );
        let lc = sim_rules::character::LinhCan::from_person(&person_snap);
        sim_rules::character::mission_income(&lc, gd, &sheet)
            .total
            .max(0.0)
    });
    let want_pay = base_income * scale * income_mult;
    if let Some(mk) = pool_key {
        let holder = Holder::Pool(MarketKey(mk));
        let pay = want_pay.min(host.db.ledger.balance(&holder).max(0.0));
        if pay > 0.0 {
            let _ = host.db.ledger.transfer(
                &holder,
                &Holder::Player,
                pay,
                &MoneyCause::Moved("bounty_mission".to_owned()),
            );
        }
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("mission_year".to_owned(), json!(i64::from(host.year)));
        p.extras
            .insert("mission_count_year".to_owned(), json!(cur_cnt + 1));
    }
    let eff_injury_p = (injury_p * injury_mult).clamp(0.0, 1.0);
    if eff_injury_p > 0.0
        && f64::from(host.rng.randf()) < eff_injury_p
        && let Some(p) = host.db.people.get_mut(pid)
    {
        let loss = (loss_pct / 100.0).clamp(0.05, 0.5);
        let prev = p
            .extras
            .get("pending_mission_injury")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        p.extras
            .insert("pending_mission_injury".to_owned(), json!(prev + loss));
    }
    true
}
