//! Full `SessionState` + `WorldDb` `TTD2` serialization using positional `rmp-serde`.
//!
//! Keeps the exact `TTD2` v1 envelope (`"TTD2" | u16 format=1 | meta_len | raw_len | sha256 | meta JSON | lz4_flex(rmp_serde)`),
//! `MAX_TTD2_FILE_BYTES`, `MAX_TTD2_RAW_BYTES`, SHA-256 verification before decompress,
//! bounded `Read::take(raw_len + 1)`, and `rmp_serde::Deserializer::set_max_depth(128)`.
//! Encodes `WorldSaveRef` positionally via `rmp_serde::encode::write` (zero field keys,
//! zero cloning, zero mutation of `WorldDb`), and rebuilds + audits all private indices
//! and Formula H money conservation on decode.

use serde::{Deserialize, Serialize};
use sim_api::FrontendBlock;
use sim_core::{PersonId, SimError, SimResult};
use sim_state::{SessionState, WorldDb, parse_godot_u64};

use crate::save::{
    MAX_MSGPACK_DEPTH, SaveMeta, decompress_and_verify_ttd2, encode_ttd2_raw_with_meta,
};

#[derive(Serialize)]
struct WorldSaveHeaderMeta<'a> {
    #[serde(flatten)]
    base: &'a SaveMeta,
    #[serde(skip_serializing_if = "Option::is_none")]
    character_name: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    playthrough_mode: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    sandbox_mode: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    realm_index: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    stage: Option<i32>,
}

/// Tag identifying a full positional `WorldSave` payload inside `TTD2` v1 (`rmp-serde`).
pub const WORLD_SAVE_TAG: u32 = 2;
/// Tag identifying a sparse binary `WorldSave` payload inside `TTD2` v1.
pub const WORLD_SAVE_TAG_SPARSE: u32 = 3;

/// Borrowed snapshot arguments passed to [`encode_world_ttd2`].
#[derive(Debug, Clone, Copy)]
pub struct WorldSaveInput<'a> {
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Current 64-bit world seed.
    pub seed: u64,
    /// Current PCG32 state register.
    pub rng_state: u64,
    /// Persisted ADR-0007 frontend preference block.
    pub frontend: &'a FrontendBlock,
    /// Session envelope state.
    pub session: &'a SessionState,
    /// Authoritative 22-table [`WorldDb`].
    pub db: &'a WorldDb,
}

/// Owned full world snapshot decoded from MessagePack or sparse binary inside `TTD2` v1.
#[derive(Deserialize)]
pub(crate) struct WorldSaveOwned {
    pub(crate) tag: u32,
    pub(crate) year: i32,
    pub(crate) season: u32,
    pub(crate) seed: String,
    pub(crate) rng_state: String,
    pub(crate) frontend: FrontendBlock,
    pub(crate) session: SessionState,
    pub(crate) db: WorldDb,
}

/// Fully verified world state restored from a `TTD2` archive.
#[derive(Debug, Clone)]
pub struct LoadedWorldSave {
    /// Restored calendar year.
    pub year: i32,
    /// Restored season index.
    pub season: u32,
    /// Restored 64-bit world seed.
    pub seed: u64,
    /// Restored PCG32 state register.
    pub rng_state: u64,
    /// Restored ADR-0007 frontend preferences.
    pub frontend: FrontendBlock,
    /// Restored session envelope.
    pub session: SessionState,
    /// Restored and audited 22-table [`WorldDb`].
    pub db: WorldDb,
}

