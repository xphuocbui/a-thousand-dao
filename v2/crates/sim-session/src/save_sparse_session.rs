//! Positional/named serde bridge for `SessionState` inside tag-3 `TTD2` sparse saves.
//!
//! Keeps `rating_mirror_pending`/`rating_mirror_current` (indices 37..=38) and
//! `active_diagram_preset`/`next_fight_seq` (indices 39..=40) trailing and optional so
//! legacy 37- and 39-element positional `.ttd2` archives continue to decode cleanly.

use serde::de::{self, Deserializer, IgnoredAny, MapAccess, SeqAccess, Visitor};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::OrdMap;
use sim_state::{FrontendState, RatingBatchState, SessionState};

const SESSION_LIGHT_FIELDS: &[&str] = &[
    "version",
    "seed",
    "rng_state",
    "rng_seed",
    "year",
    "season",
    "player_id",
    "pending_event",
    "pending_meta",
    "pending_mercy",
    "pending_perk_offer",
    "pending_perk_context",
    "pending_way_glimpse",
    "life_over",
    "epitaph",
    "cheated",
    "edge",
    "co_duyen_used",
    "season_time_used",
    "playthrough_mode",
    "playthrough_id",
    "playthrough_status",
    "karma",
    "k_new_this_life",
    "start_realm_this_life",
    "is_heir_life",
    "continue_generation",
    "fated_continue_generation",
    "heir_baselines",
    "death_reloaded",
    "past_ties",
    "recognition_used",
    "tribulation_enabled",
    "pending_tribulation_reward",
    "retreat_wake_prefs",
    "last_death",
    "frontend",
    "rating_mirror_pending",
    "rating_mirror_current",
    "active_diagram_preset",
    "next_fight_seq",
];

#[derive(Serialize)]
pub(super) struct SessionLightRef<'a> {
    version: i64,
    seed: &'a str,
    rng_state: &'a str,
    rng_seed: &'a str,
    year: i64,
    season: i64,
    player_id: &'a str,
    pending_event: &'a Value,
    pending_meta: &'a Value,
    pending_mercy: &'a Value,
    pending_perk_offer: &'a [Value],
    pending_perk_context: &'a str,
    pending_way_glimpse: &'a Value,
    life_over: bool,
    epitaph: &'a str,
    cheated: bool,
    edge: bool,
    co_duyen_used: &'a OrdMap<String, Value>,
    season_time_used: f64,
    playthrough_mode: &'a str,
    playthrough_id: &'a str,
    playthrough_status: &'a str,
    karma: i64,
    k_new_this_life: i64,
    start_realm_this_life: i64,
    is_heir_life: bool,
    continue_generation: i64,
    fated_continue_generation: i64,
    heir_baselines: &'a OrdMap<String, Value>,
    death_reloaded: bool,
    past_ties: &'a [Value],
    recognition_used: i64,
    tribulation_enabled: bool,
    pending_tribulation_reward: &'a Value,
    retreat_wake_prefs: &'a OrdMap<String, bool>,
    last_death: &'a OrdMap<String, Value>,
    frontend: &'a FrontendState,
    rating_mirror_pending: &'a Value,
    rating_mirror_current: &'a Value,
    active_diagram_preset: &'a str,
    next_fight_seq: u32,
}

