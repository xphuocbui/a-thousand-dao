//! Live 32-hook `WorldTicker` and Observer loop mirroring `game_session.gd:1550-1866,15455-15495`.
//!
//! Executes every hook in exact [`StepName::ALL`] order (`S0_auctions` -> `S0_pre_tick` ->
//! `S1..S11_prune`). `S8_3_agency` takes zero `session.rng` draws (compile-time ADR-0017).

pub(crate) mod gd_bridge;
pub(crate) mod helpers;
pub(crate) mod helpers_cycles;
pub(crate) mod helpers_state;
pub(crate) mod lineage_boot;
mod observer_pause;
pub(crate) mod retreat_wake;
mod runtime;
pub(crate) mod turn_verbs;

use gd_bridge::{
    build_live_ratings_batch, observer_rating_stride, push_event_news, resolve_rating_budget_cfg,
    run_s9_traits, run_s10_news, run_s10b_dynamic_ages, select_live_ratings_batch_ids,
};
pub use gd_bridge::{build_static_ratings_ladder, slice_gd_combat_ladders};
use helpers::{
    PostTickArgs, abs_season, active_player_id, build_season_audio_cues, collect_new_event_ids,
    collect_npc_beast_ids, detect_blocker, mortal_pre_tick, news_to_dtos, reconcile_post_tick,
    run_s4_admission, seasons_per_year,
};
use helpers_state::{
    bump_state_revision, canonicalize_rating_seed_counts, resolve_observer_rating_anchor,
};
pub use runtime::WorldTickerRuntime;
use runtime::{ensure_way_catalog_for_people, runtime_graphs};

use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{AudioCue, NewsRowDto, ObserverPauseEventDto, PendingBlockerDto};
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::GameData;
use sim_state::SessionState;
use sim_state::WorldDb;
use sim_story::agency::{SeasonStatsInput, TravelCostMatrix, tick_s8_3_agency_with_matrix};
use sim_story::cast_life::{
    tick_s8_cast_life, tick_s8_living_era, tick_s8_marriages, tick_s8_natal_sync,
};
use sim_story::events::{tick_s8_claims_prepass, tick_s8_event_engine};
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::interaction::tick_s8_interaction;
use sim_story::scripted::tick_s8_scripted;
use sim_world::auctions::{auto_resolve_open_auctions, tick_world_season};
use sim_world::demographics::apply_s2_build_growth_cached;
use sim_world::demographics::beasts::{run_s4b_beasts_with_data, run_s6_beasts};
use sim_world::demographics::duels::run_s5_duels;
use sim_world::demographics::s2_people::run_s2_people_with_gd;
use sim_world::economy::{economy_config, s1_begin_season, s7_economy, try_s7a_money};
use sim_world::provinces::{
    cave_abode, map_change::s6_map_change, map_production::s6_map_prod,
    provinces_season::s6_provinces, s2_spring,
};
use sim_world::pruning::s11_prune;
use sim_world::sects::politics::run_s3_sects;
use sim_world::ties::tie_tick::run_s8b_ties;
pub use sim_world::{ActorClaims, NewsEntry, StepName, StepObserver, TickCtx};

/// Borrowed inputs for advancing one complete 32-hook season.
pub struct SeasonAdvance<'a, 'g, 'm, 'o> {
    pub year: &'a mut i32,
    pub season: &'a mut u32,
    pub seed: u64,
    pub rng: &'a mut GodotPcg32,
    pub session: &'a mut SessionState,
    pub db: &'a mut WorldDb,
    pub game_data: Option<&'g GameData>,
    pub runtime: &'a mut WorldTickerRuntime,
    pub mode: &'m str,
    pub observer_only: bool,
    pub observer: Option<&'o mut dyn StepObserver>,
}

/// Result emitted after one complete 32-hook season.
#[derive(Debug, Clone)]
pub struct SeasonOutcome {
    pub year: i32,
    pub season: u32,
    pub abs_season: i64,
    pub year_rolled: bool,
    pub rng_state: u64,
    pub money_gap: f64,
    pub blocker: Option<PendingBlockerDto>,
    pub highlights: Vec<NewsRowDto>,
    pub audio_cues: Vec<AudioCue>,
    pub died: bool,
    /// ADR-0007 observer auto-pause triggers fired during this season (`IC-W16-M1-05`).
    pub observer_pause_events: Vec<ObserverPauseEventDto>,
    /// Populated when `try_s7a_money` failed and rolled back cleanly during `#16 S7a_money`.
    pub s7a_money_error: Option<String>,
    /// Known NPCs (ties / `met_player`) who died during this mortal season (`T-057`).
    pub known_deaths: Vec<PersonId>,
    /// Transient flag set when any player abode/work/formation/rent upkeep fell short (`RC-W2C-08`).
    pub upkeep_shortfall: bool,
    /// True when the player hit the pinnacle / level cap during `mortal_pre_tick` (`T-058`).
    pub hit_pinnacle: bool,
}

