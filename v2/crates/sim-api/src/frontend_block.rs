//! ADR-0007 `FrontendBlock` schema with 13 top-level keys and 19 auto-pause keys.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Valid traveler marker filter values for mortal and observer map views.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum TravelerScope {
    /// Hide traveler markers.
    Off,
    /// Show watched NPCs only.
    Watched,
    /// Show arc-lead NPCs only.
    ArcLeads,
    /// Show elite NPCs only.
    Elites,
    /// Show all eligible travelers (intentional v2 superset beyond v1's 4 modes).
    All,
}

/// Map traveler filter settings split by session mode.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct TravelerFilter {
    /// Filter mode in mortal gameplay.
    pub mortal: TravelerScope,
    /// Filter mode in observer gameplay.
    pub observer: TravelerScope,
}

impl Default for TravelerFilter {
    fn default() -> Self {
        Self {
            mortal: TravelerScope::Off,
            observer: TravelerScope::Watched,
        }
    }
}

/// All 19 allowlisted `observer_auto_pause` keys matching `game_session.gd:87-107`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct AutoPauseConfig {
    /// Pause when a watched NPC dies.
    pub watched_npc_death: bool,
    /// Pause when a watched NPC enters a duel.
    pub watched_npc_duel: bool,
    /// Pause on Hoa Than+ ascension across the world.
    pub world_realm_ascension_hoa_than_plus: bool,
    /// Pause on watched sect war or treaty.
    pub watched_sect_war_or_treaty: bool,
    /// Pause on watched sect succession or rebellion.
    pub watched_sect_succession_or_rebellion: bool,
    /// Pause on world catastrophe or era cycle.
    pub world_catastrophe_or_cycle: bool,
    /// Pause on watched betrayal.
    pub watched_betrayal: bool,
    /// Pause on watched NPC arc climax.
    pub watched_npc_arc_climax: bool,
    /// Pause on watched milestone.
    pub watched_milestone: bool,
    /// Pause on watched NPC realm breakthrough.
    pub watched_npc_realm_breakthrough: bool,
    /// Pause on watched NPC major bond.
    pub watched_npc_major_bond: bool,
    /// Pause on watched arc stage advance.
    pub watched_arc_stage_advance: bool,
    /// Pause when a world artifact is forged or claimed.
    pub world_artifact_forged_or_claimed: bool,
    /// Pause on world era change.
    pub world_era_change: bool,
    /// Pause when a run-until target is reached.
    pub run_until_target_reached: bool,
    /// Pause on era shift.
    pub era_shift: bool,
    /// Pause on great power shift.
    pub great_power_shift: bool,
    /// Preset identifier (`"story"` default, `"quiet"`, `"everything"`, `"custom"`).
    pub preset: String,
    /// Hide spoiler outcomes on paused duels.
    pub spoiler_safe_duels: bool,
}

impl Default for AutoPauseConfig {
    fn default() -> Self {
        Self {
            watched_npc_death: true,
            watched_npc_duel: true,
            world_realm_ascension_hoa_than_plus: true,
            watched_sect_war_or_treaty: true,
            watched_sect_succession_or_rebellion: true,
            world_catastrophe_or_cycle: false,
            watched_betrayal: true,
            watched_npc_arc_climax: true,
            watched_milestone: true,
            watched_npc_realm_breakthrough: true,
            watched_npc_major_bond: false,
            watched_arc_stage_advance: false,
            world_artifact_forged_or_claimed: false,
            world_era_change: true,
            run_until_target_reached: true,
            era_shift: true,
            great_power_shift: true,
            preset: "story".to_owned(),
            spoiler_safe_duels: true,
        }
    }
}

/// Outliner pin with its target kind, as v1 stored it (`{"kind": "place", "id": "l12"}`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct OutlinerPinDto {
    /// Target kind (`"person"`, `"place"`, `"sect"`, ...).
    pub kind: String,
    /// Target entity ID (v1 also wrote `pid` / `person_id`).
    #[serde(alias = "pid", alias = "person_id")]
    pub id: String,
}

impl Default for OutlinerPinDto {
    fn default() -> Self {
        Self {
            kind: "person".to_owned(),
            id: String::new(),
        }
    }
}

/// Focus baseline as v1 stored it (`{"risk_band": "medium"}`).
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct FocusBaselineDto {
    /// Risk band when the focus was last acknowledged.
    pub risk_band: String,
}

