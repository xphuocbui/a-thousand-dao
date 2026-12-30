//! Typed combat engine, combat effect, and combat library definitions.
//!
//! Raw `serde_json::Value` trees are dropped immediately after ingestion;
//! heterogeneous rule payloads use compact [`DataVal`].

use sim_core::OrdMap;

use crate::data_val::DataVal;

/// Structured stat penalties, combat loadout rules, and life restrictions extracted from
/// a Way capstone (or Dao effect) `Closes:` clause (`T-007`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectClosesDef {
    /// Classification tag (`"stat"`, `"life"`, `"combat"`, or `"hybrid"`).
    pub kind: String,
    /// Structured stat penalties applied on `StatSheet` and fight compile.
    pub stat_mods: Vec<EffectLineDef>,
    /// Combat loadout / runtime rule restrictions (e.g., `max_arts`, `no_companions`).
    pub combat_rules: OrdMap<String, DataVal>,
    /// World / life / progression restrictions (e.g., `never_join_sect`, `heart_demon_floor`).
    pub life_rules: OrdMap<String, DataVal>,
}

/// Static stat line inside a combat effect (`lines` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectLineDef {
    /// Stat or mod key.
    pub key: String,
    /// Numeric value.
    pub value: f64,
    /// Scope tags.
    pub scope: Vec<String>,
}

/// Cross-stat projection inside a combat effect (`sheet_from` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SheetFromDef {
    /// Target stat key receiving the derived bonus.
    pub key: String,
    /// Source stat key queried via `StatSheet::total(from)`.
    pub from: String,
    /// Linear multiplier.
    pub factor: f64,
}

/// Effect count scaling declaration (`count` object in `combat_effects.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectCountDef {
    /// Target metric key (`"art_elements"`, `"empty_art_slots"`, `"root_elements"`, etc.).
    pub of: Option<String>,
    /// Optional upper cap on the computed count.
    pub cap: Option<f64>,
    /// Optional exact match requirement (count becomes `1.0` when equal, else `0.0`).
    pub exact: Option<f64>,
    /// Optional equipped item role filter (`"weapon"`, etc.).
    pub role: Option<String>,
    /// Optional art tag filter (`"sword"`, etc.).
    pub art_tag: Option<String>,
    /// Optional offset subtracted from the count.
    pub minus: i32,
}

/// Effect counter declaration (`counters` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectCounterDef {
    /// Counter identifier.
    pub id: String,
    /// Optional cap value.
    pub cap: Option<f64>,
    /// Optional initial value (`init` or `start`).
    pub init: Option<f64>,
    /// Optional duration in seconds.
    pub dur: Option<f64>,
    /// Optional per-stack lifetime in seconds.
    pub each_for: Option<f64>,
    /// Optional decay rate.
    pub decay: Option<f64>,
    /// Optional decay per pulse.
    pub decay_per_pulse: Option<f64>,
    /// Optional fractional decay share.
    pub decay_share: Option<f64>,
    /// Optional growing flag/value.
    pub growing: Option<DataVal>,
    /// Optional upkeep spec.
    pub upkeep: Option<DataVal>,
}

/// Effect state/stance declaration (`states` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectStateDef {
    /// State identifier.
    pub id: String,
    /// Whether this state starts active.
    pub start: bool,
    /// Optional element override token.
    pub override_element: Option<String>,
    /// Optional mutually-exclusive stance group.
    pub stance_group: Option<String>,
    /// Optional conditional modifier payload.
    pub mods: Vec<DataVal>,
}

/// Art tag grant rule (`art_tag_grant` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ArtTagGrantDef {
    /// Required existing art tag.
    pub if_tag: String,
    /// Tags added to matching arts.
    pub add_tags: Vec<String>,
    /// Optional replacement element.
    pub also_element: Option<String>,
}

