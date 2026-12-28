//! Wave 14 Sub-Lane 5A Refining & Economy Craft regression tests (Part A — P1 RCs 03/04/05):
//! `RC14-5A-03`, `RC14-5A-04`, `RC14-5A-05`.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonTechDefRecord, PersonTechRecord, SkillEntryRecord,
};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, SectRecord,
    StandingRecord,
};
use sim_rules::crafting::refinery::{
    OP_COMMISSION, RefineRequest, compute_fuel, grade_power_mults_from_gd, required_v_struct,
    tier_raise_fuel_base, tier_value_scales_from_gd,
};
use sim_rules::crafting::talismans::is_sealable_art;
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

fn load_gd() -> Result<Arc<GameData>, String> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None))
        .map(Arc::new)
        .map_err(|e| e.to_string())
}

fn send(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).unwrap_or_default();
    serde_json::from_slice(&host.post(&bytes)).unwrap_or_else(|e| Reply::Error {
        error: sim_api::WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn ref_op(
    h: &mut SimHost,
    op: &str,
    item: Option<&str>,
    rec: Option<&str>,
    tier: Option<u32>,
    mats: &[&str],
    xk: Option<&str>,
) -> Reply {
    send(
        h,
        Command::RefiningOp {
            op: op.to_owned(),
            item_id: item.map(str::to_owned),
            recipe_id: rec.map(str::to_owned),
            tier,
            material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
            extra_key: xk.map(str::to_owned),
            variant_elem: None,
            bound: None,
        },
    )
}

fn assert_ack(r: &Reply, ctx: &str) -> String {
    assert!(
        matches!(r, Reply::ActionAck { .. }),
        "{ctx}: expected ActionAck, got {r:?}"
    );
    match r {
        Reply::ActionAck { message, .. } => message.clone(),
        _ => String::new(),
    }
}

fn assert_err(r: &Reply, code: &str, ctx: &str) {
    assert!(
        matches!(r, Reply::Error { error } if error.code == code),
        "{ctx}: expected Error({code}), got {r:?}"
    );
}

fn reset_season(h: &mut SimHost, pid: PersonId) {
    if let Some(p) = h.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    h.session_mut().season_time_used = 0.0;
}

fn set_skill(h: &mut SimHost, pid: PersonId, key: &str, lv: i64) {
    if let Some(p) = h.db_mut().people.get_mut(pid) {
        p.skills
            .get_or_insert_with(OrdMap::new)
            .insert(key.to_owned(), SkillEntryRecord { level: lv, xp: 0.0 });
    }
}

fn make_host(gd: Arc<GameData>, seed: u64, stones: f64) -> (SimHost, PersonId) {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    if let Some(pl) = PlaceId::from_raw(1) {
        host.db_mut().upsert_place(
            pl,
            PlaceRecord {
                id: "l1".to_owned(),
                name: "Forge Peak".to_owned(),
                kind: Some("town".to_owned()),
                market: Some(true),
                ..PlaceRecord::default()
            },
        );
    }
    let pid = PersonId::new(NonZeroU32::MIN);
    let mut skills = OrdMap::new();
    for (k, lv) in [("luyen_khi", 7), ("phu_luc", 9)] {
        skills.insert(k.to_owned(), SkillEntryRecord { level: lv, xp: 0.0 });
    }
    host.db_mut().upsert_person(
        pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Refiner".to_owned(),
            alive: true,
            is_player: true,
            age: 40.0,
            realm_index: 3,
            stage: 2,
            vitality: 1.0,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            skills: Some(skills),
            formations: Some(json!({"dia_hoa_dan": 4, "thanh_mac_phu": 4})),
            linh_can: Some(json!({
                "elements": {"kim": 80.0, "hoa": 80.0, "thuy": 80.0, "moc": 60.0, "tho": 60.0}
            })),
            ..PersonRecord::default()
        },
    );
    host.db_mut().switch_player(Some(pid));
    if stones > 0.0 {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            stones,
            &MoneyCause::Custom("test_seed".to_owned()),
        );
    }
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    (host, pid)
}

