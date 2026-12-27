//! Full typed definitions for sects, travel, session rules, traits metadata,
//! combat rules/rankings/reference fighters, cast ratings, Dao Do capabilities,
//! achievements, codex, economy, l10n config, and presentation configs.

use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::def_id::Interner;

/// Complete `sects_members.json` rules and sect archetypes.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SectsMembersDef {
    /// Per-sect assigned archetype (`50`).
    pub sect_archetypes: OrdMap<String, String>,
    /// Archetype dial presets (`10`).
    pub archetype_dials: OrdMap<String, OrdMap<String, i32>>,
    /// Rank display names (`10`).
    pub rank_names: OrdMap<String, String>,
    /// Rank localized titles (`10`).
    pub rank_titles: OrdMap<String, OrdMap<String, String>>,
    /// All remaining rules (`standing_events`, `promotion`, `enforcement`, `succession`, `pavilion`, `economy`, `admission`, `politics`, `emergent`, `disciple_errand`, etc.).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `sects_teaching.json` sect libraries and cong phap pools.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SectsTeachingDef {
    /// Contribution cost per tier (`5`).
    pub cost_contribution: Vec<i32>,
    /// Manual roll parameters.
    pub manual: OrdMap<String, DataVal>,
    /// Manual-only skill tags.
    pub manual_only: Vec<String>,
    /// Special teaching tags.
    pub special: Vec<String>,
    /// Per-sect teaching libraries (`50`).
    pub sects: OrdMap<String, Vec<DataVal>>,
    /// Per-sect cong phap pools (`50`).
    pub cong_phap: OrdMap<String, Vec<DataVal>>,
}

/// Complete `travel_rules.json` speed, terrain cost, hazard, teleport, and search rules.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TravelRulesDef {
    /// Base speed by mode (`6`, including per-realm `flight` table).
    pub speed: OrdMap<String, DataVal>,
    /// Biome travel cost multipliers (`17`).
    pub biome_cost: OrdMap<String, f64>,
    /// Travel mode hazard/speed factors (`6`).
    pub mode_factor: OrdMap<String, f64>,
    /// Hazard rate per season brackets (`4`).
    pub hazard_per_season: Vec<f64>,
    /// Remaining travel rules (`teleport`, `search`, `encounter_place_type`, `guesses`, `overview_kinds`, scalars).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `session_actions.json` action cost/duration/reward rules.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SessionActionsDef {
    /// All action rule sections (`field`, `mission`, `market`, `talk`, `closed_door`, `pill`, `explore`, `death`, `sect`, `cultivate`, `discovery`, `families`, `events`, `home_place_types`).
    pub sections: OrdMap<String, DataVal>,
}

/// Complete `session_advisor.json` warning thresholds and preview bands.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SessionAdvisorDef {
    /// All advisor thresholds and config tables.
    pub config: OrdMap<String, DataVal>,
}

/// Non-list metadata, weights, exclusions, and hooks from `traits.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TraitsMetaDef {
    /// Calling roll weights (`8`).
    pub calling_weights: OrdMap<String, DataVal>,
    /// Retired fate mapping (`6`).
    pub retired_fates: OrdMap<String, DataVal>,
    /// Opposed/mutually-exclusive trait pairs (`13`).
    pub opposed_v2: Vec<Vec<String>>,
    /// Root-bond path rules (`4`).
    pub path_root_bonds: OrdMap<String, DataVal>,
    /// Sect policy hooks (`4`).
    pub policy_hooks: OrdMap<String, DataVal>,
    /// Interaction verb hooks (`19`).
    pub verb_hooks: Vec<DataVal>,
    /// Remaining scalar and formula tables (`fade_seasons`, `seed_fade_mult`, `row_premium`, `opinion`, `choice`, `inherit`, `roll`, `roll_v2`).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `combat_rules.json` bundle (`fighter_pools`, `fighter_gear`, `duel`, `beast`, `power`, `fight_engine`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatRulesDef {
    /// Minimum EHP ratio advised before engaging.
    pub advisor_min_ehp_ratio: f64,
    /// Power estimate weights (`5`).
    pub power: OrdMap<String, f64>,
    /// Fighter pool scaling constants.
    pub fighter_pools: OrdMap<String, DataVal>,
    /// Fighter gear scaling constants.
    pub fighter_gear: OrdMap<String, DataVal>,
    /// Fight engine toggle/sampling constants.
    pub fight_engine: OrdMap<String, DataVal>,
    /// Duel odds rules.
    pub duel: OrdMap<String, DataVal>,
    /// Beast naming/scaling rules.
    pub beast: OrdMap<String, DataVal>,
}