/// Advances one full season in exact `StepName::ALL` order (Mortal or Observer pipeline).
pub fn execute_season(mut req: SeasonAdvance<'_, '_, '_, '_>) -> SeasonOutcome {
    let spy = seasons_per_year(req.game_data);
    let seed_str = req.seed.to_string();
    let player_id = active_player_id(req.session, req.db, req.observer_only);

    // Ensure GameData-backed runtime caches are warmed once (zero include_str! bypasses).
    if let Some(data) = req.game_data {
        req.runtime.ensure_gd_caches(data);
        if !req.observer_only
            && let Some(pid) = player_id
        {
            ensure_way_catalog_for_people(req.runtime, data, req.db, &[pid]);
        }
    }

    // 1. Mortal pre-tick (techniques -> cultivation -> herbs/abode/errands/stipends/travel -> aging).
    let mut hit_pinnacle = false;
    let mut upkeep_shortfall = false;
    if !req.observer_only
        && let Some(pid) = player_id
    {
        let graphs = runtime_graphs(req.runtime);
        let (pinnacle, pre_shortfall) = mortal_pre_tick(
            req.db,
            req.game_data,
            pid,
            helpers::PreTickArgs {
                mode: req.mode,
                spy,
                year: *req.year,
                season: *req.season,
                seed: req.seed,
                session_time_used: req.session.season_time_used,
                graphs,
                da_cfg: &req.runtime.da_cfg,
                session: &mut *req.session,
            },
        );
        hit_pinnacle = pinnacle;
        upkeep_shortfall |= pre_shortfall;
    }

    // 2. S0_auctions strictly BEFORE season += 1.
    let s_abs_before = abs_season(*req.year, *req.season, spy);
    let mut pre_news: Vec<NewsEntry> = Vec::new();
    let auc_res = auto_resolve_open_auctions(req.db, player_id, s_abs_before);
    for ar in &auc_res {
        if !ar.settled_lots.is_empty() {
            let n = ar.settled_lots.len();
            let place_label = req
                .db
                .auctions
                .iter()
                .find(|(_, a)| a.id == ar.auction_id)
                .and_then(|(_, a)| {
                    sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", &a.place_id)
                        .and_then(|lid| req.db.places.get(lid))
                        .map(|pl| pl.name.clone())
                })
                .unwrap_or_else(|| ar.auction_id.clone());
            let h = sim_core::fnv1a_32_str(&format!(
                "auc:{}:{}:{}",
                ar.auction_id, *req.year, *req.season
            )) as usize;
            let text_markup = match h % 6 {
                0 => format!("{place_label} closed {n} auction lot(s) at the final bell."),
                1 => format!("{place_label} settled {n} prized lot(s) among visiting bidders."),
                2 => format!("{place_label} cleared {n} lot(s) as merchants tallied stones."),
                3 => format!("{place_label} wrapped its seasonal sale across {n} lot(s)."),
                4 => format!("{place_label} sealed {n} lot(s) into the hall ledger."),
                _ => format!("{place_label} concluded bidding on {n} lot(s)."),
            };
            pre_news.push(NewsEntry {
                category: "auction".to_owned(),
                text_markup,
                entity_ids: vec![ar.auction_id.clone()],
            });
        }
    }
    let mut tctx = TickCtx {
        year: *req.year,
        season: *req.season,
        abs_season: s_abs_before,
        seed: req.seed,
        player_id,
        observer_only: req.observer_only,
        news: pre_news,
    };
    if let Some(obs) = req.observer.as_deref_mut() {
        obs.on_step(StepName::S0Auctions, req.db, req.rng, &tctx);
    }

    // 3. Calendar rollover (`season += 1`, wrapping `0..spy` and rolling `year`).
    let mut year_rolled = false;
    *req.season = req.season.saturating_add(1);
    if *req.season >= spy {
        *req.season = 0;
        *req.year = req.year.saturating_add(1);
        year_rolled = true;
    }
    let cur_year = *req.year;
    let cur_season = *req.season;
    let cur_abs = abs_season(cur_year, cur_season, spy);

    req.session.year = i64::from(cur_year);
    req.session.season = i64::from(cur_season);
    req.session.season_time_used = 0.0;
    if !req.observer_only
        && let Some(pid) = player_id
        && let Some(p) = req.db.people.get_mut(pid)
    {
        p.season_time_used = Some(0.0);
        p.heart_demon_used = Some(json!(0.0));
        if p.sealing_exhaustion_seasons > 0 {
            p.sealing_exhaustion_seasons -= 1;
        }
    }

    // Expire event flags prior to yearly/season-start hooks.
    let _ = req.db.event_store.expire_flags(cur_abs);

    // Mortal-only season-start hooks (never executed in Observer `_pass_world_only_season`).
    if !req.observer_only
        && let Some(pid) = player_id
    {
        // Player `on_season_start` runs once during `S8_event_engine` (`tick_s8_event_engine`, `T-061`).
        if cur_season == 0 {
            helpers::pay_player_sect_stipend(req.db, req.game_data, pid);
        }
        if hit_pinnacle
            && let Some(p) = req.db.people.get_mut(pid)
            && let Some(obj) = p
                .player_milestones
                .get_or_insert_with(|| json!({}))
                .as_object_mut()
        {
            obj.insert("reached_pinnacle".to_owned(), Value::Bool(true));
        }
        req.db.mark_hook_dirty(pid);
    }

    // Roll T-1 lag ratings batch into db.ratings and clear persisted `session.rating_pending` (`IC-W14-M1-03`).
    if req
        .runtime
        .rating_service
        .roll_ratings_into_db(req.db, &req.runtime.last_panel_ids)
        .is_some()
    {
        let rolled = std::mem::take(&mut req.session.rating_pending);
        canonicalize_rating_seed_counts(req.db, &rolled);
    }

    // 4. S0_pre_tick (preserve S0_auctions `pre_news` instead of clearing it, S12-P1-02).
    tctx.year = cur_year;
    tctx.season = cur_season;
    tctx.abs_season = cur_abs;
    if let Some(obs) = req.observer.as_deref_mut() {
        obs.on_step(StepName::S0PreTick, req.db, req.rng, &tctx);
    }

    // 5. Execute WorldTicker::tick (S1 .. S11_prune in exact StepName::ALL order).
    let (known_living_before, pre_abode_state) =
        match (!req.observer_only).then_some(player_id).flatten() {
            Some(pid) => (
                retreat_wake::snapshot_known_living_npcs(req.db, pid),
                Some((pid, retreat_wake::snapshot_abode_state(req.db, pid))),
            ),
            None => (Vec::new(), None),
        };
    let pre_season_event_max = req.db.events.next_id();
    let (s8_events, _births, s7a_money_error) = run_world_ticker_steps(
        req.db,
        req.game_data,
        req.rng,
        req.runtime,
        &mut tctx,
        &seed_str,
        req.observer,
    );
    let _ = s8_events;
    if let Some((pid, pre_abode)) = pre_abode_state {
        upkeep_shortfall |= retreat_wake::abode_grade_shortfall(req.db, pid, pre_abode);
    }

    // 6. Post-tick reconciliation (mortal vs observer parity), THEN mortal known-death hooks +
    //    pending-event mirroring strictly when player is still alive (`RC-W2C-06`).
    let mut died = false;
    let graphs = runtime_graphs(req.runtime);
    let econ_cfg = req
        .runtime
        .cached_econ_cfg
        .as_ref()
        .unwrap_or_else(|| economy_config());
    reconcile_post_tick(
        PostTickArgs {
            db: req.db,
            gd: req.game_data,
            session: req.session,
            player_id,
            year: cur_year,
            season: cur_season,
            abs_s: cur_abs,
            spy,
            seed: req.seed,
            seed_str: &seed_str,
            observer_only: req.observer_only,
            graphs,
            ties_cfg: &req.runtime.ties_cfg,
            econ_cfg,
        },
        &mut died,
        &mut upkeep_shortfall,
    );
    let known_deaths = retreat_wake::finalize_mortal_season_events(
        req.db,
        req.session,
        req.runtime.event_engine.as_mut(),
        retreat_wake::FinalizeMortalEventsArgs {
            player_id,
            observer_only: req.observer_only,
            died,
            mode: req.mode,
            known_before: &known_living_before,
            ctx: &tctx,
        },
    );

    // 7. Record T+1 ratings panel IDs and trigger the incremental T-1 lag ratings batch: every
    //    season in mortal mode, every `observer_rating_stride` seasons anchored at
    //    `observer_rating_anchor` in observer-only mode (`season_batch.gd:564-576`, `RC16-5B-07`).
    let stride = req.game_data.map_or(4, observer_rating_stride);
    let ratings_due = if req.runtime.suppress_live_ratings {
        false
    } else if req.observer_only {
        let anchor = resolve_observer_rating_anchor(req.db, cur_abs);
        (cur_abs - anchor).rem_euclid(stride) == 0
    } else {
        true
    };
    let period = if req.observer_only {
        u32::try_from(stride).unwrap_or(1)
    } else {
        1
    };
    if ratings_due && let Some(data) = req.game_data {
        let (_, panel_share) = resolve_rating_budget_cfg(data, req.observer_only);
        req.runtime
            .rating_service
            .set_panel_budget_share(panel_share);
        // R2-03 N23 / R2-05 P1-8: include ALL living non-beast fighters (player & cast first)
        // without truncating past 2,400 before rotating.
        let mut panel_ids: Vec<PersonId> = req
            .db
            .living()
            .iter()
            .copied()
            .filter(|&pid| {
                req.db
                    .people
                    .get(pid)
                    .is_some_and(|p| p.alive && !p.is_beast)
            })
            .collect();
        panel_ids.sort_by(|&a, &b| {
            let prio = |id: PersonId| {
                req.db.people.get(id).map_or(2u8, |p| {
                    if p.is_player {
                        0
                    } else if p.cast_key.is_some() {
                        1
                    } else {
                        2
                    }
                })
            };
            prio(a).cmp(&prio(b)).then_with(|| a.cmp_numeric(b))
        });
        req.runtime.last_panel_ids = panel_ids;
        let batch_ids = select_live_ratings_batch_ids(
            req.db,
            data,
            &req.runtime.last_panel_ids,
            cur_abs,
            period,
            req.observer_only,
        );
        if !batch_ids.is_empty() {
            ensure_way_catalog_for_people(req.runtime, data, req.db, &batch_ids);
        }
        if let Some(batch) = build_live_ratings_batch(
            req.db,
            data,
            &req.runtime.last_panel_ids,
            gd_bridge::CachedRatingsEnv {
                combat_env: req
                    .runtime
                    .cached_combat_env
                    .as_ref()
                    .map(|(k, lib)| (k.as_ref(), lib.as_ref())),
                ladder: req.runtime.cached_ratings_ladder.as_deref(),
                dao_graph: req.runtime.graph_cache.dao_graph(),
                mastery_idx: req.runtime.graph_cache.mastery_index(),
                way_catalog: req.runtime.graph_cache.way_catalog_if_loaded(),
                equip_config: req.runtime.graph_cache.equip_config(),
                cong_phap_config: req.runtime.graph_cache.cong_phap_config(),
                trait_effects: req.runtime.graph_cache.trait_effects(),
                observer_mode: req.observer_only,
            },
            req.seed,
            cur_abs,
            period,
        ) {
            // IC-W14-M1-03 / RC14-5B-06 & RC16-5B-07: capture T-1 snapshot metadata and persist
            // pending batch with explicit `budget` & `panel_budget` telemetry.
            let live_b = batch.budget.live_budget as i64;
            let panel_b = ((batch.budget.live_budget as f64) * panel_share).round() as i64;
            req.runtime
                .rating_service
                .start_ratings_batch_with_db(req.db, &batch);
            let mut exported = req.runtime.rating_service.export_pending_batch();
            exported.budget = live_b;
            exported.panel_budget = panel_b;
            req.session.rating_pending = exported;
        }
    }

    req.session.rng_state = req.rng.state().to_string();
    bump_state_revision(req.db);
    let observer_pause_events = if req.observer_only {
        let pm = pre_season_event_max;
        helpers_cycles::evaluate_observer_milestones_tick(req.db, pm, cur_year, cur_season);
        observer_pause::evaluate_observer_auto_pause(
            req.db,
            &req.session.frontend.observer_auto_pause,
            pm,
        )
    } else {
        Vec::new()
    };

    let money_gap = req.db.ledger_gap();
    let blocker = if req.observer_only {
        None
    } else {
        // RC15-5B-14: `player_id` is living-only, so a corpse is looked up from the session itself.
        detect_blocker(req.session, req.db, req.session.player_id.parse().ok())
    };
    let highlights = news_to_dtos(cur_year, cur_season, &tctx.news, req.db);
    let audio_cues = build_season_audio_cues(cur_season, year_rolled, died, &blocker);

    SeasonOutcome {
        year: cur_year,
        season: cur_season,
        abs_season: cur_abs,
        year_rolled,
        rng_state: req.rng.state(),
        money_gap,
        blocker,
        highlights,
        audio_cues,
        died,
        observer_pause_events,
        s7a_money_error,
        known_deaths,
        upkeep_shortfall,
        hit_pinnacle,
    }
}

