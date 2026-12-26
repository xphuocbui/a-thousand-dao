//! Wave 14 Sub-Lane `1B` save codec regression tests for `sim-session`.
//!
//! Covers `RC1B-P1-01` (spoofed Tag-3 inside Tag-2), `RC1B-P2-01` (encode-side
//! `MoneyLedger` finiteness & escrow checks), `RC1B-P2-05` (duplicate map keys,
//! non-finite `f32`/`f64` inside `Value`, duplicate `dirty` IDs, 1-byte `[0]`/`[1]`
//! `tree_nodes`, `SessionLightOwned::visit_map` duplicate/one-sided mirror),
//! `RC1B-P3-02` (embedded `fields["id"]` / `world.*["id"]` parity), and
//! `IC-W14-M1-03` (`SessionState.rating_pending` + `actor_claims` lossless roundtrip).

use std::io::Read;

use lz4_flex::frame::FrameDecoder;
use serde::Serialize;
use serde_json::{Value, json};
use sim_api::FrontendBlock;
use sim_core::{OrdMap, PersonId, SimError};
use sim_data::{MarketRecord, PersonRecord};
use sim_session::save::{SaveMeta, TTD2_HEADER_LEN, encode_ttd2_raw};
use sim_session::save_world::{WORLD_SAVE_TAG, WORLD_SAVE_TAG_SPARSE};
use sim_session::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{
    Holder, MarketKey, RatingBatchState, RatingPanelRecord, RatingPanelResult, SessionState,
    WorldDb,
};

fn sample_meta() -> SaveMeta {
    SaveMeta {
        schema_version: 1,
        year: 1200,
        season: 3,
        seed: "77".to_owned(),
        label: "wave14_codec".to_owned(),
    }
}

fn minimal_valid_world() -> Option<(SessionState, WorldDb)> {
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
    db.ledger.seed_balance(&Holder::Player, 42.0);
    db.ledger.begin_season(&[p1], &[]);
    let session = SessionState {
        version: 3,
        seed: "77".to_owned(),
        rng_state: "99".to_owned(),
        rng_seed: "77".to_owned(),
        year: 1200,
        season: 3,
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    Some((session, db))
}

fn decompress_ttd2_raw(archive: &[u8]) -> std::io::Result<Vec<u8>> {
    let meta_len = u32::from_le_bytes([archive[6], archive[7], archive[8], archive[9]]) as usize;
    let mut raw = Vec::new();
    FrameDecoder::new(&archive[TTD2_HEADER_LEN + meta_len..]).read_to_end(&mut raw)?;
    Ok(raw)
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
fn decode_world_ttd2_rejects_tag2_payload_spoofing_sparse_tag3_with_nan() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (session, mut db_nan) = minimal_valid_world().expect("world");
    let p1 = PersonId::from_u32(1).expect("p1");
    if let Some(p) = db_nan.people.get_mut(p1) {
        p.age = f64::NAN;
    }

    // (a) Tag-2 positional rmp-serde carrying spoofed tag == 3 and NaN person.age.
    let raw_spoof_nan = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG_SPARSE,
        year: 1200,
        season: 3,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &session,
        db: &db_nan,
    })
    .expect("encode spoofed tag2");
    assert_eq!(raw_spoof_nan[0], 0x98);
    let arc_nan = encode_ttd2_raw(&meta, &raw_spoof_nan).expect("wrap ttd2");
    assert!(
        matches!(
            decode_world_ttd2(&arc_nan),
            Err(SimError::SaveCorrupt { .. })
        ),
        "spoofed tag-3 in tag-2 with NaN must fail closed"
    );

    // (b) Even with 100% finite fields, Tag-2 carrying spoofed tag == 3 must be rejected.
    let (session_ok, db_ok) = minimal_valid_world().expect("world");
    let raw_spoof_finite = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG_SPARSE,
        year: 1200,
        season: 3,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &session_ok,
        db: &db_ok,
    })
    .expect("encode finite spoofed tag2");
    let arc_finite = encode_ttd2_raw(&meta, &raw_spoof_finite).expect("wrap finite ttd2");
    let err = decode_world_ttd2(&arc_finite).expect_err("finite spoofed tag==3 must fail");
    assert!(matches!(err, SimError::SaveCorrupt { .. }), "{err:?}");
}

