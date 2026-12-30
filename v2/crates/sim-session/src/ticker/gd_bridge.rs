//! `GameData`-to-runtime converters and live `S9_traits` / `S10_news` hooks for `WorldTicker`.

use serde_json::Value;
use sim_combat::compiler::compile_sim_build_json;
use sim_combat::ranking::{PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::Profile;
use sim_core::{EventId, PersonId};
use sim_data::GameData;
use sim_state::WorldDb;
use sim_story::cast_life::{CastArrivalDef, CourtshipArcDef, convert_cast_life};
use sim_story::scripted::{ScriptedEventDef, convert_scripted_events};
use sim_world::NewsEntry;
use sim_world::rating_bg_compile::{PairJob, RatingBudgetConfig, SeasonBatchInput};

use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env_for_ranking, get_or_compile_combat_env_arc,
};

/// Converts loaded `gd.scripted_events` preserving FULL mutations, VI/EN text, and flags.
pub(super) fn scripted_defs_from_gd(gd: &GameData) -> Vec<ScriptedEventDef> {
    convert_scripted_events(gd)
}

/// Converts loaded `gd.cast_life_events` into `(arrivals, courtships)` for `S8_cast_life`.
pub(super) fn cast_life_from_gd(gd: &GameData) -> (Vec<CastArrivalDef>, Vec<CourtshipArcDef>) {
    convert_cast_life(gd)
}

/// Pre-warms the compiled combat library & constants once during `ensure_gd_caches`.
pub(super) fn warm_combat_env(
    gd: &GameData,
) -> Option<(
    std::sync::Arc<sim_combat::types::Constants>,
    std::sync::Arc<sim_combat::compiler::LibraryData>,
)> {
    get_or_compile_combat_env_arc(gd).ok()
}

/// Slices asymmetric `combat_rankings.json` ladders around `k = 0` at `(-k_min) as usize`
/// (index `256` for `k_min = -256, k_max = 416`, NEVER `len / 2 = 336`, `IC-10` / `RC5B-P0-02`).
pub fn slice_gd_combat_ladders(
    gd: &GameData,
    n_realms: usize,
    full_ladder: bool,
) -> Option<(Vec<Vec<f64>>, i32, i32, i32)> {
    if gd.combat_rankings.ladders.len() < n_realms || n_realms == 0 {
        return None;
    }
    let first_len = gd.combat_rankings.ladders[0].len();
    if first_len == 0 {
        return None;
    }
    let rung_div = gd
        .combat_rankings
        .config
        .get("rung_div")
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(32)
        .max(1) as i32;
    let (k_lo, k_hi) = match (
        gd.combat_rankings
            .config
            .get("k_min")
            .and_then(sim_data::DataVal::as_i64),
        gd.combat_rankings
            .config
            .get("k_max")
            .and_then(sim_data::DataVal::as_i64),
    ) {
        (Some(lo), Some(hi)) if hi >= lo && (hi - lo + 1) as usize == first_len => {
            (lo as i32, hi as i32)
        }
        _ => {
            let def_lo = -256_i32;
            let def_hi = 416_i32;
            if (def_hi - def_lo + 1) as usize == first_len {
                (def_lo, def_hi)
            } else {
                let half = ((first_len.saturating_sub(1)) / 2) as i32;
                (-half, (first_len as i32 - 1) - half)
            }
        }
    };
    let (win_lo, win_hi) = if full_ladder {
        (k_lo, k_hi)
    } else {
        (k_lo.max(-16), k_hi.min(16))
    };
    let start_off = (win_lo - k_lo).max(0) as usize;
    let take_len = (win_hi - win_lo + 1).max(0) as usize;
    let mut ladders = Vec::with_capacity(n_realms);
    for row in gd.combat_rankings.ladders.iter().take(n_realms) {
        let sliced: Vec<f64> = row.iter().skip(start_off).take(take_len).copied().collect();
        if sliced.len() != take_len {
            return None;
        }
        ladders.push(sliced);
    }
    Some((ladders, win_lo, win_hi, rung_div))
}

