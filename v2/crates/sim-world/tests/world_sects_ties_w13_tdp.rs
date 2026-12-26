//! Wave 13 Sub-Lane 3B regression tests for `ties/**` plus admission/aged_old/quest-prune
//! (`RC6-03-P1-25..29`, `CS-3B-01`, `RC6-03-P2-27..30`, `RC6-03-P2-32`, `RC6-03-P2-34`, `RC6-03-P3-13`).

use std::num::NonZeroU32;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::{PersonRecord, PlaceRecord, QuestRecord, SectRecord};
use sim_state::{Holder, WorldDb};
use sim_world::demographics::admission::{admits_outer, elements_of, is_no_lean};
use sim_world::demographics::{AdmissionConfig, S2Config, run_s2_people};
use sim_world::pruning::{PruneConfig, compact_dead_strangers, s11_prune};
use sim_world::ties::families::{Families, widow_status_for};
use sim_world::ties::ties_ops::{
    DebtWriteReq, SoftWrite, TiesConfig, ensure_tie_record, has_pin, notable, set_feud_at,
    write_debt_opts, write_soft,
};
use sim_world::ties::ties_pin::{
    add_pinned, add_pinned_checked, add_pinned_opts, end_part, end_record, pin_dao_lu,
    pin_dao_lu_checked, pin_dao_lu_full,
};
use sim_world::ties::{enqueue_tie_op, run_s8b_ties};

fn mk_person(db: &mut WorldDb, raw: u32, realm_index: i64, age: f64) -> PersonId {
    assert!(raw > 0);
    let pid = PersonId::new(NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: format!("Cultivator {raw}"),
            alive: true,
            age,
            born_year: Some(1200 - age as i64),
            realm_index,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    pid
}

fn mk_place(db: &mut WorldDb, raw: u32) -> PlaceId {
    assert!(raw > 0);
    let lid = PlaceId::new(NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN));
    db.upsert_place(
        lid,
        PlaceRecord {
            id: lid.to_string(),
            name: format!("Place {raw}"),
            ..PlaceRecord::default()
        },
    );
    lid
}

fn assert_db_clean(db: &WorldDb) {
    assert_eq!(db.audit().err(), None, "WorldDb::audit must pass");
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "ledger_gap must stay 0 (got {})",
        db.ledger_gap()
    );
}

#[test]
fn p1_25_families_link_skips_dead_siblings() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let parent = mk_person(&mut db, 1, 2, 60.0);
    let dead_sib = mk_person(&mut db, 2, 0, 22.0);
    let living_sib = mk_person(&mut db, 3, 0, 20.0);
    let newborn = mk_person(&mut db, 4, 0, 16.0);

    // Link older siblings while alive, then kill dead_sib and clear its ties.
    Families::link(&mut db, dead_sib, parent, 4800);
    Families::link(&mut db, living_sib, parent, 4804);
    let cfg = TiesConfig::default();
    enqueue_tie_op(
        &mut db,
        "death",
        dead_sib,
        dead_sib,
        json!({"dead": dead_sib.to_string(), "known": false}),
    );
    let _ = run_s8b_ties(&mut db, &cfg, 4808);
    db.set_person_alive(dead_sib, false).expect("mark dead");
    if let Some(p) = db.people.get_mut(dead_sib) {
        p.death_year = Some(1202);
    }
    assert!(db.ties_by_person(dead_sib).is_empty());

    // Link newborn after dead_sib's death: zero live `kin` tie may attach to dead_sib.
    Families::link(&mut db, newborn, parent, 4812);
    assert!(!has_pin(&db, dead_sib, newborn, "kin"));
    assert!(db.ties_by_person(dead_sib).is_empty());
    assert!(has_pin(&db, living_sib, newborn, "kin"));
    assert!(has_pin(&db, parent, newborn, "kin"));

    // Non-authored `add_pinned_opts` also rejects new `"kin"` ties on dead people.
    assert!(!add_pinned_opts(
        &mut db, dead_sib, newborn, "kin", 4812, false
    ));

    // Dead sibling must compact cleanly in Spring `compact_dead_strangers`.
    let compacted = compact_dead_strangers(&mut db, 1230, None, 10, &OrdMap::new());
    assert_eq!(compacted, 1);
    assert_eq!(
        db.people.get(dead_sib).and_then(|p| p.compacted),
        Some(true)
    );
    assert_db_clean(&db);
}

