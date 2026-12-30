//! `T-101` Watch-Then-Rebirth Deferred Estate, Zero-Decree Clean Reclaim, and
//! Temporary-Incarnation "Return to God View" state & actions.
//!
//! Hosted as a sibling module of `actions/observer.rs` (`<= 780` LOC hard cap).

use serde_json::{Value, json};
use sim_api::{Reply, U64Str};
use sim_core::{OrdMap, PersonId, PlaceId};
use sim_data::GameData;
use sim_state::{MarketKey, MoneyCause, SessionState, WorldDb, parse_prefixed_id};
use sim_world::auctions::cleanup_for_detach;

use crate::actions::observer::observer_era::has_any_divine_decree;
use crate::actions::turn_cult::{PlayerDeathSettlement, settle_player_death_world_effects};
use crate::actions::{ActionCtx, ack, err, parse_person_id};
use crate::lifecycle::{is_sandbox_authorized, sync_observer_session_mode};
use crate::views::display_person_name;

/// Canonical `w_observer_state` key storing the dead Continue-mode predecessor while watching
/// post-death (`"Watch First, Succeed Later"`, `T-101`).
pub(crate) const DEFERRED_SUCCESSION_PID_KEY: &str = "deferred_succession_pid";

/// Canonical `w_observer_state` key storing the living player ID detached to Observer Mode for
/// zero-decree clean reclaim (`T-101`).
pub(crate) const DETACHED_ORIGINAL_PID_KEY: &str = "detached_original_pid";

/// Canonical `w_observer_state` key preserving the pre-detach playthrough mode (`one_life` / `continue`).
pub(crate) const DETACHED_ORIGINAL_MODE_KEY: &str = "detached_original_playthrough_mode";

/// Read-only `T-101` status summary shared by `ObserverDashboardView`, `WorldSummaryView`, and
/// `SuccessionDetailView`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub(crate) struct ObserverReclaimStatus {
    pub can_return_to_god_view: bool,
    pub temporary_incarnation: bool,
    pub can_clean_reclaim: bool,
    pub reclaim_person_id: Option<String>,
    pub clean_reclaim_reason: Option<String>,
    pub deferred_succession_open: bool,
    pub deferred_succession_pid: Option<String>,
}

/// Returns `true` when `w_observer_state` records a prior living detached player body.
#[must_use]
pub(crate) fn has_detached_original_body(db: &WorldDb) -> bool {
    db.world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get(DETACHED_ORIGINAL_PID_KEY))
        .and_then(Value::as_str)
        .is_some_and(|s| !s.trim().is_empty())
}

/// Returns the deferred dead predecessor [`PersonId`] regardless of `playthrough_mode`,
/// used when settling an open Continue estate during Sandbox transition (`RC-W6AR6-02`).
#[must_use]
pub(crate) fn deferred_succession_pid_any_mode(
    session: &SessionState,
    db: &WorldDb,
) -> Option<PersonId> {
    if !session.player_id.trim().is_empty() {
        return None;
    }
    let raw = db
        .world
        .w_observer_state
        .as_ref()?
        .get(DEFERRED_SUCCESSION_PID_KEY)?
        .as_str()?
        .trim();
    let pid = raw.parse::<PersonId>().ok()?;
    db.people.get(pid).is_some_and(|p| !p.alive).then_some(pid)
}

/// Returns the deferred dead Continue-mode predecessor [`PersonId`] when `"Watch First, Succeed
/// Later"` is currently active (`T-101`).
#[must_use]
pub(crate) fn deferred_continue_succession_pid(
    session: &SessionState,
    db: &WorldDb,
) -> Option<PersonId> {
    if session.playthrough_mode != "continue" {
        return None;
    }
    deferred_succession_pid_any_mode(session, db)
}

/// Returns `true` when Storyteller dials/rules have been modified from clean baseline.
#[must_use]
pub(crate) fn is_storyteller_tainted(db: &WorldDb) -> bool {
    let obs_tainted = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("storyteller_tainted"))
        .and_then(Value::as_bool)
        == Some(true);
    let has_overrides = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("storyteller_overrides"))
        .and_then(Value::as_object)
        .is_some_and(|m| !m.is_empty());
    let custom_preset = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("preset"))
        .and_then(Value::as_str)
        == Some("custom");
    obs_tainted || has_overrides || custom_preset
}

