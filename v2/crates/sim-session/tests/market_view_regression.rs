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

#[test]
fn w21b_y200_market_buy_pill1_quote_matches_charge_human_ack_and_tier1_inventory()
-> Result<(), Box<dyn std::error::Error>> {
    let (mut host, _gd) = load_y200_host()?;
    let _ = host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        1_000.0,
        &sim_state::MoneyCause::Custom("w21b_test".to_owned()),
    );

    let mv_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::MarketDetail { market_id: None },
        locale: Some("en".to_owned()),
    })?;
    let Reply::MarketDetail(mv) = serde_json::from_slice(&host.post(&mv_req))? else {
        panic!("expected MarketDetail");
    };
    let pill1 = mv
        .prices
        .iter()
        .find(|q| q.good_id == "pill1")
        .expect("pill1 should be listed at mk:s3");
    assert_eq!(
        pill1.price_lt.fract(),
        0.0,
        "quoted market buy unit price must be exact integer LT: {}",
        pill1.price_lt
    );
    let quoted_unit = pill1.price_lt as i64;
    let bal_before = host.db().ledger.balance(&sim_state::Holder::Player);

    let buy_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::MarketTrade {
            market_id: "mk:s3".to_owned(),
            good_id: "pill1".to_owned(),
            side: "buy".to_owned(),
            qty: 1,
        },
        locale: Some("en".to_owned()),
    })?;
    let buy_rep: Reply = serde_json::from_slice(&host.post(&buy_req))?;
    let Reply::ActionAck { message, .. } = buy_rep else {
        panic!("expected ActionAck for pill1 buy, got {buy_rep:?}");
    };
    let bal_after = host.db().ledger.balance(&sim_state::Holder::Player);
    let deducted = (bal_before - bal_after).round() as i64;
    assert_eq!(
        deducted, quoted_unit,
        "deducted LT ({deducted}) must match quoted MarketPriceDto.price_lt ({quoted_unit}) 1:1"
    );
    assert_eq!(
        message,
        format!("Bought 1× Hồi Xuân Đan ({quoted_unit} LT)"),
        "ack must use human-readable item name and exact charged LT"
    );

    let inv_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::Inventory {
            filter: None,
            category: Some("pill".to_owned()),
            offset: 0,
            limit: 50,
        },
        locale: Some("en".to_owned()),
    })?;
    let Reply::Inventory(inv) = serde_json::from_slice(&host.post(&inv_req))? else {
        panic!("expected Inventory");
    };
    let bought_pill = inv
        .items
        .iter()
        .find(|it| it.template_id.as_deref() == Some("hoi_xuan_dan"))
        .expect("purchased hoi_xuan_dan pill must appear in Inventory");
    assert_eq!(
        bought_pill.tier,
        Some(1),
        "purchased Tier-1 pill must carry tier == Some(1), got {bought_pill:?}"
    );
    assert_eq!(
        bought_pill.grade, 1,
        "purchased Tier-1 pill must not display T0 / grade 0, got {bought_pill:?}"
    );

    // Also verify a raw pool good (`ngung_khi_thao` or any herb with max_buy_qty >= 2) matches quote * qty.
    if let Some(raw_good) = mv
        .prices
        .iter()
        .find(|q| q.good_id != "pill1" && !q.good_id.starts_with("artifact") && q.max_buy_qty >= 2)
    {
        let raw_before = host.db().ledger.balance(&sim_state::Holder::Player);
        let raw_buy = serde_json::to_vec(&WireRequest::Command {
            command: Command::MarketTrade {
                market_id: "mk:s3".to_owned(),
                good_id: raw_good.good_id.clone(),
                side: "buy".to_owned(),
                qty: 2,
            },
            locale: Some("vi".to_owned()),
        })?;
        let raw_rep: Reply = serde_json::from_slice(&host.post(&raw_buy))?;
        let Reply::ActionAck {
            message: raw_msg, ..
        } = raw_rep
        else {
            panic!(
                "expected ActionAck for {}, got {raw_rep:?}",
                raw_good.good_id
            );
        };
        let raw_deducted =
            (raw_before - host.db().ledger.balance(&sim_state::Holder::Player)).round() as i64;
        assert_eq!(
            raw_deducted,
            (raw_good.price_lt as i64) * 2,
            "raw good {} deducted LT must match 2 * quoted unit price",
            raw_good.good_id
        );
        assert!(
            raw_msg.starts_with("Đã mua 2× "),
            "VI market buy ack must localize cleanly: {raw_msg}"
        );
    }

    Ok(())
}

