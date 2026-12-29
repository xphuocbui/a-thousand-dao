//! Persistent transient runtime caches held by `SimHost` across seasonal ticks.

use std::sync::Arc;

use sim_core::PersonId;
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};
use sim_story::agency::{AgencyConfig, DynamicAgesConfig, TravelCostMatrix, config_loader};
use sim_story::cast_life::{CastArrivalDef, CourtshipArcDef};
use sim_story::events::EventEngine;
use sim_story::scripted::ScriptedEventDef;
use sim_world::ActorClaims;
use sim_world::demographics::admission::AdmissionConfig;
use sim_world::demographics::duels::DuelConfig;
use sim_world::demographics::s2_people::S2Config;
use sim_world::economy::{EconomyConfig, economy_config_from_gd, init_economy_from_gd};
use sim_world::provinces::init_province_configs_from_gd;
use sim_world::pruning::PruneConfig;
use sim_world::rating_bg_compile::{RatingBgService, RatingBudgetConfig};
use sim_world::sects::economy::init_sect_economy_from_gd;
use sim_world::sects::politics::S3Config;
use sim_world::ties::ties_ops::TiesConfig;

use crate::host_graph_cache::HostGraphCache;
use crate::views::fight::fight_compile::CompileGraphs;

use super::gd_bridge::{
    build_static_ratings_ladder, cast_life_from_gd, scripted_defs_from_gd, warm_combat_env,
};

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
    pub graph_cache: Arc<HostGraphCache>,
    pub cached_travel_matrix: Option<Arc<TravelCostMatrix>>,
    pub cached_travel_matrix_epoch: u64,
    pub cached_combat_env: Option<(
        Arc<sim_combat::types::Constants>,
        Arc<sim_combat::compiler::LibraryData>,
    )>,
    pub cached_ratings_ladder: Option<Arc<sim_combat::ranking::LadderData>>,
    pub caches_initialized: bool,
    /// When `true` (e.g. headless soak with `ratings_mode == "off"`), suppresses live rating batches (`RC16-5B-07`).
    pub suppress_live_ratings: bool,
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
            graph_cache: Arc::new(HostGraphCache::empty()),
            cached_travel_matrix: None,
            cached_travel_matrix_epoch: u64::MAX,
            cached_combat_env: None,
            cached_ratings_ladder: None,
            caches_initialized: false,
            suppress_live_ratings: false,
        }
    }
}

impl WorldTickerRuntime {
    pub(super) fn ensure_gd_caches(&mut self, gd: &GameData) {
        if self.caches_initialized {
            return;
        }
        init_economy_from_gd(gd);
        init_province_configs_from_gd(gd);
        init_sect_economy_from_gd(gd);
        // RC15-5B-05 (`IC-W15-M2-04`): real `data_version`, Elo knobs and panel budget share.
        self.rating_service.configure_from_gd(gd);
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
        if !self.graph_cache.has_game_data() && self.graph_cache.dao_graph().is_none() {
            self.graph_cache = Arc::new(HostGraphCache::from_borrowed_gd(gd));
        }
        // R2-10 P0-1: keep `way_catalog` strictly lazy in `HostGraphCache` (`OnceLock`).
        self.s2_cfg = S2Config::from_game_data(gd);
        self.adm_cfg = AdmissionConfig::from_game_data(gd);
        self.s3_cfg.admission = self.adm_cfg.clone();
        self.duel_cfg = DuelConfig::from_game_data(gd);
        self.ties_cfg = TiesConfig::from_game_data(gd);
        self.prune_cfg = PruneConfig::from_game_data(gd);
        if !gd.npc_agency.ambitions.is_empty() || !gd.npc_agency.config.is_empty() {
            self.agency_cfg = config_loader::agency_config_from_game_data(gd);
        }
        if !gd.dynamic_ages.config.is_empty() {
            self.da_cfg = config_loader::dynamic_ages_config_from_game_data(gd);
        }
        if self.cached_combat_env.is_none() {
            self.cached_combat_env = warm_combat_env(gd);
        }
        if self.cached_ratings_ladder.is_none() {
            self.cached_ratings_ladder = build_static_ratings_ladder(gd).map(Arc::new);
        }
        self.caches_initialized = true;
    }