/// Checks whether a detached living player may cleanly reclaim their original body with `0`
/// decrees, `!sandbox_tainted`, and `!storyteller_tainted` (`T-101`).
pub(crate) fn check_clean_reclaim_eligibility(
    session: &SessionState,
    db: &WorldDb,
    observer_mode: bool,
) -> Result<PersonId, (&'static str, &'static str)> {
    if !session.player_id.trim().is_empty() {
        return Err(("already_embodied", "Already embodying a cultivator."));
    }
    if !observer_mode {
        return Err((
            "not_observer_mode",
            "Clean reclaim requires detached Observer Mode.",
        ));
    }
    let raw_pid = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get(DETACHED_ORIGINAL_PID_KEY))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or((
            "no_original_body",
            "No detached original cultivator body to reclaim.",
        ))?;
    let orig_pid = raw_pid
        .parse::<PersonId>()
        .map_err(|_| ("no_original_body", "Invalid original cultivator ID."))?;
    let bypass_caps = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|r| r.get("bypass_caps"))
        .and_then(Value::as_bool)
        == Some(true);
    if is_sandbox_authorized(session, db) || bypass_caps || session.cheated {
        return Err((
            "sandbox_tainted",
            "Sandbox mode was enabled; use Sandbox Incarnate (Possess) instead of clean reclaim.",
        ));
    }
    if has_any_divine_decree(db) {
        return Err((
            "decree_tainted",
            "Divine decrees were issued while detached; clean reclaim requires 0 decrees.",
        ));
    }
    if is_storyteller_tainted(db) {
        return Err((
            "storyteller_tainted",
            "Storyteller rules were altered while detached; clean reclaim requires untainted rules.",
        ));
    }
    match db.people.get(orig_pid) {
        Some(p) if p.extras.get("ascended").and_then(Value::as_bool) == Some(true) => Err((
            "already_ascended",
            "Your original body has already ascended beyond the mortal realm.",
        )),
        Some(p) if !p.alive => Err((
            "original_body_dead",
            "Your original body passed away while watching in Observer Mode.",
        )),
        Some(p) if p.is_beast => Err(("target_is_beast", "Original record is not a human body.")),
        Some(_) => Ok(orig_pid),
        None => Err(("no_original_body", "Original body record no longer exists.")),
    }
}

/// Computes read-only `T-101` flags for `ObserverDashboardView` and `WorldSummaryView`.
#[must_use]
pub(crate) fn compute_observer_reclaim_status(
    session: &SessionState,
    db: &WorldDb,
    observer_mode: bool,
) -> ObserverReclaimStatus {
    let embodied_pid = (!session.player_id.trim().is_empty())
        .then(|| parse_person_id(&session.player_id))
        .flatten();
    let embodied_person = embodied_pid.and_then(|pid| db.people.get(pid));
    let embodied_living = embodied_person.is_some_and(|p| p.alive);
    let sandbox_on = is_sandbox_authorized(session, db);
    let temporary_incarnation = embodied_living && !observer_mode && sandbox_on;
    let has_non_seal_multi = embodied_person.is_some_and(|p| {
        p.extras
            .get("multi_job")
            .and_then(Value::as_object)
            .is_some_and(|m| {
                !m.is_empty() && m.get("kind").and_then(Value::as_str) != Some("seal_phu_bao")
            })
    });
    let watchlist_room_for_return = embodied_pid.is_some_and(|pid| {
        let pid_s = pid.to_string();
        let obs = db.world.w_observer_state.as_ref();
        let wt = obs
            .and_then(|o| o.get("watched_targets"))
            .and_then(Value::as_object);
        let already_watched = embodied_person.is_some_and(|p| p.observer_watched == Some(true))
            || wt.is_some_and(|m| m.contains_key(&pid_s));
        if already_watched {
            return true;
        }
        let watched_npcs = wt.map_or(0, |m| {
            m.values().filter(|v| v.as_str() == Some("person")).count()
        });
        watched_npcs < 32
    });
    let can_return_to_god_view = temporary_incarnation
        && !session.life_over
        && !has_non_seal_multi
        && watchlist_room_for_return
        && crate::actions::guards::highest_open_modal(session, db).is_none();

    let deferred_pid = deferred_continue_succession_pid(session, db);
    let raw_orig = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get(DETACHED_ORIGINAL_PID_KEY))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);

    let (can_clean_reclaim, clean_reclaim_reason) = if raw_orig.is_some() {
        match check_clean_reclaim_eligibility(session, db, observer_mode) {
            Ok(_) => (true, None),
            Err((code, _)) => (false, Some(code.to_owned())),
        }
    } else {
        (false, None)
    };

    ObserverReclaimStatus {
        can_return_to_god_view,
        temporary_incarnation,
        can_clean_reclaim,
        reclaim_person_id: raw_orig,
        clean_reclaim_reason,
        deferred_succession_open: deferred_pid.is_some(),
        deferred_succession_pid: deferred_pid.map(|p| p.to_string()),
    }
}

