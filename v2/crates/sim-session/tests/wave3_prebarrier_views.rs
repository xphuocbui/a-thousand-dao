//! Integration test verifying all 15 live Wave 3a views and Wave 2-backed commands
//! against real imported `y200_prestate.json` and real `assets/data/`.

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;

use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;

fn load_live_host() -> Result<SimHost, Box<dyn std::error::Error>> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(data_dir, None))?);
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut json = String::new();
    file.read_to_string(&mut json)?;

    let mut host = SimHost::new(20_261_223);
    host.attach_game_data(gd);
    let req = serde_json::to_vec(&WireRequest::Command {
        command: Command::ImportGodotJson { json },
        locale: Some("en".to_owned()),
    })?;
    let reply: Reply = serde_json::from_slice(&host.post(&req))?;
    assert!(
        matches!(reply, Reply::WorldSummary(_)),
        "import failed: {reply:?}"
    );
    Ok(host)
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

#[test]
fn all_wave3a_live_views_and_practice_fight_run_on_real_y200()
-> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_live_host()?;

    match post_view(&mut host, ViewReq::CharacterDetail { person_id: None })? {
        Reply::CharacterDetail(c) => {
            assert!(!c.name.is_empty());
            assert!(!c.stats.is_empty());
        }
        other => panic!("expected CharacterDetail, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::Inventory {
            filter: None,
            category: None,
            offset: 0,
            limit: 20,
        },
    )? {
        Reply::Inventory(inv) => assert_eq!(inv.limit, 20),
        other => panic!("expected Inventory, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::DaoDoState { person_id: None })? {
        Reply::DaoDoState(dd) => assert!(dd.topology_loaded),
        other => panic!("expected DaoDoState, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::DaoDoTopology)? {
        Reply::DaoDoTopology(topo) => {
            assert_eq!(topo.node_count, 8_066);
            assert_eq!(topo.edge_count, 8_933);
            assert_eq!(topo.node_x.len(), 8_066);
            assert_eq!(topo.edge_from.len(), 8_933);
            assert!(topo.non_keystone_cluster_count > 800);
        }
        other => panic!("expected DaoDoTopology, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::DaoWayGraph {
            way_id: "am".to_owned(),
            person_id: None,
        },
    )? {
        Reply::DaoWayGraph(way) => {
            assert_eq!(way.way_id, "am");
            assert!(!way.nodes.is_empty());
            assert!(!way.edges.is_empty());
        }
        other => panic!("expected DaoWayGraph, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::FormationBoard {
            person_id: None,
            preset_slot: "default".to_owned(),
        },
    )? {
        Reply::FormationBoard(fb) => {
            assert_eq!(fb.diagrams.len(), 50);
            assert!(!fb.slots.is_empty());
            assert!(!fb.art_pool.is_empty());
        }
        other => panic!("expected FormationBoard, got {other:?}"),
    }

    let fight_id = match post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(42),
            opponent_tier: None,
            exclude_consumables: None,
        },
    )? {
        Reply::FightPlayback(fp) => {
            assert!(!fp.log_rows.is_empty());
            assert_eq!(fp.autopsy.len(), 2);
            fp.fight_id
        }
        other => panic!("expected FightPlayback, got {other:?}"),
    };

    match post_view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(fight_id),
        },
    )? {
        Reply::FightPlayback(fp) => assert!(!fp.log_rows.is_empty()),
        other => panic!("expected stored FightPlayback, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::SectDetail { sect_id: None })? {
        Reply::SectDetail(s) => assert!(!s.name.is_empty()),
        other => panic!("expected SectDetail, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::ProvinceDetail {
            province_id: "v1".to_owned(),
        },
    )? {
        Reply::ProvinceDetail(p) => {
            assert_eq!(p.province_id, "v1");
            assert!(!p.breakdowns.is_empty());
        }
        other => panic!("expected ProvinceDetail, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::Rankings {
            realm_filter: None,
            offset: 0,
            limit: 10,
            query: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
            location_filter: None,
            subject_id: None,
        },
    )? {
        Reply::Rankings(r) => {
            assert!(r.total > 0);
            assert!(!r.rows.is_empty());
        }
        other => panic!("expected Rankings, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::MarketDetail { market_id: None })? {
        Reply::MarketDetail(m) => assert!(!m.market_id.is_empty()),
        other => panic!("expected MarketDetail, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::QuestsState)? {
        Reply::QuestsState(_) => {}
        other => panic!("expected QuestsState, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 10,
            query: None,
            major_only: None,
            watched_only: None,
        },
    )? {
        Reply::NewsFeed(n) => assert!(n.total > 0),
        other => panic!("expected NewsFeed, got {other:?}"),
    }

    match post_view(&mut host, ViewReq::Relationships { person_id: None })? {
        Reply::Relationships(rel) => assert!(
            rel.pinned_cap == 4 || rel.pinned_cap == 12,
            "unexpected pinned_cap={}",
            rel.pinned_cap
        ),
        other => panic!("expected Relationships, got {other:?}"),
    }

    match post_view(
        &mut host,
        ViewReq::WikiIndex {
            query: Some("dao".to_owned()),
            category: None,
            offset: None,
            limit: None,
            sub_category: None,
        },
    )? {
        Reply::WikiIndex(wiki) => assert!(wiki.total > 0),
        other => panic!("expected WikiIndex, got {other:?}"),
    }

    Ok(())
}
