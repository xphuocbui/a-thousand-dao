//! Wave 4A Lane 2 (`T-024`) integration tests:
//! - Authoritative `BreakthroughQuoteDto` on `CharacterView` (real odds, `+5pp` talisman bonus,
//!   `burn_age_cost`, Cap #23 retry/combined odds, `6/10` soft-knee & overflow backlash mitigation,
//!   lethal Heart Demon warning, `tinh_that` pavilion & co-located protector quotes).
//! - Real Tribulation `result_waves` + stored `replay_fight_id` persistence & playback fetch.
//! - Fatal Tribulation routing to `LifeOver` modal + `post_death` Succession.
//! - Sanctuary mitigation & bonus rest pulses strictly gated on `is_peak_realm` + affordability.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    CharacterView, Command, PendingModalPayload, Reply, TribulationDetailView, ViewReq, WireError,
    WireRequest,
};
use sim_core::{IdKey, ItemId, PersonId, PlaceId, TieId};
use sim_data::records_world::TieRecord;
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord,
};
use sim_rules::cultivation::attempt::burn_cost;
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

type Res = Result<(), String>;

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn view(host: &mut SimHost, view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or(ItemId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}
fn tid(n: u32) -> TieId {
    TieId::from_raw(n).unwrap_or(TieId::new(NonZeroU32::MIN))
}

fn host_at_bottleneck(
    seed: u64,
    realm: i64,
    trib_on: bool,
) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let place: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Jade Pavilion Peak", "kind": "town", "market": true, "density": 5.0,
        "qi": {"shares": {"moc": 30.0, "hoa": 30.0, "kim": 20.0, "thuy": 10.0, "tho": 10.0}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);

    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let tv = sim_rules::cultivation::ladder::bar_cost(&g, realm) + 250.0;
    let p1: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Lin Mo", "alive": true, "is_player": true,
        "age": 32.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
        "tu_vi": tv, "vitality": 1.0, "tam_ma": 10.0,
        "location_id": "l1", "home_id": "l1",
        "linh_can": {"elements": {"kim": 80.0, "moc": 75.0, "hoa": 75.0, "thuy": 70.0, "tho": 65.0}},
        "thien_phu": {"ngo_tinh": 70.0, "can_cot": 70.0, "than_hon": 70.0, "khi_van": 65.0,
                      "dao_tam": 70.0, "mi_luc": 50.0, "nghi_luc": 60.0}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(1), p1);
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        100_000.0,
        &MoneyCause::Custom("t024".into()),
    );

    let s = host.session_mut();
    s.player_id = "p1".to_owned();
    s.playthrough_mode = "continue".to_owned();
    s.playthrough_status = "active".to_owned();
    s.tribulation_enabled = trib_on;
    Ok((host, g))
}

fn add_item(host: &mut SimHost, n: u32, raw: Value) -> Result<(), String> {
    let mut rec: ItemRecord = serde_json::from_value(raw).map_err(|e| e.to_string())?;
    rec.id = format!("i{n}");
    host.db_mut().upsert_item(iid(n), rec);
    host.db_mut().rebuild_indices();
    Ok(())
}

fn install_tinh_that(host: &mut SimHost, refinement: i64, owner_sect: Option<&str>) {
    let gp = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tinh_that".to_owned(),
        stage: 3,
        standing_state: "intact".to_owned(),
        refinement,
        founder_sect_id: owner_sect.map(str::to_owned),
        custom_name_en: Some("Cloud Calm Pavilion".to_owned()),
        ..GreatProjectRecord::default()
    };
    host.db_mut().great_projects.insert("l1".to_owned(), gp);
}

