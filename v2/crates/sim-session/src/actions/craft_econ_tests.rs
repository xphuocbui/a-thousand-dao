//! Wave 13 Stage S2 Sub-Lane 5A unit tests (Part A: Refining, Sealing, Talismans).
//! Covers `RC5A-P0-02`, `RC5A-P0-03`, `RC5A-P0-04`, `RC5A-P0-06`, `RC5A-P1-18`,
//! `RC5A-P2-08`, `IC-11`, `IC-14`, `IC-15`, `PFP-03`.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonTechDefRecord, PersonTechRecord, SkillEntryRecord,
};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_rules::crafting::refinery::{
    OP_TEMPER_A, RefineRequest, compute_fuel, grade_power_mults_from_gd, tier_value_scales_from_gd,
};
use sim_state::{Holder, MoneyCause};
use sim_world::economy::outbound::validate_outbound_item;

use crate::host::SimHost;

use super::refining_quotes::{artifact_base_value, is_craftable_named};

fn load_gd() -> Arc<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Arc::new(GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData"))
}

fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).expect("serialize cmd");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

fn ref_cmd(
    host: &mut SimHost,
    op: &str,
    item_id: Option<&str>,
    recipe_id: Option<&str>,
    tier: Option<u32>,
    mats: &[&str],
) -> Reply {
    send_cmd(
        host,
        Command::RefiningOp {
            op: op.to_owned(),
            item_id: item_id.map(str::to_owned),
            recipe_id: recipe_id.map(str::to_owned),
            tier,
            material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    )
}

fn seal_begin(h: &mut SimHost, item: &str, tier: u32) -> Reply {
    ref_cmd(
        h,
        "multi_begin",
        Some(item),
        Some("seal_phu_bao"),
        Some(tier),
        &[],
    )
}

fn tal_cmd(
    h: &mut SimHost,
    op: &str,
    pat: Option<&str>,
    item: Option<&str>,
    fl: Option<bool>,
) -> Reply {
    send_cmd(
        h,
        Command::TalismanOp {
            op: op.to_owned(),
            pattern_id: pat.map(str::to_owned),
            item_id: item.map(str::to_owned),
            slot_index: None,
            flag: fl,
        },
    )
}

fn tal_util(h: &mut SimHost, ctx: &str, item: Option<&str>, on: bool) -> Reply {
    tal_cmd(h, "toggle_utility_talisman", Some(ctx), item, Some(on))
}

fn assert_ack(r: &Reply, ctx: &str) {
    assert!(
        matches!(r, Reply::ActionAck { .. }),
        "{ctx}: expected ActionAck, got {r:?}"
    );
}

fn assert_err(r: &Reply, code: &str, ctx: &str) {
    assert!(
        matches!(r, Reply::Error { error } if error.code == code),
        "{ctx}: expected {code}, got {r:?}"
    );
}

fn fuel_for(
    gd: &GameData,
    op: &str,
    base_value: f64,
    tier: usize,
    grade: usize,
    mat_v: f64,
    gp_mult: f64,
) -> i64 {
    let v_req = sim_rules::crafting::refinery::required_v_struct(gd, tier, op, grade).max(1) as f64;
    let req = RefineRequest {
        op: op.to_owned(),
        base_id: "phi_kiem".to_owned(),
        base_value,
        tier,
        from_tier: tier,
        grade,
        rho: (mat_v / v_req).max(1.0),
        hoa_purity: 80.0,
        furnace_level_eff: 4,
        gp_active: gp_mult < 1.0 - 1e-9,
        gp_fuel_mult: gp_mult,
        tier_value_scales: tier_value_scales_from_gd(gd),
        grade_power_mults: grade_power_mults_from_gd(gd),
        ..RefineRequest::default()
    };
    compute_fuel(gd, &req, gp_mult).max(0)
}

fn make_host(gd: Arc<GameData>, seed: u64, stones: f64) -> (SimHost, PersonId) {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    host.db_mut().upsert_place(
        PlaceId::from_raw(1).expect("pl1"),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Kiln Peak".to_owned(),
            kind: Some("town".to_owned()),
            market: Some(true),
            qi: Some(json!({ "layer1": { "p1": {
                "earth_fire_furnace": { "level": 4 }, "talisman_altar": { "level": 4 }
            } } })),
            ..PlaceRecord::default()
        },
    );
    let pid = PersonId::from_raw(1).expect("p1");
    let mut skills = OrdMap::new();
    skills.insert(
        "luyen_khi".to_owned(),
        SkillEntryRecord { level: 7, xp: 0.0 },
    );
    skills.insert("phu_luc".to_owned(), SkillEntryRecord { level: 9, xp: 0.0 });
    host.db_mut().upsert_person(
        pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Master Refiner".to_owned(),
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
                "elements": { "kim": 80.0, "hoa": 80.0, "thuy": 80.0, "moc": 60.0, "tho": 60.0 }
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
    host.year = 1200;
    host.season = 0;
    host.recompute_sim_hash();
    (host, pid)
}

fn add_mat(host: &mut SimHost, raw: u32, tpl: &str, rarity: i64, value: f64, qty: f64) -> String {
    let iid = ItemId::from_raw(raw).expect("mat");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl.to_owned()),
            name: Some(tpl.to_owned()),
            kind: Some("material".to_owned()),
            owner_id: Some("p1".to_owned()),
            rarity: Some(rarity),
            value: Some(value),
            qty: Some(qty),
            ..ItemRecord::default()
        },
    );
    iid.to_string()
}

