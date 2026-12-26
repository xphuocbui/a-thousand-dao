//! Full typed definitions for quests, NPC interactions, dialogue lines,
//! NPC agency, emergent arcs, relationships, and dynamic ages.

use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;

/// Single stage inside a quest template (`quest_templates.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct QuestStageDef {
    /// Stage kind (`"visit"`, `"deliver"`, `"fight"`, etc.).
    pub kind: String,
    /// Stage title.
    pub title: String,
    /// Stage description text (variant `0` when authored as an array; see [`Self::text_lines`]).
    pub text: String,
    /// All stage description lines (`853/853` stages in `quest_templates.json`).
    pub text_lines: Vec<String>,
    /// Time window in seasons.
    pub window: Option<i32>,
    /// Duration/hold seasons if applicable.
    pub seasons: Option<i32>,
    /// Place slot binding key.
    pub place_slot: String,
    /// Target slot binding key.
    pub target_slot: String,
    /// Required item class if any.
    pub item_class: String,
    /// Minimum item quality if any.
    pub quality_min: Option<u32>,
    /// Minimum target level if any.
    pub target_level: Option<u32>,
    /// Deliver share ratio if applicable.
    pub deliver_share: Option<f64>,
    /// Additional polymorphic stage fields (`presence`, `if_target_lost`, `use_mission_param`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Outcome record inside a quest template (`quest_templates.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct QuestOutcomeDef {
    /// Trigger condition (`"success"`, `"fail"`, etc.).
    pub on: String,
    /// Affected role (`"offerer"`, `"target"`, etc.).
    pub role: String,
    /// Effect kind (`"wealth"`, `"standing"`, `"injury"`, `"rank"`, `"death"`).
    pub effect: String,
    /// Optional fixed amount.
    pub amount: Option<f64>,
    /// Optional proportional share.
    pub amount_share: Option<f64>,
}

/// Authored quest template from `quest_templates.json` (`225` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct QuestTemplateDef {
    /// Template ID.
    pub id: String,
    /// Display name template.
    pub name: String,
    /// Quest tier (`"errand"`, `"ordinary"`, `"major"`, `"legendary"`).
    pub tier: String,
    /// Allowed offer sources.
    pub offer_kinds: Vec<String>,
    /// Fact triggers.
    pub fact_kinds: Vec<String>,
    /// Allowed place kinds.
    pub place_kinds: Vec<String>,
    /// Minimum realm index.
    pub realm_min: u32,
    /// Maximum realm index.
    pub realm_max: u32,
    /// Selection weight.
    pub weight: f32,
    /// Optional sect war requirement.
    pub requires_sect_war: bool,
    /// Stake description template.
    pub stake_text: String,
    /// Offer dialogue variants.
    pub offer_text: Vec<String>,
    /// Slot bindings.
    pub slots: OrdMap<String, DataVal>,
    /// Parameter ranges.
    pub params: OrdMap<String, DataVal>,
    /// Ordered quest stages.
    pub stages: Vec<QuestStageDef>,
    /// Rare reward specification.
    pub rare_reward: Option<DataVal>,
    /// Outcome definitions.
    pub outcomes: Vec<QuestOutcomeDef>,
}

/// Complete `quest_rules.json` rules and tuning knobs.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct QuestRulesDef {
    /// All lossless quest rules, tier curves, bounds, and allowed enums.
    pub config: OrdMap<String, DataVal>,
}

