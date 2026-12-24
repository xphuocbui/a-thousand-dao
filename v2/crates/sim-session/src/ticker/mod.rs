//! Live 32-hook `WorldTicker` and Observer loop mirroring `game_session.gd:1550-1866,15455-15495`.
//!
//! Executes every hook in exact [`StepName::ALL`] order (`S0_auctions` -> `S0_pre_tick` ->
//! `S1..S11_prune`). `S8_3_agency` takes zero `session.rng` draws (compile-time ADR-0017).

mod gd_bridge;
mod helpers;
mod helpers_cycles;
pub(crate) mod turn_verbs;

use gd_bridge::{
    build_live_ratings_batch, build_static_ratings_ladder, cast_life_from_gd, run_s9_traits,
    run_s10_news, scripted_defs_from_gd, warm_combat_env,
};
use helpers::{
    PostTickArgs, abs_season, active_player_id, build_season_audio_cues, collect_new_event_ids,
    collect_npc_beast_ids, detect_blocker, mortal_pre_tick, news_to_dtos, reconcile_post_tick,
    run_s4_admission, seasons_per_year,
};

use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{AudioCue, NewsRowDto, PendingBlockerDto};
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::GameData;
use sim_rules::character::traits::{TraitEffects, effects_from_game_data as trait_effects_from_gd};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::items::EquipConfig;
use sim_state::SessionState;
use sim_state::WorldDb;
use sim_story::agency::{
    AgencyConfig, DynamicAgesConfig, SeasonStatsInput, TravelCostMatrix, accumulate_season,
    collect_season_stats_and_ht_falls, config_loader, tick_annual_spring,
    tick_s8_3_agency_with_matrix,
};
use sim_story::cast_life::{
    CastArrivalDef, CourtshipArcDef, tick_s8_cast_life, tick_s8_living_era, tick_s8_marriages,
    tick_s8_natal_sync,
};
use sim_story::events::{EventEngine, tick_s8_claims_prepass, tick_s8_event_engine};
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::interaction::tick_s8_interaction;
use sim_story::scripted::{ScriptedEventDef, tick_s8_scripted};
use sim_world::auctions::{auto_resolve_open_auctions, tick_world_season};
use sim_world::demographics::admission::AdmissionConfig;
use sim_world::demographics::apply_s2_build_growth;
use sim_world::demographics::beasts::{run_s4b_beasts_with_data, run_s6_beasts};
use sim_world::demographics::duels::{DuelConfig, run_s5_duels};
use sim_world::demographics::s2_people::{S2Config, run_s2_people};
use sim_world::economy::{
    EconomyConfig, economy_config, economy_config_from_gd, init_economy_from_gd, s1_begin_season,
    s7_economy, s7a_money,
};
use sim_world::provinces::{
    cave_abode, init_province_configs_from_gd, map_change::s6_map_change,
    map_production::s6_map_prod, provinces_season::s6_provinces, s2_spring,
};
use sim_world::pruning::{PruneConfig, s11_prune};
use sim_world::rating_bg_compile::{RatingBgService, RatingBudgetConfig};
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::ties::tie_tick::run_s8b_ties;
use sim_world::ties::ties_ops::TiesConfig;
pub use sim_world::{ActorClaims, NewsEntry, StepName, StepObserver, TickCtx};