fn grant_art(h: &mut SimHost, pid: PersonId, art_id: &str) {
    if let Some(p) = h.db_mut().people.get_mut(pid) {
        p.techniques.insert(
            format!("tk_{art_id}"),
            PersonTechRecord {
                layer: Some(5),
                def: Some(Arc::new(PersonTechDefRecord {
                    abilities: vec![ItemAbilityEntry {
                        ability_id: art_id.to_owned(),
                        unlock_layer: 1.0,
                    }],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
    }
}

fn add_mat(
    h: &mut SimHost,
    raw: u32,
    tpl: &str,
    elem: &str,
    rar: i64,
    val: f64,
    qty: f64,
) -> String {
    let Some(iid) = ItemId::from_raw(raw) else {
        return String::new();
    };
    h.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl.to_owned()),
            name: Some(tpl.to_owned()),
            kind: Some("material".to_owned()),
            owner_id: Some("p1".to_owned()),
            element: (!elem.is_empty()).then(|| elem.to_owned()),
            rarity: Some(rar),
            value: Some(val),
            qty: Some(qty),
            ..ItemRecord::default()
        },
    );
    iid.to_string()
}

fn add_art(h: &mut SimHost, raw: u32, base: &str, elem: &str, tier: i64, grade: i64) -> String {
    let Some(iid) = ItemId::from_raw(raw) else {
        return String::new();
    };
    h.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            name: Some(format!("Art {base}")),
            kind: Some("artifact".to_owned()),
            base: Some(base.to_owned()),
            owner_id: Some("p1".to_owned()),
            element: (!elem.is_empty()).then(|| elem.to_owned()),
            tier: Some(tier),
            grade: Some(grade),
            attack: Some(20.0),
            value: Some(120.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    iid.to_string()
}

#[test]
fn rc14_5a_03_phu_bao_sealing_whitelist_materials_and_failure_consumption() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 77, 100_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.known_talisman_patterns = vec![json!("phu_bao_t2")];
    }
    let m_kim = add_mat(&mut host, 10, "tinh_thiet", "kim", 3, 500.0, 6.0);
    let mats3 = [m_kim.as_str(), m_kim.as_str(), m_kim.as_str()];
    assert_err(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &mats3,
            Some("answering-cut"),
        ),
        "art_not_known",
        "unowned art",
    );

    let (non_seal_id, non_seal_code) = gd
        .combat_arts
        .iter()
        .find_map(|(_, k, a)| is_sealable_art(a).err().map(|(c, _)| (k.to_owned(), c)))
        .expect("non-sealable art");
    grant_art(&mut host, pid, &non_seal_id);
    assert_err(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &mats3,
            Some(&non_seal_id),
        ),
        non_seal_code,
        "non-sealable art",
    );

    grant_art(&mut host, pid, "answering-cut");
    let m_low = add_mat(&mut host, 11, "tinh_thiet", "kim", 1, 500.0, 2.0);
    let m_thuy = add_mat(&mut host, 12, "han_ngoc", "thuy", 3, 600.0, 3.0);
    assert_err(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &[&m_kim],
            Some("answering-cut"),
        ),
        "insufficient_materials",
        "under V_req",
    );
    assert_err(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &[&m_low, &m_low],
            Some("answering-cut"),
        ),
        "low_rarity_material",
        "low rarity",
    );
    assert_err(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &[&m_thuy, &m_thuy, &m_thuy],
            Some("answering-cut"),
        ),
        "missing_catalyst",
        "wrong element",
    );

    for (raw, tag, setup, expect_err) in [
        (20_u32, "bound", 0_u8, "bound_item"),
        (21, "equipped", 1, "item_equipped"),
        (22, "natal", 2, "natal_item"),
        (23, "unique", 3, "unique_item"),
    ] {
        let aid = add_art(&mut host, raw, "phi_kiem", "kim", 2, 1);
        let iid = ItemId::from_raw(raw).expect("id");
        match setup {
            0 => host.db_mut().items.get_mut(iid).expect("it").bound = Some(true),
            1 => host.db_mut().people.get_mut(pid).expect("p").equipped = Some(json!({"w": aid})),
            2 => host.db_mut().people.get_mut(pid).expect("p").natal_item_id = Some(aid.clone()),
            _ => host.db_mut().items.get_mut(iid).expect("it").unique = Some(true),
        }
        assert_err(
            &ref_op(
                &mut host,
                "multi_begin",
                Some(&aid),
                Some("seal_phu_bao"),
                Some(3),
                &mats3,
                Some("answering-cut"),
            ),
            expect_err,
            tag,
        );
    }

    let (mut saw_fail, mut saw_ok) = (false, false);
    for attempt in 0..80_u64 {
        let (mut h, p_id) = make_host(Arc::clone(&gd), 1000 + attempt, 100_000.0);
        if let Some(p) = h.db_mut().people.get_mut(p_id) {
            p.realm_index = 2;
            p.known_talisman_patterns = vec![json!("phu_bao_t2")];
            if !saw_fail {
                p.formations = Some(json!({}));
            }
        }
        if !saw_fail {
            set_skill(&mut h, p_id, "phu_luc", 5);
        }
        grant_art(&mut h, p_id, "answering-cut");
        let mk = add_mat(&mut h, 30, "tinh_thiet", "kim", 3, 400.0, 3.0);
        assert_ack(
            &ref_op(
                &mut h,
                "multi_begin",
                None,
                Some("seal_phu_bao"),
                Some(3),
                &[&mk, &mk, &mk],
                Some("answering-cut"),
            ),
            "begin",
        );
        let steps = h
            .db()
            .people
            .get(p_id)
            .and_then(|p| p.sealing_job.as_ref()?.get("max_steps")?.as_u64())
            .unwrap_or(2);
        let mut last = String::new();
        for _ in 0..steps {
            reset_season(&mut h, p_id);
            last = assert_ack(
                &ref_op(&mut h, "multi_step", None, None, None, &[], None),
                "step",
            );
        }
        assert!(
            h.db()
                .items
                .get(ItemId::from_raw(30).expect("30"))
                .is_none()
        );
        if last.contains("failed") {
            assert_eq!(
                h.db()
                    .people
                    .get(p_id)
                    .expect("p")
                    .sealing_exhaustion_seasons,
                2
            );
            saw_fail = true;
        } else {
            let pb = h
                .db()
                .items
                .iter()
                .find_map(|(_, it)| (it.is_phu_bao == Some(true)).then_some(it))
                .expect("pb");
            assert_eq!(pb.default_guard.as_ref(), Some(&json!("hp_le_50")));
            assert_eq!(pb.sealed_art_id.as_deref(), Some("answering-cut"));
            assert_eq!(pb.sealed_element.as_deref(), Some("kim"));
            saw_ok = true;
        }
        if saw_fail && saw_ok {
            break;
        }
    }
    assert!(saw_fail && saw_ok, "expected both fail & ok outcomes");
}

