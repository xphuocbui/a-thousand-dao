//! Wave 16 Sub-Lane `1B` save codec regression tests for `sim-session`.
//!
//! Covers `RC16-1B-P1-04` (out-of-range `season > 3` and `owned.{year,season}` vs
//! `owned.session.{year,season}` clock divergence), `RC16-1B-P3-03` (`encode_world_ttd2`
//! `SaveMeta` & Formula H `ledger_gap` enforcement), and `RC16-1B-P3-05`
//! (`SessionLightOwned::visit_map` pair symmetry & ghost `hook_dirty_people` rejection).

use std::io::Read;

use lz4_flex::frame::FrameDecoder;
use serde::Serialize;
use serde_json::{Value, json};
use sim_api::FrontendBlock;
use sim_core::{OrdMap, PersonId, SimError};
use sim_data::{MarketRecord, PersonRecord};
use sim_session::save::{SaveMeta, TTD2_HEADER_LEN, encode_ttd2_raw};
use sim_session::save_world::WORLD_SAVE_TAG;
use sim_session::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{Holder, SessionState, WorldDb};

#[derive(Serialize)]
struct Tag2WorldRef<'a> {
    tag: u32,
    year: i32,
    season: u32,
    seed: &'a str,
    rng_state: &'a str,
    frontend: &'a FrontendBlock,
    session: &'a SessionState,
    db: &'a WorldDb,
}

fn minimal_world(year: i32, season: u32) -> Option<(SaveMeta, SessionState, WorldDb)> {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1)?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 50.0);
    db.ledger.begin_season(&[p1], &[]);
    let meta = SaveMeta {
        schema_version: 1,
        year,
        season,
        seed: "77".to_owned(),
        label: "wave16_1b".to_owned(),
    };
    let session = SessionState {
        version: 3,
        seed: "77".to_owned(),
        rng_state: "99".to_owned(),
        rng_seed: "77".to_owned(),
        year: i64::from(year),
        season: i64::from(season),
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    Some((meta, session, db))
}

fn decompress_raw(archive: &[u8]) -> std::io::Result<Vec<u8>> {
    let meta_len = u32::from_le_bytes([archive[6], archive[7], archive[8], archive[9]]) as usize;
    let mut raw = Vec::new();
    FrameDecoder::new(&archive[TTD2_HEADER_LEN + meta_len..]).read_to_end(&mut raw)?;
    Ok(raw)
}

fn find_rest_len_offset(raw_tag3: &[u8]) -> Option<usize> {
    for off in 7..raw_tag3.len().saturating_sub(4) {
        let len = u32::from_le_bytes([
            raw_tag3[off],
            raw_tag3[off + 1],
            raw_tag3[off + 2],
            raw_tag3[off + 3],
        ]) as usize;
        if off + 4 + len == raw_tag3.len()
            && matches!(raw_tag3.get(off + 4), Some(0x90..=0x9f | 0xdc))
        {
            return Some(off);
        }
    }
    None
}

fn patch_tag3_rest_clock_and_session(
    base_archive: &[u8],
    new_meta: &SaveMeta,
    new_year: i32,
    new_season: u32,
    new_session_year: i64,
    new_session_season: i64,
) -> Result<Vec<u8>, String> {
    let raw = decompress_raw(base_archive).map_err(|e| format!("decompress: {e}"))?;
    let rest_off = find_rest_len_offset(&raw).ok_or_else(|| "rest_len offset".to_owned())?;
    let mut rest_vals: Vec<Value> =
        rmp_serde::from_slice(&raw[rest_off + 4..]).map_err(|e| format!("decode rest: {e}"))?;
    rest_vals[0] = json!(new_year);
    rest_vals[1] = json!(new_season);
    let sess = rest_vals[5]
        .as_array_mut()
        .ok_or_else(|| "session array".to_owned())?;
    sess[4] = json!(new_session_year);
    sess[5] = json!(new_session_season);
    let new_rest =
        rmp_serde::encode::to_vec(&rest_vals).map_err(|e| format!("encode rest: {e}"))?;
    let mut out = raw[..rest_off].to_vec();
    out.extend_from_slice(&(new_rest.len() as u32).to_le_bytes());
    out.extend_from_slice(&new_rest);
    let blob_len = (out.len() - 7) as u32;
    out[3..7].copy_from_slice(&blob_len.to_be_bytes());
    encode_ttd2_raw(new_meta, &out).map_err(|e| format!("wrap patched tag3: {e}"))
}