/// Trigger record filter inside `combat_effects.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectFilterDef {
    /// Optional art ID match.
    pub art_id: Option<String>,
    /// Optional excluded art ID match(es) (accepts single string or array in JSON).
    pub not_art_id: Vec<String>,
    /// Optional damage type match.
    pub dtype: Option<String>,
    /// Optional element match.
    pub element: Option<String>,
    /// Optional art group match.
    pub group: Option<String>,
    /// Optional critical-hit requirement.
    pub is_crit: Option<bool>,
    /// Optional kind match.
    pub kind: Option<String>,
    /// Optional source match.
    pub source: Option<String>,
    /// Optional status match(es) (accepts single string or array in JSON).
    pub status: Vec<String>,
    /// Required tags.
    pub tags: Vec<String>,
    /// Forbidden tags.
    pub not_tags: Vec<String>,
}

/// Trigger condition entry inside `records[].if`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectCondDef {
    /// Read expression string (for example `"own.counter.ice_line"`).
    pub read: Option<String>,
    /// Comparison operator (`">="`, `"=="`, etc.).
    pub op: Option<String>,
    /// Literal comparison value.
    pub value: Option<DataVal>,
    /// Reference comparison expression.
    pub value_ref: Option<String>,
    /// Nested disjunction (`any` branch list).
    pub any: Vec<EffectCondDef>,
}

/// Single executable verb action inside `records[].do` (`{ verb: payload }`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectActionDef {
    /// Action verb name (38 known verbs such as `"mod"`, `"counter"`, `"cull"`, `"refuse_down"`).
    pub verb: String,
    /// Lossless typed action payload (map, bool, number, etc.).
    pub payload: DataVal,
}

/// Executable trigger record inside `combat_effects.json` (`records` array).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EffectRecordDef {
    /// Record identifier.
    pub id: String,
    /// Trigger event name (`"pulse"`, `"hit_landed"`, etc.).
    pub on: String,
    /// Optional event filter.
    pub filter: Option<EffectFilterDef>,
    /// Optional guard conditions.
    pub conds: Vec<EffectCondDef>,
    /// Ordered action list.
    pub actions: Vec<EffectActionDef>,
    /// Optional firing chance payload.
    pub chance: Option<DataVal>,
    /// Optional limit payload.
    pub limit: Option<DataVal>,
    /// Optional scale payload.
    pub scale: Option<DataVal>,
    /// Optional fixed flag/value.
    pub fixed: Option<DataVal>,
    /// Optional held flag/value.
    pub held: Option<DataVal>,
}

/// Full typed combat effect definition from `combat_effects.json` (`6,051` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatEffectDef {
    /// Effect dictionary key.
    pub key: String,
    /// Rule prose description.
    pub rule: String,
    /// Provenance source string.
    pub source: String,
    /// Host domains (e.g., `["dao"]`).
    pub hosts: Vec<String>,
    /// Primary host domain string if present.
    pub host: Option<String>,
    /// All host Dao Way IDs from `combat_effects.json` (`5,468` entries).
    pub host_dao_list: Vec<String>,
    /// When `true`, effect compiles to `Inert` and is skipped in combat (`633` entries).
    pub not_run: bool,
    /// Optional reason string when `not_run` is encoded as a string (`8` entries).
    pub not_run_reason: Option<String>,
    /// Optional pending implementation marker.
    pub pending: bool,
    /// Optional pending detail note when `pending` is a string.
    pub pending_note: Option<String>,
    /// Optional lore-only marker.
    pub lore_only: bool,
    /// Optional approximate marker.
    pub approx: bool,
    /// Optional approximation note when `approx` is a string.
    pub approx_note: Option<String>,
    /// Optional no-ward restriction.
    pub no_ward: bool,
    /// Optional Flesh Made Saint `body_as_L3` flag.
    pub body_as_l3: bool,
    /// Optional disable-full-set flag.
    pub disable_full_set: bool,
    /// Optional diagram-always flag.
    pub diagram_always: bool,
    /// Optional carried-ground flag.
    pub carried_ground: bool,
    /// Optional static modifier entries (`static` field when present as a list).
    pub static_mods: Vec<EffectLineDef>,
    /// Optional NPC eligibility marker.
    pub npc: Option<DataVal>,
    /// Optional reserve flag/payload.
    pub reserve: Option<DataVal>,
    /// Optional tag restriction.
    pub only_tag: Option<String>,
    /// Optional engine choice payload.
    pub engine_choice: Option<DataVal>,
    /// Optional minimum cooldown for granted free slots.
    pub free_slots_min_cd: Option<f64>,
    /// Optional count-scaling specification (`count` object, 12 effects).
    pub count: Option<EffectCountDef>,
    /// Static modifier lines.
    pub lines: Vec<EffectLineDef>,
    /// Post-item derived stat projections (`sheet_from`).
    pub sheet_from: Vec<SheetFromDef>,
    /// Declared counters.
    pub counters: Vec<EffectCounterDef>,
    /// Declared states/stances.
    pub states: Vec<EffectStateDef>,
    /// Pool multipliers (`n_body`, `n_qi`, etc.).
    pub pool_more: OrdMap<String, f64>,
    /// Element stack aliasing map (`stack_alias`).
    pub stack_alias: OrdMap<String, Vec<String>>,
    /// Art tag grant rules (`art_tag_grant`).
    pub art_tag_grant: Vec<ArtTagGrantDef>,
    /// Free slot grants (`free_slots`).
    pub free_slots: OrdMap<String, u32>,
    /// Unscoped-to-scoped modifier mapping if present.
    pub unscoped_to_scope: Option<DataVal>,
    /// Executable trigger records.
    pub records: Vec<EffectRecordDef>,
    /// Optional structured `Closes:` stat penalties, combat rules, and life restrictions (`T-007`).
    pub closes: Option<EffectClosesDef>,
    /// Number of declared counters.
    pub counter_count: u16,
    /// Number of executable effect records.
    pub record_count: u16,
}

