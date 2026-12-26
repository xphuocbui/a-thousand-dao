//! Unit tests extracted from `host.rs` (also avoids Clippy-denied `std::fs::read_to_string`).

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;

use sim_api::{Command, FrontendBlock, Reply, SettingsPatch, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};

use super::SimHost;

fn y200_fixture_json() -> String {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&path).expect("open y200_prestate.json");
    let mut text = String::new();
    file.read_to_string(&mut text)
        .expect("read y200_prestate.json");
    text
}

fn post_json(host: &mut SimHost, req: &WireRequest) -> Reply {
    let bytes = serde_json::to_vec(req).expect("serialize request");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

fn cmd(host: &mut SimHost, command: Command, loc: &str) -> Reply {
    post_json(
        host,
        &WireRequest::Command {
            command,
            locale: Some(loc.to_owned()),
        },
    )
}

#[test]
fn adr_0007_update_frontend_keeps_sim_hash_invariant() {
    let mut host = SimHost::new(42);
    let h0 = host.sim_hash();
    let next_fe = FrontendBlock {
        observer_map_lens: "qi_density".to_owned(),
        observer_drawer_open: true,
        outliner_pins: vec!["p100".to_owned()],
        ..FrontendBlock::default()
    };
    let reply = cmd(
        &mut host,
        Command::UpdateFrontend {
            frontend: next_fe.clone(),
        },
        "en",
    );
    assert!(matches!(reply, Reply::FrontendState { frontend } if frontend == next_fe));
    assert_eq!(host.sim_hash(), h0);
}

#[test]
fn y200_import_save_ttd2_load_roundtrip_preserves_counts_ledger_and_hash() {
    let mut host = SimHost::new(1);
    let Reply::WorldSummary(imported) = cmd(
        &mut host,
        Command::ImportGodotJson {
            json: y200_fixture_json(),
        },
        "en",
    ) else {
        panic!("expected WorldSummary after import");
    };
    assert_eq!(
        (
            imported.living_count,
            imported.province_count,
            imported.sect_count
        ),
        (5_112, 705, 61)
    );
    assert!(imported.money_ledger_gap.abs() < 1e-5);
    let Reply::SaveSnapshot {
        ttd2_base64: b64,
        raw_len,
    } = cmd(&mut host, Command::SaveSnapshot, "en")
    else {
        panic!("expected SaveSnapshot reply");
    };
    assert!(raw_len > 0);
    let mut fresh = SimHost::new(999_999);
    let Reply::WorldSummary(reloaded) =
        cmd(&mut fresh, Command::LoadTtd2 { base64_bytes: b64 }, "en")
    else {
        panic!("expected WorldSummary after load");
    };
    assert_eq!(
        (
            reloaded.living_count,
            reloaded.sect_count,
            reloaded.province_count,
            reloaded.sim_hash
        ),
        (5_112, 61, 705, imported.sim_hash)
    );
    assert!(reloaded.money_ledger_gap.abs() < 1e-5);
}

#[test]
fn signed_godot_rng_state_parses_twos_complement() {
    let got = crate::host::host_io::parse_godot_u64("-936830831940579812");
    assert_eq!(got, Some(17_509_913_241_768_971_804_u64));
    assert_eq!(crate::host::host_io::parse_godot_u64("42"), Some(42));
    assert_eq!(crate::host::host_io::parse_godot_u64(""), None);
}

#[test]
fn province_list_returns_real_paginated_rows() {
    let mut host = SimHost::new(1);
    let _ = cmd(
        &mut host,
        Command::ImportGodotJson {
            json: y200_fixture_json(),
        },
        "en",
    );
    let Reply::ProvinceList(page) = post_json(
        &mut host,
        &WireRequest::View {
            view: ViewReq::ProvinceList {
                offset: 0,
                limit: 10,
            },
            locale: Some("en".to_owned()),
        },
    ) else {
        panic!("expected ProvinceList reply");
    };
    assert_eq!(
        (page.total, page.rows.len(), page.rows[0].id.as_str()),
        (705, 10, "v1")
    );
}

#[test]
fn wave2_map_snapshot_tooltip_settings_and_pass_season() {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(data_dir, None)).expect("load gd"));
    let mut host = SimHost::new(77);
    host.attach_game_data(gd);
    let _ = cmd(
        &mut host,
        Command::ImportGodotJson {
            json: y200_fixture_json(),
        },
        "en",
    );
    let h0 = host.sim_hash();
    let settings = SettingsPatch {
        locale: Some("vi".to_owned()),
        audio_master: Some(150),
        tooltip_depth_max: Some(9),
        colorblind: Some(true),
        fighter_style: Some("chibi".to_owned()),
        ..SettingsPatch::default()
    };
    assert!(
        matches!(cmd(&mut host, Command::UpdateSettings { settings }, "vi"), Reply::Settings(s) if s.locale == "vi" && s.colorblind)
    );
    assert_eq!(host.sim_hash(), h0);
    let _ = cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
        "en",
    );
    let h_obs = host.sim_hash();
    let s0 = host.world_summary().season;
    let Reply::SeasonReport {
        season,
        money_gap,
        audio_cues,
        ..
    } = cmd(
        &mut host,
        Command::PassSeason {
            observer_only: true,
        },
        "en",
    )
    else {
        panic!("expected SeasonReport");
    };
    assert_eq!(season, (s0 + 1) % 4);
    assert!(money_gap.abs() < 1e-5 && !audio_cues.is_empty());
    assert_ne!(host.sim_hash(), h_obs);
}
