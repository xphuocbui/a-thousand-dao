//! Living Fighters v2 Lane R1 verification suite:
//! - D7 player birth presets (6 allowlisted entries, auto-match, invalid fallback, zero-RNG parity, TTD2 round-trip)
//! - `FighterLookDto` 11 additive optional fields across cast, player, legacy player, beast, and tribulation fights
//! - `Command::UpdateSettings` `fighter_style` normalization (`"painted"` -> `"style_c"`, `"chibi"`, invalid rejection, ADR-0007 hash purity)

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, SettingsPatch, U64Str, ViewReq, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId};
use sim_data::records_entities::ThienPhuRecord;
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::SimHost;
use sim_session::lifecycle::{
    D7_PLAYER_PRESETS, DEFAULT_D7_PLAYER_PRESET, DEFAULT_D7_PORTRAIT_KEY, resolve_d7_player_preset,
};
use sim_session::views::fight::run_live_practice_fight;
use sim_state::{SessionState, WorldDb};

type TestRes<T = ()> = Result<T, String>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: None,
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn post_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let raw = serde_json::to_vec(&WireRequest::View { view, locale: None })
        .map_err(|e| format!("encode view: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| format!("decode reply: {e}"))
}

fn make_new_game_cmd(
    seed: u64,
    origin_id: &str,
    gender: Option<&str>,
    fighter_preset: Option<&str>,
    portrait_key: Option<&str>,
) -> Command {
    Command::NewGame {
        seed: U64Str::from_u64(seed),
        name: "Living Seeker".to_owned(),
        origin_id: origin_id.to_owned(),
        root_id: "balanced".to_owned(),
        observer_start: false,
        storyteller_preset: "standard".to_owned(),
        playthrough_mode: Some("continue".to_owned()),
        birth_mode: Some("thien_dinh".to_owned()),
        tribulation_enabled: Some(true),
        gender: gender.map(str::to_owned),
        fighter_preset: fighter_preset.map(str::to_owned),
        portrait_key: portrait_key.map(str::to_owned),
        custom_talents: None,
        custom_purities: None,
        custom_variants: None,
        starting_sect_id: None,
    }
}

#[test]
fn d7_preset_resolver_covers_all_six_presets_automatch_and_rejects_invalid_paths() {
    // All 6 canonical presets resolve cleanly with their paired youth portrait.
    for &(preset, expected_portrait) in D7_PLAYER_PRESETS {
        let (got_preset, got_portrait) =
            resolve_d7_player_preset(Some("tan_tu"), Some("male"), Some(preset), None);
        assert_eq!(got_preset, preset);
        assert_eq!(got_portrait, expected_portrait);
    }

    // Origin + gender auto-match when fighter_preset is omitted or invalid.
    let cases = [
        ("tan_tu", "male", "tan_tu_m", "m_youth_loose_low_0"),
        ("tan_tu", "female", "tan_tu_f", "f_youth_loose_low_0"),
        (
            "tong_mon",
            "male",
            "tong_mon_m",
            "m_youth_minor_chinh_low_0",
        ),
        (
            "tong_mon",
            "female",
            "tong_mon_f",
            "f_youth_minor_chinh_low_0",
        ),
        ("gia_toc", "male", "gia_toc_m", "m_youth_minor_trung_low_0"),
        (
            "gia_toc",
            "female",
            "gia_toc_f",
            "f_youth_minor_trung_low_0",
        ),
    ];
    for (origin, gender, exp_preset, exp_portrait) in cases {
        let (p, pk) = resolve_d7_player_preset(Some(origin), Some(gender), None, None);
        assert_eq!((p, pk.as_str()), (exp_preset, exp_portrait));

        let (p2, pk2) =
            resolve_d7_player_preset(Some(origin), Some(gender), Some("invalid_preset"), None);
        assert_eq!((p2, pk2.as_str()), (exp_preset, exp_portrait));
    }

    // Unknown origin + invalid preset defaults to tong_mon_m / m_youth_minor_chinh_low_0.
    let (def_p, def_pk) = resolve_d7_player_preset(
        Some("mystery_origin"),
        None,
        Some("bogus"),
        Some("../etc/passwd"),
    );
    assert_eq!(def_p, DEFAULT_D7_PLAYER_PRESET);
    assert_eq!(def_pk, DEFAULT_D7_PORTRAIT_KEY);

    // Path traversal or non-type portrait keys are rejected in favor of the paired portrait.
    for bad_pk in [
        "../../secret",
        "cast/lang_hong_tieu",
        "beasts/bach_ho_vuong",
        "definitely_not_a_portrait",
    ] {
        let (p, pk) = resolve_d7_player_preset(
            Some("gia_toc"),
            Some("female"),
            Some("gia_toc_f"),
            Some(bad_pk),
        );
        assert_eq!(p, "gia_toc_f");
        assert_eq!(pk, "f_youth_minor_trung_low_0");
    }

    // Verified portrait key override (from the 6 allowlisted keys) is honored.
    let (p, pk) = resolve_d7_player_preset(
        Some("tan_tu"),
        Some("male"),
        Some("tan_tu_m"),
        Some("f_youth_loose_low_0"),
    );
    assert_eq!(p, "tan_tu_m");
    assert_eq!(pk, "f_youth_loose_low_0");
}

#[test]
fn new_game_d7_presets_consume_zero_rng_preserve_sim_hash_and_roundtrip_ttd2() -> TestRes {
    let gd = shared_gd()?;

    // 1. Omitted preset vs explicit matching default preset produce bit-exact identical sim_hash & rng_state.
    let mut host_default = SimHost::new(2601);
    host_default.attach_game_data(Arc::clone(&gd));
    let r_def = post_cmd(
        &mut host_default,
        make_new_game_cmd(2601, "tong_mon", Some("male"), None, None),
    )?;
    assert!(matches!(r_def, Reply::WorldSummary(_)));

    let mut host_explicit = SimHost::new(2601);
    host_explicit.attach_game_data(Arc::clone(&gd));
    let r_exp = post_cmd(
        &mut host_explicit,
        make_new_game_cmd(
            2601,
            "tong_mon",
            Some("male"),
            Some("tong_mon_m"),
            Some("m_youth_minor_chinh_low_0"),
        ),
    )?;
    assert!(matches!(r_exp, Reply::WorldSummary(_)));
    assert_eq!(host_default.sim_hash(), host_explicit.sim_hash());
    assert_eq!(
        host_default.session().rng_state,
        host_explicit.session().rng_state
    );

    let base_rng_state = host_default.session().rng_state.clone();
    let base_living = host_default.db().living().len();

    // 2. All 6 D7 presets consume ZERO RNG draws and persist extras["fighter_preset"] + verified portrait_path.
    for &(preset, paired_portrait) in D7_PLAYER_PRESETS {
        let mut h = SimHost::new(2601);
        h.attach_game_data(Arc::clone(&gd));
        let rep = post_cmd(
            &mut h,
            make_new_game_cmd(2601, "tong_mon", Some("male"), Some(preset), None),
        )?;
        assert!(matches!(rep, Reply::WorldSummary(_)));
        assert_eq!(
            h.session().rng_state,
            base_rng_state,
            "preset {preset} must draw zero RNG"
        );
        assert_eq!(h.db().living().len(), base_living);
        let pid: PersonId = h
            .session()
            .player_id
            .parse()
            .map_err(|_| "valid player_id".to_owned())?;
        let p = h
            .db()
            .people
            .get(pid)
            .ok_or_else(|| "player missing".to_owned())?;
        assert_eq!(
            p.extras.get("fighter_preset").and_then(Value::as_str),
            Some(preset)
        );
        assert_eq!(
            p.portrait_path.as_deref(),
            Some(format!("assets/portraits/type/{paired_portrait}.webp").as_str())
        );
    }

    // 3. TTD2 save/load round-trip preserves fighter_preset, portrait_path, and FightPlayback DTO fields.
    let mut host_save = SimHost::new(2602);
    host_save.attach_game_data(Arc::clone(&gd));
    let _ = post_cmd(
        &mut host_save,
        make_new_game_cmd(
            2602,
            "gia_toc",
            Some("female"),
            Some("gia_toc_f"),
            Some("f_youth_minor_trung_low_0"),
        ),
    )?;
    let hash_before = host_save.sim_hash();
    let snap = post_cmd(&mut host_save, Command::SaveSnapshot)?;
    let ttd2_base64 = match snap {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };

    let mut host_load = SimHost::new(1);
    host_load.attach_game_data(Arc::clone(&gd));
    let loaded = post_cmd(
        &mut host_load,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    )?;
    assert!(matches!(loaded, Reply::WorldSummary(_)));
    assert_eq!(host_load.sim_hash(), hash_before);

    let pid: PersonId = host_load
        .session()
        .player_id
        .parse()
        .map_err(|_| "valid player_id after load".to_owned())?;
    let p = host_load
        .db()
        .people
        .get(pid)
        .ok_or_else(|| "player missing after load".to_owned())?;
    assert_eq!(
        p.extras.get("fighter_preset").and_then(Value::as_str),
        Some("gia_toc_f")
    );
    assert_eq!(
        p.portrait_path.as_deref(),
        Some("assets/portraits/type/f_youth_minor_trung_low_0.webp")
    );
    // Clear Turn-1 birth perk modal before running a practice duel (`T-125` modal guard).
    host_load.session_mut().pending_perk_offer.clear();

    let fight_reply = post_cmd(
        &mut host_load,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(77),
            opponent_tier: None,
            exclude_consumables: None,
        },
    )?;
    let pb = match fight_reply {
        Reply::FightPlayback(v) => v,
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    };
    assert_eq!(pb.side_a.is_player, Some(true));
    assert_eq!(pb.side_a.fighter_preset.as_deref(), Some("gia_toc_f"));
    assert_eq!(
        pb.side_a.portrait_path.as_deref(),
        Some("assets/portraits/type/f_youth_minor_trung_low_0.webp")
    );
    assert_eq!(pb.side_a.is_tribulation, Some(false));
    assert_eq!(pb.side_a.is_beast, Some(false));
    assert!(
        pb.side_a
            .root_elements
            .as_ref()
            .is_some_and(|els| !els.is_empty() && els.len() <= 3)
    );
    Ok(())
}