fn check_rest_finiteness(session: &SessionState, db: &WorldDb) -> SimResult<()> {
    if !session.season_time_used.is_finite() {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "non-finite session.season_time_used: {}",
                session.season_time_used
            ),
        });
    }
    for (k, st) in db.standing.iter() {
        if !st.standing.is_finite() || !st.contribution.is_finite() {
            return Err(SimError::SaveCorrupt {
                reason: format!("non-finite standing record '{k}'"),
            });
        }
    }
    for (k, gp) in db.great_projects.iter() {
        if !gp.target_cost.is_finite() || !gp.pool_lt.is_finite() {
            return Err(SimError::SaveCorrupt {
                reason: format!("non-finite great_project record '{k}'"),
            });
        }
    }
    for (id, sc) in db.sects.iter() {
        for (field, val) in [
            ("kind_due", sc.kind_due),
            ("capacity", sc.capacity),
            ("capacity_mult", sc.capacity_mult),
            ("loyalty", sc.loyalty),
            ("gross_income", sc.gross_income),
            ("auction_fee_income", sc.auction_fee_income),
            ("compact_breach", sc.compact_breach),
        ] {
            if val.is_some_and(|v| !v.is_finite()) {
                return Err(SimError::SaveCorrupt {
                    reason: format!("non-finite sect[{id}].{field}"),
                });
            }
        }
    }
    for (id, reg) in db.regions.iter() {
        for (field, val) in [("population", reg.population), ("pop_units", reg.pop_units)] {
            if val.is_some_and(|v| !v.is_finite()) {
                return Err(SimError::SaveCorrupt {
                    reason: format!("non-finite region[{id}].{field}"),
                });
            }
        }
    }
    Ok(())
}

fn check_f64(val: f64, kind: &str, id: &dyn std::fmt::Display, field: &str) -> SimResult<()> {
    if val.is_finite() {
        return Ok(());
    }
    Err(SimError::SaveCorrupt {
        reason: format!("non-finite {kind}[{id}].{field}: {val}"),
    })
}

fn check_opt_f64(
    val: Option<f64>,
    kind: &str,
    id: &dyn std::fmt::Display,
    field: &str,
) -> SimResult<()> {
    if let Some(v) = val {
        check_f64(v, kind, id, field)?;
    }
    Ok(())
}