/// Records the living original host on `w_observer_state` during living detach so clean
/// zero-decree reclaim and `prior_hosts` work cleanly (`T-101`).
pub(crate) fn record_living_detach_origin(
    db: &mut WorldDb,
    session: &SessionState,
    pid: PersonId,
    year: i32,
) {
    let pid_s = pid.to_string();
    let (name, realm_index) = db.people.get(pid).map_or_else(
        || (pid_s.clone(), 0_i64),
        |p| (display_person_name(p), p.realm_index),
    );
    let orig_mode = if matches!(session.playthrough_mode.as_str(), "one_life" | "continue") {
        session.playthrough_mode.as_str()
    } else {
        "one_life"
    };
    let allow_clean_record = !is_sandbox_authorized(session, db) && !session.cheated;
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    obs.insert(
        "detached_origin".to_owned(),
        Value::String("living".to_owned()),
    );
    if allow_clean_record {
        obs.insert(
            DETACHED_ORIGINAL_PID_KEY.to_owned(),
            Value::String(pid_s.clone()),
        );
        obs.insert(
            DETACHED_ORIGINAL_MODE_KEY.to_owned(),
            Value::String(orig_mode.to_owned()),
        );
    } else {
        obs.shift_remove(DETACHED_ORIGINAL_PID_KEY);
        obs.shift_remove(DETACHED_ORIGINAL_MODE_KEY);
    }
    let mut hosts = obs
        .get("prior_hosts")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    hosts.retain(|h| {
        h.get("person_id")
            .or_else(|| h.get("id"))
            .and_then(Value::as_str)
            != Some(pid_s.as_str())
    });
    hosts.insert(
        0,
        json!({
            "person_id": pid_s,
            "name": name,
            "realm_index": realm_index,
            "detached_year": year,
        }),
    );
    hosts.truncate(16);
    obs.insert("prior_hosts".to_owned(), Value::Array(hosts));
}

/// Stamps `deferred_succession_pid` on `w_observer_state` when a dead Continue-mode player
/// chooses `"Watch First, Succeed Later"` (`T-101`).
pub(crate) fn record_deferred_continue_succession(db: &mut WorldDb, dead_pid: PersonId) {
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    obs.insert(
        DEFERRED_SUCCESSION_PID_KEY.to_owned(),
        Value::String(dead_pid.to_string()),
    );
    obs.shift_remove(DETACHED_ORIGINAL_PID_KEY);
    obs.shift_remove(DETACHED_ORIGINAL_MODE_KEY);
}

/// Clears the deferred Continue succession marker after heir succession or rebirth completes.
pub(crate) fn clear_deferred_continue_succession(db: &mut WorldDb) {
    if let Some(obs) = db.world.w_observer_state.as_mut() {
        obs.shift_remove(DEFERRED_SUCCESSION_PID_KEY);
    }
}

fn resolve_local_market_pool(db: &WorldDb, pid: PersonId) -> Option<MarketKey> {
    let reg_id = db
        .people
        .get(pid)?
        .location_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid))?
        .region_id
        .as_deref()?;
    let mk_key = sim_world::economy::world_economy::market_of_region(db, reg_id);
    let msid = mk_key.strip_prefix("mk:").unwrap_or(mk_key.as_str());
    let cand = (!msid.is_empty()).then(|| MarketKey(msid.to_owned()))?;
    db.ledger
        .pool_keys()
        .iter()
        .any(|k| k == &cand)
        .then_some(cand)
}