#[test]
fn settings_update_normalizes_painted_chibi_and_preserves_sim_hash() -> TestRes {
    let mut host = SimHost::new(4242);
    let initial_hash = host.sim_hash();

    let r1 = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: SettingsPatch {
                fighter_style: Some("chibi".to_owned()),
                ..SettingsPatch::default()
            },
        },
    )?;
    match r1 {
        Reply::Settings(s) => assert_eq!(s.fighter_style, "chibi"),
        other => return Err(format!("expected Settings, got {other:?}")),
    }
    assert_eq!(host.sim_hash(), initial_hash);

    // Legacy Godot `"painted"` alias normalizes to canonical `"style_c"`.
    let r2 = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: SettingsPatch {
                fighter_style: Some("painted".to_owned()),
                ..SettingsPatch::default()
            },
        },
    )?;
    match r2 {
        Reply::Settings(s) => assert_eq!(s.fighter_style, "style_c"),
        other => return Err(format!("expected Settings, got {other:?}")),
    }

    // Invalid style value preserves current setting.
    let _ = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: SettingsPatch {
                fighter_style: Some("chibi".to_owned()),
                ..SettingsPatch::default()
            },
        },
    )?;
    let r3 = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: SettingsPatch {
                fighter_style: Some("unsupported_style".to_owned()),
                ..SettingsPatch::default()
            },
        },
    )?;
    match r3 {
        Reply::Settings(s) => assert_eq!(s.fighter_style, "chibi"),
        other => return Err(format!("expected Settings, got {other:?}")),
    }
    assert_eq!(host.sim_hash(), initial_hash);
    Ok(())
}