/// Single NPC interaction verb from `npc_interactions.json` (`36` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct InteractionVerbDef {
    /// Verb ID (`"greet"`, etc.).
    pub id: String,
    /// English name.
    pub name: String,
    /// Vietnamese name.
    pub name_vi: String,
    /// Interaction group (`"social"`, etc.).
    pub group: String,
    /// Optional trait hook key.
    pub trait_hook: String,
    /// Optional source trait key.
    pub source_trait: String,
    /// Trait side token.
    pub side: String,
    /// Season time cost.
    pub time: f64,
    /// Cooldown in seasons.
    pub cooldown: u32,
    /// Always accepted flag.
    pub always_accept: bool,
    /// Bypass per-season interaction cap.
    pub bypass_season_limit: bool,
    /// Requires UI confirmation.
    pub confirm: bool,
    /// Optional parameter kind.
    pub param_kind: String,
    /// Base acceptance bias (`b_v`).
    pub b_v: f64,
    /// Numeric sub-bias (`sub_b_v`, `0.0` when authored as a dict).
    pub sub_b_v: f64,
    /// Per-sub-action acceptance bias dict (for example `help`: `loan`, `guide`, `introduction`).
    pub sub_b_v_map: OrdMap<String, f64>,
    /// Gain scale (`g_v`).
    pub g_v: f64,
    /// Verb tags.
    pub tags: Vec<String>,
    /// World/relation flag modifiers.
    pub flag_mods: OrdMap<String, DataVal>,
    /// Precondition checks.
    pub requirements: Vec<DataVal>,
    /// Show greyed out when requirements fail.
    pub show_greyed_on_req_fail: bool,
    /// Required result keys.
    pub required_results: Vec<String>,
    /// Effects on acceptance.
    pub accept_effects: Vec<DataVal>,
    /// Effects on refusal.
    pub refuse_effects: Vec<DataVal>,
}

/// Complete `npc_interactions.json` bundle (`36` verbs, knobs, conditions, effects, clan ripple).
#[derive(Debug, Default, Clone)]
pub struct NpcInteractionsDef {
    /// Interaction knobs (`36`, including numeric knobs, `trade_bands`, and `attitude_bands`).
    pub knobs: OrdMap<String, DataVal>,
    /// Allowed condition tokens (`22`).
    pub allowed_conditions: Vec<String>,
    /// Allowed effect tokens (`28`).
    pub allowed_effects: Vec<String>,
    /// Interaction event keys (`8`).
    pub interaction_events: Vec<String>,
    /// Clan attitude ripple parameters.
    pub clan_ripple: OrdMap<String, f64>,
    /// Interned interaction verbs (`36`).
    pub verbs: Interner<InteractionVerbDef>,
}

/// World-flag reactive dialogue line (`npc_dialogue_lines.json`, `346` entries).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct WorldFlagLineDef {
    /// Line ID.
    pub id: String,
    /// Matching verbs.
    pub verbs: Vec<String>,
    /// Matching result tokens.
    pub results: Vec<String>,
    /// Required world flags.
    pub requires_flags: Vec<String>,
    /// Forbidden world flags.
    pub forbidden_flags: Vec<String>,
    /// Matching speaker sect keys.
    pub sect_keys: Vec<String>,
    /// Matching region IDs.
    pub region_ids: Vec<u32>,
    /// Matching tones.
    pub tones: Vec<String>,
    /// Cast keys excluded from matching this line (`202/346` entries).
    pub exclude_cast_keys: Vec<String>,
    /// Dialogue line text.
    pub text: String,
}

/// Bond-specific dialogue line (`npc_dialogue_lines.json`, `200` entries).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct BondLineDef {
    /// Line ID.
    pub id: String,
    /// Target cast key referenced in the bond.
    pub target_cast_key: String,
    /// Matching tie kinds (`"dao_lu"`, etc.).
    pub tie_kinds: Vec<String>,
    /// Matching speaker sect keys.
    pub speaker_sect_keys: Vec<String>,
    /// Matching verbs.
    pub verbs: Vec<String>,
    /// Matching result tokens.
    pub results: Vec<String>,
    /// Dialogue line text.
    pub text: String,
}

/// Regional rumour line (`npc_dialogue_lines.json`, `254` entries).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct RegionalRumourDef {
    /// Rumour ID.
    pub id: String,
    /// Region ID.
    pub region_id: u32,
    /// Related sect key.
    pub sect_key: String,
    /// Related continent place ID.
    pub place_cid: Option<u32>,
    /// Related story ID.
    pub story_id: String,
    /// Required world flags.
    pub requires_flags: Vec<String>,
    /// Forbidden world flags.
    pub forbidden_flags: Vec<String>,
    /// Rumour line text.
    pub text: String,
}