impl<'a> SessionLightRef<'a> {
    pub(super) fn from_session(s: &'a SessionState) -> Self {
        Self {
            version: s.version,
            seed: &s.seed,
            rng_state: &s.rng_state,
            rng_seed: &s.rng_seed,
            year: s.year,
            season: s.season,
            player_id: &s.player_id,
            pending_event: &s.pending_event,
            pending_meta: &s.pending_meta,
            pending_mercy: &s.pending_mercy,
            pending_perk_offer: &s.pending_perk_offer,
            pending_perk_context: &s.pending_perk_context,
            pending_way_glimpse: &s.pending_way_glimpse,
            life_over: s.life_over,
            epitaph: &s.epitaph,
            cheated: s.cheated,
            edge: s.edge,
            co_duyen_used: &s.co_duyen_used,
            season_time_used: s.season_time_used,
            playthrough_mode: &s.playthrough_mode,
            playthrough_id: &s.playthrough_id,
            playthrough_status: &s.playthrough_status,
            karma: s.karma,
            k_new_this_life: s.k_new_this_life,
            start_realm_this_life: s.start_realm_this_life,
            is_heir_life: s.is_heir_life,
            continue_generation: s.continue_generation,
            fated_continue_generation: s.fated_continue_generation,
            heir_baselines: &s.heir_baselines,
            death_reloaded: s.death_reloaded,
            past_ties: &s.past_ties,
            recognition_used: s.recognition_used,
            tribulation_enabled: s.tribulation_enabled,
            pending_tribulation_reward: &s.pending_tribulation_reward,
            retreat_wake_prefs: &s.retreat_wake_prefs,
            last_death: &s.last_death,
            frontend: &s.frontend,
            rating_mirror_pending: &s.rating_mirror_pending,
            rating_mirror_current: &s.rating_mirror_current,
            active_diagram_preset: &s.active_diagram_preset,
            next_fight_seq: s.next_fight_seq,
        }
    }
}

pub(super) struct SessionLightOwned {
    version: i64,
    seed: String,
    rng_state: String,
    rng_seed: String,
    year: i64,
    season: i64,
    player_id: String,
    pending_event: Value,
    pending_meta: Value,
    pending_mercy: Value,
    pending_perk_offer: Vec<Value>,
    pending_perk_context: String,
    pending_way_glimpse: Value,
    life_over: bool,
    epitaph: String,
    cheated: bool,
    edge: bool,
    co_duyen_used: OrdMap<String, Value>,
    season_time_used: f64,
    playthrough_mode: String,
    playthrough_id: String,
    playthrough_status: String,
    karma: i64,
    k_new_this_life: i64,
    start_realm_this_life: i64,
    is_heir_life: bool,
    continue_generation: i64,
    fated_continue_generation: i64,
    heir_baselines: OrdMap<String, Value>,
    death_reloaded: bool,
    past_ties: Vec<Value>,
    recognition_used: i64,
    tribulation_enabled: bool,
    pending_tribulation_reward: Value,
    retreat_wake_prefs: OrdMap<String, bool>,
    last_death: OrdMap<String, Value>,
    frontend: FrontendState,
    rating_mirror_pending: Value,
    rating_mirror_current: Value,
    active_diagram_preset: String,
    next_fight_seq: u32,
}

impl SessionLightOwned {
    pub(super) fn into_session(
        self,
        knowledge: OrdMap<String, Value>,
        rating_pending: RatingBatchState,
        rating_current: RatingBatchState,
    ) -> SessionState {
        SessionState {
            version: self.version,
            seed: self.seed,
            rng_state: self.rng_state,
            rng_seed: self.rng_seed,
            year: self.year,
            season: self.season,
            player_id: self.player_id,
            pending_event: self.pending_event,
            pending_meta: self.pending_meta,
            pending_mercy: self.pending_mercy,
            pending_perk_offer: self.pending_perk_offer,
            pending_perk_context: self.pending_perk_context,
            pending_way_glimpse: self.pending_way_glimpse,
            life_over: self.life_over,
            epitaph: self.epitaph,
            cheated: self.cheated,
            edge: self.edge,
            co_duyen_used: self.co_duyen_used,
            season_time_used: self.season_time_used,
            knowledge,
            rating_pending,
            rating_current,
            playthrough_mode: self.playthrough_mode,
            playthrough_id: self.playthrough_id,
            playthrough_status: self.playthrough_status,
            karma: self.karma,
            k_new_this_life: self.k_new_this_life,
            start_realm_this_life: self.start_realm_this_life,
            is_heir_life: self.is_heir_life,
            continue_generation: self.continue_generation,
            fated_continue_generation: self.fated_continue_generation,
            heir_baselines: self.heir_baselines,
            death_reloaded: self.death_reloaded,
            past_ties: self.past_ties,
            recognition_used: self.recognition_used,
            tribulation_enabled: self.tribulation_enabled,
            pending_tribulation_reward: self.pending_tribulation_reward,
            retreat_wake_prefs: self.retreat_wake_prefs,
            last_death: self.last_death,
            frontend: self.frontend,
            rating_mirror_pending: self.rating_mirror_pending,
            rating_mirror_current: self.rating_mirror_current,
            active_diagram_preset: self.active_diagram_preset,
            next_fight_seq: self.next_fight_seq,
        }
    }
}