#[test]
fn t024_character_view_emits_authoritative_breakthrough_quote_and_soft_knee() -> Res {
    let (mut host, g) = host_at_bottleneck(42_024, 0, false)?;
    // Give player a matching Foundation Establishment breakthrough pill (rank 2) + Cap #23 node.
    add_item(
        &mut host,
        10,
        json!({
            "name": "Foundation Pill", "kind": "pill", "template_id": "truc_co_dan",
            "owner_id": "p1", "qty": 2.0, "grade": 1, "quality": 2, "is_bt": true
        }),
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.tree_nodes = vec![7790];
        p.capabilities = Some(json!([23]));
    }
    install_tinh_that(&mut host, 2, Some("s99"));
    // Add co-located Dao Lu protector `p2`.
    let p2: PersonRecord = serde_json::from_value(json!({
        "id": "p2", "name": "Su Qing", "alive": true, "age": 30.0,
        "realm_index": 1, "level": 15, "location_id": "l1", "home_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(2), p2);
    let tie: TieRecord = serde_json::from_value(json!({
        "id": "t1", "a": "p1", "b": "p2", "pin": {"dao_lu": true}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_tie(tid(1), tie);
    host.db_mut().rebuild_indices();

    let Reply::CharacterDetail(cv) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail".into());
    };
    let q = cv
        .breakthrough_quote
        .as_deref()
        .ok_or("missing breakthrough_quote on realm 0 bottleneck character")?;

    assert!(q.at_bottleneck, "player at bottleneck must report true");
    assert!(
        q.is_pill,
        "matching truc_co_dan pill must enable pill quote"
    );
    assert_eq!(q.pill_id.as_deref(), Some("i10"));
    assert_eq!(q.pill_rank, 2);
    assert!(
        (q.talisman_bonus_pp - 5.0).abs() < 1e-6,
        "base Pha Canh talisman bonus must be +5.0pp, got {}",
        q.talisman_bonus_pp
    );
    assert!(
        q.chance_with_talisman_pct > q.chance_pct || q.chance_pct >= 99.9,
        "chance_with_talisman_pct ({}) must exceed chance_pct ({})",
        q.chance_with_talisman_pct,
        q.chance_pct
    );
    assert!(
        q.chance_pct > q.bare_chance_pct,
        "pill chance ({}) must exceed bare chance ({})",
        q.chance_pct,
        q.bare_chance_pct
    );
    assert!(
        (q.soft_knee_pp - 6.0).abs() < 1e-6 && (q.ceiling_pp - 10.0).abs() < 1e-6,
        "soft knee must be 6/10 pp, got {}/{}",
        q.soft_knee_pp,
        q.ceiling_pp
    );
    let expected_burn = burn_cost(host.db().people.get(pid(1)).ok_or("p1 missing")?, &g);
    assert!(
        (q.burn_age_cost - expected_burn).abs() < 1e-6 && q.burn_age_cost >= 10.0,
        "burn_age_cost ({}) must match sim_rules burn_cost ({})",
        q.burn_age_cost,
        expected_burn
    );
    assert!(
        q.burn_life_available,
        "Cap #23 node 7790 with ample lifespan must unlock burn_life_available"
    );
    assert!(
        q.retry_chance_pct > 0.0,
        "retry_chance_pct must be positive"
    );
    assert!(
        q.combined_chance_pct >= q.chance_pct,
        "combined_chance_pct ({}) must be >= chance_pct ({})",
        q.combined_chance_pct,
        q.chance_pct
    );
    assert!(q.pavilion_active && q.pavilion_affordable);
    assert_eq!(q.pavilion_label.as_deref(), Some("Cloud Calm Pavilion"));
    assert!(
        q.pavilion_backlash_mult < 1.0,
        "tinh_that pavilion must reduce backlash_mult below 1.0, got {}",
        q.pavilion_backlash_mult
    );
    assert_eq!(q.protector_name.as_deref(), Some("Su Qing"));
    assert!((q.protector_tu_vi_loss_mult - 0.70).abs() < 1e-6);
    assert!((q.protector_tam_ma_gain_mult - 0.70).abs() < 1e-6);

    // Push tam_ma near lethal threshold (90.0) and verify lethal warning flips true.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.tam_ma = 88.0;
    }
    let Reply::CharacterDetail(cv_lethal) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (lethal)".into());
    };
    let ql = cv_lethal
        .breakthrough_quote
        .as_deref()
        .ok_or("missing breakthrough_quote (lethal)")?;
    assert!(
        ql.projected_fail_tam_ma >= ql.lethal_threshold,
        "projected_fail_tam_ma ({}) must reach lethal_threshold ({})",
        ql.projected_fail_tam_ma,
        ql.lethal_threshold
    );
    assert!(
        ql.failure_is_lethal && ql.lethal_chance_pct > 0.0,
        "high tam_ma must flag failure_is_lethal & positive lethal_chance_pct"
    );

    // Peak realm (4) has no next standard realm breakthrough -> quote is None.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 4;
    }
    let Reply::CharacterDetail(cv_peak) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (peak)".into());
    };
    assert!(
        cv_peak.breakthrough_quote.is_none(),
        "peak realm 4 must not emit a standard breakthrough_quote"
    );
    Ok(())
}

#[test]
fn t024_tribulation_persists_real_result_waves_and_stored_replay_fight_id() -> Res {
    let (mut host, g) = host_at_bottleneck(77_024, 2, true)?;
    let bar_tv = sim_rules::cultivation::ladder::bar_cost(&g, 2) + 250.0;
    add_item(
        &mut host,
        11,
        json!({
            "name": "Nascent Pill", "kind": "pill", "template_id": "hoa_anh_dan",
            "owner_id": "p1", "qty": 20.0, "grade": 3, "quality": 3, "is_bt": true
        }),
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.tam_ma = 0.0;
        p.failed_pills = 40;
    }
    let mut triggered = false;
    for _ in 0..20 {
        let ack = cmd(
            &mut host,
            Command::AttemptBreakthrough {
                pill_item_id: Some("i11".to_owned()),
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: Some(false),
            },
        );
        assert!(
            matches!(ack, Reply::ActionAck { .. }),
            "expected ActionAck for realm 2->3 breakthrough attempt, got {ack:?}"
        );
        if host
            .db()
            .people
            .get(pid(1))
            .is_some_and(|p| p.extras.contains_key("last_tribulation_result"))
        {
            triggered = true;
            break;
        }
        // Reset bottleneck bar + heart demon if the pre-tribulation pill roll missed.
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.tu_vi = bar_tv;
            p.tam_ma = 0.0;
            p.alive = true;
        }
        host.session_mut().life_over = false;
        host.session_mut().pending_event = Value::Null;
    }
    assert!(
        triggered,
        "realm 2->3 breakthrough must trigger Heavenly Tribulation within 20 attempts"
    );

    let Reply::TribulationDetail(td) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail".into());
    };
    let waves = td
        .result_waves
        .as_ref()
        .ok_or("TribulationDetail.result_waves must be populated after tribulation")?;
    assert!(
        !waves.is_empty(),
        "result_waves must contain at least 1 real wave record"
    );
    let w1 = &waves[0];
    assert_eq!(w1.wave, 1);
    assert!(!w1.boss_id.is_empty(), "wave boss_id must be non-empty");
    assert!(!w1.boss_name.is_empty(), "wave boss_name must be non-empty");
    assert!(w1.hp_max > 0.0 && w1.qi_max > 0.0, "wave pools must be > 0");
    assert!(
        w1.seconds >= 0.0,
        "wave seconds must be finite non-negative"
    );
    assert!(
        ["victory", "ko", "time", "flight", "failed"].contains(&w1.ending.as_str()),
        "unexpected wave ending: {}",
        w1.ending
    );

    let fid = td
        .replay_fight_id
        .clone()
        .or_else(|| w1.replay_fight_id.clone())
        .ok_or("tribulation must persist a stored replay_fight_id")?;
    assert!(
        fid.starts_with("trib_"),
        "stored tribulation replay id should use trib_ prefix, got {fid}"
    );
    let pb_reply = view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(fid.clone()),
        },
    );
    let Reply::FightPlayback(pb) = pb_reply else {
        return Err(format!(
            "expected FightPlayback for {fid}, got {pb_reply:?}"
        ));
    };
    assert_eq!(pb.fight_id, fid);
    assert_eq!(pb.side_b.is_tribulation, Some(true));
    assert!(
        !pb.log_rows.is_empty(),
        "stored tribulation FightPlayback must include real combat log rows"
    );
    Ok(())
}

