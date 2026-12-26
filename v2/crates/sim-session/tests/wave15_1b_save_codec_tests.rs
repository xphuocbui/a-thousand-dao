//! Wave 15 Sub-Lane `1B` save codec regression tests for `sim-session` (`RC1B-P1-01`,
//! `RC1B-P2-01`, `IC-W15-M2-02`, `IC-W15-M3-02`, `IC-W15-M3-03`).

use std::io::Read;

use lz4_flex::frame::FrameDecoder;
use serde::Serialize;
use serde_json::{Value, json};
use sim_api::FrontendBlock;
use sim_core::{OrdMap, PersonId, SimError};
use sim_data::PersonRecord;
use sim_session::save::{SaveMeta, TTD2_HEADER_LEN, encode_ttd2_raw};
use sim_session::save_world::WORLD_SAVE_TAG;
use sim_session::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{
    Holder, RatingBatchState, RatingPanelRecord, RatingPanelResult, SessionState, WorldDb,
};

fn sample_meta() -> SaveMeta {
    SaveMeta {
        schema_version: 1,
        year: 1205,
        season: 2,
        seed: "9001".to_owned(),
        label: "wave15_1b".to_owned(),
    }
}

fn minimal_world() -> Option<(SessionState, WorldDb)> {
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
    db.ledger.seed_balance(&Holder::Player, 100.0);
    db.ledger.begin_season(&[p1], &[]);
    let session = SessionState {
        version: 3,
        seed: "9001".to_owned(),
        rng_state: "777".to_owned(),
        rng_seed: "9001".to_owned(),
        year: 1205,
        season: 2,
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    Some((session, db))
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

fn patch_tag3_rest_splice(raw_base: &[u8], needle: &[u8], replacement: &[u8]) -> Option<Vec<u8>> {
    let mut raw = raw_base.to_vec();
    let rest_off = find_rest_len_offset(&raw)?;
    let pos = raw.windows(needle.len()).rposition(|w| w == needle)?;
    let delta = replacement.len() as isize - needle.len() as isize;
    raw.splice(pos..pos + needle.len(), replacement.iter().copied());
    let old_rest = u32::from_le_bytes([
        raw[rest_off],
        raw[rest_off + 1],
        raw[rest_off + 2],
        raw[rest_off + 3],
    ]) as isize;
    raw[rest_off..rest_off + 4].copy_from_slice(&((old_rest + delta) as u32).to_le_bytes());
    let old_blob = u32::from_be_bytes([raw[3], raw[4], raw[5], raw[6]]) as isize;
    raw[3..7].copy_from_slice(&((old_blob + delta) as u32).to_be_bytes());
    Some(raw)
}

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

#[test]
fn rc1b_p1_01_rejects_str_vs_bin_and_complex_map_keys_in_tag2_and_tag3() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (mut session, db) = minimal_world().expect("minimal world");
    session.pending_event = json!({ "aa": 1, "bb": 2 });

    // Exact MessagePack bytes for `{"aa": 1, "bb": 2}`:
    let orig_map = [0x82_u8, 0xa2, b'a', b'a', 0x01, 0xa2, b'b', b'b', 0x02];
    let cases: [(&str, Vec<u8>); 3] = [
        // {Str("aa"): 1, Bin(b"aa"): 2}
        (
            "Str then Bin dup",
            vec![0x82, 0xa2, b'a', b'a', 0x01, 0xc4, 0x02, b'a', b'a', 0x02],
        ),
        // {Bin(b"aa"): 1, Str("aa"): 2}
        (
            "Bin then Str dup",
            vec![0x82, 0xc4, 0x02, b'a', b'a', 0x01, 0xa2, b'a', b'a', 0x02],
        ),
        // {[fixint 1]: 1, [uint8 1]: 2}
        (
            "Complex array map keys",
            vec![0x82, 0x91, 0x01, 0x01, 0x91, 0xcc, 0x01, 0x02],
        ),
    ];

    // Tag-3 RestOwned tail checks.
    let valid_tag3 = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1205,
            season: 2,
            seed: 9001,
            rng_state: 777,
            frontend: &frontend,
            session: &session,
            db: &db,
        },
    )
    .expect("encode valid tag3");
    let raw_tag3 = decompress_raw(&valid_tag3).expect("decompress tag3");
    for (label, repl) in &cases {
        let patched = patch_tag3_rest_splice(&raw_tag3, &orig_map, repl).expect("splice tag3");
        let arc = encode_ttd2_raw(&meta, &patched).expect("wrap tag3");
        let err = decode_world_ttd2(&arc).expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { .. }),
            "Tag-3 {label}: expected SaveCorrupt, got {err:?}"
        );
    }

    // Tag-2 full world checks.
    let raw_tag2 = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 1205,
        season: 2,
        seed: "9001",
        rng_state: "777",
        frontend: &frontend,
        session: &session,
        db: &db,
    })
    .expect("encode tag2");
    let pos2 = raw_tag2
        .windows(orig_map.len())
        .rposition(|w| w == orig_map)
        .expect("locate map in tag2");
    for (label, repl) in &cases {
        let mut patched = raw_tag2.clone();
        patched.splice(pos2..pos2 + orig_map.len(), repl.iter().copied());
        let arc = encode_ttd2_raw(&meta, &patched).expect("wrap tag2");
        let err = decode_world_ttd2(&arc).expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { .. }),
            "Tag-2 {label}: expected SaveCorrupt, got {err:?}"
        );
    }
}