#[test]
fn p1_26_notable_ignores_outer_authored_rank() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let outer = mk_person(&mut db, 1, 0, 22.0);
    let inner = mk_person(&mut db, 2, 1, 25.0);
    let elder = mk_person(&mut db, 3, 0, 28.0);
    let head = mk_person(&mut db, 4, 0, 30.0);

    db.people.get_mut(outer).expect("outer").authored_rank = Some("ngoai_mon".to_owned());
    db.people.get_mut(inner).expect("inner").authored_rank = Some("noi_mon".to_owned());
    db.people.get_mut(elder).expect("elder").authored_rank = Some("truong_lao".to_owned());
    db.people.get_mut(head).expect("head").authored_rank = Some("tong_chu".to_owned());

    assert!(!notable(&db, outer));
    assert!(!notable(&db, inner));
    assert!(notable(&db, elder));
    assert!(notable(&db, head));
    assert_db_clean(&db);
}

#[test]
fn p1_27_rule6_notable_gate_ket_nghia_and_dao_lu_opts() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let ord_a = mk_person(&mut db, 1, 0, 24.0);
    let ord_b = mk_person(&mut db, 2, 0, 24.0);
    let not_c = mk_person(&mut db, 3, 3, 80.0);
    let ord_d = mk_person(&mut db, 4, 0, 24.0);

    // Non-authored, non-notable `ket_nghia` is rejected via `add_pinned_opts` and `S8b_ties`.
    assert!(!add_pinned_opts(
        &mut db,
        ord_a,
        ord_b,
        "ket_nghia",
        4800,
        false
    ));
    let cfg = TiesConfig::default();
    enqueue_tie_op(
        &mut db,
        "pin_ket_nghia",
        ord_a,
        ord_b,
        json!({"authored": false}),
    );
    let _ = run_s8b_ties(&mut db, &cfg, 4800);
    assert!(!has_pin(&db, ord_a, ord_b, "ket_nghia"));

    // Non-authored `ket_nghia` with at least one notable endpoint succeeds.
    assert!(add_pinned_checked(
        &mut db,
        not_c,
        ord_a,
        "ket_nghia",
        4801,
        false,
        false
    ));
    assert!(has_pin(&db, not_c, ord_a, "ket_nghia"));

    // `add_pinned_opts(..., "dao_lu", ...)` enforces `pin_dao_lu_checked` (notability + monogamy + kin).
    assert!(!add_pinned_opts(
        &mut db, ord_b, ord_d, "dao_lu", 4801, false
    ));
    assert!(add_pinned_opts(
        &mut db, not_c, ord_b, "dao_lu", 4801, false
    ));
    assert!(has_pin(&db, not_c, ord_b, "dao_lu"));
    // Monogamy guard blocks a second living `dao_lu`.
    assert!(!add_pinned_opts(
        &mut db, not_c, ord_d, "dao_lu", 4802, false
    ));
    // Kin guard blocks parent/child `dao_lu`.
    let child = mk_person(&mut db, 5, 3, 25.0);
    Families::link(&mut db, child, ord_d, 4802);
    assert!(!add_pinned_opts(
        &mut db, ord_d, child, "dao_lu", 4803, false
    ));
    assert_db_clean(&db);
}

