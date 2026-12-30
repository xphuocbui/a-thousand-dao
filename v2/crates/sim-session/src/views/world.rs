//! Live `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` view builders.

#[path = "world_market.rs"]
pub(crate) mod world_market;
#[path = "world_province.rs"]
mod world_province;
#[path = "world_rankings.rs"]
mod world_rankings;
#[path = "world_sect.rs"]
mod world_sect;

use super::item_template_id;

pub(crate) use world_market::lookup_good_meta;
pub use world_market::{
    build_market_detail, build_market_detail_for, build_market_detail_for_host,
    build_market_detail_for_locale,
};
pub use world_province::{
    build_province_detail, build_province_detail_for, build_province_detail_for_data,
};
pub use world_rankings::{
    RankingsQuery, build_rankings, build_rankings_query, build_rankings_with_data,
    build_sect_hegemony,
};
pub(crate) use world_rankings::{build_known_person_context, is_person_known};
pub use world_sect::{build_sect_detail, build_sect_detail_with_data};