/// Complete `combat_rankings.json` ladder, anchor, and Elo calibration config.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatRankingsDef {
    /// Ranking data version digest.
    pub data_version: String,
    /// Baseline health Elo.
    pub health_elo: f64,
    /// Realm anchor Elos (`5`).
    pub anchors: Vec<f64>,
    /// Reference Elo ladders (`5` × `673`).
    pub ladders: Vec<Vec<f64>>,
    /// All remaining Elo calibration & budget knobs.
    pub config: OrdMap<String, DataVal>,
}

/// Complete `combat_reference_fighters.json` reference fighter pools.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatReferenceFightersDef {
    /// Reference fighter groups (`typical`, `top_end`, `top_end_the_tu`).
    pub fighters: OrdMap<String, Vec<DataVal>>,
}

/// Single precomputed cast rating entry from `cast_ratings.json` (`1,895` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CastRatingEntryDef {
    /// Precomputed base Elo rating.
    pub base: f64,
    /// Fight count used for calibration.
    pub fights: u32,
    /// Realm index.
    pub realm: u32,
    /// Build signature hash.
    pub sig: String,
}

/// Complete `cast_ratings.json` bundle (`1,895` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CastRatingsDef {
    /// File schema version (must be `1`).
    pub schema_version: u32,
    /// Rankings/ratings data version string (`data_version` in `cast_ratings.json`).
    pub data_version: String,
    /// Asset digest hash recorded inside `cast_ratings.json`.
    pub asset_digest: String,
    /// Deterministic 16-hex SHA-256 content digest computed from the loaded combat/build stems.
    pub computed_asset_digest: String,
    /// World history digest hash.
    pub world_history_version: String,
    /// `world_history.json` schema/data version this precompute targets.
    pub world_data_version: u32,
    /// Total precomputed entry count (`1,895`).
    pub count: u32,
    /// Precomputed beast count (`44`).
    pub beast_count: u32,
    /// Precomputed cast count (`1,851`).
    pub cast_count: u32,
    /// Precompute RNG seed.
    pub precompute_seed: u32,
    /// Rating entries keyed by cast/beast key (`1,895`).
    pub entries: OrdMap<String, CastRatingEntryDef>,
}

impl CastRatingsDef {
    /// Returns `true` when [`Self::computed_asset_digest`] is a populated 16-hex SHA-256
    /// digest matching `expected_v2_digest`.
    #[must_use]
    pub fn matches_computed_digest(&self, expected_v2_digest: &str) -> bool {
        self.computed_asset_digest.len() == 16
            && self
                .computed_asset_digest
                .bytes()
                .all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
            && self.computed_asset_digest == expected_v2_digest
    }

    /// Strictly verifies that [`Self::asset_digest`] matches [`Self::computed_asset_digest`].
    ///
    /// # Errors
    ///
    /// Returns [`SimError::Invariant`] if `computed_asset_digest` is invalid or differs from
    /// `asset_digest`.
    pub fn verify_cast_asset_digest_strict(&self) -> SimResult<()> {
        if !self.matches_computed_digest(&self.asset_digest) {
            return Err(SimError::Invariant {
                reason: format!(
                    "cast_ratings.asset_digest '{}' does not match computed SHA-256 content digest '{}'",
                    self.asset_digest, self.computed_asset_digest
                ),
            });
        }
        Ok(())
    }
}

/// Single Dao Do capability definition from `dao_do_capabilities.json` (`25` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoCapabilityDef {
    /// Capability numeric ID (`1..=25`).
    pub id: u32,
    /// Vietnamese display name.
    pub name: String,
    /// English display name.
    pub name_en: String,
    /// Capability tier (`"T2"`, etc.).
    pub tier: String,
    /// Closed-set NPC effect spec.
    pub npc_effect: OrdMap<String, DataVal>,
    /// Numeric/rule parameters.
    pub params: OrdMap<String, DataVal>,
    /// Human-readable description.
    pub desc: String,
    /// Incompatible capability IDs.
    pub incompatible: Vec<u32>,
    /// Mutually exclusive capability IDs.
    pub mutually_exclusive_with: Vec<u32>,
}

