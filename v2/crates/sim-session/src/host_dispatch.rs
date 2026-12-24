//! Extracted `SimHost` view and summary builders keeping `host.rs <= 780` non-test LOC.

use serde_json::Value;
use sim_api::{ProvinceListView, ProvinceRow, Reply, U64Str, ViewReq, WireError, WorldSummaryView};
use sim_core::SectId;
use sim_state::{Holder, parse_prefixed_id};

use crate::SimHost;
use crate::host::MAX_PROVINCE_LIST_LIMIT;
use crate::views::{
    character as v_char, craft_abode as v_craft, dao as v_dao, fight as v_fight,
    lifecycle as v_life, observer_god as v_obs, story as v_story, world as v_world,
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
        }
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

                let qi = seat_place
                    .and_then(|p| {
                        p.qi.as_ref()
                            .and_then(|q| q.get("land_density"))
                            .and_then(Value::as_f64)
                            .or(p.density)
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
                    place_count: u32::try_from(prov.places.len()).unwrap_or(u32::MAX),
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
            ViewReq::MapSnapshot { lens } => Reply::MapSnapshot(self.map_snapshot(&lens)),
            ViewReq::TooltipDetail { key } => Reply::TooltipDetail(self.tooltip_detail(&key)),
            ViewReq::Settings => Reply::Settings(self.settings.clone()),
            ViewReq::CharacterDetail { person_id } => match v_char::build_character_detail(
                person_id.as_deref(),
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            ) {
                Some(view) => Reply::CharacterDetail(view),
                None => not_found("no character available in WorldDb"),
            },
            ViewReq::Inventory {
                filter,
                category,
                offset,
                limit,
            } => Reply::Inventory(v_char::build_inventory(
                filter.as_deref(),
                category.as_deref(),
                offset,
                limit,
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::DaoDoState { person_id } => match v_dao::build_dao_do_state(
                person_id.as_deref(),
                &self.session,
                &self.db,
                self.game_data.as_deref(),
                self.cached_dao_graph.as_deref(),
                self.cached_mastery_index.as_deref(),
            ) {
                Some(view) => Reply::DaoDoState(view),
                None => not_found("no character available for DaoDoState"),
            },
            ViewReq::DaoDoTopology => match self.game_data.as_deref() {
                Some(gd) if !gd.dao_do_map.nodes.is_empty() => {
                    Reply::DaoDoTopology(v_dao::build_dao_do_topology(gd))
                }
                _ => err_reply(
                    "game_data_not_loaded",
                    "DaoDoTopology requires loaded dao_do_map.json",
                ),
            },
            ViewReq::DaoWayGraph { way_id } => {
                let Some(gd) = self.game_data.as_deref() else {
                    return err_reply(
                        "game_data_not_loaded",
                        "DaoWayGraph requires loaded dao.json",
                    );
                };
                match v_dao::build_dao_way_graph(
                    &way_id,
                    &self.session,
                    &self.db,
                    gd,
                    self.cached_way_catalog.as_deref(),
                ) {
                    Some(view) => Reply::DaoWayGraph(view),
                    None => not_found(&format!("unknown Dao Way '{way_id}'")),
                }
            }
            ViewReq::FormationBoard {
                person_id,
                preset_slot,
            } => match v_fight::build_formation_board(
                person_id.as_deref(),
                &preset_slot,
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            ) {
                Some(view) => Reply::FormationBoard(view),
                None => not_found("no character available for FormationBoard"),
            },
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
                match v_world::build_province_detail(&province_id, &self.db) {
                    Some(view) => Reply::ProvinceDetail(view),
                    None => not_found(&format!("unknown province '{province_id}'")),
                }
            }
            ViewReq::Rankings {
                realm_filter,
                offset,
                limit,
            } => Reply::Rankings(v_world::build_rankings(
                realm_filter,
                offset,
                limit,
                &self.db,
            )),
            ViewReq::MarketDetail { market_id } => {
                Reply::MarketDetail(v_world::build_market_detail(market_id.as_deref(), &self.db))
            }
            ViewReq::QuestsState => Reply::QuestsState(v_story::build_quests_state(&self.db)),
            ViewReq::NewsFeed {
                category,
                offset,
                limit,
            } => Reply::NewsFeed(v_story::build_news_feed(
                category.as_deref(),
                offset,
                limit,
                &self.db,
            )),
            ViewReq::Relationships { person_id } => Reply::Relationships(
                v_story::build_relationships(person_id.as_deref(), &self.session, &self.db),
            ),
            ViewReq::WikiIndex { query, category } => Reply::WikiIndex(v_story::build_wiki_index(
                query.as_deref(),
                category.as_deref(),
                &self.settings.locale,
                self.game_data.as_deref(),
            )),
            ViewReq::TitleState => Reply::TitleState(v_life::build_title_state_with_data(
                self.year,
                self.season,
                self.seed,
                &self.storyteller_preset,
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::SaveSlots => {
                Reply::SaveSlots(v_life::build_save_slots(self.year, self.season, self.seed))
            }
            ViewReq::SuccessionDetail => {
                Reply::SuccessionDetail(v_life::build_succession_detail(&self.session, &self.db))
            }
            ViewReq::TribulationDetail => {
                Reply::TribulationDetail(v_life::build_tribulation_detail(
                    &self.session,
                    &self.db,
                    self.game_data.as_deref(),
                ))
            }
            ViewReq::CodexState => Reply::CodexState(v_life::build_codex_state(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::PendingModal => {
                Reply::PendingModal(v_life::build_pending_modal(&self.session, &self.db))
            }
            ViewReq::AbodeDetail => Reply::AbodeDetail(v_craft::build_abode_detail_with_data(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::AuctionDetail => {
                Reply::AuctionDetail(v_craft::build_auction_detail(&self.session, &self.db))
            }
            ViewReq::RefiningDetail => Reply::RefiningDetail(v_craft::build_refining_detail(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::TalismanDetail => Reply::TalismanDetail(v_craft::build_talisman_detail(
                &self.session,
                &self.db,
                self.game_data.as_deref(),
            )),
            ViewReq::BeastsDetail => {
                Reply::BeastsDetail(v_craft::build_beasts_detail(&self.session, &self.db))
            }
            ViewReq::BarterDetail => {
                Reply::BarterDetail(v_craft::build_barter_detail(&self.session, &self.db))
            }
            ViewReq::EconomyDetail => Reply::EconomyDetail(v_craft::build_economy_detail(&self.db)),
            ViewReq::PlaceDetail { place_id } => {
                match v_craft::build_place_detail(&place_id, &self.db) {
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
            } => Reply::CharacterFinder(v_obs::build_character_finder(
                &query,
                realm_filter,
                sect_filter.as_deref(),
                alive_only,
                offset,
                limit,
                &self.db,
            )),
            ViewReq::WorldLegends => {
                Reply::WorldLegends(v_obs::build_world_legends(self.year, &self.db))
            }
            ViewReq::ObserverDashboard => {
                Reply::ObserverDashboard(v_obs::build_observer_dashboard(
                    self.year,
                    self.season,
                    self.observer_mode,
                    &self.storyteller_preset,
                    &self.watched_targets,
                    &self.pinned_replays,
                    &self.db,
                ))
            }
            ViewReq::GodModeState => Reply::GodModeState(v_obs::build_god_mode_state(
                &self.storyteller_preset,
                self.storyteller_overrides.len(),
                &self.session,
            )),
        }
    }

    fn dispatch_fight_playback(&self, fight_id: Option<&str>) -> Reply {
        if let Some(fid) = fight_id
            && let Some(found) = self.practice_fights.get(&fid.to_owned())
        {
            return Reply::FightPlayback(found.clone());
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
        match v_fight::run_live_practice_fight(
            "preview_0".to_owned(),
            None,
            self.seed,
            &self.session,
            &self.db,
            gd,
        ) {
            Ok(view) => Reply::FightPlayback(view),
            Err(msg) => err_reply("no_fight", &msg),
        }
    }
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
