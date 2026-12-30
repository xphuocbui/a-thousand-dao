//! Adversarial `TTD2` fuzz payloads, 200-chain Formula H conservation test, and real-`GameData`
//! `proptest!` property checks over multi-season world ticks & `TTD2` roundtrips.

use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use lz4_flex::frame::{BlockSize, FrameDecoder, FrameEncoder, FrameInfo};
use proptest::prelude::*;
use sha2::{Digest, Sha256};
use sim_api::FrontendBlock;
use sim_core::{GodotPcg32, OrdMap};
use sim_data::{FsAssetSource, GameData};
use sim_session::save::{
    MAX_TTD2_FILE_BYTES, MAX_TTD2_RAW_BYTES, SaveMeta, SavePayload, TTD2_FORMAT_VERSION,
    TTD2_HEADER_LEN, TTD2_MAGIC, decode_ttd2, encode_ttd2, encode_ttd2_raw,
};
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_session::{SimHost, WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{Holder, MoneyCause};

fn load_gd() -> Result<Arc<GameData>, String> {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let data_dir = manifest.join("../../../assets/data");
    GameData::load(&FsAssetSource::new(data_dir, None))
        .map(Arc::new)
        .map_err(|e| format!("load GameData: {e}"))
}

fn valid_sample_meta() -> SaveMeta {
    SaveMeta {
        schema_version: 1,
        year: 1200,
        season: 1,
        seed: "42".to_owned(),
        label: "Adversarial".to_owned(),
    }
}

fn valid_sample_payload() -> SavePayload {
    SavePayload {
        season: 1,
        seed: "42".to_owned(),
        rng_state: "12345".to_owned(),
        def_strings: vec!["s1".to_owned()],
        frontend: FrontendBlock::default(),
    }
}

fn build_raw_archive(
    meta: &SaveMeta,
    raw_len_override: u32,
    compressed: &[u8],
) -> Result<Vec<u8>, String> {
    let meta_json = serde_json::to_vec(meta).map_err(|e| format!("meta json: {e}"))?;
    let digest = Sha256::digest(compressed);
    let mut out = Vec::with_capacity(TTD2_HEADER_LEN + meta_json.len() + compressed.len());
    out.extend_from_slice(TTD2_MAGIC);
    out.extend_from_slice(&TTD2_FORMAT_VERSION.to_le_bytes());
    out.extend_from_slice(&(meta_json.len() as u32).to_le_bytes());
    out.extend_from_slice(&raw_len_override.to_le_bytes());
    out.extend_from_slice(&digest);
    out.extend_from_slice(&meta_json);
    out.extend_from_slice(compressed);
    Ok(out)
}

fn shared_live_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(load_gd).clone()
}