fn add_art(host: &mut SimHost, raw: u32, tier: i64, grade: i64, atk: f64) {
    let iid = ItemId::from_raw(raw).expect("art");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            name: Some("Flying Sword".to_owned()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            owner_id: Some("p1".to_owned()),
            element: Some("kim".to_owned()),
            tier: Some(tier),
            grade: Some(grade),
            attack: Some(atk),
            value: Some(120.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
}

fn add_tal(host: &mut SimHost, raw: u32, tpl: &str, tier: i64, qty: f64, is_pb: bool) {
    let iid = ItemId::from_raw(raw).expect("tal");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl.to_owned()),
            name: Some(tpl.to_owned()),
            kind: Some("talisman".to_owned()),
            owner_id: Some("p1".to_owned()),
            is_phu_bao: is_pb.then_some(true),
            charges: is_pb.then_some(3.0),
            max_charges: is_pb.then_some(3.0),
            tier: Some(tier),
            qty: Some(qty),
            ..ItemRecord::default()
        },
    );
}

fn grant_sealable_art(host: &mut SimHost, pid: PersonId, art_id: &str) {
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.techniques.insert(
            format!("tech_{art_id}"),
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

#[test]
fn artifact_upgrade_uses_real_base_value_and_atomic_debit() {
    let gd = load_gd();
    let real_bv = artifact_base_value(&gd, "phi_kiem");
    assert!((real_bv - 20.0).abs() < 1e-6);
    let fuel_real = fuel_for(&gd, OP_TEMPER_A, real_bv, 1, 1, 200.0, 1.0);
    let fuel_buggy_100 = fuel_for(&gd, OP_TEMPER_A, 100.0, 1, 1, 200.0, 1.0);
    assert!(fuel_real < fuel_buggy_100);

    // 1. Atomic debit under active intact stage-3 dan_lo owned by s1: when purse satisfies
    //    `fuel_gp <= purse < fuel_no_gp` and `purse < fuel_gp + fee`, must refuse & burn 0 LT!
    let (mut host, pid) = make_host(Arc::clone(&gd), 42, 0.0);
    let sid = SectId::from_raw(1).expect("s1");
    host.db_mut().upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            name: "Kiln Sect".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    if let Some(pl) = host
        .db_mut()
        .places
        .get_mut(PlaceId::from_raw(1).expect("l1"))
    {
        pl.sect_id = Some("s1".to_owned());
    }
    let mut gp_extras = OrdMap::new();
    gp_extras.insert("fuel_mult".to_owned(), json!(0.70));
    let gp_rec = GreatProjectRecord {
        place_id: "l1".to_owned(),
        kind: "dan_lo".to_owned(),
        standing_state: "intact".to_owned(),
        stage: 3,
        extras: gp_extras,
        ..GreatProjectRecord::default()
    };
    host.db_mut()
        .great_projects
        .insert("l1".to_owned(), gp_rec.clone());
    let fee = sim_world::provinces::compute_gp_use_fee(host.db(), Some(&gd), &gp_rec, pid);
    assert!(
        fee > 0,
        "intact stage-3 sect-held dan_lo must compute positive fee"
    );

    add_art(&mut host, 10, 1, 1, 12.0);
    if let Some(it) = host
        .db_mut()
        .items
        .get_mut(ItemId::from_raw(10).expect("10"))
    {
        it.affixes = Some(
            json!([{"id": "duong_cong", "word": "Dương Công", "stat": "attack", "op": "add", "value": 5.0, "scope": "combat"}]),
        );
    }
    let mat_s = add_mat(&mut host, 11, "han_ngoc", 2, 200.0, 2.0);
    let fuel_gp = fuel_for(&gd, OP_TEMPER_A, real_bv, 1, 1, 200.0, 0.70);
    let underfunded = (fuel_gp + 1).min(fuel_real - 1).max(1);
    assert!(underfunded >= fuel_gp && underfunded < fuel_real && underfunded < fuel_gp + fee);
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        underfunded as f64,
        &MoneyCause::Custom("underfunded".to_owned()),
    );
    let bal_before = host.db().ledger.balance(&Holder::Player);
    let r_ref = ref_cmd(
        &mut host,
        "temper_affixes",
        Some("i10"),
        None,
        None,
        &[&mat_s],
    );
    assert_err(&r_ref, "insufficient_stones", "combined fuel+fee refusal");
    let bal_after = host.db().ledger.balance(&Holder::Player);
    let m11 = ItemId::from_raw(11).expect("m");
    assert!((bal_after - bal_before).abs() < 1e-6);
    assert_eq!(host.db().items.get(m11).and_then(|i| i.qty), Some(2.0));

    // 2. Top up to exact `fuel_gp + fee` -> succeeds, transfers `fee` to s1 treasury (no burn)!
    let exact_need = (fuel_gp + fee) as f64;
    let buggy_gp = fuel_for(&gd, OP_TEMPER_A, 100.0, 1, 1, 200.0, 0.70);
    assert!(exact_need < (buggy_gp + fee) as f64);
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        exact_need - bal_after,
        &MoneyCause::Custom("topup".to_owned()),
    );
    let r_ok = ref_cmd(
        &mut host,
        "temper_affixes",
        Some("i10"),
        None,
        None,
        &[&mat_s],
    );
    assert_ack(&r_ok, "real-base temper_affixes");
    assert!(host.db().ledger.balance(&Holder::Player).abs() < 1e-6);
    assert!((host.db().ledger.balance(&Holder::Sect(sid)) - fee as f64).abs() < 1e-6);
    assert!(host.db().ledger_gap().abs() < 1e-6);
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p.season_time_used),
        Some(1.0)
    );
}