#[test]
fn encode_world_ttd2_rejects_corrupt_ledger_and_broken_escrow() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();

    // Non-finite pool_reserve_floor rejected at encode time.
    let (session, mut db_floor) = minimal_valid_world().expect("world");
    db_floor
        .ledger
        .set_pool_reserve_floor(MarketKey("s1".to_owned()), f64::NAN);
    assert!(matches!(
        encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                year: 1200,
                season: 3,
                seed: 77,
                rng_state: 99,
                frontend: &frontend,
                session: &session,
                db: &db_floor,
            },
        ),
        Err(SimError::SaveCorrupt { .. })
    ));

    // Empty MarketKey in pool_balances rejected at encode time.
    let (session2, mut db_empty) = minimal_valid_world().expect("world");
    db_empty
        .ledger
        .seed_balance(&Holder::Pool(MarketKey(String::new())), 10.0);
    assert!(matches!(
        encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                year: 1200,
                season: 3,
                seed: 77,
                rng_state: 99,
                frontend: &frontend,
                session: &session2,
                db: &db_empty,
            },
        ),
        Err(SimError::SaveCorrupt { .. })
    ));
}

#[test]
fn strict_msgpack_rejects_non_finite_value_floats_and_duplicate_map_keys() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (mut session, db) = minimal_valid_world().expect("world");

    // Marker float inside session.pending_event (a serde_json::Value field).
    let sentinel: f64 = 12_345.625;
    session.pending_event = json!({ "score": sentinel });
    let mut needle = [0_u8; 9];
    needle[0] = 0xcb;
    needle[1..9].copy_from_slice(&sentinel.to_be_bytes());

    // (a) Tag-3 RestOwned tail: patch f64 sentinel to NaN -> must fail SaveCorrupt (NOT Value::Null).
    let valid_tag3 = encode_world_ttd2(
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
    .expect("encode valid tag3");
    let mut raw_tag3 = decompress_ttd2_raw(&valid_tag3).expect("decompress");
    let pos3 = raw_tag3
        .windows(9)
        .rposition(|w| w == needle)
        .expect("locate sentinel in tag3 rest");
    raw_tag3[pos3 + 1..pos3 + 9].copy_from_slice(&f64::NAN.to_be_bytes());
    let bad_tag3_val_nan = encode_ttd2_raw(&meta, &raw_tag3).expect("wrap tag3 nan val");
    assert!(
        matches!(
            decode_world_ttd2(&bad_tag3_val_nan),
            Err(SimError::SaveCorrupt { .. })
        ),
        "Tag-3 RestOwned Value f64::NAN must fail closed instead of becoming Null"
    );

    // (b) Tag-2 payload: patch f64 sentinel to +Inf -> must fail SaveCorrupt.
    let mut raw_tag2 = rmp_serde::encode::to_vec(&Tag2WorldRef {
        tag: WORLD_SAVE_TAG,
        year: 1200,
        season: 3,
        seed: "77",
        rng_state: "99",
        frontend: &frontend,
        session: &session,
        db: &db,
    })
    .expect("encode tag2");
    let pos2 = raw_tag2
        .windows(9)
        .position(|w| w == needle)
        .expect("locate sentinel in tag2");
    raw_tag2[pos2 + 1..pos2 + 9].copy_from_slice(&f64::INFINITY.to_be_bytes());
    let bad_tag2_val_inf = encode_ttd2_raw(&meta, &raw_tag2).expect("wrap tag2 inf val");
    assert!(
        matches!(
            decode_world_ttd2(&bad_tag2_val_inf),
            Err(SimError::SaveCorrupt { .. })
        ),
        "Tag-2 Value f64::INFINITY must fail closed"
    );

    // (c) Duplicate map key inside Tag-3 RestOwned (`session.pending_event` map {"aa": 1, "bb": 2}
    //     patched to {"aa": 1, "aa": 2}, AND mixed fixstr "aa" + str8 "aa").
    let (mut session_dup, db_dup) = minimal_valid_world().expect("world");
    session_dup.pending_event = json!({ "aa": 1, "bb": 2 });
    let arc_dup_base = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session_dup,
            db: &db_dup,
        },
    )
    .expect("encode dup base");
    let mut raw_dup = decompress_ttd2_raw(&arc_dup_base).expect("decompress");
    // Pattern: fixmap(2)=0x82, fixstr(2) "aa"=0xa2 b"aa", posint 1=0x01, fixstr(2) "bb"=0xa2 b"bb", posint 2=0x02
    let pat = [0x82_u8, 0xa2, b'a', b'a', 0x01, 0xa2, b'b', b'b', 0x02];
    let pat_pos = raw_dup
        .windows(pat.len())
        .rposition(|w| w == pat)
        .expect("locate pending_event map in rest");
    raw_dup[pat_pos + 6] = b'a';
    raw_dup[pat_pos + 7] = b'a';
    let arc_dup_same = encode_ttd2_raw(&meta, &raw_dup).expect("wrap dup key");
    assert!(
        matches!(
            decode_world_ttd2(&arc_dup_same),
            Err(SimError::SaveCorrupt { .. })
        ),
        "duplicate map key in Tag-3 RestOwned must be rejected"
    );

    // Mixed wire width: replace second `fixstr(2) "aa"` (3 bytes) with `str8(2) "aa"` (4 bytes),
    // updating both the outer tag-3 bin32 length and the inner rest_len (le32).
    let mut raw_mixed = decompress_ttd2_raw(&arc_dup_base).expect("decompress");
    let mpos = raw_mixed
        .windows(pat.len())
        .rposition(|w| w == pat)
        .expect("locate pending_event map");
    let orig_rest_len_offset = find_rest_len_offset(&raw_mixed).expect("rest_len offset");
    raw_mixed.splice(mpos + 5..mpos + 8, [0xd9_u8, 0x02, b'a', b'a']);
    // Adjust inner rest_len (+1) and outer tag-3 bin32 length (+1).
    let old_rest_len = u32::from_le_bytes([
        raw_mixed[orig_rest_len_offset],
        raw_mixed[orig_rest_len_offset + 1],
        raw_mixed[orig_rest_len_offset + 2],
        raw_mixed[orig_rest_len_offset + 3],
    ]);
    raw_mixed[orig_rest_len_offset..orig_rest_len_offset + 4]
        .copy_from_slice(&(old_rest_len + 1).to_le_bytes());
    let old_blob_len = u32::from_be_bytes([raw_mixed[3], raw_mixed[4], raw_mixed[5], raw_mixed[6]]);
    raw_mixed[3..7].copy_from_slice(&(old_blob_len + 1).to_be_bytes());
    let arc_mixed = encode_ttd2_raw(&meta, &raw_mixed).expect("wrap mixed-width dup");
    assert!(
        matches!(
            decode_world_ttd2(&arc_mixed),
            Err(SimError::SaveCorrupt { .. })
        ),
        "mixed fixstr/str8 duplicate map key must be rejected"
    );
}

