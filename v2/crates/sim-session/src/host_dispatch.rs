//! Extracted `SimHost` view and summary builders keeping `host.rs <= 780` non-test LOC.

use serde_json::Value;
use sim_api::{ProvinceListView, ProvinceRow, Reply, U64Str, ViewReq, WireError, WorldSummaryView};
use sim_core::{PlaceId, SectId};
use sim_state::{Holder, parse_prefixed_id};

use crate::SimHost;
use crate::host::MAX_PROVINCE_LIST_LIMIT;
use crate::views::{
    character as v_char, craft_abode as v_craft, dao as v_dao, dao_node_detail as v_dao_detail,
    fight as v_fight, lifecycle as v_life, observer_god as v_obs, story as v_story,
    world as v_world,
};

impl SimHost {
    /// Builds the live [`WorldSummaryView`] from current `SessionState`, `WorldDb`, and `MoneyLedger`.
    #[must_use]
    pub fn world_summary(&self) -> WorldSummaryView {
        let total_people = u32::try_from(self.db.people.len()).unwrap_or(u32::MAX);
        let living_count = u32::try_from(self.db.living().len()).unwrap_or(u32::MAX);
        let dead_count = total_people.saturating_sub(living_count);
        let player_id =
            (!self.session.player_id.is_empty()).then(|| self.session.player_id.clone());
        let active_json_count = self
            .game_data
            .as_ref()
            .and_then(|d| u32::try_from(d.active_file_count()).ok())
            .unwrap_or(0);

        let abs_season = crate::views::resolve_clock_abs_season(self.year, self.season, &self.db);
        let player_at_war = self.compute_player_at_war(abs_season);
        let in_calamity = crate::host_views::is_calamity_active(&self.db, abs_season);
        let player_rec = self
            .session
            .player_id
            .parse::<sim_core::PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get(pid));
        let playthrough_status = if !self.session.playthrough_status.trim().is_empty() {
            self.session.playthrough_status.clone()
        } else if self.session.life_over || player_rec.is_some_and(|p| !p.alive) {
            "dead".to_owned()
        } else {
            "active".to_owned()
        };
        let player_place = player_rec
            .and_then(|p| p.location_id.as_deref())
            .and_then(|s| parse_prefixed_id::<sim_core::PlaceId>("l", s))
            .and_then(|lid| self.db.places.get(lid));
        let biome = player_place.and_then(|pl| {
            pl.extras
                .get("biome")
                .and_then(Value::as_str)
                .and_then(non_empty_str)
                .or_else(|| pl.kind.as_deref().and_then(non_empty_str))
        });
        let region_name = player_place
            .and_then(|pl| pl.region_id.as_deref())
            .and_then(|rs| rs.parse().ok())
            .and_then(|rid| self.db.regions.get(rid))
            .map(|r| r.name.clone());
        let temp_c = player_place.and_then(|pl| pl.temp_c);
        let climate_band = player_place
            .and_then(|pl| {
                pl.extras
                    .get("climate_band")
                    .or_else(|| pl.extras.get("climate"))
                    .and_then(Value::as_str)
                    .and_then(non_empty_str)
            })
            .or_else(|| {
                temp_c.map(|t| {
                    if t <= 5.0 {
                        "alpine".to_owned()
                    } else if t <= 14.0 {
                        "cool".to_owned()
                    } else if t >= 26.0 {
                        "tropical".to_owned()
                    } else {
                        "temperate".to_owned()
                    }
                })
            });

        // RC15-5C-24 / Wave 27R / RC-W2C-07: shared master resolver honoring all six wake keys.
        let wake_prefs = &self.session.retreat_wake_prefs;
        let retreat_wake_on_event =
            crate::ticker::retreat_wake::resolve_retreat_wake_master(wake_prefs);
        let wake_flag = |k: &str| Some(wake_prefs.get(k).copied().unwrap_or(retreat_wake_on_event));
        let retreat_wake_on_season_cap = wake_prefs.get("wake_on_season_cap").copied().unwrap_or(true);
        let retreat_max_seasons = player_rec
            .and_then(|p| p.extras.get("retreat_max_seasons").and_then(Value::as_u64))
            .or_else(|| self.session.knowledge.get("retreat_max_seasons").and_then(Value::as_u64))
            .unwrap_or(20)
            .clamp(1, 200) as u32;