#[test]
fn rc1b_p2_01_and_ic_w15_m3_02_save_meta_parity_and_encode_ledger_parity() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (session, db) = minimal_world().expect("minimal world");
    let input = WorldSaveInput {
        year: 1205,
        season: 2,
        seed: 9001,
        rng_state: 777,
        frontend: &frontend,
        session: &session,
        db: &db,
    };

    let valid_arc = encode_world_ttd2(&meta, &input).expect("encode valid");
    let raw_tag3 = decompress_raw(&valid_arc).expect("decompress tag3");
    let raw_tag2 = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 1205,
        season: 2,
        seed: "9001",
        rng_state: "777",
        frontend: &frontend,
        session: &session,
        db: &db,
    })
    .expect("encode tag2");

    // Legacy SaveMeta with year == 0 decodes cleanly on both Tag-2 and Tag-3.
    let legacy_meta = SaveMeta {
        schema_version: 1,
        year: 0,
        season: 2,
        seed: "9001".to_owned(),
        label: "legacy".to_owned(),
    };
    for (label, raw) in [("tag3", &raw_tag3), ("tag2", &raw_tag2)] {
        let arc = encode_ttd2_raw(&legacy_meta, raw).expect("wrap legacy meta");
        let (_, loaded) = decode_world_ttd2(&arc).expect(label);
        assert_eq!(loaded.year, 1205);
    }

    // Forged SaveMeta (wrong year, wrong season, wrong seed, non-numeric seed) fails closed.
    let bad_metas = [
        SaveMeta {
            year: 1206,
            ..meta.clone()
        },
        SaveMeta {
            season: 3,
            ..meta.clone()
        },
        SaveMeta {
            seed: "9002".to_owned(),
            ..meta.clone()
        },
        SaveMeta {
            seed: "not_a_seed".to_owned(),
            ..meta.clone()
        },
    ];
    for bad in &bad_metas {
        for (label, raw) in [("tag3", &raw_tag3), ("tag2", &raw_tag2)] {
            let arc = encode_ttd2_raw(bad, raw).expect("wrap bad meta");
            assert!(
                matches!(decode_world_ttd2(&arc), Err(SimError::SaveCorrupt { .. })),
                "{label} must reject {bad:?}"
            );
        }
    }

    // Signed negative Godot 64-bit seed in SaveMeta matches unsigned u64 seed.
    let signed_u64 = 17_509_913_241_768_971_804_u64;
    let signed_meta = SaveMeta {
        schema_version: 1,
        year: 1205,
        season: 2,
        seed: "-936830831940579812".to_owned(),
        label: "signed_seed".to_owned(),
    };
    let signed_arc = encode_world_ttd2(
        &signed_meta,
        &WorldSaveInput {
            seed: signed_u64,
            ..input
        },
    )
    .expect("encode signed seed");
    let (_, loaded_signed) = decode_world_ttd2(&signed_arc).expect("decode signed seed");
    assert_eq!(loaded_signed.seed, signed_u64);

    // encode_world_ttd2 rejects ghost NPC balance (audit_ledger_parity) and player_id mismatch.
    let mut ghost_db = db.clone();
    ghost_db
        .ledger
        .seed_balance(&Holder::Npc(PersonId::from_u32(99).expect("p99")), 10.0);
    assert!(matches!(
        encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                db: &ghost_db,
                ..input
            }
        ),
        Err(SimError::SaveCorrupt { .. })
    ));

    let mut bad_player_session = session.clone();
    bad_player_session.player_id = "p2".to_owned();
    assert!(matches!(
        encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                session: &bad_player_session,
                ..input
            }
        ),
        Err(SimError::SaveCorrupt { .. })
    ));
}