fn next_req<'de, A: SeqAccess<'de>, T: Deserialize<'de>>(
    seq: &mut A,
    idx: usize,
    exp: &dyn de::Expected,
) -> Result<T, A::Error> {
    seq.next_element()?
        .ok_or_else(|| de::Error::invalid_length(idx, exp))
}

impl<'de> Deserialize<'de> for SessionLightOwned {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = SessionLightOwned;

            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("SessionLightOwned struct (37/39 legacy or 41 current fields)")
            }

            fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
                let version = next_req(&mut seq, 0, &self)?;
                let seed = next_req(&mut seq, 1, &self)?;
                let rng_state = next_req(&mut seq, 2, &self)?;
                let rng_seed = next_req(&mut seq, 3, &self)?;
                let year = next_req(&mut seq, 4, &self)?;
                let season = next_req(&mut seq, 5, &self)?;
                let player_id = next_req(&mut seq, 6, &self)?;
                let pending_event = next_req(&mut seq, 7, &self)?;
                let pending_meta = next_req(&mut seq, 8, &self)?;
                let pending_mercy = next_req(&mut seq, 9, &self)?;
                let pending_perk_offer = next_req(&mut seq, 10, &self)?;
                let pending_perk_context = next_req(&mut seq, 11, &self)?;
                let pending_way_glimpse = next_req(&mut seq, 12, &self)?;
                let life_over = next_req(&mut seq, 13, &self)?;
                let epitaph = next_req(&mut seq, 14, &self)?;
                let cheated = next_req(&mut seq, 15, &self)?;
                let edge = next_req(&mut seq, 16, &self)?;
                let co_duyen_used = next_req(&mut seq, 17, &self)?;
                let season_time_used = next_req(&mut seq, 18, &self)?;
                let playthrough_mode = next_req(&mut seq, 19, &self)?;
                let playthrough_id = next_req(&mut seq, 20, &self)?;
                let playthrough_status = next_req(&mut seq, 21, &self)?;
                let karma = next_req(&mut seq, 22, &self)?;
                let k_new_this_life = next_req(&mut seq, 23, &self)?;
                let start_realm_this_life = next_req(&mut seq, 24, &self)?;
                let is_heir_life = next_req(&mut seq, 25, &self)?;
                let continue_generation = next_req(&mut seq, 26, &self)?;
                let fated_continue_generation = next_req(&mut seq, 27, &self)?;
                let heir_baselines = next_req(&mut seq, 28, &self)?;
                let death_reloaded = next_req(&mut seq, 29, &self)?;
                let past_ties = next_req(&mut seq, 30, &self)?;
                let recognition_used = next_req(&mut seq, 31, &self)?;
                let tribulation_enabled = next_req(&mut seq, 32, &self)?;
                let pending_tribulation_reward = next_req(&mut seq, 33, &self)?;
                let retreat_wake_prefs = next_req(&mut seq, 34, &self)?;
                let last_death = next_req(&mut seq, 35, &self)?;
                let frontend = next_req(&mut seq, 36, &self)?;
                let (
                    rating_mirror_pending,
                    rating_mirror_current,
                    active_diagram_preset,
                    next_fight_seq,
                ) = if let Some(pending) = seq.next_element::<Value>()? {
                    let current = seq
                        .next_element::<Value>()?
                        .ok_or_else(|| de::Error::invalid_length(38, &self))?;
                    if let Some(preset) = seq.next_element::<String>()? {
                        let fight_seq = seq
                            .next_element::<u32>()?
                            .ok_or_else(|| de::Error::invalid_length(40, &self))?;
                        (pending, current, preset, fight_seq)
                    } else {
                        (pending, current, String::new(), 0)
                    }
                } else {
                    (Value::Null, Value::Null, String::new(), 0)
                };
                if seq.next_element::<IgnoredAny>()?.is_some() {
                    return Err(de::Error::invalid_length(42, &self));
                }
                Ok(SessionLightOwned {
                    version,
                    seed,
                    rng_state,
                    rng_seed,
                    year,
                    season,
                    player_id,
                    pending_event,
                    pending_meta,
                    pending_mercy,
                    pending_perk_offer,
                    pending_perk_context,
                    pending_way_glimpse,
                    life_over,
                    epitaph,
                    cheated,
                    edge,
                    co_duyen_used,
                    season_time_used,
                    playthrough_mode,
                    playthrough_id,
                    playthrough_status,
                    karma,
                    k_new_this_life,
                    start_realm_this_life,
                    is_heir_life,
                    continue_generation,
                    fated_continue_generation,
                    heir_baselines,
                    death_reloaded,
                    past_ties,
                    recognition_used,
                    tribulation_enabled,
                    pending_tribulation_reward,
                    retreat_wake_prefs,
                    last_death,
                    frontend,
                    rating_mirror_pending,
                    rating_mirror_current,
                    active_diagram_preset,
                    next_fight_seq,
                })
            }

            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut version = None;
                let mut seed = None;
                let mut rng_state = None;
                let mut rng_seed = None;
                let mut year = None;
                let mut season = None;
                let mut player_id = None;
                let mut pending_event = None;
                let mut pending_meta = None;
                let mut pending_mercy = None;
                let mut pending_perk_offer = None;
                let mut pending_perk_context = None;
                let mut pending_way_glimpse = None;
                let mut life_over = None;
                let mut epitaph = None;
                let mut cheated = None;
                let mut edge = None;
                let mut co_duyen_used = None;
                let mut season_time_used = None;
                let mut playthrough_mode = None;
                let mut playthrough_id = None;
                let mut playthrough_status = None;
                let mut karma = None;
                let mut k_new_this_life = None;
                let mut start_realm_this_life = None;
                let mut is_heir_life = None;
                let mut continue_generation = None;
                let mut fated_continue_generation = None;
                let mut heir_baselines = None;
                let mut death_reloaded = None;
                let mut past_ties = None;
                let mut recognition_used = None;
                let mut tribulation_enabled = None;
                let mut pending_tribulation_reward = None;
                let mut retreat_wake_prefs = None;
                let mut last_death = None;
                let mut frontend = None;
                let mut rating_mirror_pending = None;
                let mut rating_mirror_current = None;
                let mut active_diagram_preset = None;
                let mut next_fight_seq = None;

                macro_rules! set_once {
                    ($slot:ident, $name:literal) => {{
                        if $slot.is_some() {
                            return Err(de::Error::duplicate_field($name));
                        }
                        $slot = Some(map.next_value()?);
                    }};
                }

                while let Some(key) = map.next_key::<String>()? {
                    match key.as_str() {
                        "version" => set_once!(version, "version"),
                        "seed" => set_once!(seed, "seed"),
                        "rng_state" => set_once!(rng_state, "rng_state"),
                        "rng_seed" => set_once!(rng_seed, "rng_seed"),
                        "year" => set_once!(year, "year"),
                        "season" => set_once!(season, "season"),
                        "player_id" => set_once!(player_id, "player_id"),
                        "pending_event" => set_once!(pending_event, "pending_event"),
                        "pending_meta" => set_once!(pending_meta, "pending_meta"),
                        "pending_mercy" => set_once!(pending_mercy, "pending_mercy"),
                        "pending_perk_offer" => set_once!(pending_perk_offer, "pending_perk_offer"),
                        "pending_perk_context" => {
                            set_once!(pending_perk_context, "pending_perk_context")
                        }
                        "pending_way_glimpse" => {
                            set_once!(pending_way_glimpse, "pending_way_glimpse")
                        }
                        "life_over" => set_once!(life_over, "life_over"),
                        "epitaph" => set_once!(epitaph, "epitaph"),
                        "cheated" => set_once!(cheated, "cheated"),
                        "edge" => set_once!(edge, "edge"),
                        "co_duyen_used" => set_once!(co_duyen_used, "co_duyen_used"),
                        "season_time_used" => set_once!(season_time_used, "season_time_used"),
                        "playthrough_mode" => set_once!(playthrough_mode, "playthrough_mode"),
                        "playthrough_id" => set_once!(playthrough_id, "playthrough_id"),
                        "playthrough_status" => {
                            set_once!(playthrough_status, "playthrough_status")
                        }
                        "karma" => set_once!(karma, "karma"),
                        "k_new_this_life" => set_once!(k_new_this_life, "k_new_this_life"),
                        "start_realm_this_life" => {
                            set_once!(start_realm_this_life, "start_realm_this_life")
                        }
                        "is_heir_life" => set_once!(is_heir_life, "is_heir_life"),
                        "continue_generation" => {
                            set_once!(continue_generation, "continue_generation")
                        }
                        "fated_continue_generation" => {
                            set_once!(fated_continue_generation, "fated_continue_generation")
                        }
                        "heir_baselines" => set_once!(heir_baselines, "heir_baselines"),
                        "death_reloaded" => set_once!(death_reloaded, "death_reloaded"),
                        "past_ties" => set_once!(past_ties, "past_ties"),
                        "recognition_used" => set_once!(recognition_used, "recognition_used"),
                        "tribulation_enabled" => {
                            set_once!(tribulation_enabled, "tribulation_enabled")
                        }
                        "pending_tribulation_reward" => {
                            set_once!(pending_tribulation_reward, "pending_tribulation_reward")
                        }
                        "retreat_wake_prefs" => set_once!(retreat_wake_prefs, "retreat_wake_prefs"),
                        "last_death" => set_once!(last_death, "last_death"),
                        "frontend" => set_once!(frontend, "frontend"),
                        "rating_mirror_pending" => {
                            set_once!(rating_mirror_pending, "rating_mirror_pending")
                        }
                        "rating_mirror_current" => {
                            set_once!(rating_mirror_current, "rating_mirror_current")
                        }
                        "active_diagram_preset" => {
                            set_once!(active_diagram_preset, "active_diagram_preset")
                        }
                        "next_fight_seq" => {
                            set_once!(next_fight_seq, "next_fight_seq")
                        }
                        _ => {
                            let _ = map.next_value::<IgnoredAny>()?;
                        }
                    }
                }
                if rating_mirror_pending.is_some() != rating_mirror_current.is_some() {
                    return Err(de::Error::custom(
                        "rating_mirror_pending and rating_mirror_current must both be present or both absent",
                    ));
                }
                if active_diagram_preset.is_some() != next_fight_seq.is_some() {
                    return Err(de::Error::custom(
                        "active_diagram_preset and next_fight_seq must both be present or both absent",
                    ));
                }
                Ok(SessionLightOwned {
                    version: version.ok_or_else(|| de::Error::missing_field("version"))?,
                    seed: seed.ok_or_else(|| de::Error::missing_field("seed"))?,
                    rng_state: rng_state.ok_or_else(|| de::Error::missing_field("rng_state"))?,
                    rng_seed: rng_seed.ok_or_else(|| de::Error::missing_field("rng_seed"))?,
                    year: year.ok_or_else(|| de::Error::missing_field("year"))?,
                    season: season.ok_or_else(|| de::Error::missing_field("season"))?,
                    player_id: player_id.ok_or_else(|| de::Error::missing_field("player_id"))?,
                    pending_event: pending_event
                        .ok_or_else(|| de::Error::missing_field("pending_event"))?,
                    pending_meta: pending_meta
                        .ok_or_else(|| de::Error::missing_field("pending_meta"))?,
                    pending_mercy: pending_mercy
                        .ok_or_else(|| de::Error::missing_field("pending_mercy"))?,
                    pending_perk_offer: pending_perk_offer
                        .ok_or_else(|| de::Error::missing_field("pending_perk_offer"))?,
                    pending_perk_context: pending_perk_context
                        .ok_or_else(|| de::Error::missing_field("pending_perk_context"))?,
                    pending_way_glimpse: pending_way_glimpse
                        .ok_or_else(|| de::Error::missing_field("pending_way_glimpse"))?,
                    life_over: life_over.ok_or_else(|| de::Error::missing_field("life_over"))?,
                    epitaph: epitaph.ok_or_else(|| de::Error::missing_field("epitaph"))?,
                    cheated: cheated.ok_or_else(|| de::Error::missing_field("cheated"))?,
                    edge: edge.ok_or_else(|| de::Error::missing_field("edge"))?,
                    co_duyen_used: co_duyen_used
                        .ok_or_else(|| de::Error::missing_field("co_duyen_used"))?,
                    season_time_used: season_time_used
                        .ok_or_else(|| de::Error::missing_field("season_time_used"))?,
                    playthrough_mode: playthrough_mode
                        .ok_or_else(|| de::Error::missing_field("playthrough_mode"))?,
                    playthrough_id: playthrough_id
                        .ok_or_else(|| de::Error::missing_field("playthrough_id"))?,
                    playthrough_status: playthrough_status
                        .ok_or_else(|| de::Error::missing_field("playthrough_status"))?,
                    karma: karma.ok_or_else(|| de::Error::missing_field("karma"))?,
                    k_new_this_life: k_new_this_life
                        .ok_or_else(|| de::Error::missing_field("k_new_this_life"))?,
                    start_realm_this_life: start_realm_this_life
                        .ok_or_else(|| de::Error::missing_field("start_realm_this_life"))?,
                    is_heir_life: is_heir_life
                        .ok_or_else(|| de::Error::missing_field("is_heir_life"))?,
                    continue_generation: continue_generation
                        .ok_or_else(|| de::Error::missing_field("continue_generation"))?,
                    fated_continue_generation: fated_continue_generation
                        .ok_or_else(|| de::Error::missing_field("fated_continue_generation"))?,
                    heir_baselines: heir_baselines
                        .ok_or_else(|| de::Error::missing_field("heir_baselines"))?,
                    death_reloaded: death_reloaded
                        .ok_or_else(|| de::Error::missing_field("death_reloaded"))?,
                    past_ties: past_ties.ok_or_else(|| de::Error::missing_field("past_ties"))?,
                    recognition_used: recognition_used
                        .ok_or_else(|| de::Error::missing_field("recognition_used"))?,
                    tribulation_enabled: tribulation_enabled
                        .ok_or_else(|| de::Error::missing_field("tribulation_enabled"))?,
                    pending_tribulation_reward: pending_tribulation_reward
                        .ok_or_else(|| de::Error::missing_field("pending_tribulation_reward"))?,
                    retreat_wake_prefs: retreat_wake_prefs
                        .ok_or_else(|| de::Error::missing_field("retreat_wake_prefs"))?,
                    last_death: last_death.ok_or_else(|| de::Error::missing_field("last_death"))?,
                    frontend: frontend.ok_or_else(|| de::Error::missing_field("frontend"))?,
                    rating_mirror_pending: rating_mirror_pending.unwrap_or(Value::Null),
                    rating_mirror_current: rating_mirror_current.unwrap_or(Value::Null),
                    active_diagram_preset: active_diagram_preset.unwrap_or_default(),
                    next_fight_seq: next_fight_seq.unwrap_or(0),
                })
            }
        }
        deserializer.deserialize_struct("SessionLightOwned", SESSION_LIGHT_FIELDS, V)
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn session_light_decodes_legacy_37_39_and_current_41_positional_arrays() {
        let s = SessionState {
            version: 3,
            rating_mirror_pending: json!({"season": 4}),
            rating_mirror_current: json!({"season": 5}),
            active_diagram_preset: "ambush".to_owned(),
            next_fight_seq: 17,
            ..SessionState::default()
        };
        let encoded_41 = rmp_serde::encode::to_vec(&SessionLightRef::from_session(&s))
            .expect("encode 41 fields");
        let decoded_41: SessionLightOwned =
            rmp_serde::from_slice(&encoded_41).expect("decode 41 fields");
        assert_eq!(decoded_41.rating_mirror_pending["season"], 4);
        assert_eq!(decoded_41.rating_mirror_current["season"], 5);
        assert_eq!(decoded_41.active_diagram_preset, "ambush");
        assert_eq!(decoded_41.next_fight_seq, 17);

        let mut legacy_vals = rmp_serde::from_slice::<Vec<Value>>(&encoded_41).expect("as vec");
        assert_eq!(legacy_vals.len(), 41);

        // 42 elements rejected.
        let mut over_vals = legacy_vals.clone();
        over_vals.push(json!(0));
        let encoded_42 = rmp_serde::encode::to_vec(&over_vals).expect("encode 42 fields");
        assert!(rmp_serde::from_slice::<SessionLightOwned>(&encoded_42).is_err());

        // 40 elements rejected.
        legacy_vals.truncate(40);
        let encoded_40 = rmp_serde::encode::to_vec(&legacy_vals).expect("encode 40 fields");
        assert!(rmp_serde::from_slice::<SessionLightOwned>(&encoded_40).is_err());

        // 39-element legacy decodes cleanly with default preset "" and seq 0.
        legacy_vals.truncate(39);
        let encoded_39 = rmp_serde::encode::to_vec(&legacy_vals).expect("encode 39 fields");
        let decoded_39: SessionLightOwned =
            rmp_serde::from_slice(&encoded_39).expect("decode 39 legacy fields");
        assert_eq!(decoded_39.rating_mirror_pending["season"], 4);
        assert_eq!(decoded_39.rating_mirror_current["season"], 5);
        assert_eq!(decoded_39.active_diagram_preset, "");
        assert_eq!(decoded_39.next_fight_seq, 0);

        // 38 elements rejected.
        legacy_vals.truncate(38);
        let encoded_38 = rmp_serde::encode::to_vec(&legacy_vals).expect("encode 38 fields");
        assert!(rmp_serde::from_slice::<SessionLightOwned>(&encoded_38).is_err());

        // 37-element legacy decodes cleanly.
        legacy_vals.truncate(37);
        let encoded_37 = rmp_serde::encode::to_vec(&legacy_vals).expect("encode 37 fields");
        let decoded_37: SessionLightOwned =
            rmp_serde::from_slice(&encoded_37).expect("decode 37 legacy fields");
        assert!(decoded_37.rating_mirror_pending.is_null());
        assert!(decoded_37.rating_mirror_current.is_null());
        assert_eq!(decoded_37.active_diagram_preset, "");
        assert_eq!(decoded_37.next_fight_seq, 0);
    }

    #[test]
    fn session_light_visit_map_rejects_duplicate_fields_and_one_sided_mirrors() {
        let s = SessionState {
            version: 3,
            ..SessionState::default()
        };
        let mut val = serde_json::to_value(SessionLightRef::from_session(&s)).expect("val");
        let obj = val.as_object_mut().expect("obj");
        obj.remove("rating_mirror_current");
        let one_sided = serde_json::to_string(&*obj).expect("json");
        assert!(serde_json::from_str::<SessionLightOwned>(&one_sided).is_err());

        obj.remove("rating_mirror_pending");
        let both_absent = serde_json::to_string(&*obj).expect("json");
        assert!(serde_json::from_str::<SessionLightOwned>(&both_absent).is_ok());

        // Inject duplicate "version" field at the start of the JSON object.
        let dup_json = format!(r#"{{"version":3,{}"#, &both_absent[1..]);
        let err = serde_json::from_str::<SessionLightOwned>(&dup_json)
            .err()
            .expect("duplicate field must fail");
        assert!(err.to_string().contains("duplicate field"), "{err}");
    }
}