        WorldSummaryView {
            year: self.year,
            season: self.season,
            living_count,
            dead_count,
            total_people,
            item_count: u32::try_from(self.db.items.len()).unwrap_or(u32::MAX),
            sect_count: u32::try_from(self.db.sects.len()).unwrap_or(u32::MAX),
            province_count: u32::try_from(self.db.provinces.len()).unwrap_or(u32::MAX),
            place_count: u32::try_from(self.db.places.len()).unwrap_or(u32::MAX),
            tie_count: u32::try_from(self.db.ties.len()).unwrap_or(u32::MAX),
            event_count: u32::try_from(self.db.events.len()).unwrap_or(u32::MAX),
            player_id,
            player_balance: self.db.ledger.balance(&Holder::Player),
            money_ledger_gap: self.db.ledger_gap(),
            sim_hash: U64Str::from_u64(self.sim_hash()),
            frontend: self.frontend.clone(),
            data_loaded: self.game_data.is_some(),
            active_json_count,
            player_at_war,
            in_calamity,
            observer_mode: self.observer_mode,
            playthrough_status,
            biome,
            region_name,
            climate_band,
            temp_c,
            retreat_wake_on_event,
            retreat_wake_on_season_cap,
            retreat_max_seasons,
            retreat_wake_quest_deadline: wake_flag("quest_deadline"),
            retreat_wake_heart_demon: wake_flag("heart_demon"),
            retreat_wake_watched_auction: wake_flag("watched_auction"),
            retreat_wake_upkeep_shortfall: wake_flag("upkeep_shortfall"),
            retreat_wake_open_secret_realm: wake_flag("open_secret_realm"),
            retreat_wake_ripe_herb: wake_flag("ripe_herb"),
        }
    }

    fn compute_player_at_war(&self, abs_season: i64) -> bool {
        let Ok(pid) = self.session.player_id.parse::<sim_core::PersonId>() else {
            return false;
        };
        let Some(sect_id) = self
            .db
            .people
            .get(pid)
            .and_then(|p| p.sect_id.as_deref())
            .filter(|s| !s.is_empty())
        else {
            return false;
        };
        crate::host_views::collect_war_sect_ids(&self.db, abs_season).contains_key(sect_id)
    }

    /// Builds a paginated [`ProvinceListView`] directly from `WorldDb::provinces`.
    #[must_use]
    pub fn province_list(&self, offset: u32, limit: u32) -> ProvinceListView {
        let total = u32::try_from(self.db.provinces.len()).unwrap_or(u32::MAX);
        let applied_limit = limit.min(MAX_PROVINCE_LIST_LIMIT);
        let start = offset as usize;
        let count = applied_limit as usize;

        let rows = self
            .db
            .provinces
            .iter()
            .skip(start)
            .take(count)
            .map(|(_id, prov)| {
                let seat_place = prov
                    .seat_place
                    .as_deref()
                    .and_then(|s| parse_prefixed_id("l", s))
                    .and_then(|pid| self.db.places.get(pid));
                let region = prov
                    .region_id
                    .parse()
                    .ok()
                    .and_then(|rid| self.db.regions.get(rid));

                let owner_sect_id = seat_place
                    .and_then(|p| non_empty_value_str(p.holder.as_ref()))
                    .or_else(|| seat_place.and_then(|p| non_empty_value_str(p.territory.as_ref())))
                    .or_else(|| {
                        seat_place.and_then(|p| p.sect_id.as_deref().and_then(non_empty_str))
                    })
                    .or_else(|| region.and_then(|r| non_empty_value_str(r.holder.as_ref())));

                let owner_sect_name = owner_sect_id
                    .as_deref()
                    .and_then(|sid| sid.parse::<SectId>().ok())
                    .and_then(|sid| self.db.sects.get(sid))
                    .map(|sect| sect.name.clone());

                let visible_places: Vec<&sim_data::PlaceRecord> = prov
                    .places
                    .iter()
                    .filter_map(|ps| parse_prefixed_id::<PlaceId>("l", ps))
                    .filter_map(|lid| self.db.places.get(lid))
                    .filter(|pl| {
                        crate::views::is_place_visible(
                            pl,
                            Some(&self.session),
                            &self.db,
                            self.observer_mode,
                        )
                    })
                    .collect();

                let qi = seat_place
                    .and_then(place_qi_density)
                    .or_else(|| {
                        let (sum, cnt) = visible_places
                            .iter()
                            .filter_map(|pl| place_qi_density(pl))
                            .fold((0.0_f64, 0_u32), |(acc, n), v| (acc + v, n + 1));
                        (cnt > 0).then(|| sum / f64::from(cnt))
                    })
                    .unwrap_or(0.0);

                ProvinceRow {
                    id: prov.id.clone(),
                    name: prov.name.clone(),
                    region_id: prov.region_id.clone(),
                    owner_sect_id,
                    owner_sect_name,
                    population: prov.population.unwrap_or(0.0),
                    tax_base: prov.production_total.unwrap_or(0.0),
                    qi,
                    place_count: u32::try_from(visible_places.len()).unwrap_or(u32::MAX),
                }
            })
            .collect();

        ProvinceListView {
            offset,
            limit: applied_limit,
            total,
            rows,
        }
    }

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
                Reply::TooltipDetail(crate::views::tooltips::build_tooltip_detail_for(
                    &key,
                    &self.settings,
                    Some(&self.session),
                    is_obs,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::Settings => Reply::Settings(self.settings.clone()),
            ViewReq::CharacterDetail { person_id } => {
                let graphs = self.cached_compile_graphs_for(person_id.as_deref());
                match v_char::build_character_detail_with_graphs(
                    person_id.as_deref(),
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    graphs,
                ) {
                    Some(view) => Reply::CharacterDetail(Box::new(view)),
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
            ViewReq::DaoDoTopology => match self.game_data.as_deref() {
                Some(gd) if !gd.dao_do_map.nodes.is_empty() => {
                    Reply::DaoDoTopology(v_dao::build_dao_do_topology(gd))
                }
                _ => err_reply(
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
            } => Reply::Rankings(v_world::build_rankings_with_data(
                realm_filter,
                offset,
                limit,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::MarketDetail { market_id } => {
                Reply::MarketDetail(v_world::build_market_detail_for_locale(
                    market_id.as_deref(),
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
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
            } => Reply::NewsFeed(v_story::build_news_feed_for_data(
                category.as_deref(),
                offset,
                limit,
                &self.settings.locale,
                (!self.session.player_id.is_empty()).then_some(self.session.player_id.as_str()),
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
            } => Reply::WikiIndex(v_story::build_wiki_index_paged(
                query.as_deref(),
                category.as_deref(),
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
            ViewReq::SaveSlots => Reply::SaveSlots(v_life::build_save_slots_for_host(
                self.host_uid,
                self.year,
                self.season,
                self.seed,
            )),
            ViewReq::SuccessionDetail => {
                Reply::SuccessionDetail(v_life::build_succession_detail_with_data(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::TribulationDetail => {
                Reply::TribulationDetail(v_life::build_tribulation_detail_with_graphs(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                    &self.settings.locale,
                    self.cached_compile_graphs(),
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
                Reply::AuctionDetail(v_craft::build_auction_detail_for_watched(
                    auction_id.as_deref(),
                    &self.watched_targets,
                    &self.session,
                    &self.db,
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
            ViewReq::TalismanDetail => Reply::TalismanDetail(v_craft::build_talisman_detail(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::BeastsDetail => Reply::BeastsDetail(v_craft::build_beasts_detail_indexed(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
                &self.settings.locale,
                Some(self.beasts_cache.get_or_build(&self.db)),
            )),
            ViewReq::BarterDetail { partner_id } => Reply::BarterDetail(
                v_craft::build_barter_detail_for(partner_id.as_deref(), &self.session, &self.db),
            ),
            ViewReq::EconomyDetail => Reply::EconomyDetail(v_craft::build_economy_detail(&self.db)),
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
                    },
                    &self.db,
                    Some(&self.session),
                    is_obs,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::BarterAppraise { partner_id, give_item_ids, take_item_ids } => {
                Reply::BarterAppraisal(Box::new(crate::views::barter_appraisal::build_barter_appraisal(
                    self, &partner_id, &give_item_ids, &take_item_ids,
                )))
            }
            ViewReq::CombatBenchmark { person_id, samples } => {
                Reply::CombatBenchmark(Box::new(crate::views::combat_benchmark::run_combat_benchmark(
                    self, person_id.as_deref(), samples,
                )))
            }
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
            ViewReq::ObserverDashboard => Reply::ObserverDashboard(
                v_obs::build_observer_dashboard_with_gd(
                    &v_obs::ObserverDashboardParams {
                        year: self.year,
                        season: self.season,
                        observer_mode: self.observer_mode,
                        sandbox_enabled: crate::ticker::helpers_state::is_sandbox_authorized(&self.session, &self.db),
                        storyteller_preset: &self.storyteller_preset,
                        locale: &self.settings.locale,
                        watched_targets: &self.watched_targets,
                        pinned_replays: &self.pinned_replays,
                        db: &self.db,
                    },
                    Some(&self.session),
                    self.game_data.as_deref(),
                ),
            ),
            ViewReq::GodModeState => Reply::GodModeState(v_obs::build_god_mode_state_for(
                &v_obs::GodModeStateParams {
                    host_uid: self.host_uid, year: self.year, season: self.season,
                    storyteller_preset: &self.storyteller_preset,
                    override_count: self.storyteller_overrides.len(),
                    session: &self.session, db: Some(&self.db), locale: &self.settings.locale,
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
        match v_fight::run_live_practice_fight_with_graphs(
            "preview_0".to_owned(),
            None,
            self.seed,
            &self.session,
            &self.db,
            gd,
            graphs,
        ) {
            Ok(view) => Reply::FightPlayback(view),
            Err(msg) => err_reply("no_fight", &msg),
        }
    }
}

fn place_qi_density(p: &sim_data::PlaceRecord) -> Option<f64> {
    p.qi.as_ref()
        .and_then(|q| q.get("land_density"))
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
        .or_else(|| p.density.filter(|&v| v > 0.0))
}

fn non_empty_str(s: &str) -> Option<String> {
    (!s.is_empty()).then(|| s.to_owned())
}

fn non_empty_value_str(v: Option<&Value>) -> Option<String> {
    v.and_then(Value::as_str).and_then(non_empty_str)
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