#[test]
fn ic_w15_m2_02_and_ic_w15_m3_03_roundtrip_and_legacy_decode() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (mut session, db) = minimal_world().expect("minimal world");
    session.active_diagram_preset = "foreseen".to_owned();
    session.next_fight_seq = 42;
    let mut counts = OrdMap::new();
    counts.insert("2".to_owned(), 3);
    session.rating_pending = RatingBatchState {
        game_seed: "9001".to_owned(),
        season: 4822,
        budget: 1000,
        panel_budget: 400,
        waiting: 2,
        panel_fights: 8,
        pair_fights: 0,
        mirror_fights: 0,
        panels: vec![
            RatingPanelRecord {
                id: "p1".to_owned(),
                realm: 2,
                coarse: false,
                warm: true,
                start_k: 8,
                sig: "sig_nonzero".to_owned(),
                panels_before: 1,
                counts: counts.clone(),
                result: RatingPanelResult {
                    base: Some(150.5),
                    probes: vec![(2, 3, 0.5)],
                    fights: Some(3),
                },
                max_fights: 24,
            },
            RatingPanelRecord {
                id: "p2".to_owned(),
                realm: 1,
                coarse: true,
                warm: false,
                start_k: 0,
                sig: "sig_zero".to_owned(),
                panels_before: 0,
                counts,
                result: RatingPanelResult::default(),
                max_fights: 0,
            },
        ],
        pairs: Vec::new(),
        mirrors: Vec::new(),
    };

    let arc = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1205,
            season: 2,
            seed: 9001,
            rng_state: 777,
            frontend: &frontend,
            session: &session,
            db: &db,
        },
    )
    .expect("encode with IC-W15-M2-02 + IC-W15-M3-03");
    let (_, loaded) = decode_world_ttd2(&arc).expect("decode roundtrip");
    assert_eq!(loaded.session.active_diagram_preset, "foreseen");
    assert_eq!(loaded.session.next_fight_seq, 42);
    assert_eq!(loaded.session.rating_pending.panels[0].max_fights, 24);
    assert_eq!(loaded.session.rating_pending.panels[1].max_fights, 0);
    assert_eq!(loaded.session.rating_pending, session.rating_pending);

    // Patch RestOwned session array from 41 elements down to legacy 39 and 37 (must succeed),
    // and malformed 40 and 38 (must fail closed).
    let raw = decompress_raw(&arc).expect("decompress tag3");
    let rest_off = find_rest_len_offset(&raw).expect("rest_len offset");
    let rest_bytes = &raw[rest_off + 4..];
    let rest_vals: Vec<Value> = rmp_serde::from_slice(rest_bytes).expect("decode rest vec");

    let rebuild_with_session_len = |target_len: usize| -> Vec<u8> {
        let mut modified = rest_vals.clone();
        let arr = modified[5]
            .as_array_mut()
            .expect("session positional array");
        assert_eq!(arr.len(), 41);
        arr.truncate(target_len);
        let new_rest = rmp_serde::encode::to_vec(&modified).expect("re-encode rest");
        let mut out = raw[..rest_off].to_vec();
        out.extend_from_slice(&(new_rest.len() as u32).to_le_bytes());
        out.extend_from_slice(&new_rest);
        let blob_len = (out.len() - 7) as u32;
        out[3..7].copy_from_slice(&blob_len.to_be_bytes());
        encode_ttd2_raw(&meta, &out).expect("wrap ttd2")
    };

    for legacy_len in [39, 37] {
        let legacy_arc = rebuild_with_session_len(legacy_len);
        let (_, dec) = decode_world_ttd2(&legacy_arc)
            .unwrap_or_else(|e| panic!("legacy {legacy_len}-elem decode failed: {e}"));
        assert_eq!(dec.session.active_diagram_preset, "");
        assert_eq!(dec.session.next_fight_seq, 0);
    }
    for bad_len in [40, 38] {
        let bad_arc = rebuild_with_session_len(bad_len);
        assert!(
            matches!(
                decode_world_ttd2(&bad_arc),
                Err(SimError::SaveCorrupt { .. })
            ),
            "{bad_len}-elem session array must fail closed"
        );
    }
}
