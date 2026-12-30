//! Wave 14 Sub-Lane 5A Refining & Economy Craft regression tests (Part B — RC 12 + P2 27..41):
//! `RC14-5A-12`, `RC14-5A-27`, `RC14-5A-28`, `RC14-5A-29`, `RC14-5A-39`, `RC14-5A-40`, `RC14-5A-41`.

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{IdKey, ItemId, MAX_TABLE_ID, OrdMap, PersonId, PlaceId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonTechDefRecord, PersonTechRecord, SkillEntryRecord,
};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord};
use sim_rules::crafting::alchemy::{alchemy_config_from_gd, recipe_from_gd};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_world::economy::market_eval::{cargo_capacity, cargo_weight};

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

fn craft_op(h: &mut SimHost, action: &str, rec: &str, qty: u32, target: Option<&str>) -> Reply {
    send(
        h,
        Command::CraftAction {
            action: action.to_owned(),
            recipe_id: rec.to_owned(),
            qty,
            target_item_id: target.map(str::to_owned),
            herb_picks: None,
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
                qi: Some(json!({"density": 2.0, "abode": {"grade": 1, "state": "ruin"}})),
                ..PlaceRecord::default()
            },
        );
    }
    let pid = PersonId::new(NonZeroU32::MIN);
    let mut skills = OrdMap::new();
    for (k, lv) in [("luyen_khi", 7), ("phu_luc", 9), ("dan_dao", 5)] {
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
            attack: (base != "nhan" && base != "ngoc_boi").then_some(20.0),
            value: Some(120.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    iid.to_string()
}

fn affix_val(id: &str, val: f64) -> Value {
    json!({"id": id, "word": id, "stat": "attack", "op": "add", "value": val, "scope": "combat"})
}

#[test]
fn rc14_5a_27_nurture_alias_of_attune_natal() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 2700, 1_000.0);
    let aid = add_art(&mut host, 10, "phi_kiem", "kim", 1, 1);
    host.db_mut().people.get_mut(pid).expect("p").equipped = Some(json!({"weapon": aid}));
    assert_ack(
        &ref_op(&mut host, "nurture", Some(&aid), None, None, &[], None),
        "nurture",
    );
    let p = host.db().people.get(pid).expect("p");
    assert_eq!(
        (p.natal_item_id.as_deref(), p.natal_seasons),
        (Some("i10"), Some(0.0))
    );
    reset_season(&mut host, pid);
    assert_err(
        &ref_op(&mut host, "nurture", Some(&aid), None, None, &[], None),
        "already_attuned",
        "no double",
    );
    assert_eq!(
        host.db().people.get(pid).expect("p").natal_seasons,
        Some(0.0)
    );
}