fn find_rest_len_offset(raw_tag3: &[u8]) -> Option<usize> {
    // In a valid tag-3 raw payload `[0x92, 0x03, 0xc6, blob_len_be(4), ...blob...]`,
    // `rest_slice` is at the very end, preceded by 4-byte LE `rest_len`.
    // Find the unique offset where `offset + 4 + le_u32(offset) == raw_tag3.len()`
    // and the first byte of `rest_slice` is a msgpack fixarray/array16 (`0x90..=0x9f` or `0xdc`).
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

#[test]
fn tag3_rejects_duplicate_dirty_ids_and_non_canonical_1byte_tree_nodes() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (session, mut db) = minimal_valid_world().expect("world");
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            tree_nodes: vec![101],
            ..PersonRecord::default()
        },
    );
    db.mark_hook_dirty(p1);
    db.mark_hook_dirty(p2);

    let arc = encode_world_ttd2(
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
    .expect("encode with dirty + tree_nodes");
    let raw = decompress_ttd2_raw(&arc).expect("decompress");
    let rest_off = find_rest_len_offset(&raw).expect("rest_len offset");

    // (a) Duplicate dirty PersonId: immediately before `rest_off`, dirty list is `[len=2, id=1, id=2]`.
    assert_eq!(&raw[rest_off - 3..rest_off], &[2, 1, 2]);
    let mut dup_dirty = raw.clone();
    dup_dirty[rest_off - 1] = 1; // `[len=2, id=1, id=1]`
    let arc_dup_dirty = encode_ttd2_raw(&meta, &dup_dirty).expect("wrap dup dirty");
    assert!(
        matches!(
            decode_world_ttd2(&arc_dup_dirty),
            Err(SimError::SaveCorrupt { .. })
        ),
        "duplicate dirty person id must fail closed"
    );

    // (b) Non-canonical 1-byte `[0]` and `[1]` tree_nodes blob (`IC-W14-M1-INT-01`).
    // Field 131 (`tree_nodes`) for `[101]` encodes as `[131, len=3, tag=0, 101_u16_le = 0x65, 0x00]`.
    let tree_pat = [131_u8, 3, 0, 101, 0];
    let tpos = raw
        .windows(tree_pat.len())
        .position(|w| w == tree_pat)
        .expect("locate tree_nodes field");
    for tag_byte in [0_u8, 1_u8] {
        let mut bad_tree = raw.clone();
        bad_tree.splice(tpos..tpos + tree_pat.len(), [131_u8, 1, tag_byte]);
        let old_blob_len = u32::from_be_bytes([bad_tree[3], bad_tree[4], bad_tree[5], bad_tree[6]]);
        bad_tree[3..7].copy_from_slice(&(old_blob_len - 2).to_be_bytes());
        let arc_bad_tree = encode_ttd2_raw(&meta, &bad_tree).expect("wrap 1-byte tree_nodes");
        assert!(
            matches!(
                decode_world_ttd2(&arc_bad_tree),
                Err(SimError::SaveCorrupt { .. })
            ),
            "1-byte tree_nodes [{tag_byte}] must fail closed"
        );
    }
}