/// Executes zero-decree clean reclaim of the player's living original body WITHOUT Sandbox taint
/// (`T-101`). Preserves Fated / Achievement / Codex eligibility and Formula H conservation.
pub(crate) fn reclaim_original_body(ctx: &mut ActionCtx<'_>) -> Reply {
    let orig_pid = match check_clean_reclaim_eligibility(ctx.session, ctx.db, *ctx.observer_mode) {
        Ok(pid) => pid,
        Err((code, msg)) => return err(code, msg),
    };
    if let Err(e) = ctx.db.can_switch_player(Some(orig_pid)) {
        return err(
            "ledger_invariant",
            format!("Cannot reclaim original body ledger state: {e}"),
        );
    }
    let snap = (ctx.db.clone(), ctx.session.clone(), *ctx.observer_mode);
    let local_pool = resolve_local_market_pool(ctx.db, orig_pid);
    if let Err(e) = ctx.db.try_switch_player(Some(orig_pid)) {
        (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
        return err(
            "ledger_invariant",
            format!("Failed to restore player ledger state on reclaim: {e}"),
        );
    }
    let _ = ctx.db.ledger.settle_player_fractional_remainder(
        local_pool.as_ref(),
        &MoneyCause::Custom("reclaim_rounding".to_owned()),
    );
    if let Some(claims) = ctx.claims.as_deref_mut() {
        crate::ticker::helpers_cycles::release_possessed_npc_arcs(
            ctx.db,
            claims,
            ctx.year,
            ctx.season,
            orig_pid,
            ctx.game_data,
        );
    } else {
        let mut local_claims = sim_world::ActorClaims::default();
        crate::ticker::helpers_cycles::release_possessed_npc_arcs(
            ctx.db,
            &mut local_claims,
            ctx.year,
            ctx.season,
            orig_pid,
            ctx.game_data,
        );
    }
    let abs_s = ctx.abs_season();
    if let Some(p) = ctx.db.people.get_mut(orig_pid) {
        p.season_time_used = Some(0.0);
        p.observer_watched = None;
        p.extras.shift_remove("travel_job");
        if let Some(Value::Object(ag)) = p.agent.as_mut() {
            ag.remove("travel");
            let is_traveling = ag
                .get("state")
                .and_then(Value::as_str)
                .is_some_and(|st| st.eq_ignore_ascii_case("traveling") || st == "STATE_TRAVELING");
            if is_traveling {
                ag.insert(
                    "state".to_owned(),
                    Value::String("IDLE_CULTIVATING".to_owned()),
                );
            }
        }
    }
    crate::actions::story::story_life_baselines::materialize_heir_natal_tenure(
        ctx.db, orig_pid, abs_s,
    );
    let orig_pid_s = orig_pid.to_string();
    ctx.watched_targets.shift_remove(&orig_pid_s);
    let restored_mode = ctx
        .db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get(DETACHED_ORIGINAL_MODE_KEY))
        .and_then(Value::as_str)
        .filter(|m| matches!(*m, "one_life" | "continue"))
        .unwrap_or("one_life")
        .to_owned();
    let p_name = ctx
        .db
        .people
        .get(orig_pid)
        .map(display_person_name)
        .unwrap_or_else(|| "your cultivator".to_owned());

    *ctx.observer_mode = false;
    ctx.session.player_id = orig_pid_s.clone();
    ctx.session.playthrough_mode = restored_mode;
    ctx.session.playthrough_status = "active".to_owned();
    ctx.session.life_over = false;
    ctx.session.season_time_used = 0.0;
    // Strictly preserve clean non-sandbox state (`cheated` stays `false`!).
    ctx.session.cheated = false;

    if let Some(obs) = ctx.db.world.w_observer_state.as_mut() {
        obs.insert("detached_origin".to_owned(), Value::String(String::new()));
        obs.shift_remove(DETACHED_ORIGINAL_PID_KEY);
        obs.shift_remove(DETACHED_ORIGINAL_MODE_KEY);
        if let Some(Value::Object(wt)) = obs.get_mut("watched_targets") {
            wt.remove(&orig_pid_s);
        }
        if let Some(Value::Array(arr)) = obs.get_mut("watchlist_npcs") {
            arr.retain(|v| {
                v.as_str() != Some(orig_pid_s.as_str())
                    && v.get("pid")
                        .or_else(|| v.get("person_id"))
                        .or_else(|| v.get("id"))
                        .and_then(Value::as_str)
                        != Some(orig_pid_s.as_str())
            });
        }
        if let Some(Value::Object(ru)) = obs.get_mut("run_until") {
            ru.insert("active".to_owned(), Value::Bool(false));
        }
    }
    sync_observer_session_mode(ctx.db, ctx.session, false);
    crate::ticker::helpers::bump_state_revision(ctx.db);
    ack(
        "reclaim_original_body",
        format!("Reclaimed {p_name} cleanly."),
    )
}

