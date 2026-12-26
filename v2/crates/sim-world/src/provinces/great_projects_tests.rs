//! Unit tests for `great_projects` (P0-3 stage completion, spill, and conquest guards).

use super::*;
use sim_core::{PersonId, SectId};
use sim_data::PlaceRecord;
use sim_state::Holder;

#[test]
fn gp_allocation_stage_cap_founder_preservation_and_no_overwrite() {
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).unwrap_or_else(|| unreachable!());
    let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.ledger.seed_balance(&Holder::Npc(p1), 200_000.0);
    let rec = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tu_linh_dai_tran".to_owned(),
        stage: 4,
        damaged_stage: 1,
        standing_state: STANDING_DAMAGED.to_owned(),
        work_phase: "building".to_owned(),
        founder_sect_id: Some(s1.to_string()),
        target_cost: 1000.0,
        pool_lt: 0.0,
        ..GreatProjectRecord::default()
    };
    assert!(try_insert_project(&mut db, rec.clone()).is_ok());
    assert!(try_insert_project(&mut db, rec).is_err());

    // Holder change must preserve founder_sect_id and clear unpledged active stage orders (`RC03-P0-08`).
    on_holder_changed(&mut db, "l1", "s1", "s2", true);
    assert_eq!(
        db.great_projects
            .get("l1")
            .and_then(|r| r.founder_sect_id.as_deref()),
        Some("s1")
    );
    // Damaged projects MUST report effective_stage = stage - 1 (stage index semantics, not count).
    let damaged_rec = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tu_linh_dai_tran".to_owned(),
        stage: 4,
        damaged_stage: 4,
        standing_state: STANDING_DAMAGED.to_owned(),
        work_phase: "funding".to_owned(),
        work_mode: "stage".to_owned(),
        founder_sect_id: Some(s1.to_string()),
        target_cost: 1000.0,
        pool_lt: 0.0,
        ..GreatProjectRecord::default()
    };
    db.great_projects.insert("l1".to_owned(), damaged_rec);
    assert_eq!(db.great_projects.get("l1").map(effective_stage), Some(3));
    // `contribute_project` MUST retarget stale `MODE_STAGE` on a damaged project to `MODE_REPAIR`
    // rather than bypassing repairs to advance stage 4 -> 5.
    let _ = contribute_project(&mut db, "l1", p1, 100.0);
    let after = db.great_projects.get("l1");
    assert_eq!(after.map(|r| r.stage), Some(4));
    assert_eq!(after.map(|r| r.work_mode.as_str()), Some("repair"));
    assert_eq!(
        after.map(|r| r.standing_state.as_str()),
        Some(STANDING_DAMAGED)
    );
}

#[test]
fn gp_credit_spills_surplus_to_second_project_and_finishes_within_one_stone() {
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.upsert_sect(
        s1,
        sim_data::SectRecord {
            id: s1.to_string(),
            status: Some("active".to_owned()),
            ..sim_data::SectRecord::default()
        },
    );
    for (raw, id, target) in [(1_u32, "l1", 100.0), (2_u32, "l2", 100.0)] {
        if let Some(pl_id) = PlaceId::from_u32(raw) {
            db.upsert_place(
                pl_id,
                PlaceRecord {
                    id: id.to_owned(),
                    holder: Some(serde_json::Value::String(s1.to_string())),
                    ..PlaceRecord::default()
                },
            );
        }
        db.great_projects.insert(
            id.to_owned(),
            GreatProjectRecord {
                id: id.to_owned(),
                place_id: id.to_owned(),
                kind: "dan_lo".to_owned(),
                stage: 1,
                standing_state: STANDING_INTACT.to_owned(),
                work_phase: "funding".to_owned(),
                work_mode: "stage".to_owned(),
                founder_sect_id: Some(s1.to_string()),
                target_cost: target,
                pool_lt: 0.0,
                ..GreatProjectRecord::default()
            },
        );
    }
    credit_sect_allocation(&mut db, s1, 149.4);
    let l1 = db.great_projects.get("l1");
    let l2 = db.great_projects.get("l2");
    assert_eq!(l1.map(|r| r.work_phase.as_str()), Some("building"));
    assert_eq!(l1.map(|r| r.pool_lt), Some(100.0));
    let l2_pool = l2.map(|r| r.pool_lt).unwrap_or(f64::NAN);
    assert!((l2_pool - 49.4).abs() < 1e-9, "l2_pool={l2_pool}");
}
