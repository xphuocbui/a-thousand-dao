//! Persisted records for the remaining 19 WorldDB tables in `state_census.json`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::OrdMap;

#[path = "records_world_aux.rs"]
mod world_aux;
pub use world_aux::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventMetaRecord, EventStoryRecord,
    GreatProjectRecord, MarketRecord, QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord,
    StandingRecord, WorldNamedRecords,
};

/// Typed herb-ground entry replacing untyped JSON maps in `PlaceRecord::herb_grounds`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct HerbGroundEntry {
    /// Herb template slug.
    pub herb: String,
    /// Soil/climate fit score.
    pub fit: f64,
}

/// Typed local resource descriptor replacing `Option<Value>` on `PlaceRecord::local`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PlaceLocalRecord {
    /// Current local population share.
    pub pop: Option<f64>,
    /// Baseline local population share.
    pub pop0: Option<f64>,
    /// Top supply score.
    pub s_top: Option<f64>,
    /// Primary ore slug.
    pub ore: Option<String>,
    /// Previous ore output.
    pub last_ore: Option<f64>,
    /// Local herb entries.
    pub herbs: Vec<HerbGroundEntry>,
    /// Previous herb harvest counts.
    pub last_herbs: OrdMap<String, i64>,
}

/// Typed province pass-through trade link replacing `Vec<Value>` on `ProvinceRecord::pass_to`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ProvincePassEntry {
    /// Destination province ID.
    pub province: String,
    /// Flow share (`0.0..=1.0`).
    pub share: f64,
}

/// Typed province neighbour entry replacing `Vec<Value>` on `ProvinceRecord::neighbours`.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct ProvinceNeighbourEntry {
    /// Neighbouring province ID (`"v85"`).
    pub province: String,
    /// Shared border tile count.
    pub border: i64,
}

/// Typed place travel link entry replacing `Vec<Value>` on `PlaceRecord::links`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PlaceLinkEntry {
    /// Destination place ID (`"l45"`).
    pub to: String,
    /// Travel duration in seasons.
    pub seasons: f64,
    /// Route kind (`"trunk"`, `"road"`, `"track"`).
    pub kind: String,
    /// Distance in kilometers.
    pub km: f64,
}

/// Typed herb-site descriptor replacing `Option<Value>` on `PlaceRecord::herb_site`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct HerbSiteRecord {
    /// Resource category (`"herb"`).
    pub resource: String,
    /// Site kind (`"herb"`).
    pub kind: String,
    /// Site grade (`"small"`, `"medium"`, `"large"`).
    pub grade: String,
    /// Base seasonal output.
    pub base_output: f64,
    /// Maximum reserve.
    pub reserve_max: f64,
    /// Current reserve.
    pub reserve: f64,
    /// Whether actively worked.
    pub worked: bool,
    /// Last seasonal output.
    pub last_output: f64,
    /// Optional primary herb good override.
    pub main_herb: Option<String>,
    /// Output breakdown by herb good slug.
    pub by_good: OrdMap<String, f64>,
}

/// Typed rating seeds map replacing `Option<Value>` on `RatingRecord::seeds`.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct RatingSeedsRecord {
    /// Seeded season (`-1` when unset).
    pub season: i64,
    /// Counter map by seed bucket.
    pub counts: OrdMap<String, i64>,
}

