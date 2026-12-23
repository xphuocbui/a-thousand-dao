//! Persisted entity records for `people`, `items`, and `sects` from `state_census.json`.
//!
//! Currency invariants (compile-time enforced):
//! - [`PersonRecord`] intentionally has **NO `linh_thach` field**.
//! - [`SectRecord`] intentionally has **NO `treasury` field**.
//!
//! All Linh Thach balances live exclusively inside `sim_state::MoneyLedger`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId};

/// Complete persisted record for a cultivator/NPC/beast (`164` non-currency census fields).
///
/// `linh_thach` is deliberately absent so an unbooked purse write cannot compile.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonRecord {
    /// Canonical person ID (e.g., `"p1"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Optional epithet/nickname.
    pub nickname: Option<String>,
    /// Gender token (`"male"`, `"female"`, etc.).
    pub gender: Option<String>,
    /// Living status (mirrored in `WorldDb`'s private `living` index).
    pub alive: bool,
    /// True for the active player character.
    pub is_player: bool,
    /// True for spirit beasts.
    pub is_beast: bool,
    /// Current age in years.
    pub age: f64,
    /// Marked aged/elderly.
    pub aged_old: bool,
    /// Birth year.
    pub born_year: Option<i64>,
    /// Death year.
    pub death_year: Option<i64>,
    /// Cause of death string.
    pub death_cause: Option<String>,
    /// Creation source (`"worldgen"`, etc.).
    pub created_by: Option<String>,
    /// Visual age band token.
    pub visual_age_band: Option<String>,
    /// Origin slug.
    pub origin: Option<String>,
    /// Archetype slug.
    pub archetype: Option<String>,
    /// Birth mode token.
    pub birth_mode: Option<String>,
    /// Role token.
    pub role: Option<String>,
    /// Beast species slug.
    pub species: Option<String>,
    /// Portrait asset path.
    pub portrait_path: Option<String>,
    /// Cast roster key (if authored cast).
    pub cast_key: Option<String>,
    /// Authored rank slug.
    pub authored_rank: Option<String>,
    /// Build source tag.
    pub build_source: Option<String>,
    /// Background string/object.
    pub background: Option<Value>,
    /// Canonical dao slug.
    pub canonical_dao: Option<String>,
    /// Scripted dao override.
    pub scripted_dao: Option<Value>,
    /// Dao facet slug.
    pub dao_facet: Option<String>,
    /// Dao lineage ID.
    pub dao_lineage_id: Option<String>,
    /// Su mon lineage ID.
    pub su_mon_lineage_id: Option<String>,
    /// Current sect ID string (managed via `WorldDb::set_person_sect`).
    pub sect_id: Option<String>,
    /// Current sect rank token.
    pub sect_rank: Option<String>,
    /// Last sect ID string.
    pub last_sect_id: Option<String>,
    /// Last sect rank token.
    pub last_sect_rank: Option<String>,
    /// Whether this person ever joined a sect.
    pub ever_joined_sect: Option<bool>,
    /// Joined season index.
    pub joined_season: Option<i64>,
    /// Joined year.
    pub joined_year: Option<i64>,
    /// Clan ID string (managed via `WorldDb::set_person_clan`).
    pub clan_id: Option<String>,
    /// Family ID string.
    pub family_id: Option<String>,
    /// Current place ID string (managed via `WorldDb::set_person_location`).
    pub location_id: Option<String>,
    /// Home place ID string.
    pub home_id: Option<String>,
    /// Birthplace ID string.
    pub birthplace: Option<String>,
    /// Owning master/owner ID (for beasts/servants).
    pub owner_id: Option<String>,
    /// Parent person ID.
    pub parent_id: Option<String>,
    /// Co-parent person ID.
    pub co_parent_id: Option<String>,
    /// Master person ID.
    pub master_id: Option<String>,
    /// Spouse person ID.
    pub spouse_id: Option<String>,
    /// Marital status token.
    pub marital_status: Option<String>,
    /// Whether open to romance.
    pub romance_open: Option<bool>,
    /// Late spouse name/record.
    pub late_spouse: Option<Value>,
    /// Late dao lu name/record.
    pub late_dao_lu: Option<Value>,
    /// Past spouses list.
    pub past_spouses: Vec<Value>,
    /// Past su-do records.
    pub past_su_do: Vec<Value>,
    /// Leaders served under.
    pub served_under: Option<String>,
    /// Realm index (`0..=4`).
    pub realm_index: i64,
    /// Stage inside realm (`0..=3`).
    pub stage: i64,
    /// Level.
    pub level: i64,
    /// Peak level achieved.
    pub level_peak: i64,
    /// Current cultivation XP (`tu_vi`).
    pub tu_vi: f64,
    /// Cultivation root descriptor.
    pub root: Option<Value>,
    /// Spirit root (`linh_can`).
    pub linh_can: Option<Value>,
    /// Natural talents (`thien_phu`).
    pub thien_phu: Option<Value>,
    /// Power estimate.
    pub power: Option<f64>,
    /// Vitality fraction.
    pub vitality: f64,
    /// Pill toxin (`dan_doc`).
    pub dan_doc: f64,
    /// Heart demon (`tam_ma`).
    pub tam_ma: f64,
    /// Lifespan bonus years.
    pub lifespan_bonus: f64,
    /// Loyalty rating.
    pub loyalty: Option<f64>,
    /// Bond descriptor/score.
    pub bond: Option<Value>,
    /// Years bonded.
    pub bond_years: Option<f64>,
    /// Attitude value/dict.
    pub attitude: Option<Value>,
    /// Province modifier float (note: NOT a province ID in Godot data!).
    pub prov: Option<f64>,
    /// Stone boost modifier.
    pub stone_boost: Option<f64>,
    /// Breakthrough insight flag.
    pub has_insight: Option<bool>,
    /// Advance insight percentage points.
    pub advance_insight_pp: Option<f64>,
    /// Edge flag.
    pub has_edge: Option<bool>,
    /// Breakthrough fate descriptor.
    pub bt_fate: Option<Value>,
    /// Bare breakthrough attempts count.
    pub bare_attempts: i64,
    /// Failed pills count.
    pub failed_pills: i64,
    /// Heart demon used count/bool.
    pub heart_demon_used: Option<Value>,
    /// Talisman used flag.
    pub talisman_used: Option<bool>,
    /// Hoa Than root tier.
    pub hoa_than_root_tier: Option<i64>,
    /// Sun dao tam realm gained.
    pub sun_dao_tam_realm_gained: Option<Value>,
    /// Season time used.
    pub season_time_used: Option<f64>,
    /// Injured seasons remaining.
    pub injured_seasons: Option<i64>,
    /// Injured this season flag.
    pub injured_this_season: Option<bool>,
    /// Hatched flag (beasts).
    pub hatched: Option<bool>,
    /// Hatched this season flag.
    pub hatched_this_season: Option<bool>,
    /// Active in combat flag.
    pub active_in_combat: Option<bool>,
    /// Natal beast/item flag.
    pub is_natal: Option<bool>,
    /// Natal item ID.
    pub natal_item_id: Option<String>,
    /// Natal anchor season.
    pub natal_anchor_season: Option<i64>,
    /// Natal base seasons.
    pub natal_base_seasons: Option<i64>,
    /// Natal paused flag.
    pub natal_paused: Option<bool>,
    /// Natal seasons accumulated.
    pub natal_seasons: Option<f64>,
    /// Sealing exhaustion seasons remaining.
    pub sealing_exhaustion_seasons: i64,
    /// Active sealing job descriptor.
    pub sealing_job: Option<Value>,
    /// Abode grade.
    pub abode_grade: Option<i64>,
    /// Abode slot index.
    pub abode_slot: Option<Value>,
    /// Abode unpaid seasons.
    pub abode_unpaid: Option<i64>,
    /// Last feud year.
    pub last_feud_year: Option<i64>,
    /// Last talk season.
    pub last_talk_season: Option<i64>,
    /// Last trait shift season.
    pub last_trait_shift_season: Option<i64>,
    /// Blink year.
    pub blink_year: Option<i64>,
    /// Met player flag.
    pub met_player: Option<bool>,
    /// Visited flag/list.
    pub visited: Option<Value>,
    /// Cast compacted stub flag.
    pub cast_compacted: Option<bool>,
    /// Dead NPC compacted stub flag.
    pub compacted: Option<bool>,
    /// Dead-legend ledger/bio milestone marker.
    pub has_ledger_or_biography_milestone: Option<bool>,
    /// Tree baseline version string.
    pub tree_baseline: Option<String>,
    /// Available tree points.
    pub tree_points: Option<i64>,
    /// Quest tree points used.
    pub quest_tree_points_used: Option<i64>,
    /// Quest gain total weight.
    pub quest_gain_total_w: Option<f64>,
    /// Way glimpses used map/count.
    pub way_glimpses_used: Option<Value>,
    /// Great project raw stamina used map/value.
    pub gp_st_raw_used: Option<Value>,
    /// Great project stamina season.
    pub gp_st_season: Option<i64>,
    /// Estate snapshot at death.
    pub estate_at_death: Option<Value>,
    /// Main technique ID.
    pub main_tech: Option<String>,
    /// Second technique ID.
    pub second_tech: Option<String>,
    /// Auxiliary technique IDs.
    pub aux_tech: Vec<String>,
    /// Combat state/cache.
    pub combat: Option<Value>,
    /// Active diagram loadout.
    pub diagram: Option<Value>,
    /// Foreseen ambush preset.
    pub diagram_preset_foreseen: Option<Value>,
    /// Ambush preset.
    pub diagram_preset_ambush: Option<Value>,
    /// Equipped items map.
    pub equipped: Option<Value>,
    /// Equipment slots descriptor.
    pub equip_slots: Option<Value>,
    /// Slotted talismans.
    pub slotted_talismans: Option<Value>,
    /// Slotted phu bao.
    pub slotted_phu_bao: Option<Value>,
    /// Talisman pouch.
    pub talisman_pouch: Option<Value>,
    /// Technique map keyed by tech ID (hydrated!).
    pub techniques: OrdMap<String, Value>,
    /// Unlocked Dao Do tree nodes (hydrated from base64 u16 LE!).
    pub tree_nodes: Vec<Value>,
    /// Open Way nodes.
    pub way_nodes_open: Option<Value>,
    /// Unlocked Ways.
    pub ways_unlocked: Option<Value>,
    /// Side tree ranks.
    pub side_tree_ranks: Option<Value>,
    /// Dao Do masteries.
    pub dao_do_masteries: Option<Value>,
    /// Learned skills.
    pub skills: Option<Value>,
    /// Unlocked capabilities.
    pub capabilities: Option<Value>,
    /// NPC traits dictionary.
    pub npc_traits: Option<Value>,
    /// Legacy traits array.
    pub traits: Vec<Value>,
    /// Perks list.
    pub perks: Vec<Value>,
    /// Tags list.
    pub tags: Vec<Value>,
    /// Owned beasts list.
    pub beasts: Vec<Value>,
    /// Insect colonies list/map.
    pub insect_colonies: Option<Value>,
    /// Formations list/map.
    pub formations: Option<Value>,
    /// Known blueprints.
    pub known_blueprints: Vec<Value>,
    /// Known diagrams.
    pub known_diagrams: Vec<Value>,
    /// Known talisman patterns.
    pub known_talisman_patterns: Vec<Value>,
    /// Breakthrough ages map.
    pub breakthrough_ages: Option<Value>,
    /// Breakthrough attempt log.
    pub attempt_log: Vec<Value>,
    /// Pill usage map.
    pub pill_uses: Option<Value>,
    /// Active cap usage map.
    pub cap_used: Option<Value>,
    /// Fight meters map.
    pub fight_meters: Option<Value>,
    /// Active visits list/map.
    pub active_visits: Option<Value>,
    /// Met person IDs list.
    pub met_list: Vec<Value>,
    /// Tie row IDs cached on person.
    pub tie_rows: Vec<Value>,
    /// Interaction buffs.
    pub interaction_buffs: Option<Value>,
    /// Interaction flags.
    pub interaction_flags: Option<Value>,
    /// Tribulation buffs.
    pub tribulation_buffs: Option<Value>,
    /// Quest boons.
    pub quest_boons: Option<Value>,
    /// Player milestones.
    pub player_milestones: Option<Value>,
    /// Wants / ambitions list/map.
    pub wants: Option<Value>,
    /// Primary secret.
    pub secret: Option<Value>,
    /// Secrets collection.
    pub secrets: Option<Value>,
    /// Agent state dictionary.
    pub agent: Option<Value>,
    /// Compacted memories (hydrated!).
    pub memories: Vec<Value>,
    /// Compacted life ledger (hydrated!).
    pub life_ledger: Vec<Value>,
    /// Extension map for rare/polymorphic keys absent from the core census.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