#[test]
fn cs_3b_01_tie_parse_allow_vow_break_mourning_max_and_co_residing_clear() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let _l2 = mk_place(&mut db, 2);
    let s1 = SectId::from_u32(1).expect("s1");
    db.upsert_sect(
        s1,
        SectRecord {
            id: s1.to_string(),
            name: "Celibate Order".to_owned(),
            status: Some("active".to_owned()),
            marriage_policy: Some(Value::String("celibate_strict".to_owned())),
            ..SectRecord::default()
        },
    );

    let a = mk_person(&mut db, 1, 3, 40.0);
    let b = mk_person(&mut db, 2, 3, 38.0);
    db.set_person_sect(a, Some(s1)).expect("sect a");
    if let Some(pa) = db.people.get_mut(a) {
        pa.marital_status = Some("vowed_widow".to_owned());
        // `mourning_until` is expired (4790) while `mourning_cd_until` is still active (4810).
        pa.extras.insert("mourning_until".to_owned(), json!(4790));
        pa.extras
            .insert("mourning_cd_until".to_owned(), json!(4810));
    }
    let cfg = TiesConfig::default();

    // 1. Mourning `max(mourning_until, mourning_cd_until) > season` blocks marriage at 4805.
    assert!(!pin_dao_lu_full(&mut db, a, b, 4805, false, true, true));
    assert!(!has_pin(&db, a, b, "dao_lu"));

    // 2. After mourning expires (season 4812), celibacy/widow vow blocks without `allow_vow_break`.
    enqueue_tie_op(
        &mut db,
        "pin_dao_lu",
        a,
        b,
        json!({"authored": true, "allow_vow_break": false}),
    );
    let _ = run_s8b_ties(&mut db, &cfg, 4812);
    assert!(!has_pin(&db, a, b, "dao_lu"));

    // 3. `TieOp::Pinned` with `"allow_vow_break": true` bypasses celibacy/widow vow cleanly.
    enqueue_tie_op(
        &mut db,
        "pin_dao_lu",
        a,
        b,
        json!({"authored": true, "allow_vow_break": true}),
    );
    let _ = run_s8b_ties(&mut db, &cfg, 4813);
    assert!(has_pin(&db, a, b, "dao_lu"));

    // 4. Co-residing relocation reads `co_residing_with`; `dao_lu` end clears BOTH keys.
    if let Some(pa) = db.people.get_mut(a) {
        pa.home_id = Some("l2".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.extras
            .insert("co_residing_with".to_owned(), Value::String(a.to_string()));
        pb.extras.insert("co_residing".to_owned(), json!(true));
    }
    db.mark_hook_dirty(b);
    let _ = run_s8b_ties(&mut db, &cfg, 4814);
    assert_eq!(
        db.people.get(b).and_then(|p| p.location_id.as_deref()),
        Some("l2")
    );

    // End the bond: BOTH `co_residing_with` and legacy `co_residing` must be cleared.
    enqueue_tie_op(&mut db, "end", a, b, json!({"reason": "divorced"}));
    let _ = run_s8b_ties(&mut db, &cfg, 4815);
    assert!(!has_pin(&db, a, b, "dao_lu"));
    let pb_after = db.people.get(b).expect("pb");
    assert!(pb_after.extras.get("co_residing_with").is_none());
    assert!(pb_after.extras.get("co_residing").is_none());
    assert_db_clean(&db);
}

#[test]
fn p1_28_clear_spouse_field_preserves_late_spouse_all_death_reasons() {
    let cases = [
        ("avenged", true),
        ("target_died", true),
        ("natural_death", true),
        ("parted", false), // `!other_alive` must also treat ending as death.
    ];
    for (idx, (reason, other_alive)) in cases.iter().enumerate() {
        let mut db = WorldDb::new();
        let _l1 = mk_place(&mut db, 1);
        let survivor = mk_person(&mut db, 10 + idx as u32 * 2, 2, 40.0);
        let partner = mk_person(&mut db, 11 + idx as u32 * 2, 2, 42.0);
        assert!(pin_dao_lu(&mut db, survivor, partner, 4800, false));
        if let Some(ps) = db.people.get_mut(survivor) {
            ps.extras.insert(
                "co_residing_with".to_owned(),
                Value::String(partner.to_string()),
            );
            ps.extras.insert("co_residing".to_owned(), json!(true));
        }
        if !other_alive {
            db.set_person_alive(partner, false).expect("partner dead");
            if let Some(pp) = db.people.get_mut(partner) {
                pp.death_year = Some(1205);
            }
        }
        let tid = db.tie_by_pair(survivor, partner).expect("dao_lu tie");
        end_record(&mut db, tid, reason, 4820);

        let ps = db.people.get(survivor).expect("survivor");
        assert_eq!(ps.spouse_id, None, "reason={reason}");
        assert!(ps.late_spouse.is_some(), "late_spouse missing for {reason}");
        assert!(ps.late_dao_lu.is_some(), "late_dao_lu missing for {reason}");
        assert!(
            matches!(
                ps.marital_status.as_deref(),
                Some("widowed_open" | "vowed_widow")
            ),
            "expected widow status for {reason}, got {:?}",
            ps.marital_status
        );
        assert!(ps.extras.get("co_residing_with").is_none());
        assert!(ps.extras.get("co_residing").is_none());
        assert_db_clean(&db);
    }
}