/// Permanently settles and closes an open deferred Continue estate (`RC-W6AR6-02`).
fn finalize_deferred_succession_inner(
    db: &mut WorldDb,
    session: &mut SessionState,
    gd: Option<&GameData>,
    year: i32,
    season: u32,
    set_ended: bool,
) -> Result<bool, String> {
    let Some(dead_pid) = deferred_succession_pid_any_mode(session, db) else {
        return Ok(false);
    };
    settle_player_death_world_effects(PlayerDeathSettlement {
        db,
        gd,
        pid: dead_pid,
        year,
        season,
        cause: "deferred_succession_finalized",
        killer_id: None,
        defer_for_continue_heir: false,
        ties_cfg: None,
        econ_cfg: None,
    });
    if db.ledger.player_id().is_some() {
        db.try_switch_player(None).map_err(|e| e.to_string())?;
    }
    if set_ended {
        crate::codex_discovery::record_codex_knowledge_secrets_for_predecessor(
            session, db, dead_pid,
        );
    }
    clear_deferred_continue_succession(db);
    if set_ended {
        session.playthrough_status = "ended".to_owned();
    }
    sync_observer_session_mode(db, session, true);
    crate::ticker::helpers::bump_state_revision(db);
    Ok(true)
}

/// Permanently settles and closes an open deferred Continue estate via explicit `WorldMiscOp`.
pub(crate) fn finalize_deferred_succession(
    db: &mut WorldDb,
    session: &mut SessionState,
    gd: Option<&GameData>,
    year: i32,
    season: u32,
) -> Result<bool, String> {
    finalize_deferred_succession_inner(db, session, gd, year, season, true)
}

/// Settles any open Watch-Then-Rebirth deferred Continue estate before enabling Sandbox Mode
/// (`RC-W6AR6-02`), preserving `DETACHED_ORIGINAL_PID_KEY` for `sandbox_tainted` diagnostics.
pub(crate) fn enable_sandbox_after_deferred_settlement(host: &mut crate::SimHost) -> Reply {
    if deferred_succession_pid_any_mode(&host.session, &host.db).is_some() {
        let snap = (host.db.clone(), host.session.clone(), host.observer_mode);
        let gd = host.game_data.clone();
        if let Err(msg) = finalize_deferred_succession_inner(
            &mut host.db,
            &mut host.session,
            gd.as_deref(),
            host.year,
            host.season,
            false,
        ) {
            (host.db, host.session, host.observer_mode) = snap;
            return err("ledger_invariant", msg);
        }
    }
    crate::lifecycle::handle_enable_sandbox_mode(host)
}

/// Atomically settles any open deferred Continue estate before Sandbox `PossessNpc`, rolling back
/// cleanly on refusal and clearing stale `detached_original_pid` on success (`RC-W6AR6-02`).
pub(crate) fn possess_npc_after_deferred_settlement(
    host: &mut crate::SimHost,
    person_id: &str,
) -> Reply {
    if !is_sandbox_authorized(&host.session, &host.db) {
        return crate::lifecycle::handle_possess_npc(host, person_id);
    }
    let has_deferred = deferred_succession_pid_any_mode(&host.session, &host.db).is_some();
    let snap = has_deferred.then(|| (host.db.clone(), host.session.clone(), host.observer_mode));
    if has_deferred {
        let gd = host.game_data.clone();
        if let Err(msg) = finalize_deferred_succession_inner(
            &mut host.db,
            &mut host.session,
            gd.as_deref(),
            host.year,
            host.season,
            false,
        ) {
            if let Some((db, sess, obs)) = snap {
                (host.db, host.session, host.observer_mode) = (db, sess, obs);
            }
            return err("ledger_invariant", msg);
        }
    }
    let mut reply = crate::lifecycle::handle_possess_npc(host, person_id);
    if matches!(reply, Reply::Error { .. }) {
        if let Some((db, sess, obs)) = snap {
            (host.db, host.session, host.observer_mode) = (db, sess, obs);
        }
        return reply;
    }
    if let Reply::ActionAck {
        ref mut state_hash, ..
    } = reply
    {
        if let Some(obs) = host.db.world.w_observer_state.as_mut() {
            obs.shift_remove(DETACHED_ORIGINAL_PID_KEY);
            obs.shift_remove(DETACHED_ORIGINAL_MODE_KEY);
        }
        host.recompute_sim_hash();
        *state_hash = U64Str::from_u64(host.state_hash());
    }
    reply
}