#[test]
fn tag3_roundtrip_preserves_rating_pending_and_actor_claims_losslessly() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (mut session, mut db) = minimal_valid_world().expect("world");

    let mut counts = OrdMap::new();
    counts.insert("3".to_owned(), 4);
    session.rating_pending = RatingBatchState {
        game_seed: "77".to_owned(),
        season: 4803,
        budget: 60_000,
        panel_budget: 24_000,
        waiting: 12,
        panel_fights: 8,
        pair_fights: 2,
        mirror_fights: 1,
        panels: vec![RatingPanelRecord {
            id: "p1".to_owned(),
            realm: 2,
            coarse: false,
            warm: true,
            start_k: 4,
            sig: "sig_abc".to_owned(),
            panels_before: 1,
            counts,
            result: RatingPanelResult {
                base: Some(142.75),
                probes: vec![(3, 4, 0.75)],
                fights: Some(4),
            },
            max_fights: 0,
        }],
        pairs: vec![(
            "p1".to_owned(),
            "p2".to_owned(),
            1,
            "duel".to_owned(),
            0.625,
            "9001".to_owned(),
        )],
        mirrors: vec![json!({"id": "p1", "delta": 1.5})],
    };

    let mut arcs = OrdMap::new();
    arcs.insert("id".to_owned(), json!("w_npc_arcs"));
    arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p1": { "owner": "arc", "ref_id": "arc_1", "until_season": 4815 }
        }),
    );
    db.world.w_npc_arcs = Some(arcs);

    let archive = encode_world_ttd2(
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
    .expect("encode rating_pending + actor_claims");

    let (_m, loaded) = decode_world_ttd2(&archive).expect("decode rating_pending + actor_claims");
    assert_eq!(loaded.session.rating_pending, session.rating_pending);
    assert_eq!(
        loaded
            .db
            .world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims")),
        db.world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
    );
}

