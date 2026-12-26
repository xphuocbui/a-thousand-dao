//! Full typed definitions for provinces, world history, names, generation,
//! place lore, world map, province rules, resources, works, buildings, cave abode, and great projects.

use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;

/// Geographic border neighbour between two static provinces (`world_provinces.json`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ProvinceNeighbourDef {
    /// Neighbour province key (e.g., `"prov_p35"`).
    pub province: String,
    /// Shared border length in tiles.
    pub border_tiles: u32,
    /// Display name of the neighbour province.
    pub name: String,
}

/// Mountain pass connection between provinces (`world_provinces.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ProvincePassDef {
    /// Connected province key.
    pub province: String,
    /// Pass share weight (`0.0..=1.0`).
    pub share: f64,
    /// Display name of the destination province.
    pub name: String,
}

/// Building entry embedded in a province's initial `stats.buildings`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ProvinceBuildingEntryDef {
    /// Building kind key.
    pub kind: String,
    /// Display name.
    pub name: String,
    /// Initial building level.
    pub level: u32,
}

/// Initial economic and demographic stats inside `world_provinces.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ProvinceStatsDef {
    /// Initial population.
    pub population: f64,
    /// Population carrying capacity.
    pub capacity: f64,
    /// Initial production map (`good -> rate`).
    pub production: OrdMap<String, f64>,
    /// Initial own-output map (`good -> rate`).
    pub own_output: OrdMap<String, f64>,
    /// Authored `main_good`, or `None` when JSON has `null` or omits it.
    pub main_good_opt: Option<String>,
    /// Secondary produced good slugs.
    pub secondary_goods: Vec<String>,
    /// Initial province buildings.
    pub buildings: Vec<ProvinceBuildingEntryDef>,
    /// Initial building slots.
    pub slots: u32,
    /// Authored `infrastructure`, or `None` for wild provinces with `null`.
    pub infrastructure_opt: Option<f64>,
    /// Prior/old infrastructure value.
    pub infra_old: f64,
    /// Infrastructure usage.
    pub usage: f64,
    /// Authored `access`, or `None` for wild provinces with `null`.
    pub access_opt: Option<f64>,
    /// Development tier.
    pub development: u32,
}

/// Nested place summary carried directly inside `world_provinces.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ProvincePlaceDef {
    /// Numeric place ID.
    pub id: u32,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// Place kind (`"sect_hall"`, etc.).
    pub kind: String,
    /// Tile coordinates `[x, y]`.
    pub tile: [i32; 2],
    /// Whether generated as a new settlement.
    pub is_new: bool,
    /// English gloss.
    pub gloss: String,
    /// Visual look description.
    pub look: String,
    /// Remaining optional fields (lore, levels, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Fallen sect record from `world_history.json` (`11` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct FallenSectDef {
    /// Canonical sect key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Founding year.
    pub founded: i32,
    /// Year the sect fell.
    pub fell: i32,
    /// Cause of fall.
    pub cause: String,
    /// Formerly held region IDs.
    pub land: Vec<u32>,
    /// Ruin place ID.
    pub ruin: Option<u32>,
    /// Optional ruin slot ID.
    pub ruin_slot: String,
    /// Last sect head key.
    pub last_head: String,
    /// Optional etymology note.
    pub etymology_note: String,
}

/// Authored historical person from `world_history.json` (`2,014` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HistoryPersonDef {
    /// Canonical cast key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Sex (`"M"`, `"F"`).
    pub sex: String,
    /// Birth year.
    pub born: i32,
    /// Optional death year.
    pub died: Option<i32>,
    /// Alive at start year (`1200`).
    pub alive: bool,
    /// Sect key.
    pub sect: String,
    /// Rank key.
    pub rank: String,
    /// Role summary.
    pub role: String,
    /// Realm slug.
    pub realm: String,
    /// Peak realm slug.
    pub peak_realm: String,
    /// Realm stage index.
    pub stage: u32,
    /// Home place ID.
    pub home: Option<u32>,
    /// Birthplace ID/name payload.
    pub birthplace: DataVal,
    /// Clan ID.
    pub clan_id: String,
    /// Master cast key.
    pub master: String,
    /// Vassal-of sect/person key.
    pub vassal_of: String,
    /// Marital status token.
    pub marital_status: String,
    /// Character tier rank (`A -> 3`, `B -> 2`, `C -> 1`, `0` if absent).
    pub tier: u32,
    /// Original string tier (`"A"`, `"B"`, `"C"`, or `""`).
    pub tier_str: String,
    /// Full trait assignment map.
    pub traits: OrdMap<String, DataVal>,
    /// Remaining authored attributes (`appearance`, `wants`, `secret`, `beasts`, `record`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