#[test]
fn rc14_5a_04_commission_seat_gates_master_odds_and_fee_transfer() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 404, 100_000.0);
    let aid = add_art(&mut host, 10, "phi_kiem", "kim", 0, 1);
    let m1 = add_mat(&mut host, 11, "tinh_thiet", "kim", 2, 300.0, 5.0);
    host.db_mut().people.get_mut(pid).expect("p").realm_index = 0;
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "realm_too_low",
        "realm 0",
    );
    host.db_mut().people.get_mut(pid).expect("p").realm_index = 3;
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "no_forge",
        "no forge",
    );

    let sid = SectId::from_raw(1).expect("s1");
    host.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            name: "Forge Sect".to_owned(),
            status: Some("active".to_owned()),
            dials: Some(json!({"openness": 2})),
            ..SectRecord::default()
        },
    );
    host.db_mut().provinces.insert(
        ProvinceId::from_raw(1).expect("v1"),
        ProvinceRecord {
            id: "v1".to_owned(),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned()],
            buildings: Some(json!({"artifact_forge": {"level": 2, "ruined": false, "unpaid": 0}})),
            ..ProvinceRecord::default()
        },
    );
    if let Some(pl) = host
        .db_mut()
        .places
        .get_mut(PlaceId::from_raw(1).expect("l1"))
    {
        pl.province_id = Some("v1".to_owned());
        pl.sect_id = Some("s1".to_owned());
        pl.holder = Some(json!("s1"));
    }
    let l1 = PlaceId::from_raw(1).expect("l1");
    host.db_mut()
        .places
        .get_mut(l1)
        .expect("pl")
        .extras
        .insert("closed".to_owned(), json!(true));
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "seat_closed",
        "closed",
    );
    host.db_mut()
        .places
        .get_mut(l1)
        .expect("pl")
        .extras
        .shift_remove("closed");

    host.db_mut().standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            standing: -50.0,
            ..StandingRecord::default()
        },
    );
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "sect_hostile",
        "hostile",
    );
    host.db_mut().standing.shift_remove("s1:p1");

    host.db_mut().sects.get_mut(sid).expect("s1").dials = Some(json!({"openness": 0}));
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "seat_embargoed",
        "embargo",
    );
    host.db_mut().sects.get_mut(sid).expect("s1").dials = Some(json!({"openness": 2}));

    let hi_art = add_art(&mut host, 12, "phi_kiem", "kim", 2, 1);
    assert_err(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&hi_art),
            None,
            None,
            &[&m1],
            None,
        ),
        "seat_tier_too_low",
        "target > seat",
    );

    set_skill(&mut host, pid, "luyen_khi", 0);
    let (scales, mults) = (
        tier_value_scales_from_gd(&gd),
        grade_power_mults_from_gd(&gd),
    );
    let v_req = required_v_struct(&gd, 1, OP_COMMISSION, 1).max(1) as f64;
    let fb = tier_raise_fuel_base(&gd, 20.0, 0, 1, &scales, &mults);
    let ft = compute_fuel(
        &gd,
        &RefineRequest {
            op: OP_COMMISSION.to_owned(),
            base_id: "phi_kiem".to_owned(),
            base_value: 20.0,
            tier: 1,
            from_tier: 0,
            grade: 1,
            rho: (300.0 / v_req).max(1.0),
            tier_value_scales: scales,
            grade_power_mults: mults,
            ..RefineRequest::default()
        },
        1.0,
    )
    .max(fb);
    let expected_fee = (ft - fb).max(0);
    assert!(expected_fee > 0);
    assert_ack(
        &ref_op(
            &mut host,
            "commission_tier_raise",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "commission ok",
    );
    assert!((host.db().ledger.balance(&Holder::Sect(sid)) - expected_fee as f64).abs() < 1e-6);
    assert!(host.db().ledger_gap().abs() < 1e-6);
}