#[test]
fn rc16_1b_p1_04_encode_and_decode_reject_season_gt_3_and_clock_divergence() {
    let frontend = FrontendBlock::default();

    // Valid matching (year=200, season=0..=3) round-trips cleanly.
    for season in 0..=3_u32 {
        let (meta, session, db) = minimal_world(200, season).expect("minimal_world");
        let input = WorldSaveInput {
            year: 200,
            season,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session,
            db: &db,
        };
        let arc = encode_world_ttd2(&meta, &input).expect("valid season encodes");
        let (_, loaded) = decode_world_ttd2(&arc).expect("valid season decodes");
        assert_eq!(loaded.year, 200);
        assert_eq!(loaded.season, season);
        assert_eq!(loaded.session.year, 200);
        assert_eq!(loaded.session.season, i64::from(season));
    }

    let (base_meta, base_session, base_db) = minimal_world(200, 2).expect("minimal_world");
    let base_arc = encode_world_ttd2(
        &base_meta,
        &WorldSaveInput {
            year: 200,
            season: 2,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &base_session,
            db: &base_db,
        },
    )
    .expect("encode base");

    // (a) Out-of-range seasons 4 and 99 rejected on encode, Tag-3 decode, and Tag-2 decode.
    for bad_season in [4_u32, 99_u32] {
        let (bad_meta, bad_session, bad_db) =
            minimal_world(200, bad_season).expect("minimal_world");
        let bad_input = WorldSaveInput {
            year: 200,
            season: bad_season,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &bad_session,
            db: &bad_db,
        };
        assert!(matches!(
            encode_world_ttd2(&bad_meta, &bad_input),
            Err(SimError::SaveCorrupt { .. })
        ));
        let tag3_bad = patch_tag3_rest_clock_and_session(
            &base_arc,
            &bad_meta,
            200,
            bad_season,
            200,
            i64::from(bad_season),
        )
        .expect("patch tag3");
        assert!(matches!(
            decode_world_ttd2(&tag3_bad),
            Err(SimError::SaveCorrupt { .. })
        ));
        let raw_tag2 = rmp_serde::encode::to_vec(&Tag2WorldRef {
            tag: WORLD_SAVE_TAG,
            year: 200,
            season: bad_season,
            seed: "77",
            rng_state: "99",
            frontend: &frontend,
            session: &bad_session,
            db: &bad_db,
        })
        .expect("tag2");
        let tag2_bad = encode_ttd2_raw(&bad_meta, &raw_tag2).expect("wrap tag2");
        assert!(matches!(
            decode_world_ttd2(&tag2_bad),
            Err(SimError::SaveCorrupt { .. })
        ));
    }

    // (b) Negative session.season = -1 rejected on encode, Tag-3 decode, and Tag-2 decode.
    let mut neg_session = base_session.clone();
    neg_session.season = -1;
    assert!(matches!(
        encode_world_ttd2(
            &base_meta,
            &WorldSaveInput {
                year: 200,
                season: 2,
                seed: 77,
                rng_state: 99,
                frontend: &frontend,
                session: &neg_session,
                db: &base_db,
            },
        ),
        Err(SimError::SaveCorrupt { .. })
    ));
    let tag3_neg =
        patch_tag3_rest_clock_and_session(&base_arc, &base_meta, 200, 2, 200, -1).expect("patch");
    assert!(matches!(
        decode_world_ttd2(&tag3_neg),
        Err(SimError::SaveCorrupt { .. })
    ));
    let raw_tag2_neg = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 200,
        season: 2,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &neg_session,
        db: &base_db,
    })
    .expect("tag2 neg");
    let tag2_neg = encode_ttd2_raw(&base_meta, &raw_tag2_neg).expect("wrap tag2 neg");
    assert!(matches!(
        decode_world_ttd2(&tag2_neg),
        Err(SimError::SaveCorrupt { .. })
    ));

    // (c) Split-brain clocks owned(200, 2) vs session(150, 0) rejected on encode & both decodes.
    let mut split_session = base_session.clone();
    split_session.year = 150;
    split_session.season = 0;
    assert!(matches!(
        encode_world_ttd2(
            &base_meta,
            &WorldSaveInput {
                year: 200,
                season: 2,
                seed: 77,
                rng_state: 99,
                frontend: &frontend,
                session: &split_session,
                db: &base_db,
            },
        ),
        Err(SimError::SaveCorrupt { .. })
    ));
    let tag3_split =
        patch_tag3_rest_clock_and_session(&base_arc, &base_meta, 200, 2, 150, 0).expect("patch");
    assert!(matches!(
        decode_world_ttd2(&tag3_split),
        Err(SimError::SaveCorrupt { .. })
    ));
    let raw_tag2_split = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 200,
        season: 2,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &split_session,
        db: &base_db,
    })
    .expect("tag2 split");
    let tag2_split = encode_ttd2_raw(&base_meta, &raw_tag2_split).expect("wrap tag2 split");
    assert!(matches!(
        decode_world_ttd2(&tag2_split),
        Err(SimError::SaveCorrupt { .. })
    ));
}

