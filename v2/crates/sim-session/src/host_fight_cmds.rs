//! Practice duel, Sample Spar (`T-011`), and Heavenly Tribulation playback recording (`T-024`)
//! helpers extracted from `host_commands.rs` to keep every file `<= 780` LOC.

use sim_api::{FightPlaybackView, Reply, U64Str, WireError};
use sim_core::PersonId;

use crate::host::SimHost;
use crate::views::fight as v_fight;
use crate::views::fight::fight_sample_spar::{SampleSparArgs, run_sample_spar_with_graphs};

/// Maximum cached practice/tribulation fight playbacks kept in `SimHost::practice_fights` (`RC5A-P3-01`).
const MAX_PRACTICE_FIGHTS: usize = 32;

impl SimHost {
    pub(crate) fn store_fight_playback(&mut self, mut playback: FightPlaybackView) {
        if !playback.fight_id.starts_with("practice_") {
            use crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life::{
                compute_realm_gap_omen, is_ironman_one_life_intact,
            };
            let is_nonlethal_spar = playback.fight_id.starts_with("spar_")
                || playback.fight_id.starts_with("rank_challenge_");
            let a_is_player = !self.session.player_id.is_empty()
                && playback.side_a.person_id.as_deref() == Some(self.session.player_id.as_str());
            let ironman_lethal = !is_nonlethal_spar
                && a_is_player
                && self
                    .session
                    .player_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|pid| self.db.people.get(pid))
                    .is_some_and(|p| is_ironman_one_life_intact(p, &self.session, &self.db));
            playback.realm_gap_omen = Some(compute_realm_gap_omen(
                i64::from(playback.side_a.realm_index),
                i64::from(playback.side_b.realm_index),
                playback.side_a.combat_power,
                playback.side_b.combat_power,
                ironman_lethal,
                crate::views::Lang::of(&self.settings.locale),
            ));
        }
        let fight_id = playback.fight_id.clone();
        while self.practice_fights.len() >= MAX_PRACTICE_FIGHTS {
            let Some(oldest) = self.practice_fights.keys().next().cloned() else {
                break;
            };
            let _ = self.practice_fights.shift_remove(&oldest);
        }
        self.practice_fights.insert(fight_id, playback.clone());
        self.last_fight = Some(playback);
    }

    pub(crate) fn store_tribulation_playbacks(&mut self, playbacks: Vec<FightPlaybackView>) {
        for pb in playbacks {
            self.store_fight_playback(pb);
        }
    }

    pub(crate) fn handle_run_practice_fight(
        &mut self,
        opponent_id: Option<&str>,
        seed: &U64Str,
        opponent_tier: Option<&str>,
        exclude_consumables: Option<bool>,
    ) -> Reply {
        if self.observer_mode {
            return err("observer_mode", "Action disabled while in observer mode.");
        }
        if let Some(refused) = self.check_embodied_mortal_ready() {
            return refused;
        }
        if let Some(blocked) = self.pending_blocker_reply() {
            return blocked;
        }
        let Ok(player_pid) = self.session.player_id.trim().parse::<PersonId>() else {
            return err("no_player", "No active embodied player character.");
        };
        if crate::host_graph_cache::player_has_blocking_multi_job(&self.db, player_pid) {
            return err(
                "multi_action_active",
                "Finish or cancel the active multi-season action before starting a practice fight.",
            );
        }
        let Some(gd) = self.game_data.as_deref() else {
            return err(
                "game_data_not_loaded",
                "RunPracticeFight requires loaded GameData",
            );
        };
        let Ok(seed_u64) = seed.to_u64() else {
            return err(
                "invalid_seed",
                format!("Invalid practice fight seed '{}'.", seed.0),
            );
        };

        let tier_clean = opponent_tier.map(str::trim).filter(|s| !s.is_empty());
        if let Some(tier) = tier_clean {
            if !matches!(tier.to_ascii_lowercase().as_str(), "typical" | "top_end") {
                return err(
                    "invalid_opponent_tier",
                    format!("Unknown sample spar opponent_tier '{tier}'."),
                );
            }
            let load_ways = self
                .db
                .people
                .get(player_pid)
                .is_some_and(|p| p.way_nodes_open.is_some());
            let graphs = self
                .graph_cache
                .compile_graphs(load_ways, Some(self.beasts_cache.get_or_build(&self.db)));
            let fight_id = format!("practice_{}", self.next_fight_seq);
            let eff_exclude = exclude_consumables.unwrap_or(true);
            return match run_sample_spar_with_graphs(SampleSparArgs {
                fight_id,
                opponent_tier: tier,
                exclude_consumables: eff_exclude,
                seed: seed_u64,
                session: &self.session,
                db: &self.db,
                gd,
                graphs,
                locale: &self.settings.locale,
            }) {
                Ok(playback) => {
                    self.next_fight_seq = self.next_fight_seq.saturating_add(1);
                    self.store_fight_playback(playback.clone());
                    Reply::FightPlayback(playback)
                }
                Err(msg) => err("fight_failed", msg),
            };
        }

        let (clean_opp, opp_needs_ways) = match crate::host_graph_cache::validate_practice_opponent(
            opponent_id,
            player_pid,
            &self.db,
        ) {
            Ok(v) => v,
            Err((code, msg)) => return err(code, msg),
        };
        let load_ways = opp_needs_ways
            || self
                .db
                .people
                .get(player_pid)
                .is_some_and(|p| p.way_nodes_open.is_some());
        let graphs = self
            .graph_cache
            .compile_graphs(load_ways, Some(self.beasts_cache.get_or_build(&self.db)));
        let fight_id = format!("practice_{}", self.next_fight_seq);
        match v_fight::run_live_practice_fight_with_opts(v_fight::PracticeFightOpts {
            fight_id,
            opponent_id: clean_opp,
            exclude_consumables,
            seed: seed_u64,
            session: &self.session,
            db: &self.db,
            gd,
            graphs,
            locale: &self.settings.locale,
        }) {
            Ok(playback) => {
                self.next_fight_seq = self.next_fight_seq.saturating_add(1);
                self.store_fight_playback(playback.clone());
                Reply::FightPlayback(playback)
            }
            Err(msg) => err("fight_failed", msg),
        }
    }
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