#[test]
fn decode_world_ttd2_rejects_embedded_market_and_world_id_mismatch() {
    let meta = sample_meta();
    let frontend = FrontendBlock::default();
    let (session, mut db) = minimal_valid_world().expect("world");

    let mut bad_fields = OrdMap::new();
    bad_fields.insert("id".to_owned(), json!("mk:wrong"));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: bad_fields,
        },
    );
    let arc_mkt = encode_world_ttd2(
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
    .expect("encode tampered market");
    assert!(matches!(
        decode_world_ttd2(&arc_mkt),
        Err(SimError::SaveCorrupt { .. })
    ));

    let (session2, mut db2) = minimal_valid_world().expect("world");
    let mut bad_clock = OrdMap::new();
    bad_clock.insert("id".to_owned(), json!("w_other"));
    db2.world.w_clock = Some(bad_clock);
    let arc_clk = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session2,
            db: &db2,
        },
    )
    .expect("encode tampered clock");
    assert!(matches!(
        decode_world_ttd2(&arc_clk),
        Err(SimError::SaveCorrupt { .. })
    ));

    // Also test SessionLightOwned::visit_map rejects one-sided rating_mirror_* and duplicate fields
    // via a map-encoded Tag-3 RestOwned session object.
    let (session3, db3) = minimal_valid_world().expect("world");
    let mut session_map = serde_json::to_value(&session3).expect("session value");
    let sobj = session_map.as_object_mut().expect("session obj");
    sobj.remove("knowledge");
    sobj.remove("rating_pending");
    sobj.remove("rating_current");
    sobj.remove("rating_mirror_current"); // one-sided: rating_mirror_pending present, current absent!
    let mut bad_rest: Vec<Value> = vec![
        json!(1200),
        json!(3),
        json!("77"),
        json!("99"),
        serde_json::to_value(&frontend).expect("fe"),
        session_map,
        json!([1, []]),
        json!([1, []]),
        json!([1, []]),
        json!({}),
        json!({}),
        serde_json::to_value(&db3.ledger).expect("ledger"),
        serde_json::to_value(&db3.event_store).expect("es"),
        json!({}),
        json!({}),
        json!({}),
        json!({}),
        json!({}),
    ];
    let bad_rest_bytes = rmp_serde::encode::to_vec_named(&bad_rest).expect("encode bad rest");
    let valid_arc = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: 1200,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session3,
            db: &db3,
        },
    )
    .expect("encode valid base");
    let mut raw3 = decompress_ttd2_raw(&valid_arc).expect("decompress");
    let rest_off = find_rest_len_offset(&raw3).expect("rest_len offset");
    raw3.truncate(rest_off);
    raw3.extend_from_slice(&(bad_rest_bytes.len() as u32).to_le_bytes());
    raw3.extend_from_slice(&bad_rest_bytes);
    let new_blob_len = (raw3.len() - 7) as u32;
    raw3[3..7].copy_from_slice(&new_blob_len.to_be_bytes());
    let arc_one_sided = encode_ttd2_raw(&meta, &raw3).expect("wrap one-sided mirror");
    assert!(
        matches!(
            decode_world_ttd2(&arc_one_sided),
            Err(SimError::SaveCorrupt { .. })
        ),
        "one-sided rating_mirror_pending in map-encoded SessionLightOwned must be rejected"
    );
    let _ = &mut bad_rest;
}