/// Builds the static 5-realm ratings ladder once during `ensure_gd_caches` (zero per-tick rebuilds).
pub fn build_static_ratings_ladder(gd: &GameData) -> Option<sim_combat::ranking::LadderData> {
    let mut ladder_profs = Vec::with_capacity(5);
    let mut ladders = Vec::with_capacity(5);
    let cfg_rung_div = gd
        .combat_rankings
        .config
        .get("rung_div")
        .and_then(sim_data::DataVal::as_i64)
        .map(|v| v.max(1) as i32);
    // RC14-5B-06: always use the full 673-rung ladder (`k ∈ [-256, +416]`), never 33-rung truncation.
    let (k_min, k_max, rung_div) = match slice_gd_combat_ladders(gd, 5, true) {
        Some((sliced, lo, hi, rdiv)) => {
            ladders = sliced;
            (lo, hi, rdiv)
        }
        None => (-8, 8, cfg_rung_div.unwrap_or(16)),
    };
    if let Some(typical) = gd
        .combat_reference_fighters
        .fighters
        .get("typical")
        .filter(|v| !v.is_empty())
        && let Ok((k_base, _lib)) = get_or_compile_combat_env_arc(gd)
    {
        let k = (*k_base).clone();
        for entry in typical.iter().take(5) {
            let val = sim_world::economy::data_val_to_json(entry);
            if let Ok(prof) = compile_sim_build_json(&k, &val) {
                ladder_profs.push(prof);
            }
        }
    }
    if ladder_profs.is_empty() {
        for r in 0..5usize {
            let mult = f64::from((r + 1) as u32);
            ladder_profs.push(Profile {
                realm: r,
                m: 4.0 * mult,
                n_body: 1.5 * mult,
                n_qi: 1.5 * mult,
                ward_pts: 400.0 * mult,
                drain: 0.8,
                block: 18.0,
                stage_mult: 1.0,
                ..Profile::default()
            });
        }
    }
    if ladders.len() < ladder_profs.len() {
        ladders.clear();
        for r in 0..ladder_profs.len() {
            let anchor = gd
                .combat_rankings
                .anchors
                .get(r)
                .copied()
                .unwrap_or(1000.0 + (r as f64) * 20_000.0);
            ladders.push(
                (k_min..=k_max)
                    .map(|rk| anchor + f64::from(rk) * 120.0)
                    .collect(),
            );
        }
    }
    let refs: Vec<&Profile> = ladder_profs.iter().collect();
    build_ladder_data(&refs, ladders, k_min, k_max, rung_div).ok()
}

/// Pre-cached graphs, rule configs, combat env, and ratings ladder passed from `WorldTickerRuntime`.
pub(super) struct CachedRatingsEnv<'a> {
    pub(super) combat_env: Option<(
        &'a sim_combat::types::Constants,
        &'a sim_combat::compiler::LibraryData,
    )>,
    pub(super) ladder: Option<&'a sim_combat::ranking::LadderData>,
    pub(super) dao_graph: Option<&'a sim_rules::dao::tree::DaoDoGraph>,
    pub(super) mastery_idx: Option<&'a sim_rules::dao::mastery::MasteryIndex>,
    pub(super) way_catalog: Option<&'a sim_rules::dao::way::DaoWayCatalog>,
    pub(super) equip_config: Option<&'a sim_rules::items::EquipConfig>,
    pub(super) cong_phap_config: Option<&'a sim_rules::cultivation::cong_phap::CongPhapConfig>,
    pub(super) trait_effects: Option<&'a sim_rules::character::traits::TraitEffects>,
    /// `true` when ticking in observer-only mode (provisional coarse panels apply, `RC15-5B-05`).
    pub(super) observer_mode: bool,
}