#[test]
fn p1_29_widow_status_reads_typed_aged_old() {
    let young_aged = PersonRecord {
        id: "p1".to_owned(),
        name: "Aged Widow".to_owned(),
        alive: true,
        is_player: false,
        realm_index: 2,
        age: 100.0, // Below 0.70 * 500 = 350, so ONLY `aged_old` can trigger vowed_widow.
        aged_old: true,
        ..PersonRecord::default()
    };
    assert!(young_aged.extras.is_empty());
    assert_eq!(widow_status_for(&young_aged), "vowed_widow");

    let not_aged = PersonRecord {
        aged_old: false,
        ..young_aged
    };
    assert_eq!(widow_status_for(&not_aged), "widowed_open");
}

#[test]
fn p2_28_write_soft_enmity_clears_both_outside_cap_endpoints() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, 2, 30.0);
    let b = mk_person(&mut db, 2, 2, 30.0);
    let cfg = TiesConfig::default();

    // `b` writes outside_cap mourner enmity toward `a` -> `outside_cap` records `a`.
    write_soft(
        &cfg,
        &mut db,
        &SoftWrite {
            holder: b,
            other: a,
            kind: "enmity".to_owned(),
            delta_units: 50,
            season: 4800,
            outside_cap: true,
            deed: false,
            floor: true,
            cause: json!({"kind": "inherited"}),
        },
    );
    let tid = db.tie_by_pair(a, b).expect("tie");
    assert!(
        db.ties
            .get(tid)
            .and_then(|r| r.outside_cap.as_ref())
            .is_some()
    );

    // Now `a` writes ordinary (non-outside_cap) enmity toward `b` -> MUST clear `outside_cap` completely.
    write_soft(
        &cfg,
        &mut db,
        &SoftWrite {
            holder: a,
            other: b,
            kind: "enmity".to_owned(),
            delta_units: 40,
            season: 4801,
            outside_cap: false,
            deed: true,
            floor: false,
            cause: json!({"kind": "insult"}),
        },
    );
    assert_eq!(
        db.ties.get(tid).and_then(|r| r.outside_cap.as_ref()),
        None,
        "outside_cap must clear BOTH endpoints on non-outside_cap enmity write"
    );
    assert_db_clean(&db);
}