impl HistoryPersonDef {
    /// Numeric tier rank (`A -> 3`, `B -> 2`, `C -> 1`, else `tier`).
    #[must_use]
    pub fn tier_rank(&self) -> u32 {
        match self.tier_str.as_str() {
            "A" => 3,
            "B" => 2,
            "C" => 1,
            _ => self.tier,
        }
    }
}

/// Historical event record from `world_history.json` (`1,011` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HistoryEventDef {
    /// Event ID.
    pub id: String,
    /// Tier/importance rank (`landmark -> 3`, `annal -> 2`, `hidden -> 1`).
    pub tier: u32,
    /// Original string tier (`"landmark"`, `"annal"`, `"hidden"`, or `""`).
    pub tier_str: String,
    /// Calendar year.
    pub year: i32,
    /// Event kind.
    pub kind: String,
    /// Involved cast keys.
    pub people: Vec<String>,
    /// Involved sect keys.
    pub sects: Vec<String>,
    /// Vietnamese prose.
    pub text_vi: String,
    /// English prose.
    pub text_en: String,
    /// Optional place ID.
    pub place: Option<u32>,
    /// Famous flag (`true` when bool `true` or non-empty `famous_label`).
    pub famous: bool,
    /// Famous site/event label when authored as a string (`4` entries).
    pub famous_label: Option<String>,
    /// Remaining metadata (`region`, `tile`, `item`, `war`, `secret`, `slot`, `feature`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Legendary item record from `world_history.json` (`34` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct LegendaryItemDef {
    /// Item key.
    pub key: String,
    /// Kind slug.
    pub kind: String,
    /// Role slug.
    pub role: String,
    /// Maker cast/sect key (`""` when null or absent).
    pub made_by: String,
    /// Maker cast/sect key preserving `null` vs `""`.
    pub made_by_opt: Option<String>,
    /// Year crafted.
    pub made_year: Option<i32>,
    /// Status (`"held"`, `"lost"`, etc.).
    pub status: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Element slug.
    pub element: String,
    /// Holder cast/sect key.
    pub holder: String,
    /// Backstory prose.
    pub story: String,
    /// Remaining fields (`place`, `tile`, `secret`, `slot`, `sought_by`, `pair`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Hidden world slot from `world_history.json` (`28` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HiddenSlotDef {
    /// Slot ID (e.g., `"R-1"`).
    pub slot: String,
    /// Slot kind (`"secret_realm"`, etc.).
    pub kind: String,
    /// Candidate map tiles `[x, y]`.
    pub candidates: Vec<[i32; 2]>,
    /// Origin chronicle ID.
    pub origin: String,
    /// Hidden difficulty height.
    pub hidden_h: f64,
    /// Owner sect/person key.
    pub owner: String,
    /// Candidate region IDs.
    pub regions: Vec<u32>,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// Lore text.
    pub lore: String,
    /// Remaining fields (`candidate_qi`, `element`, `dD3`, `push`, `tile_lists`).
    pub extra: OrdMap<String, DataVal>,
}

/// Hidden tile secret from `world_history.json` (`80` + `14` legacy entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TileSecretDef {
    /// Slot ID (e.g., `"S1-2"`).
    pub slot: String,
    /// Secret kind.
    pub kind: String,
    /// Region ID.
    pub region: u32,
    /// Candidate map tiles.
    pub candidates: Vec<[i32; 2]>,
    /// Hidden difficulty height.
    pub hidden_h: f64,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// Lore description.
    pub lore: String,
    /// Optional `dD3` payload.
    pub extra: OrdMap<String, DataVal>,
}

/// Famous site anchor from `world_history.json` (`14` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct FamousSiteDef {
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Site kind.
    pub kind: String,
    /// Map tile `[x, y]`.
    pub tile: [i32; 2],
    /// Region ID.
    pub region: u32,
    /// Holder sect key.
    pub holder: String,
    /// Element slug.
    pub element: String,
    /// Density score.
    pub density: f64,
    /// Danger score.
    pub danger: f64,
    /// Lore text.
    pub lore: String,
    /// Remaining fields (`qi`, `cycle`, `note`, `size`, `tile_list`, `dD3`, `push`, `etymology_note`).
    pub extra: OrdMap<String, DataVal>,
}

/// Historical tie between two cast members (`world_history.json`, `2,517` entries).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct HistoryTieDef {
    /// First cast key.
    pub a: String,
    /// Second cast key.
    pub b: String,
    /// Tie kind.
    pub kind: String,
    /// Relation detail string when present.
    pub relation: String,
    /// Tie strength score.
    pub s: i32,
}