/// Resolves `(live_budget, panel_budget_share)` for live rating batches (`RC16-5B-07`,
/// oracle `season_batch.gd:571-574` / `rating_service.gd:1588`).
pub(crate) fn resolve_rating_budget_cfg(gd: &GameData, observer_mode: bool) -> (usize, f64) {
    if observer_mode {
        let r = &gd.observer_mode.ratings;
        let b_min = r
            .get("budget_min")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(2_000)
            .max(1);
        let b_max = r
            .get("budget_max")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(20_000)
            .max(b_min);
        let raw = r
            .get("observer_season_fight_budget")
            .and_then(sim_data::DataVal::as_i64)
            .unwrap_or(2_400);
        let budget = raw.clamp(b_min, b_max) as usize;
        let share = r
            .get("observer_panel_budget_share")
            .and_then(sim_data::DataVal::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(0.65)
            .clamp(0.0, 1.0);
        return (budget, share);
    }
    let budget = gd
        .combat_rankings
        .config
        .get("season_fight_budget")
        .and_then(sim_data::DataVal::as_i64)
        .map_or(2_400, |v| v.max(100) as usize);
    let share = gd
        .combat_rankings
        .config
        .get("panel_budget_share")
        .and_then(sim_data::DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(0.50)
        .clamp(0.0, 1.0);
    (budget, share)
}

/// Selects Winter ratings panel IDs: always prioritizes active player and dirty/breakthrough cast
/// ahead of the rotating tail sized from live budget config (`RC14-5B-29`, `RC16-5B-07`).
pub(super) fn select_live_ratings_batch_ids(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    abs_s: i64,
    period: u32,
    observer_mode: bool,
) -> Vec<PersonId> {
    if panel_ids.is_empty() {
        return Vec::new();
    }
    let (cfg_budget, _) = resolve_rating_budget_cfg(gd, observer_mode);
    let tail_cap = (((cfg_budget as i64) / 3_000).clamp(8, 24) as usize).min(panel_ids.len());
    let mut selected: Vec<PersonId> = Vec::with_capacity(tail_cap + 9);
    // 1. Always include active living non-beast player first (never rotated off).
    for &pid in panel_ids {
        if db
            .people
            .get(pid)
            .is_some_and(|p| p.alive && !p.is_beast && p.is_player)
            && !selected.contains(&pid)
        {
            selected.push(pid);
        }
    }
    // 2. Always prioritize unrated or realm-changed cast members (up to 8 per Winter).
    let mut dirty_cast = 0usize;
    for &pid in panel_ids {
        if dirty_cast >= 8 {
            break;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.cast_key.is_none() || selected.contains(&pid) {
            continue;
        }
        let rated_realm = db.ratings.get(&pid.to_string()).and_then(|r| r.realm);
        if rated_realm != Some(p.realm_index) {
            selected.push(pid);
            dirty_cast += 1;
        }
    }
    // 3. Rotating tail over remaining panel IDs, one step per batch (`period` = seasons between
    //    batches, so mortal every-season batches never re-rate the same tail, `RC15-5B-19`).
    let period = i64::from(period.max(1));
    let offset = ((abs_s / period).max(0) as usize * tail_cap) % panel_ids.len();
    let mut added_tail = 0usize;
    for step in 0..panel_ids.len() {
        if added_tail >= tail_cap {
            break;
        }
        let pid = panel_ids[(offset + step) % panel_ids.len()];
        if !selected.contains(&pid) {
            selected.push(pid);
            added_tail += 1;
        }
    }
    selected
}

/// Reads the `PanelKnobs` from `combat_rankings.json` (`16/64/8/4/32`, `RC15-5B-05`).
#[must_use]
pub(crate) fn panel_knobs_from_gd(gd: &GameData) -> PanelKnobs {
    let cfg = &gd.combat_rankings.config;
    let int = |k: &str, d: i32| {
        cfg.get(k)
            .and_then(sim_data::DataVal::as_i64)
            .map_or(d, |v| v.clamp(1, i64::from(i32::MAX)) as i32)
    };
    PanelKnobs {
        warm_step: int("warm_step", 16),
        cold_step: int("cold_step", 64),
        probe_fights: int("probe_fights", 8),
        coarse_probe_fights: int("coarse_probe_fights", 4),
        coarse_bracket: int("coarse_bracket", 32),
        prior_games: cfg
            .get("prior_games")
            .and_then(sim_data::DataVal::as_f64)
            .unwrap_or(1.0),
    }
}

/// `observer_mode.json:ratings.observer_provisional_coarse_below_realm` (default `2`).
#[must_use]
pub(crate) fn provisional_coarse_below_realm(gd: &GameData) -> i64 {
    gd.observer_mode
        .ratings
        .get("observer_provisional_coarse_below_realm")
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(2)
}

/// Nearest ladder rung `k` for `rating` on `realm` (`rating_batch` warm-start seed).
#[must_use]
pub(crate) fn nearest_rung(
    ladder: &sim_combat::ranking::LadderData,
    realm: usize,
    rating: f64,
) -> i32 {
    let row = ladder.ladder_row(realm);
    let best = row
        .iter()
        .enumerate()
        .min_by(|a, b| (a.1 - rating).abs().total_cmp(&(b.1 - rating).abs()))
        .map_or(0, |(i, _)| i);
    ladder.k_min + best as i32
}

/// Per-fighter `(coarse, warm, start_k)` for one panel job (`RC15-5B-05`/`-06` shared logic).
#[must_use]
pub(crate) fn panel_mode(
    ladder: &sim_combat::ranking::LadderData,
    rec: Option<&sim_data::RatingRecord>,
    realm: usize,
    coarse: bool,
) -> (bool, bool, i32) {
    let warm = !coarse
        && rec.is_some_and(|r| {
            r.realm == Some(realm as i64) && (r.base.is_some() || r.prev.is_some())
        });
    let start_k = match rec {
        Some(r) if warm => {
            let cur = r
                .base
                .map_or_else(|| r.prev.unwrap_or(0.0), |b| b + r.offset.unwrap_or(0.0));
            nearest_rung(ladder, realm, cur)
        }
        _ => 0,
    };
    (coarse, warm, start_k)
}

/// Builds matchmade per-realm pair jobs from `combat_rankings.json:match_fights/match_window`,
/// capped at `cap` jobs so live ticks stay fast (`RC15-5B-05`).
#[must_use]
pub(crate) fn matchmade_pair_jobs(
    gd: &GameData,
    panel_jobs: &[PanelJobIn],
    cap: usize,
) -> Vec<PairJob> {
    let cfg = &gd.combat_rankings.config;
    let per_realm: Vec<i64> = cfg
        .get("match_fights")
        .and_then(sim_data::DataVal::as_list)
        .map(|l| l.iter().filter_map(sim_data::DataVal::as_i64).collect())
        .unwrap_or_else(|| vec![2, 4, 4, 0, 0]);
    let window = cfg
        .get("match_window")
        .and_then(sim_data::DataVal::as_i64)
        .map_or(5, |v| v.max(1) as usize);
    let mut out: Vec<PairJob> = Vec::new();
    let mut seen = std::collections::BTreeSet::new();
    for (realm, &fights) in per_realm.iter().enumerate() {
        let idxs: Vec<usize> = (0..panel_jobs.len())
            .filter(|&i| panel_jobs[i].realm == realm)
            .collect();
        let n = idxs.len();
        let m = usize::try_from(fights.max(0)).unwrap_or(0).min(window);
        if n < 2 || m == 0 {
            continue;
        }
        for (pos, &a) in idxs.iter().enumerate() {
            for off in 1..=m.min(n - 1) {
                let b = idxs[(pos + off) % n];
                let (lo, hi) = (a.min(b), a.max(b));
                if out.len() >= cap || !seen.insert((lo, hi)) {
                    continue;
                }
                out.push(PairJob {
                    lo_id: panel_jobs[lo].id.clone(),
                    hi_id: panel_jobs[hi].id.clone(),
                    a_idx: lo,
                    b_idx: hi,
                    duel_idx: 0,
                    as_a: true,
                });
            }
        }
    }
    out
}

/// Builds an amortized live `T-1` ratings batch by compiling REAL living `WorldDb` fighters
/// through `compile_person_profile_with_env_for_ranking(..., true)` (`RC14-5B-06`, `RC14-5B-29`).
/// Runs full non-coarse panels with the `combat_rankings.json` knobs; only observer-mode NPCs
/// below `observer_provisional_coarse_below_realm` stay coarse (`RC15-5B-05`).
pub(super) fn build_live_ratings_batch(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    cached: CachedRatingsEnv<'_>,
    seed: u64,
    abs_s: i64,
    period: u32,
) -> Option<SeasonBatchInput> {
    if panel_ids.is_empty() {
        return None;
    }
    let fallback_env;
    let (k, lib) = match cached.combat_env {
        Some(pair) => pair,
        None => {
            fallback_env = get_or_compile_combat_env_arc(gd).ok()?;
            (fallback_env.0.as_ref(), fallback_env.1.as_ref())
        }
    };
    let graphs = CompileGraphs {
        dao_graph: cached.dao_graph,
        mastery_idx: cached.mastery_idx,
        way_catalog: cached.way_catalog,
        equip_config: cached.equip_config,
        cong_phap_config: cached.cong_phap_config,
        trait_effects: cached.trait_effects,
        ..CompileGraphs::default()
    };
    let ladder = match cached.ladder {
        Some(l) => l.clone(),
        None => build_static_ratings_ladder(gd)?,
    };
    let below = provisional_coarse_below_realm(gd);
    let chosen =
        select_live_ratings_batch_ids(db, gd, panel_ids, abs_s, period, cached.observer_mode);
    let mut profiles = Vec::with_capacity(chosen.len());
    let mut panel_jobs = Vec::with_capacity(chosen.len());
    for pid in chosen {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let Ok(prof) = compile_person_profile_with_env_for_ranking(p, db, gd, k, lib, graphs, true)
        else {
            continue;
        };
        let r = prof.realm.min(4);
        let coarse = cached.observer_mode && !p.is_player && (r as i64) < below;
        let (coarse, warm, start_k) =
            panel_mode(&ladder, db.ratings.get(&pid.to_string()), r, coarse);
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: pid.to_string(),
            realm: r,
            warm,
            start_k,
            coarse,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }
    if profiles.is_empty() {
        return None;
    }
    let (live_budget, _) = resolve_rating_budget_cfg(gd, cached.observer_mode);
    let pair_jobs = matchmade_pair_jobs(gd, &panel_jobs, (live_budget / 100).clamp(16, 256));
    Some(SeasonBatchInput {
        season: abs_s,
        game_seed: seed as i64,
        constants: k.clone(),
        ladder,
        profiles,
        pair_jobs,
        panel_jobs,
        knobs: panel_knobs_from_gd(gd),
        budget: RatingBudgetConfig {
            live_budget,
            stress_budget: live_budget.max(6_000),
        },
        stress_mode: false,
    })
}

/// Symmetric conflict map: every id in an `opposed_v2` group conflicts with the rest of the group,
/// and each per-trait `TraitDef.opposed` entry conflicts in both directions (`RC15-5B-03`/`-10`).
#[must_use]
pub(crate) fn trait_conflict_map(
    gd: &GameData,
) -> std::collections::BTreeMap<String, std::collections::BTreeSet<String>> {
    let mut map: std::collections::BTreeMap<String, std::collections::BTreeSet<String>> =
        std::collections::BTreeMap::new();
    let mut link = |a: &str, b: &str| {
        if a != b && !a.is_empty() && !b.is_empty() {
            map.entry(a.to_owned()).or_default().insert(b.to_owned());
            map.entry(b.to_owned()).or_default().insert(a.to_owned());
        }
    };
    for group in &gd.traits_meta.opposed_v2 {
        for a in group {
            for b in group {
                link(a, b);
            }
        }
    }
    for (_, _, td) in gd.traits.iter() {
        for o in &td.opposed {
            link(&td.id, o);
        }
    }
    map
}

/// Real `S9_traits`: expires timed `npc_traits.{gained,coping}` across all living people
/// (`npc_traits.gd:2013-2045`, `RC14-5B-28`), enforces opposed-trait exclusions over every
/// `npc_traits` category plus legacy `p.traits` for all living people, and re-syncs
/// `natal_paused` whenever a gained/coping trait fades (`RC15-5B-10`).
pub(super) fn run_s9_traits(db: &mut WorldDb, gd: Option<&GameData>, abs_s: i64) -> usize {
    let conflicts = gd.map(trait_conflict_map).unwrap_or_default();
    let clash = |kept: &[String], id: &str| {
        conflicts
            .get(id)
            .is_some_and(|set| kept.iter().any(|k| set.contains(k)))
    };
    let mut updated = 0usize;
    let living_ids: Vec<PersonId> = db.living().to_vec();
    let mut dirty_pids = Vec::new();
    let mut natal_sync = Vec::new();
    for pid in living_ids {
        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if !p.alive {
            continue;
        }
        let (mut changed, mut faded) = (false, false);
        if let Some(nt) = p.npc_traits.as_mut() {
            let before = nt.gained.len();
            nt.gained.retain(|e| e.expires < 0 || e.expires > abs_s);
            faded |= nt.gained.len() != before;
            if let Some(cop) = nt.coping.as_ref()
                && !cop.hardened
                && cop.expires >= 0
                && cop.expires <= abs_s
            {
                nt.coping = None;
                faded = true;
            }
        }
        changed |= faded;
        if !conflicts.is_empty() {
            let held: Vec<String> = sim_rules::character::traits::held_traits(p)
                .into_iter()
                .map(|(id, _)| id)
                .collect();
            let mut kept: Vec<String> = Vec::with_capacity(held.len());
            let mut drop_ids: Vec<String> = Vec::new();
            for id in held {
                if clash(&kept, &id) {
                    drop_ids.push(id);
                } else {
                    kept.push(id);
                }
            }
            if let Some(nt) = p.npc_traits.as_mut() {
                for id in &drop_ids {
                    changed |= crate::ticker::helpers_state::remove_trait_everywhere(nt, id);
                }
            }
            // Legacy `p.traits` (strings): same first-wins rule, independent of `npc_traits`.
            let mut kept_legacy: Vec<String> = Vec::new();
            let before = p.traits.len();
            p.traits.retain(|v| {
                let Some(s) = v.as_str() else {
                    return true;
                };
                if clash(&kept_legacy, s) {
                    false
                } else {
                    kept_legacy.push(s.to_owned());
                    true
                }
            });
            changed |= p.traits.len() != before;
        }
        if changed {
            updated += 1;
            dirty_pids.push(pid);
        }
        if faded {
            natal_sync.push(pid);
        }
    }
    for pid in natal_sync {
        let _ = sim_world::build_gen::sync_natal_pause_with_gd(db, gd, pid, abs_s);
    }
    for pid in dirty_pids {
        db.mark_hook_dirty(pid);
    }
    updated
}

/// `observer_mode.json:ratings.observer_rating_stride` (default `4`, never below `1`).
#[must_use]
pub(super) fn observer_rating_stride(gd: &GameData) -> i64 {
    gd.observer_mode
        .ratings
        .get("observer_rating_stride")
        .and_then(sim_data::DataVal::as_i64)
        .map_or(4, |v| v.max(1))
}

/// `S10b_dynamic_ages`: collects season stats + Hoa Than falls, accumulates them and (Spring)
/// runs `tick_annual_spring`, returning every event ID created so they reach the season
/// highlights (`RC15-5B-20`). Same RNG/order as before the signature change.
pub(super) fn run_s10b_dynamic_ages(
    db: &mut WorldDb,
    input: &sim_story::agency::SeasonStatsInput<'_>,
    seed: u64,
    da_cfg: &sim_story::agency::DynamicAgesConfig,
) -> Vec<EventId> {
    let collected = sim_story::agency::collect_season_stats_and_ht_falls(db, input);
    sim_story::agency::accumulate_season(db, &collected.stats);
    let mut ids = collected.event_ids;
    if input.season == 0 {
        ids.extend(sim_story::agency::tick_annual_spring(db, input.year, seed, da_cfg).event_ids);
    }
    ids
}

/// Season highlight cap shared by `S10_news`, `S10b` and `news_to_dtos` (`RC15-5B-35`).
const HIGHLIGHT_CAP: usize = 24;

/// Promotes `news == true` events among `eids` into `ctx.news` (`S10b` highlights). A busy season
/// already at the cap gives up its last ordinary headlines, never these (`RC15-5B-20`).
pub(super) fn push_event_news(db: &WorldDb, eids: &[EventId], ctx: &mut sim_world::TickCtx) {
    let events = eids.iter().filter_map(|&eid| db.events.get(eid));
    let entries: Vec<NewsEntry> = events
        .filter(|ev| ev.news == Some(true) && !ev.text.trim().is_empty())
        .map(|ev| NewsEntry {
            category: ev.event_type.as_deref().unwrap_or("chronicle").to_owned(),
            text_markup: ev.text.clone(),
            entity_ids: ev
                .people
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect(),
        })
        .collect();
    if !entries.is_empty() {
        ctx.news
            .truncate(HIGHLIGHT_CAP.saturating_sub(entries.len()));
        ctx.news.extend(entries);
    }
}

/// Real `S10_news`: merges pre-existing `ctx.news` highlights with newly emitted seasonal
/// `ev.news == true` events, deduplicates by trimmed `text_markup` (keeping the higher
/// `(tier, raw_eid)` entry), sorts by `(tier DESC, raw_eid DESC, orig_idx ASC)`, and caps
/// `ctx.news` to `HIGHLIGHT_CAP` (0 RNG draws, `T-084` / `RC-W4R2-07`). Tier-4/3 headlines
/// always sit at indices `0..` so `#31 S10b` tail-truncation never evicts them.
pub(super) fn run_s10_news(
    db: &WorldDb,
    prev_event_max: u32,
    ctx: &mut sim_world::TickCtx,
) -> usize {
    let next_max = db.events.next_id();
    let mut new_items: Vec<(u8, u32, NewsEntry)> = Vec::new();
    for raw_eid in prev_event_max..next_max {
        let Some(ev) = EventId::from_u32(raw_eid).and_then(|eid| db.events.get(eid)) else {
            continue;
        };
        if ev.news != Some(true)
            || crate::views::story::is_hidden_chronicle(ev)
            || ev.text.trim().is_empty()
        {
            continue;
        }
        let tier = crate::views::story::event_importance_tier(ev, Some(db));
        let cat = ev.event_type.as_deref().unwrap_or("chronicle").to_owned();
        new_items.push((
            tier,
            raw_eid,
            NewsEntry {
                category: cat,
                text_markup: ev.text.clone(),
                entity_ids: ev
                    .people
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect(),
            },
        ));
    }
    if new_items.is_empty() {
        return 0;
    }
    let existing = std::mem::take(&mut ctx.news);
    let base_idx = existing.len();
    let mut dedup: std::collections::BTreeMap<String, (u8, u32, usize, NewsEntry)> =
        std::collections::BTreeMap::new();
    for (idx, entry) in existing.into_iter().enumerate() {
        let key = entry.text_markup.trim().to_owned();
        if key.is_empty() {
            continue;
        }
        let probe = sim_data::EventRecord {
            event_type: Some(entry.category.clone()),
            ..Default::default()
        };
        let tier = crate::views::story::event_importance_tier(&probe, None).max(2);
        dedup.entry(key).or_insert((tier, 0, idx, entry));
    }
    for (n, (tier, raw_eid, entry)) in new_items.into_iter().enumerate() {
        let key = entry.text_markup.trim().to_owned();
        let cand = (tier, raw_eid, base_idx + n, entry);
        match dedup.get_mut(&key) {
            Some(prev) if (cand.0, cand.1) > (prev.0, prev.1) => *prev = cand,
            None => {
                dedup.insert(key, cand);
            }
            _ => {}
        }
    }
    let mut merged: Vec<(u8, u32, usize, NewsEntry)> = dedup.into_values().collect();
    merged.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| a.2.cmp(&b.2))
    });
    merged.truncate(HIGHLIGHT_CAP);
    let mut promoted = 0_usize;
    for (_, raw_eid, _, entry) in merged {
        if raw_eid > 0 {
            promoted += 1;
        }
        ctx.news.push(entry);
    }
    promoted
}