#[test]
fn t024_fatal_tribulation_routes_to_life_over_and_post_death_succession() -> Res {
    let (mut host, _g) = host_at_bottleneck(99_024, 4, true)?;
    // Strip stats & vitality low so the Ascension Crucible is decisively fatal on Wave 1.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.vitality = 0.25;
        p.tam_ma = 40.0;
        p.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
            ngo_tinh: 10.0,
            can_cot: 10.0,
            than_hon: 10.0,
            khi_van: 10.0,
            dao_tam: 10.0,
            mi_luc: 10.0,
            nghi_luc: 10.0,
        });
    }
    let ack = cmd(&mut host, Command::AttemptAscension);
    assert!(
        matches!(ack, Reply::ActionAck { .. }),
        "expected ActionAck for AttemptAscension, got {ack:?}"
    );

    assert!(
        host.session().life_over,
        "fatal Ascension tribulation must set session.life_over = true"
    );
    let Reply::TribulationDetail(td) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail after fatal ascension".into());
    };
    assert_eq!(td.last_survived, Some(false));
    assert_eq!(td.last_fatal, Some(true));
    assert!(td.fatal_wave.is_some(), "fatal_wave must be recorded");
    assert!(td.fatal_boss_id.is_some(), "fatal_boss_id must be recorded");
    let waves = td
        .result_waves
        .as_ref()
        .ok_or("fatal tribulation must still persist result_waves")?;
    assert!(
        waves.iter().any(|w| !w.cleared),
        "fatal tribulation must record the uncleared lethal wave"
    );

    let Reply::PendingModal(pm) = view(&mut host, ViewReq::PendingModal) else {
        return Err("expected PendingModal".into());
    };
    assert!(
        matches!(pm.payload, PendingModalPayload::LifeOver { .. }),
        "fatal tribulation must surface PendingModalPayload::LifeOver, got {:?}",
        pm.payload
    );

    let Reply::SuccessionDetail(sd) = view(&mut host, ViewReq::SuccessionDetail) else {
        return Err("expected SuccessionDetail".into());
    };
    assert!(
        sd.post_death,
        "SuccessionDetail.post_death must be true after fatal tribulation"
    );
    Ok(())
}

