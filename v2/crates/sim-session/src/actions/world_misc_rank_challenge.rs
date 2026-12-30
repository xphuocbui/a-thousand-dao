//! Mortal 'Challenge for Rank' eligibility & execution (`T-083`, `RC-W5AR8-01..07`), serving as
//! the single source of truth shared by `views/world_rankings.rs` and `Command::ChallengeForRank`.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::ranking::expected_score;
use sim_core::{IdKey, PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, PersonRecord, RatingRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_world::rating_bg_compile::service::{
    RATING_K_MIN, RATING_K0, RATING_N_HALF, RATING_OFFSET_CAP,
};
use sim_world::ties::{TiesConfig, soft_level};

use crate::actions::combat_settle::{
    PlayerDuelSpec, apply_spar_loss, run_and_settle_friendly_spar,
};
use crate::actions::guards::{highest_open_modal, modal_blocker_code_msg};
use crate::actions::{
    ActionCtx, StoryEventMeta, ack, check_season_budget, commit_season_budget, err,
    parse_person_id, push_story_event_with_meta,
};
use crate::views::fight::CompileGraphs;
use crate::views::is_place_visible;
use crate::views::map_snapshot::can_see_npc_agency;
use crate::views::story::ties_config_from_gd;
use crate::views::world::{build_known_person_context, is_person_known};

/// Default maximum within-realm rank separation permitted for a Challenge for Rank (`T-083`).
pub const RANK_CHALLENGE_MAX_BAND: u32 = 20;
/// Default global cooldown in seasons between consecutive Challenge for Rank bouts (`T-083`).
pub const RANK_CHALLENGE_COOLDOWN_SEASONS: i64 = 2;
/// Default per-opponent cooldown in seasons before challenging the same rival again (`T-083`).
pub const RANK_CHALLENGE_PER_TARGET_CD_SEASONS: i64 = 4;
/// Default season-time AP cost for a formal Challenge for Rank (`T-083`).
pub const RANK_CHALLENGE_AP_COST: f64 = 0.25;
/// Default attitude threshold at or below which an NPC is treated as hostile.
pub const RANK_CHALLENGE_HOSTILE_THRESHOLD: i64 = -30;

/// Optional data-driven challenge tunables read from `session_actions.json:rank_challenge`.
#[derive(Debug, Clone, Copy)]
pub(crate) struct RankChallengeConfig {
    pub max_band: u32,
    pub global_cd: i64,
    pub target_cd: i64,
    pub ap_cost: f64,
    pub hostile_threshold: i64,
}

impl RankChallengeConfig {
    #[must_use]
    pub(crate) fn from_gd(gd: Option<&GameData>) -> Self {
        let sec = gd.and_then(|d| d.session_actions.sections.get("rank_challenge"));
        Self {
            max_band: sec
                .and_then(|s| s.get("max_band"))
                .and_then(DataVal::as_i64)
                .map_or(RANK_CHALLENGE_MAX_BAND, |v| v.clamp(1, 500) as u32),
            global_cd: sec
                .and_then(|s| s.get("cooldown_seasons"))
                .and_then(DataVal::as_i64)
                .map_or(RANK_CHALLENGE_COOLDOWN_SEASONS, |v| v.max(0)),
            target_cd: sec
                .and_then(|s| s.get("opponent_cooldown_seasons"))
                .and_then(DataVal::as_i64)
                .map_or(RANK_CHALLENGE_PER_TARGET_CD_SEASONS, |v| v.max(0)),
            ap_cost: sec
                .and_then(|s| s.get("season_cost"))
                .and_then(DataVal::as_f64)
                .filter(|v| v.is_finite() && *v >= 0.0)
                .unwrap_or(RANK_CHALLENGE_AP_COST),
            hostile_threshold: sec
                .and_then(|s| s.get("hostile_threshold"))
                .and_then(DataVal::as_i64)
                .unwrap_or(RANK_CHALLENGE_HOSTILE_THRESHOLD),
        }
    }
}

/// Optional pre-computed context passed by `build_rankings_query` to avoid per-row scans.
#[derive(Clone, Copy)]
pub(crate) struct RankEligibilityCtx<'a> {
    pub realm_ranks: Option<&'a BTreeMap<u32, u32>>,
    pub known_ctx: Option<&'a (Option<String>, Option<String>, BTreeSet<String>)>,
    pub gd: Option<&'a GameData>,
    pub ties_cfg: Option<&'a TiesConfig>,
}

