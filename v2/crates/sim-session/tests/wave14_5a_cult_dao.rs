//! Wave 14 Sub-Lane `5A` mandatory regression tests (Part B: Cultivation, Tribulation,
//! Breakthrough Pavilion, Treasures, Equipment Slots, Manuals & Dao Glimpse/Reroll).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId, SectId};
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    let _ = CELL.set(loaded.clone());
    Ok(loaded)
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })
    .unwrap_or_default();
    serde_json::from_slice(&host.post(&bytes)).unwrap_or_else(|e| Reply::Error {
        error: sim_api::WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn assert_ack(reply: Reply) -> String {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
    match reply {
        Reply::ActionAck { message, .. } => message,
        _ => String::new(),
    }
}

fn assert_err(reply: Reply, want: &str) {
    assert!(
        matches!(reply, Reply::Error { .. }),
        "expected Error({want}), got {reply:?}"
    );
    if let Reply::Error { error } = reply {
        assert_eq!(error.code, want, "wrong error: {error:?}");
    }
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>, PersonId), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let pid = PersonId::from_u32(1).ok_or("pid")?;
    let lid = PlaceId::from_u32(1).ok_or("lid")?;
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let tv = sim_rules::cultivation::ladder::bar_cost(&g, realm) + 200.0;
    let place = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "density": 2.0,
        "qi": {"shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
               "abode": {"owner": "p1", "grade": 2, "state": "open"}}
    }))
    .map_err(|e| e.to_string())?;
    let person: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Test Cultivator", "alive": true, "is_player": true,
        "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
        "tu_vi": tv, "vitality": 1.0, "birth_mode": "thien_dinh",
        "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
        "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
        "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0, "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid, place);
    host.db_mut().upsert_person(pid, person);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().rebuild_indices();
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 10_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok((host, g, pid))
}

fn add_item(host: &mut SimHost, id_num: u32, raw: Value) -> ItemId {
    let iid_opt = ItemId::from_u32(id_num);
    assert!(iid_opt.is_some(), "invalid item id {id_num}");
    let iid = iid_opt.unwrap_or(ItemId::new(std::num::NonZeroU32::MIN));
    let parsed: Result<ItemRecord, _> = serde_json::from_value(raw);
    assert!(parsed.is_ok(), "invalid item fixture: {parsed:?}");
    let mut rec = parsed.unwrap_or_default();
    rec.id = iid.to_string();
    host.db_mut().upsert_item(iid, rec);
    iid
}

#[test]
fn rc14_5a_15_59_46_dao_slip_gates_and_glimpse_reroll() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(15, 0)?;
    let slip = add_item(
        &mut host,
        20,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": "dao_slip", "qty": 2.0}),
    );
    let any_way = g
        .dao_ways
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("way")?;
    assert_err(
        cmd(
            &mut host,
            Command::UseItem {
                item_id: slip.to_string(),
                target_id: Some(any_way),
            },
        ),
        "realm_too_low",
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 1;
        p.extras
            .insert("dao_focus_category".to_owned(), json!("combat"));
    }
    let _ = assert_ack(cmd(
        &mut host,
        Command::UseItem {
            item_id: slip.to_string(),
            target_id: Some("not_a_real_way_override".to_owned()),
        },
    ));
    let first_offers = host.session().pending_way_glimpse["offers"]
        .as_array()
        .cloned()
        .unwrap_or_default();
    assert!(!first_offers.is_empty());
    assert_eq!(
        host.session().pending_way_glimpse["slot_key"].as_str(),
        Some("1")
    );
    assert_eq!(
        host.session().pending_way_glimpse["focus_category"].as_str(),
        Some("combat")
    );

    let _ = assert_ack(cmd(&mut host, Command::WayGlimpse { slot_index: 0 }));
    assert_eq!(
        host.session().pending_way_glimpse["rerolls_used"].as_i64(),
        Some(1)
    );
    assert_err(
        cmd(&mut host, Command::WayGlimpse { slot_index: 0 }),
        "reroll_exhausted",
    );
    let _ = assert_ack(cmd(
        &mut host,
        Command::WayApply {
            way_id: "decline".to_owned(),
            node_id: 0,
        },
    ));
    assert_err(
        cmd(
            &mut host,
            Command::UseItem {
                item_id: slip.to_string(),
                target_id: None,
            },
        ),
        "glimpse_already_used",
    );
    Ok(())
}