#[test]
fn t024_sanctuary_gated_strictly_on_is_peak_realm_and_affordability() -> Res {
    // Non-peak Realm 2 with an active funded tinh_that pavilion: Sanctuary MUST NOT apply.
    let (mut host, _g) = host_at_bottleneck(11_024, 2, true)?;
    install_tinh_that(&mut host, 3, Some("s99"));

    let Reply::TribulationDetail(td_r2) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail (realm 2)".into());
    };
    assert_eq!(td_r2.is_peak_realm, Some(false));
    assert_eq!(td_r2.sanctuary_prep_mult, Some(1.0));
    assert_eq!(td_r2.sanctuary_fee_lt, Some(0.0));
    assert_eq!(td_r2.sanctuary_affordable, Some(false));
    assert_eq!(td_r2.bonus_rest_pulses, Some(0));

    // Peak Realm 4 at the same funded tinh_that pavilion: Sanctuary MUST apply.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 4;
    }
    let Reply::TribulationDetail(td_r4_funded) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail (realm 4 funded)".into());
    };
    assert_eq!(td_r4_funded.is_peak_realm, Some(true));
    assert_eq!(td_r4_funded.sanctuary_affordable, Some(true));
    assert!(
        td_r4_funded.sanctuary_prep_mult.unwrap_or(1.0) > 1.0,
        "funded peak realm at tinh_that must get sanctuary_prep_mult > 1.0, got {:?}",
        td_r4_funded.sanctuary_prep_mult
    );
    assert!(
        td_r4_funded.bonus_rest_pulses.unwrap_or(0) > 0,
        "funded peak realm at tinh_that must get bonus_rest_pulses > 0, got {:?}",
        td_r4_funded.bonus_rest_pulses
    );

    // Drain Linh Thach below sanctuary_fee_lt -> sanctuary_prep_mult must revert to 1.0.
    let fee = td_r4_funded.sanctuary_fee_lt.unwrap_or(0.0);
    if fee > 0.0 {
        let bal = host.db().ledger.person_balance(pid(1));
        if bal > 0.0 {
            let _ = host.db_mut().ledger.burn(
                &Holder::Player,
                bal,
                &MoneyCause::Custom("drain".into()),
            );
        }
        let Reply::TribulationDetail(td_r4_broke) = view(&mut host, ViewReq::TribulationDetail)
        else {
            return Err("expected TribulationDetail (realm 4 unfunded)".into());
        };
        assert_eq!(td_r4_broke.is_peak_realm, Some(true));
        assert_eq!(td_r4_broke.sanctuary_affordable, Some(false));
        assert_eq!(td_r4_broke.sanctuary_prep_mult, Some(1.0));
        assert_eq!(td_r4_broke.bonus_rest_pulses, Some(0));
    }
    Ok(())
}

#[test]
fn t024_backward_compatible_json_omitting_new_optional_fields() -> Res {
    let (mut host, _g) = host_at_bottleneck(55_024, 2, true)?;
    let Reply::CharacterDetail(cv) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail".into());
    };
    let mut cv_json = serde_json::to_value(&cv).map_err(|e| e.to_string())?;
    if let Some(obj) = cv_json.as_object_mut() {
        obj.remove("breakthrough_quote");
        obj.remove("combat_sustain");
        obj.remove("combat_talisman_cap");
    }
    let decoded_cv: CharacterView = serde_json::from_value(cv_json).map_err(|e| e.to_string())?;
    assert!(decoded_cv.breakthrough_quote.is_none());
    assert!(decoded_cv.combat_sustain.is_none());
    assert!(decoded_cv.combat_talisman_cap.is_none());

    let Reply::TribulationDetail(td) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail".into());
    };
    let mut td_json = serde_json::to_value(&td).map_err(|e| e.to_string())?;
    if let Some(obj) = td_json.as_object_mut() {
        for key in [
            "is_peak_realm",
            "sanctuary_affordable",
            "pavilion_affordable",
            "result_waves",
            "last_survived",
            "last_fatal",
            "fatal_wave",
            "fatal_boss_id",
        ] {
            obj.remove(key);
        }
    }
    let decoded_td: TribulationDetailView =
        serde_json::from_value(td_json).map_err(|e| e.to_string())?;
    assert!(decoded_td.is_peak_realm.is_none());
    assert!(decoded_td.result_waves.is_none());
    Ok(())
}