/// Complete `npc_dialogue_lines.json` bundle (`1.25 MB` typed lookup tables).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct NpcDialogueLinesDef {
    /// Valid tone slugs (`8`).
    pub tones: Vec<String>,
    /// Trait -> tone mapping (`37`).
    pub tone_by_trait: OrdMap<String, String>,
    /// Address form lookup (`12`, `{you, self}`).
    pub address_table: OrdMap<String, OrdMap<String, String>>,
    /// Supported interpolation tokens (`17`).
    pub supported_tokens: Vec<String>,
    /// Authored per-person lines (`569`): `cast_key -> verb -> result -> Vec<line>`.
    pub person_lines: OrdMap<String, OrdMap<String, OrdMap<String, Vec<String>>>>,
    /// Generic verb lines (`36`): `verb -> result -> tone -> Vec<line>`.
    pub lines: OrdMap<String, OrdMap<String, OrdMap<String, Vec<String>>>>,
    /// World-flag reactive lines (`346`).
    pub world_flag_lines: Vec<WorldFlagLineDef>,
    /// Bond reactive lines (`200`).
    pub bond_lines: Vec<BondLineDef>,
    /// Regional rumour lines (`254`).
    pub regional_rumours: Vec<RegionalRumourDef>,
}

/// Complete `npc_agency.json` configuration.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct NpcAgencyDef {
    /// File version (`1..=999`).
    pub version: u32,
    /// Full lossless agency tuning knobs, colocation tables, formula_b, mortality, and aliases.
    pub config: OrdMap<String, DataVal>,
    /// Milestone definitions (`10`).
    pub milestone_kinds: Vec<DataVal>,
    /// Ambition definitions (`10`).
    pub ambitions: Vec<DataVal>,
}

/// Variant definition inside an emergent arc family (`npc_emergent_arcs.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ArcVariantDef {
    /// Variant ID.
    pub id: String,
    /// Localization title key.
    pub title_key: String,
    /// Fallback flag (`true` when bool `true` or non-empty dict).
    pub fallback: bool,
    /// Full lossless fallback specification dict (`32/32` variants).
    pub fallback_spec: Option<DataVal>,
    /// Ordered stage definitions.
    pub stages: Vec<DataVal>,
}

/// Emergent arc family (`npc_emergent_arcs.json`, `8` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ArcFamilyDef {
    /// Family ID.
    pub id: String,
    /// Localization name key.
    pub name_key: String,
    /// Localization description key.
    pub desc_key: String,
    /// Base selection weight.
    pub base_weight: f64,
    /// Target population share.
    pub target_share: f64,
    /// Role definitions.
    pub roles: DataVal,
    /// Minimum realm index.
    pub min_realm: u32,
    /// Requires tie or hostility flag (`None` when omitted in JSON).
    pub requires_tie_or_hostility: Option<bool>,
    /// Allows same sect flag (`None` when omitted in JSON).
    pub allows_same_sect: Option<bool>,
    /// Romance flag.
    pub is_romance: bool,
    /// Respects celibate traits flag.
    pub respects_celibate: bool,
    /// Prefers sect member flag.
    pub prefers_sect_member: bool,
    /// Default lethal cause tag.
    pub default_lethal_cause: String,
    /// Ripple target rules.
    pub ripple_targets: DataVal,
    /// Authored story variants.
    pub variants: Vec<ArcVariantDef>,
}

/// Complete `npc_emergent_arcs.json` bundle (`21` config knobs, `8` families).
#[derive(Debug, Default, Clone)]
pub struct NpcEmergentArcsDef {
    /// File version (`1..=999`).
    pub version: u32,
    /// Arc pacing and cap config (`21`).
    pub config: OrdMap<String, DataVal>,
    /// Interned arc families (`8`).
    pub families: Interner<ArcFamilyDef>,
}

/// Complete `npc_relationships.json` rules.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct NpcRelationshipsDef {
    /// All lossless tie caps, deltas, thresholds, and inheritance ratios.
    pub config: OrdMap<String, DataVal>,
}

/// Complete `dynamic_ages.json` rules and era archetypes.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DynamicAgesDef {
    /// File version (`1..=999`).
    pub version: u32,
    /// Initial era identifier (`"great_compact"`).
    pub initial_era_id: String,
    /// Era archetypes (`6`) with modifier maps.
    pub archetypes: Vec<DataVal>,
    /// All remaining dynamic ages knobs (`drama_floor`, `hegemon_overextension`, `power_weights`, caps).
    pub config: OrdMap<String, DataVal>,
}