#[test]
fn conservation_fuzz_200_random_multi_season_chains() {
    let empty_gd = Arc::new(GameData::empty());
    let live_gd = shared_live_gd().expect("load live GameData");

    for chain in 0..200_u64 {
        let mut fuzz_rng = GodotPcg32::from_seed(0xC05E_F022_u64 ^ chain.wrapping_mul(1_337));
        let seed = (u64::from(fuzz_rng.next_u32()) << 32) | u64::from(fuzz_rng.next_u32());
        let use_live = chain < 6;
        let gd = if use_live {
            Arc::clone(&live_gd)
        } else {
            Arc::clone(&empty_gd)
        };
        let observer_start = use_live || fuzz_rng.next_u32().is_multiple_of(2);
        let opts = WorldGenOptions {
            observer_start,
            ..WorldGenOptions::default()
        };
        let (session, db) = generate_world(&gd, seed, &opts).expect("generate_world");
        let mut host = SimHost::new(seed);
        host.attach_game_data(gd);
        let rs = session.rng_state.parse::<u64>().unwrap_or(seed);
        host.install_world_state(WORLD_START_YEAR, 0, seed, rs, db, observer_start);

        let steps = if use_live {
            2
        } else {
            2 + (fuzz_rng.next_u32() % 5) as usize
        };
        for s in 0..steps {
            // Randomly inject valid ledger transfers among living holders between ticks.
            let living: Vec<_> = host.db().living().iter().copied().take(8).collect();
            if living.len() >= 2 {
                let a = living[(fuzz_rng.next_u32() as usize) % living.len()];
                let b = living[(fuzz_rng.next_u32() as usize) % living.len()];
                if a != b {
                    let bal = host.db().ledger.balance(&Holder::Npc(a));
                    if bal > 1.0 {
                        let amt = (bal * 0.1).min(50.0);
                        let _ = host.db_mut().ledger.transfer(
                            &Holder::Npc(a),
                            &Holder::Npc(b),
                            amt,
                            &MoneyCause::Moved("fuzz".to_owned()),
                        );
                    }
                }
            }
            let mode = match fuzz_rng.next_u32() % 3 {
                0 => "cultivate",
                1 => "closed_door",
                _ => "observer",
            };
            let out = host.step_with_observer(observer_start || mode == "observer", mode, None);
            assert!(
                out.money_gap.abs() < 1e-5,
                "chain {chain} step {s} gap={}",
                out.money_gap
            );
            host.db()
                .audit()
                .unwrap_or_else(|e| panic!("chain {chain} step {s} audit failed: {e}"));
        }

        // Roundtrip one chain in 20 through TTD2.
        if chain % 20 == 0 {
            let meta = SaveMeta {
                schema_version: 1,
                year: host.year(),
                season: host.season(),
                seed: seed.to_string(),
                label: format!("fuzz_{chain}"),
            };
            let fe = FrontendBlock::default();
            let input = WorldSaveInput {
                year: host.year(),
                season: host.season(),
                seed,
                rng_state: host.rng_state(),
                frontend: &fe,
                session: host.session(),
                db: host.db(),
            };
            let arc = encode_world_ttd2(&meta, &input).expect("encode fuzz ttd2");
            let (_m, loaded) = decode_world_ttd2(&arc).expect("decode fuzz ttd2");
            loaded.db.audit().expect("loaded fuzz audit");
            assert!(loaded.db.ledger_gap().abs() < 1e-5);
        }
    }
}