/// Equips a strong realm-3/4 combat kit so tribulation waves are survived deterministically.
fn equip_tribulation_survivor_kit(
    host: &mut SimHost,
    gd: &GameData,
    realm: i64,
) -> Result<(), String> {
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.vitality = 1.0;
        p.tam_ma = 0.0;
        p.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
            ngo_tinh: 100.0,
            can_cot: 100.0,
            than_hon: 100.0,
            khi_van: 100.0,
            dao_tam: 100.0,
            mi_luc: 70.0,
            nghi_luc: 100.0,
        });
        p.linh_can = Some(json!({
            "elements": {"kim": 100.0, "moc": 100.0, "hoa": 100.0, "thuy": 100.0, "tho": 100.0}
        }));
        p.extras.insert(
            "known_arts".to_owned(),
            json!([
                "a-branch-in-spring",
                "aftershock-slam",
                "a-thousand-sleeves",
                "a-thousand-washings"
            ]),
        );
        p.known_diagrams = vec![json!("truong_xa")];
        p.extras
            .insert("diagram_levels".to_owned(), json!({"truong_xa": 5}));
        let diag: sim_data::records_entities::PersonDiagramRecord = serde_json::from_value(json!({
            "id": "truong_xa",
            "level": 5,
            "lay": true,
            "lay_mode": "always",
            "slots": [
                {"art_id": "a-branch-in-spring"},
                {"art_id": "aftershock-slam"},
                {"art_id": "a-thousand-sleeves"},
                {"art_id": "a-thousand-washings"}
            ]
        }))
        .map_err(|e| e.to_string())?;
        p.diagram = Some(diag.clone());
        p.diagram_preset_foreseen = Some(diag);
        p.main_tech = Some("t_asc".to_owned());
        let tech: sim_data::records_entities::PersonTechRecord = serde_json::from_value(json!({
            "id": "t_asc",
            "layer": 9,
            "def": {
                "tech_id": "t_asc",
                "name": "Nine Heavens Sovereign Canon",
                "tier": 5,
                "tech_kind": "main",
                "layers": 9,
                "abilities": [
                    {"ability_id": "a-branch-in-spring", "unlock_layer": 1.0},
                    {"ability_id": "aftershock-slam", "unlock_layer": 1.0},
                    {"ability_id": "a-thousand-sleeves", "unlock_layer": 1.0},
                    {"ability_id": "a-thousand-washings", "unlock_layer": 1.0}
                ],
                "bonuses": [
                    {"stat": "khi_huyet_pct", "value": 4000.0},
                    {"stat": "linh_luc_pct", "value": 4000.0},
                    {"stat": "defense_pct", "value": 2000.0},
                    {"stat": "body_shield_pct", "value": 100.0},
                    {"stat": "ward_efficiency_pct", "value": 500.0},
                    {"stat": "attack_pct", "value": 400.0},
                    {"stat": "damage_more", "value": 300.0},
                    {"stat": "crit_chance_pct", "value": 90.0},
                    {"stat": "crit_damage_pct", "value": 300.0},
                    {"stat": "art_speed_pct", "value": 200.0},
                    {"stat": "health_regen_pct", "value": 50.0},
                    {"stat": "linh_luc_regen_pct", "value": 100.0},
                    {"stat": "evade_pct", "value": 40.0}
                ],
                "effects": ["Crane Stance"]
            }
        }))
        .map_err(|e| e.to_string())?;
        p.techniques.insert("t_asc".to_owned(), tech);
    }
    let weapon_base = gd
        .combat_bases
        .iter()
        .find(|(_, _, b)| b.roles.iter().any(|r| r == "weapon"))
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_default();
    let armor_base = gd
        .combat_bases
        .iter()
        .find(|(_, _, b)| b.roles.iter().any(|r| r == "ward_gear" || r == "body_gear"))
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_default();
    let grade = (realm + 1).clamp(1, 5);
    add_item(
        host,
        80,
        json!({
            "name": "Sovereign Blade", "kind": "artifact", "base": weapon_base, "slot": "weapon",
            "owner_id": "p1", "grade": grade, "rarity": 4, "equipped": true,
            "attack": 50000.0,
            "bonuses": [{"stat": "attack_pct", "value": 400.0}, {"stat": "khi_huyet_max_pct", "value": 400.0}]
        }),
    )?;
    add_item(
        host,
        81,
        json!({
            "name": "Sovereign Mail", "kind": "artifact", "base": armor_base, "slot": "armour",
            "owner_id": "p1", "grade": grade, "rarity": 4, "equipped": true,
            "defense": 50000.0,
            "bonuses": [{"stat": "defense_pct", "value": 400.0}, {"stat": "khi_huyet_max_pct", "value": 400.0}]
        }),
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.equipped = Some(json!({
            "weapon": "i80",
            "armour": "i81"
        }));
        let mut eq = sim_core::OrdMap::new();
        eq.insert("weapon".to_owned(), "i80".to_owned());
        eq.insert("armour".to_owned(), "i81".to_owned());
        p.equip_slots = Some(eq);
    }
    Ok(())
}

/// 1:1 regression for `T-024-P1-01` (`RC-W4R5-01`): surviving the 4-wave Ascension Crucible
/// sets `life_over = true` & `alive = false` (ascended), so `TribulationDetailView` MUST emit
/// `last_survived == Some(true)` and `last_fatal == Some(false)` (never `Some(true)`!).
#[test]
fn t024_ascension_victory_sets_survived_true_and_fatal_false() -> Res {
    let (mut host, g) = host_at_bottleneck(101_024, 4, true)?;
    install_tinh_that(&mut host, 3, Some("s99"));
    equip_tribulation_survivor_kit(&mut host, &g, 4)?;

    let ack = cmd(&mut host, Command::AttemptAscension);
    assert!(
        matches!(ack, Reply::ActionAck { .. }),
        "expected ActionAck for AttemptAscension victory, got {ack:?}"
    );
    let p = host.db().people.get(pid(1)).ok_or("p1 missing")?;
    assert!(host.session().life_over, "ascension must end mortal life");
    assert!(!p.alive, "ascended character is no longer mortal/alive");
    assert_eq!(
        p.extras.get("ascended").and_then(Value::as_bool),
        Some(true),
        "overpowered kit must survive Ascension Crucible"
    );

    let Reply::TribulationDetail(td) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail after ascension victory".into());
    };
    assert_eq!(td.last_survived, Some(true));
    assert_eq!(
        td.last_fatal,
        Some(false),
        "Ascension victory must emit last_fatal == Some(false), never Some(true)"
    );
    assert_eq!(td.fatal_wave, None);
    assert_eq!(td.fatal_boss_id, None);
    Ok(())
}