/// Computed rank metadata returned when a Mortal Challenge for Rank is eligible.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct RankChallengeEval {
    pub(crate) player_realm_rank: u32,
    pub(crate) target_realm_rank: u32,
    pub(crate) rank_gap: i64,
}

fn snap_01(v: f64) -> f64 {
    gmath::round(v * 10.0) / 10.0
}

fn is_rankable(p: &PersonRecord, rec: &RatingRecord) -> bool {
    p.alive
        && !p.is_beast
        && rec.state.as_deref() != Some("gone")
        && p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
}

fn rating_total(rec: &RatingRecord) -> f64 {
    rec.base
        .filter(|v| v.is_finite())
        .map(|b| b + rec.offset.filter(|v| v.is_finite()).unwrap_or(0.0))
        .or_else(|| rec.prev.filter(|v| v.is_finite()))
        .filter(|v| v.is_finite())
        .unwrap_or(0.0)
}

/// Computes authoritative 1-based rankings within `realm_index`, matching `world_rankings.rs`
/// tie-breaking (`raw_elo DESC, matches DESC, age DESC, pid ASC numeric`).
#[must_use]
pub(crate) fn compute_realm_ranks(db: &WorldDb, realm_index: i64) -> BTreeMap<u32, u32> {
    let mut entries: Vec<(f64, u32, f64, PersonId)> = Vec::new();
    for (key, rec) in db.ratings.iter() {
        if key.starts_with('~') {
            continue;
        }
        let Ok(pid) = key.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.realm_index != realm_index || !is_rankable(p, rec) {
            continue;
        }
        entries.push((
            rating_total(rec),
            rec.n.unwrap_or(0).max(0) as u32,
            if p.age.is_finite() { p.age } else { 0.0 },
            pid,
        ));
    }
    entries.sort_by(|a, b| {
        b.0.total_cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.total_cmp(&a.2))
            .then_with(|| a.3.cmp_numeric(b.3))
    });
    entries
        .into_iter()
        .enumerate()
        .map(|(idx, (_, _, _, pid))| (pid.get(), (idx + 1) as u32))
        .collect()
}

/// Returns `true` when `a` and `b` share an active blood feud, non-decayed live `enmity` soft tie
/// (`kind == "enmity" && soft_level > 0`), or finite attitude `<= hostile_threshold` (`RC-W5AR8-04`).
#[must_use]
pub(crate) fn is_hostile_pair(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    abs_season: i64,
    ties_cfg: &TiesConfig,
    hostile_threshold: i64,
) -> bool {
    let (a_str, b_str) = (a.to_string(), b.to_string());
    for &tid in db.ties_by_person(a) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let matches_pair = (tie.a == a_str && tie.b == b_str) || (tie.a == b_str && tie.b == a_str);
        if !matches_pair {
            continue;
        }
        let has_feud = match tie.feud.as_ref() {
            Some(Value::Object(map)) => !map.is_empty(),
            Some(Value::Bool(flag)) => *flag,
            Some(Value::String(s)) => !s.trim().is_empty(),
            _ => false,
        };
        if has_feud {
            return true;
        }
        if tie
            .soft
            .as_ref()
            .and_then(|v| v.get("kind"))
            .and_then(Value::as_str)
            == Some("enmity")
            && soft_level(ties_cfg, tie, abs_season) > 0
        {
            return true;
        }
    }
    db.people
        .get(b)
        .and_then(|p| p.attitude.as_ref().and_then(Value::as_f64))
        .filter(|v| v.is_finite())
        .is_some_and(|att| att <= hostile_threshold as f64)
}