fn base_person(raw_id: u32, name: &str) -> TestRes<(PersonId, PersonRecord)> {
    let pid = PersonId::from_raw(raw_id).ok_or_else(|| "nonzero person id".to_owned())?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        age: 25.0,
        realm_index: 2,
        level: 20,
        level_peak: 20,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 60.0,
            can_cot: 60.0,
            than_hon: 60.0,
            khi_van: 55.0,
            dao_tam: 60.0,
            mi_luc: 55.0,
            nghi_luc: 55.0,
        }),
        ..PersonRecord::default()
    };
    Ok((pid, rec))
}

#[test]
fn fighter_look_populates_cast_weapon_roots_ward_beast_and_tribulation_fields() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();

    // Side A: legacy player (missing extras["fighter_preset"]) with phi_kiem sword + Golden Bell ward + 3 roots.
    let (pid_a, mut player) = base_person(1, "Lăng Hồng Tiêu")?;
    player.is_player = true;
    player.cast_key = Some("lang_hong_tieu".to_owned());
    player.origin = Some("tan_tu".to_owned());
    player.gender = Some("female".to_owned());
    player.linh_can = Some(json!({
        "elements": {"hoa": 85.0, "kim": 40.0, "tho": 20.0},
        "variants": {"loi": 70.0}
    }));

    let sword_id = ItemId::from_raw(10).ok_or_else(|| "item id 10".to_owned())?;
    db.upsert_item(
        sword_id,
        ItemRecord {
            id: sword_id.to_string(),
            owner_id: Some(player.id.clone()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            tier: Some(2),
            ..ItemRecord::default()
        },
    );
    let bell_id = ItemId::from_raw(11).ok_or_else(|| "item id 11".to_owned())?;
    db.upsert_item(
        bell_id,
        ItemRecord {
            id: bell_id.to_string(),
            owner_id: Some(player.id.clone()),
            kind: Some("artifact".to_owned()),
            base: Some("chuong".to_owned()),
            tier: Some(2),
            ..ItemRecord::default()
        },
    );
    player.equipped = Some(json!({
        "weapon": sword_id.to_string(),
        "ward_gear": bell_id.to_string()
    }));
    db.upsert_person(pid_a, player.clone());

    // Side B: Spirit Beast (`bach_ho_vuong`) with frost ward.
    let (pid_b, mut beast) = base_person(2, "Bạch Hổ Vương")?;
    beast.is_beast = true;
    beast.species = Some("bach_ho_vuong".to_owned());
    beast.linh_can = Some(json!({"elements": {"kim": 90.0}, "variants": {"bang": 75.0}}));
    let frost_item_id = ItemId::from_raw(12).ok_or_else(|| "item id 12".to_owned())?;
    db.upsert_item(
        frost_item_id,
        ItemRecord {
            id: frost_item_id.to_string(),
            owner_id: Some(beast.id.clone()),
            kind: Some("artifact".to_owned()),
            wards: Some(json!([{"id": "ice-glacier-shell"}])),
            ..ItemRecord::default()
        },
    );
    beast.equipped = Some(json!({"ward_gear": frost_item_id.to_string()}));
    db.upsert_person(pid_b, beast.clone());

    let session = SessionState {
        player_id: player.id.clone(),
        ..SessionState::default()
    };

    let pb = run_live_practice_fight(
        "f_r1_1".to_owned(),
        Some(&beast.id),
        9001,
        &session,
        &db,
        &gd,
    )?;
    assert_eq!(pb.side_a.cast_key.as_deref(), Some("lang_hong_tieu"));
    assert_eq!(pb.side_a.gender.as_deref(), Some("female"));
    assert_eq!(pb.side_a.is_player, Some(true));
    assert_eq!(pb.side_a.is_beast, Some(false));
    assert_eq!(pb.side_a.is_tribulation, Some(false));
    // Legacy player without extras["fighter_preset"] infers tan_tu_f from origin + gender.
    assert_eq!(pb.side_a.fighter_preset.as_deref(), Some("tan_tu_f"));
    assert_eq!(pb.side_a.weapon_type.as_deref(), Some("sword"));
    assert_eq!(
        pb.side_a.root_elements.as_deref(),
        Some(&["hoa".to_owned(), "loi".to_owned(), "kim".to_owned()][..])
    );
    assert_eq!(pb.side_a.ward_style_hint.as_deref(), Some("brass_bell"));

    assert_eq!(pb.side_b.is_player, Some(false));
    assert_eq!(pb.side_b.is_beast, Some(true));
    assert_eq!(pb.side_b.species.as_deref(), Some("bach_ho_vuong"));
    assert_eq!(pb.side_b.boss_id.as_deref(), Some("bach_ho_vuong"));
    assert_eq!(pb.side_b.is_tribulation, Some(false));
    assert_eq!(pb.side_b.fighter_preset, None);
    assert_eq!(pb.side_b.weapon_type, None);
    assert_eq!(
        pb.side_b.root_elements.as_deref(),
        Some(&["kim".to_owned(), "bang".to_owned()][..])
    );
    assert_eq!(pb.side_b.ward_style_hint.as_deref(), Some("frost_aegis"));

    // Spectator tribulation replay populates is_tribulation = Some(true) & boss_id = Some("tk_huyen_bang_loi").
    let mut host = SimHost::new(9002);
    host.attach_game_data(Arc::clone(&gd));
    host.db_mut().upsert_person(pid_a, player.clone());
    let mut obs = OrdMap::new();
    obs.insert(
        "replay_descriptors".to_owned(),
        json!([{
            "replay_id": "trib_replay_1",
            "a_id": player.id,
            "b_id": "tk_huyen_bang_loi",
            "tribulation_boss_id": "tk_huyen_bang_loi",
            "is_tribulation": true,
            "fight_seed": 12345,
            "build_b": {
                "name": "Huyền Băng Lôi",
                "realm_index": 2,
                "stage": 3,
                "level": 30
            }
        }]),
    );
    host.db_mut().world.w_observer_state = Some(obs);

    let replay = post_cmd(
        &mut host,
        Command::ReplaySpectatorFight {
            replay_id: "trib_replay_1".to_owned(),
        },
    )?;
    let trib_pb = match replay {
        Reply::FightPlayback(v) => v,
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    };
    assert_eq!(trib_pb.side_a.is_tribulation, Some(false));
    assert_eq!(trib_pb.side_b.is_tribulation, Some(true));
    assert_eq!(trib_pb.side_b.boss_id.as_deref(), Some("tk_huyen_bang_loi"));
    assert_eq!(trib_pb.side_b.is_beast, Some(false));
    assert!(post_view(&mut host, ViewReq::Settings).is_ok());
    Ok(())
}