#[test]
fn rc14_5a_28_temper_elevate_tier_raise_rules() {
    let gd = load_gd().expect("gd");
    let (mut h, pid) = make_host(Arc::clone(&gd), 2800, 50_000.0);
    let bad_base = add_art(&mut h, 10, "nonexistent_base", "kim", 0, 1);
    let ring = add_art(&mut h, 11, "nhan", "kim", 0, 1);
    let sword = add_art(&mut h, 12, "phi_kiem", "kim", 0, 1);
    let m_thuy = add_mat(&mut h, 13, "han_ngoc", "thuy", 2, 400.0, 4.0);
    assert_err(
        &ref_op(
            &mut h,
            "tier_raise",
            Some(&bad_base),
            None,
            None,
            &[&m_thuy],
            None,
        ),
        "invalid_base",
        "bad base",
    );
    assert_err(
        &ref_op(
            &mut h,
            "tier_raise",
            Some(&ring),
            None,
            None,
            &[&m_thuy],
            None,
        ),
        "zero_stat_jewellery",
        "ring",
    );
    assert_err(
        &ref_op(
            &mut h,
            "tier_raise",
            Some(&sword),
            None,
            None,
            &[&m_thuy],
            None,
        ),
        "missing_element_catalyst",
        "missing kim",
    );

    h.db_mut().people.get_mut(pid).expect("p").realm_index = 0;
    let t2_sword = add_art(&mut h, 14, "phi_kiem", "kim", 2, 2);
    let i14 = ItemId::from_raw(14).expect("14");
    h.db_mut().items.get_mut(i14).expect("it").affixes = Some(Value::Array(vec![
        affix_val("duong_cong", 5.0),
        affix_val("tinh_nhue", 4.0),
    ]));
    assert_err(
        &ref_op(
            &mut h,
            "temper_affixes",
            Some(&t2_sword),
            None,
            None,
            &[&m_thuy],
            None,
        ),
        "realm_too_low",
        "tier > realm",
    );
    h.db_mut().people.get_mut(pid).expect("p").realm_index = 3;
    h.db_mut()
        .items
        .get_mut(i14)
        .expect("it")
        .extras
        .insert("temper_count".to_owned(), json!(5));
    let m_r3 = add_mat(&mut h, 15, "tinh_thiet", "kim", 3, 2000.0, 6.0);
    let b0 = h.db().ledger.balance(&Holder::Player);
    assert_ack(
        &ref_op(
            &mut h,
            "temper_affixes",
            Some(&t2_sword),
            None,
            None,
            &[&m_r3],
            None,
        ),
        "6th temper allowed",
    );
    let cost_unlocked = b0 - h.db().ledger.balance(&Holder::Player);

    reset_season(&mut h, pid);
    let locked_orig = h
        .db()
        .items
        .get(i14)
        .and_then(|i| i.affixes.as_ref()?.as_array()?.first().cloned())
        .expect("a0");
    let locked_id = locked_orig
        .get("id")
        .and_then(Value::as_str)
        .expect("id")
        .to_owned();
    let b1 = h.db().ledger.balance(&Holder::Player);
    assert_ack(
        &ref_op(
            &mut h,
            "temper_affixes",
            Some(&t2_sword),
            None,
            None,
            &[&m_r3],
            Some(&locked_id),
        ),
        "locked temper",
    );
    let cost_locked = b1 - h.db().ledger.balance(&Holder::Player);
    assert!((cost_locked - 2.0 * cost_unlocked).abs() <= 2.0);
    assert_eq!(
        h.db()
            .items
            .get(i14)
            .and_then(|i| i.affixes.as_ref()?.as_array()?.first().cloned()),
        Some(locked_orig)
    );

    let mut elevated = false;
    for attempt in 0..20_u64 {
        let (mut he, _) = make_host(Arc::clone(&gd), 2850 + attempt, 50_000.0);
        let sw = add_art(&mut he, 20, "phi_kiem", "kim", 2, 2);
        let held = vec![affix_val("duong_cong", 5.0), affix_val("tinh_nhue", 4.0)];
        let i20 = ItemId::from_raw(20).expect("20");
        he.db_mut().items.get_mut(i20).expect("it").affixes = Some(Value::Array(held.clone()));
        let mat = add_mat(&mut he, 21, "tinh_thiet", "kim", 4, 3000.0, 4.0);
        let msg = assert_ack(
            &ref_op(
                &mut he,
                "elevate_grade",
                Some(&sw),
                None,
                None,
                &[&mat],
                None,
            ),
            "elevate G2->G3",
        );
        if !msg.contains("failed") {
            let it = he.db().items.get(i20).expect("it");
            let affs = it.affixes.as_ref().and_then(Value::as_array).expect("affs");
            let uniq: BTreeSet<&str> = affs
                .iter()
                .filter_map(|a| a.get("id").and_then(Value::as_str))
                .collect();
            assert_eq!((it.grade, affs.len(), uniq.len()), (Some(3), 3, 3));
            assert_eq!(&affs[0..2], &held[..]);
            assert!(
                it.arts
                    .as_ref()
                    .and_then(Value::as_array)
                    .is_some_and(|a| !a.is_empty())
            );
            elevated = true;
            break;
        }
    }
    assert!(elevated, "elevate_grade G2->G3 should succeed");
}

#[test]
fn rc14_5a_29_claim_abode_season_budget() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 2900, 10_000.0);
    host.db_mut().people.get_mut(pid).expect("p").home_id = None;
    host.db_mut()
        .people
        .get_mut(pid)
        .expect("p")
        .season_time_used = Some(0.5);
    host.session_mut().season_time_used = 0.5;
    assert_err(
        &craft_op(&mut host, "claim_abode", "l1", 1, None),
        "season_spent",
        "spent",
    );
    assert_eq!(host.db().people.get(pid).expect("p").home_id, None);
    reset_season(&mut host, pid);
    assert_ack(
        &craft_op(&mut host, "claim_abode", "l1", 1, None),
        "claim_abode",
    );
    let p = host.db().people.get(pid).expect("p");
    assert_eq!(
        (p.home_id.as_deref(), p.season_time_used),
        (Some("l1"), Some(1.0))
    );
}

#[test]
fn rc14_5a_39_multi_step_atomic_alloc_failure() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 3900, 100_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.known_talisman_patterns = vec![json!("phu_bao_t2")];
        p.techniques.insert(
            "tk_ac".to_owned(),
            PersonTechRecord {
                layer: Some(5),
                def: Some(Arc::new(PersonTechDefRecord {
                    abilities: vec![ItemAbilityEntry {
                        ability_id: "answering-cut".to_owned(),
                        unlock_layer: 1.0,
                    }],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
    }
    let mk = add_mat(&mut host, 10, "tinh_thiet", "kim", 3, 500.0, 3.0);
    assert_ack(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(3),
            &[&mk, &mk, &mk],
            Some("answering-cut"),
        ),
        "begin",
    );
    let steps = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.sealing_job.as_ref()?.get("max_steps")?.as_u64())
        .unwrap_or(2);
    for _ in 0..steps.saturating_sub(1) {
        reset_season(&mut host, pid);
        assert_ack(
            &ref_op(&mut host, "multi_step", None, None, None, &[], None),
            "mid",
        );
    }
    reset_season(&mut host, pid);
    host.db_mut()
        .next_ids
        .insert("items".to_owned(), MAX_TABLE_ID + 1);
    let job_before = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.sealing_job.clone());
    assert_err(
        &ref_op(&mut host, "multi_step", None, None, None, &[], None),
        "alloc_failed",
        "exhausted",
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.sealing_job.clone()),
        job_before
    );
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p.season_time_used),
        Some(0.0)
    );
    assert!(
        host.db()
            .items
            .get(ItemId::from_raw(10).expect("10"))
            .is_some()
    );
}