impl PersonRecord {
    /// Parses [`Self::sect_id`] into a typed [`SectId`] when non-empty.
    #[must_use]
    pub fn parsed_sect_id(&self) -> Option<SectId> {
        self.sect_id.as_deref().and_then(|s| s.parse().ok())
    }

    /// Parses [`Self::id`] into a typed [`PersonId`].
    #[must_use]
    pub fn parsed_id(&self) -> Option<PersonId> {
        self.id.parse().ok()
    }
}

/// Complete persisted record for an item instance (`72` census fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemRecord {
    /// Canonical item ID (`"i1"`).
    pub id: String,
    /// Owner string key (`"p1"`, `"l220"`, `"market:..."`, `"auction:..."`).
    pub owner_id: Option<String>,
    /// Item kind (`"cong_phap"`, `"artifact"`, etc.).
    pub kind: Option<String>,
    /// Display name.
    pub name: Option<String>,
    /// Localized name key.
    pub name_key: Option<String>,
    /// Localization parameters.
    pub name_params: Option<Value>,
    /// Element slug.
    pub element: Option<String>,
    /// Multiple elements array.
    pub elements: Option<Value>,
    /// Base template name/ID.
    pub base: Option<String>,
    /// Template string/dict.
    pub template: Option<Value>,
    /// Template ID.
    pub template_id: Option<String>,
    /// Technique ID (for manuals).
    pub tech_id: Option<String>,
    /// Technique kind.
    pub tech_kind: Option<String>,
    /// Diagram ID.
    pub diagram_id: Option<String>,
    /// Family ID.
    pub family_id: Option<String>,
    /// Species slug.
    pub species: Option<String>,
    /// Species ID.
    pub species_id: Option<String>,
    /// Maker person ID.
    pub maker_id: Option<String>,
    /// Consignor person ID.
    pub consignor_id: Option<String>,
    /// Consigned auction ID.
    pub consigned_auction_id: Option<String>,
    /// Origin market key.
    pub origin_market: Option<String>,
    /// Origin tag.
    pub origin: Option<Value>,
    /// Par key.
    pub par_key: Option<String>,
    /// Plot index/id.
    pub plot: Option<Value>,
    /// Tier index.
    pub tier: Option<i64>,
    /// Tier display name.
    pub tier_name: Option<String>,
    /// Tier hint.
    pub tier_hint: Option<Value>,
    /// Grade index.
    pub grade: Option<i64>,
    /// Quality value.
    pub quality: Option<Value>,
    /// Rarity tier index.
    pub rarity: Option<i64>,
    /// Realm index.
    pub realm_index: Option<i64>,
    /// Layer count.
    pub layers: Option<i64>,
    /// Quantity.
    pub qty: Option<f64>,
    /// Age.
    pub age: Option<f64>,
    /// Valuation in stones.
    pub value: Option<f64>,
    /// Base valuation v_q0.
    pub v_q0: Option<f64>,
    /// Attack stat.
    pub attack: Option<f64>,
    /// Defense stat.
    pub defense: Option<f64>,
    /// Capacity.
    pub capacity: Option<Value>,
    /// Remaining charges.
    pub charges: Option<f64>,
    /// Maximum charges.
    pub max_charges: Option<f64>,
    /// Start count.
    pub start_count: Option<i64>,
    /// Auction bought season.
    pub auction_bought_s: Option<i64>,
    /// Lost since season.
    pub lost_since: Option<i64>,
    /// Sealed level-4 points.
    pub sealed_l4_pts: Option<Value>,
    /// Sealed art ID.
    pub sealed_art_id: Option<String>,
    /// Sealed element.
    pub sealed_element: Option<String>,
    /// Named relic slug (non-empty strings indexed privately by `WorldDb`).
    pub named: Option<String>,
    /// Unique flag.
    pub unique: Option<bool>,
    /// Bound flag.
    pub bound: Option<bool>,
    /// Consigned flag.
    pub consigned: Option<bool>,
    /// Lost flag.
    pub lost: Option<bool>,
    /// Market-bought flag.
    pub market_bought: Option<bool>,
    /// Reserved flag.
    pub reserved: Option<bool>,
    /// Shelf-protected flag.
    pub shelf_protected: Option<bool>,
    /// Blind auto-arm flag.
    pub blind_auto_arm: Option<bool>,
    /// Adapted copy flag.
    pub adapted_copy: Option<bool>,
    /// Phu bao flag.
    pub is_phu_bao: Option<bool>,
    /// Phu bao pattern flag.
    pub is_phu_bao_pattern: Option<bool>,
    /// Default guard descriptor.
    pub default_guard: Option<Value>,
    /// Abilities list.
    pub abilities: Option<Value>,
    /// Affixes list.
    pub affixes: Option<Value>,
    /// Arts list.
    pub arts: Option<Value>,
    /// Reserve arts list.
    pub reserve_arts: Option<Value>,
    /// Bonuses list.
    pub bonuses: Option<Value>,
    /// Effects list.
    pub effects: Option<Value>,
    /// Modifiers list.
    pub modifiers: Option<Value>,
    /// Names list (elements/manuals).
    pub names: Option<Value>,
    /// Passives list.
    pub passives: Option<Value>,
    /// Seal clusters list.
    pub seal_clusters: Option<Value>,
    /// Tags list.
    pub tags: Option<Value>,
    /// Wards list.
    pub wards: Option<Value>,
    /// Extension map for rare/polymorphic keys outside the core census.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Complete persisted record for a sect (`60` non-treasury census fields).