#[test]
fn w21b_dao_allocate_plan_reports_shortfall_when_holding_partial_points()
-> Result<(), Box<dyn std::error::Error>> {
    let (mut host, gd) = load_y200_host()?;
    let graph = sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map)?;
    let pid: sim_core::PersonId = host.session().player_id.parse()?;

    let start_id = {
        let p = host.db().people.get(pid).expect("player");
        let existing = sim_session::views::extract_open_tree_nodes(p);
        existing
            .first()
            .copied()
            .or_else(|| graph.start_of.keys().next().copied())
            .expect("start node")
    };

    // Build a valid 5-step connected ungated path starting from `start_id` (excluding caps/gates).
    let mut visited = std::collections::BTreeSet::new();
    visited.insert(start_id);
    let mut path: Vec<u32> = Vec::new();
    let mut frontier = vec![start_id];
    while path.len() < 5 && !frontier.is_empty() {
        let mut next_frontier = Vec::new();
        for cur in frontier {
            if let Some(cur_ix) = graph.to_dense(cur) {
                for &nb_dense in graph.neighbors_dense(cur_ix) {
                    let nd = &graph.nodes[nb_dense as usize];
                    let raw_id = nd.raw_id;
                    if visited.contains(&raw_id)
                        || (nd.flags & sim_rules::dao::tree::NODE_FLAG_GATED) != 0
                        || nd.cap.is_some_and(|c| c > 0)
                    {
                        continue;
                    }
                    visited.insert(raw_id);
                    path.push(raw_id);
                    next_frontier.push(raw_id);
                    if path.len() == 5 {
                        break;
                    }
                }
            }
            if path.len() == 5 {
                break;
            }
        }
        frontier = next_frontier;
    }
    assert_eq!(path.len(), 5, "expected 5-step connected Dao Do path");

    // Case 1: player holds 3 unspent points and tries to allocate 5-step path -> clear shortfall.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_nodes = vec![start_id];
        p.tree_points = Some(3);
    }
    let req_shortfall = serde_json::to_vec(&WireRequest::Command {
        command: Command::DaoAllocatePlan {
            node_ids: path.clone(),
            mastery_picks: None,
        },
        locale: Some("en".to_owned()),
    })?;
    let rep_shortfall: Reply = serde_json::from_slice(&host.post(&req_shortfall))?;
    match rep_shortfall {
        Reply::Error { error } => {
            assert_eq!(error.code, "insufficient_points");
            assert_eq!(error.message, "Need 5 Dao Do points (3 unspent).");
        }
        other => panic!("expected insufficient_points shortfall error, got {other:?}"),
    }
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p.tree_points),
        Some(3),
        "failed multi-step allocation must leave unspent points intact"
    );

    // Case 2: player holds 0 unspent points -> "No unspent Dao Do points."
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_points = Some(0);
    }
    let req_zero = serde_json::to_vec(&WireRequest::Command {
        command: Command::DaoAllocatePlan { node_ids: path, mastery_picks: None },
        locale: Some("en".to_owned()),
    })?;
    let rep_zero: Reply = serde_json::from_slice(&host.post(&req_zero))?;
    match rep_zero {
        Reply::Error { error } => {
            assert_eq!(error.code, "insufficient_points");
            assert_eq!(error.message, "No unspent Dao Do points.");
        }
        other => panic!("expected insufficient_points zero error, got {other:?}"),
    }

    Ok(())
}

#[test]
fn w21b_y200_trade_routes_metric_norm_distribution_and_province_tooltip_singular()
-> Result<(), Box<dyn std::error::Error>> {
    let (mut host, gd) = load_y200_host()?;
    let snap_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::MapSnapshot {
            lens: "trade_routes".to_owned(),
        },
        locale: Some("en".to_owned()),
    })?;
    let Reply::MapSnapshot(snap) = serde_json::from_slice(&host.post(&snap_req))? else {
        panic!("expected MapSnapshot");
    };
    assert!(
        snap.provinces.len() >= 700,
        "expected live y200 provinces, got {}",
        snap.provinces.len()
    );
    let sub_shortage = snap
        .provinces
        .iter()
        .filter(|c| c.metric_norm <= 0.14)
        .count();
    let peak_hubs = snap
        .provinces
        .iter()
        .filter(|c| c.metric_norm >= 0.86)
        .count();
    assert_eq!(
        sub_shortage, 0,
        "y200 trade_routes must not emit <= 0.14 flood on live provinces"
    );
    assert!(
        peak_hubs > 0 && peak_hubs < snap.provinces.len() / 2,
        "y200 trade_routes should highlight a selective subset of hubs, got {peak_hubs}/{}",
        snap.provinces.len()
    );

    // Verify singular "1 place" vs plural "2 places" on live province tooltip builder.
    let settings = sim_api::SettingsView::default();
    let one_place_prov = host
        .db()
        .provinces
        .iter()
        .find(|(_, p)| p.places.len() == 1)
        .map(|(_, p)| p.id.clone())
        .expect("y200 should have a 1-place province");
    let tip = sim_session::views::tooltips::build_tooltip_detail(
        &one_place_prov,
        &settings,
        host.db(),
        Some(&gd),
    );
    assert!(
        tip.body_markup.contains("holds 1 place in"),
        "expected singular '1 place' on live y200 province tooltip, got: {}",
        tip.body_markup
    );
    assert!(!tip.body_markup.contains("holds 1 places"));

    Ok(())
}