#[test]
fn adversarial_ttd2_10_payloads_rejected_cleanly_without_panics() {
    let meta = valid_sample_meta();
    let payload = valid_sample_payload();
    let valid_bytes = encode_ttd2(&meta, &payload).expect("valid encode");

    // 1. Truncated header.
    assert!(
        decode_ttd2(b"TTD2\x01\x00\x00").is_err(),
        "1: truncated header"
    );
    assert!(decode_world_ttd2(b"TTD2").is_err(), "1b: truncated world");

    // 2. Bad SHA-256 (flip one byte inside compressed body).
    let mut bad_sha = valid_bytes.clone();
    let last = bad_sha.len() - 1;
    bad_sha[last] ^= 0xFF;
    assert!(decode_ttd2(&bad_sha).is_err(), "2: bad sha256");

    // 3. File > 64 MiB rejected before parsing.
    let huge_file = vec![0_u8; MAX_TTD2_FILE_BYTES + 1];
    assert!(decode_ttd2(&huge_file).is_err(), "3: >64MiB file");

    // 4. LZ4 zip-bomb: declared raw_len > 256 MiB AND actual expansion > declared raw_len.
    let bomb_hdr = build_raw_archive(&meta, MAX_TTD2_RAW_BYTES + 1, &[0x04, 0x22, 0x4D, 0x18])
        .expect("bomb hdr");
    assert!(
        decode_ttd2(&bomb_hdr).is_err(),
        "4a: >256MiB raw_len header"
    );
    let mut bomb_comp = Vec::new();
    {
        let info = FrameInfo::new().block_size(BlockSize::Max64KB);
        let mut enc = FrameEncoder::with_frame_info(info, &mut bomb_comp);
        enc.write_all(&vec![b'A'; 4096]).expect("write bomb");
        enc.finish().expect("finish bomb");
    }
    let bomb_expand = build_raw_archive(&meta, 16, &bomb_comp).expect("bomb expand");
    assert!(decode_ttd2(&bomb_expand).is_err(), "4b: zip-bomb mismatch");

    // 5. Nesting depth > 128 (140 nested MessagePack 1-element arrays).
    let mut deep_mp = Vec::with_capacity(141);
    deep_mp.resize(140, 0x91);
    deep_mp.push(0x00);
    let deep_arc = encode_ttd2_raw(&meta, &deep_mp).expect("wrap deep");
    assert!(decode_ttd2(&deep_arc).is_err(), "5a: deep payload");
    assert!(decode_world_ttd2(&deep_arc).is_err(), "5b: deep world");

    // 6. Bad magic & bad world payload tag.
    let mut bad_magic = valid_bytes.clone();
    bad_magic[0] = b'X';
    assert!(decode_ttd2(&bad_magic).is_err(), "6a: bad magic");
    let bad_tag_mp = rmp_serde::encode::to_vec(&(999_u32, 0_i32)).expect("bad tag mp");
    let bad_tag_arc = encode_ttd2_raw(&meta, &bad_tag_mp).expect("wrap bad tag");
    assert!(
        decode_world_ttd2(&bad_tag_arc).is_err(),
        "6b: bad world tag"
    );

    // 7. Corrupt FrontendBlock: missing keys default cleanly via #[serde(default)],
    //    while wrong-typed field fails cleanly without panic.
    let partial_fe: FrontendBlock =
        serde_json::from_str(r#"{"observer_drawer_open":true}"#).expect("partial fe defaults");
    assert!(partial_fe.observer_drawer_open);
    assert_eq!(partial_fe.observer_map_lens, "sect_realms");
    let mut bad_fe_map: OrdMap<String, serde_json::Value> = OrdMap::new();
    bad_fe_map.insert(
        "observer_drawer_open".to_owned(),
        serde_json::json!("not_a_bool"),
    );
    let bad_fe_mp = rmp_serde::encode::to_vec_named(&bad_fe_map).expect("bad fe mp");
    let mut outer_map = serde_json::Map::new();
    outer_map.insert("season".to_owned(), serde_json::json!(1));
    outer_map.insert("seed".to_owned(), serde_json::json!("42"));
    outer_map.insert("rng_state".to_owned(), serde_json::json!("1"));
    outer_map.insert("def_strings".to_owned(), serde_json::json!([]));
    outer_map.insert(
        "frontend".to_owned(),
        serde_json::json!({"observer_drawer_open": "wrong_type"}),
    );
    let _ = bad_fe_mp;
    let bad_fe_payload_mp = rmp_serde::encode::to_vec_named(&outer_map).expect("outer bad fe");
    let bad_fe_arc = encode_ttd2_raw(&meta, &bad_fe_payload_mp).expect("wrap bad fe");
    assert!(
        decode_ttd2(&bad_fe_arc).is_err(),
        "7: wrong-typed FrontendBlock"
    );

    // 8. Non-finite (Inf / NaN) ledger balance on an actual living holder inside TTD2 archive.
    let empty_gd = GameData::empty();
    let (session, db) = generate_world(
        &empty_gd,
        777,
        &WorldGenOptions {
            observer_start: true,
            ..WorldGenOptions::default()
        },
    )
    .expect("minimal world");
    let fe = FrontendBlock::default();
    let world_meta = SaveMeta {
        schema_version: 1,
        year: 1200,
        season: 0,
        seed: "777".to_owned(),
        label: "AdversarialWorld".to_owned(),
    };
    let first_living = db.living()[0];
    let target_bal = db.ledger.balance(&Holder::Npc(first_living));
    assert!(target_bal > 0.0, "expected positive living balance");
    let mut needle = [0_u8; 9];
    needle[0] = 0xcb;
    needle[1..9].copy_from_slice(&target_bal.to_be_bytes());
    let ledger_mp = rmp_serde::encode::to_vec(&db.ledger).expect("ledger mp");
    let mut world_mp = Vec::new();
    rmp_serde::encode::write(
        &mut world_mp,
        &(2_u32, 1200_i32, 0_u32, "777", "1", &fe, &session, &db),
    )
    .expect("world mp");
    let ledger_off = world_mp
        .windows(ledger_mp.len())
        .position(|w| w == ledger_mp.as_slice())
        .expect("locate serialized ledger inside world_mp");
    let rel_f64 = ledger_mp
        .windows(9)
        .position(|w| w == needle)
        .expect("locate target living f64 inside ledger_mp");
    let mut inf_world_mp = world_mp.clone();
    inf_world_mp[ledger_off + rel_f64 + 1..ledger_off + rel_f64 + 9]
        .copy_from_slice(&f64::INFINITY.to_be_bytes());
    let inf_arc = encode_ttd2_raw(&world_meta, &inf_world_mp).expect("wrap inf world");
    assert!(
        decode_world_ttd2(&inf_arc).is_err(),
        "8a: Inf ledger balance rejected cleanly"
    );

    // 8b. Explicit NaN ledger balance payload must fail conservation/escrow checks cleanly.
    let mut nan_world_mp = world_mp;
    nan_world_mp[ledger_off + rel_f64 + 1..ledger_off + rel_f64 + 9]
        .copy_from_slice(&f64::NAN.to_be_bytes());
    let nan_arc = encode_ttd2_raw(&world_meta, &nan_world_mp).expect("wrap nan world");
    assert!(
        decode_world_ttd2(&nan_arc).is_err(),
        "8b: NaN ledger balance rejected cleanly"
    );

    let mut nan_ledger = db.ledger.clone();
    nan_ledger.seed_balance(&Holder::Npc(first_living), f64::NAN);
    assert!(
        nan_ledger.check_escrow_invariant().is_err(),
        "8c: direct MoneyLedger NaN balance rejected cleanly"
    );
    let mut nan_books_ledger = db.ledger.clone();
    nan_books_ledger.seed_books(f64::NAN, 0.0, OrdMap::new(), OrdMap::new(), OrdMap::new());
    assert!(
        nan_books_ledger.check_escrow_invariant().is_err(),
        "8d: direct MoneyLedger NaN season_start_m rejected cleanly"
    );

    // 8e. Malformed tag-3 sparse world headers/lengths must fail cleanly without panicking.
    let bad_tag3_marker = encode_ttd2_raw(&meta, &[0x92, 0x03, 0x99, 0, 0, 0, 0]).expect("wrap");
    assert!(
        decode_world_ttd2(&bad_tag3_marker).is_err(),
        "8e1: invalid tag-3 bin marker"
    );
    let bad_tag3_len = encode_ttd2_raw(&meta, &[0x92, 0x03, 0xc6, 0, 0, 1, 0]).expect("wrap");
    assert!(
        decode_world_ttd2(&bad_tag3_len).is_err(),
        "8e2: tag-3 blob_len mismatch"
    );
    assert!(
        encode_world_ttd2(
            &world_meta,
            &WorldSaveInput {
                year: 1200,
                season: 0,
                seed: 777,
                rng_state: 1,
                frontend: &fe,
                session: &session,
                db: &{
                    let mut d = db.clone();
                    d.ledger = nan_ledger;
                    d
                },
            },
        )
        .is_err(),
        "8e3a: encode_world_ttd2 rejects NaN ledger before emitting archive"
    );
    let valid_tag3_arc = encode_world_ttd2(
        &world_meta,
        &WorldSaveInput {
            year: 1200,
            season: 0,
            seed: 777,
            rng_state: 1,
            frontend: &fe,
            session: &session,
            db: &db,
        },
    )
    .expect("encode valid tag-3");
    decode_world_ttd2(&valid_tag3_arc).expect("8e3-ok: valid tag-3 with matching SaveMeta");
    let meta_len = u32::from_le_bytes([
        valid_tag3_arc[6],
        valid_tag3_arc[7],
        valid_tag3_arc[8],
        valid_tag3_arc[9],
    ]) as usize;
    let mut tampered_tag3_raw = Vec::new();
    FrameDecoder::new(&valid_tag3_arc[TTD2_HEADER_LEN + meta_len..])
        .read_to_end(&mut tampered_tag3_raw)
        .expect("decompress valid tag-3");
    let forged_meta_arc =
        encode_ttd2_raw(&meta, &tampered_tag3_raw).expect("wrap forged SaveMeta over valid tag-3");
    assert!(
        decode_world_ttd2(&forged_meta_arc).is_err(),
        "8e3-meta: mismatched SaveMeta header rejected cleanly"
    );
    let tag3_bal_off = tampered_tag3_raw
        .windows(9)
        .rposition(|w| w == needle)
        .expect("locate target living f64 inside tag-3 rest ledger");
    tampered_tag3_raw[tag3_bal_off + 1..tag3_bal_off + 9].copy_from_slice(&f64::NAN.to_be_bytes());
    let bad_tag3_nan_arc =
        encode_ttd2_raw(&world_meta, &tampered_tag3_raw).expect("wrap tampered tag-3 nan");
    assert!(
        decode_world_ttd2(&bad_tag3_nan_arc).is_err(),
        "8e3b: tag-3 NaN ledger rejected cleanly on decode"
    );

    // 9. Oversized MessagePack array length (array32 claiming 0x7FFF_FFFF elements).
    let oversized_mp = [0xdd_u8, 0x7f, 0xff, 0xff, 0xff];
    let oversized_arc = encode_ttd2_raw(&meta, &oversized_mp).expect("wrap oversized");
    assert!(
        decode_world_ttd2(&oversized_arc).is_err(),
        "9: oversized table len"
    );

    // 10. Trailing garbage appended after valid archive.
    let mut trailing = valid_bytes;
    trailing.extend_from_slice(b"GARBAGE");
    assert!(decode_ttd2(&trailing).is_err(), "10: trailing garbage");
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(4))]

    #[test]
    fn proptest_real_gamedata_multi_season_conservation_and_ttd2(
        seed in 1_u64..100_000_u64,
        transfer_frac_bp in 1_u32..500_u32,
        observer_start in any::<bool>(),
        seasons in 2_usize..=3_usize,
    ) {
        let gd = shared_live_gd().expect("load live GameData");
        let opts = WorldGenOptions {
            observer_start,
            ..WorldGenOptions::default()
        };
        let (session, db) = generate_world(&gd, seed, &opts).expect("generate_world");
        let mut host = SimHost::new(seed);
        host.attach_game_data(gd);
        let rs = session.rng_state.parse::<u64>().unwrap_or(seed);
        host.install_world_state(WORLD_START_YEAR, 0, seed, rs, db, observer_start);

        let living: Vec<_> = host.db().living().iter().copied().take(4).collect();
        if living.len() >= 2 {
            let bal = host.db().ledger.balance(&Holder::Npc(living[0]));
            if bal > 1.0 {
                let amt = (bal * f64::from(transfer_frac_bp) / 10_000.0).min(50.0);
                if amt > 0.0 {
                    let _ = host.db_mut().ledger.transfer(
                        &Holder::Npc(living[0]),
                        &Holder::Npc(living[1]),
                        amt,
                        &MoneyCause::Moved("proptest".to_owned()),
                    );
                }
            }
        }

        for s in 0..seasons {
            let out = host.step_with_observer(true, "observer", None);
            prop_assert!(
                out.money_gap.abs() < 1e-5,
                "season={s} gap={}",
                out.money_gap
            );
            prop_assert!(host.db().audit().is_ok(), "season={s} audit failed");
        }

        let meta = SaveMeta {
            schema_version: 1,
            year: host.year(),
            season: host.season(),
            seed: seed.to_string(),
            label: "proptest_live".to_owned(),
        };
        let fe = FrontendBlock::default();
        let arc = encode_world_ttd2(
            &meta,
            &WorldSaveInput {
                year: host.year(),
                season: host.season(),
                seed,
                rng_state: host.rng_state(),
                frontend: &fe,
                session: host.session(),
                db: host.db(),
            },
        )
        .expect("encode proptest ttd2");
        let (_m, loaded) = decode_world_ttd2(&arc).expect("decode proptest ttd2");
        prop_assert!(loaded.db.audit().is_ok());
        prop_assert!(loaded.db.ledger_gap().abs() < 1e-5);
        prop_assert_eq!(loaded.year, host.year());
        prop_assert_eq!(loaded.season, host.season());
        prop_assert_eq!(loaded.rng_state, host.rng_state());
        prop_assert_eq!(loaded.seed, seed);
        prop_assert_eq!(loaded.db.living().len(), host.db().living().len());
    }
}