/// Validates every hot-table `f64` field on legacy Tag-2 (`rmp-serde`) decodes, which bypass
/// Tag-3's streaming `Reader::f64` finiteness guard.
fn check_hot_tables_finiteness(session: &SessionState, db: &WorldDb) -> SimResult<()> {
    for (id, p) in db.people.iter() {
        for (f, v) in [
            ("age", p.age),
            ("tu_vi", p.tu_vi),
            ("vitality", p.vitality),
            ("dan_doc", p.dan_doc),
            ("tam_ma", p.tam_ma),
            ("lifespan_bonus", p.lifespan_bonus),
        ] {
            check_f64(v, "person", &id, f)?;
        }
        for (f, v) in [
            ("power", p.power),
            ("loyalty", p.loyalty),
            ("bond_years", p.bond_years),
            ("prov", p.prov),
            ("stone_boost", p.stone_boost),
            ("advance_insight_pp", p.advance_insight_pp),
            ("season_time_used", p.season_time_used),
            ("natal_seasons", p.natal_seasons),
            ("quest_gain_total_w", p.quest_gain_total_w),
        ] {
            check_opt_f64(v, "person", &id, f)?;
        }
        if let Some(tp) = &p.thien_phu {
            for v in [
                tp.ngo_tinh,
                tp.can_cot,
                tp.than_hon,
                tp.khi_van,
                tp.dao_tam,
                tp.mi_luc,
                tp.nghi_luc,
            ] {
                check_f64(v, "person", &id, "thien_phu")?;
            }
        }
        if let Some(b) = &p.bond {
            check_f64(b.since, "person", &id, "bond.since")?;
        }
        if let Some(skills) = &p.skills {
            for (_, sk) in skills.iter() {
                check_f64(sk.xp, "person", &id, "skills.xp")?;
            }
        }
        for tr in &p.tie_rows {
            check_f64(tr.value, "person", &id, "tie_rows.value")?;
        }
        for (_, tv) in p.techniques.iter() {
            check_opt_f64(tv.mastery, "person", &id, "techniques.mastery")?;
            if let Some(def) = &tv.def {
                for a in &def.abilities {
                    check_f64(a.unlock_layer, "person", &id, "tech.ability")?;
                }
                for b in &def.bonuses {
                    check_f64(b.value, "person", &id, "tech.bonus")?;
                }
            }
        }
    }
    for (id, it) in db.items.iter() {
        for (f, v) in [
            ("qty", it.qty),
            ("age", it.age),
            ("value", it.value),
            ("v_q0", it.v_q0),
            ("attack", it.attack),
            ("defense", it.defense),
            ("charges", it.charges),
            ("max_charges", it.max_charges),
        ] {
            check_opt_f64(v, "item", &id, f)?;
        }
        if let Some(abs) = &it.abilities {
            for a in abs {
                check_f64(a.unlock_layer, "item", &id, "abilities")?;
            }
        }
        if let Some(bons) = &it.bonuses {
            for b in bons {
                check_f64(b.value, "item", &id, "bonuses")?;
            }
        }
    }
    for (id, pl) in db.places.iter() {
        for (f, v) in [
            ("density", pl.density),
            ("danger", pl.danger),
            ("livability", pl.livability),
            ("rain_mm", pl.rain_mm),
            ("temp_c", pl.temp_c),
        ] {
            check_opt_f64(v, "place", &id, f)?;
        }
        if let Some(lived) = &pl.lived {
            for &v in lived {
                check_f64(v, "place", &id, "lived")?;
            }
        }
        if let Some(hg) = &pl.herb_grounds {
            for h in hg {
                check_f64(h.fit, "place", &id, "herb_grounds.fit")?;
            }
        }
        if let Some(hs) = &pl.herb_site {
            for v in [hs.base_output, hs.reserve_max, hs.reserve, hs.last_output] {
                check_f64(v, "place", &id, "herb_site")?;
            }
            for (_, &v) in hs.by_good.iter() {
                check_f64(v, "place", &id, "herb_site.by_good")?;
            }
        }
        if let Some(loc) = &pl.local {
            for v in [loc.pop, loc.pop0, loc.s_top, loc.last_ore] {
                check_opt_f64(v, "place", &id, "local")?;
            }
            for h in &loc.herbs {
                check_f64(h.fit, "place", &id, "local.herbs.fit")?;
            }
        }
        for lnk in &pl.links {
            check_f64(lnk.seasons, "place", &id, "links.seasons")?;
            check_f64(lnk.km, "place", &id, "links.km")?;
        }
    }
    for (id, pv) in db.provinces.iter() {
        for (f, v) in [
            ("population", pv.population),
            ("capacity", pv.capacity),
            ("infra", pv.infra),
            ("infra_old", pv.infra_old),
            ("access", pv.access),
            ("production_total", pv.production_total),
        ] {
            check_opt_f64(v, "province", &id, f)?;
        }
        for p in &pv.pass_to {
            check_f64(p.share, "province", &id, "pass_to.share")?;
        }
        if let Some(m) = &pv.potential {
            for (_, &v) in m.iter() {
                check_f64(v, "province", &id, "potential")?;
            }
        }
        if let Some(m) = &pv.production_class {
            for (_, &v) in m.iter() {
                check_f64(v, "province", &id, "production_class")?;
            }
        }
    }
    for (k, rt) in db.ratings.iter() {
        for (f, v) in [("base", rt.base), ("offset", rt.offset), ("prev", rt.prev)] {
            check_opt_f64(v, "rating", &k, f)?;
        }
    }
    for (label, batch) in [
        ("rating_pending", &session.rating_pending),
        ("rating_current", &session.rating_current),
    ] {
        for p in &batch.panels {
            check_opt_f64(p.result.base, label, &p.id, "panel.base")?;
            for &(_, _, s) in &p.result.probes {
                check_f64(s, label, &p.id, "panel.probe")?;
            }
        }
        for (a, _, _, _, score, _) in &batch.pairs {
            check_f64(*score, label, a, "pair.score")?;
        }
    }
    Ok(())
}