#[test]
fn rc14_5a_05_reattune_masterwork_art_pool_gate_and_rng_isolation() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 505, 50_000.0);
    let aid = add_art(&mut host, 10, "phi_kiem", "kim", 1, 3);
    host.db_mut()
        .items
        .get_mut(ItemId::from_raw(10).expect("10"))
        .expect("it")
        .arts = Some(json!(["answering-cut"]));
    let m1 = add_mat(&mut host, 11, "tinh_thiet", "kim", 3, 600.0, 4.0);

    let (mut twin, _) = make_host(Arc::clone(&gd), 505, 50_000.0);
    let aid_t = add_art(&mut twin, 10, "phi_kiem", "kim", 1, 3);
    twin.db_mut()
        .items
        .get_mut(ItemId::from_raw(10).expect("10"))
        .expect("it")
        .arts = Some(json!(["answering-cut"]));
    let m1_t = add_mat(&mut twin, 11, "tinh_thiet", "kim", 3, 600.0, 4.0);

    host.db_mut()
        .people
        .get_mut(pid)
        .expect("p")
        .season_time_used = Some(1.0);
    host.session_mut().season_time_used = 1.0;
    assert_err(
        &ref_op(
            &mut host,
            "reattune_masterwork_art",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "season_spent",
        "spent",
    );
    reset_season(&mut host, pid);
    let m_after_ref = assert_ack(
        &ref_op(
            &mut host,
            "reattune_masterwork_art",
            Some(&aid),
            None,
            None,
            &[&m1],
            None,
        ),
        "after refusals",
    );
    let m_clean = assert_ack(
        &ref_op(
            &mut twin,
            "reattune_masterwork_art",
            Some(&aid_t),
            None,
            None,
            &[&m1_t],
            None,
        ),
        "clean twin",
    );
    assert_eq!(m_after_ref, m_clean);
    assert_eq!(host.sim_hash(), twin.sim_hash());

    let mut rolled = String::new();
    for attempt in 0..16_u64 {
        let (mut h, _) = make_host(Arc::clone(&gd), 600 + attempt, 50_000.0);
        let a = add_art(&mut h, 10, "phi_kiem", "kim", 1, 3);
        h.db_mut()
            .items
            .get_mut(ItemId::from_raw(10).expect("10"))
            .expect("it")
            .arts = Some(json!(["answering-cut"]));
        let m = add_mat(&mut h, 11, "tinh_thiet", "kim", 3, 600.0, 4.0);
        let msg = assert_ack(
            &ref_op(
                &mut h,
                "reattune_masterwork_art",
                Some(&a),
                None,
                None,
                &[&m],
                None,
            ),
            "reattune",
        );
        if !msg.contains("failed") {
            rolled = h
                .db()
                .items
                .get(ItemId::from_raw(10).expect("10"))
                .and_then(|it| {
                    it.arts
                        .as_ref()?
                        .as_array()?
                        .first()?
                        .as_str()
                        .map(str::to_owned)
                })
                .unwrap_or_default();
            break;
        }
    }
    assert!(!rolled.is_empty() && rolled != "answering-cut");
}