/// Achievement category from `meta_achievements.json` (`6` entries).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct AchievementCategoryDef {
    /// Category ID.
    pub id: String,
    /// Display name.
    pub name: String,
}

/// Single achievement from `meta_achievements.json` (`50` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct AchievementDef {
    /// Achievement ID.
    pub id: String,
    /// Category ID.
    pub category: String,
    /// Display name.
    pub name: String,
    /// Description prose.
    pub desc: String,
    /// Unlock condition payload.
    pub condition: OrdMap<String, DataVal>,
    /// Whether this achievement requires a single-life run (`4` achievements).
    pub one_life: bool,
    /// Whether this achievement requires surviving tribulation (`4` achievements).
    pub requires_tribulation: bool,
}

/// Complete `meta_achievements.json` bundle (`6` categories, `50` achievements).
#[derive(Debug, Default, Clone)]
pub struct MetaAchievementsDef {
    /// Achievement categories (`6`).
    pub categories: Vec<AchievementCategoryDef>,
    /// Interned achievements (`50`).
    pub achievements: Interner<AchievementDef>,
}

/// Single codex book definition from `meta_codex.json` (`10` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CodexBookDef {
    /// Book ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Condition to mark seen.
    pub seen_when: String,
    /// Condition to mark known.
    pub known_when: String,
    /// Effect summary.
    pub effect: String,
    /// Whether this book contributes to karma.
    pub counts_for_karma: bool,
    /// Whether this book tracks a known tier.
    pub has_known_tier: bool,
}

/// Complete `meta_codex.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MetaCodexDef {
    /// Karma earned by realm index (`5`).
    pub realm_karma: Vec<u32>,
    /// Heir cost by realm index (`5`).
    pub heir_cost: Vec<u32>,
    /// Codex books (`10`).
    pub books: Vec<CodexBookDef>,
    /// All remaining codex carryover knobs.
    pub config: OrdMap<String, DataVal>,
}

/// Complete `economy.json` bundle (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EconomyConfigDef {
    /// All lossless economy tuning sections (`money`, `classes`, `access`, `supply`, `demand`, `price`, `links`, `shop`, `local`, `provision`, `goods`, `shelf`, `crafted`, `appraisal`, `showcase`, `manual_leak`, `auction`, `grand_auctions`, `black_markets`).
    pub sections: OrdMap<String, DataVal>,
}

/// Complete `l10n_config.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct L10nConfigDef {
    /// Default fallback locale code (`"en"`).
    pub default_fallback_locale: String,
    /// Enabled locale codes (`3`).
    pub enabled_locales: Vec<String>,
    /// Remaining locale profiles, budgets, typography, and CI gates.
    pub config: OrdMap<String, DataVal>,
}

/// Presentation/UI/audio configuration stems kept loaded (no `_ => {}` drops)
/// with `_*` doc strings stripped.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PresentationConfigsDef {
    /// `audio_config.json`.
    pub audio_config: OrdMap<String, DataVal>,
    /// `dao_do_edge_styles.json`.
    pub dao_do_edge_styles: OrdMap<String, DataVal>,
    /// `dao_do_halos.json`.
    pub dao_do_halos: OrdMap<String, DataVal>,
    /// `sfx_recipes.json`.
    pub sfx_recipes: OrdMap<String, DataVal>,
    /// `tile_biome_art.json`.
    pub tile_biome_art: OrdMap<String, DataVal>,
    /// `ui_hud.json`.
    pub ui_hud: OrdMap<String, DataVal>,
    /// `ui_symbols.json`.
    pub ui_symbols: OrdMap<String, DataVal>,
    /// `ui_terms.json`.
    pub ui_terms: OrdMap<String, DataVal>,
    /// `ui_windows.json`.
    pub ui_windows: OrdMap<String, DataVal>,
}
