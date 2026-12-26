//! Regression tests for `MarketView` showcase filtering and positive pricing on live Y200 data.

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;

use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::ItemId;
use sim_data::{FsAssetSource, GameData, ItemRecord};
use sim_session::SimHost;
use sim_session::views::world::build_market_detail_for_locale;
use sim_state::{SessionState, WorldDb};

fn load_y200_host() -> Result<(SimHost, Arc<GameData>), Box<dyn std::error::Error>> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(data_dir, None))?);
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut json = String::new();
    file.read_to_string(&mut json)?;

    let mut host = SimHost::new(20_261_223);
    host.attach_game_data(Arc::clone(&gd));
    let req = serde_json::to_vec(&WireRequest::Command {
        command: Command::ImportGodotJson { json },
        locale: Some("en".to_owned()),
    })?;
    let reply: Reply = serde_json::from_slice(&host.post(&req))?;
    assert!(
        matches!(reply, Reply::WorldSummary(_)),
        "import failed: {reply:?}"
    );
    Ok((host, gd))
}

#[test]
fn y200_market_detail_excludes_market_shelf_items_and_prices_bulk_goods()
-> Result<(), Box<dyn std::error::Error>> {
    let (mut host, _gd) = load_y200_host()?;
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::MarketDetail { market_id: None },
        locale: Some("en".to_owned()),
    })?;
    let reply: Reply = serde_json::from_slice(&host.post(&req))?;
    let Reply::MarketDetail(view) = reply else {
        panic!("expected MarketDetail, got {reply:?}");
    };

    assert_eq!(view.market_id, "mk:s3");
    assert!(
        view.showcase_lots.is_empty(),
        "y200 market:l51 shelf items must not leak into showcase_lots: {:?}",
        view.showcase_lots
    );
    for lot in &view.showcase_lots {
        assert!(lot.price_lt > 0.0, "showcase lot had zero price: {lot:?}");
    }

    assert!(!view.prices.is_empty(), "expected bulk commodity prices");
    for quote in &view.prices {
        assert!(
            quote.price_lt > 0.0,
            "bulk quote had non-positive price: {quote:?}"
        );
    }

    let tal3 = view
        .prices
        .iter()
        .find(|q| q.good_id == "talisman3")
        .expect("talisman3 should be listed in mk:s3");
    assert_eq!(tal3.name, "Talismans (Tier 3)");
    assert!(tal3.price_lt > 0.0);

    Ok(())
}

#[test]
fn collect_showcase_lots_includes_only_showcase_owner_with_markup_price()
-> Result<(), Box<dyn std::error::Error>> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(data_dir, None))?;
    let mut db = WorldDb::default();
    let place_id = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", "l51")
        .expect("l51 must parse as PlaceId");
    db.places.insert(
        place_id,
        sim_data::PlaceRecord {
            id: "l51".to_owned(),
            name: "Hạc Đinh Thị".to_owned(),
            region_id: Some("r13".to_owned()),
            market: Some(true),
            kind: Some("market".to_owned()),
            ..sim_data::PlaceRecord::default()
        },
    );
    let region_id: sim_core::RegionId = "r13".parse()?;
    db.regions.insert(
        region_id,
        sim_data::RegionRecord {
            id: "r13".to_owned(),
            name: "R13".to_owned(),
            ..sim_data::RegionRecord::default()
        },
    );
    let mut mkt = sim_data::MarketRecord {
        id: "mk:s3".to_owned(),
        ..sim_data::MarketRecord::default()
    };
    mkt.fields
        .insert("sect_id".to_owned(), serde_json::json!("s3"));
    mkt.fields
        .insert("regions".to_owned(), serde_json::json!(["r13"]));
    db.markets.insert("mk:s3".to_owned(), mkt);

    let shelf_id = ItemId::from_u32(1).expect("item id 1");
    db.upsert_item(
        shelf_id,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("market:l51".to_owned()),
            kind: Some("herb".to_owned()),
            name: Some("Hỏa Linh Chi".to_owned()),
            value: None,
            ..ItemRecord::default()
        },
    );

    let sc_id = ItemId::from_u32(2).expect("item id 2");
    db.upsert_item(
        sc_id,
        ItemRecord {
            id: "i2".to_owned(),
            owner_id: Some("showcase:l51".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Thanh Phong Kiếm".to_owned()),
            tier: Some(1),
            grade: Some(2),
            value: Some(100.0),
            ..ItemRecord::default()
        },
    );

    let session = SessionState::default();
    let view = build_market_detail_for_locale(Some("l51"), &session, &db, Some(&gd), "en");
    assert_eq!(view.showcase_lots.len(), 1);
    assert_eq!(view.showcase_lots[0].item_id, "i2");
    assert_eq!(view.showcase_lots[0].name, "Thanh Phong Kiếm");
    assert!(
        view.showcase_lots[0].price_lt >= 1.0,
        "showcase lot must be priced by showcase_buy_price: {:?}",
        view.showcase_lots[0]
    );

    Ok(())
}