#[test]
fn p2_29_repay_empty_soft_betrayal_victim_only_taboo_and_end_record_kin_companion() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, 3, 40.0);
    let b = mk_person(&mut db, 2, 3, 40.0);
    let c = mk_person(&mut db, 3, 3, 40.0);
    let cfg = TiesConfig::default();

    // 1. `apply_repay` with empty JSON object `soft = Some({})` and stale `outside_cap`.
    write_debt_opts(
        &cfg,
        &mut db,
        &DebtWriteReq {
            debtor: a,
            creditor: b,
            delta_units: 60,
            season: 4800,
            cause: json!({"kind": "rescue"}),
            floor: false,
        },
    );
    let tid_ab = db.tie_by_pair(a, b).expect("tie ab");
    if let Some(rec) = db.ties.get_mut(tid_ab) {
        rec.soft = Some(json!({}));
        rec.outside_cap = Some(Value::String(b.to_string()));
    }
    enqueue_tie_op(&mut db, "repay", a, b, json!({}));
    let _ = run_s8b_ties(&mut db, &cfg, 4801);
    let rec_ab = db.ties.get(tid_ab).expect("repaid tie");
    assert_eq!(
        rec_ab
            .soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str),
        Some("friend")
    );
    assert_eq!(rec_ab.outside_cap, None);

    // 2. `apply_betrayal`: clears `favour` to `None` and records betrayal memory ONLY on victim.
    assert!(pin_dao_lu(&mut db, a, c, 4802, false));
    let tid_ac = db.tie_by_pair(a, c).expect("tie ac");
    if let Some(rec) = db.ties.get_mut(tid_ac) {
        rec.favour = Some(Value::String(a.to_string()));
    }
    enqueue_tie_op(&mut db, "betrayal", a, c, json!({"delta": 70}));
    let _ = run_s8b_ties(&mut db, &cfg, 4803);
    assert_eq!(db.ties.get(tid_ac).and_then(|r| r.favour.as_ref()), None);
    let victim_has_betrayal = db
        .people
        .get(a)
        .expect("victim")
        .memories
        .iter()
        .any(|m| m.get("kind").and_then(Value::as_str) == Some("betrayal"));
    let betrayer_has_betrayal = db
        .people
        .get(c)
        .expect("betrayer")
        .memories
        .iter()
        .any(|m| m.get("kind").and_then(Value::as_str) == Some("betrayal"));
    assert!(victim_has_betrayal);
    assert!(!betrayer_has_betrayal);

    // 3. `ket_nghia <-> dao_lu` is unconditionally mutually exclusive even under `allow_taboo = true`
    // (`RC3B-P1-01`), whereas `su_do` still honors `allow_taboo = true`.
    let d = mk_person(&mut db, 4, 3, 40.0);
    assert!(add_pinned(&mut db, b, d, "ket_nghia", 4804));
    assert!(!pin_dao_lu_checked(&mut db, b, d, 4804, false, true));
    assert!(!pin_dao_lu_checked(&mut db, b, d, 4804, true, true));
    let f = mk_person(&mut db, 6, 3, 40.0);
    assert!(add_pinned(&mut db, b, f, "su_do", 4804));
    assert!(!pin_dao_lu_checked(&mut db, b, f, 4804, false, true));
    assert!(pin_dao_lu_checked(&mut db, b, f, 4804, true, true));

    // 4. `end_record` emits `tie_end` for `"kin"` and `"companion"`.
    db.try_switch_player(Some(a)).expect("player a");
    let e = mk_person(&mut db, 5, 1, 20.0);
    assert!(add_pinned(&mut db, a, e, "kin", 4805));
    assert!(add_pinned(&mut db, a, e, "companion", 4805));
    let tid_ae = db.tie_by_pair(a, e).expect("tie ae");
    let before_ev = db.events.len();
    end_record(&mut db, tid_ae, "parted", 4806);
    assert!(
        db.events.len() >= before_ev + 2,
        "end_record must fire end_part for both kin and companion"
    );
    assert_db_clean(&db);
}