/// Status effect rule definition from `combat_engine.json` `STATUS`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatStatusDef {
    /// Status ID key.
    pub id: String,
    /// Kind (`"tick"`, `"debuff"`, etc.).
    pub kind: String,
    /// Optional damage type.
    pub dtype: String,
    /// Optional tick coefficient.
    pub c_tick: f64,
    /// Base duration in seconds (`None` means infinite until cleansed, e.g. `corpse_rot`).
    pub dur: Option<f64>,
    /// Maximum stack count (`None` means uncapped stacks, e.g. `stagnation`, `drunk`).
    pub cap: Option<u32>,
    /// Whether stacks track independent timers.
    pub own_timers: bool,
    /// Full lossless status parameters for the combat engine.
    pub fields: OrdMap<String, DataVal>,
}

/// Combat prep choice rule specification from `combat_engine.json` `PREP_CHOICES`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PrepChoiceSpecDef {
    /// Prep choice ID.
    pub id: String,
    /// Owning Dao Way ID.
    pub way: String,
    /// Required effect key name.
    pub requires_effect: String,
    /// Allowed combat situations (`"foreseen"`, `"ambush"`, etc.).
    pub allowed_situations: Vec<String>,
    /// Selection mode (`"int_range"`, `"multi"`, `"single"`, etc.).
    pub mode: String,
    /// Full lossless choice fields (`min`, `max`, `options`, `option_mods`, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Complete `combat_engine.json` definition table.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatEngineDef {
    /// Engine constants `K` (`71` entries).
    pub k: OrdMap<String, DataVal>,
    /// Per-realm attack/defence base unit `U` (`5` realms).
    pub u: Vec<f64>,
    /// Per-realm suppression curve `SUPP` (`5` realms).
    pub supp: Vec<f64>,
    /// Per-realm block unit curve `BLOCK_UNIT` (`5` realms).
    pub block_unit: Vec<f64>,
    /// Element buff definitions (`BUFF`).
    pub buff: OrdMap<String, OrdMap<String, f64>>,
    /// Element debuff definitions (`DEBUFF`).
    pub debuff: OrdMap<String, OrdMap<String, f64>>,
    /// Status catalogue (`STATUS`, `34` entries).
    pub status: OrdMap<String, CombatStatusDef>,
    /// Element -> tick type map (`TICK_TYPE`).
    pub tick_type: OrdMap<String, String>,
    /// Element -> damage/element type map (`ELEM_TYPE`).
    pub elem_type: OrdMap<String, String>,
    /// Ordered trigger event names (`EVENTS`, `38` entries).
    pub events: Vec<String>,
    /// Ordered mod key names (`MOD_KEYS`, `114` entries).
    pub mod_keys: Vec<String>,
    /// Ordered action verb names (`ACTIONS`, `39` entries).
    pub actions: Vec<String>,
    /// Character mod translation tables (`CHARACTER_MODS`).
    pub character_mods: OrdMap<String, DataVal>,
    /// Trigger event alias map (`EVENT_ALIAS`).
    pub event_alias: OrdMap<String, String>,
    /// Request tag allowlist (`REQUEST_TAGS`).
    pub request_tags: Vec<String>,
    /// Preparation choice rules (`PREP_CHOICES`, `13` entries).
    pub prep_choices: OrdMap<String, PrepChoiceSpecDef>,
    /// Standalone beast strike templates (`BEAST_STANDALONE_STRIKES`).
    pub beast_standalone_strikes: OrdMap<String, DataVal>,
}

