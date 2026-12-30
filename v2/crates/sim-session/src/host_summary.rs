//! Extracted `SimHost::world_summary` and `SimHost::province_list` builders keeping
//! `host_dispatch.rs <= 780` LOC and `rustfmt --edition 2024` clean.

use serde_json::Value;
use sim_api::{ProvinceListView, ProvinceRow, U64Str, WorldSummaryView};
use sim_core::{PlaceId, SectId};
use sim_state::{Holder, parse_prefixed_id};

use crate::SimHost;
use crate::host::MAX_PROVINCE_LIST_LIMIT;

impl SimHost {
    /// Returns `true` when `fight_id` is currently stored in this host's live replay cache
    /// (`practice_fights` or `last_fight`), preventing stale 404 replay links after `TTD2` reload
    /// or FIFO eviction (`RC-W6AR2-07`).
    #[must_use]
    pub(crate) fn has_stored_fight_replay(&self, fight_id: &str) -> bool {
        !fight_id.is_empty()
            && (self.practice_fights.contains_key(fight_id)
                || self
                    .last_fight
                    .as_ref()
                    .is_some_and(|f| f.fight_id == fight_id))
    }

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
        let retreat_wake_on_season_cap = wake_prefs
            .get("wake_on_season_cap")
            .copied()
            .unwrap_or(true);
        let retreat_max_seasons = player_rec
            .and_then(|p| p.extras.get("retreat_max_seasons").and_then(Value::as_u64))
            .or_else(|| {
                self.session
                    .knowledge
                    .get("retreat_max_seasons")
                    .and_then(Value::as_u64)
            })
            .unwrap_or(20)
            .clamp(1, 200) as u32;

        let beasts_idx = self.beasts_cache.get_or_build(&self.db);
        let advisor = crate::views::advisor_summary::build_advisor_summary(
            &self.session,
            &self.db,
            self.game_data.as_deref(),
            self.observer_mode,
            abs_season,
            Some(beasts_idx),
        );
        let active_mortal_pid = (!self.observer_mode)
            .then(|| self.session.player_id.parse::<sim_core::PersonId>().ok())
            .flatten()
            .filter(|&pid| self.db.people.get(pid).is_some_and(|p| p.alive));
        let mission_contracts = active_mortal_pid
            .map(|pid| {
                crate::ticker::turn_verbs::turn_leads::build_local_mission_contracts(
                    &self.db,
                    self.game_data.as_deref(),
                    pid,
                    self.year,
                    self.season,
                )
            })
            .filter(|v| !v.is_empty());
        let explore_leads = active_mortal_pid
            .map(|pid| {
                crate::ticker::turn_verbs::turn_leads::build_local_explore_leads(
                    &self.db,
                    self.game_data.as_deref(),
                    pid,
                    self.year,
                    self.season,
                )
            })
            .filter(|v| !v.is_empty());
        let last_event_duel_replay = (!self.observer_mode)
            .then(|| {
                crate::ticker::turn_verbs::turn_leads::read_last_event_duel_replay(&self.session)
            })
            .flatten()
            .filter(|m| self.has_stored_fight_replay(&m.fight_id));
        let reclaim = crate::actions::observer::compute_observer_reclaim_status(
            &self.session,
            &self.db,
            self.observer_mode,
        );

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
            advisor,
            season_time_used: Some({
                let used = self
                    .session
                    .player_id
                    .parse::<sim_core::PersonId>()
                    .ok()
                    .and_then(|pid| self.db.people.get(pid))
                    .and_then(|p| p.season_time_used)
                    .unwrap_or(self.session.season_time_used);
                if used.is_finite() {
                    used.clamp(0.0, 1.0)
                } else {
                    0.0
                }
            }),
            can_return_to_god_view: Some(reclaim.can_return_to_god_view),
            temporary_incarnation: Some(reclaim.temporary_incarnation),
            can_clean_reclaim: Some(reclaim.can_clean_reclaim),
            reclaim_person_id: reclaim.reclaim_person_id,
            deferred_succession_open: Some(reclaim.deferred_succession_open),
            mission_contracts,
            explore_leads,
            last_event_duel_replay,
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