#[test]
fn refining_1based_tier_named_forge_and_unique_block() {
    let gd = load_gd();
    let craftable = |k: &str| is_craftable_named(&gd, gd.named_items.get_by_key(k).expect(k));
    assert!(craftable("blade-sword-intent-jade"));
    assert!(!craftable("blade-thousand-cut-sword"));
    assert!(!craftable("blade-sword-nest-flag"));

    let (mut host, pid) = make_host(Arc::clone(&gd), 101, 50_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.known_blueprints = vec![
            json!("blade-sword-intent-jade"),
            json!("blade-thousand-cut-sword"),
            json!("blade-sword-nest-flag"),
        ];
    }
    let m1 = add_mat(&mut host, 20, "han_ngoc", 3, 500.0, 5.0);
    let m2 = add_mat(&mut host, 21, "xich_dong", 3, 500.0, 5.0);
    let r0 = ref_cmd(
        &mut host,
        "named_forge",
        None,
        Some("blade-sword-intent-jade"),
        Some(0),
        &[&m1, &m2],
    );
    assert_err(&r0, "invalid_tier", "wire tier=0");
    for blk in ["blade-thousand-cut-sword", "blade-sword-nest-flag"] {
        let rb = ref_cmd(
            &mut host,
            "named_forge",
            None,
            Some(blk),
            Some(2),
            &[&m1, &m2],
        );
        assert_err(&rb, "not_craftable", blk);
    }

    // Craftable named forge at wire tier=2 -> stores 0-based tier=1, typed maker_id & reserve_arts.
    let mut forged_named: Option<ItemRecord> = None;
    for attempt in 0..12_u64 {
        let (mut h, p_id) = make_host(Arc::clone(&gd), 300 + attempt, 50_000.0);
        if let Some(p) = h.db_mut().people.get_mut(p_id) {
            p.known_blueprints = vec![json!("blade-sword-intent-jade")];
        }
        let ma = add_mat(&mut h, 20, "han_ngoc", 3, 500.0, 2.0);
        let mb = add_mat(&mut h, 21, "xich_dong", 3, 500.0, 2.0);
        let rep = ref_cmd(
            &mut h,
            "named_forge",
            None,
            Some("blade-sword-intent-jade"),
            Some(2),
            &[&ma, &mb],
        );
        assert_ack(&rep, "named");
        if let Some(it) = h.db().items.iter().find_map(|(_, it)| {
            (it.named.as_deref() == Some("blade-sword-intent-jade")).then(|| it.clone())
        }) {
            forged_named = Some(it);
            break;
        }
    }
    let named_item = forged_named.expect("named forge should succeed within 12 seeds");
    assert_eq!(
        (named_item.tier, named_item.maker_id.as_deref()),
        (Some(1), Some("p1"))
    );
    assert!(
        named_item
            .reserve_arts
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|a| a
                .iter()
                .any(|v| v.as_str() == Some("blade-sword-intent-aura")))
    );
    assert!(named_item.value.unwrap_or(0.0) > 0.0);

    // Custom forge at wire tier=2 with high-value materials rolls non-zero grade & stats.
    let mut forged_custom: Option<ItemRecord> = None;
    for attempt in 0..16_u64 {
        let (mut h, _) = make_host(Arc::clone(&gd), 500 + attempt, 50_000.0);
        let ma = add_mat(&mut h, 30, "han_ngoc", 4, 1500.0, 2.0);
        let mb = add_mat(&mut h, 31, "xich_dong", 4, 1500.0, 2.0);
        let rep = ref_cmd(
            &mut h,
            "custom_forge",
            None,
            Some("phi_kiem"),
            Some(2),
            &[&ma, &mb],
        );
        assert_ack(&rep, "custom");
        if let Some(it) = h.db().items.iter().find_map(|(_, it)| {
            (it.kind.as_deref() == Some("artifact") && it.grade.unwrap_or(0) > 0)
                .then(|| it.clone())
        }) {
            forged_custom = Some(it);
            break;
        }
    }
    let custom_item = forged_custom.expect("custom forge should roll non-zero grade");
    assert_eq!(
        (custom_item.tier, custom_item.maker_id.as_deref()),
        (Some(1), Some("p1"))
    );
    assert!(custom_item.grade.unwrap_or(0) >= 1 && custom_item.value.unwrap_or(0.0) > 0.0);
}