/// Encodes the full live session + `WorldDb` into a verified `TTD2` archive.
pub fn encode_world_ttd2(meta: &SaveMeta, input: &WorldSaveInput<'_>) -> SimResult<Vec<u8>> {
    crate::save_sparse::strict::verify_world_save_meta(meta, input.year, input.season, input.seed)?;
    crate::save_sparse::strict::verify_session_clock_parity(
        input.session,
        input.year,
        input.season,
    )?;
    input.session.validate()?;
    check_rest_finiteness(input.session, input.db)?;
    input
        .db
        .audit_ledger_parity()
        .map_err(|e| SimError::SaveCorrupt {
            reason: e.to_string(),
        })?;
    crate::save_sparse::strict::verify_session_player_parity(input.session, input.db)?;
    let gap = input.db.ledger_gap();
    if !gap.is_finite() || gap.abs() >= 1e-5 {
        return Err(SimError::SaveCorrupt {
            reason: format!("Formula H ledger gap out of bounds on TTD2 encode: {gap:.12e}"),
        });
    }
    let seed_str = input.seed.to_string();
    let rng_state_str = input.rng_state.to_string();
    let db = input.db;

    // Estimate raw MessagePack capacity from table sizes to avoid repeated Vec doubling.
    let estimated_bytes = db
        .people
        .len()
        .saturating_mul(2_200)
        .saturating_add(db.items.len().saturating_mul(420))
        .saturating_add(db.places.len().saturating_mul(950))
        .saturating_add(db.events.len().saturating_mul(520))
        .saturating_add(db.provinces.len().saturating_mul(1_150))
        .saturating_add(db.ratings.len().saturating_mul(250))
        .saturating_add(db.ties.len().saturating_mul(180))
        .saturating_add(131_072)
        .min(48 * 1024 * 1024);

    // Write 2-element MessagePack header `[3_u32, bin(sparse_blob)]` directly into one buffer.
    let mut raw_msgpack = Vec::with_capacity(estimated_bytes);
    raw_msgpack.extend_from_slice(&[0x92, WORLD_SAVE_TAG_SPARSE as u8, 0xc6, 0, 0, 0, 0]);
    crate::save_sparse::encode_world_sparse(&mut raw_msgpack, input, &seed_str, &rng_state_str)?;
    let blob_len = u32::try_from(raw_msgpack.len() - 7).map_err(|_| SimError::SaveCorrupt {
        reason: "world sparse payload exceeds u32::MAX".to_owned(),
    })?;
    raw_msgpack[3..7].copy_from_slice(&blob_len.to_be_bytes());
    let player_opt = input
        .session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| input.db.people.get(pid));
    let character_name = player_opt
        .map(|p| p.name.trim())
        .filter(|name| !name.is_empty());
    let sandbox_latched = input.session.playthrough_mode == "sandbox"
        || crate::views::lifecycle::lifecycle_achievements::is_sandbox_latched(input.db);
    let raw_mode = input.session.playthrough_mode.trim();
    let playthrough_mode = if !raw_mode.is_empty() {
        Some(raw_mode)
    } else if player_opt.is_none() {
        Some("observer")
    } else {
        None
    };
    let header_meta = WorldSaveHeaderMeta {
        base: meta,
        character_name,
        playthrough_mode,
        sandbox_mode: Some(sandbox_latched),
        realm_index: player_opt.and_then(|p| i32::try_from(p.realm_index).ok()),
        stage: player_opt.and_then(|p| i32::try_from(p.stage).ok()),
    };
    encode_ttd2_raw_with_meta(&header_meta, &raw_msgpack)
}