#[test]
fn rc14_5a_16_18_49_tinh_that_gp_and_cap23_opt_in_and_clean_msg() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(16, 0)?;
    let s1 = SectId::from_u32(1).ok_or("s1")?;
    host.db_mut().upsert_sect(
        s1,
        serde_json::from_value(json!({"id": "s1", "key": "s1", "name": "S1", "status": "active"}))
            .map_err(|e| e.to_string())?,
    );
    if let Some(pl) = host
        .db_mut()
        .places
        .get_mut(PlaceId::from_u32(1).ok_or("l1")?)
    {
        pl.sect_id = Some("s1".to_owned());
    }
    let tag0 = g
        .realms
        .iter()
        .nth(1)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref()?.get("item_tag")?.as_str())
        .ok_or("tag0")?
        .to_owned();
    let pill = add_item(
        &mut host,
        30,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag0, "qty": 5.0, "quality": 1}),
    );
    host.db_mut().great_projects.insert(
        "l1".to_owned(),
        serde_json::from_value(json!({
            "id": "l1", "place_id": "l1", "kind": "tinh_that",
            "founder_sect_id": "s1", "stage": 1, "refinement": 1, "standing_state": "intact"
        }))
        .map_err(|e| e.to_string())?,
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.capabilities = Some(json!([23]));
        p.age = 20.0;
    }
    let msg = assert_ack(cmd(
        &mut host,
        Command::AttemptBreakthrough {
            pill_item_id: Some(pill.to_string()),
            use_talisman: false,
            burn_life: None,
            confirm_bare: None,
        },
    ));
    assert!(
        !msg.contains("chance=") && !msg.contains("roll="),
        "leaky msg: {msg}"
    );
    assert_eq!(host.db().ledger.balance(&Holder::Sect(s1)), 0.0);
    let p_after = host.db().people.get(pid).ok_or("p")?;
    assert!(
        p_after
            .cap_used
            .as_ref()
            .and_then(|v| v.get("23"))
            .is_none()
    );
    Ok(())
}

#[test]
fn rc14_5a_17_25_tribulation_per_tier_stock_and_formation_fuel() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(17, 2)?;
    let _t4 = add_item(
        &mut host,
        40,
        json!({"owner_id": "p1", "kind": "talisman", "template_id": "hoa_cau", "qty": 1.0, "tier": 4, "is_phu_bao": false}),
    );
    let t0 = add_item(
        &mut host,
        41,
        json!({"owner_id": "p1", "kind": "talisman", "template_id": "hoa_cau", "qty": 100.0, "tier": 0, "is_phu_bao": false}),
    );
    let tag2 = g
        .realms
        .iter()
        .nth(3)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref()?.get("item_tag")?.as_str())
        .ok_or("tag2")?
        .to_owned();
    let pill = add_item(
        &mut host,
        42,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tag2, "qty": 2.0, "quality": 3}),
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.slotted_talismans =
            Some(json!([{"template_id": "hoa_cau", "tier": 4, "guard": "always"}]));
        p.diagram = Some(
            serde_json::from_value(json!({"id": "truong_xa", "level": 1, "lay": true}))
                .map_err(|e| e.to_string())?,
        );
    }
    host.session_mut().tribulation_enabled = true;
    let _ = cmd(
        &mut host,
        Command::AttemptBreakthrough {
            pill_item_id: Some(pill.to_string()),
            use_talisman: false,
            burn_life: None,
            confirm_bare: None,
        },
    );
    assert_eq!(host.db().items.get(t0).and_then(|i| i.qty), Some(100.0));
    assert!(host.db().ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc14_5a_19_43_44_58_treasures_vein_core_cleanse_variants_and_add_elem() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(19, 2)?;
    let vc = add_item(
        &mut host,
        50,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": "dia_mach_linh_tam", "qty": 1.0}),
    );
    let lid = PlaceId::from_u32(1).ok_or("l1")?;
    let d_before = host
        .db()
        .places
        .get(lid)
        .and_then(|p| p.density)
        .unwrap_or(0.0);
    let _ = assert_ack(cmd(
        &mut host,
        Command::UseItem {
            item_id: vc.to_string(),
            target_id: Some("moc".to_owned()),
        },
    ));
    let pl = host.db().places.get(lid).ok_or("pl")?;
    // RC16-5A-17: `abode_vein_core` appends `qi["layer3"]` without mutating base `pl.density`.
    assert!((pl.density.unwrap_or(0.0) - d_before).abs() < 1e-6);
    let l3 = pl
        .qi
        .as_ref()
        .and_then(|q| q.get("layer3"))
        .and_then(Value::as_array)
        .ok_or("l3")?;
    assert!(
        l3.iter()
            .any(|e| e["active"].as_bool() == Some(true) && e["push"]["moc"].as_f64().is_some())
    );

    let capped: Vec<String> = g
        .items_recipes
        .recipes
        .iter()
        .filter(|(_, _, r)| {
            r.effect
                .get("max_uses")
                .and_then(DataVal::as_i64)
                .unwrap_or(0)
                > 0
        })
        .take(2)
        .map(|(_, k, _)| k.to_owned())
        .collect();
    if capped.len() == 2 {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.pill_uses = Some(json!({ &capped[0]: 2, &capped[1]: 2 }));
        }
        let cl = add_item(
            &mut host,
            51,
            json!({"owner_id": "p1", "kind": "treasure", "template_id": "tay_tran_linh_tuyen", "qty": 1.0}),
        );
        let _ = assert_ack(cmd(
            &mut host,
            Command::UseItem {
                item_id: cl.to_string(),
                target_id: None,
            },
        ));
        let uses = host
            .db()
            .people
            .get(pid)
            .and_then(|p| p.pill_uses.as_ref())
            .ok_or("uses")?;
        assert_eq!(uses[&capped[0]].as_i64(), Some(1));
        assert_eq!(uses[&capped[1]].as_i64(), Some(1));
    }

    let fruit = add_item(
        &mut host,
        52,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": "linh_can_qua", "qty": 1.0}),
    );
    assert_err(
        cmd(
            &mut host,
            Command::UseItem {
                item_id: fruit.to_string(),
                target_id: None,
            },
        ),
        "needs_element",
    );

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.linh_can = Some(
            json!({"elements": {"moc": 50.0, "hoa": 50.0, "thuy": 50.0}, "variants": {"bang": 50.0}}),
        );
    }
    let void_cat = add_item(
        &mut host,
        53,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": "thai_hu_khong_tinh", "qty": 1.0}),
    );
    assert_err(
        cmd(
            &mut host,
            Command::UseItem {
                item_id: void_cat.to_string(),
                target_id: None,
            },
        ),
        "requirement_unmet",
    );
    let ice_cat = add_item(
        &mut host,
        54,
        json!({"owner_id": "p1", "kind": "treasure", "template_id": "han_bang_linh_phach", "qty": 1.0}),
    );
    let _ = assert_ack(cmd(
        &mut host,
        Command::UseItem {
            item_id: ice_cat.to_string(),
            target_id: None,
        },
    ));
    let lc_after = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.linh_can.as_ref())
        .ok_or("lc")?;
    assert_eq!(lc_after["elements"]["thuy"].as_f64(), Some(60.0));
    assert_eq!(lc_after["variants"]["bang"].as_f64(), Some(60.0));
    Ok(())
}