/// Evaluates whether the active Mortal player may formally challenge `target_pid` for rank.
/// Enforces exact `guards.rs` precedence and Mortal FoW before hostility (`RC-W5AR8-05`/`06`).
pub(crate) fn evaluate_rank_challenge_eligibility(
    db: &WorldDb,
    session: &SessionState,
    is_observer: bool,
    target_pid: PersonId,
    abs_season: i64,
    extra: RankEligibilityCtx<'_>,
) -> Result<RankChallengeEval, &'static str> {
    if is_observer {
        return Err("observer_mode");
    }
    if session.life_over
        || (session.playthrough_status == "ended" && !session.player_id.trim().is_empty())
    {
        return Err("life_over");
    }
    if session.player_id.trim().is_empty() {
        return Err("no_player");
    }
    let Some(player_pid) = parse_person_id(&session.player_id) else {
        return Err("no_player");
    };
    let Some(player) = db.people.get(player_pid) else {
        return Err("no_player");
    };
    if !player.is_player && db.ledger.player_id() != Some(player_pid) {
        return Err("no_player");
    }
    if !player.alive {
        return Err("life_over");
    }
    if let Some(modal) = highest_open_modal(session, db) {
        return Err(modal_blocker_code_msg(modal).0);
    }
    if player.is_beast {
        return Err("player_unavailable");
    }
    if player.extras.get("ascended").and_then(Value::as_bool) == Some(true) {
        return Err("player_ascended");
    }
    if target_pid == player_pid {
        return Err("self");
    }
    let Some(target) = db.people.get(target_pid) else {
        return Err("opponent_not_found");
    };
    if !target.alive
        || target.is_beast
        || target.extras.get("ascended").and_then(Value::as_bool) == Some(true)
    {
        return Err("opponent_unavailable");
    }
    // Enforce Mortal discovery + place visibility strictly BEFORE hostility checks (`RC-W5AR8-06`).
    let owned_known;
    let kctx = match extra.known_ctx {
        Some(k) => k,
        None => {
            owned_known = build_known_person_context(session, db);
            &owned_known
        }
    };
    let can_see = can_see_npc_agency(target, session, db, extra.gd, abs_season);
    let known = is_person_known(target, &target.id, kctx, can_see);
    let loc_visible = target.location_id.as_deref().is_none_or(|loc| {
        player.location_id.as_deref() == Some(loc)
            || parse_prefixed_id::<PlaceId>("l", loc)
                .and_then(|lid| db.places.get(lid))
                .is_some_and(|pl| is_place_visible(pl, Some(session), db, false))
    });
    if !known || !loc_visible {
        return Err("opponent_unknown");
    }
    if player.realm_index != target.realm_index {
        return Err("different_realm");
    }
    let owned_ranks;
    let ranks = match extra.realm_ranks {
        Some(r) => r,
        None => {
            owned_ranks = compute_realm_ranks(db, player.realm_index);
            &owned_ranks
        }
    };
    let Some(&player_realm_rank) = ranks.get(&player_pid.get()) else {
        return Err("player_unranked");
    };
    let Some(&target_realm_rank) = ranks.get(&target_pid.get()) else {
        return Err("opponent_unranked");
    };
    let cfg = RankChallengeConfig::from_gd(extra.gd);
    let rank_gap = i64::from(player_realm_rank) - i64::from(target_realm_rank);
    if rank_gap.unsigned_abs() > u64::from(cfg.max_band) {
        return Err("out_of_rank_band");
    }
    let owned_ties;
    let ties_cfg = match extra.ties_cfg {
        Some(t) => t,
        None => {
            owned_ties = ties_config_from_gd(extra.gd);
            &owned_ties
        }
    };
    if is_hostile_pair(
        db,
        player_pid,
        target_pid,
        abs_season,
        ties_cfg,
        cfg.hostile_threshold,
    ) {
        return Err("hostile_opponent");
    }
    if let Some(last_s) = player
        .extras
        .get("last_rank_challenge_season")
        .and_then(Value::as_i64)
        && abs_season < last_s + cfg.global_cd
    {
        return Err("challenge_cooldown");
    }
    let target_cd_key = format!("rank_challenge_cd:{target_pid}");
    if let Some(until_s) = player.extras.get(&target_cd_key).and_then(Value::as_i64)
        && abs_season < until_s
    {
        return Err("opponent_cooldown");
    }
    let used_ap = player.season_time_used.unwrap_or(session.season_time_used);
    if used_ap + cfg.ap_cost > 1.0 + 1e-9 {
        return Err("season_spent");
    }
    Ok(RankChallengeEval {
        player_realm_rank,
        target_realm_rank,
        rank_gap,
    })
}