/// Persisted UI preferences stored beside simulation state (ADR-0007).
///
/// Transient `has_pins` is intentionally omitted and never serialized.
/// Dual-field precedence: non-empty `outliner_pins` filters `outliner_pins_structured`, and
/// `focus_baselines_structured` overwrites `focus_baselines` on matching keys.
///
/// Keep Wave 10 fields appended at indices `[9..12]` so pre-Wave-10 9-element positional
/// MessagePack (`TTD2`) saves continue to decode cleanly.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct FrontendBlock {
    /// Pinned outliner entries.
    pub outliner_pins: Vec<String>,
    /// Stored risk-band focus baselines keyed by entity ID.
    pub focus_baselines: BTreeMap<String, String>,
    /// One-shot bottleneck coaching prompt guard.
    pub once_per_bottleneck: bool,
    /// One-shot lifespan coaching prompt guard.
    pub once_per_lifespan: bool,
    /// Last selected observer simulation speed token (for example `"1x"`).
    pub observer_last_run_speed: String,
    /// Observer auto-pause triggers and preset.
    pub observer_auto_pause: AutoPauseConfig,
    /// Whether the observer drawer starts open on reload.
    pub observer_drawer_open: bool,
    /// Map traveler filter settings by mode.
    pub map_traveler_filter: TravelerFilter,
    /// Active observer map lens (accepts legacy `"map_lens"` alias on decode).
    #[serde(alias = "map_lens")]
    pub observer_map_lens: String,
    /// Pins that carry their target kind; entries here also appear in `outliner_pins` by ID.
    #[serde(default)]
    pub outliner_pins_structured: Vec<OutlinerPinDto>,
    /// Typed form of `focus_baselines`, keyed by the same entity IDs.
    #[serde(default)]
    pub focus_baselines_structured: BTreeMap<String, FocusBaselineDto>,
    /// Whether the First Steps guide was dismissed.
    #[serde(default)]
    pub first_steps_dismissed: bool,
    /// First Steps entries already completed.
    #[serde(default)]
    pub first_steps_done: Vec<String>,
    /// Explicit UI read cursor for chronicle news (hash-pure, ADR-0007, `RC-W5AR6-03`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_seen_news_id: Option<String>,
}

impl Default for FrontendBlock {
    fn default() -> Self {
        Self {
            outliner_pins: Vec::new(),
            focus_baselines: BTreeMap::new(),
            once_per_bottleneck: false,
            once_per_lifespan: false,
            observer_last_run_speed: "1x".to_owned(),
            observer_auto_pause: AutoPauseConfig::default(),
            observer_drawer_open: false,
            map_traveler_filter: TravelerFilter::default(),
            observer_map_lens: "sect_realms".to_owned(),
            outliner_pins_structured: Vec::new(),
            focus_baselines_structured: BTreeMap::new(),
            first_steps_dismissed: false,
            first_steps_done: Vec::new(),
            last_seen_news_id: None,
        }
    }
}

#[cfg(test)]
mod tests {
    use serde::de::value::{Error, MapDeserializer};

    use super::*;

    fn from_strs<'de, T: Deserialize<'de>>(pairs: Vec<(&'de str, &'de str)>) -> Result<T, Error> {
        T::deserialize(MapDeserializer::new(pairs.into_iter()))
    }

    #[test]
    fn blocks_saved_before_the_new_fields_still_load() {
        let block: FrontendBlock =
            from_strs(vec![("observer_last_run_speed", "4x"), ("map_lens", "qi")]).expect("old");
        let expected = FrontendBlock {
            observer_last_run_speed: "4x".to_owned(),
            observer_map_lens: "qi".to_owned(),
            ..FrontendBlock::default()
        };
        assert_eq!(block, expected);
        assert!(!block.first_steps_dismissed && block.first_steps_done.is_empty());
    }

    #[test]
    fn legacy_string_pins_and_first_steps_decode() {
        let lists: Vec<(&str, Vec<&str>)> = vec![
            ("outliner_pins", vec!["p1", "l2"]),
            ("first_steps_done", vec!["open_map"]),
        ];
        let de = MapDeserializer::<_, Error>::new(lists.into_iter());
        let block = FrontendBlock::deserialize(de).expect("lists");
        assert_eq!(block.outliner_pins, ["p1", "l2"]);
        assert_eq!(block.first_steps_done, ["open_map"]);
    }

