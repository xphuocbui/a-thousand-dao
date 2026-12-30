//! `T-005` (`RC-W3R1-02`) regression tests for `charge_formation_lay_fuel` mirroring
//! `sim-combat/src/compiler/build_diagram.rs` Rule 3/5/9a occupancy, empty/cleared placement
//! no-op, empty open `-` penalty nodes, and lone Phù Bảo `open_n > slots` rejection.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_core::{OrdMap, PersonId};
use sim_data::{
    DiagramSlotRecord, FsAssetSource, GameData, PersonDiagramRecord, PersonRecord, SkillEntryRecord,
};
use sim_session::actions::observer::charge_formation_lay_fuel;
use sim_state::{Holder, MoneyCause, WorldDb};

#[cfg(test)]
fn gd() -> Arc<GameData> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    CELL.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData"))
    })
    .clone()
}

#[cfg(test)]
fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).expect("nonzero"))
}

#[cfg(test)]
fn mk_realm0_player_db(g: &GameData) -> WorldDb {
    let mut db = WorldDb::default();
    let p_id = pid(1);
    let mut skills = OrdMap::new();
    skills.insert(
        "tran_phap".to_owned(),
        SkillEntryRecord { level: 9, xp: 0.0 },
    );
    let mut p = PersonRecord {
        id: p_id.to_string(),
        name: "Test Cultivator".to_owned(),
        is_player: true,
        alive: true,
        realm_index: 0,
        skills: Some(skills),
        known_diagrams: vec![
            json!({"id": "van_tuong", "level": 1}),
            json!({"id": "tam_tai", "level": 1}),
            json!({"id": "ngu_hanh", "level": 1}),
        ],
        ..PersonRecord::default()
    };
    p.slotted_phu_bao = Some(json!({"item_id": "pb_item_77"}));
    db.people.insert(p_id, p);
    db.ledger.set_player_id_raw(Some(p_id));
    db.ledger
        .mint(
            &Holder::Player,
            50_000.0,
            &MoneyCause::Custom("t005_test_seed".to_owned()),
        )
        .expect("mint player LT");
    let _ = g;
    db
}

#[test]
fn t005_observer_fuel_mirrors_empty_neg_nodes_and_empty_placement() {
    let g = gd();
    let mut db = mk_realm0_player_db(&g);
    let p_id = pid(1);

    // (a) Realm 0 (`slots_cap = 3`), `van_tuong` L1 (`open_n = 6`: 1 `+`, 5 `-`),
    //     `lay = true`, `placement = ["a1", "", "", "", "", ""]`:
    //     occ = 1 + 5 empty open `-` = 6 > 3 -> must NOT charge and burn 0 LT!
    if let Some(p) = db.people.get_mut(p_id) {
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "van_tuong".to_owned(),
            diagram_id: Some("van_tuong".to_owned()),
            level: 1,
            lay: true,
            placement: vec![
                "a1".to_owned(),
                String::new(),
                String::new(),
                String::new(),
                String::new(),
                String::new(),
            ],
            ..PersonDiagramRecord::default()
        });
    }
    let bal_a = db.ledger.balance(&Holder::Player);
    let charged_a = charge_formation_lay_fuel(&mut db, &g, p_id, false, true);
    assert!(
        !charged_a,
        "van_tuong L1 partial fill with 5 empty `-` nodes must NOT charge lay fuel"
    );
    assert!(
        (db.ledger.balance(&Holder::Player) - bal_a).abs() < 1e-9,
        "0 LT must be burned when empty `-` nodes exceed slots_cap"
    );

    // (b1) `tam_tai` L1 (`open_n = 3`), `lay = true`, `placement = []`:
    //      empty placement no-op -> must NOT charge and burn 0 LT!
    if let Some(p) = db.people.get_mut(p_id) {
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "tam_tai".to_owned(),
            diagram_id: Some("tam_tai".to_owned()),
            level: 1,
            lay: true,
            placement: Vec::new(),
            slots: Vec::new(),
            ..PersonDiagramRecord::default()
        });
    }
    let bal_b1 = db.ledger.balance(&Holder::Player);
    let charged_b1 = charge_formation_lay_fuel(&mut db, &g, p_id, false, true);
    assert!(
        !charged_b1,
        "fresh SelectDiagram (placement = []) must NOT burn lay fuel"
    );
    assert!(
        (db.ledger.balance(&Holder::Player) - bal_b1).abs() < 1e-9,
        "0 LT must be burned for empty placement"
    );

    // (b2) `tam_tai` L1 (`open_n = 3`), `lay = true`, cleared slot (`art_id: None` -> `[""]`):
    //      cleared placement no-op -> must NOT charge and burn 0 LT!
    if let Some(p) = db.people.get_mut(p_id) {
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "tam_tai".to_owned(),
            diagram_id: Some("tam_tai".to_owned()),
            level: 1,
            lay: true,
            placement: Vec::new(),
            slots: vec![DiagramSlotRecord {
                art_id: None,
                ..DiagramSlotRecord::default()
            }],
            ..PersonDiagramRecord::default()
        });
    }
    let bal_b2 = db.ledger.balance(&Holder::Player);
    let charged_b2 = charge_formation_lay_fuel(&mut db, &g, p_id, false, true);
    assert!(
        !charged_b2,
        "cleared diagram slots (art_id: None) must NOT burn lay fuel"
    );
    assert!(
        (db.ledger.balance(&Holder::Player) - bal_b2).abs() < 1e-9,
        "0 LT must be burned for cleared slots"
    );

    // (b3) Lone Phù Bảo placed by item_id on `ngu_hanh` L1 (`open_n = 5 > slots_cap = 3`):
    //      seen.is_empty() && has_pb -> occ = open_n = 5 > 3 -> must NOT burn LT!
    if let Some(p) = db.people.get_mut(p_id) {
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "ngu_hanh".to_owned(),
            diagram_id: Some("ngu_hanh".to_owned()),
            level: 1,
            lay: true,
            placement: vec![
                "pb_item_77".to_owned(),
                String::new(),
                String::new(),
                String::new(),
                String::new(),
            ],
            slots: Vec::new(),
            ..PersonDiagramRecord::default()
        });
    }
    let bal_b3 = db.ledger.balance(&Holder::Player);
    let charged_b3 = charge_formation_lay_fuel(&mut db, &g, p_id, false, true);
    assert!(
        !charged_b3,
        "lone Phu Bao on 5-node ngu_hanh with slots_cap=3 must NOT burn lay fuel"
    );
    assert!(
        (db.ledger.balance(&Holder::Player) - bal_b3).abs() < 1e-9,
        "0 LT must be burned for lone Phu Bao exceeding open_n > slots_cap"
    );

    // (c) Control: `tam_tai` L1 with 1 valid art placed -> MUST charge & burn LT!
    if let Some(p) = db.people.get_mut(p_id) {
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "tam_tai".to_owned(),
            diagram_id: Some("tam_tai".to_owned()),
            level: 1,
            lay: true,
            placement: vec!["a1".to_owned(), String::new(), String::new()],
            slots: Vec::new(),
            ..PersonDiagramRecord::default()
        });
    }
    let bal_c = db.ledger.balance(&Holder::Player);
    let charged_c = charge_formation_lay_fuel(&mut db, &g, p_id, false, true);
    assert!(
        charged_c,
        "valid tam_tai L1 placement with 1 art must charge lay fuel"
    );
    assert!(
        db.ledger.balance(&Holder::Player) < bal_c,
        "valid laid diagram must debit LT from player balance"
    );
}