#[cfg(test)]
mod s10_news_tests {
    use super::*;
    use sim_data::EventRecord;

    #[test]
    fn t084_run_s10_news_prioritizes_macro_and_major_over_routine_chatter() {
        let mut db = WorldDb::new();
        let start_max = db.events.next_id();
        for i in 1..=30_u32 {
            let Some(id) = EventId::from_u32(i) else {
                continue;
            };
            db.upsert_event(
                id,
                EventRecord {
                    id: id.to_string(),
                    year: 1200,
                    season: 1,
                    event_type: Some("routine_chatter".to_owned()),
                    news: Some(true),
                    text: format!("Routine news #{i}"),
                    ..EventRecord::default()
                },
            );
        }
        if let Some(e31) = EventId::from_u32(31) {
            db.upsert_event(
                e31,
                EventRecord {
                    id: "e31".to_owned(),
                    year: 1200,
                    season: 1,
                    event_type: Some("divine_intervention".to_owned()),
                    news: Some(true),
                    text: "Divine thunder struck the mountain.".to_owned(),
                    ..EventRecord::default()
                },
            );
        }
        if let Some(e32) = EventId::from_u32(32) {
            db.upsert_event(
                e32,
                EventRecord {
                    id: "e32".to_owned(),
                    year: 1200,
                    season: 1,
                    event_type: Some("era_shift".to_owned()),
                    news: Some(true),
                    text: "The Age of Golden Dawn began.".to_owned(),
                    ..EventRecord::default()
                },
            );
        }
        let mut ctx = sim_world::TickCtx {
            year: 1200,
            season: 1,
            abs_season: 4801,
            seed: 1,
            player_id: None,
            observer_only: true,
            news: Vec::new(),
        };
        let added = run_s10_news(&db, start_max, &mut ctx);
        assert_eq!(added, HIGHLIGHT_CAP);
        assert_eq!(ctx.news.len(), HIGHLIGHT_CAP);
        assert_eq!(ctx.news[0].text_markup, "The Age of Golden Dawn began.");
        assert_eq!(
            ctx.news[1].text_markup,
            "Divine thunder struck the mountain."
        );
    }