fn humanize_rank_challenge_error(code: &str) -> &'static str {
    match code {
        "observer_mode" => "Rank challenges are only available in Mortal play.",
        "no_player" => "No active character to issue a rank challenge.",
        "life_over" => "You must be alive to issue a rank challenge.",
        "player_unavailable" => "Your character cannot currently issue a rank challenge.",
        "perk_waiting" => "Choose your waiting destiny perk before issuing a rank challenge.",
        "glimpse_waiting" => "Resolve the waiting Dao glimpse before issuing a rank challenge.",
        "tribulation_reward_waiting" => {
            "Claim your tribulation reward before issuing a rank challenge."
        }
        "event_waiting" => "Resolve the waiting event before issuing a rank challenge.",
        "mercy_waiting" => "Decide your defeated foe's fate before issuing a rank challenge.",
        "player_ascended" => "Ascended cultivators stand outside the mortal ladder.",
        "self" => "You cannot challenge yourself.",
        "opponent_not_found" => "Opponent not found.",
        "opponent_unavailable" => "That cultivator cannot accept a rank challenge.",
        "opponent_unknown" => "You do not know this cultivator's current whereabouts.",
        "different_realm" => "Rank challenges require an opponent in the same realm.",
        "player_unranked" => "Wait for your first ratings placement before challenging for rank.",
        "opponent_unranked" => "That cultivator is not currently ranked.",
        "out_of_rank_band" => "Opponent is outside your reachable rank band.",
        "hostile_opponent" => "Hostile rivals require a formal duel, not a ranking challenge.",
        "challenge_cooldown" => "You must wait before issuing another rank challenge.",
        "opponent_cooldown" => "You recently challenged this cultivator.",
        "season_spent" => "Not enough season time remaining for a rank challenge.",
        "combat_compile_failed" => "Could not stage the rank challenge bout; no time was spent.",
        _ => "Rank challenge refused.",
    }
}