    /// Atomically replaces the shared [`HostGraphCache`] and clears all `GameData`-derived
    /// ticker caches so `attach_game_data` never leaves stale graphs/configs behind (`T-125`).
    pub(crate) fn reset_for_game_data(&mut self, cache: Arc<HostGraphCache>) {
        self.graph_cache = cache;
        self.caches_initialized = false;
        self.cached_econ_cfg = None;
        self.cached_scripted_defs.clear();
        self.cached_cast_arrivals.clear();
        self.cached_cast_courtships.clear();
        self.cached_travel_matrix = None;
        self.cached_travel_matrix_epoch = u64::MAX;
        self.cached_combat_env = None;
        self.cached_ratings_ladder = None;
    }

    /// Shares the host-owned `Arc<HostGraphCache>` with `WorldTickerRuntime` (`T-125`).
    pub(crate) fn share_host_cache(&mut self, cache: Arc<HostGraphCache>) {
        self.graph_cache = cache;
    }

    /// Re-hydrates all ephemeral runtime state (`GameData` caches, `ActorClaims`, and pending
    /// Winter `RatingBatchState`) after a TTD2 load, Godot JSON import, or Divine Checkpoint
    /// rollback (`IC-W14-M1-03` / `IC-W14-M3-03`, `RC14-5A-23` / `RC14-5B-16`).
    pub(crate) fn hydrate_after_load(
        &mut self,
        db: &WorldDb,
        session: &SessionState,
        gd: Option<&GameData>,
    ) {
        if let Some(data) = gd {
            self.ensure_gd_caches(data);
        }
        // RC15-5B-25: `seasons_per_year` lives in `cultivation_realms_meta`, not `world_generation`.
        let spy = i64::from(super::helpers::seasons_per_year(gd)).max(1);
        let db_abs = sim_story::story_facts::abs_season_of_db(db);
        let sess_abs = (session.year * spy + session.season).max(0);
        let abs_season = if db_abs > 0 { db_abs } else { sess_abs };
        self.claims = ActorClaims::new();
        let _ = sim_story::agency::hydrate_claims_from_db(db, &mut self.claims, abs_season);
        // Prune any orphaned `owner == "arc"` claim whose `ref_id` is no longer in
        // `w_npc_arcs["active"]` (e.g., closed arcs whose renewal write ran after clear in
        // `arcs_store.rs`), keeping post-load/post-rollback `ActorClaims` bit-exact with live runs.
        if let Some(arcs_map) = db.world.w_npc_arcs.as_ref()
            && let Some(ac) = arcs_map
                .get("actor_claims")
                .and_then(serde_json::Value::as_object)
        {
            let active_ids: std::collections::BTreeSet<&str> = arcs_map
                .get("active")
                .and_then(serde_json::Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(|v| {
                    v.get("arc_id")
                        .or_else(|| v.get("id"))
                        .and_then(serde_json::Value::as_str)
                })
                .collect();
            for (pid_s, entry) in ac {
                let is_arc = entry.get("owner").and_then(serde_json::Value::as_str) == Some("arc");
                let ref_id = entry
                    .get("ref_id")
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or("");
                if is_arc
                    && !ref_id.is_empty()
                    && !active_ids.contains(ref_id)
                    && let Ok(pid) = pid_s.parse::<PersonId>()
                {
                    self.claims.release(pid, Some(ref_id));
                }
            }
        }
        self.rating_service
            .restore_pending_batch(&session.rating_pending);
        self.rating_service.hydrate_active_ratings_from_db(db);
    }
}

pub(super) fn ensure_way_catalog_for_people(
    rt: &mut WorldTickerRuntime,
    gd: &GameData,
    db: &WorldDb,
    pids: &[PersonId],
) {
    let _ = rt.graph_cache.way_catalog_for_people(db, Some(gd), pids);
}

pub(super) fn runtime_graphs(rt: &WorldTickerRuntime) -> CompileGraphs<'_> {
    rt.graph_cache.compile_graphs(false, None)
}