#[test]
fn phu_bao_sealing_schema_tradable_and_multi_end_cancel() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 77, 100_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.sealing_exhaustion_seasons = 2;
    }
    grant_sealable_art(&mut host, pid, "answering-cut");
    add_tal(&mut host, 40, "hoa_cau", 2, 2.0, false);
    add_tal(&mut host, 41, "kim_cuong", 2, 1.0, false);
    add_mat(&mut host, 45, "tinh_thiet", 3, 400.0, 6.0);

    // 1. Rejection gates (1-based wire tiers 3/4 -> realm 2/3): exhaustion, pattern, realm.
    assert_err(&seal_begin(&mut host, "i41", 3), "sealing_exhausted", "exh");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sealing_exhaustion_seasons = 0;
    }
    assert_err(&seal_begin(&mut host, "i41", 3), "pattern_required", "pat");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.known_talisman_patterns = vec![json!("phu_bao_t2"), json!("phu_bao_t3")];
    }
    assert_err(&seal_begin(&mut host, "i41", 4), "realm_too_low", "tier");

    // 2. Explicit `item_id: i41` honored; `multi_end` cancels & refunds ink + unreserves i41.
    let bal_pre = host.db().ledger.balance(&Holder::Player);
    assert_ack(&seal_begin(&mut host, "i41", 3), "begin");
    let (i40, i41) = (
        ItemId::from_raw(40).expect("40"),
        ItemId::from_raw(41).expect("41"),
    );
    assert_eq!(
        host.db().items.get(i41).and_then(|i| i.reserved),
        Some(true)
    );
    assert_ne!(
        host.db().items.get(i40).and_then(|i| i.reserved),
        Some(true)
    );
    assert!(host.db().ledger.balance(&Holder::Player) < bal_pre);
    assert_ack(
        &ref_cmd(&mut host, "multi_end", None, None, None, &[]),
        "multi_end cancel",
    );
    assert_eq!(
        host.db().items.get(i41).and_then(|i| i.reserved),
        Some(false)
    );
    assert!((host.db().ledger.balance(&Holder::Player) - bal_pre).abs() < 1e-6);

    // 3. Complete seal on stacked i40 (qty=2) -> emits v1 tradable Phù Bảo passing outbound check.
    let mut emitted_pb: Option<(ItemId, ItemRecord, SimHost)> = None;
    for attempt in 0..12_u64 {
        let (mut h, p_id) = make_host(Arc::clone(&gd), 800 + attempt, 100_000.0);
        if let Some(p) = h.db_mut().people.get_mut(p_id) {
            p.realm_index = 2;
            p.known_talisman_patterns = vec![json!("phu_bao_t2")];
        }
        grant_sealable_art(&mut h, p_id, "answering-cut");
        add_tal(&mut h, 40, "hoa_cau", 2, 2.0, false);
        add_mat(&mut h, 45, "tinh_thiet", 3, 400.0, 6.0);
        assert_ack(&seal_begin(&mut h, "i40", 3), "b");
        let max_steps = h
            .db()
            .people
            .get(p_id)
            .and_then(|p| p.sealing_job.as_ref()?.get("max_steps")?.as_u64())
            .unwrap_or(2);
        for _ in 0..max_steps {
            if let Some(p) = h.db_mut().people.get_mut(p_id) {
                p.season_time_used = Some(0.0);
            }
            h.session_mut().season_time_used = 0.0;
            assert_ack(
                &ref_cmd(&mut h, "multi_step", None, None, None, &[]),
                "step",
            );
        }
        let found = h
            .db()
            .items
            .iter()
            .find_map(|(id, it)| (it.is_phu_bao == Some(true)).then(|| (id, it.clone())));
        if let Some((pb_id, pb)) = found {
            emitted_pb = Some((pb_id, pb, h));
            break;
        }
    }
    let (pb_id, pb, h_ok) = emitted_pb.expect("Phù Bảo seal should succeed within 12 seeds");
    assert_eq!(
        (pb.kind.as_deref(), pb.is_phu_bao, pb.bound),
        (Some("talisman"), Some(true), Some(false))
    );
    assert_eq!((pb.tier, pb.rarity, pb.qty), (Some(2), Some(4), Some(1.0)));
    assert_eq!(
        (pb.charges, pb.max_charges, pb.default_guard.as_ref()),
        (Some(3.0), Some(3.0), Some(&json!("hp_le_50")))
    );
    assert_eq!(
        (pb.maker_id.as_deref(), pb.blind_auto_arm),
        (Some("p1"), Some(true))
    );
    assert_eq!(
        (pb.sealed_art_id.as_deref(), pb.sealed_element.as_deref()),
        (Some("answering-cut"), Some("kim"))
    );
    assert!(
        pb.sealed_l4_pts
            .as_ref()
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0
    );
    assert!(pb.v_q0.unwrap_or(0.0) > 0.0 && pb.value.unwrap_or(0.0) > 0.0);
    // RC16-5A-14: Phù Bảo sealing preserves source item (`qty` stays `2.0`, unreserved).
    assert_eq!(h_ok.db().items.get(i40).and_then(|i| i.qty), Some(2.0));
    assert_eq!(
        h_ok.db().items.get(i40).and_then(|i| i.reserved),
        Some(false)
    );
    assert_eq!(
        validate_outbound_item(h_ok.db(), pid, "l1", pb_id, false),
        Ok(())
    );
}