fn elo_knobs_from_gd(gd: Option<&GameData>) -> (f64, f64, f64, f64) {
    let cfg = gd.map(|d| &d.combat_rankings.config);
    let num = |k: &str, d: f64| {
        cfg.and_then(|c| c.get(k))
            .and_then(DataVal::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(d)
    };
    (
        num("K_0", RATING_K0),
        num("K_min", RATING_K_MIN),
        num("n_half", RATING_N_HALF).max(1e-9),
        num("offset_cap", RATING_OFFSET_CAP).max(1.0),
    )
}

/// Applies canonical Formulas D Elo offset update matching `RatingBgService::roll_ratings_into_db`
/// (`RC-W5AR8-01`): no `.max(0.0)`, bounded by `±offset_cap`, preserves `rec.base` and canonical
/// `rec.state` (`"rated"|"stale"|"provisional"`), and stamps `rec.id = key`.
fn apply_formula_d_rating_update(
    db: &mut WorldDb,
    player_pid: PersonId,
    target_pid: PersonId,
    realm_index: i64,
    score_p: f64,
    gd: Option<&GameData>,
) {
    let (k_0, k_min, n_half, offset_cap) = elo_knobs_from_gd(gd);
    let (p_key, t_key) = (player_pid.to_string(), target_pid.to_string());
    let p_cur = db.ratings.get(&p_key).map_or(0.0, rating_total);
    let t_cur = db.ratings.get(&t_key).map_or(0.0, rating_total);
    let ea = expected_score(p_cur, t_cur);
    for (key, pid, prev_elo, score, exp) in [
        (p_key, player_pid, p_cur, score_p, ea),
        (t_key, target_pid, t_cur, 1.0 - score_p, 1.0 - ea),
    ] {
        let mut rec = db.ratings.get(&key).cloned().unwrap_or_default();
        if rec.id != key {
            rec.id = key.clone();
        }
        let base = rec.base.filter(|v| v.is_finite()).unwrap_or(prev_elo);
        let off = rec.offset.filter(|v| v.is_finite()).unwrap_or(0.0);
        let n = rec.n.unwrap_or(0).max(0);
        let k = (k_0 / (1.0 + (n as f64) / n_half)).max(k_min);
        let new_off = snap_01((off + k * (score - exp)).clamp(-offset_cap, offset_cap));
        rec.base = Some(base);
        rec.offset = Some(new_off);
        rec.prev = Some(snap_01(prev_elo));
        rec.prev_realm.get_or_insert(realm_index);
        rec.n = Some(n.saturating_add(1));
        rec.realm = Some(realm_index);
        let canonical = matches!(
            rec.state.as_deref(),
            Some("rated" | "stale" | "provisional")
        );
        if !canonical {
            rec.state = Some("rated".to_owned());
        }
        db.ratings.insert(key, rec);
        db.mark_hook_dirty(pid);
    }
}

/// Executes a canonical Mortal Challenge for Rank (`Command::ChallengeForRank` / `WorldMiscOp`).
pub(crate) fn handle_challenge_for_rank(target_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(target_pid) = parse_person_id(target_id.trim()) else {
        return err("opponent_not_found", "Opponent not found.");
    };
    let abs_s = ctx.abs_season();
    let eval = match evaluate_rank_challenge_eligibility(
        ctx.db,
        ctx.session,
        *ctx.observer_mode,
        target_pid,
        abs_s,
        RankEligibilityCtx {
            realm_ranks: None,
            known_ctx: None,
            gd: ctx.game_data,
            ties_cfg: None,
        },
    ) {
        Ok(e) => e,
        Err(code) => return err(code, humanize_rank_challenge_error(code)),
    };
    let Some(player_pid) = parse_person_id(&ctx.session.player_id) else {
        return err(
            "no_player",
            "No active character to issue a rank challenge.",
        );
    };
    let cfg = RankChallengeConfig::from_gd(ctx.game_data);
    let next_ap = match check_season_budget(ctx, player_pid, cfg.ap_cost) {
        Ok(v) => v,
        Err(reply) => return *reply,
    };
    let (player_name, target_name, realm_index) = {
        let Some(p) = ctx.db.people.get(player_pid) else {
            return err("no_player", "Character missing.");
        };
        let Some(t) = ctx.db.people.get(target_pid) else {
            return err("opponent_not_found", "Opponent not found.");
        };
        (p.name.clone(), t.name.clone(), p.realm_index)
    };
    let player_elo = ctx
        .db
        .ratings
        .get(&player_pid.to_string())
        .map_or(0.0, rating_total);
    let target_elo = ctx
        .db
        .ratings
        .get(&target_pid.to_string())
        .map_or(0.0, rating_total);

    let graphs = CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..CompileGraphs::default()
    };
    let score_p: f64 = if let Some(gd) = ctx.game_data {
        let spec = PlayerDuelSpec {
            player_pid,
            opponent_pid: target_pid,
            situation: "foreseen",
            no_heal: false,
            pure_arena: false,
            save_meters: false,
            mark_fight_end_hook: true,
            seed_tag: "rank_challenge",
            ground_tags: &[],
        };
        let Some(duel) = run_and_settle_friendly_spar(ctx.db, gd, graphs, ctx.seed, abs_s, &spec)
        else {
            return err(
                "combat_compile_failed",
                humanize_rank_challenge_error("combat_compile_failed"),
            );
        };
        match duel.result.win_code() {
            "A" => {
                apply_spar_loss(ctx.db, gd, target_pid);
                1.0
            }
            "B" => {
                apply_spar_loss(ctx.db, gd, player_pid);
                0.0
            }
            "flight" => match duel.result.fled_side_str() {
                "a" => 0.0,
                "b" => 1.0,
                _ => 0.5,
            },
            _ => 0.5,
        }
    } else {
        // Deterministic fallback strictly for headless unit tests without `GameData`.
        if player_elo >= target_elo {
            if let Some(p) = ctx.db.people.get_mut(target_pid) {
                p.vitality = (p.vitality - 0.05).max(0.1);
            }
            1.0
        } else {
            if let Some(p) = ctx.db.people.get_mut(player_pid) {
                p.vitality = (p.vitality - 0.05).max(0.1);
            }
            0.0
        }
    };

    commit_season_budget(ctx, player_pid, next_ap);
    if let Some(p) = ctx.db.people.get_mut(player_pid) {
        p.extras
            .insert("last_rank_challenge_season".to_owned(), json!(abs_s));
        p.extras.insert(
            format!("rank_challenge_cd:{target_pid}"),
            json!(abs_s + cfg.target_cd),
        );
    }
    apply_formula_d_rating_update(
        ctx.db,
        player_pid,
        target_pid,
        realm_index,
        score_p,
        ctx.game_data,
    );
    let player_won = score_p > 0.75;
    let is_draw = (score_p - 0.5).abs() < 1e-6;
    if player_won {
        let _ = sim_story::quests::stages::on_defeat_npc(ctx.db, player_pid, target_pid);
    }
    let updated_ranks = compute_realm_ranks(ctx.db, realm_index);
    let new_rank = updated_ranks
        .get(&player_pid.get())
        .copied()
        .unwrap_or(eval.player_realm_rank);
    let is_headline = player_won && (eval.target_realm_rank <= 20 || eval.rank_gap > 0);
    let text = if player_won {
        format!(
            "[[{player_pid}|{player_name}]] defeated [[{target_pid}|{target_name}]] in a rank challenge to claim realm rank #{new_rank}."
        )
    } else if is_draw {
        format!(
            "[[{player_pid}|{player_name}]] fought [[{target_pid}|{target_name}]] to a draw in a rank challenge."
        )
    } else {
        format!(
            "[[{player_pid}|{player_name}]] challenged [[{target_pid}|{target_name}]] for rank and was turned back."
        )
    };
    push_story_event_with_meta(
        ctx,
        StoryEventMeta {
            event_type: "rank_challenge",
            kind: None,
            text,
            text_params: None,
            data: Some(json!({
                "player_won": player_won,
                "draw": is_draw,
                "score": score_p,
                "old_rank": eval.player_realm_rank,
                "new_rank": new_rank,
                "target_rank": eval.target_realm_rank,
            })),
            news: is_headline,
            people: vec![
                Value::String(player_pid.to_string()),
                Value::String(target_pid.to_string()),
            ],
            places: Vec::new(),
        },
    );
    let msg = if player_won {
        format!(
            "Defeated {target_name} in a Challenge for Rank (Realm Rank #{new_rank}, was #{}).",
            eval.player_realm_rank
        )
    } else if is_draw {
        format!("Drew the Challenge for Rank against {target_name} (Realm Rank #{new_rank}).")
    } else {
        format!("Lost the Challenge for Rank against {target_name} (Realm Rank #{new_rank}).")
    };
    ack("challenge_for_rank", msg)
}