/// Authored spirit beast record from `world_history.json` (`44` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HistoryBeastDef {
    /// Beast key.
    pub key: String,
    /// Han-Viet name.
    pub name_hv: String,
    /// Hanzi name.
    pub name_han: String,
    /// Species slug.
    pub species: String,
    /// Owner cast key.
    pub owner_id: String,
    /// Realm slug.
    pub realm: String,
    /// Stage index.
    pub stage: u32,
    /// Alive flag.
    pub alive: bool,
    /// Remaining authored beast fields (`root`, `combat`, `bond`, `loyalty`, `home`, `location_id`, `tags`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Pre-authored combat build for a cast member (`world_history.json`, `1,851` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CastBuildDef {
    /// Cast key.
    pub key: String,
    /// Archetype slug.
    pub archetype: String,
    /// Realm stage index.
    pub stage: u32,
    /// Full lossless build fields (`root`, `main`, `aux`, `gear`, `skills`, `thien_phu`, `tree`, `canonical_dao`, `dao_facet`, `ways_unlocked`, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Historical territory timeline anchors from `world_history.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TerritoryHistoryDef {
    /// Era timeline anchors (`6`).
    pub eras: Vec<DataVal>,
    /// Land transfer records (`37`).
    pub land_changes: Vec<DataVal>,
    /// Historical wars (`16`).
    pub wars: Vec<DataVal>,
    /// Vassal lord changes (`3`).
    pub vassal_lord_changes: Vec<DataVal>,
    /// Historical grudges (`16`).
    pub grudges: Vec<DataVal>,
    /// Misc territory events (`8`).
    pub other_events: Vec<DataVal>,
}

/// Complete typed `world_history.json` bundle.
#[derive(Debug, Default, Clone)]
pub struct WorldHistoryDef {
    /// Starting calendar year (`1200`).
    pub start_year: i32,
    /// Fallen sect records (`11`).
    pub fallen_sects: Interner<FallenSectDef>,
    /// Authored cast people (`2,014`).
    pub people: Interner<HistoryPersonDef>,
    /// Historical chronicle events (`1,011`).
    pub events: Vec<HistoryEventDef>,
    /// Legendary items (`34`).
    pub legendary_items: Interner<LegendaryItemDef>,
    /// Territory timeline anchors.
    pub territory: TerritoryHistoryDef,
    /// Hidden slots (`28`).
    pub hidden_slots: Interner<HiddenSlotDef>,
    /// Tile secrets (`80`).
    pub tile_secrets: Interner<TileSecretDef>,
    /// Legacy tile secrets (`14`).
    pub legacy_tile_secrets: OrdMap<String, TileSecretDef>,
    /// Famous sites (`14`).
    pub famous_sites: Vec<FamousSiteDef>,
    /// Living cast counts per realm.
    pub living_cast_by_realm: OrdMap<String, u32>,
    /// Cast builds keyed by cast key (`1,851`).
    pub cast_builds: OrdMap<String, CastBuildDef>,
    /// Depth sect keys (`56`).
    pub depth_sects: Vec<String>,
    /// Authored ties (`2,517`).
    pub ties: Vec<HistoryTieDef>,
    /// Authored beasts (`44`).
    pub beasts: Interner<HistoryBeastDef>,
}

/// Name pools from `world_names.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct WorldNamesDef {
    /// Surnames (`120`).
    pub surnames: Vec<String>,
    /// Male given names (`150`).
    pub given_male: Vec<String>,
    /// Female given names (`150`).
    pub given_female: Vec<String>,
    /// Sect name prefixes (`20`).
    pub sect_first: Vec<String>,
    /// Sect name suffixes (`8`).
    pub sect_suffix: Vec<String>,
    /// Region name seeds (`9`).
    pub regions: Vec<String>,
    /// Place words (`24`).
    pub place_words: Vec<String>,
    /// Legacy trait name entries (`12`).
    pub traits: Vec<DataValPair>,
}

/// Lightweight `{id, name}` string pair used in `world_names.traits`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct DataValPair {
    /// Entry identifier.
    pub id: String,
    /// Display name.
    pub name: String,
}

/// Complete `world_generation.json` configuration.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct WorldGenerationDef {
    /// Calendar display name.
    pub calendar_name: String,
    /// Season names (`4`).
    pub season_names: Vec<String>,
    /// Place types (`20`).
    pub place_types: Vec<DataVal>,
    /// Realm distribution weights (`5`).
    pub realm_distribution: Vec<DataVal>,
    /// NPC build archetypes (`7`).
    pub archetypes: Vec<DataVal>,
    /// Remaining config tables (`regions`, `places_per_region`, `travel`, `sects`, `people`, `npc_builds`, `history`, `families`, `tick`, `scar`, `continent`, `marriage`, `evergreen_cycles`).
    pub sections: OrdMap<String, DataVal>,
}