/// Persisted record for a province (`world_db.tables.provinces`, `34` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ProvinceRecord {
    /// Canonical province ID (`"v1"`).
    pub id: String,
    /// Stable province key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Owning region ID (`"r8"`).
    pub region_id: String,
    /// Kind.
    pub kind: Option<String>,
    /// Seat kind.
    pub seat_kind: Option<String>,
    /// Seat place ID (`"l3"`).
    pub seat_place: Option<String>,
    /// Place IDs inside province.
    pub places: Vec<String>,
    /// Neighbor adjacency entries.
    pub neighbours: Vec<ProvinceNeighbourEntry>,
    /// Pass-to links.
    pub pass_to: Vec<ProvincePassEntry>,
    /// Population count.
    pub population: Option<f64>,
    /// Carrying capacity.
    pub capacity: Option<f64>,
    /// Infrastructure value.
    pub infra: Option<f64>,
    /// Previous infrastructure value.
    pub infra_old: Option<f64>,
    /// Access score.
    pub access: Option<f64>,
    /// Distance metric.
    pub dist: Option<Value>,
    /// Coast indicator.
    pub coast: Option<Value>,
    /// River tile count.
    pub river_tiles: Option<i64>,
    /// Road tile count.
    pub road_tiles: Option<i64>,
    /// Slot count.
    pub slots: Option<Value>,
    /// Buildings list/map.
    pub buildings: Option<Value>,
    /// Next building descriptor.
    pub next_building: Option<Value>,
    /// Main good.
    pub main_good: Option<Value>,
    /// Secondary goods.
    pub secondary_goods: Option<Vec<String>>,
    /// Fixed goods.
    pub goods_fixed: Option<Value>,
    /// Usage map.
    pub usage: Option<Value>,
    /// States map.
    pub states: Option<Value>,
    /// Modifiers list/map.
    pub modifiers: Option<Value>,
    /// Own value breakdown map.
    pub own_value: Option<Value>,
    /// Potential value breakdown map.
    pub potential: Option<OrdMap<String, f64>>,
    /// Production class.
    pub production_class: Option<OrdMap<String, f64>>,
    /// Production total.
    pub production_total: Option<f64>,
    /// Production value breakdown map.
    pub production_value: Option<Value>,
    /// Baseline `p0` snapshot.
    pub p0: Option<Value>,
    /// Extension map for unexpected rare keys.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted record for a place (`world_db.tables.places`, `58` typed fields + `extras`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PlaceRecord {
    /// Canonical place ID (`"l1"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: Option<String>,
    /// Former name.
    pub former_name: Option<String>,
    /// English gloss.
    pub gloss: Option<String>,
    /// Place type.
    #[serde(rename = "type")]
    pub place_type: Option<String>,
    /// Place kind.
    pub kind: Option<String>,
    /// Region ID (`"r3"`).
    pub region_id: Option<String>,
    /// Province ID (`"v1"`).
    pub province_id: Option<String>,
    /// Province fallback/value.
    pub province: Option<Value>,
    /// Continent ID.
    pub continent_id: Option<i64>,
    /// Controlling sect ID.
    pub sect_id: Option<String>,
    /// Hall-of sect reference.
    pub hall_of: Option<Value>,
    /// Holder reference.
    pub holder: Option<Value>,
    /// Owner key.
    pub owner_key: Option<Value>,
    /// Tile coordinates.
    pub tile: Option<Value>,
    /// Density.
    pub density: Option<f64>,
    /// Danger level.
    pub danger: Option<f64>,
    /// Qi descriptor map.
    pub qi: Option<Value>,
    /// Livability.
    pub livability: Option<f64>,
    /// Rain in mm.
    pub rain_mm: Option<f64>,
    /// Temperature in C.
    pub temp_c: Option<f64>,
    /// River flag.
    pub river: Option<Value>,
    /// Coast flag.
    pub coast: Option<Value>,
    /// Port flag.
    pub port: Option<Value>,
    /// Open flag.
    pub open: Option<Value>,
    /// Market flag.
    pub market: Option<bool>,
    /// Bounties flag.
    pub bounties: Option<bool>,
    /// Famous flag.
    pub famous: Option<bool>,
    /// Famous site key.
    pub famous_site_key: Option<String>,
    /// Hidden flag.
    pub hidden: Option<bool>,
    /// Hidden height/flag.
    pub hidden_h: Option<Value>,
    /// Hidden slot ID.
    pub hidden_slot_id: Option<Value>,
    /// No-site flag.
    pub no_site: Option<bool>,
    /// Lived flag.
    pub lived: Option<Vec<f64>>,
    /// Former flag/info.
    pub former: Option<Value>,
    /// Site descriptor.
    pub site: Option<Value>,
    /// Site grade.
    pub site_grade: Option<Value>,
    /// Site kind.
    pub site_kind: Option<Value>,
    /// Slot descriptor.
    pub slot: Option<Value>,
    /// v2 slot descriptor.
    pub v2_slot: Option<Value>,
    /// Territory descriptor.
    pub territory: Option<Value>,
    /// Array descriptor.
    pub array: Option<Value>,
    /// Herb grounds descriptor.
    pub herb_grounds: Option<Vec<HerbGroundEntry>>,
    /// Herb site descriptor.
    pub herb_site: Option<HerbSiteRecord>,
    /// Local resource.
    pub resource: Option<Value>,
    /// Local info.
    pub local: Option<PlaceLocalRecord>,
    /// Lore text/object.
    pub lore: Option<Value>,
    /// Note string/object.
    pub note: Option<Value>,
    /// Cycle info.
    pub cycle: Option<Value>,
    /// Founded year.
    pub founded: Option<Value>,
    /// Origin event.
    pub origin_event: Option<Value>,
    /// Seat moved info.
    pub seat_moved: Option<Value>,
    /// Shelf season.
    pub shelf_season: Option<i64>,
    /// Showcase year.
    pub showcase_year: Option<i64>,
    /// Stock year.
    pub stock_year: Option<i64>,
    /// Travel links array.
    pub links: Vec<PlaceLinkEntry>,
    /// Legacy world-cycle qi/land scars recorded on this place.
    pub scars: Option<Vec<Value>>,
    /// Extension map for unexpected rare keys.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted record for a region (`world_db.tables.regions`, `15` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RegionRecord {
    /// Canonical region ID (`"r1"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: Option<String>,
    /// English gloss.
    pub gloss: Option<String>,
    /// Continent ID.
    pub continent_id: Option<i64>,
    /// Centre tile coordinates.
    pub centre_tile: Option<Value>,
    /// Controlling holder key/id.
    pub holder: Option<Value>,
    /// Halls list.
    pub halls: Option<Value>,
    /// Place IDs list.
    pub places: Vec<String>,
    /// Population count.
    pub population: Option<f64>,
    /// Population units.
    pub pop_units: Option<f64>,
    /// Distance location metric.
    pub d_loc: Option<Value>,
    /// Price index breakdown map.
    pub price_index: Option<Value>,
    /// Production summary.
    pub production: Option<Value>,
    /// Production value breakdown map.
    pub production_value: Option<Value>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted relationship tie (`world_db.tables.ties`, `9` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct TieRecord {
    /// Canonical tie ID (`"t1"`).
    pub id: String,
    /// Endpoint person A ID string.
    pub a: String,
    /// Endpoint person B ID string.
    pub b: String,
    /// Pinned relation tags map.
    pub pin: Option<Value>,
    /// Feud map.
    pub feud: Option<Value>,
    /// Soft relation map.
    pub soft: Option<Value>,
    /// Debt map.
    pub debt: Option<Value>,
    /// Favour string/object.
    pub favour: Option<Value>,
    /// Outside-cap marker.
    pub outside_cap: Option<Value>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted chronicle/world event (`world_db.tables.events`, `16` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventRecord {
    /// Canonical event ID (`"e1"`).
    pub id: String,
    /// Event year.
    pub year: i64,
    /// Event season.
    pub season: i64,
    /// Event type (hydrated from `_ty` / `_ev_tk`).
    #[serde(rename = "type")]
    pub event_type: Option<String>,
    /// Event kind.
    pub kind: Option<String>,
    /// Rendered text string.
    pub text: String,
    /// Localization text key.
    pub text_key: Option<String>,
    /// Localization text params.
    pub text_params: Option<OrdMap<String, Value>>,
    /// Newsworthy flag.
    pub news: Option<bool>,
    /// Single item ref.
    pub item: Option<Value>,
    /// Items array.
    pub items: Vec<Value>,
    /// People IDs array.
    pub people: Vec<Value>,
    /// Single place ref.
    pub place: Option<Value>,
    /// Origin place ref.
    pub from_place: Option<Value>,
    /// Places IDs array.
    pub places: Vec<Value>,
    /// Event payload dict (hydrated!).
    pub data: Option<Value>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}