#[test]
fn p2_30_inherit_on_death_target_killer_origin_and_simultaneous_death_labels() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let dead_a = mk_person(&mut db, 1, 2, 60.0);
    let killer_b = mk_person(&mut db, 2, 2, 55.0);
    let child_c = mk_person(&mut db, 3, 1, 25.0);
    let foe_d = mk_person(&mut db, 4, 2, 50.0);
    let cfg = TiesConfig::default();

    Families::link(&mut db, child_c, dead_a, 4800);
    // `dead_a` already held a feud toward `killer_b` with an explicit origin AND toward `foe_d`.
    set_feud_at(
        &mut db,
        dead_a,
        killer_b,
        false,
        0,
        json!({"kind": "kill", "origin": {"dead": "p999", "cause": "ancient"}}),
        4800,
    );
    set_feud_at(
        &mut db,
        dead_a,
        foe_d,
        false,
        0,
        json!({"kind": "kill", "death": {"dead": "p888"}}),
        4800,
    );
    // `dead_a` and `foe_d` kill each other in the same tick (`foe_d` slain by `dead_a`).
    enqueue_tie_op(
        &mut db,
        "death",
        dead_a,
        killer_b,
        json!({"dead": dead_a.to_string(), "killer": killer_b.to_string(), "known": true}),
    );
    enqueue_tie_op(
        &mut db,
        "death",
        foe_d,
        dead_a,
        json!({"dead": foe_d.to_string(), "killer": dead_a.to_string(), "known": true}),
    );
    let _ = run_s8b_ties(&mut db, &cfg, 4810);

    // Child inherited feud toward `killer_b` from `dead_a`'s existing feud with `"origin"` preserved.
    let tid_cb = db.tie_by_pair(child_c, killer_b).expect("child feud tie");
    let feud_c = db
        .ties
        .get(tid_cb)
        .and_then(|r| r.feud.as_ref())
        .and_then(|f| f.get(child_c.to_string()))
        .expect("child feud entry");
    assert_eq!(
        feud_c
            .get("cause")
            .and_then(|c| c.get("origin"))
            .and_then(|o| o.get("dead"))
            .and_then(Value::as_str),
        Some("p999")
    );
    assert_eq!(feud_c.get("generation").and_then(Value::as_i64), Some(1));

    // Also verify `tie_end` for simultaneous mutual-death feud (`dead_a` & `foe_d` with `kin` pin)
    // logs `"avenged"` rather than `"holder_died"`.
    let mut db2 = WorldDb::new();
    let _ = mk_place(&mut db2, 1);
    let x = mk_person(&mut db2, 1, 2, 50.0);
    let y = mk_person(&mut db2, 2, 2, 50.0);
    assert!(add_pinned(&mut db2, x, y, "kin", 4800));
    set_feud_at(&mut db2, x, y, false, 0, json!({"kind": "kill"}), 4800);
    enqueue_tie_op(
        &mut db2,
        "death",
        x,
        x,
        json!({"dead": x.to_string(), "known": false}),
    );
    enqueue_tie_op(
        &mut db2,
        "death",
        y,
        x,
        json!({"dead": y.to_string(), "killer": x.to_string(), "known": true}),
    );
    let _ = run_s8b_ties(&mut db2, &cfg, 4810);
    let avenged_logged = db2.events.iter().any(|(_, ev)| {
        ev.event_type.as_deref() == Some("tie_end")
            && ev
                .data
                .as_ref()
                .and_then(|d| d.get("reason"))
                .and_then(Value::as_str)
                == Some("avenged")
    });
    assert!(
        avenged_logged,
        "simultaneous death where holder killed target must log 'avenged'"
    );
    assert_db_clean(&db);
    assert_db_clean(&db2);
}

#[test]
fn p3_13_debt_clears_both_outside_cap_and_ensure_tie_uses_next_id() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, 2, 30.0);
    let b = mk_person(&mut db, 2, 2, 30.0);
    let c = mk_person(&mut db, 3, 2, 30.0);
    let cfg = TiesConfig::default();

    // Create a mourner enmity with `outside_cap = Some(["p1", "p2"])`.
    write_soft(
        &cfg,
        &mut db,
        &SoftWrite {
            holder: b,
            other: a,
            kind: "enmity".to_owned(),
            delta_units: 40,
            season: 4800,
            outside_cap: true,
            deed: false,
            floor: true,
            cause: json!({"kind": "inherited"}),
        },
    );
    let tid_ab = db.tie_by_pair(a, b).expect("tie ab");
    if let Some(rec) = db.ties.get_mut(tid_ab) {
        rec.outside_cap = Some(json!([a.to_string(), b.to_string()]));
    }
    write_debt_opts(
        &cfg,
        &mut db,
        &DebtWriteReq {
            debtor: a,
            creditor: b,
            delta_units: 30,
            season: 4801,
            cause: json!({"kind": "rescue"}),
            floor: false,
        },
    );
    assert_eq!(
        db.ties.get(tid_ab).and_then(|r| r.outside_cap.as_ref()),
        None,
        "write_debt_opts must clear both endpoints from outside_cap"
    );

    // `ensure_tie_record` allocates next monotonic ID (never fabricating TieId(1) over existing tie #1).
    let tid_bc = ensure_tie_record(&mut db, b, c);
    assert_ne!(tid_bc, TieId::from_u32(1).expect("t1"));
    assert_ne!(tid_bc, tid_ab);
    end_part(&mut db, a, b, "debt", "cancelled", 4802);
    assert_db_clean(&db);
}