/// Persistent transient runtime caches held by `SimHost` across seasonal ticks.
#[derive(Debug, Clone)]
pub struct WorldTickerRuntime {
    pub claims: ActorClaims,
    pub rating_service: RatingBgService,
    pub event_engine: Option<EventEngine>,
    pub s2_cfg: S2Config,
    pub s3_cfg: S3Config,
    pub adm_cfg: AdmissionConfig,
    pub duel_cfg: DuelConfig,
    pub agency_cfg: AgencyConfig,
    pub da_cfg: DynamicAgesConfig,
    pub ties_cfg: TiesConfig,
    pub prune_cfg: PruneConfig,
    pub auction_mult: f64,
    pub last_panel_ids: Vec<PersonId>,
    pub cached_econ_cfg: Option<EconomyConfig>,
    pub cached_scripted_defs: Vec<ScriptedEventDef>,
    pub cached_cast_arrivals: Vec<CastArrivalDef>,
    pub cached_cast_courtships: Vec<CourtshipArcDef>,
    pub cached_dao_graph: Option<Arc<DaoDoGraph>>,
    pub cached_mastery_idx: Option<Arc<MasteryIndex>>,
    pub cached_way_catalog: Option<Arc<DaoWayCatalog>>,
    pub cached_equip_config: Option<Arc<EquipConfig>>,
    pub cached_cong_phap_config: Option<Arc<CongPhapConfig>>,
    pub cached_trait_effects: Option<Arc<TraitEffects>>,
    pub cached_travel_matrix: Option<Arc<TravelCostMatrix>>,
    pub cached_travel_matrix_sig: (u32, usize),
    pub cached_combat_env: Option<(
        Arc<sim_combat::types::Constants>,
        Arc<sim_combat::compiler::LibraryData>,
    )>,
    pub cached_ratings_ladder: Option<Arc<sim_combat::ranking::LadderData>>,
    pub caches_initialized: bool,
}

impl Default for WorldTickerRuntime {
    fn default() -> Self {
        Self {
            claims: ActorClaims::new(),
            rating_service: RatingBgService::new(true, RatingBudgetConfig::default()),
            event_engine: None,
            s2_cfg: S2Config::default(),
            s3_cfg: S3Config::default(),
            adm_cfg: AdmissionConfig::default(),
            duel_cfg: DuelConfig::default(),
            agency_cfg: AgencyConfig::default(),
            da_cfg: DynamicAgesConfig::default(),
            ties_cfg: TiesConfig::default(),
            prune_cfg: PruneConfig::default(),
            auction_mult: 1.0,
            last_panel_ids: Vec::new(),
            cached_econ_cfg: None,
            cached_scripted_defs: Vec::new(),
            cached_cast_arrivals: Vec::new(),
            cached_cast_courtships: Vec::new(),
            cached_dao_graph: None,
            cached_mastery_idx: None,
            cached_way_catalog: None,
            cached_equip_config: None,
            cached_cong_phap_config: None,
            cached_trait_effects: None,
            cached_travel_matrix: None,
            cached_travel_matrix_sig: (0, 0),
            cached_combat_env: None,
            cached_ratings_ladder: None,
            caches_initialized: false,
        }
    }
}

impl WorldTickerRuntime {
    fn ensure_gd_caches(&mut self, gd: &GameData) {
        if self.caches_initialized {
            return;
        }
        init_economy_from_gd(gd);
        init_province_configs_from_gd(gd);
        if !gd.economy.sections.is_empty() {
            self.cached_econ_cfg = Some(economy_config_from_gd(gd));
        }
        if !gd.scripted_events.is_empty() {
            self.cached_scripted_defs = scripted_defs_from_gd(gd);
        } else if let Some(cached) = sim_story::data_cache::get_cached_story_data() {
            self.cached_scripted_defs = cached.scripted_events.clone();
        }
        if !gd.cast_life_events.timed_arrivals.is_empty()
            || !gd.cast_life_events.courtship_arcs.is_empty()
        {
            let (arr, court) = cast_life_from_gd(gd);
            self.cached_cast_arrivals = arr;
            self.cached_cast_courtships = court;
        } else if let Some(cached) = sim_story::data_cache::get_cached_story_data() {
            self.cached_cast_arrivals = cached.cast_arrivals.clone();
            self.cached_cast_courtships = cached.courtship_arcs.clone();
        }
        if !gd.dao_do_map.nodes.is_empty()
            && let Ok(g) = DaoDoGraph::from_map(&gd.dao_do_map)
        {
            self.cached_mastery_idx = Some(Arc::new(MasteryIndex::build(&g, &gd.dao_do_masteries)));
            self.cached_dao_graph = Some(Arc::new(g));
        }
        if !gd.dao_ways.is_empty() {
            self.cached_way_catalog = Some(Arc::new(DaoWayCatalog::from_game_data_unchecked(gd)));
        }
        if !gd.npc_agency.ambitions.is_empty() || !gd.npc_agency.config.is_empty() {
            self.agency_cfg = config_loader::agency_config_from_game_data(gd);
        }
        if !gd.dynamic_ages.config.is_empty() {
            self.da_cfg = config_loader::dynamic_ages_config_from_game_data(gd);
        }
        if self.cached_equip_config.is_none() {
            self.cached_equip_config = Some(Arc::new(EquipConfig::from_game_data(gd)));
        }
        if self.cached_cong_phap_config.is_none() {
            self.cached_cong_phap_config = Some(Arc::new(CongPhapConfig::from_game_data(gd)));
        }
        if self.cached_trait_effects.is_none() && !gd.traits.is_empty() {
            self.cached_trait_effects = Some(Arc::new(trait_effects_from_gd(gd)));
        }
        if self.cached_combat_env.is_none() {
            self.cached_combat_env = warm_combat_env(gd);
        }
        if self.cached_ratings_ladder.is_none() {
            self.cached_ratings_ladder = build_static_ratings_ladder(gd).map(Arc::new);
        }
        self.caches_initialized = true;
    }
}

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
}