    #[test]
    fn reg_w4r2_07_run_s10_news_preserves_existing_dedups_and_shields_tier4_from_s10b() {
        let mut db = WorldDb::new();
        let start_max = db.events.next_id();
        // 28 routine Tier-1 news events + 1 duplicate of existing headline + 1 hidden chronicle + 1 Tier-4 macro.
        for i in 1..=28_u32 {
            if let Some(id) = EventId::from_u32(i) {
                db.upsert_event(
                    id,
                    EventRecord {
                        id: id.to_string(),
                        year: 1200,
                        season: 1,
                        event_type: Some("routine_chatter".to_owned()),
                        news: Some(true),
                        text: format!("Routine news #{i}"),
                        ..EventRecord::default()
                    },
                );
            }
        }
        if let Some(e29) = EventId::from_u32(29) {
            db.upsert_event(
                e29,
                EventRecord {
                    id: "e29".to_owned(),
                    year: 1200,
                    season: 1,
                    event_type: Some("sect_war".to_owned()),
                    news: Some(true),
                    text: "Pre-existing headline A".to_owned(),
                    ..EventRecord::default()
                },
            );
        }
        if let Some(e30) = EventId::from_u32(30) {
            db.upsert_event(
                e30,
                EventRecord {
                    id: "e30".to_owned(),
                    year: 1200,
                    season: 1,
                    event_type: Some("hidden".to_owned()),
                    news: Some(true),
                    text: "Secret conspiracy must not surface".to_owned(),
                    data: Some(serde_json::json!({ "secret": true })),
                    ..EventRecord::default()
                },
            );
        }
        if let Some(e31) = EventId::from_u32(31) {
            db.upsert_event(
                e31,
                EventRecord {
                    id: "e31".to_owned(),
                    year: 1200,
                    season: 1,
                    event_type: Some("era_shift".to_owned()),
                    news: Some(true),
                    text: "Continental Era Shift".to_owned(),
                    ..EventRecord::default()
                },
            );
        }
        let mut ctx = sim_world::TickCtx {
            year: 1200,
            season: 1,
            abs_season: 4801,
            seed: 1,
            player_id: None,
            observer_only: true,
            news: vec![
                NewsEntry {
                    category: "chronicle".to_owned(),
                    text_markup: "Pre-existing headline A".to_owned(),
                    entity_ids: Vec::new(),
                },
                NewsEntry {
                    category: "sect".to_owned(),
                    text_markup: "Pre-existing headline B".to_owned(),
                    entity_ids: Vec::new(),
                },
            ],
        };
        let _ = run_s10_news(&db, start_max, &mut ctx);
        assert_eq!(ctx.news.len(), HIGHLIGHT_CAP);
        // Tier-4 headlines sit at the head (index 0, 1) ahead of pre-existing Tier-2 B and routine Tier-1.
        assert_eq!(ctx.news[0].text_markup, "Continental Era Shift");
        assert_eq!(ctx.news[1].text_markup, "Pre-existing headline A");
        assert_eq!(ctx.news[2].text_markup, "Pre-existing headline B");
        // Duplicate text_markup appears exactly once, and hidden chronicle is absent.
        assert_eq!(
            ctx.news
                .iter()
                .filter(|n| n.text_markup == "Pre-existing headline A")
                .count(),
            1
        );
        assert!(
            ctx.news
                .iter()
                .all(|n| !n.text_markup.contains("Secret conspiracy"))
        );

        // Simulate `#31 S10b` pushing 2 dynamic-ages highlights via `push_event_news` (tail truncation):
        // Tier-4 headlines at indices 0..1 MUST survive untouched!
        let mut s10b_ids = Vec::new();
        for (idx, eid_raw) in [32_u32, 33_u32].into_iter().enumerate() {
            if let Some(eid) = EventId::from_u32(eid_raw) {
                db.upsert_event(
                    eid,
                    EventRecord {
                        id: eid.to_string(),
                        year: 1200,
                        season: 1,
                        event_type: Some("dynamic_era_shift".to_owned()),
                        news: Some(true),
                        text: format!("S10b Age highlight #{idx}"),
                        ..EventRecord::default()
                    },
                );
                s10b_ids.push(eid);
            }
        }
        push_event_news(&db, &s10b_ids, &mut ctx);
        assert_eq!(ctx.news.len(), HIGHLIGHT_CAP);
        assert_eq!(ctx.news[0].text_markup, "Continental Era Shift");
        assert_eq!(ctx.news[1].text_markup, "Pre-existing headline A");
        assert_eq!(ctx.news[2].text_markup, "Pre-existing headline B");
        assert_eq!(
            ctx.news[HIGHLIGHT_CAP - 1].text_markup,
            "S10b Age highlight #1"
        );
    }
}