///
/// `treasury` is deliberately absent so all sect balances live strictly inside `MoneyLedger`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SectRecord {
    /// Canonical sect ID (`"s1"`).
    pub id: String,
    /// Stable slug key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: Option<String>,
    /// English gloss.
    pub gloss: Option<String>,
    /// Kind (`"great"`, `"minor"`, etc.).
    pub kind: Option<String>,
    /// Kind due metric.
    pub kind_due: Option<f64>,
    /// Status (`"active"`, `"fallen"`, etc.).
    pub state: Option<String>,
    /// Status field alias used in saves.
    pub status: Option<String>,
    /// Tier.
    pub tier: Option<i64>,
    /// Alignment token.
    pub alignment: Option<String>,
    /// Alignment display name.
    pub alignment_name: Option<String>,
    /// Archetype token.
    pub archetype: Option<String>,
    /// Specialty token.
    pub specialty: Option<String>,
    /// HQ place ID string.
    pub hq_place_id: Option<String>,
    /// Primary region ID string.
    pub region_id: Option<String>,
    /// Controlled regions list.
    pub regions: Vec<String>,
    /// Controlled halls counts map.
    pub halls: Option<Value>,
    /// Leader person ID string.
    pub leader_id: Option<String>,
    /// Overlord sect ID string.
    pub lord_id: Option<String>,
    /// Member IDs list.
    pub members: Vec<String>,
    /// Member capacity.
    pub capacity: Option<f64>,
    /// Capacity multiplier.
    pub capacity_mult: Option<f64>,
    /// Founded year.
    pub founded_year: Option<i64>,
    /// Fallen year.
    pub fell_year: Option<i64>,
    /// Fall cause.
    pub cause: Option<String>,
    /// Ruin slot reference.
    pub ruin_slot: Option<Value>,
    /// Minor start size/count.
    pub minor_start: Option<i64>,
    /// Doctrine descriptor.
    pub doctrine: Option<Value>,
    /// Policy dials.
    pub dials: Option<Value>,
    /// Marriage policy.
    pub marriage_policy: Option<Value>,
    /// Element leans.
    pub leans: Vec<String>,
    /// Lineage elements.
    pub lineage_elements: Vec<String>,
    /// Accepted element variants.
    pub accepted_variants: Vec<String>,
    /// Institutional levels map.
    pub levels: Option<Value>,
    /// Recruitment map.
    pub recruit_by: Option<Value>,
    /// Relation map.
    pub relation: Option<Value>,
    /// Attitude map.
    pub attitude: Option<Value>,
    /// Grudge map.
    pub grudge: Option<Value>,
    /// Truce map.
    pub truce: Option<Value>,
    /// Wars list/map.
    pub wars: Option<Value>,
    /// Loyalty value.
    pub loyalty: Option<f64>,
    /// Loyalty state.
    pub loyalty_state: Option<Value>,
    /// Hegemony rank.
    pub hegemony_rank: Option<i64>,
    /// Previous hegemony rank.
    pub prev_hegemony_rank: Option<i64>,
    /// Hegemony rank updated season.
    pub _hegemony_rank_season: Option<i64>,
    /// Local price index map.
    pub local_price_index: Option<Value>,
    /// Gross income.
    pub gross_income: Option<f64>,
    /// Auction fee income.
    pub auction_fee_income: Option<f64>,
    /// Cash costs.
    pub cash_costs: Option<Value>,
    /// Spend ledger.
    pub spend: Option<Value>,
    /// Invested total.
    pub invested: Option<Value>,
    /// Unpaid obligations.
    pub unpaid: Option<Value>,
    /// Strained counter.
    pub strained_for: Option<Value>,
    /// Trouble tracking.
    pub track_trouble: Option<Value>,
    /// Works due.
    pub works_due: Option<Value>,
    /// Works saving.
    pub works_saving: Option<Value>,
    /// Works spent.
    pub works_spent: Option<Value>,
    /// Military history.
    pub mil_hist: Option<Value>,
    /// Baseline snapshot `s0`.
    pub s0: Option<Value>,
    /// Extension map for unexpected rare keys.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}