/// Dispatches `T-101` `Command::WorldMiscOp` verbs (`reclaim_original_body`, `return_to_god_view`,
/// `finalize_deferred_succession`).
pub(crate) fn handle_observer_reclaim_misc_op(op: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    match op.trim() {
        "reclaim_original_body" => reclaim_original_body(ctx),
        "return_to_god_view" => {
            if ctx.session.player_id.trim().is_empty() {
                return err("already_in_god_view", "Already in Observer / God View.");
            }
            if !is_sandbox_authorized(ctx.session, ctx.db) {
                return err(
                    "not_temporary_incarnation",
                    "Return to God View is for Sandbox incarnations; use Detach to Observer instead.",
                );
            }
            crate::actions::observer::set_observer_mode(true, true, ctx)
        }
        "finalize_deferred_succession" => {
            match finalize_deferred_succession(
                ctx.db,
                ctx.session,
                ctx.game_data,
                ctx.year,
                ctx.season,
            ) {
                Ok(true) => ack(
                    "finalize_deferred_succession",
                    "Deferred succession estate finalized.".to_owned(),
                ),
                Ok(false) => err(
                    "no_deferred_succession",
                    "No deferred Continue succession is open.",
                ),
                Err(msg) => err("ledger_invariant", msg),
            }
        }
        other => err("unknown_world_misc_op", format!("Unknown op '{other}'.")),
    }
}

/// Cancels sealing jobs, cleans up auction bids, re-anchors Natal Treasure nourishment, and
/// records the living original host during living detach (`RC16-5A-32` & `T-101`).
pub(crate) fn prepare_living_detach_host(
    db: &mut WorldDb,
    session: &SessionState,
    prev: PersonId,
    abs_season: i64,
    year: i32,
) {
    let _ = crate::actions::refining::cancel_sealing_job_inner(db, prev);
    let _ = cleanup_for_detach(db, prev);
    if let Some(p) = db.people.get_mut(prev)
        && p.natal_item_id.as_deref().is_some_and(|s| !s.is_empty())
    {
        let cur_seasons = p.natal_seasons.unwrap_or(0.0).round().max(0.0) as i64;
        let paused = p.natal_paused.unwrap_or(false)
            || p.extras.get("natal_paused").and_then(Value::as_bool) == Some(true);
        p.natal_base_seasons = Some(cur_seasons);
        p.natal_anchor_season = Some(if paused { -1 } else { abs_season });
        p.natal_seasons = Some(0.0);
    }
    record_living_detach_origin(db, session, prev, year);
}

/// Clears embodied session fields and stamps canonical Observer Mode metadata on detach.
pub(crate) fn finalize_detach_session_state(
    db: &mut WorldDb,
    session: &mut SessionState,
    was_dead: bool,
    keep_continue_estate: bool,
) {
    session.player_id.clear();
    session.life_over = false;
    session.epitaph.clear();
    session.playthrough_status = "observer".to_owned();
    let origin_str = if was_dead { "post_death" } else { "living" };
    db.world
        .w_observer_state
        .get_or_insert_with(Default::default)
        .insert(
            "detached_origin".to_owned(),
            Value::String(origin_str.to_owned()),
        );
    if !keep_continue_estate {
        clear_deferred_continue_succession(db);
    }
    sync_observer_session_mode(db, session, true);
    crate::ticker::helpers::bump_state_revision(db);
}