/// 1:1 regression for `T-024-P1-02` (`RC-W4R5-01`): surviving Realm 3->4 (`nguyen_anh_to_hoa_than`)
/// advances `realm_index` to 4 while `pending_tribulation_reward` is open. `TribulationDetailView`
/// MUST bind the completed 3->4 step (3 waves, `is_peak_realm == Some(false)`, zero Sanctuary leak),
/// then transition cleanly to Peak Realm 4 after `ChooseTribulationReward`.
#[test]
fn t024_post_survival_realm3_to_4_binds_completed_step_and_blocks_sanctuary_leak() -> Res {
    let (mut host, g) = host_at_bottleneck(202_024, 3, true)?;
    let bar_tv = sim_rules::cultivation::ladder::bar_cost(&g, 3) + 250.0;
    install_tinh_that(&mut host, 3, Some("s99"));
    equip_tribulation_survivor_kit(&mut host, &g, 3)?;
    add_item(
        &mut host,
        12,
        json!({
            "name": "Soul Transformation Pill", "kind": "pill", "template_id": "hoa_than_dan",
            "owner_id": "p1", "qty": 30.0, "grade": 4, "quality": 3, "is_bt": true
        }),
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.failed_pills = 40;
        p.has_insight = Some(true);
        // Also seed a stale non-peak extras pulse key to verify `RC-W4R5-05` ignores it.
        p.extras
            .insert("sanctuary_bonus_rest_pulses".to_owned(), json!(5));
    }

    let mut survived_3_to_4 = false;
    for _ in 0..30 {
        let ack = cmd(
            &mut host,
            Command::AttemptBreakthrough {
                pill_item_id: Some("i12".to_owned()),
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: Some(false),
            },
        );
        assert!(
            matches!(ack, Reply::ActionAck { .. }),
            "expected ActionAck for realm 3->4 breakthrough, got {ack:?}"
        );
        if host
            .db()
            .people
            .get(pid(1))
            .is_some_and(|p| p.realm_index == 4)
        {
            survived_3_to_4 = true;
            break;
        }
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.tu_vi = bar_tv;
            p.tam_ma = 0.0;
            p.vitality = 1.0;
            p.alive = true;
        }
        host.session_mut().life_over = false;
        host.session_mut().pending_event = Value::Null;
    }
    assert!(
        survived_3_to_4,
        "realm 3->4 breakthrough + tribulation must survive within 30 attempts"
    );

    let Reply::TribulationDetail(td) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail while reward pending".into());
    };
    assert!(td.pending, "pending_tribulation_reward must be active");
    assert_eq!(td.current_realm_index, 3);
    assert_eq!(td.target_realm_index, 4);
    assert_eq!(
        td.strike_waves, 3,
        "must bind 3-wave 3->4 step, not 4-wave Ascension"
    );
    assert_eq!(td.result_waves.as_ref().map(Vec::len), Some(3));
    assert_eq!(td.is_peak_realm, Some(false));
    assert_eq!(td.sanctuary_prep_mult, Some(1.0));
    assert_eq!(td.bonus_rest_pulses, Some(0));
    assert_eq!(td.sanctuary_fee_lt, Some(0.0));
    assert_eq!(td.sanctuary_affordable, Some(false));
    assert!(
        td.prep_notes.iter().all(|n| !n.contains("Ascension")),
        "completed 3->4 step must not mention Ascension in prep_notes: {:?}",
        td.prep_notes
    );

    // Choose a reward to clear pending -> view cleanly transitions to Peak Realm 4.
    let reward_id = td
        .rewards
        .first()
        .map(|r| r.reward_id.clone())
        .ok_or("pending tribulation must offer at least one reward")?;
    let choose_ack = cmd(&mut host, Command::ChooseTribulationReward { reward_id });
    assert!(
        matches!(choose_ack, Reply::ActionAck { .. }),
        "ChooseTribulationReward failed: {choose_ack:?}"
    );
    let Reply::TribulationDetail(td_after) = view(&mut host, ViewReq::TribulationDetail) else {
        return Err("expected TribulationDetail after reward pick".into());
    };
    assert!(!td_after.pending);
    assert_eq!(td_after.current_realm_index, 4);
    assert_eq!(td_after.is_peak_realm, Some(true));
    assert_eq!(td_after.strike_waves, 4);
    assert!(td_after.sanctuary_prep_mult.unwrap_or(1.0) > 1.0);
    Ok(())
}