/// Static combat art definition from `combat_library.json` (`668` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatArtDef {
    /// Canonical art ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Art element.
    pub element: String,
    /// Art kind.
    pub kind: String,
    /// Owning group slug.
    pub group: String,
    /// Cooldown in seconds.
    pub cooldown: f32,
    /// Cast / resource cost share.
    pub cost_share: f32,
    /// Tag labels.
    pub tags: Vec<String>,
    /// Full lossless art payload (steps, effects, counters, states, buff, debuff, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Static combat item modifier line.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatModDef {
    /// Modifier key.
    pub key: String,
    /// Numeric value.
    pub value: f64,
    /// Optional scope tags.
    pub scope: Vec<String>,
}

/// Static combat ward attached to an item template.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatWardDef {
    /// Ward ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Raw typed ward fields (`model`, `payload`, `drain_base`, `block`, etc.).
    pub fields: OrdMap<String, DataVal>,
    /// Unsupported/skipped ward field notes.
    pub not_run: Vec<String>,
}

/// Static combat item template from `combat_library.json` (`754` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatItemDef {
    /// Canonical item template ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Equipment role (`"body_gear"`, etc.).
    pub role: String,
    /// Number of modifiers.
    pub modifier_count: u16,
    /// Number of attached arts.
    pub art_count: u16,
    /// Number of attached wards.
    pub ward_count: u16,
    /// Modifier lines.
    pub modifiers: Vec<CombatModDef>,
    /// Attached art definitions/references.
    pub arts: Vec<DataVal>,
    /// Reserve art definitions/references.
    pub reserve_arts: Vec<DataVal>,
    /// Item art tags (legacy flat view; empty for nested `list[list[str]]`, use `art_tags_groups`).
    pub art_tags: Vec<String>,
    /// Grouped item art tags preserving `combat_library.json`'s `list[list[str]]` shape.
    pub art_tags_groups: Vec<Vec<String>>,
    /// Attached effect names/definitions.
    pub effects: Vec<DataVal>,
    /// Attached ward definitions.
    pub wards: Vec<CombatWardDef>,
}

/// Static weapon/artifact base template from `combat_library.json` (`32` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatBaseDef {
    /// Base ID.
    pub id: String,
    /// Allowed equipment roles.
    pub roles: Vec<String>,
    /// Optional common art ID.
    pub common_art: Option<String>,
    /// Optional common ward ID (string value directly, or `id` from `common_ward_obj`).
    pub common_ward: Option<String>,
    /// Full lossless `common_ward` object when authored as a JSON object (`4` bases).
    pub common_ward_obj: Option<DataVal>,
}

/// Technique unlock entry inside `combat_library.json` `tech_effects`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct CombatTechEffectDef {
    /// Effect display name.
    pub name: String,
    /// Technique layer unlocking this effect.
    pub unlock_layer: u32,
}

/// Metadata & defaults extracted from `combat_library.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatLibraryMetaDef {
    /// All top-level library constants (excluding `file_defaults` and `build_defaults`).
    pub constants: OrdMap<String, DataVal>,
    /// Extracted `constants.file_defaults`.
    pub file_defaults: OrdMap<String, DataVal>,
    /// Extracted `constants.build_defaults`.
    pub build_defaults: OrdMap<String, DataVal>,
    /// Technique ID -> unlocked combat effects.
    pub tech_effects: OrdMap<String, Vec<CombatTechEffectDef>>,
    /// Per-realm typical baseline fighters (`5` entries).
    pub typical: Vec<DataVal>,
}
