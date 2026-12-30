//! Wave 14 Sub-Lane 5A Refining & Economy Craft regression tests (Part C — RC 16, 42, 47 + P3s):
//! `RC14-5A-16`, `RC14-5A-42`, `RC14-5A-47`, `RC14-5A-50`, `RC14-5A-51`, `RC14-5A-56`, `RC14-5A-57`.

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::SkillEntryRecord;
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_rules::crafting::refinery::{
    OP_CUSTOM, OP_NAMED, RefineRequest, grade_power_mults_from_gd, recipe_quote_gd,
    required_v_struct, tier_value_scales_from_gd,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_world::provinces::compute_gp_use_fee;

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
) -> Reply {
    send(
        h,
        Command::RefiningOp {
            op: op.to_owned(),
            item_id: item.map(str::to_owned),
            recipe_id: rec.map(str::to_owned),
            tier,
            material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
            extra_key: None,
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
    for (raw, id, name) in [(1_u32, "l1", "Forge Peak"), (2_u32, "l2", "Outer Town")] {
        if let Some(pl) = PlaceId::from_raw(raw) {
            host.db_mut().upsert_place(
                pl,
                PlaceRecord {
                    id: id.to_owned(),
                    name: name.to_owned(),
                    kind: Some("town".to_owned()),
                    market: Some(true),
                    qi: Some(json!({"layer1": {"p1": {"earth_fire_furnace": {"level": 4}}}})),
                    ..PlaceRecord::default()
                },
            );
        }
    }
    let pid = PersonId::new(NonZeroU32::MIN);
    let mut skills = OrdMap::new();
    skills.insert(
        "luyen_khi".to_owned(),
        SkillEntryRecord { level: 7, xp: 0.0 },
    );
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
            attack: (base != "ngoc_boi").then_some(20.0),
            value: Some(120.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    iid.to_string()
}

fn attach_sect_dan_lo(
    h: &mut SimHost,
    stage: i64,
    state: &str,
    dmg: i64,
    open: i64,
) -> (SectId, GreatProjectRecord) {
    let sid = SectId::new(NonZeroU32::MIN);
    h.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            name: "Kiln Sect".to_owned(),
            status: Some("active".to_owned()),
            dials: Some(json!({"openness": open})),
            ..SectRecord::default()
        },
    );
    if let Some(pl) = PlaceId::from_raw(1).and_then(|l1| h.db_mut().places.get_mut(l1)) {
        pl.sect_id = Some("s1".to_owned());
        pl.holder = Some(json!("s1"));
    }
    let mut extras = OrdMap::new();
    extras.insert("fuel_mult".to_owned(), json!(0.70));
    let gp = GreatProjectRecord {
        place_id: "l1".to_owned(),
        kind: "dan_lo".to_owned(),
        standing_state: state.to_owned(),
        stage,
        damaged_stage: dmg,
        refinement: 2,
        extras,
        ..GreatProjectRecord::default()
    };
    h.db_mut()
        .great_projects
        .insert("l1".to_owned(), gp.clone());
    (sid, gp)
}

#[test]
fn rc14_5a_16_dan_lo_m2_ssot_gates_and_treasury_transfer() {
    let gd = load_gd().expect("gd");
    let aff = json!([{"id": "duong_cong", "word": "DC", "stat": "attack", "op": "add", "value": 5.0, "scope": "combat"}]);
    // RC15-5A-43: a standing but unfinished furnace seats the refiner for its fee (no perk);
    // a closed sect (`openness` 0) serves nobody.
    for (stage, state, dmg, open, serves) in [
        (2, "intact", 0, 2, true),
        (3, "damaged", 1, 2, true),
        (3, "intact", 0, 0, false),
    ] {
        let (mut h, _) = make_host(Arc::clone(&gd), 1600, 10_000.0);
        let (sid, gp) = attach_sect_dan_lo(&mut h, stage, state, dmg, open);
        let want = if serves {
            compute_gp_use_fee(h.db(), Some(&gd), &gp, PersonId::new(NonZeroU32::MIN)) as f64
        } else {
            0.0
        };
        let aid = add_art(&mut h, 10, "phi_kiem", "kim", 1, 1);
        h.db_mut()
            .items
            .get_mut(ItemId::from_raw(10).expect("10"))
            .expect("it")
            .affixes = Some(aff.clone());
        let m1 = add_mat(&mut h, 11, "han_ngoc", "thuy", 2, 200.0, 2.0);
        assert_ack(
            &ref_op(&mut h, "temper_affixes", Some(&aid), None, None, &[&m1]),
            "off",
        );
        assert!((h.db().ledger.balance(&Holder::Sect(sid)) - want).abs() < 1e-6);
    }
    let (mut h_ok, pid) = make_host(Arc::clone(&gd), 1601, 10_000.0);
    let (sid, gp) = attach_sect_dan_lo(&mut h_ok, 3, "intact", 0, 2);
    let expected_fee = compute_gp_use_fee(h_ok.db(), Some(&gd), &gp, pid);
    assert!(expected_fee > 0);
    let aid = add_art(&mut h_ok, 10, "phi_kiem", "kim", 1, 1);
    h_ok.db_mut()
        .items
        .get_mut(ItemId::from_raw(10).expect("10"))
        .expect("it")
        .affixes = Some(aff);
    let m1 = add_mat(&mut h_ok, 11, "han_ngoc", "thuy", 2, 200.0, 2.0);
    assert_ack(
        &ref_op(&mut h_ok, "temper_affixes", Some(&aid), None, None, &[&m1]),
        "on",
    );
    assert!((h_ok.db().ledger.balance(&Holder::Sect(sid)) - expected_fee as f64).abs() < 1e-6);
    assert!(h_ok.db().ledger_gap().abs() < 1e-6);
}

#[test]
fn rc14_5a_42_dan_lo_fuel_mult_bound_only_unbound_40pct_cap() {
    let gd = load_gd().expect("gd");
    let (scales, mults) = (
        tier_value_scales_from_gd(&gd),
        grade_power_mults_from_gd(&gd),
    );
    let (mut hu, pid_u) = make_host(Arc::clone(&gd), 4200, 100_000.0);
    let (_, gp_u) = attach_sect_dan_lo(&mut hu, 3, "intact", 0, 2);
    let fee_u = compute_gp_use_fee(hu.db(), Some(&gd), &gp_u, pid_u);
    let mu = add_mat(&mut hu, 10, "tinh_thiet", "kim", 2, 300.0, 2.0);
    let b0 = hu.db().ledger.balance(&Holder::Player);
    assert_ack(
        &ref_op(
            &mut hu,
            "custom_forge",
            None,
            Some("phi_kiem"),
            Some(2),
            &[&mu],
        ),
        "u",
    );
    let paid_u = (b0 - hu.db().ledger.balance(&Holder::Player)).round() as i64;
    let v_req_u = required_v_struct(&gd, 1, OP_CUSTOM, 0).max(1) as f64;
    let (_, q_u) = recipe_quote_gd(
        &gd,
        &RefineRequest {
            op: OP_CUSTOM.to_owned(),
            base_id: "phi_kiem".to_owned(),
            base_value: 20.0,
            tier: 1,
            bound: false,
            rho: (300.0 / v_req_u).max(1.0),
            avg_rarity: 2.0,
            skill_level: 7,
            hoa_purity: 80.0,
            kim_purity: 80.0,
            ngo_tinh: 50.0,
            furnace_level_eff: 4,
            purse_lt: 100_000,
            gp_active: true,
            gp_fee: fee_u,
            gp_fuel_mult: 0.70,
            gp_grade_heat_bonus: 0.08 * (0.5 * 3.0) / (1.0 + 0.5 * 3.0),
            gp_unbound_raw_bonus: 0.12 * (0.5 * 3.0) / (1.0 + 0.5 * 3.0),
            tier_value_scales: scales,
            grade_power_mults: mults,
            ..RefineRequest::default()
        },
    );
    assert_eq!(paid_u, q_u.total_lt);

    let (mut hb, pid_b) = make_host(Arc::clone(&gd), 4200, 100_000.0);
    let (_, gp_b) = attach_sect_dan_lo(&mut hb, 3, "intact", 0, 2);
    let fee_b = compute_gp_use_fee(hb.db(), Some(&gd), &gp_b, pid_b);
    hb.db_mut()
        .people
        .get_mut(pid_b)
        .expect("p")
        .known_blueprints = vec![json!("blade-sword-intent-jade")];
    let mb = add_mat(&mut hb, 10, "tinh_thiet", "kim", 3, 1000.0, 2.0);
    let bb0 = hb.db().ledger.balance(&Holder::Player);
    assert_ack(
        &ref_op(
            &mut hb,
            "named_forge",
            None,
            Some("blade-sword-intent-jade"),
            Some(2),
            &[&mb],
        ),
        "bound",
    );
    let paid_b = (bb0 - hb.db().ledger.balance(&Holder::Player)).round() as i64;
    let ndef = gd
        .named_items
        .get_by_key("blade-sword-intent-jade")
        .expect("ndef");
    let g_b = ndef.grade.max(1) as usize;
    let v_req_b = required_v_struct(&gd, 1, OP_NAMED, g_b).max(1) as f64;
    let (_, q_b) = recipe_quote_gd(
        &gd,
        &RefineRequest {
            op: OP_NAMED.to_owned(),
            base_id: ndef.base.clone(),
            base_value: 18.0,
            tier: 1,
            grade: g_b,
            bound: true,
            rho: (1000.0 / v_req_b).max(1.0),
            avg_rarity: 3.0,
            skill_level: 7,
            hoa_purity: 80.0,
            kim_purity: 80.0,
            ngo_tinh: 50.0,
            furnace_level_eff: 4,
            purse_lt: 100_000,
            gp_active: true,
            gp_fee: fee_b,
            gp_fuel_mult: 0.70,
            tier_value_scales: scales,
            grade_power_mults: mults,
            ..RefineRequest::default()
        },
    );
    assert_eq!(paid_b, q_b.total_lt);
}

#[test]
fn rc14_5a_47_furnace_level_gated_on_at_home() {
    let gd = load_gd().expect("gd");
    let aff = json!([{"id": "duong_cong", "word": "DC", "stat": "attack", "op": "add", "value": 5.0, "scope": "combat"}]);
    let run = |loc: &str| -> f64 {
        let (mut h, pid) = make_host(Arc::clone(&gd), 4700, 50_000.0);
        h.db_mut().people.get_mut(pid).expect("p").location_id = Some(loc.to_owned());
        let a = add_art(&mut h, 10, "phi_kiem", "kim", 1, 1);
        h.db_mut()
            .items
            .get_mut(ItemId::from_raw(10).expect("10"))
            .expect("it")
            .affixes = Some(aff.clone());
        let m = add_mat(&mut h, 11, "han_ngoc", "thuy", 2, 200.0, 2.0);
        let b0 = h.db().ledger.balance(&Holder::Player);
        assert_ack(
            &ref_op(&mut h, "temper_affixes", Some(&a), None, None, &[&m]),
            loc,
        );
        b0 - h.db().ledger.balance(&Holder::Player)
    };
    assert!(run("l1") < run("l2"));
}

#[test]
fn rc14_5a_50_refiner_ngo_tinh_reads_stat_sheet() {
    let gd = load_gd().expect("gd");
    let run = |bonus_ngo: f64| -> f64 {
        let (mut h, pid) = make_host(Arc::clone(&gd), 5000, 50_000.0);
        set_skill(&mut h, pid, "luyen_khi", 3);
        if bonus_ngo > 0.0 {
            let aid = add_art(&mut h, 9, "ngoc_boi", "", 1, 1);
            h.db_mut()
                .items
                .get_mut(ItemId::from_raw(9).expect("9"))
                .expect("it")
                .modifiers = Some(
                json!([{"key": "ngo_tinh", "op": "add", "value": bonus_ngo, "scope": "character"}]),
            );
            h.db_mut().people.get_mut(pid).expect("p").equipped = Some(json!({"trinket": aid}));
        }
        let m = add_mat(&mut h, 10, "tinh_thiet", "kim", 3, 2000.0, 2.0);
        let msg = assert_ack(
            &ref_op(
                &mut h,
                "custom_forge",
                None,
                Some("phi_kiem"),
                Some(3),
                &[&m],
            ),
            "forge",
        );
        let idx = msg.find("odds ").expect("odds") + 5;
        msg[idx..idx + msg[idx..].find('%').expect("%")]
            .parse::<f64>()
            .expect("f64")
    };
    assert!(run(40.0) > run(0.0));
}

#[test]
fn rc14_5a_51_masterwork_authored_art_rng_not_alphabetical_first() {
    let gd = load_gd().expect("gd");
    let mut seen: BTreeSet<String> = BTreeSet::new();
    for attempt in 0..40_u64 {
        let (mut h, pid) = make_host(Arc::clone(&gd), 5100 + attempt, 100_000.0);
        set_skill(&mut h, pid, "luyen_khi", 9);
        let m1 = add_mat(&mut h, 10, "tinh_thiet", "kim", 4, 8000.0, 2.0);
        let m2 = add_mat(&mut h, 11, "tinh_thiet", "kim", 4, 8000.0, 2.0);
        let _ = assert_ack(
            &ref_op(
                &mut h,
                "custom_forge",
                None,
                Some("phi_kiem"),
                Some(3),
                &[&m1, &m2],
            ),
            "mw",
        );
        for (_, it) in h.db().items.iter() {
            if it.kind.as_deref() == Some("artifact")
                && it.grade.unwrap_or(0) >= 3
                && let Some(a) = it
                    .arts
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|v| v.first())
                    .and_then(Value::as_str)
            {
                seen.insert(a.to_owned());
            }
        }
        if seen.len() >= 2 {
            break;
        }
    }
    assert!(seen.len() >= 2, "must roll across pool (seen={seen:?})");
}