/// Validates and decodes a full world `TTD2` archive, rebuilding indices and verifying Formula H.
///
/// Enforces:
/// - `TTD2` header, SHA-256 over compressed body, bounded `lz4_flex` frame, `max_depth(128)`.
/// - Tag-3 sparse binary payloads and tag-2 positional `rmp-serde` payloads.
/// - Escrow invariant (`check_escrow_invariant`).
/// - Formula H money conservation `|ledger_gap()| < 1e-5` (and finite).
pub fn decode_world_ttd2(bytes: &[u8]) -> SimResult<(SaveMeta, LoadedWorldSave)> {
    let (meta, raw) = decompress_and_verify_ttd2(bytes)?;

    let (mut owned, is_tag2) =
        if raw.len() >= 4 && raw[0] == 0x92 && raw[1] == WORLD_SAVE_TAG_SPARSE as u8 {
            let (blob_len, hdr_end): (usize, usize) = match raw[2] {
                0xc4 => (usize::from(raw[3]), 4),
                0xc5 => {
                    if raw.len() < 5 {
                        return Err(SimError::SaveCorrupt {
                            reason: "truncated tag-3 bin16 header".to_owned(),
                        });
                    }
                    (usize::from(u16::from_be_bytes([raw[3], raw[4]])), 5)
                }
                0xc6 => {
                    if raw.len() < 7 {
                        return Err(SimError::SaveCorrupt {
                            reason: "truncated tag-3 bin32 header".to_owned(),
                        });
                    }
                    (
                        u32::from_be_bytes([raw[3], raw[4], raw[5], raw[6]]) as usize,
                        7,
                    )
                }
                other => {
                    return Err(SimError::SaveCorrupt {
                        reason: format!("invalid tag-3 bin marker 0x{other:02x}"),
                    });
                }
            };
            let blob_end = hdr_end
                .checked_add(blob_len)
                .ok_or_else(|| SimError::SaveCorrupt {
                    reason: "tag-3 payload length overflow".to_owned(),
                })?;
            if blob_end != raw.len() {
                return Err(SimError::SaveCorrupt {
                    reason: format!(
                        "tag-3 payload length mismatch: expected {blob_end}, got {}",
                        raw.len()
                    ),
                });
            }
            (
                crate::save_sparse::decode_world_sparse(&raw[hdr_end..blob_end])?,
                false,
            )
        } else {
            crate::save_sparse::strict::validate_msgpack_strict(&raw, MAX_MSGPACK_DEPTH)?;
            let mut cur = std::io::Cursor::new(raw.as_slice());
            let mut de = rmp_serde::Deserializer::new(&mut cur);
            de.set_max_depth(MAX_MSGPACK_DEPTH);
            let decoded =
                WorldSaveOwned::deserialize(&mut de).map_err(|err| SimError::SaveCorrupt {
                    reason: format!("world msgpack decode failed: {err}"),
                })?;
            if cur.position() as usize != raw.len() {
                return Err(SimError::SaveCorrupt {
                    reason: "trailing bytes after tag-2 world msgpack payload".to_owned(),
                });
            }
            if decoded.tag != WORLD_SAVE_TAG {
                return Err(SimError::SaveCorrupt {
                    reason: format!(
                        "tag-2 world msgpack payload has unexpected tag {}",
                        decoded.tag
                    ),
                });
            }
            (decoded, true)
        };

    let seed = parse_godot_u64(&owned.seed).ok_or_else(|| SimError::SaveCorrupt {
        reason: format!("invalid seed '{}'", owned.seed),
    })?;
    let rng_state = parse_godot_u64(&owned.rng_state).ok_or_else(|| SimError::SaveCorrupt {
        reason: format!("invalid rng_state '{}'", owned.rng_state),
    })?;
    crate::save_sparse::strict::verify_world_save_meta(&meta, owned.year, owned.season, seed)?;
    crate::save_sparse::strict::verify_session_clock_parity(
        &owned.session,
        owned.year,
        owned.season,
    )?;
    owned.session.validate()?;
    owned.session.normalize_negative_zeros();

    check_rest_finiteness(&owned.session, &owned.db)?;
    if is_tag2 {
        check_hot_tables_finiteness(&owned.session, &owned.db)?;
    }
    sim_state::normalize_world_empty_sentinels(&mut owned.db);
    owned.db.ledger.normalize_negative_zeros();
    // Secondary indices are rebuilt automatically inside `WorldDb::deserialize` / `decode_world_sparse`.
    owned.db.audit_ledger_parity()?;
    crate::save_sparse::strict::verify_session_player_parity(&owned.session, &owned.db)?;
    let total_held_fees = owned.db.ledger.total_held_fees();
    if !total_held_fees.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("non-finite escrow held fees after TTD2 load: {total_held_fees}"),
        });
    }

    let gap = owned.db.ledger_gap();
    if !gap.is_finite() || gap.abs() >= 1e-5 {
        return Err(SimError::Invariant {
            reason: format!("Formula H ledger gap out of bounds after TTD2 load: {gap:.12e}"),
        });
    }

    Ok((
        meta,
        LoadedWorldSave {
            year: owned.year,
            season: owned.season,
            seed,
            rng_state,
            frontend: owned.frontend,
            session: owned.session,
            db: owned.db,
        },
    ))
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use super::*;
    use crate::save::encode_ttd2_raw;
    use sim_state::import_godot_json_save;

    #[test]
    fn encode_world_ttd2_embeds_card_metadata_and_roundtrips() {
        use sim_data::PersonRecord;

        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                name: "Lâm Phong".to_owned(),
                alive: true,
                is_player: true,
                realm_index: 2,
                stage: 1,
                ..PersonRecord::default()
            },
        );
        db.ledger.set_player_id_raw(Some(p1));
        let frontend = FrontendBlock::default();
        let session = SessionState {
            version: 3,
            year: 1242,
            season: 3,
            player_id: "p1".to_owned(),
            playthrough_mode: "one_life".to_owned(),
            ..SessionState::default()
        };
        let meta = SaveMeta {
            schema_version: 1,
            year: 1242,
            season: 3,
            seed: "77".to_owned(),
            label: "Exit Autosave".to_owned(),
        };
        let input = WorldSaveInput {
            year: 1242,
            season: 3,
            seed: 77,
            rng_state: 99,
            frontend: &frontend,
            session: &session,
            db: &db,
        };
        let archive = encode_world_ttd2(&meta, &input).expect("encode_world_ttd2");
        let meta_len =
            u32::from_le_bytes([archive[6], archive[7], archive[8], archive[9]]) as usize;
        let header_json: serde_json::Value =
            serde_json::from_slice(&archive[46..46 + meta_len]).expect("parse header json");
        assert_eq!(header_json["character_name"], "Lâm Phong");
        assert_eq!(header_json["playthrough_mode"], "one_life");
        assert_eq!(header_json["sandbox_mode"], false);
        assert_eq!(header_json["realm_index"], 2);
        assert_eq!(header_json["stage"], 1);
        let (decoded_meta, loaded) = decode_world_ttd2(&archive).expect("decode_world_ttd2");
        assert_eq!(decoded_meta, meta);
        assert_eq!(loaded.session.playthrough_mode, "one_life");
    }

    #[test]
    fn world_ttd2_y200_roundtrip_integrity() {
        use std::io::Read;

        let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
        let mut file = std::fs::File::open(&path).expect("open y200_prestate.json");
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)
            .expect("read y200_prestate.json");
        let imported = import_godot_json_save(&bytes).expect("import y200");
        let frontend = FrontendBlock::default();
        let seed = parse_godot_u64(&imported.session.seed)
            .or_else(|| parse_godot_u64(&imported.session.rng_seed))
            .unwrap_or(1);
        let rng_state = parse_godot_u64(&imported.session.rng_state).unwrap_or(seed);
        assert_eq!(rng_state, 17_509_913_241_768_971_804_u64);
        let year = i32::try_from(imported.session.year).unwrap_or(0);
        let season = u32::try_from(imported.session.season.max(0)).unwrap_or(0);
        let meta = SaveMeta {
            schema_version: 1,
            year,
            season,
            seed: seed.to_string(),
            label: "Y200 World Bench".to_owned(),
        };
        let input = WorldSaveInput {
            year,
            season,
            seed,
            rng_state,
            frontend: &frontend,
            session: &imported.session,
            db: &imported.db,
        };
        let archive = encode_world_ttd2(&meta, &input).expect("encode_world_ttd2");
        let (_m, loaded) = decode_world_ttd2(&archive).expect("decode_world_ttd2");
        loaded.db.audit().expect("post-load audit passes");
        assert_eq!(loaded.db.living().len(), imported.db.living().len());
        assert_eq!(loaded.db.people.len(), imported.db.people.len());
        assert_eq!(loaded.db.items.len(), imported.db.items.len());
        assert_eq!(loaded.db.people.next_id(), imported.db.people.next_id());
        assert_eq!(loaded.db.items.next_id(), imported.db.items.next_id());
        assert_eq!(loaded.rng_state, 17_509_913_241_768_971_804_u64);
        assert!(!archive.is_empty());
    }

    #[test]
    fn decode_world_ttd2_rejects_mismatched_session_player_id_and_non_finite_rest() {
        use sim_core::PersonId;
        use sim_data::PersonRecord;

        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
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
        let frontend = FrontendBlock::default();
        let meta = SaveMeta {
            schema_version: 1,
            year: 1,
            season: 0,
            seed: "7".to_owned(),
            label: "mismatch".to_owned(),
        };
        let bad_session = SessionState {
            version: 3,
            year: 1,
            player_id: "p2".to_owned(),
            ..SessionState::default()
        };
        let bad_input = WorldSaveInput {
            year: 1,
            season: 0,
            seed: 7,
            rng_state: 9,
            frontend: &frontend,
            session: &bad_session,
            db: &db,
        };
        assert!(matches!(
            encode_world_ttd2(&meta, &bad_input),
            Err(SimError::SaveCorrupt { ref reason }) if reason.contains("session.player_id")
        ));
        let mut raw_bad = vec![0x92, WORLD_SAVE_TAG_SPARSE as u8, 0xc6, 0, 0, 0, 0];
        crate::save_sparse::encode_world_sparse(&mut raw_bad, &bad_input, "7", "9")
            .expect("raw sparse encode");
        let blob_len = u32::try_from(raw_bad.len() - 7).expect("blob len");
        raw_bad[3..7].copy_from_slice(&blob_len.to_be_bytes());
        let archive = encode_ttd2_raw(&meta, &raw_bad).expect("wrap raw ttd2");
        let err = decode_world_ttd2(&archive).expect_err("mismatched session.player_id");
        assert!(
            matches!(err, SimError::SaveCorrupt { ref reason } if reason.contains("session.player_id")),
            "unexpected error: {err:?}"
        );

        let nan_session = SessionState {
            version: 3,
            year: 1,
            player_id: "p1".to_owned(),
            season_time_used: f64::NAN,
            ..SessionState::default()
        };
        assert!(
            encode_world_ttd2(
                &meta,
                &WorldSaveInput {
                    year: 1,
                    season: 0,
                    seed: 7,
                    rng_state: 9,
                    frontend: &frontend,
                    session: &nan_session,
                    db: &db,
                },
            )
            .is_err()
        );
    }

    #[test]
    fn parse_godot_u64_decodes_negative_y200_rng_state() {
        assert_eq!(
            parse_godot_u64("-936830831940579812"),
            Some(17_509_913_241_768_971_804_u64)
        );
    }

    #[test]
    fn decode_and_encode_reject_non_finite_region_and_tag2_hot_tables() {
        use sim_core::{PersonId, ProvinceId, RegionId};
        use sim_data::{PersonRecord, ProvinceRecord, RegionRecord};

        #[derive(serde::Serialize)]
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

        let frontend = FrontendBlock::default();
        let meta = SaveMeta {
            schema_version: 1,
            year: 1,
            season: 0,
            seed: "7".to_owned(),
            label: "finiteness".to_owned(),
        };
        let base_session = SessionState {
            version: 3,
            year: 1,
            ..SessionState::default()
        };

        let wrap_tag3_raw = |db: &WorldDb| -> Vec<u8> {
            let input = WorldSaveInput {
                year: 1,
                season: 0,
                seed: 7,
                rng_state: 9,
                frontend: &frontend,
                session: &base_session,
                db,
            };
            let mut raw_msgpack = vec![0x92, WORLD_SAVE_TAG_SPARSE as u8, 0xc6, 0, 0, 0, 0];
            crate::save_sparse::encode_world_sparse(&mut raw_msgpack, &input, "7", "9")
                .expect("raw sparse encode");
            let blob_len = u32::try_from(raw_msgpack.len() - 7).expect("blob len");
            raw_msgpack[3..7].copy_from_slice(&blob_len.to_be_bytes());
            encode_ttd2_raw(&meta, &raw_msgpack).expect("wrap ttd2")
        };

        // (a) Non-finite RegionRecord.population and pop_units rejected on encode + tampered Tag-3 decode.
        for (pop, units) in [(Some(f64::NAN), None), (None, Some(f64::INFINITY))] {
            let mut db = WorldDb::new();
            let r1 = RegionId::from_u32(1).expect("r1");
            db.regions.insert_with_id(
                r1,
                RegionRecord {
                    id: "r1".to_owned(),
                    population: pop,
                    pop_units: units,
                    ..RegionRecord::default()
                },
            );
            let input = WorldSaveInput {
                year: 1,
                season: 0,
                seed: 7,
                rng_state: 9,
                frontend: &frontend,
                session: &base_session,
                db: &db,
            };
            assert!(matches!(
                encode_world_ttd2(&meta, &input),
                Err(SimError::SaveCorrupt { .. })
            ));
            let tampered_tag3 = wrap_tag3_raw(&db);
            assert!(matches!(
                decode_world_ttd2(&tampered_tag3),
                Err(SimError::SaveCorrupt { .. })
            ));
        }

        // (b) Tag-2 archives with non-finite PersonRecord.age and ProvinceRecord.infra rejected on decode.
        let encode_tag2 = |db: &WorldDb| -> Vec<u8> {
            let raw = rmp_serde::encode::to_vec(&Tag2WorldRef {
                tag: WORLD_SAVE_TAG,
                year: 1,
                season: 0,
                seed: "7",
                rng_state: "9",
                frontend: &frontend,
                session: &base_session,
                db,
            })
            .expect("tag2 msgpack");
            encode_ttd2_raw(&meta, &raw).expect("tag2 ttd2")
        };

        let mut db_person = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db_person.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                alive: true,
                age: f64::NAN,
                ..PersonRecord::default()
            },
        );
        let tag2_person = encode_tag2(&db_person);
        assert!(matches!(
            decode_world_ttd2(&tag2_person),
            Err(SimError::SaveCorrupt { .. })
        ));

        let mut db_prov = WorldDb::new();
        let v1 = ProvinceId::from_u32(1).expect("v1");
        db_prov.provinces.insert_with_id(
            v1,
            ProvinceRecord {
                id: "v1".to_owned(),
                infra: Some(f64::INFINITY),
                ..ProvinceRecord::default()
            },
        );
        let tag2_prov = encode_tag2(&db_prov);
        assert!(matches!(
            decode_world_ttd2(&tag2_prov),
            Err(SimError::SaveCorrupt { .. })
        ));
    }
}