#[test]
fn rc14_5a_20_60_31_57_equip_slots_fallthrough_lethal_tech_and_phu_bao_pattern()
-> Result<(), String> {
    let (mut host, _g, pid) = host_with_player(20, 0)?;
    if let Some(p) = host.db_mut().people.get_mut(pid)
        && let Some(tp) = p.thien_phu.as_mut()
    {
        tp.than_hon = 5.0;
    }
    let w1 = add_item(
        &mut host,
        60,
        json!({"owner_id": "p1", "kind": "artifact", "base": "phi_kiem", "qty": 1.0}),
    );
    let w2 = add_item(
        &mut host,
        61,
        json!({"owner_id": "p1", "kind": "artifact", "base": "phi_kiem", "qty": 1.0}),
    );
    let e1 = add_item(
        &mut host,
        62,
        json!({"owner_id": "p1", "kind": "artifact", "base": "chuong", "qty": 1.0}),
    );
    let e2 = add_item(
        &mut host,
        63,
        json!({"owner_id": "p1", "kind": "artifact", "base": "chuong", "qty": 1.0}),
    );
    assert!(
        assert_ack(cmd(
            &mut host,
            Command::EquipItem {
                item_id: w1.to_string(),
                slot: None,
                replace_item_id: None,
            }
        ))
        .contains("weapon")
    );
    assert!(
        assert_ack(cmd(
            &mut host,
            Command::EquipItem {
                item_id: w2.to_string(),
                slot: None,
                replace_item_id: None,
            }
        ))
        .contains("extra")
    );
    assert!(
        assert_ack(cmd(
            &mut host,
            Command::EquipItem {
                item_id: e1.to_string(),
                slot: None,
                replace_item_id: None,
            }
        ))
        .contains("extra")
    );
    assert_err(
        cmd(
            &mut host,
            Command::EquipItem {
                item_id: e2.to_string(),
                slot: None,
                replace_item_id: None,
            },
        ),
        "slot_full",
    );
    if let Some(p) = host.db_mut().people.get_mut(pid)
        && let Some(tp) = p.thien_phu.as_mut()
    {
        tp.than_hon = 95.0;
    }
    assert!(
        assert_ack(cmd(
            &mut host,
            Command::EquipItem {
                item_id: e2.to_string(),
                slot: None,
                replace_item_id: None,
            }
        ))
        .contains("extra")
    );

    let pat = add_item(
        &mut host,
        64,
        json!({"owner_id": "p1", "kind": "talisman_pattern", "template_id": "phu_bao_t2", "qty": 1.0}),
    );
    let _ = assert_ack(cmd(
        &mut host,
        Command::LearnManual {
            item_id: pat.to_string(),
        },
    ));

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.age = 1_000.0;
        p.main_tech = Some("t_old".to_owned());
    }
    assert_err(
        cmd(
            &mut host,
            Command::SetCongPhapSlot {
                slot: "main".to_owned(),
                tech_id: Some(String::new()),
            },
        ),
        "needs_confirm",
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.main_tech.as_deref()),
        Some("t_old")
    );
    Ok(())
}