/// Advances one full season in exact `StepName::ALL` order (Mortal or Observer pipeline).
pub fn execute_season(mut req: SeasonAdvance<'_, '_, '_, '_>) -> SeasonOutcome {
    let spy = seasons_per_year(req.game_data);
    let seed_str = req.seed.to_string();
    let player_id = active_player_id(req.session, req.db, req.observer_only);

    // Ensure GameData-backed runtime caches are warmed once (zero include_str! bypasses).
    if let Some(data) = req.game_data {
        req.runtime.ensure_gd_caches(data);
    }

    // 1. Mortal pre-tick (techniques -> cultivation -> herbs/abode/errands/stipends/travel -> aging).
    let mut hit_pinnacle = false;
    if !req.observer_only
        && let Some(pid) = player_id
    {
        hit_pinnacle = mortal_pre_tick(
            req.db,
            req.game_data,
            pid,
            helpers::PreTickArgs {
                mode: req.mode,
                spy,
                year: *req.year,
                season: *req.season,
                seed: req.seed,
            },
        );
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
        let p_str = pid.to_string();
        if let Some(ee) = req.runtime.event_engine.as_mut() {
            let _ = ee.on_season_start(req.db, &p_str, cur_year, cur_season, cur_abs);
        }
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

    // Roll T-1 lag ratings batch into db.ratings.
    let _ = req
        .runtime
        .rating_service
        .roll_ratings_into_db(req.db, &req.runtime.last_panel_ids);

    // 4. S0_pre_tick.
    tctx.year = cur_year;
    tctx.season = cur_season;
    tctx.abs_season = cur_abs;
    tctx.news.clear();
    if let Some(obs) = req.observer.as_deref_mut() {
        obs.on_step(StepName::S0PreTick, req.db, req.rng, &tctx);
    }

    // 5. Execute WorldTicker::tick (S1 .. S11_prune in exact StepName::ALL order).
    let (s8_events, _births) = run_world_ticker_steps(
        req.db,
        req.game_data,
        req.rng,
        req.runtime,
        &mut tctx,
        &seed_str,
        req.observer,
    );
    let _ = s8_events;

    // 6. Post-tick reconciliation (mortal vs observer parity).
    let mut died = false;
    reconcile_post_tick(
        PostTickArgs {
            db: req.db,
            gd: req.game_data,
            session: req.session,
            player_id,
            year: cur_year,
            season: cur_season,
            abs_s: cur_abs,
            seed: req.seed,
            seed_str: &seed_str,
            observer_only: req.observer_only,
        },
        &mut died,
    );

    // 7. Record T+1 ratings panel IDs and trigger incremental T-1 lag ratings batch in Winter
    //    (off Spring's annual pruning/production peak).
    if cur_abs % 4 == 3
        && let Some(data) = req.game_data
    {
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
        panel_ids.sort_by(|a, b| a.cmp_numeric(*b));
        panel_ids.truncate(req.runtime.rating_service.budget().live_budget);
        req.runtime.last_panel_ids = panel_ids;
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
                dao_graph: req.runtime.cached_dao_graph.as_deref(),
                mastery_idx: req.runtime.cached_mastery_idx.as_deref(),
                way_catalog: req.runtime.cached_way_catalog.as_deref(),
                equip_config: req.runtime.cached_equip_config.as_deref(),
                cong_phap_config: req.runtime.cached_cong_phap_config.as_deref(),
                trait_effects: req.runtime.cached_trait_effects.as_deref(),
            },
            req.seed,
            cur_abs,
        ) {
            req.runtime.rating_service.start_ratings_batch(&batch);
        }
    }

    // Update session RNG mirror.
    req.session.rng_state = req.rng.state().to_string();

    let money_gap = req.db.ledger_gap();
    let blocker = if req.observer_only {
        None
    } else {
        detect_blocker(req.session, req.db, player_id)
    };
    let highlights = news_to_dtos(cur_year, cur_season, &tctx.news);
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
) -> (Vec<EventId>, u64) {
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
    notify!(StepName::S2Spring);

    // #5 S2_people + incremental build_gen on_stage_up / on_breakthrough
    let s2_out = run_s2_people(db, &rt.s2_cfg, year, season, seed, rng);
    if let (Some(data), Some(graph)) = (gd, rt.cached_dao_graph.as_deref()) {
        let _ = apply_s2_build_growth(db, data, graph, &s2_out, seed, cur_abs, 2);
    }
    notify!(StepName::S2People);

    // #6 S3_sects
    let _s3_out = run_s3_sects(
        db,
        &rt.s3_cfg,
        &s2_out.sect_realm_counts,
        year,
        season,
        seed,
        rng,
    );
    // `S3Outputs` does not yet track combat `war_deaths` separately from `wars_concluded`.
    let war_deaths = 0_u64;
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

    // #13 S6_beasts
    if let Some(data) = gd {
        let mut npc_beasts = s2_out.npc_beasts.clone();
        if npc_beasts.is_empty() {
            npc_beasts = collect_npc_beast_ids(db, player_id);
        }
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
    let _ = s7a_money(db, econ_cfg, year, season, Some(&prov_rep.econ_cache));
    notify!(StepName::S7aMoney);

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
    if gd.is_some() {
        let sig = (db.places.next_id(), db.places.len());
        if rt.cached_travel_matrix.is_none() || rt.cached_travel_matrix_sig != sig {
            rt.cached_travel_matrix = Some(Arc::new(TravelCostMatrix::from_db(db)));
            rt.cached_travel_matrix_sig = sig;
        }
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

    // #29 S9_traits (trait opposed/milestone drift, 0 session.rng draws)
    let _ = run_s9_traits(db, gd, year);
    notify!(StepName::S9Traits);

    // #30 S10_news (structured season headlines, 0 session.rng draws)
    let _ = run_s10_news(db, prev_event_max, ctx);
    notify!(StepName::S10News);

    // #31 S10b_dynamic_ages
    let season_eids = collect_new_event_ids(db, prev_event_max);
    let collected = collect_season_stats_and_ht_falls(
        db,
        &SeasonStatsInput {
            year,
            season,
            births: s2_out.births as u64,
            war_deaths,
            agency_deaths,
            season_event_ids: &season_eids,
        },
    );
    accumulate_season(db, &collected.stats);
    if season == 0 {
        let _ = tick_annual_spring(db, year, seed, &rt.da_cfg);
    }
    notify!(StepName::S10bDynamicAges);

    // #32 S11_prune (4-season staggered Spring/Summer/Autumn/Winter)
    let _ = s11_prune(db, year, season, cur_abs, player_id, &rt.prune_cfg);
    notify!(StepName::S11Prune);

    (s8_event_ids, s2_out.births as u64)
}