#[test]
fn rc14_5a_40_handle_craft_crit_extra_yield_cargo_precheck() {
    let gd = load_gd().expect("gd");
    let cfg = alchemy_config_from_gd(&gd);
    assert!(cfg.crit_extra_yield >= 1);
    let (mut host, pid) = make_host(Arc::clone(&gd), 4000, 5_000.0);
    host.db_mut().people.get_mut(pid).expect("p").realm_index = 0;
    let cap = cargo_capacity(host.db(), pid);
    host.db_mut().upsert_item(
        ItemId::from_raw(10).expect("h"),
        ItemRecord {
            id: "i10".to_owned(),
            template_id: Some("ngung_khi_thao".to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some("p1".to_owned()),
            age: Some(10.0),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    let recipe = recipe_from_gd(&gd, "tu_khi_dan").expect("r");
    let ballast = (cap - cargo_weight(host.db(), pid) - (i64::from(recipe.base_yield) - 2)).max(1);
    add_mat(&mut host, 11, "tinh_thiet", "kim", 1, 10.0, ballast as f64);
    assert_err(
        &craft_op(&mut host, "craft", "tu_khi_dan", 1, None),
        "cargo_full",
        "reserve crit_extra_yield",
    );
    host.db_mut()
        .items
        .get_mut(ItemId::from_raw(11).expect("11"))
        .expect("b")
        .qty = Some((ballast - i64::from(cfg.crit_extra_yield)).max(0) as f64);
    assert_ack(
        &craft_op(&mut host, "craft", "tu_khi_dan", 1, None),
        "fits base+crit",
    );
}

#[test]
fn rc14_5a_41_craft_action_tier_raise_multi_stack_autopick() {
    let gd = load_gd().expect("gd");
    let (mut host, _) = make_host(Arc::clone(&gd), 4100, 50_000.0);
    let sw = add_art(&mut host, 10, "phi_kiem", "kim", 0, 1);
    for raw in [11_u32, 12, 13] {
        add_mat(&mut host, raw, "han_ngoc", "thuy", 2, 60.0, 1.0);
    }
    add_mat(&mut host, 14, "tinh_thiet", "kim", 1, 15.0, 1.0);
    assert_ack(
        &craft_op(&mut host, "tier_raise", &sw, 1, Some(&sw)),
        "multi-stack autopick",
    );
}

#[test]
fn rc14_5a_12_shared_1based_wire_tier_across_forging_and_sealing() {
    let gd = load_gd().expect("gd");
    let (mut host, pid) = make_host(Arc::clone(&gd), 1200, 500_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.known_talisman_patterns = vec![json!("phu_bao_t2"), json!("phu_bao_t4")];
        p.techniques.insert(
            "tk_ac".to_owned(),
            PersonTechRecord {
                layer: Some(5),
                def: Some(Arc::new(PersonTechDefRecord {
                    abilities: vec![ItemAbilityEntry {
                        ability_id: "answering-cut".to_owned(),
                        unlock_layer: 1.0,
                    }],
                    ..PersonTechDefRecord::default()
                })),
                ..PersonTechRecord::default()
            },
        );
    }
    let mk = add_mat(&mut host, 10, "tinh_thiet", "kim", 4, 40_000.0, 6.0);
    for bad in [0_u32, 1, 2, 6] {
        assert_err(
            &ref_op(
                &mut host,
                "multi_begin",
                None,
                Some("seal_phu_bao"),
                Some(bad),
                &[&mk],
                Some("answering-cut"),
            ),
            "invalid_tier",
            "seal bad tier",
        );
    }
    assert_ack(
        &ref_op(
            &mut host,
            "multi_begin",
            None,
            Some("seal_phu_bao"),
            Some(5),
            &[&mk],
            Some("answering-cut"),
        ),
        "seal tier 5",
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.sealing_job.as_ref()?.get("tier")?.as_i64()),
        Some(4)
    );
    for bad in [0_u32, 6] {
        assert_err(
            &ref_op(
                &mut host,
                "custom_forge",
                None,
                Some("phi_kiem"),
                Some(bad),
                &[&mk],
                None,
            ),
            "invalid_tier",
            "custom bad tier",
        );
    }
}