/// Single place lore entry from `world_place_lore.json` (`1,494` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PlaceLoreDef {
    /// Place ID string (`"1"`..).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Visual look description.
    pub look: String,
    /// Lore text.
    pub lore: String,
    /// Historical notes.
    pub history: String,
    /// Special flag.
    pub special: bool,
    /// Whether this entry is flagged `"new": true` in `world_place_lore.json`.
    pub is_new: bool,
    /// Place level descriptors.
    pub levels: Vec<DataVal>,
    /// Optional starting great project keys.
    pub projects: Vec<DataVal>,
}

/// Complete `world_map.json` terrain/climate matching rules.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct WorldMapConfigDef {
    /// Land generation parameters (`biomes`, `features`, cell sizing).
    pub land: OrdMap<String, DataVal>,
    /// Element match scaling rules.
    pub match_rules: OrdMap<String, DataVal>,
    /// Climate index bounds.
    pub climate_index: OrdMap<String, DataVal>,
}

/// Complete `provinces.json` rules (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ProvincesRulesDef {
    /// Provinces schema/version anchor.
    pub provinces_version: u32,
    /// Full lossless rules map (`base_slots`, `population`, `access`, `events`, etc.).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `map_resources.json` rules (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MapResourcesDef {
    /// Full lossless map resource configuration.
    pub config: OrdMap<String, DataVal>,
}

/// Complete `map_works.json` rules & catalogue (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MapWorksDef {
    /// Catalogue of works (`11` entries).
    pub works: OrdMap<String, DataVal>,
    /// Remaining global work rules (`abode_cost_frac`, `tho_upkeep_cut_per_purity`, `max_grade`, etc.).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `province_buildings.json` rules & catalogue (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ProvinceBuildingsDef {
    /// Catalogue of province building kinds (`21` entries).
    pub kinds: OrdMap<String, DataVal>,
    /// Remaining rules (`start`, `good_building`, `start_level`, `lore_craft`, etc.).
    pub config: OrdMap<String, DataVal>,
}

/// Complete `cave_abode.json` rules (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CaveAbodeDef {
    /// Full lossless cave abode tuning config.
    pub config: OrdMap<String, DataVal>,
}

/// Single great project kind definition from `great_projects.json` (`10` kinds with 2–5 stage perks).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct GreatProjectKindDef {
    /// Key.
    pub key: String,
    /// Primary display name.
    pub name: String,
    /// English name.
    pub name_en: String,
    /// Vietnamese name.
    pub name_vi: String,
    /// Primary description.
    pub desc: String,
    /// English description.
    pub desc_en: String,
    /// Vietnamese description.
    pub desc_vi: String,
    /// Full stage definitions (`stages` array).
    pub stages: Vec<DataVal>,
    /// Perk definition payload.
    pub perk: DataVal,
    /// Remaining lossless fields (`maintenance`, `upkept`, `access_class`, `c0`, `seas0`, `g_stage`, `fee_base`, `per_stage`, `eligibility`).
    pub fields: OrdMap<String, DataVal>,
}

/// Starting authored great project instance from `great_projects.json` (`12` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct StartingGreatProjectDef {
    /// Owning continent place ID.
    pub continent_id: u32,
    /// Project kind key.
    pub kind: String,
    /// Starting stage (`1..=5`).
    pub stage: u32,
    /// Founding sect key.
    pub founder_sect_key: String,
    /// Custom English name.
    pub custom_name_en: String,
    /// Custom Vietnamese name.
    pub custom_name_vi: String,
    /// English lore.
    pub lore_en: String,
    /// Vietnamese lore.
    pub lore_vi: String,
}

/// Complete `great_projects.json` bundle (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone)]
pub struct GreatProjectsDef {
    /// Global project constants (`32` keys).
    pub constants: OrdMap<String, DataVal>,
    /// Canonical kind ordering (`10`).
    pub kind_order: Vec<String>,
    /// Interned project kind definitions (`10`).
    pub kinds: Interner<GreatProjectKindDef>,
    /// Per-place allowed project kind overrides (`5`).
    pub place_overrides: OrdMap<String, Vec<String>>,
    /// Starting great projects (`12`).
    pub starting_projects: Vec<StartingGreatProjectDef>,
}