#[test]
fn p2_27_admission_explicit_empty_lineage_elements_no_leans_fallback() {
    let mut explicit_empty = SectRecord {
        id: "s1".to_owned(),
        name: "Open Sect".to_owned(),
        leans: vec!["hoa".to_owned()],
        lineage_elements: Vec::new(),
        ..SectRecord::default()
    };
    explicit_empty
        .extras
        .insert("lineage_elements".to_owned(), json!([]));
    assert!(elements_of(&explicit_empty).is_empty());
    assert!(is_no_lean(&explicit_empty));

    let water_person = PersonRecord {
        id: "p1".to_owned(),
        linh_can: Some(json!({"elements": {"thuy": 60.0}})),
        ..PersonRecord::default()
    };
    assert!(admits_outer(
        &AdmissionConfig::default(),
        &explicit_empty,
        &water_person
    ));

    // When `lineage_elements` is absent, falls back to `leans` and normalizes English names.
    let english_leans = SectRecord {
        id: "s2".to_owned(),
        name: "Fire Sect".to_owned(),
        leans: vec!["Fire".to_owned()],
        lineage_elements: Vec::new(),
        ..SectRecord::default()
    };
    assert_eq!(elements_of(&english_leans), vec!["hoa".to_owned()]);
    assert!(!admits_outer(
        &AdmissionConfig::default(),
        &english_leans,
        &water_person
    ));
}

#[test]
fn p2_32_s2_people_aged_old_uses_lifespan_with_bonus() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let extended = mk_person(&mut db, 1, 0, 111.0); // base_life=120 -> 0.92*120=110.4, +100 bonus -> 202.4
    db.people.get_mut(extended).expect("ext").lifespan_bonus = 100.0;

    let mut rng = GodotPcg32::keyed(21, "p2_32");
    let _ = run_s2_people(&mut db, &S2Config::default(), 1210, 0, 21, &mut rng);
    assert!(
        !db.people.get(extended).expect("ext").aged_old,
        "aged_old must compare against base_life + lifespan_bonus"
    );
    assert_db_clean(&db);
}

#[test]
fn p2_34_pruning_active_quest_protects_issuer_id_and_player_id() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let issuer = mk_person(&mut db, 1, 1, 50.0);
    let q_player = mk_person(&mut db, 2, 1, 50.0);
    let bystander = mk_person(&mut db, 3, 1, 50.0);
    for pid in [issuer, q_player, bystander] {
        db.set_person_alive(pid, false).expect("dead");
        db.people.get_mut(pid).expect("p").death_year = Some(1200);
    }
    let mut fields = OrdMap::new();
    fields.insert("status".to_owned(), json!("active"));
    fields.insert("issuer_id".to_owned(), json!(issuer.to_string()));
    fields.insert("player_id".to_owned(), json!(q_player.to_string()));
    db.quests.insert(
        "q1".to_owned(),
        QuestRecord {
            id: "q1".to_owned(),
            fields,
        },
    );

    let rep = s11_prune(&mut db, 1240, 0, 4960, None, &PruneConfig::default());
    assert_eq!(rep.compacted_strangers, 1);
    assert_ne!(db.people.get(issuer).and_then(|p| p.compacted), Some(true));
    assert_ne!(
        db.people.get(q_player).and_then(|p| p.compacted),
        Some(true)
    );
    assert_eq!(
        db.people.get(bystander).and_then(|p| p.compacted),
        Some(true)
    );
    let _ = compact_dead_strangers(&mut db, 1240, None, 10, &OrdMap::new());
    assert_db_clean(&db);
}