fn run_world_ticker_steps(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    rng: &mut GodotPcg32,
    rt: &mut WorldTickerRuntime,
    ctx: &mut TickCtx,
    seed_str: &str,
    mut observer: Option<&mut dyn StepObserver>,
) -> (Vec<EventId>, u64, Option<String>) {
    let year = ctx.year;
    let season = ctx.season;
    let cur_abs = ctx.abs_season;
    let seed = ctx.seed;
    let player_id = ctx.player_id;
    let econ_cfg = rt
        .cached_econ_cfg
        .as_ref()
        .unwrap_or_else(|| economy_config());
    let prev_event_max = db.events.next_id();

    macro_rules! notify {
        ($step:expr) => {
            if let Some(obs) = observer.as_deref_mut() {
                obs.on_step($step, db, rng, ctx);
            }
        };
    }

    // #3 S1
    s1_begin_season(db, year, season, cur_abs);
    notify!(StepName::S1);

    // #4 S2_spring
    if let Some(data) = gd {
        let _ = s2_spring(data, db, rng, ctx);
    }
    if season == 0 {
        // R2-05 P1-9: restock Treasure Pavilion showcases each Spring.
        let _ = sim_world::economy::curate_showcase_yearly(db, year, seed_str);
    }
    notify!(StepName::S2Spring);

    // #5 S2_people + incremental build_gen on_stage_up / on_breakthrough
    // Apply `DynamicAges` era modifiers and live `world:w_storyteller_rules` multipliers to
    // `s2_cfg` without mutating cached base or folding `qi_mult` into `cult_mult` (`RC505-P1-20`).
    let mut s2_cfg = rt.s2_cfg.clone();
    let era_cult = sim_story::agency::active_era_modifier(db, "cult_mult", &rt.da_cfg);
    let era_bt = sim_story::agency::active_era_modifier(db, "bt_mult", &rt.da_cfg);
    s2_cfg.cult_mult = (s2_cfg.cult_mult * era_cult).clamp(0.1, 4.0);
    s2_cfg.breakthrough_mult = (s2_cfg.breakthrough_mult * era_bt).clamp(0.1, 4.0);
    if let Some(rules) = db.world.w_storyteller_rules.as_ref() {
        if let Some(m) = rules.get("mortality_mult").and_then(Value::as_f64)
            && m.is_finite()
        {
            s2_cfg.mortality_mult = (s2_cfg.mortality_mult * m).clamp(0.1, 4.0);
        }
        if let Some(b) = rules.get("breakthrough_mult").and_then(Value::as_f64)
            && b.is_finite()
        {
            s2_cfg.breakthrough_mult = (s2_cfg.breakthrough_mult * b).clamp(0.1, 4.0);
        }
        if let Some(bc) = rules.get("bypass_caps").and_then(Value::as_bool) {
            s2_cfg.bypass_caps = bc;
        }
    }
    let s2_out = run_s2_people_with_gd(db, gd, &s2_cfg, year, season, seed, rng);
    if let (Some(data), Some(graph)) = (gd, rt.graph_cache.dao_graph()) {
        if let Some(bg_cache) = rt.graph_cache.build_gen() {
            let env = sim_world::build_gen::BuildGenEnv {
                graph,
                gd: data,
                cache: bg_cache,
            };
            let refreshed = apply_s2_build_growth_cached(db, env, &s2_out, seed, cur_abs, 2);
            // R2-05 P1-3: refresh combat power with Dao Do graph for every advancing NPC not already refreshed.
            for &pid in s2_out.stage_ups.iter().chain(&s2_out.breakthroughs) {
                if !refreshed.contains(&pid) {
                    let _ = sim_world::build_gen::generator::refresh_power_with_cache(
                        db, pid, graph, data, bg_cache,
                    );
                }
            }
        } else {
            let _ = sim_world::demographics::apply_s2_build_growth(
                db, data, graph, &s2_out, seed, cur_abs, 2,
            );
            for &pid in s2_out.stage_ups.iter().chain(&s2_out.breakthroughs) {
                let _ =
                    sim_world::build_gen::generator::refresh_power_with_graph(db, pid, graph, data);
            }
        }
    }
    notify!(StepName::S2People);

    // #6 S3_sects
    let s3_out = run_s3_sects(
        db,
        &rt.s3_cfg,
        &s2_out.sect_realm_counts,
        year,
        season,
        seed,
        rng,
    );
    let war_deaths = s3_out.as_ref().map_or(0, |o| o.war_deaths);
    notify!(StepName::S3Sects);

    // #7 S4_admission
    run_s4_admission(db, &rt.adm_cfg);
    notify!(StepName::S4Admission);

    // #8 S4b_beasts (reserved AC-LW-19, 0 session.rng draws)
    let _ = run_s4b_beasts_with_data(db, gd, seed, cur_abs);
    notify!(StepName::S4bBeasts);

    // #9 S5_duels
    let _ = run_s5_duels(db, &rt.duel_cfg, year, season, seed, rng);
    notify!(StepName::S5Duels);

    // #10 S6_map_prod
    let _ = s6_map_prod(db, season == 0, true);
    notify!(StepName::S6MapProd);

    // #11 S6_provinces
    let prov_rep = s6_provinces(db, season, year, seed_str);
    ctx.news.extend(prov_rep.news);
    notify!(StepName::S6Provinces);

    // #12 S6_abode
    if let Some(data) = gd {
        let _ = cave_abode::npc_season(data, db, seed_str, cur_abs);
    }
    notify!(StepName::S6Abode);

    // #13 S6_beasts (RC5B-P1-11: always filter player beasts & include `S4b_beasts` spawns).
    if let Some(data) = gd {
        let npc_beasts = collect_npc_beast_ids(db, player_id);
        let _ = run_s6_beasts(db, data, &npc_beasts);
    }
    notify!(StepName::S6Beasts);

    // #14 S6_map_change
    let map_news = s6_map_change(db, year, season, seed_str);
    ctx.news.extend(map_news);
    notify!(StepName::S6MapChange);

    // #15 S7_economy
    let _ = s7_economy(db, econ_cfg, Some(&prov_rep.econ_cache));
    notify!(StepName::S7Economy);

    // #16 S7a_money (6-stage including Stage 4b burn_craft after baskets)
    let s7a_money_error =
        match try_s7a_money(db, econ_cfg, year, season, Some(&prov_rep.econ_cache)) {
            Ok(_) => {
                db.world.extras.shift_remove("w_s7a_money_error");
                None
            }
            Err(err) => {
                let msg = err.to_string();
                let mut rec = sim_core::OrdMap::new();
                rec.insert(
                    "id".to_owned(),
                    Value::String("w_s7a_money_error".to_owned()),
                );
                rec.insert("error".to_owned(), Value::String(msg.clone()));
                rec.insert("year".to_owned(), json!(i64::from(year)));
                rec.insert("season".to_owned(), json!(i64::from(season)));
                rec.insert("rolled_back".to_owned(), Value::Bool(true));
                db.world.extras.insert("w_s7a_money_error".to_owned(), rec);
                Some(msg)
            }
        };
    notify!(StepName::S7aMoney);

    // Refresh auction cadence multiplier independently of `crisis_freq_mult` (`RC505-P1-20`).
    let era_auc = sim_story::agency::active_era_modifier(db, "auction_mult", &rt.da_cfg);
    let st_auc = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|rules| rules.get("auction_mult"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(1.0);
    rt.auction_mult = (era_auc * st_auc).clamp(0.25, 4.0);
    // #17 S7b_auctions (never auto-resolves player-involved open auctions)
    let _ = tick_world_season(db, year, season, seed, player_id, rt.auction_mult);
    notify!(StepName::S7bAuctions);

    // #18 S8_claims_prepass
    let _ = tick_s8_claims_prepass(db, &mut rt.claims, ctx);
    notify!(StepName::S8ClaimsPrepass);

    // #19 S8_interaction
    let _ = tick_s8_interaction(db, ctx);
    notify!(StepName::S8Interaction);

    // #20 S8_event_engine
    let mut s8_event_ids: Vec<EventId> = Vec::new();
    if let Some(ee) = rt.event_engine.as_mut() {
        let ev_res = tick_s8_event_engine(db, ee, rng, ctx);
        s8_event_ids.extend(ev_res.event_ids);
    }
    notify!(StepName::S8EventEngine);

    // #21 S8_scripted (live `world_scripted_events.json`)
    let sc_res = tick_s8_scripted(db, &rt.cached_scripted_defs, rng, &mut rt.claims, ctx);
    s8_event_ids.extend(sc_res.event_ids);
    notify!(StepName::S8Scripted);

    // #22 S8_cast_life (live `cast_life_events.json`)
    let cl_res = tick_s8_cast_life(
        db,
        &rt.cached_cast_arrivals,
        &rt.cached_cast_courtships,
        &mut rt.claims,
        ctx,
    );
    s8_event_ids.extend(cl_res.event_ids);
    notify!(StepName::S8CastLife);

    // #23 S8_living_era
    let era_res = tick_s8_living_era(db, ctx);
    if let Some(eid) = era_res.event_id {
        s8_event_ids.push(eid);
    }
    notify!(StepName::S8LivingEra);

    // #24 S8_evergreen
    let evg_res = tick_s8_evergreen(db, &mut rt.claims, ctx);
    s8_event_ids.extend(evg_res.event_ids);
    notify!(StepName::S8Evergreen);

    // #25 S8_marriages
    let mar_res = tick_s8_marriages(db, rng, ctx);
    s8_event_ids.extend(mar_res.event_ids);
    notify!(StepName::S8Marriages);

    // #26 S8_3_agency (compile-time ZERO session.rng draws per ADR-0017!)
    let mut agency_deaths = 0_u64;
    if let Some(data) = gd {
        let tile_epoch = db.places_tile_epoch();
        if rt.cached_travel_matrix.is_none() || rt.cached_travel_matrix_epoch != tile_epoch {
            rt.cached_travel_matrix = Some(Arc::new(TravelCostMatrix::from_db_with_rules(
                db,
                &data.travel_rules,
            )));
            rt.cached_travel_matrix_epoch = tile_epoch;
        }
        // RC14-5B-05 (`IC-W14-M2-05`): `sim-story/src/agency/arcs.rs` is the sole owner of
        // `arc_tempo_mult`; pass `&rt.agency_cfg` unscaled to avoid squaring (`arc_tempo_mult^2`).
        let ag_res = tick_s8_3_agency_with_matrix(
            db,
            &mut rt.claims,
            &rt.agency_cfg,
            rt.cached_travel_matrix.as_deref(),
            ctx,
        );
        agency_deaths = ag_res.deaths as u64;
    }
    notify!(StepName::S83Agency);

    // #27 S8_natal_sync
    let _ = tick_s8_natal_sync(db, &s8_event_ids, ctx);
    notify!(StepName::S8NatalSync);

    // #28 S8b_ties (7-pass numeric _id_key ordering)
    let _ = run_s8b_ties(db, &rt.ties_cfg, cur_abs);
    notify!(StepName::S8bTies);

    // #29 S9_traits (timed trait fade + opposed-trait exclusions, 0 session.rng draws)
    let _ = run_s9_traits(db, gd, cur_abs);
    notify!(StepName::S9Traits);

    // #30 S10_news (structured season headlines, 0 session.rng draws)
    let _ = run_s10_news(db, prev_event_max, ctx);
    notify!(StepName::S10News);

    // #31 S10b_dynamic_ages
    let season_eids = collect_new_event_ids(db, prev_event_max);
    let s10b_eids = run_s10b_dynamic_ages(
        db,
        &SeasonStatsInput {
            year,
            season,
            births: s2_out.births as u64,
            war_deaths,
            agency_deaths,
            season_event_ids: &season_eids,
        },
        seed,
        &rt.da_cfg,
    );
    push_event_news(db, &s10b_eids, ctx);
    notify!(StepName::S10bDynamicAges);

    // #32 S11_prune (4-season staggered Spring/Summer/Autumn/Winter)
    let _ = s11_prune(db, year, season, cur_abs, player_id, &rt.prune_cfg);
    notify!(StepName::S11Prune);

    (s8_event_ids, s2_out.births as u64, s7a_money_error)
}