/// 1:1 regression for `T-024-P1-03` (`RC-W4R5-02`): `BreakthroughQuoteDto` must honor spent
/// `talisman_used` / `breakthrough_talisman_used:{realm}` AND match `turn_cult_bt.rs:302-304`'s
/// Cap #22 + talisman `(base_with_tal - tau).max(0.0)` + `s_guard_tal` lower-clamp math.
#[test]
fn t024_breakthrough_quote_respects_talisman_used_and_cap22_lower_clamp() -> Res {
    let (mut host, g) = host_at_bottleneck(303_024, 0, false)?;
    add_item(
        &mut host,
        10,
        json!({
            "name": "Foundation Pill", "kind": "pill", "template_id": "truc_co_dan",
            "owner_id": "p1", "qty": 2.0, "grade": 1, "quality": 2, "is_bt": true
        }),
    )?;

    // Subcase A1: `talisman_used = Some(true)` suppresses +5pp on `chance_with_talisman_pct`.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.talisman_used = Some(true);
    }
    let Reply::CharacterDetail(cv_a1) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (A1)".into());
    };
    let q_a1 = cv_a1
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (A1)")?;
    assert_eq!(cv_a1.bt_talisman_used, Some(true));
    assert!(
        (q_a1.chance_with_talisman_pct - q_a1.chance_pct).abs() < 1e-6,
        "spent talisman_used must make chance_with_talisman_pct ({}) == chance_pct ({})",
        q_a1.chance_with_talisman_pct,
        q_a1.chance_pct
    );

    // Subcase A2: `extras["breakthrough_talisman_used:0"] = true` alone also suppresses +5pp.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.talisman_used = Some(false);
        p.extras
            .insert("breakthrough_talisman_used:0".to_owned(), json!(true));
    }
    let Reply::CharacterDetail(cv_a2) = view(
        &mut host,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (A2)".into());
    };
    let q_a2 = cv_a2
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (A2)")?;
    assert_eq!(cv_a2.bt_talisman_used, Some(true));
    assert!(
        (q_a2.chance_with_talisman_pct - q_a2.chance_pct).abs() < 1e-6,
        "breakthrough_talisman_used:0 must suppress +5pp on chance_with_talisman_pct"
    );

    // Subcase B: Cap #22 + talisman lower-clamp boundary at realm 2 (`ket_dan -> nguyen_anh`,
    // `pill_chance = 0.02`, `gate_factor = 0.32`): `unclamped_no_tal = 0.0064 < 0.01`, so
    // `base_odds = 0.01` is clamped while `base_with_tal = 0.0224`, `tau = 0.016`, and
    // `base_q_tal = 0.0064 < base_odds` (fixed `2.88%` vs old buggy `3.60%`, `-0.72pp` gap).
    let (mut host_b, _gb) = host_at_bottleneck(303_025, 2, false)?;
    add_item(
        &mut host_b,
        11,
        json!({
            "name": "Nascent Pill", "kind": "pill", "template_id": "hoa_anh_dan",
            "owner_id": "p1", "qty": 1.0, "grade": 3, "quality": 0, "is_bt": true
        }),
    )?;
    if let Some(p) = host_b.db_mut().people.get_mut(pid(1)) {
        p.talisman_used = Some(false);
        p.capabilities = Some(json!([22]));
        p.tam_ma = 0.0;
        p.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
            ngo_tinh: 0.0,
            can_cot: 0.0,
            than_hon: 0.0,
            khi_van: 0.0,
            dao_tam: 0.0,
            mi_luc: 0.0,
            nghi_luc: 0.0,
        });
        p.linh_can = Some(json!({"elements": {"kim": 1.0}}));
    }
    let max_life_b = {
        let p = host_b.db().people.get(pid(1)).ok_or("p1 missing (B)")?;
        let sh_pre = sim_session::views::fight::build_full_sheet(
            p,
            host_b.db(),
            &g,
            sim_session::views::fight::CompileGraphs::default(),
        );
        sim_rules::character::rules::lifespan_max(p, &g, &sh_pre).total
    };
    if let Some(p) = host_b.db_mut().people.get_mut(pid(1)) {
        p.age = (max_life_b - 2.0).max(1.0);
    }
    let Reply::CharacterDetail(cv_b) = view(
        &mut host_b,
        ViewReq::CharacterDetail {
            person_id: Some("p1".to_owned()),
        },
    ) else {
        return Err("expected CharacterDetail (B)".into());
    };
    let q_b = cv_b
        .breakthrough_quote
        .as_deref()
        .ok_or("missing quote (B)")?;
    assert!(
        q_b.cap22_active,
        "Cap #22 must be active with life_left < 5"
    );
    let p_b = host_b.db().people.get(pid(1)).ok_or("p1 missing (B)")?;
    let sh_b = sim_session::views::fight::build_full_sheet(
        p_b,
        host_b.db(),
        &g,
        sim_session::views::fight::CompileGraphs::default(),
    );
    let tau = sim_rules::cultivation::rules::breakthrough_talisman_bonus(&g)
        * sim_rules::cultivation::rules::gate_factor(&g, p_b.realm_index);
    let base_odds =
        sim_rules::cultivation::rules::breakthrough_chance(p_b, &g, &sh_b, 0, false, 0.0)
            .total
            .clamp(0.0, 1.0);
    let base_with_tal =
        sim_rules::cultivation::rules::breakthrough_chance(p_b, &g, &sh_b, 0, true, 0.0)
            .total
            .clamp(0.0, 1.0);
    let base_q_tal = (base_with_tal - tau).max(0.0);
    // Non-vacuity guard: fixture MUST cross the lower-clamp boundary (`base_q_tal < base_odds`).
    assert!(
        (base_q_tal - base_odds).abs() > 1e-4 && base_q_tal < base_odds,
        "Subcase B must cross Cap #22 lower-clamp boundary (base_q_tal={base_q_tal}, base_odds={base_odds})"
    );
    let s_guard = sim_rules::cultivation::attempt::guard_success(p_b, &g, 1, base_odds);
    let old_buggy_with_tal_pct =
        (sim_rules::cultivation::attempt::q_desperate(&g, base_odds, tau, s_guard) + tau)
            .clamp(0.0, 1.0)
            * 100.0;
    let s_guard_tal = sim_rules::cultivation::attempt::guard_success(p_b, &g, 1, base_q_tal);
    let expected_with_tal_pct =
        (sim_rules::cultivation::attempt::q_desperate(&g, base_q_tal, tau, s_guard_tal) + tau)
            .clamp(0.0, 1.0)
            * 100.0;
    assert!(
        (expected_with_tal_pct - old_buggy_with_tal_pct).abs() > 0.1,
        "Subcase B expected ({expected_with_tal_pct}) must diverge materially from old buggy formula ({old_buggy_with_tal_pct})"
    );
    assert!(
        (q_b.chance_with_talisman_pct - expected_with_tal_pct).abs() < 1e-6,
        "Cap #22 + talisman quote ({}) must match turn_cult_bt execution formula ({})",
        q_b.chance_with_talisman_pct,
        expected_with_tal_pct
    );
    assert!(
        (q_b.chance_with_talisman_pct - old_buggy_with_tal_pct).abs() > 0.1,
        "Cap #22 + talisman quote ({}) must NOT match old buggy formula ({})",
        q_b.chance_with_talisman_pct,
        old_buggy_with_tal_pct
    );
    Ok(())
}