#[test]
fn ward_look_matches_word_boundaries_and_avoids_phuong_talisman_false_positive() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid_a, mut player) = base_person(1, "Lăng Hồng Tiêu")?;
    player.is_player = true;
    let (pid_b, mut foe) = base_person(2, "Sở Ngọc Hồ")?;
    db.upsert_person(pid_b, foe.clone());

    let cases = [
        ("phuong_hoang_ward", false, Some("brass_bell")),
        ("thanh_phu_ward", true, Some("talisman")),
        ("talisman_ward", true, Some("talisman")),
        ("iron_fu_ward", true, Some("talisman")),
        ("kim_cuong_ward", true, Some("talisman")),
    ];

    for (idx, (ward_id, expect_talisman, expected_hint)) in cases.into_iter().enumerate() {
        let item_id = ItemId::from_raw(100 + idx as u32).ok_or_else(|| "item id".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(player.id.clone()),
                kind: Some("artifact".to_owned()),
                wards: Some(json!([{"id": ward_id}])),
                ..ItemRecord::default()
            },
        );
        player.equipped = Some(json!({"ward_gear": item_id.to_string()}));
        db.upsert_person(pid_a, player.clone());
        foe.equipped = None;
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: player.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            format!("f_ward_tok_{idx}"),
            Some(&foe.id),
            9100 + idx as u64,
            &session,
            &db,
            &gd,
        )?;
        let hint = pb.side_a.ward_style_hint.as_deref();
        if expect_talisman {
            assert_eq!(hint, Some("talisman"), "{ward_id} should map to talisman");
        } else {
            assert_ne!(
                hint,
                Some("talisman"),
                "{ward_id} must not misclassify as talisman"
            );
        }
        assert_eq!(hint, expected_hint, "{ward_id} unexpected ward hint");
    }
    Ok(())
}
