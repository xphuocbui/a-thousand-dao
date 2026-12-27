//! Wave 17 Sub-Lane `1A-data-state` `TTD2` sentinel healing & Y200 hash roundtrip tests
//! (`RC17-1A-01`, `IC-W17-M1-01`).

use std::io::Read;
use std::path::PathBuf;

use serde_json::Value;
use sim_api::{Command, FrontendBlock, Reply, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId};
use sim_data::{GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord};
use sim_session::{
    SaveMeta, SimHost, WorldSaveInput, decode_base64, decode_world_ttd2, encode_world_ttd2,
};
use sim_state::{SessionState, WorldDb};

#[test]
fn ttd2_decode_heals_legacy_empty_string_sentinels_and_preserves_y200_hash_roundtrip() {
    // (a) Construct a legacy TTD2 archive containing empty-string sentinels across tables,
    // encode it via `encode_world_ttd2`, decode via `decode_world_ttd2`, and assert all become `None`.
    let mut legacy_db = WorldDb::new();
    let p1 = PersonId::from_u32(1).expect("p1");
    legacy_db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Legacy Cultivator".to_owned(),
            alive: true,
            is_player: true,
            sect_id: Some(String::new()),
            home_id: Some(String::new()),
            late_spouse: Some(Value::String(String::new())),
            ..PersonRecord::default()
        },
    );
    legacy_db.ledger.set_player_id_raw(Some(p1));

    let l1 = PlaceId::from_u32(1).expect("l1");
    legacy_db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Legacy Town".to_owned(),
            sect_id: Some(String::new()),
            holder: Some(Value::String(String::new())),
            ..PlaceRecord::default()
        },
    );

    let i1 = ItemId::from_u32(1).expect("i1");
    legacy_db.upsert_item(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            element: Some(String::new()),
            maker_id: Some(String::new()),
            ..ItemRecord::default()
        },
    );

    legacy_db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            founder_sect_id: Some(String::new()),
            owner_player_id: Some(String::new()),
            ..GreatProjectRecord::default()
        },
    );

    let frontend = FrontendBlock::default();
    let session = SessionState {
        version: 3,
        year: 1200,
        season: 1,
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let meta = SaveMeta {
        schema_version: 1,
        year: 1200,
        season: 1,
        seed: "42".to_owned(),
        label: "Legacy Sentinel Archive".to_owned(),
    };
    let input = WorldSaveInput {
        year: 1200,
        season: 1,
        seed: 42,
        rng_state: 99,
        frontend: &frontend,
        session: &session,
        db: &legacy_db,
    };
    let archive = encode_world_ttd2(&meta, &input).expect("encode legacy TTD2");
    let (_loaded_meta, loaded) = decode_world_ttd2(&archive).expect("decode legacy TTD2");
    loaded.db.audit().expect("healed db audit passes");

    let healed_p = loaded.db.people.get(p1).expect("p1");
    assert_eq!(healed_p.sect_id, None);
    assert_eq!(healed_p.home_id, None);
    assert_eq!(healed_p.late_spouse, None);

    let healed_l = loaded.db.places.get(l1).expect("l1");
    assert_eq!(healed_l.sect_id, None);
    assert_eq!(healed_l.holder, None);

    let healed_i = loaded.db.items.get(i1).expect("i1");
    assert_eq!(healed_i.element, None);
    assert_eq!(healed_i.maker_id, None);
    assert_eq!(healed_i.owner_id.as_deref(), Some("p1"));

    let healed_gp = loaded.db.great_projects.get("l1").expect("gp l1");
    assert_eq!(healed_gp.founder_sect_id, None);
    assert_eq!(healed_gp.owner_player_id, None);

    // (b) Import live y200_prestate.json via SimHost, save TTD2, reload TTD2,
    // and assert exact sim_hash equality.
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut y200_file = std::fs::File::open(&y200_path).expect("open y200_prestate.json");
    let mut y200_bytes = Vec::new();
    y200_file
        .read_to_end(&mut y200_bytes)
        .expect("read y200_prestate.json");

    let mut host_import = SimHost::new(1);
    host_import
        .import_godot_json_bytes(&y200_bytes)
        .expect("import y200 via SimHost");
    let import_hash = host_import.sim_hash();

    let req_bytes = serde_json::to_vec(&WireRequest::Command {
        command: Command::SaveSnapshot,
        locale: None,
    })
    .expect("serialize SaveSnapshot");
    let reply_bytes = host_import.post(&req_bytes);
    let reply: Reply = serde_json::from_slice(&reply_bytes).expect("decode SaveSnapshot reply");
    let ttd2_b64 = match reply {
        Reply::SaveSnapshot { ttd2_base64, .. } => Some(ttd2_base64),
        _ => None,
    }
    .expect("expected SaveSnapshot reply");
    let ttd2_bytes = decode_base64(&ttd2_b64).expect("decode saved ttd2 base64");

    let mut host_reload = SimHost::new(1);
    host_reload
        .load_ttd2_bytes(&ttd2_bytes)
        .expect("reload y200 TTD2");
    assert_eq!(
        host_reload.sim_hash(),
        import_hash,
        "import -> save TTD2 -> reload TTD2 must preserve exact sim_hash"
    );
}