/// 1:1 regression for `T-024-P1-04` (`RC-W4R5-03`): `burn_life_available` must agree identically
/// across `CharacterView.breakthrough_quote`, `CharacterView.stats["burn_life_available"]`,
/// `TribulationDetailView.burn_life_available`, and `TribulationDetailView.burn_life_combined_chance`.
#[test]
fn t024_burn_life_available_consistent_across_character_stats_quote_and_tribulation() -> Res {
    let (mut host, g) = host_at_bottleneck(404_024, 2, true)?;
    add_item(
        &mut host,
        15,
        json!({
            "name": "Nascent Pill", "kind": "pill", "template_id": "hoa_anh_dan",
            "owner_id": "p1", "qty": 2.0, "grade": 3, "quality": 2, "is_bt": true
        }),
    )?;
    let max_life = {
        let p = host.db().people.get(pid(1)).ok_or("p1 missing")?;
        let sh = sim_session::views::fight::build_full_sheet(
            p,
            host.db(),
            &g,
            sim_session::views::fight::CompileGraphs::default(),
        );
        sim_rules::character::rules::lifespan_max(p, &g, &sh).total
    };

    let assert_all_agree = |host: &mut SimHost, want: bool, label: &str| -> Result<(), String> {
        let Reply::CharacterDetail(cv) = view(
            host,
            ViewReq::CharacterDetail {
                person_id: Some("p1".to_owned()),
            },
        ) else {
            return Err(format!("{label}: expected CharacterDetail"));
        };
        let Reply::TribulationDetail(td) = view(host, ViewReq::TribulationDetail) else {
            return Err(format!("{label}: expected TribulationDetail"));
        };
        let q = cv
            .breakthrough_quote
            .as_deref()
            .ok_or_else(|| format!("{label}: missing breakthrough_quote"))?;
        let stat_val = cv
            .stats
            .iter()
            .find(|r| r.key == "burn_life_available")
            .map(|r| r.total)
            .ok_or_else(|| format!("{label}: missing burn_life_available stat"))?;
        assert_eq!(q.burn_life_available, want, "{label}: quote mismatch");
        assert_eq!(
            stat_val,
            if want { 1.0 } else { 0.0 },
            "{label}: CharacterView.stats mismatch"
        );
        assert_eq!(
            td.burn_life_available, want,
            "{label}: TribulationDetailView.burn_life_available mismatch"
        );
        assert_eq!(
            td.burn_life_combined_chance.is_some(),
            want,
            "{label}: TribulationDetailView.burn_life_combined_chance presence mismatch"
        );
        Ok(())
    };

    // 1. Insufficient lifespan (`life_left = 5.0 <= burn_cost`).
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.capabilities = Some(json!([23]));
        p.age = (max_life - 5.0).max(1.0);
    }
    assert_all_agree(&mut host, false, "insufficient_lifespan")?;

    // 2. No pill held.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.age = 32.0;
    }
    if let Some(it) = host.db_mut().items.get_mut(iid(15)) {
        it.qty = Some(0.0);
    }
    assert_all_agree(&mut host, false, "no_pill")?;

    // 3. Cap #22 overrides Cap #23 (`cap22_active == true`).
    if let Some(it) = host.db_mut().items.get_mut(iid(15)) {
        it.qty = Some(2.0);
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.capabilities = Some(json!([22, 23]));
        p.age = (max_life - 2.0).max(1.0);
    }
    assert_all_agree(&mut host, false, "cap22_overrides_cap23")?;

    // 4. Valid case: Cap #23, ample lifespan, matching pill, condition met.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.capabilities = Some(json!([23]));
        p.age = 32.0;
    }
    assert_all_agree(&mut host, true, "valid_cap23")?;
    Ok(())
}