#[test]
fn unslot_talisman_phu_bao_and_utility_contexts_evade_conceal() {
    let gd = load_gd();
    let (mut h, pid) = make_host(Arc::clone(&gd), 99, 1_000.0);
    for (raw, tpl, is_pb) in [
        (50_u32, "hoa_cau", false),
        (51, "kim_cuong", false),
        (52, "phu_bao", true),
        (53, "than_hanh", false),
        (54, "an_than", false),
        (55, "pha_canh", false),
    ] {
        add_tal(&mut h, raw, tpl, 2, 1.0, is_pb);
    }
    for (tpl, id) in [("hoa_cau", "i50"), ("kim_cuong", "i51"), ("phu_bao", "i52")] {
        let cmd = Command::CraftAction {
            action: "slot_talisman".to_owned(),
            recipe_id: tpl.to_owned(),
            qty: 1,
            target_item_id: Some(id.to_owned()),
            herb_picks: None,
        };
        assert_ack(&send_cmd(&mut h, cmd), tpl);
    }
    let p = h.db().people.get(pid).expect("p1");
    let slotted = p
        .slotted_talismans
        .as_ref()
        .and_then(Value::as_array)
        .expect("slots");
    assert_eq!(slotted.len(), 2);
    assert_eq!(
        slotted[0].get("template_id").and_then(Value::as_str),
        Some("hoa_cau")
    );
    assert_eq!(
        slotted[1].get("template_id").and_then(Value::as_str),
        Some("kim_cuong")
    );
    assert_eq!(
        p.slotted_phu_bao
            .as_ref()
            .and_then(|v| v.get("item_id")?.as_str()),
        Some("i52")
    );

    // RC5A-P2-08: guard on Phù Bảo never touches combat_talisman_guards; guard on i51 updates slot 1 only.
    assert_ack(
        &tal_cmd(
            &mut h,
            "set_talisman_guard",
            Some("hp_le_30"),
            Some("i52"),
            None,
        ),
        "pb",
    );
    let p = h.db().people.get(pid).expect("p1");
    let pb_g = p
        .slotted_phu_bao
        .as_ref()
        .and_then(|v| v.get("guard_spec")?.as_array()?.first()?.as_str());
    let i52 = ItemId::from_raw(52).expect("52");
    assert_eq!(pb_g, Some("hp_le_30"));
    assert_eq!(
        h.db()
            .items
            .get(i52)
            .and_then(|i| i.default_guard.as_ref()?.as_str()),
        Some("hp_le_30")
    );
    assert!(!p.extras.contains_key("combat_talisman_guards"));

    assert_ack(
        &tal_cmd(
            &mut h,
            "set_talisman_guard",
            Some("qi_ge_40"),
            Some("i51"),
            None,
        ),
        "s1",
    );
    let guards = h
        .db()
        .people
        .get(pid)
        .and_then(|p| p.extras.get("combat_talisman_guards")?.as_object())
        .expect("g");
    assert_eq!(guards.get("1").and_then(Value::as_str), Some("qi_ge_40"));
    assert!(!guards.contains_key("0"));

    // IC-15 / RC5A-P1-18: unslot_talisman clears Phù Bảo and combat talisman cleanly.
    assert_ack(
        &tal_cmd(&mut h, "unslot_talisman", None, Some("i52"), None),
        "unslot pb",
    );
    assert!(
        h.db()
            .people
            .get(pid)
            .expect("p1")
            .slotted_phu_bao
            .is_none()
    );
    assert_ack(
        &tal_cmd(&mut h, "unslot_talisman", None, Some("i50"), None),
        "unslot i50",
    );
    let rem = h
        .db()
        .people
        .get(pid)
        .and_then(|p| p.slotted_talismans.as_ref()?.as_array())
        .expect("rem");
    assert_eq!(
        (rem.len(), rem[0].get("item_id").and_then(Value::as_str)),
        (1, Some("i51"))
    );

    // Utility contexts: evade (than_hanh), conceal (an_than), breakthrough (pha_canh) + toggle-off cleanup.
    assert_err(
        &tal_util(&mut h, "evade", Some("i54"), true),
        "wrong_talisman_context",
        "bad evade",
    );
    assert_ack(&tal_util(&mut h, "evade", Some("i53"), true), "evade");
    assert_ack(&tal_util(&mut h, "conceal", Some("i54"), true), "conceal");
    assert_ack(&tal_util(&mut h, "conceal", None, false), "conceal off");
    let p_after = h.db().people.get(pid).expect("p1");
    assert!(!p_after.extras.contains_key("utility_talisman:conceal"));
    assert!(!p_after.extras.contains_key("utility_talisman_item:conceal"));

    assert_err(
        &tal_util(&mut h, "breakthrough", Some("i54"), true),
        "wrong_talisman_context",
        "bad bt",
    );
    assert_ack(&tal_util(&mut h, "breakthrough", Some("i55"), true), "bt");
    if let Some(pm) = h.db_mut().people.get_mut(pid) {
        pm.talisman_used = Some(true);
    }
    assert_err(
        &tal_util(&mut h, "breakthrough", Some("i55"), true),
        "talisman_used",
        "bt used",
    );
}