    #[test]
    fn partial_traveler_filter_keeps_the_other_default() {
        let filter: TravelerFilter = from_strs(vec![("mortal", "all")]).expect("partial");
        assert_eq!(filter.mortal, TravelerScope::All);
        assert_eq!(filter.observer, TravelerScope::Watched);
        assert_eq!(
            from_strs::<TravelerFilter>(vec![]).expect("empty"),
            TravelerFilter::default()
        );
    }

    #[test]
    fn structured_pins_accept_every_v1_id_key() {
        for key in ["id", "pid", "person_id"] {
            let pin: OutlinerPinDto = from_strs(vec![("kind", "person"), (key, "p7")]).expect(key);
            assert_eq!((pin.kind.as_str(), pin.id.as_str()), ("person", "p7"));
        }
        let kindless: OutlinerPinDto = from_strs(vec![("pid", "p9")]).expect("kindless");
        assert_eq!(
            (kindless.kind.as_str(), kindless.id.as_str()),
            ("person", "p9")
        );
    }

    #[test]
    fn traveler_scope_supports_v1_arc_leads_and_elites() {
        let filter: TravelerFilter =
            from_strs(vec![("mortal", "arc_leads"), ("observer", "elites")]).expect("v1 scopes");
        assert_eq!(filter.mortal, TravelerScope::ArcLeads);
        assert_eq!(filter.observer, TravelerScope::Elites);

        let fb: FocusBaselineDto = from_strs(vec![("risk_band", "high")]).expect("baseline");
        assert_eq!(fb.risk_band, "high");
        assert_eq!(
            from_strs::<FocusBaselineDto>(vec![])
                .expect("empty")
                .risk_band,
            ""
        );
    }

    #[test]
    fn nine_element_positional_frontend_block_decodes_with_trailing_defaults() {
        use serde::de::{DeserializeSeed, IntoDeserializer, SeqAccess, Visitor};
        use serde::{Deserializer, forward_to_deserialize_any};

        struct PositionalNine(usize);
        impl<'de> Deserializer<'de> for PositionalNine {
            type Error = Error;
            fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Error> {
                visitor.visit_seq(self)
            }
            forward_to_deserialize_any! {
                bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
                bytes byte_buf option unit unit_struct newtype_struct seq tuple
                tuple_struct map struct enum identifier ignored_any
            }
        }
        impl<'de> SeqAccess<'de> for PositionalNine {
            type Error = Error;
            fn next_element_seed<T: DeserializeSeed<'de>>(
                &mut self,
                seed: T,
            ) -> Result<Option<T::Value>, Error> {
                let idx = self.0;
                self.0 += 1;
                match idx {
                    0 => seed
                        .deserialize(serde::de::value::SeqDeserializer::new(["p1"].into_iter()))
                        .map(Some),
                    1 => seed
                        .deserialize(MapDeserializer::new([("p1", "high")].into_iter()))
                        .map(Some),
                    2 => seed.deserialize(true.into_deserializer()).map(Some),
                    3 => seed.deserialize(false.into_deserializer()).map(Some),
                    4 => seed.deserialize("4x".into_deserializer()).map(Some),
                    5 => seed
                        .deserialize(MapDeserializer::new([("preset", "quiet")].into_iter()))
                        .map(Some),
                    6 => seed.deserialize(true.into_deserializer()).map(Some),
                    7 => seed
                        .deserialize(MapDeserializer::new(
                            [("mortal", "watched"), ("observer", "all")].into_iter(),
                        ))
                        .map(Some),
                    8 => seed.deserialize("qi".into_deserializer()).map(Some),
                    _ => Ok(None),
                }
            }
        }

        let block = FrontendBlock::deserialize(PositionalNine(0)).expect("9-elem positional");
        assert_eq!(block.outliner_pins, ["p1"]);
        assert_eq!(
            block.focus_baselines.get("p1").map(String::as_str),
            Some("high")
        );
        assert!(block.once_per_bottleneck && !block.once_per_lifespan);
        assert_eq!(block.observer_last_run_speed, "4x");
        assert_eq!(block.observer_auto_pause.preset, "quiet");
        assert!(block.observer_drawer_open);
        assert_eq!(block.map_traveler_filter.mortal, TravelerScope::Watched);
        assert_eq!(block.map_traveler_filter.observer, TravelerScope::All);
        assert_eq!(block.observer_map_lens, "qi");
        assert!(block.outliner_pins_structured.is_empty());
        assert!(block.focus_baselines_structured.is_empty());
        assert!(!block.first_steps_dismissed);
        assert!(block.first_steps_done.is_empty());
    }
}
