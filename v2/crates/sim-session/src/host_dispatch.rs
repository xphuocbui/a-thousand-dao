//! Extracted `SimHost` view dispatch keeping `host.rs <= 780` non-test LOC.

#[path = "host_summary.rs"]
mod host_summary;

use sim_api::{Reply, U64Str, ViewReq, WireError};

use crate::SimHost;
use crate::views::{
    character as v_char, craft_abode as v_craft, dao as v_dao, dao_node_detail as v_dao_detail,
    fight as v_fight, lifecycle as v_life, observer_god as v_obs, story as v_story,
    world as v_world,
};

impl SimHost {
    pub(crate) fn dispatch_view(&self, view: ViewReq) -> Reply {
        match view {
            ViewReq::HudSummary => Reply::HudSummary {
                season: self.season,
                seed: U64Str::from_u64(self.seed),
                rng_state: U64Str::from_u64(self.rng.state()),
                state_hash: U64Str::from_u64(self.state_hash()),
                audio_cues: Vec::new(),
            },
            ViewReq::FrontendState => Reply::FrontendState {
                frontend: self.frontend.clone(),
            },
            ViewReq::WorldSummary => Reply::WorldSummary(self.world_summary()),
            ViewReq::ProvinceList { offset, limit } => {
                Reply::ProvinceList(self.province_list(offset, limit))
            }
            ViewReq::MapSnapshot { lens } => {
                Reply::MapSnapshot(crate::host_views::build_map_snapshot_with_watched(
                    &crate::host_views::MapSnapshotParams {
                        year: self.year,
                        season: self.season,
                        lens: &lens,
                        locale: &self.settings.locale,
                        observer_mode: self.observer_mode,
                        frontend: &self.frontend,
                        watched_targets: &self.watched_targets,
                        session: &self.session,
                        db: &self.db,
                        game_data: self.game_data.as_deref(),
                    },
                ))
            }
            ViewReq::TooltipDetail { key } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::TooltipDetail(crate::views::tooltips::build_tooltip_detail_with_graph(
                    &key,
                    &self.settings,
                    Some(&self.session),
                    is_obs,
                    &self.db,
                    self.game_data.as_deref(),
                    self.graph_cache.dao_graph(),
                ))
            }
            ViewReq::Settings => Reply::Settings(self.settings.clone()),
            ViewReq::CharacterDetail { person_id } => {
                let graphs = self.cached_compile_graphs_for(person_id.as_deref());
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                match v_char::build_character_detail_for_host(
                    person_id.as_deref(),
                    &self.session,
                    is_obs,
                    &self.settings.locale,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ) {
                    Some(view) => Reply::CharacterDetail(Box::new(view)),
                    None => not_found("no character available in WorldDb"),
                }
            }
            ViewReq::PlayerHudSummary { person_id } => {
                let graphs = self.cached_compile_graphs_for(person_id.as_deref());
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                match crate::views::character_hud::build_player_hud_summary_with_graphs_for(
                    person_id.as_deref(),
                    &self.session,
                    is_obs,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ) {
                    Some(view) => Reply::PlayerHudSummary(Box::new(view)),
                    None => not_found("no character available in WorldDb"),
                }
            }
            ViewReq::Inventory {
                filter,
                category,
                offset,
                limit,
            } => {
                let graphs = self.cached_compile_graphs();
                Reply::Inventory(v_char::build_inventory_with_graphs_for_locale(
                    v_char::InventoryQuery {
                        filter: filter.as_deref(),
                        category: category.as_deref(),
                        offset,
                        limit,
                    },
                    &self.settings.locale,
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ))
            }
            ViewReq::DaoDoState { person_id } => {
                match v_dao::build_dao_do_state_for_host_seed(&v_dao::DaoStateQuery {
                    requested_person_id: person_id.as_deref(),
                    host_seed: self.seed,
                    session: &self.session,
                    db: &self.db,
                    game_data: self.game_data.as_deref(),
                    dao_graph: self.graph_cache.dao_graph(),
                    mastery_idx: self.graph_cache.mastery_index(),
                    way_catalog: self.graph_cache.way_catalog(),
                }) {
                    Some(view) => Reply::DaoDoState(view),
                    None => not_found("no character available for DaoDoState"),
                }
            }
            ViewReq::DaoDoTopology => match self.graph_cache.dao_topology() {
                Some(topo) => Reply::DaoDoTopology(topo.as_ref().clone()),
                None => err_reply(
                    "game_data_not_loaded",
                    "DaoDoTopology requires loaded dao_do_map.json",
                ),
            },
            ViewReq::DaoDoNodeDetail {
                node_id,
                pending_nodes,
                person_id,
            } => {
                let Some(gd) = self.game_data.as_deref() else {
                    return err_reply(
                        "game_data_not_loaded",
                        "DaoDoNodeDetail requires loaded dao_do_map.json",
                    );
                };
                match v_dao_detail::build_dao_do_node_detail(&v_dao_detail::DaoNodeDetailQuery {
                    node_id,
                    pending_nodes: &pending_nodes,
                    requested_person_id: person_id.as_deref(),
                    session: &self.session,
                    db: &self.db,
                    gd,
                    dao_graph: self.graph_cache.dao_graph(),
                    mastery_idx: self.graph_cache.mastery_index(),
                    way_catalog: self.graph_cache.way_catalog(),
                }) {
                    Some(view) => Reply::DaoDoNodeDetail(view),
                    None => not_found(&format!("unknown Dao Do node #{node_id} or character")),
                }
            }
            ViewReq::DaoDoClusterMastery {
                cluster_id,
                pending_nodes,
                person_id,
            } => {
                let Some(gd) = self.game_data.as_deref() else {
                    return err_reply(
                        "game_data_not_loaded",
                        "DaoDoClusterMastery requires loaded dao_do_masteries.json",
                    );
                };
                match v_dao_detail::build_dao_do_cluster_mastery(
                    &v_dao_detail::DaoClusterMasteryQuery {
                        cluster_id,
                        pending_nodes: &pending_nodes,
                        requested_person_id: person_id.as_deref(),
                        session: &self.session,
                        db: &self.db,
                        gd,
                        dao_graph: self.graph_cache.dao_graph(),
                        mastery_idx: self.graph_cache.mastery_index(),
                    },
                ) {
                    Some(view) => Reply::DaoDoClusterMastery(view),
                    None => not_found("no character available for DaoDoClusterMastery"),
                }
            }
            ViewReq::DaoWayGraph { way_id, person_id } => {
                let Some(gd) = self.game_data.as_deref() else {
                    return err_reply(
                        "game_data_not_loaded",
                        "DaoWayGraph requires loaded dao.json",
                    );
                };
                match v_dao::build_dao_way_graph_for_person(
                    &way_id,
                    person_id.as_deref(),
                    &self.session,
                    &self.db,
                    gd,
                    self.graph_cache.way_catalog(),
                ) {
                    Some(view) => Reply::DaoWayGraph(view),
                    None => not_found(&format!("unknown Dao Way '{way_id}'")),
                }
            }
            ViewReq::FormationBoard {
                person_id,
                preset_slot,
            } => {
                let graphs = self.cached_compile_graphs_for(person_id.as_deref());
                match v_fight::build_formation_board_with_graphs(
                    person_id.as_deref(),
                    &preset_slot,
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ) {
                    Some(view) => Reply::FormationBoard(view),
                    None => not_found("no character available for FormationBoard"),
                }
            }
            ViewReq::FightPlayback { fight_id } => {
                self.dispatch_fight_playback(fight_id.as_deref())
            }
            ViewReq::SectDetail { sect_id } => {
                match v_world::build_sect_detail_with_data(
                    sect_id.as_deref(),
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                ) {
                    Some(view) => Reply::SectDetail(view),
                    None => not_found("no sect available in WorldDb"),
                }
            }
            ViewReq::ProvinceDetail { province_id } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                match v_world::build_province_detail_for_data(
                    &province_id,
                    Some(&self.session),
                    is_obs,
                    &self.db,
                    self.game_data.as_deref(),
                ) {
                    Some(view) => Reply::ProvinceDetail(view),
                    None => not_found(&format!("unknown province '{province_id}'")),
                }
            }
            ViewReq::Rankings {
                realm_filter,
                offset,
                limit,
                query,
                sort_by,
                sort_dir,
                known_only,
                location_filter,
                subject_id,
            } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::Rankings(v_world::build_rankings_query(
                    &v_world::RankingsQuery {
                        realm_filter,
                        offset,
                        limit,
                        query: query.as_deref(),
                        sort_by: sort_by.as_deref(),
                        sort_dir: sort_dir.as_deref(),
                        known_only: known_only == Some(true),
                        location_filter: location_filter.as_deref(),
                        subject_id: subject_id.as_deref(),
                    },
                    Some(&self.session),
                    is_obs,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::MarketDetail { market_id } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::MarketDetail(v_world::build_market_detail_for_host(
                    market_id.as_deref(),
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
                    is_obs,
                ))
            }
            ViewReq::QuestsState => Reply::QuestsState(v_story::build_quests_state_for_locale(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
                &self.settings.locale,
            )),
            ViewReq::NewsFeed {
                category,
                offset,
                limit,
                query,
                major_only,
                watched_only,
            } => Reply::NewsFeed(v_story::build_news_feed_query(
                &v_story::NewsFeedQuery {
                    category: category.as_deref(),
                    offset,
                    limit,
                    locale: &self.settings.locale,
                    player_id: (!self.session.player_id.is_empty())
                        .then_some(self.session.player_id.as_str()),
                    query: query.as_deref(),
                    major_only: major_only == Some(true),
                    watched_only: watched_only == Some(true),
                    watched_targets: Some(&self.watched_targets),
                    worldgen_news_floor_id: self.session.frontend.worldgen_news_floor_id.as_deref(),
                    last_seen_news_id: self.session.frontend.last_seen_news_id.as_deref(),
                },
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::Relationships { person_id } => {
                Reply::Relationships(v_story::build_relationships_with_data(
                    person_id.as_deref(),
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::WikiIndex {
                query,
                category,
                offset,
                limit,
                sub_category,
            } => Reply::WikiIndex(v_story::build_wiki_index_filtered(
                query.as_deref(),
                category.as_deref(),
                sub_category.as_deref(),
                offset,
                limit,
                &self.settings.locale,
                self.game_data.as_deref(),
            )),
            ViewReq::TitleState => Reply::TitleState(v_life::build_title_state_localized(
                &v_life::TitleStateParams {
                    year: self.year,
                    season: self.season,
                    seed: self.seed,
                    storyteller_preset: &self.storyteller_preset,
                    locale: &self.settings.locale,
                    session: &self.session,
                    db: &self.db,
                    gd: self.game_data.as_deref(),
                },
            )),
            ViewReq::SaveSlots => Reply::SaveSlots(v_life::build_save_slots_for_host(self)),
            ViewReq::SuccessionDetail => {
                Reply::SuccessionDetail(v_life::build_succession_detail_with_data(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::TribulationDetail => {
                Reply::TribulationDetail(v_life::build_tribulation_detail_for_host(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
                    self.cached_compile_graphs(),
                    Some(&self.practice_fights),
                ))
            }
            ViewReq::CodexState => Reply::CodexState(v_life::build_codex_state_with_locale(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
                &self.settings.locale,
            )),
            ViewReq::PendingModal => Reply::PendingModal(v_life::build_pending_modal_for_host(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
                &self.settings.locale,
                self.observer_mode,
                self.perk_offer_resumed_from_load,
                Some((
                    &self.practice_fights,
                    self.last_fight.as_ref().map(|f| f.fight_id.as_str()),
                )),
            )),
            ViewReq::AbodeDetail => {
                let graphs = self.cached_compile_graphs();
                Reply::AbodeDetail(v_craft::build_abode_detail_with_graphs(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ))
            }
            ViewReq::AuctionDetail { auction_id } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::AuctionDetail(v_craft::build_auction_detail_for_host(
                    auction_id.as_deref(),
                    &self.watched_targets,
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    is_obs,
                ))
            }
            ViewReq::RefiningDetail => {
                let graphs = self.cached_compile_graphs();
                Reply::RefiningDetail(v_craft::build_refining_detail_with_graphs(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ))
            }
            ViewReq::TalismanDetail => {
                let graphs = self.cached_compile_graphs();
                Reply::TalismanDetail(v_craft::build_talisman_detail_with_graphs(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ))
            }
            ViewReq::BeastsDetail => {
                let graphs = self.cached_compile_graphs();
                Reply::BeastsDetail(v_craft::build_beasts_detail_with_graphs(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
                    graphs,
                ))
            }
            ViewReq::BarterDetail { partner_id } => Reply::BarterDetail(
                v_craft::build_barter_detail_for(partner_id.as_deref(), &self.session, &self.db),
            ),
            ViewReq::EconomyDetail => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::EconomyDetail(v_craft::build_economy_detail_for_host(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
                    is_obs,
                ))
            }
            ViewReq::PlaceDetail { place_id } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                let (s, gd) = (Some(&self.session), self.game_data.as_deref());
                match v_craft::build_place_detail_with_data(&place_id, s, is_obs, &self.db, gd) {
                    Some(view) => Reply::PlaceDetail(view),
                    None => not_found(&format!("unknown place '{place_id}'")),
                }
            }
            ViewReq::CharacterFinder {
                query,
                realm_filter,
                sect_filter,
                alive_only,
                offset,
                limit,
                person_ids,
                location_filter,
                in_active_drama,
                trait_filter,
                sort_by,
                sort_dir,
                known_only,
            } => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::CharacterFinder(v_obs::build_character_finder_for(
                    &v_obs::CharacterFinderQuery {
                        query: &query,
                        realm_filter,
                        sect_filter: sect_filter.as_deref(),
                        alive_only,
                        offset,
                        limit,
                        person_ids: person_ids.as_deref(),
                        location_filter: location_filter.as_deref(),
                        in_active_drama,
                        trait_filter: trait_filter.as_deref(),
                        sort_by: sort_by.as_deref(),
                        sort_dir: sort_dir.as_deref(),
                        known_only: known_only == Some(true),
                    },
                    &self.db,
                    Some(&self.session),
                    is_obs,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::BarterAppraise {
                partner_id,
                give_item_ids,
                take_item_ids,
            } => Reply::BarterAppraisal(Box::new(
                crate::views::barter_appraisal::build_barter_appraisal(
                    self,
                    &partner_id,
                    &give_item_ids,
                    &take_item_ids,
                ),
            )),
            ViewReq::CombatBenchmark {
                person_id,
                samples,
                tier_mode,
            } => Reply::CombatBenchmark(Box::new(
                crate::views::combat_benchmark::run_combat_benchmark_with_mode(
                    self,
                    person_id.as_deref(),
                    samples,
                    tier_mode.as_deref(),
                ),
            )),
            ViewReq::WorldLegends => {
                let is_obs = self.observer_mode || self.session.player_id.is_empty();
                Reply::WorldLegends(v_obs::build_world_legends_for(
                    self.year,
                    &self.settings.locale,
                    &self.db,
                    Some(&self.session),
                    is_obs,
                ))
            }
            ViewReq::ObserverDashboard => {
                Reply::ObserverDashboard(v_obs::build_observer_dashboard_with_gd(
                    &v_obs::ObserverDashboardParams {
                        year: self.year,
                        season: self.season,
                        observer_mode: self.observer_mode,
                        sandbox_enabled: crate::ticker::helpers_state::is_sandbox_authorized(
                            &self.session,
                            &self.db,
                        ),
                        storyteller_preset: &self.storyteller_preset,
                        locale: &self.settings.locale,
                        watched_targets: &self.watched_targets,
                        pinned_replays: &self.pinned_replays,
                        db: &self.db,
                    },
                    Some(&self.session),
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::GodModeState => Reply::GodModeState(v_obs::build_god_mode_state_for(
                &v_obs::GodModeStateParams {
                    checkpoints: &self.divine_checkpoints,
                    year: self.year,
                    season: self.season,
                    storyteller_preset: &self.storyteller_preset,
                    override_count: self.storyteller_overrides.len(),
                    session: &self.session,
                    db: Some(&self.db),
                    gd: self.game_data.as_deref(),
                    locale: &self.settings.locale,
                },
            )),
        }
    }

    pub(crate) fn cached_compile_graphs(&self) -> v_fight::fight_compile::CompileGraphs<'_> {
        self.cached_compile_graphs_for(None)
    }

    pub(crate) fn cached_compile_graphs_for(
        &self,
        person_id: Option<&str>,
    ) -> v_fight::fight_compile::CompileGraphs<'_> {
        let load_ways = crate::views::resolve_person_id(person_id, &self.session, &self.db)
            .and_then(|pid| self.db.people.get(pid))
            .is_some_and(|p| p.way_nodes_open.is_some());
        self.graph_cache
            .compile_graphs(load_ways, Some(self.beasts_cache.get_or_build(&self.db)))
    }

    fn dispatch_fight_playback(&self, fight_id: Option<&str>) -> Reply {
        if let Some(fid) = fight_id {
            if let Some(found) = self.practice_fights.get(fid) {
                return Reply::FightPlayback(found.clone());
            }
            if let Some(last) = self.last_fight.as_ref()
                && last.fight_id == fid
            {
                return Reply::FightPlayback(last.clone());
            }
            return not_found(&format!("unknown fight_id '{fid}'"));
        }
        if let Some(last) = self.last_fight.as_ref() {
            return Reply::FightPlayback(last.clone());
        }
        let Some(gd) = self.game_data.as_deref() else {
            return err_reply(
                "no_fight",
                "no stored fight playback; load GameData to run one",
            );
        };
        let graphs = self.cached_compile_graphs();
        match v_fight::run_live_practice_fight_with_opts(v_fight::PracticeFightOpts {
            fight_id: "preview_0".to_owned(),
            opponent_id: None,
            exclude_consumables: None,
            seed: self.seed,
            session: &self.session,
            db: &self.db,
            gd,
            graphs,
            locale: &self.settings.locale,
        }) {
            Ok(view) => Reply::FightPlayback(view),
            Err(msg) => err_reply("no_fight", &msg),
        }
    }

    /// Dispatches a Mortal Challenge for Rank and mirrors both fighters' updated ratings into
    /// `RatingBgService` (`RC-W5AR8-01`).
    pub(crate) fn dispatch_rank_challenge_synced(&mut self, command: sim_api::Command) -> Reply {
        let tid = match &command {
            sim_api::Command::ChallengeForRank { target_id } => target_id.clone(),
            sim_api::Command::WorldMiscOp { target_id, .. } => {
                target_id.clone().unwrap_or_default()
            }
            _ => String::new(),
        };
        let reply = self.dispatch_with_focus_rollover(command);
        if matches!(reply, Reply::ActionAck { .. }) {
            let svc = &mut self.ticker_rt.rating_service;
            for s in [self.session.player_id.as_str(), tid.as_str()] {
                if let Ok(pid) = s.trim().parse::<sim_core::PersonId>() {
                    svc.sync_person_from_db(&self.db, pid);
                }
            }
        }
        reply
    }
}

fn not_found(msg: &str) -> Reply {
    err_reply("not_found", msg)
}

fn err_reply(code: &str, msg: &str) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: msg.to_owned(),
        },
    }
}