#[test]
fn rc16_1b_p3_03_encode_world_ttd2_rejects_mismatched_meta_and_nonzero_ledger_gap() {
    let frontend = FrontendBlock::default();
    let (meta, session, mut db) = minimal_world(1200, 1).expect("minimal_world");
    let input = WorldSaveInput {
        year: 1200,
        season: 1,
        seed: 77,
        rng_state: 99,
        frontend: &frontend,
        session: &session,
        db: &db,
    };

    // Forged SaveMeta rejected directly at encode time.
    for bad_meta in [
        SaveMeta {
            year: 1201,
            ..meta.clone()
        },
        SaveMeta {
            season: 2,
            ..meta.clone()
        },
        SaveMeta {
            seed: "88".to_owned(),
            ..meta.clone()
        },
    ] {
        assert!(matches!(
            encode_world_ttd2(&bad_meta, &input),
            Err(SimError::SaveCorrupt { .. })
        ));
    }

    // Non-zero Formula H ledger_gap rejected directly at encode time.
    let p2 = PersonId::from_u32(2).expect("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p2), 25.0);
    assert!(db.ledger_gap().abs() >= 1e-5);
    assert!(matches!(
        encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                year: 1200,
                season: 1,
                seed: 77,
                rng_state: 99,
                frontend: &frontend,
                session: &session,
                db: &db,
            },
        ),
        Err(SimError::SaveCorrupt { .. })
    ));
}

#[test]
fn rc16_1b_p3_05_visit_map_symmetric_pair_checks_and_ghost_hook_dirty_rejected() {
    let frontend = FrontendBlock::default();
    let (meta, session, db) = minimal_world(1200, 3).expect("minimal_world");
    let valid_arc = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session,
            db: &db,
        },
    )
    .expect("encode valid");

    let build_map_session_archive = |drop_keys: &[&str]| -> Vec<u8> {
        let mut smap = serde_json::to_value(&session).expect("session val");
        let obj = smap.as_object_mut().expect("session map");
        obj.remove("knowledge");
        obj.remove("rating_pending");
        obj.remove("rating_current");
        for &k in drop_keys {
            obj.remove(k);
        }
        let rest: Vec<Value> = vec![
            json!(1200),
            json!(3),
            json!("77"),
            json!("99"),
            serde_json::to_value(&frontend).expect("fe"),
            smap,
            json!([1, []]),
            json!([1, []]),
            json!([1, []]),
            json!({}),
            json!({}),
            serde_json::to_value(&db.ledger).expect("ledger"),
            serde_json::to_value(&db.event_store).expect("es"),
            json!({}),
            json!({}),
            json!({}),
            json!({}),
            json!({}),
        ];
        let rest_bytes = rmp_serde::encode::to_vec_named(&rest).expect("encode named rest");
        let mut raw = decompress_raw(&valid_arc).expect("decompress");
        let rest_off = find_rest_len_offset(&raw).expect("rest_len offset");
        raw.truncate(rest_off);
        raw.extend_from_slice(&(rest_bytes.len() as u32).to_le_bytes());
        raw.extend_from_slice(&rest_bytes);
        let blob_len = (raw.len() - 7) as u32;
        raw[3..7].copy_from_slice(&blob_len.to_be_bytes());
        encode_ttd2_raw(&meta, &raw).expect("wrap map session")
    };

    // Asymmetric active_diagram_preset / next_fight_seq rejected; both absent accepted.
    for drop_keys in [&["next_fight_seq"][..], &["active_diagram_preset"][..]] {
        let bad_arc = build_map_session_archive(drop_keys);
        assert!(
            matches!(
                decode_world_ttd2(&bad_arc),
                Err(SimError::SaveCorrupt { .. })
            ),
            "dropping {drop_keys:?} must fail closed"
        );
    }
    let both_absent_arc = build_map_session_archive(&["active_diagram_preset", "next_fight_seq"]);
    let (_, decoded_absent) = decode_world_ttd2(&both_absent_arc).expect("both absent decodes");
    assert_eq!(decoded_absent.session.active_diagram_preset, "");
    assert_eq!(decoded_absent.session.next_fight_seq, 0);

    // Ghost PersonId in hook_dirty_people rejected on both Tag-3 and Tag-2 decode.
    let mut db_ghost = db.clone();
    let ghost = PersonId::from_u32(99).expect("p99");
    db_ghost.mark_hook_dirty(ghost);
    let raw_tag2_ghost = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 1200,
        season: 3,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &session,
        db: &db_ghost,
    })
    .expect("tag2 ghost");
    let tag2_ghost_arc = encode_ttd2_raw(&meta, &raw_tag2_ghost).expect("wrap tag2 ghost");
    assert!(matches!(
        decode_world_ttd2(&tag2_ghost_arc),
        Err(SimError::SaveCorrupt { .. })
    ));

    let tag3_ghost_arc = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session,
            db: &db_ghost,
        },
    )
    .expect("encode with ghost dirty");
    assert!(matches!(
        decode_world_ttd2(&tag3_ghost_arc),
        Err(SimError::SaveCorrupt { .. })
    ));

    // Empty market key "mk:" rejected on Tag-3 decode.
    let mut db_mk = db;
    db_mk.markets.insert(
        "mk:".to_owned(),
        MarketRecord {
            id: "mk:".to_owned(),
            fields: OrdMap::new(),
        },
    );
    let tag3_mk_arc = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session,
            db: &db_mk,
        },
    )
    .expect("encode mk:");
    assert!(matches!(
        decode_world_ttd2(&tag3_mk_arc),
        Err(SimError::SaveCorrupt { .. })
    ));
}