#[test]
fn rc14_5a_56_weighted_avg_rarity_value_weighted() {
    let gd = load_gd().expect("gd");
    let run = |val_r4: f64, val_r2: f64| -> Reply {
        let (mut h, pid) = make_host(Arc::clone(&gd), 5600, 50_000.0);
        set_skill(&mut h, pid, "luyen_khi", 3);
        let sw = add_art(&mut h, 10, "phi_kiem", "kim", 1, 2);
        let m_hi = add_mat(&mut h, 11, "tinh_thiet", "kim", 4, val_r4, 1.0);
        let m_lo = add_mat(&mut h, 12, "han_ngoc", "thuy", 2, val_r2, 4.0);
        ref_op(
            &mut h,
            "elevate_grade",
            Some(&sw),
            None,
            None,
            &[&m_hi, &m_lo, &m_lo, &m_lo, &m_lo],
        )
    };
    assert_ack(
        &run(1000.0, 10.0),
        "high value-weighted rarity passes grade_cap",
    );
    assert_err(
        &run(20.0, 250.0),
        "grade_cap_reached",
        "low value-weighted rarity hits grade_cap",
    );
}

#[test]
fn rc14_5a_57_learn_talisman_pattern_phu_bao_and_linh_thach_khoang_exclusion() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 5700, 50_000.0);
    for (raw, tpl) in [
        (10_u32, "phu_bao_t2"),
        (11, "hoa_cau"),
        (12, "not_a_real_pattern"),
    ] {
        let iid = ItemId::from_raw(raw).expect("pat");
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tpl.to_owned()),
                kind: Some("pattern".to_owned()),
                owner_id: Some("p1".to_owned()),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    let learn = |h: &mut SimHost, id: &str| {
        send(
            h,
            Command::TalismanOp {
                op: "learn_talisman_pattern".to_owned(),
                pattern_id: None,
                item_id: Some(id.to_owned()),
                slot_index: None,
                flag: None,
            },
        )
    };
    assert_ack(&learn(&mut host, "i10"), "phu_bao_t2");
    assert_ack(&learn(&mut host, "i11"), "hoa_cau");
    assert_err(&learn(&mut host, "i12"), "unknown_pattern", "unknown");
    let known = &host
        .db()
        .people
        .get(pid)
        .expect("p")
        .known_talisman_patterns;
    assert!(known.contains(&json!("phu_bao_t2")) && known.contains(&json!("hoa_cau")));

    let ltk = add_mat(&mut host, 20, "linh_thach_khoang", "kim", 4, 5000.0, 5.0);
    assert_err(
        &ref_op(
            &mut host,
            "custom_forge",
            None,
            Some("phi_kiem"),
            Some(1),
            &[&ltk],
        ),
        "forbidden_material",
        "explicit ltk",
    );
    let sw = add_art(&mut host, 21, "phi_kiem", "kim", 0, 1);
    assert_err(
        &send(
            &mut host,
            Command::CraftAction {
                action: "tier_raise".to_owned(),
                recipe_id: sw.clone(),
                qty: 1,
                target_item_id: Some(sw),
                herb_picks: None,
            },
        ),
        "missing_materials",
        "autopick skips ltk",
    );
}
