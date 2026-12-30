//! Integration tests for Wave 6A Lane 5:
//! - `T-049`: Alchemy `herb_picks` quality targeting (`rho > 1.0`), guardrails, strict `max_brews`
//!   enforcement, and authoritative `dual_furnace_available` / `max_brews` DTO flags.
//! - `T-051`: Atomic equipment swap (single-cap slot, Ring 1 vs Ring 2 via `slot: "ring:1"` and
//!   `replace_item_id`), zero item loss on invalid target, Natal side-tree subsidy revocation with
//!   strict `DaoPointBudget` conservation, real `has_cap17`, equippable-only `uncontrolled`,
//!   honest scoped item breakdowns, and `Command::PawnJunkBulk`.
//! - `T-052`: Spirit beast rename persistence across `.ttd2` save/load + authored guard,
//!   authoritative Rust evolution odds & requirements (`BeastDto` & `InsectColonyDto`), real
//!   `lifespan`/`upkeep_lt`/`beast_cap`/`colony_cap`/`mount_beast_id`/`swarm_load`/`swarm_budget`/
//!   `pen_level`, entity-ID-keyed `reorder_beast` & `reorder_colony`, per-entity
//!   `diet_feed_item_ids`, `bulk_tend_beasts` & `bulk_feed_beasts`, and bare/prefixed/synthesized
//!   colony Outliner pin resolution.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    AbodeDetailView, BeastsDetailView, Command, DaoDoView, FrontendBlock, InventoryView,
    MapSnapshotView, RefiningDetailView, Reply, ViewReq, WireError, WireRequest,
};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord, SkillEntryRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

type Res<T = ()> = Result<T, String>;

fn gd() -> Res<Arc<GameData>> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or_else(|| PersonId::new(NonZeroU32::MIN))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or_else(|| ItemId::new(NonZeroU32::MIN))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or_else(|| PlaceId::new(NonZeroU32::MIN))
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn send_view(host: &mut SimHost, view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn err_code(reply: &Reply) -> &str {
    match reply {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    }
}

fn find_base_with_role(data: &GameData, role: &str) -> Res<String> {
    data.combat_bases
        .iter()
        .find(|(_, _, b)| b.roles.iter().any(|r| r == role))
        .map(|(_, k, _)| k.to_owned())
        .ok_or_else(|| format!("no combat_base with role '{role}'"))
}

fn base_host(seed: u64, data: &Arc<GameData>, start_lt: f64) -> Res<(SimHost, PersonId, PlaceId)> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(data.clone());
    let mut db = WorldDb::default();
    let rid = RegionId::from_raw(1).ok_or("rid")?;
    let vid = ProvinceId::from_raw(1).ok_or("vid")?;
    let place = lid(1);
    let sid = SectId::from_raw(1).ok_or("sid")?;
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            key: "jade_sect".to_owned(),
            name: "Jade Valley Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some(place.to_string()),
            regions: vec![rid.to_string()],
            dials: Some(json!({"openness": 4, "tax": 2})),
            ..Default::default()
        },
    );
    db.regions.insert(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: "Central".to_owned(),
            holder: Some(json!(sid.to_string())),
            places: vec![place.to_string()],
            ..Default::default()
        },
    );
    db.provinces.insert(
        vid,
        ProvinceRecord {
            id: vid.to_string(),
            name: "Green Valley".to_owned(),
            region_id: rid.to_string(),
            seat_place: Some(place.to_string()),
            ..Default::default()
        },
    );
    db.places.insert(
        place,
        PlaceRecord {
            id: place.to_string(),
            name: "Jade Market".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some(rid.to_string()),
            province_id: Some(vid.to_string()),
            holder: Some(json!(sid.to_string())),
            sect_id: Some(sid.to_string()),
            tile: Some(json!([10, 10])),
            market: Some(true),
            ..Default::default()
        },
    );
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("id".to_owned(), json!("mk:s1"));
    mk_fields.insert("sect_id".to_owned(), json!(sid.to_string()));
    mk_fields.insert("hub_place_id".to_owned(), json!(place.to_string()));
    mk_fields.insert("regions".to_owned(), json!({ rid.to_string(): {} }));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk_fields,
        },
    );
    db.ledger
        .mint(
            &Holder::Pool(MarketKey(sid.to_string())),
            100_000.0,
            &MoneyCause::Custom("test_seed".to_owned()),
        )
        .map_err(|e| e.to_string())?;
    let p_id = pid(1);
    let mut skills = OrdMap::new();
    skills.insert("dan_dao".to_owned(), SkillEntryRecord { level: 4, xp: 0.0 });
    skills.insert("ngu_thu".to_owned(), SkillEntryRecord { level: 3, xp: 0.0 });
    let p = PersonRecord {
        id: p_id.to_string(),
        name: "Lin Qing".to_owned(),
        alive: true,
        is_player: true,
        age: 24.0,
        realm_index: 2,
        stage: 1,
        level: 25,
        level_peak: 25,
        location_id: Some(place.to_string()),
        home_id: Some(place.to_string()),
        abode_grade: Some(2),
        thien_phu: Some(sim_data::ThienPhuRecord {
            can_cot: 60.0,
            ngo_tinh: 60.0,
            than_hon: 80.0,
            khi_van: 60.0,
            ..Default::default()
        }),
        linh_can: Some(json!({
            "elements": { "hoa": 70.0, "moc": 65.0, "kim": 50.0, "thuy": 40.0 }
        })),
        skills: Some(skills),
        ..Default::default()
    };
    db.upsert_person(p_id, p);
    db.ledger.set_player_id_raw(Some(p_id));
    if start_lt > 0.0 {
        db.ledger
            .mint(
                &Holder::Player,
                start_lt,
                &MoneyCause::Custom("test_seed".to_owned()),
            )
            .map_err(|e| e.to_string())?;
    }
    host.install_world_state(
        1200,
        0,
        u64::from(p_id.as_u32()),
        u64::from(p_id.as_u32()),
        db,
        false,
    );
    Ok((host, p_id, place))
}

fn add_item(host: &mut SimHost, id_num: u32, mut it: ItemRecord) -> ItemId {
    let item_id = iid(id_num);
    it.id = item_id.to_string();
    host.db_mut().upsert_item(item_id, it);
    item_id
}

fn get_refining(host: &mut SimHost) -> Res<RefiningDetailView> {
    match send_view(host, ViewReq::RefiningDetail) {
        Reply::RefiningDetail(v) => Ok(v),
        other => Err(format!("expected RefiningDetail, got {other:?}")),
    }
}

fn get_abode(host: &mut SimHost) -> Res<AbodeDetailView> {
    match send_view(host, ViewReq::AbodeDetail) {
        Reply::AbodeDetail(v) => Ok(v),
        other => Err(format!("expected AbodeDetail, got {other:?}")),
    }
}

fn get_inventory(host: &mut SimHost) -> Res<InventoryView> {
    match send_view(
        host,
        ViewReq::Inventory {
            filter: None,
            category: None,
            offset: 0,
            limit: 100,
        },
    ) {
        Reply::Inventory(v) => Ok(v),
        other => Err(format!("expected Inventory, got {other:?}")),
    }
}

fn get_dao(host: &mut SimHost) -> Res<DaoDoView> {
    match send_view(host, ViewReq::DaoDoState { person_id: None }) {
        Reply::DaoDoState(v) => Ok(v),
        other => Err(format!("expected DaoDoState, got {other:?}")),
    }
}

fn get_beasts(host: &mut SimHost) -> Res<BeastsDetailView> {
    match send_view(host, ViewReq::BeastsDetail) {
        Reply::BeastsDetail(v) => Ok(v),
        other => Err(format!("expected BeastsDetail, got {other:?}")),
    }
}

fn get_map(host: &mut SimHost) -> Res<MapSnapshotView> {
    match send_view(
        host,
        ViewReq::MapSnapshot {
            lens: "sect_realms".to_owned(),
        },
    ) {
        Reply::MapSnapshot(v) => Ok(v),
        other => Err(format!("expected MapSnapshot, got {other:?}")),
    }
}

fn set_outliner_pins(host: &mut SimHost, pins: Vec<String>) -> Res {
    let rep = send_cmd(
        host,
        Command::UpdateFrontend {
            frontend: FrontendBlock {
                outliner_pins: pins,
                ..Default::default()
            },
        },
    );
    if matches!(rep, Reply::FrontendState { .. }) {
        Ok(())
    } else {
        Err(format!("UpdateFrontend failed: {rep:?}"))
    }
}

type AlchemyHerbSpec = (String, u32, f64, String);

fn find_alchemy_recipe(data: &GameData) -> Res<(String, Vec<AlchemyHerbSpec>)> {
    use sim_rules::crafting::alchemy::RecipeIngredient;
    for (_, key, rec) in data.items_recipes.recipes.iter() {
        let Some(parsed) = sim_rules::crafting::alchemy::recipe_from_gd(data, key) else {
            continue;
        };
        let mut herbs: Vec<(String, u32, f64, String)> = Vec::new();
        let mut ok = true;
        for ing in &parsed.ingredients {
            match ing {
                RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty,
                } if !herb_id.is_empty() && *qty > 0 => {
                    let el = data
                        .items_herbs
                        .herbs
                        .get_by_key(herb_id)
                        .map(|h| h.element.clone())
                        .filter(|s| !s.is_empty())
                        .unwrap_or_else(|| "hoa".to_owned());
                    herbs.push((herb_id.clone(), *qty, min_age.max(1.0), el));
                }
                RecipeIngredient::ElementValue { element, value } => {
                    let eq_params = sim_rules::crafting::herbs::herb_equiv_params_from_gd(data);
                    let Some((_, hk, _)) = data.items_herbs.herbs.iter().find(|(_, _, h)| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    }) else {
                        ok = false;
                        break;
                    };
                    let unit_v = sim_rules::crafting::herbs::herb_def_from_gd(data, hk)
                        .map_or(10.0, |hd| {
                            sim_rules::crafting::herbs::value_at(&hd, 1.0, eq_params).max(1.0)
                        });
                    let need_qty = (*value / unit_v).ceil().clamp(1.0, 20.0) as u32;
                    herbs.push((hk.to_owned(), need_qty, 1.0, element.clone()));
                }
                _ => {
                    ok = false;
                    break;
                }
            }
        }
        if ok && !herbs.is_empty() && rec.min_level <= 2 {
            return Ok((key.to_owned(), herbs));
        }
    }
    Err("no low-level herb alchemy recipe found".to_owned())
}

fn make_herb(owner: &str, tpl: &str, qty: f64, age: f64, el: &str) -> ItemRecord {
    ItemRecord {
        name: Some(tpl.to_owned()),
        kind: Some("herb".to_owned()),
        template_id: Some(tpl.to_owned()),
        owner_id: Some(owner.to_owned()),
        qty: Some(qty),
        age: Some(age),
        element: Some(el.to_owned()),
        value: Some(40.0),
        rarity: Some(2),
        ..Default::default()
    }
}

#[test]
fn t049_herb_picks_quality_targeting_and_guardrails() -> Res {
    let data = gd()?;
    let (recipe_id, recipe_herbs) = find_alchemy_recipe(&data)?;
    let (first_herb_tpl, first_need, first_age, first_el) = &recipe_herbs[0];

    // 1. Guardrails: planted herb, non-herb, mismatched herb, qty_exceeds_stack, not_owned.
    let (mut host, p_id, _) = base_host(49_001, &data, 50_000.0)?;
    let p_str = p_id.to_string();
    let mut planted = make_herb(&p_str, first_herb_tpl, 5.0, *first_age, first_el);
    planted.plot = Some(json!(0));
    let planted_id = add_item(&mut host, 10, planted);
    let non_herb_id = add_item(
        &mut host,
        11,
        ItemRecord {
            name: Some("Iron Ore".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("huyen_thiet".to_owned()),
            owner_id: Some(p_str.clone()),
            qty: Some(5.0),
            ..Default::default()
        },
    );
    let parsed_rec =
        sim_rules::crafting::alchemy::recipe_from_gd(&data, &recipe_id).ok_or("parsed recipe")?;
    let other_herb_tpl = data
        .items_herbs
        .herbs
        .iter()
        .find(|(_, k, h)| {
            !parsed_rec.ingredients.iter().any(|ing| match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb { herb_id, .. } => {
                    herb_id == k
                }
                sim_rules::crafting::alchemy::RecipeIngredient::ElementValue {
                    element, ..
                } => h.element == *element || h.elements.iter().any(|e| e == element),
            })
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("need alternate non-matching herb")?;
    let mismatch_id = add_item(
        &mut host,
        12,
        make_herb(&p_str, &other_herb_tpl, 3.0, 10.0, "thuy"),
    );
    let foreign_id = add_item(
        &mut host,
        13,
        make_herb("p999", first_herb_tpl, 3.0, *first_age, first_el),
    );
    let small_stack_id = add_item(
        &mut host,
        14,
        make_herb(&p_str, first_herb_tpl, 1.0, *first_age, first_el),
    );

    for (next_id, (tpl, need, age, el)) in (20_u32..).zip(recipe_herbs.iter()) {
        add_item(
            &mut host,
            next_id,
            make_herb(&p_str, tpl, f64::from(*need + 2), *age, el),
        );
    }

    let lt_before = host.db().ledger.balance(&Holder::Player);
    for (picks, want_code) in [
        (vec![planted_id.to_string()], "planted_herb"),
        (vec![non_herb_id.to_string()], "invalid_herb"),
        (vec![mismatch_id.to_string()], "herb_mismatch"),
        (vec![foreign_id.to_string()], "not_owned"),
        (
            vec![small_stack_id.to_string(), small_stack_id.to_string()],
            "qty_exceeds_stack",
        ),
    ] {
        let rep = send_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: recipe_id.clone(),
                qty: 1,
                target_item_id: None,
                herb_picks: Some(picks),
            },
        );
        assert_eq!(
            err_code(&rep),
            want_code,
            "expected {want_code}, got {rep:?}"
        );
        assert!(
            (host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6,
            "refused herb_picks must not burn LT"
        );
    }

    // 2. Compare baseline auto-pick (rho == 1.0 -> Q0) vs explicit high-rho `herb_picks` (rho > 1.0 -> Q>=1).
    let (mut host_base, p_base, _) = base_host(49_002, &data, 50_000.0)?;
    let (mut host_pick, p_pick, _) = base_host(49_002, &data, 50_000.0)?;
    let pb_str = p_base.to_string();
    let pp_str = p_pick.to_string();
    for h in [&mut host_base, &mut host_pick] {
        if let Some(p) = h.db_mut().people.get_mut(pid(1))
            && let Some(sk) = p.skills.as_mut()
            && let Some(e) = sk.get_mut("dan_dao")
        {
            e.level = 5;
        }
    }
    let mut id_cursor = 100_u32;
    let mut extra_picks: Vec<String> = Vec::new();
    for (tpl, need, age, el) in &recipe_herbs {
        add_item(
            &mut host_base,
            id_cursor,
            make_herb(&pb_str, tpl, f64::from(*need), *age, el),
        );
        let pick_iid = add_item(
            &mut host_pick,
            id_cursor,
            make_herb(&pp_str, tpl, f64::from(*need * 8), *age, el),
        );
        for _ in 0..(*need * 6) {
            extra_picks.push(pick_iid.to_string());
        }
        id_cursor += 1;
    }
    let spare_id = add_item(
        &mut host_pick,
        id_cursor + 50,
        make_herb(
            &pp_str,
            first_herb_tpl,
            f64::from(*first_need + 2),
            *first_age,
            first_el,
        ),
    );

    let r_base = send_cmd(
        &mut host_base,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.clone(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        matches!(r_base, Reply::ActionAck { .. }),
        "base brew failed: {r_base:?}"
    );
    let r_pick = send_cmd(
        &mut host_pick,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id,
            qty: 1,
            target_item_id: None,
            herb_picks: Some(extra_picks),
        },
    );
    assert!(
        matches!(r_pick, Reply::ActionAck { .. }),
        "pick brew failed: {r_pick:?}"
    );

    let pill_q = |h: &SimHost| -> i64 {
        h.db()
            .items
            .values()
            .filter(|it| it.kind.as_deref() == Some("pill"))
            .map(|it| it.quality.as_ref().and_then(Value::as_i64).unwrap_or(0))
            .max()
            .unwrap_or(-1)
    };
    let q_base = pill_q(&host_base);
    let q_pick = pill_q(&host_pick);
    assert_eq!(q_base, 0, "baseline 1x herb brew should yield Q0");
    assert!(
        q_pick > q_base,
        "explicit surplus herb_picks (rho=6.0) must raise pill quality above Q0 (base={q_base}, pick={q_pick})"
    );
    assert_eq!(
        host_pick.db().items.get(spare_id).and_then(|it| it.qty),
        Some(f64::from(*first_need + 2)),
        "unpicked spare stack must stay untouched when explicit herb_picks covered the brew"
    );
    Ok(())
}

#[test]
fn t049_dual_furnace_flags_and_strict_max_brews_clamp() -> Res {
    let data = gd()?;
    let (recipe_id, recipe_herbs) = find_alchemy_recipe(&data)?;
    let (mut host, p_id, _) = base_host(49_003, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    for (idx, (tpl, need, age, el)) in recipe_herbs.iter().enumerate() {
        add_item(
            &mut host,
            200 + idx as u32,
            make_herb(&p_str, tpl, f64::from(*need * 5), *age, el),
        );
    }

    let ref_v = get_refining(&mut host)?;
    let abode_v = get_abode(&mut host)?;
    assert_eq!(ref_v.dual_furnace_available, Some(false));
    assert_eq!(ref_v.max_brews, Some(1));
    assert!(!abode_v.dual_furnace_unlocked);
    assert_eq!(abode_v.dual_furnace_available, Some(false));
    assert_eq!(abode_v.max_brews, Some(1));

    for bad_qty in [0_u32, 2_u32] {
        let rep = send_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: recipe_id.clone(),
                qty: bad_qty,
                target_item_id: None,
                herb_picks: None,
            },
        );
        assert_eq!(
            err_code(&rep),
            "invalid_qty",
            "qty={bad_qty} should fail without Cap #10"
        );
    }

    // Unlock Cap #10 -> dual_furnace_available = true, max_brews = 2.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.capabilities = Some(json!([10]));
    }
    let ref_v2 = get_refining(&mut host)?;
    let abode_v2 = get_abode(&mut host)?;
    assert_eq!(ref_v2.dual_furnace_available, Some(true));
    assert_eq!(ref_v2.max_brews, Some(2));
    assert!(abode_v2.dual_furnace_unlocked);
    assert_eq!(abode_v2.dual_furnace_available, Some(true));
    assert_eq!(abode_v2.max_brews, Some(2));

    let rep3 = send_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.clone(),
            qty: 3,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert_eq!(
        err_code(&rep3),
        "invalid_qty",
        "qty=3 must still exceed Cap #10 max_brews=2"
    );

    let rep2 = send_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id,
            qty: 2,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        matches!(rep2, Reply::ActionAck { .. }),
        "qty=2 with Cap #10 must succeed: {rep2:?}"
    );
    Ok(())
}

fn make_gear(owner: &str, name: &str, base: &str, tier: i64, grade: i64) -> ItemRecord {
    ItemRecord {
        name: Some(name.to_owned()),
        kind: Some("artifact".to_owned()),
        base: Some(base.to_owned()),
        owner_id: Some(owner.to_owned()),
        tier: Some(tier),
        grade: Some(grade),
        rarity: Some(tier.max(1)),
        value: Some(200.0 * (tier.max(1) as f64)),
        qty: Some(1.0),
        attack: Some(15.0 * (tier.max(1) as f64)),
        ..Default::default()
    }
}

#[test]
fn t051_atomic_equip_swap_ring1_vs_ring2_and_zero_loss_on_error() -> Res {
    let data = gd()?;
    let ring_base = find_base_with_role(&data, "ring")?;
    let weap_base = find_base_with_role(&data, "weapon")?;
    let (mut host, p_id, _) = base_host(51_001, &data, 5_000.0)?;
    let p_str = p_id.to_string();

    let r1 = add_item(
        &mut host,
        301,
        make_gear(&p_str, "Ring A", &ring_base, 1, 1),
    );
    let r2 = add_item(
        &mut host,
        302,
        make_gear(&p_str, "Ring B", &ring_base, 1, 1),
    );
    let r3 = add_item(
        &mut host,
        303,
        make_gear(&p_str, "Ring C", &ring_base, 1, 2),
    );
    let r4 = add_item(
        &mut host,
        304,
        make_gear(&p_str, "Ring D", &ring_base, 1, 2),
    );
    let w1 = add_item(
        &mut host,
        305,
        make_gear(&p_str, "Sword 1", &weap_base, 1, 1),
    );
    let w2 = add_item(
        &mut host,
        306,
        make_gear(&p_str, "Sword 2", &weap_base, 1, 2),
    );

    for id in [r1, r2, w1] {
        let rep = send_cmd(
            &mut host,
            Command::EquipItem {
                item_id: id.to_string(),
                slot: None,
                replace_item_id: None,
            },
        );
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "initial equip {id}: {rep:?}"
        );
    }

    let inv0 = get_inventory(&mut host)?;
    let slot_of = |inv: &InventoryView, id: ItemId| -> Option<String> {
        inv.items
            .iter()
            .find(|c| c.id == id.to_string())
            .and_then(|c| c.equipped_slot.clone())
    };
    assert_eq!(slot_of(&inv0, r1).as_deref(), Some("ring"));
    assert_eq!(slot_of(&inv0, r2).as_deref(), Some("ring:1"));

    // 1. Atomic Ring 2 swap via `slot: Some("ring:1")` leaves Ring 1 untouched and returns Ring B cleanly.
    let rep_r2 = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: r3.to_string(),
            slot: Some("ring:1".to_owned()),
            replace_item_id: None,
        },
    );
    assert!(
        matches!(rep_r2, Reply::ActionAck { .. }),
        "ring:1 swap: {rep_r2:?}"
    );
    let inv1 = get_inventory(&mut host)?;
    assert_eq!(
        slot_of(&inv1, r1).as_deref(),
        Some("ring"),
        "Ring 1 must stay r1"
    );
    assert_eq!(
        slot_of(&inv1, r3).as_deref(),
        Some("ring:1"),
        "Ring 2 must now be r3"
    );
    assert_eq!(
        slot_of(&inv1, r2),
        None,
        "Displaced r2 must be unequipped, not lost"
    );
    assert!(
        host.db().items.get(r2).is_some(),
        "Displaced r2 must remain in WorldDb"
    );

    // 2. Atomic Ring 1 swap via `replace_item_id: Some(r1)` leaves Ring 2 (`r3`) in-place!
    let rep_r1 = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: r4.to_string(),
            slot: None,
            replace_item_id: Some(r1.to_string()),
        },
    );
    assert!(
        matches!(rep_r1, Reply::ActionAck { .. }),
        "replace_item_id swap: {rep_r1:?}"
    );
    let inv2 = get_inventory(&mut host)?;
    assert_eq!(
        slot_of(&inv2, r4).as_deref(),
        Some("ring"),
        "Ring 1 must now be r4"
    );
    assert_eq!(
        slot_of(&inv2, r3).as_deref(),
        Some("ring:1"),
        "Ring 2 must stay r3"
    );
    assert_eq!(slot_of(&inv2, r1), None);

    // 3. Invalid swap targets refuse atomically with zero lost gear.
    let bad_target = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: r1.to_string(),
            slot: None,
            replace_item_id: Some("i999999".to_owned()),
        },
    );
    assert_eq!(err_code(&bad_target), "replace_target_not_equipped");
    let bad_slot = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: w2.to_string(),
            slot: Some("ring:1".to_owned()),
            replace_item_id: None,
        },
    );
    assert_eq!(err_code(&bad_slot), "invalid_slot");
    let inv_after_err = get_inventory(&mut host)?;
    assert_eq!(slot_of(&inv_after_err, r4).as_deref(), Some("ring"));
    assert_eq!(slot_of(&inv_after_err, r3).as_deref(), Some("ring:1"));
    assert_eq!(slot_of(&inv_after_err, w1).as_deref(), Some("weapon"));
    assert_eq!(slot_of(&inv_after_err, w2), None);

    // 4. Single-cap weapon atomic swap via `slot: Some("weapon")`.
    let rep_w = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: w2.to_string(),
            slot: Some("weapon".to_owned()),
            replace_item_id: None,
        },
    );
    assert!(
        matches!(rep_w, Reply::ActionAck { .. }),
        "weapon swap: {rep_w:?}"
    );
    let inv3 = get_inventory(&mut host)?;
    assert_eq!(slot_of(&inv3, w2).as_deref(), Some("weapon"));
    assert_eq!(slot_of(&inv3, w1), None);
    Ok(())
}

#[test]
fn t051_atomic_swap_natal_weapon_revokes_subsidy_without_point_minting() -> Res {
    let data = gd()?;
    let (mut host, p_id, _) = base_host(51_002, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    let natal_id = add_item(
        &mut host,
        350,
        make_gear(&p_str, "Natal Blade", "phi_kiem", 2, 2),
    );
    let repl_id = add_item(
        &mut host,
        351,
        make_gear(&p_str, "Spare Blade", "phi_kiem", 2, 1),
    );
    let natal_s = natal_id.to_string();
    let tree_id = format!("item:{natal_s}");

    // Equip natal sword, give 1 shared Dao point, attune Natal, spend 2 free + 1 shared rank.
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::EquipItem {
                item_id: natal_s.clone(),
                slot: None,
                replace_item_id: None,
            },
        ),
        Reply::ActionAck { .. }
    ));
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.tree_points = Some(1);
    }
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::RefiningOp {
                op: "attune_natal".to_owned(),
                item_id: Some(natal_s.clone()),
                recipe_id: None,
                tier: None,
                material_ids: vec![],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        ),
        Reply::ActionAck { .. }
    ));
    for nid in ["root", "keen_1", "crit_2"] {
        let rep = send_cmd(
            &mut host,
            Command::SideTreeApply {
                tree_id: tree_id.clone(),
                node_id: nid.to_owned(),
            },
        );
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "apply {nid}: {rep:?}"
        );
    }
    let v_pre = get_dao(&mut host)?;
    assert_eq!(v_pre.budget.side, 1);
    assert_eq!(v_pre.budget.unspent, 0);
    let st_pre = v_pre
        .side_trees
        .iter()
        .find(|t| t.tree_id == tree_id)
        .ok_or("missing natal side_tree pre-swap")?;
    assert_eq!(st_pre.is_natal, Some(true));
    assert_eq!(st_pre.free_spent, 2);
    assert_eq!(st_pre.points_spent, 3);

    // Atomically swap `repl_id` into `"weapon"` replacing the Natal blade!
    let rep_swap = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: repl_id.to_string(),
            slot: Some("weapon".to_owned()),
            replace_item_id: Some(natal_s.clone()),
        },
    );
    assert!(
        matches!(rep_swap, Reply::ActionAck { .. }),
        "atomic natal swap: {rep_swap:?}"
    );

    let p = host.db().people.get(p_id).ok_or("player missing")?;
    assert_eq!(p.natal_item_id, None, "Natal link must be cleared on swap");
    let v_post = get_dao(&mut host)?;
    let b = &v_post.budget;
    assert_eq!(
        b.unspent,
        b.total.saturating_sub(b.open + b.side + b.way),
        "DaoPointBudget must remain strictly conserved after atomic Natal swap: {b:?}"
    );
    assert_eq!(
        b.unspent, 0,
        "Peeling Natal free ranks must NEVER mint unspent points"
    );
    assert_eq!(b.side, 1, "Shared side-tree rank must survive atomic swap");
    let st_post = v_post
        .side_trees
        .iter()
        .find(|t| t.tree_id == tree_id)
        .ok_or("missing side_tree post-swap")?;
    assert_eq!(st_post.is_natal, Some(false));
    assert_eq!(st_post.free_spent, 0, "Free natal ranks must be revoked");
    assert_eq!(st_post.points_spent, 1, "Shared rank preserved");
    Ok(())
}

#[test]
fn t051_inventory_cap17_uncontrolled_scoped_breakdown_and_bulk_junk_pawn() -> Res {
    let data = gd()?;
    let ring_base = find_base_with_role(&data, "ring")?;
    let weap_base = find_base_with_role(&data, "weapon")?;
    let ward_base = find_base_with_role(&data, "ward_gear")?;
    let (mut host, p_id, place_id) = base_host(51_003, &data, 1_000.0)?;
    let p_str = p_id.to_string();

    let mut herb = make_herb(&p_str, "linh_thao", 2.0, 10.0, "moc");
    herb.reserved = Some(true);
    let herb_id = add_item(&mut host, 401, herb);

    let manual_id = add_item(
        &mut host,
        402,
        ItemRecord {
            name: Some("Flame Manual".to_owned()),
            kind: Some("manual".to_owned()),
            owner_id: Some(p_str.clone()),
            consigned: Some(true),
            qty: Some(1.0),
            ..Default::default()
        },
    );

    let mut scoped_sword = make_gear(&p_str, "Demonbane", &weap_base, 2, 3);
    scoped_sword.modifiers = Some(json!([
        { "key": "attack_pct", "value": 15.0, "scope": ["vs_demonic"] }
    ]));
    let scoped_id = add_item(&mut host, 403, scoped_sword);

    // 2 eligible T2 low-grade junk items (tier=2, grade=0 and grade=1) + 3 non-junk controls.
    let junk1 = add_item(
        &mut host,
        404,
        make_gear(&p_str, "Crude T2 Blade", &weap_base, 2, 0),
    );
    let junk2 = add_item(
        &mut host,
        405,
        make_gear(&p_str, "Plain T2 Ring", &ring_base, 2, 1),
    );
    let eq_junk = add_item(
        &mut host,
        406,
        make_gear(&p_str, "Worn T2 Ring", &ring_base, 2, 0),
    );
    let t1_low = add_item(
        &mut host,
        407,
        make_gear(&p_str, "Crude T1 Ring", &ring_base, 1, 0),
    );
    let mut unique_t2 = make_gear(&p_str, "Ancestral T2 Ring", &ring_base, 2, 0);
    unique_t2.unique = Some(true);
    let unique_id = add_item(&mut host, 408, unique_t2);

    // Equip `eq_junk` and force an overflow equipped artifact beyond the extra-slot control cap
    // (`sim_rules::items::slots::ControlResult::unslotted`).
    let over_ward = add_item(
        &mut host,
        409,
        make_gear(&p_str, "Overflow Ward", &ward_base, 2, 2),
    );
    let extra1 = add_item(
        &mut host,
        410,
        make_gear(&p_str, "Extra Ward 1", &ward_base, 2, 2),
    );
    let extra2 = add_item(
        &mut host,
        411,
        make_gear(&p_str, "Extra Ward 2", &ward_base, 2, 2),
    );
    let extra3 = add_item(
        &mut host,
        412,
        make_gear(&p_str, "Extra Ward 3", &ward_base, 2, 2),
    );
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.realm_index = 0;
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 1.0;
        }
        p.equipped = Some(json!({
            "ring": eq_junk.to_string(),
            "ward": extra1.to_string(),
            "extra": [extra2.to_string(), extra3.to_string(), over_ward.to_string()],
        }));
    }

    let inv = get_inventory(&mut host)?;
    assert_eq!(
        inv.has_cap17,
        Some(false),
        "has_cap17 must be false before unlocking Cap #17"
    );

    let card = |id: ItemId| inv.items.iter().find(|c| c.id == id.to_string()).cloned();
    let herb_c = card(herb_id).ok_or("herb card missing")?;
    assert_eq!(
        herb_c.uncontrolled,
        Some(false),
        "reserved herb must never be uncontrolled"
    );
    assert!(herb_c.controlled);
    let man_c = card(manual_id).ok_or("manual card missing")?;
    assert_eq!(
        man_c.uncontrolled,
        Some(false),
        "consigned manual must never be uncontrolled"
    );
    assert!(man_c.controlled);
    let over_c = card(over_ward).ok_or("overflow card missing")?;
    assert!(
        over_c.overflow,
        "tier 2 ward in extra overflow slot must be overflow"
    );
    assert_eq!(
        over_c.uncontrolled,
        Some(true),
        "overflow equippable must be uncontrolled=true"
    );
    assert!(!over_c.controlled);

    let scoped_c = card(scoped_id).ok_or("scoped card missing")?;
    assert!(
        scoped_c
            .stat_labels
            .iter()
            .any(|l| l.contains("vs_demonic") || l.to_ascii_lowercase().contains("demonic")),
        "scoped modifier line must disclose its scope honestly, got: {:?}",
        scoped_c.stat_labels
    );

    assert_eq!(
        inv.junk_pawn_count,
        Some(2),
        "only the 2 unequipped low-grade T2 items are junk"
    );
    let expected_total = card(junk1).and_then(|c| c.pawn_offer_lt).unwrap_or(0.0)
        + card(junk2).and_then(|c| c.pawn_offer_lt).unwrap_or(0.0);
    assert!(expected_total > 0.0);
    assert!(
        (inv.junk_pawn_total_lt.unwrap_or(0.0) - expected_total).abs() < 1e-4,
        "junk_pawn_total_lt must equal sum of eligible junk pawn_offer_lt"
    );
    assert_eq!(card(junk1).and_then(|c| c.is_junk), Some(true));
    assert_eq!(card(junk2).and_then(|c| c.is_junk), Some(true));
    assert_eq!(card(eq_junk).and_then(|c| c.is_junk), Some(false));
    assert_eq!(card(t1_low).and_then(|c| c.is_junk), Some(false));
    assert_eq!(card(unique_id).and_then(|c| c.is_junk), Some(false));

    // Unlock Cap #17 -> `has_cap17` flips to true.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.capabilities = Some(json!([17]));
    }
    let inv_cap = get_inventory(&mut host)?;
    assert_eq!(inv_cap.has_cap17, Some(true));

    // Bulk pawn all eligible junk at the market.
    let lt_before = host.db().ledger.balance(&Holder::Player);
    let rep_bulk = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: None,
        },
    );
    assert!(
        matches!(rep_bulk, Reply::ActionAck { .. }),
        "PawnJunkBulk failed: {rep_bulk:?}"
    );
    let lt_after = host.db().ledger.balance(&Holder::Player);
    assert!(
        ((lt_after - lt_before) - expected_total).abs() < 1e-4,
        "PawnJunkBulk credit {:.2} must match previewed total {:.2}",
        lt_after - lt_before,
        expected_total
    );
    for gone in [junk1, junk2] {
        let still_held = host.db().items.get(gone).is_some_and(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && !sim_world::economy::outbound::is_destroyed(it)
        });
        assert!(
            !still_held,
            "pawned junk {gone} must no longer be held by player"
        );
    }
    let inv_after_pawn = get_inventory(&mut host)?;
    assert_eq!(inv_after_pawn.junk_pawn_count, Some(0));
    assert!(
        host.db().items.get(eq_junk).is_some(),
        "equipped junk must remain"
    );
    assert!(
        host.db().items.get(t1_low).is_some(),
        "T1 low-grade item must remain"
    );
    assert!(
        host.db().items.get(unique_id).is_some(),
        "unique T2 item must remain"
    );
    assert!(
        host.db().items.get(scoped_id).is_some(),
        "high-grade T2 item must remain"
    );

    let rep_empty = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: None,
        },
    );
    assert_eq!(err_code(&rep_empty), "no_junk_to_pawn");
    Ok(())
}

fn spawn_beast(
    host: &mut SimHost,
    id_num: u32,
    owner: &str,
    name: &str,
    elem: &str,
    realm: i64,
    tags: Vec<Value>,
) -> PersonId {
    let bid = pid(id_num);
    let mut b = PersonRecord {
        id: bid.to_string(),
        name: name.to_owned(),
        alive: true,
        is_beast: true,
        hatched: Some(true),
        active_in_combat: Some(true),
        owner_id: Some(owner.to_owned()),
        family_id: Some("linh_lang".to_owned()),
        species: Some("linh_lang".to_owned()),
        realm_index: realm,
        stage: 3,
        tu_vi: 80.0,
        age: 12.0,
        loyalty: Some(85.0),
        tags,
        linh_can: Some(json!({ "elements": { elem: 80.0 } })),
        ..Default::default()
    };
    b.extras.insert("element".to_owned(), json!(elem));
    host.db_mut().upsert_person(bid, b);
    if let Ok(owner_pid) = owner.parse::<PersonId>()
        && let Some(p) = host.db_mut().people.get_mut(owner_pid)
    {
        p.beasts.push(Value::String(bid.to_string()));
    }
    bid
}

#[test]
fn t052_rename_beast_persists_across_ttd2_save_load_and_guards_authored() -> Res {
    let data = gd()?;
    let (mut host, p_id, _) = base_host(52_001, &data, 5_000.0)?;
    let p_str = p_id.to_string();

    let wolf = spawn_beast(&mut host, 50, &p_str, "Azure Wolf", "hoa", 1, vec![]);
    let authored = spawn_beast(&mut host, 51, &p_str, "Bai Ze", "kim", 2, vec![]);
    if let Some(b) = host.db_mut().people.get_mut(authored) {
        b.cast_key = Some("bai_ze".to_owned());
    }

    let v0 = get_beasts(&mut host)?;
    let wolf_dto0 = v0
        .beasts
        .iter()
        .find(|b| b.entity_id == wolf.to_string())
        .ok_or("wolf")?;
    let auth_dto0 = v0
        .beasts
        .iter()
        .find(|b| b.entity_id == authored.to_string())
        .ok_or("authored")?;
    assert!(!wolf_dto0.is_authored);
    assert!(
        auth_dto0.is_authored,
        "cast_key beast must report is_authored=true"
    );

    let ref_auth = send_cmd(
        &mut host,
        Command::RenameBeast {
            beast_id: authored.to_string(),
            nickname: "Fluffy".to_owned(),
        },
    );
    assert_eq!(err_code(&ref_auth), "authored_beast");

    let ok_ren = send_cmd(
        &mut host,
        Command::RenameBeast {
            beast_id: wolf.to_string(),
            nickname: "Starfang".to_owned(),
        },
    );
    assert!(
        matches!(ok_ren, Reply::ActionAck { .. }),
        "RenameBeast: {ok_ren:?}"
    );

    let w_rec = host.db().people.get(wolf).ok_or("wolf rec")?;
    assert_eq!(w_rec.name, "Azure Wolf");
    assert_eq!(w_rec.nickname.as_deref(), Some("Starfang"));

    let v1 = get_beasts(&mut host)?;
    let wolf_dto1 = v1
        .beasts
        .iter()
        .find(|b| b.entity_id == wolf.to_string())
        .ok_or("wolf1")?;
    assert_eq!(wolf_dto1.name, "Starfang");
    assert_eq!(wolf_dto1.nickname.as_deref(), Some("Starfang"));

    set_outliner_pins(&mut host, vec![format!("beast:{wolf}")])?;
    let map1 = get_map(&mut host)?;
    let pin = map1
        .outliner_items
        .iter()
        .find(|e| e.kind == "beast")
        .ok_or("beast pin")?;
    assert_eq!(pin.title, "Starfang");

    // Round-trip through TTD2 SaveSnapshot -> fresh SimHost -> LoadTtd2.
    let save_b64 = match send_cmd(&mut host, Command::SaveSnapshot) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    let mut loaded = SimHost::new(52_001);
    loaded.attach_game_data(data);
    let load_rep = send_cmd(
        &mut loaded,
        Command::LoadTtd2 {
            base64_bytes: save_b64,
        },
    );
    assert!(
        !matches!(load_rep, Reply::Error { .. }),
        "LoadTtd2 failed: {load_rep:?}"
    );

    let v_loaded = get_beasts(&mut loaded)?;
    let wolf_loaded = v_loaded
        .beasts
        .iter()
        .find(|b| b.entity_id == wolf.to_string())
        .ok_or("wolf after load")?;
    assert_eq!(
        wolf_loaded.name, "Starfang",
        "nickname must survive TTD2 save/load"
    );
    assert_eq!(wolf_loaded.nickname.as_deref(), Some("Starfang"));

    assert!(matches!(
        send_cmd(
            &mut loaded,
            Command::RenameBeast {
                beast_id: wolf.to_string(),
                nickname: "   ".to_owned(),
            },
        ),
        Reply::ActionAck { .. }
    ));
    let v_cleared = get_beasts(&mut loaded)?;
    let wolf_cleared = v_cleared
        .beasts
        .iter()
        .find(|b| b.entity_id == wolf.to_string())
        .ok_or("wolf cleared")?;
    assert_eq!(wolf_cleared.name, "Azure Wolf");
    assert_eq!(wolf_cleared.nickname, None);
    Ok(())
}

#[test]
fn t052_authoritative_evolution_odds_lifespan_and_real_telemetry() -> Res {
    let data = gd()?;
    let (mut host, p_id, place_id) = base_host(52_002, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    if let Some(pl) = host.db_mut().places.get_mut(place_id) {
        pl.qi = Some(json!({
            "abode": { "owner": p_str, "state": "open", "grade": 2 },
            "layer1": {
                p_str.clone(): {
                    "beast_pen": { "level": 2, "left": false }
                }
            }
        }));
    }

    let mount_b = spawn_beast(
        &mut host,
        60,
        &p_str,
        "Cloud Steed",
        "hoa",
        1,
        vec![Value::String("mount".to_owned())],
    );
    if let Some(b) = host.db_mut().people.get_mut(mount_b) {
        b.lifespan_bonus = 15.0;
        b.advance_insight_pp = Some(0.0);
    }
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.insect_colonies = Some(json!([
            {
                "id": "col_iron",
                "species_id": "thiet_khai",
                "tier": 0,
                "population": 120,
                "mode": "combat",
                "deployed": true,
                "deploy_count": 20,
                "sovereign": false,
                "heirloom_locked": false
            }
        ]));
    }

    let v0 = get_beasts(&mut host)?;
    assert_eq!(v0.pen_level, 2, "active home beast_pen must report Lv.2");
    assert_eq!(
        v0.mount_beast_id.as_deref(),
        Some(mount_b.to_string().as_str()),
        "mount_beast_id must resolve from living loyal uninjured mount beast without ghost extras"
    );
    assert_eq!(
        v0.swarm_load, 5,
        "swarm_load must use canonical unit_load (20 * 0.25 = 5)"
    );
    assert!(v0.swarm_budget > 0);
    assert!(v0.beast_cap >= 3);
    assert_eq!(v0.colony_cap, 3);

    let b_dto = v0.beasts.first().ok_or("beast dto")?;
    assert!(
        (b_dto.lifespan - 275.0).abs() < 1e-6,
        "beast lifespan must match creatures_linh_thu.json (260 + 15 = 275), got {}",
        b_dto.lifespan
    );
    let odds0 = b_dto
        .evolution_odds_pct
        .ok_or("beast evolution_odds_pct missing")?;
    assert!(odds0 > 0.0 && odds0 <= 95.0);
    assert!(b_dto.evolve_fuel_lt.unwrap_or(0.0) > 0.0);
    assert_eq!(b_dto.evolve_value_req, Some(240.0));
    assert_eq!(b_dto.evolve_min_rarity, Some(3));
    assert_eq!(b_dto.tu_vi_req, Some(100.0));

    let c_dto = v0.colonies.first().ok_or("colony dto")?;
    let c_odds = c_dto
        .evolution_odds_pct
        .ok_or("colony evolution_odds_pct missing")?;
    assert!(c_odds > 0.0 && c_odds <= 95.0);
    let p_sov = c_dto.p_sovereign.ok_or("colony p_sovereign missing")?;
    assert!(
        (p_sov - 0.21).abs() < 1e-4,
        "expected authoritative p_sovereign=0.21, got {p_sov}"
    );
    assert_eq!(c_dto.evolve_value_req, Some(100.0));
    assert_eq!(c_dto.evolve_min_rarity, Some(2));
    assert_eq!(c_dto.sovereign, Some(false));
    assert_eq!(c_dto.heirloom_locked, Some(false));

    if let Some(b) = host.db_mut().people.get_mut(mount_b) {
        b.advance_insight_pp = Some(15.0);
        b.injured_seasons = Some(2);
    }
    if let Some(pl) = host.db_mut().places.get_mut(place_id)
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode"))
            .and_then(Value::as_object_mut)
    {
        ab.insert("dormant".to_owned(), json!(["w:beast_pen"]));
    }
    let v1 = get_beasts(&mut host)?;
    assert_eq!(
        v1.mount_beast_id, None,
        "injured mount beast must not be reported as active mount"
    );
    assert_eq!(v1.pen_level, 0, "dormant beast_pen must report pen_level=0");
    assert_eq!(
        v1.colony_cap, 2,
        "dormant beast_pen must drop colony_cap from 3 to 2"
    );
    let odds1 = v1.beasts[0].evolution_odds_pct.ok_or("odds1")?;
    assert!(
        (odds1 - (odds0 + 15.0).min(95.0)).abs() < 0.05,
        "insight +15pp must raise evolution_odds_pct from {odds0} to {odds1}"
    );
    Ok(())
}

#[test]
fn t052_entity_id_reorder_diet_feeds_bulk_tend_feed_and_colony_outliner_pin() -> Res {
    let data = gd()?;
    let (mut host, p_id, _) = base_host(52_003, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    let b_fire = spawn_beast(&mut host, 70, &p_str, "Flame Fox", "hoa", 1, vec![]);
    let b_water = spawn_beast(&mut host, 71, &p_str, "Frost Crane", "thuy", 1, vec![]);
    for bid in [b_fire, b_water] {
        if let Some(b) = host.db_mut().people.get_mut(bid) {
            b.loyalty = Some(40.0);
            b.injured_seasons = Some(2);
        }
    }
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.insect_colonies = Some(json!([
            { "id": "col_a", "species_id": "thiet_khai", "tier": 0, "population": 40, "mode": "breed" },
            { "id": "col_b", "species_id": "thiet_khai", "tier": 0, "population": 30, "mode": "maintain" },
            { "species_id": "thiet_khai", "tier": 0, "population": 25, "mode": "breed" }
        ]));
    }

    assert!(matches!(
        send_cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "reorder_beast".to_owned(),
                entity_id: b_water.to_string(),
                target_id: Some(b_fire.to_string()),
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "reorder_colony".to_owned(),
                entity_id: "col_b".to_owned(),
                target_id: Some("col_a".to_owned()),
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        Reply::ActionAck { .. }
    ));
    let v_reord = get_beasts(&mut host)?;
    assert_eq!(v_reord.beasts[0].entity_id, b_water.to_string());
    assert_eq!(v_reord.beasts[1].entity_id, b_fire.to_string());
    assert_eq!(v_reord.colonies[0].colony_id, "col_b");
    assert_eq!(v_reord.colonies[1].colony_id, "col_a");

    let core_id = add_item(
        &mut host,
        501,
        ItemRecord {
            name: Some("Beast Core".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan".to_owned()),
            owner_id: Some(p_str.clone()),
            qty: Some(2.0),
            value: Some(30.0),
            ..Default::default()
        },
    );
    let ore_id = add_item(
        &mut host,
        502,
        ItemRecord {
            name: Some("Spirit Ore".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("linh_thach_khoang".to_owned()),
            owner_id: Some(p_str.clone()),
            qty: Some(5.0),
            value: Some(20.0),
            ..Default::default()
        },
    );
    let fire_herb_tpl = data
        .items_herbs
        .herbs
        .iter()
        .find(|(_, _, h)| h.element == "hoa" || h.elements.iter().any(|e| e == "hoa"))
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "hoa_linh_thao".to_owned());
    let water_herb_tpl = data
        .items_herbs
        .herbs
        .iter()
        .find(|(_, _, h)| h.element == "thuy" || h.elements.iter().any(|e| e == "thuy"))
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "thuy_linh_thao".to_owned());
    let fire_herb = add_item(
        &mut host,
        503,
        make_herb(&p_str, &fire_herb_tpl, 2.0, 20.0, "hoa"),
    );
    let water_herb = add_item(
        &mut host,
        504,
        make_herb(&p_str, &water_herb_tpl, 2.0, 20.0, "thuy"),
    );

    let thiet_mat_tpl = data
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(|m| {
            m.get("thiet_khai")?
                .get("diet")?
                .get("materials")?
                .as_list()
        })
        .and_then(|l| l.first()?.as_str())
        .unwrap_or("huyen_thiet")
        .to_owned();
    let col_mat = add_item(
        &mut host,
        505,
        ItemRecord {
            name: Some("Beetle Feed".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some(thiet_mat_tpl),
            owner_id: Some(p_str.clone()),
            qty: Some(3.0),
            value: Some(25.0),
            ..Default::default()
        },
    );

    let v_diet = get_beasts(&mut host)?;
    let fire_dto = v_diet
        .beasts
        .iter()
        .find(|b| b.entity_id == b_fire.to_string())
        .ok_or("fire")?;
    let water_dto = v_diet
        .beasts
        .iter()
        .find(|b| b.entity_id == b_water.to_string())
        .ok_or("water")?;
    let fire_feeds = fire_dto.diet_feed_item_ids.as_ref().ok_or("fire diet")?;
    let water_feeds = water_dto.diet_feed_item_ids.as_ref().ok_or("water diet")?;
    assert!(fire_feeds.contains(&core_id.to_string()));
    assert!(fire_feeds.contains(&fire_herb.to_string()));
    assert!(
        !fire_feeds.contains(&water_herb.to_string()),
        "fire beast must exclude water herb"
    );
    assert!(
        !fire_feeds.contains(&ore_id.to_string()),
        "forbidden ore must be excluded"
    );
    assert!(water_feeds.contains(&core_id.to_string()));
    assert!(water_feeds.contains(&water_herb.to_string()));
    assert!(
        !water_feeds.contains(&fire_herb.to_string()),
        "water beast must exclude fire herb"
    );

    let col_feeds = v_diet.colonies[0]
        .diet_feed_item_ids
        .as_ref()
        .ok_or("col diet")?;
    assert!(
        col_feeds.contains(&col_mat.to_string()),
        "colony diet must include species material"
    );
    assert!(!col_feeds.contains(&ore_id.to_string()));

    // 3. Bulk tend both injured/low-loyalty beasts in a single season!
    let rep_tend = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "bulk_tend_beasts".to_owned(),
            entity_id: String::new(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert!(
        matches!(rep_tend, Reply::ActionAck { .. }),
        "bulk_tend_beasts: {rep_tend:?}"
    );
    for bid in [b_fire, b_water] {
        let b = host.db().people.get(bid).ok_or("beast")?;
        assert_eq!(
            b.injured_seasons,
            Some(0),
            "bulk_tend must heal every beast"
        );
        assert!(
            b.loyalty.unwrap_or(0.0) > 40.0,
            "bulk_tend must raise loyalty"
        );
    }

    // 4. Bulk feed both beasts (zero-time) using matching diet feeds.
    let rep_feed = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "bulk_feed_beasts".to_owned(),
            entity_id: String::new(),
            target_id: None,
            value_i32: Some(1),
            value_bool: None,
            material_ids: vec![b_fire.to_string(), b_water.to_string()],
        },
    );
    assert!(
        matches!(rep_feed, Reply::ActionAck { .. }),
        "bulk_feed_beasts: {rep_feed:?}"
    );
    for bid in [b_fire, b_water] {
        let prepaid = host
            .db()
            .people
            .get(bid)
            .and_then(|b| b.extras.get("prepaid_feed_seasons"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        assert!(
            prepaid > 0,
            "bulk_feed must credit prepaid_feed_seasons on {bid}"
        );
    }

    // 5. Outliner colony pin resolution: bare `"col_a"`, prefixed `"colony:col_b"`,
    //    synthesized `"col_2"` (3rd colony with no `"id"`), and non-matching `"custom_note"`.
    set_outliner_pins(
        &mut host,
        vec![
            "col_a".to_owned(),
            "colony:col_b".to_owned(),
            "col_2".to_owned(),
            "custom_note".to_owned(),
        ],
    )?;
    let map_v = get_map(&mut host)?;
    let find_pin = |id: &str| map_v.outliner_items.iter().find(|e| e.pin_id == id);
    assert_eq!(find_pin("col_a").map(|e| e.kind.as_str()), Some("colony"));
    assert_eq!(
        find_pin("colony:col_b").map(|e| e.kind.as_str()),
        Some("colony")
    );
    assert_eq!(find_pin("col_2").map(|e| e.kind.as_str()), Some("colony"));
    assert_eq!(
        find_pin("custom_note").map(|e| e.kind.as_str()),
        Some("note")
    );
    Ok(())
}

fn unlock_way_capstone_for(
    data: &GameData,
    person: &mut PersonRecord,
    pred: impl Fn(&sim_rules::dao::way_closes::WayCloseRestrictions) -> bool,
) -> Res<String> {
    for (_, wid, wdef) in data.dao_ways.iter() {
        for (idx, nd) in wdef.nodes.iter().enumerate() {
            let Some(eff_name) = nd.effect.as_deref() else {
                continue;
            };
            let mut candidates = vec![eff_name.trim().to_owned()];
            if let Some(after) = eff_name.split_once('(').map(|(_, r)| r)
                && let Some(inner) = after.strip_suffix(')').map(str::trim)
                && !inner.is_empty()
            {
                candidates.push(inner.to_owned());
            }
            let restr =
                sim_rules::dao::way_closes::collect_way_close_restrictions(data, &candidates);
            if pred(&restr) {
                let mut unlocked = person
                    .ways_unlocked
                    .as_ref()
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                if !unlocked.iter().any(|v| v.as_str() == Some(wid)) {
                    unlocked.push(json!(wid));
                }
                person.ways_unlocked = Some(Value::Array(unlocked));
                let mut open_map = person
                    .way_nodes_open
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let entry = open_map
                    .entry(wid.to_owned())
                    .or_insert_with(|| Value::Array(Vec::new()));
                if let Some(arr) = entry.as_array_mut() {
                    arr.push(json!(idx as u32));
                }
                person.way_nodes_open = Some(Value::Object(open_map));
                return Ok(eff_name.to_owned());
            }
        }
    }
    for nd in &data.dao_do_map.nodes {
        let Some(eff_name) = nd.effect.as_deref() else {
            continue;
        };
        let mut candidates = vec![eff_name.trim().to_owned()];
        if let Some(base) = eff_name.split(" (").next().map(str::trim)
            && !base.is_empty()
        {
            candidates.push(base.to_owned());
        }
        let restr = sim_rules::dao::way_closes::collect_way_close_restrictions(data, &candidates);
        if pred(&restr) {
            if !person.tree_nodes.contains(&nd.id) {
                person.tree_nodes.push(nd.id);
            }
            return Ok(eff_name.to_owned());
        }
    }
    Err("no matching Way capstone close found in live GameData".to_owned())
}

#[test]
fn rc_w6ar5_01_beasts_detail_and_hatch_honor_array_gear_way_max_beasts_and_dormant_pen() -> Res {
    let data = gd()?;
    let weap_base = find_base_with_role(&data, "weapon")?;
    let (mut host, p_id, place_id) = base_host(65_001, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    let v_base = get_beasts(&mut host)?;

    // 1. Equip a `Value::Array` artifact granting `+30% than_thuc_pct`, `+1 beast_slots`, `+25% swarm_control_pct`.
    let mut amp = make_gear(&p_str, "Soul Amplifier", &weap_base, 2, 2);
    amp.modifiers = Some(json!([
        { "key": "than_thuc_pct", "value": 30.0 },
        { "key": "beast_slots", "value": 1.0 },
        { "key": "swarm_control_pct", "value": 25.0 }
    ]));
    let amp_id = add_item(&mut host, 601, amp);
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::EquipItem {
                item_id: amp_id.to_string(),
                slot: None,
                replace_item_id: None,
            },
        ),
        Reply::ActionAck { .. }
    ));
    let v_gear = get_beasts(&mut host)?;
    assert!(
        v_gear.swarm_budget > v_base.swarm_budget,
        "Value::Array gear must raise swarm_budget ({} vs {})",
        v_gear.swarm_budget,
        v_base.swarm_budget
    );
    assert!(
        v_gear.beast_cap > v_base.beast_cap,
        "Value::Array gear +1 beast_slots must raise beast_cap ({} vs {})",
        v_gear.beast_cap,
        v_base.beast_cap
    );

    // 2. Unlock a real Way capstone carrying `closes.life_rules.max_beasts == Some(1)`.
    let _b1 = spawn_beast(&mut host, 610, &p_str, "First Wolf", "hoa", 1, vec![]);
    let egg_id = add_item(
        &mut host,
        602,
        ItemRecord {
            name: Some("Wolf Egg".to_owned()),
            kind: Some("beast_egg".to_owned()),
            family_id: Some("linh_lang".to_owned()),
            owner_id: Some(p_str.clone()),
            realm_index: Some(0),
            qty: Some(1.0),
            ..Default::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        let _ = unlock_way_capstone_for(&data, p, |r| r.max_beasts == Some(1))?;
    }
    let v_close = get_beasts(&mut host)?;
    assert_eq!(
        v_close.beast_cap, 1,
        "Way close max_beasts=1 must cap BeastsDetailView.beast_cap to 1"
    );
    let rep_hatch = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: egg_id.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert_eq!(
        err_code(&rep_hatch),
        "slots_full",
        "hatch_beast must enforce Way close max_beasts=1: {rep_hatch:?}"
    );
    assert!(
        host.db().items.get(egg_id).is_some(),
        "refused hatch_beast must not consume egg"
    );

    // 3. Dormant `beast_pen` drops `colony_cap` from 3 to 2 and blocks hatching a 3rd brood.
    if let Some(pl) = host.db_mut().places.get_mut(place_id) {
        pl.qi = Some(json!({
            "abode": { "owner": p_str, "state": "open", "grade": 2, "dormant": ["w:beast_pen"] },
            "layer1": { p_str.clone(): { "beast_pen": { "level": 2, "left": false } } }
        }));
    }
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.extras
            .insert("abode_work_levels".to_owned(), json!({ "beast_pen": 2 }));
        p.insect_colonies = Some(json!([
            { "id": "c1", "species_id": "thiet_khai", "tier": 0, "population": 20, "mode": "breed" },
            { "id": "c2", "species_id": "kim_tam", "tier": 0, "population": 20, "mode": "breed" }
        ]));
    }
    let sp3 = data
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(|v| v.as_map())
        .and_then(|m| {
            m.keys()
                .find(|k| *k != "thiet_khai" && *k != "kim_tam")
                .cloned()
        })
        .ok_or("need 3rd insect species")?;
    let brood_id = add_item(
        &mut host,
        603,
        ItemRecord {
            name: Some("Third Brood".to_owned()),
            kind: Some("insect_brood".to_owned()),
            species_id: Some(sp3),
            owner_id: Some(p_str),
            realm_index: Some(0),
            qty: Some(1.0),
            ..Default::default()
        },
    );
    let v_dorm = get_beasts(&mut host)?;
    assert_eq!(v_dorm.colony_cap, 2);
    let rep_brood = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_insect".to_owned(),
            entity_id: brood_id.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert_eq!(
        err_code(&rep_brood),
        "slots_full",
        "dormant beast_pen must block 3rd brood hatch: {rep_brood:?}"
    );
    assert!(
        host.db().items.get(brood_id).is_some(),
        "refused hatch_insect must not consume brood"
    );
    Ok(())
}

#[test]
fn rc_w6ar5_02_away_from_home_evolve_fuel_and_upkeep_parity_and_colony_elem() -> Res {
    let data = gd()?;
    let (mut host, p_id, place_id) = base_host(65_002, &data, 50_000.0)?;
    let p_str = p_id.to_string();
    let away_place = lid(2);
    host.db_mut().places.insert(
        away_place,
        PlaceRecord {
            id: away_place.to_string(),
            name: "Distant Pass".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            tile: Some(json!([20, 20])),
            ..Default::default()
        },
    );
    if let Some(pl) = host.db_mut().places.get_mut(place_id) {
        pl.qi = Some(json!({
            "abode": { "owner": p_str, "state": "open", "grade": 2 },
            "layer1": { p_str.clone(): { "beast_pen": { "level": 3, "left": false } } }
        }));
    }
    let wolf = spawn_beast(&mut host, 620, &p_str, "Travel Wolf", "hoa", 1, vec![]);
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.insect_colonies = Some(json!([
            { "id": "col_mis", "species_id": "thiet_khai", "element": "hoa", "tier": 0, "population": 20, "mode": "breed" }
        ]));
    }

    let v_home = get_beasts(&mut host)?;
    let home_upkeep = v_home.beasts[0].upkeep_lt;
    let home_fuel = v_home.beasts[0]
        .evolve_fuel_lt
        .ok_or("home evolve_fuel_lt")?;

    // Move player away from home (`l2 != l1`): structural `pen_level` stays 3, but local feed cut drops!
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.location_id = Some(away_place.to_string());
    }
    let v_away = get_beasts(&mut host)?;
    assert_eq!(
        v_away.pen_level, 3,
        "structural pen_level stays 3 while away"
    );
    let away_upkeep = v_away.beasts[0].upkeep_lt;
    let away_fuel = v_away.beasts[0]
        .evolve_fuel_lt
        .ok_or("away evolve_fuel_lt")?;
    assert!(
        away_upkeep >= home_upkeep && away_fuel > home_fuel,
        "away fuel/upkeep must lose local pen discount (home={home_fuel}/{home_upkeep}, away={away_fuel}/{away_upkeep})"
    );
    // Colony element must prioritize catalog species.element (`"kim"` for `thiet_khai`), not stale JSON `"hoa"`.
    assert_eq!(v_away.colonies[0].element.as_deref(), Some("kim"));

    // Set purse to EXACTLY `away_fuel` and invoke `advance_beast` -> must NOT fail `insufficient_stones`!
    let cur_bal = host.db().ledger.balance(&Holder::Player);
    if cur_bal > away_fuel {
        host.db_mut()
            .ledger
            .burn(
                &Holder::Player,
                cur_bal - away_fuel,
                &MoneyCause::Custom("exact_fuel_trim".to_owned()),
            )
            .map_err(|e| e.to_string())?;
    }
    let core_id = add_item(
        &mut host,
        621,
        ItemRecord {
            name: Some("High Core".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan_kim".to_owned()),
            owner_id: Some(p_str),
            rarity: Some(4),
            value: Some(1_000.0),
            qty: Some(2.0),
            ..Default::default()
        },
    );
    let rep_adv = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "advance_beast".to_owned(),
            entity_id: wolf.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: vec![core_id.to_string(), core_id.to_string()],
        },
    );
    assert!(
        matches!(rep_adv, Reply::ActionAck { .. }),
        "advance_beast with exact away evolve_fuel_lt ({away_fuel}) must succeed: {rep_adv:?}"
    );
    assert!(
        host.db().ledger.balance(&Holder::Player).abs() < 1e-6,
        "advance_beast must charge exact quoted evolve_fuel_lt"
    );
    Ok(())
}

#[test]
fn rc_w6ar5_03_bulk_feed_atomic_validation_and_diet_predicate_parity() -> Res {
    let data = gd()?;
    let (mut host, p_id, _) = base_host(65_003, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    let b1 = spawn_beast(&mut host, 630, &p_str, "Fire Hound", "hoa", 1, vec![]);
    let b2 = spawn_beast(&mut host, 631, &p_str, "Ember Lynx", "hoa", 1, vec![]);
    let dead_b = spawn_beast(&mut host, 632, &p_str, "Fallen Wolf", "hoa", 1, vec![]);
    if let Some(b) = host.db_mut().people.get_mut(dead_b) {
        b.alive = false;
    }

    // Valuable fire herb (uppercase `"HOA"`) + non-`yeu_*` material with `extras["resource_kind"] == "beast"`.
    let fire_herb = add_item(
        &mut host,
        633,
        make_herb(&p_str, "custom_hoa_herb", 3.0, 20.0, "HOA"),
    );
    let mut custom_beast_mat = ItemRecord {
        name: Some("Dragon Sinew".to_owned()),
        kind: Some("material".to_owned()),
        template_id: Some("dragon_sinew_custom".to_owned()),
        owner_id: Some(p_str.clone()),
        qty: Some(1.0),
        value: Some(30.0),
        ..Default::default()
    };
    custom_beast_mat
        .extras
        .insert("resource_kind".to_owned(), json!("beast"));
    let beast_mat_id = add_item(&mut host, 634, custom_beast_mat);

    // Both must appear in `BeastsDetailView.diet_feed_item_ids`.
    let vd = get_beasts(&mut host)?;
    let b1_feeds = vd
        .beasts
        .iter()
        .find(|b| b.entity_id == b1.to_string())
        .and_then(|b| b.diet_feed_item_ids.as_ref())
        .ok_or("b1 diet")?;
    assert!(
        b1_feeds.contains(&beast_mat_id.to_string()),
        "extras resource_kind=beast must be in diet_feed_item_ids"
    );
    assert!(
        b1_feeds.contains(&fire_herb.to_string()),
        "uppercase HOA herb must be in diet_feed_item_ids"
    );

    // Guardrails: malformed `target_id`, `qty <= 0`, dead/bogus `filter_ids`, undersized explicit stack
    // MUST refuse atomically with ZERO inventory consumption and ZERO prepaid changes!
    for (target_id, qty, filters, want_code) in [
        (Some("yeu_dan".to_owned()), 1, vec![], "invalid_item"),
        (None, 0, vec![], "invalid_qty"),
        (None, -2, vec![], "invalid_qty"),
        (None, 1, vec![dead_b.to_string()], "beast_dead"),
        (None, 1, vec!["p99999".to_owned()], "not_owned"),
        (
            Some(beast_mat_id.to_string()),
            1,
            vec![b1.to_string(), b2.to_string()],
            "insufficient_feed",
        ),
    ] {
        let rep = send_cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "bulk_feed_beasts".to_owned(),
                entity_id: String::new(),
                target_id,
                value_i32: Some(qty),
                value_bool: None,
                material_ids: filters,
            },
        );
        assert_eq!(
            err_code(&rep),
            want_code,
            "expected {want_code}, got {rep:?}"
        );
        assert_eq!(
            host.db().items.get(fire_herb).and_then(|it| it.qty),
            Some(3.0),
            "refused bulk_feed must never touch fire_herb"
        );
        assert_eq!(
            host.db().items.get(beast_mat_id).and_then(|it| it.qty),
            Some(1.0),
            "refused bulk_feed must never touch beast_mat_id"
        );
        for bid in [b1, b2] {
            let prepaid = host
                .db()
                .people
                .get(bid)
                .and_then(|b| b.extras.get("prepaid_feed_seasons"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            assert_eq!(
                prepaid, 0,
                "refused bulk_feed must not credit prepaid seasons"
            );
        }
    }

    // Both `feed_beast_core` (with extras resource_kind=beast) and `bulk_feed_beasts` (with HOA herb) succeed!
    let rep_single = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "feed_beast_core".to_owned(),
            entity_id: b1.to_string(),
            target_id: Some(beast_mat_id.to_string()),
            value_i32: Some(1),
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert!(
        matches!(rep_single, Reply::ActionAck { .. }),
        "feed_beast_core must accept extras resource_kind=beast: {rep_single:?}"
    );
    let rep_bulk = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "bulk_feed_beasts".to_owned(),
            entity_id: String::new(),
            target_id: Some(fire_herb.to_string()),
            value_i32: Some(1),
            value_bool: None,
            material_ids: vec![b1.to_string(), b2.to_string()],
        },
    );
    assert!(
        matches!(rep_bulk, Reply::ActionAck { .. }),
        "bulk_feed_beasts must accept uppercase HOA herb: {rep_bulk:?}"
    );
    assert_eq!(
        host.db().items.get(fire_herb).and_then(|it| it.qty),
        Some(1.0)
    );
    Ok(())
}

#[test]
fn rc_w6ar5_04_object_array_equip_preservation_indexed_unequip_and_unpinned_slots() -> Res {
    let data = gd()?;
    let ring_base = find_base_with_role(&data, "ring")?;
    let ward_base = find_base_with_role(&data, "ward_gear")?;
    let (mut host, p_id, _) = base_host(65_004, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    // 1. Legacy `Value::Object` with array `"extra": [e1, e2]` where `e1` is Natal.
    let r1 = add_item(
        &mut host,
        640,
        make_gear(&p_str, "Obj Ring", &ring_base, 1, 1),
    );
    let w1 = add_item(
        &mut host,
        641,
        make_gear(&p_str, "Obj Ward", &ward_base, 1, 1),
    );
    let e1 = add_item(
        &mut host,
        642,
        make_gear(&p_str, "Natal Extra", "phi_kiem", 2, 2),
    );
    let e2 = add_item(
        &mut host,
        643,
        make_gear(&p_str, "Spare Extra", &ward_base, 1, 1),
    );
    let s1 = add_item(
        &mut host,
        644,
        make_gear(&p_str, "New Sword", "phi_kiem", 2, 1),
    );
    let s2 = add_item(
        &mut host,
        645,
        make_gear(&p_str, "Swap Extra", &ward_base, 1, 1),
    );
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.equipped = Some(json!({
            "ring": r1.to_string(),
            "ward": w1.to_string(),
            "extra": [e1.to_string(), e2.to_string()],
        }));
        p.natal_item_id = Some(e1.to_string());
    }
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::EquipItem {
                item_id: s1.to_string(),
                slot: Some("weapon".to_owned()),
                replace_item_id: None,
            },
        ),
        Reply::ActionAck { .. }
    ));
    let inv_obj = get_inventory(&mut host)?;
    for keep in [r1, w1, e1, e2, s1] {
        let eq = inv_obj
            .items
            .iter()
            .find(|c| c.id == keep.to_string())
            .is_some_and(|c| c.equipped);
        assert!(
            eq,
            "item {keep} must remain equipped after equipping s1 into weapon"
        );
    }
    assert_eq!(
        host.db()
            .people
            .get(p_id)
            .and_then(|p| p.natal_item_id.as_deref()),
        Some(e1.to_string().as_str())
    );
    // Swap `e1` out via `replace_item_id` -> revokes natal bond cleanly.
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::EquipItem {
                item_id: s2.to_string(),
                slot: None,
                replace_item_id: Some(e1.to_string()),
            },
        ),
        Reply::ActionAck { .. }
    ));
    assert_eq!(
        host.db()
            .people
            .get(p_id)
            .and_then(|p| p.natal_item_id.as_deref()),
        None
    );

    // 2. Indexed unequip `"ring:1"` unequips Ring 2 while keeping Ring 1.
    let (mut h2, p2, _) = base_host(65_005, &data, 5_000.0)?;
    let p2_s = p2.to_string();
    let ra = add_item(&mut h2, 650, make_gear(&p2_s, "Ring 1", &ring_base, 1, 1));
    let rb = add_item(&mut h2, 651, make_gear(&p2_s, "Ring 2", &ring_base, 1, 1));
    for id in [ra, rb] {
        assert!(matches!(
            send_cmd(
                &mut h2,
                Command::EquipItem {
                    item_id: id.to_string(),
                    slot: None,
                    replace_item_id: None,
                },
            ),
            Reply::ActionAck { .. }
        ));
    }
    let inv_r = get_inventory(&mut h2)?;
    let rb_slot = inv_r
        .items
        .iter()
        .find(|c| c.id == rb.to_string())
        .and_then(|c| c.equipped_slot.clone())
        .ok_or("rb slot")?;
    assert_eq!(rb_slot, "ring:1");
    assert!(matches!(
        send_cmd(&mut h2, Command::UnequipItem { slot: rb_slot }),
        Reply::ActionAck { .. }
    ));
    let inv_r2 = get_inventory(&mut h2)?;
    assert!(
        inv_r2
            .items
            .iter()
            .find(|c| c.id == ra.to_string())
            .is_some_and(|c| c.equipped)
    );
    assert!(
        inv_r2
            .items
            .iter()
            .find(|c| c.id == rb.to_string())
            .is_some_and(|c| !c.equipped)
    );

    // 3. Unpinned `Value::Array` sword (`equip_slots: None`) resolves to `"weapon"` and is displaced on swap.
    let sw1 = add_item(
        &mut h2,
        652,
        make_gear(&p2_s, "Legacy Sword", "phi_kiem", 1, 1),
    );
    let sw2 = add_item(
        &mut h2,
        653,
        make_gear(&p2_s, "New Sword", "phi_kiem", 1, 2),
    );
    if let Some(p) = h2.db_mut().people.get_mut(p2) {
        p.equipped = Some(json!([sw1.to_string()]));
        p.equip_slots = None;
    }
    let inv_unp = get_inventory(&mut h2)?;
    assert_eq!(
        inv_unp
            .items
            .iter()
            .find(|c| c.id == sw1.to_string())
            .and_then(|c| c.equipped_slot.as_deref()),
        Some("weapon")
    );
    assert!(matches!(
        send_cmd(
            &mut h2,
            Command::EquipItem {
                item_id: sw2.to_string(),
                slot: Some("weapon".to_owned()),
                replace_item_id: None,
            },
        ),
        Reply::ActionAck { .. }
    ));
    let inv_unp2 = get_inventory(&mut h2)?;
    assert!(
        inv_unp2
            .items
            .iter()
            .find(|c| c.id == sw1.to_string())
            .is_some_and(|c| !c.equipped)
    );
    assert!(
        inv_unp2
            .items
            .iter()
            .find(|c| c.id == sw2.to_string())
            .is_some_and(|c| c.equipped)
    );

    // 4. Lane R1 `no_artifact_equip` Way close still blocks equip/swap atomically.
    if let Some(p) = h2.db_mut().people.get_mut(p2) {
        let _ = unlock_way_capstone_for(&data, p, |cl| cl.no_artifact_equip)?;
    }
    let rep_close = send_cmd(
        &mut h2,
        Command::EquipItem {
            item_id: sw1.to_string(),
            slot: Some("weapon".to_owned()),
            replace_item_id: None,
        },
    );
    assert_eq!(err_code(&rep_close), "way_close_forbidden");
    Ok(())
}

#[test]
fn rc_w6ar5_05_inventory_pawn_quote_parity_and_atomic_bulk_preflight() -> Res {
    let data = gd()?;
    let ring_base = find_base_with_role(&data, "ring")?;
    let (mut host, p_id, place_id) = base_host(65_006, &data, 1_000.0)?;
    let p_str = p_id.to_string();

    // 1. Lost T2 junk, zero-qty T2 junk, own-sect stamped T2 junk, foreign-sect stamped T2 junk, and Phu Bao.
    let mut lost_j = make_gear(&p_str, "Lost T2", &ring_base, 2, 0);
    lost_j.lost = Some(true);
    let lost_id = add_item(&mut host, 660, lost_j);

    let mut zero_j = make_gear(&p_str, "Zero T2", &ring_base, 2, 0);
    zero_j.qty = Some(0.0);
    let zero_id = add_item(&mut host, 661, zero_j);

    let mut own_sect_j = make_gear(&p_str, "Own Sect T2", &ring_base, 2, 0);
    own_sect_j
        .extras
        .insert("sect_owner_id".to_owned(), json!("s1"));
    let own_sect_id = add_item(&mut host, 662, own_sect_j);

    let mut foreign_sect_j = make_gear(&p_str, "Foreign Sect T2", &ring_base, 2, 0);
    foreign_sect_j
        .extras
        .insert("sect_owner_id".to_owned(), json!("s2"));
    let foreign_sect_id = add_item(&mut host, 663, foreign_sect_j);

    let normal_j = add_item(
        &mut host,
        664,
        make_gear(&p_str, "Plain T2", &ring_base, 2, 0),
    );

    let mut pb = make_gear(&p_str, "Collector Phu Bao", &ring_base, 2, 3);
    pb.is_phu_bao = Some(true);
    pb.charges = Some(3.0);
    pb.max_charges = Some(3.0);
    let pb_id = add_item(&mut host, 665, pb);

    let inv = get_inventory(&mut host)?;
    let card = |id: ItemId| inv.items.iter().find(|c| c.id == id.to_string()).cloned();
    assert_eq!(card(lost_id).and_then(|c| c.is_junk), Some(false));
    assert_eq!(card(lost_id).and_then(|c| c.pawn_offer_lt), None);
    assert_eq!(card(zero_id).and_then(|c| c.is_junk), Some(false));
    assert_eq!(card(zero_id).and_then(|c| c.pawn_offer_lt), None);
    assert_eq!(card(own_sect_id).and_then(|c| c.is_junk), Some(false));
    assert_eq!(card(own_sect_id).and_then(|c| c.pawn_offer_lt), None);

    // Only `foreign_sect_id` (1.5x `pawn_forbidden_mult` premium outside owner territory) and `normal_j` are eligible junk!
    assert_eq!(inv.junk_pawn_count, Some(2));
    let foreign_offer = card(foreign_sect_id)
        .and_then(|c| c.pawn_offer_lt)
        .unwrap_or(0.0);
    let normal_offer = card(normal_j).and_then(|c| c.pawn_offer_lt).unwrap_or(0.0);
    assert!(
        foreign_offer > normal_offer && normal_offer > 0.0,
        "foreign-sect stamped item must receive pawn_forbidden_mult premium ({foreign_offer} vs {normal_offer})"
    );
    assert!(
        (inv.junk_pawn_total_lt.unwrap_or(0.0) - (foreign_offer + normal_offer)).abs() < 1e-4,
        "junk_pawn_total_lt must equal foreign-premium + normal offers"
    );

    // Phu Bao card quote matches live `Command::PawnItem` payout!
    let pb_quote = card(pb_id).and_then(|c| c.pawn_offer_lt).unwrap_or(0.0);
    assert!(pb_quote > 0.0);
    let bal_pb0 = host.db().ledger.balance(&Holder::Player);
    let rep_pb = send_cmd(
        &mut host,
        Command::PawnItem {
            market_id: place_id.to_string(),
            item_id: pb_id.to_string(),
        },
    );
    assert!(
        matches!(rep_pb, Reply::ActionAck { .. }),
        "pawn pb: {rep_pb:?}"
    );
    let bal_pb1 = host.db().ledger.balance(&Holder::Player);
    assert!(
        ((bal_pb1 - bal_pb0) - pb_quote).abs() < 1e-4,
        "Phu Bao card quote {pb_quote} must equal actual pawn payout {}",
        bal_pb1 - bal_pb0
    );

    // Explicit own-sect stamped item refused with `forbidden_sect_manual`.
    let rep_forb = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: Some(vec![own_sect_id.to_string()]),
        },
    );
    assert_eq!(err_code(&rep_forb), "forbidden_sect_manual");

    // 2. Atomic shortfall preflight: leave pool headroom covering ONLY 1 of 2 junk items -> 0 items pawned!
    let pool_h = Holder::Pool(MarketKey("s1".to_owned()));
    let cur_pool = host.db().ledger.balance(&pool_h);
    let target_pool = normal_offer.max(foreign_offer) + 1.0;
    if cur_pool > target_pool {
        host.db_mut()
            .ledger
            .burn(
                &pool_h,
                cur_pool - target_pool,
                &MoneyCause::Custom("tight_pool".to_owned()),
            )
            .map_err(|e| e.to_string())?;
    }
    let bal_pre_sf = host.db().ledger.balance(&Holder::Player);
    let rep_sf = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: None,
        },
    );
    assert_eq!(
        err_code(&rep_sf),
        "pool_shortfall",
        "under-funded pool must refuse atomically: {rep_sf:?}"
    );
    assert!((host.db().ledger.balance(&Holder::Player) - bal_pre_sf).abs() < 1e-6);
    assert_eq!(get_inventory(&mut host)?.junk_pawn_count, Some(2));

    // Refill pool, test away-from-market refusal, then bulk-pawn with duplicate explicit IDs.
    host.db_mut()
        .ledger
        .mint(
            &pool_h,
            50_000.0,
            &MoneyCause::Custom("refill_pool".to_owned()),
        )
        .map_err(|e| e.to_string())?;
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.location_id = Some("l999".to_owned());
    }
    let rep_away = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: None,
        },
    );
    assert_eq!(err_code(&rep_away), "not_at_market");
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.location_id = Some(place_id.to_string());
    }
    let bal_before = host.db().ledger.balance(&Holder::Player);
    let rep_ok = send_cmd(
        &mut host,
        Command::PawnJunkBulk {
            market_id: place_id.to_string(),
            item_ids: Some(vec![
                foreign_sect_id.to_string(),
                foreign_sect_id.to_string(),
                normal_j.to_string(),
            ]),
        },
    );
    assert!(
        matches!(rep_ok, Reply::ActionAck { .. }),
        "bulk ok: {rep_ok:?}"
    );
    let bal_after = host.db().ledger.balance(&Holder::Player);
    assert!(((bal_after - bal_before) - (foreign_offer + normal_offer)).abs() < 1e-4);
    assert!(host.db().ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc_w6ar5_06_synthesized_colony_reorder_and_rename_utf8_trim_ttd2() -> Res {
    let data = gd()?;
    let (mut host, p_id, _) = base_host(65_007, &data, 5_000.0)?;
    let p_str = p_id.to_string();
    let wolf = spawn_beast(&mut host, 670, &p_str, "Wild Wolf", "hoa", 1, vec![]);
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.insect_colonies = Some(json!([
            { "id": "col_a", "species_id": "thiet_khai", "tier": 0, "population": 20, "mode": "breed" },
            { "id": "col_b", "species_id": "thiet_khai", "tier": 0, "population": 20, "mode": "breed" },
            { "species_id": "thiet_khai", "tier": 0, "population": 25, "mode": "breed" }
        ]));
    }

    // 1. Reorder ID-less 3rd colony (`col_2`) before `col_a` -> moves to index 0, keeps ID `col_2`, Outliner pin stays valid!
    let rep_re = send_cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "reorder_colony".to_owned(),
            entity_id: "col_2".to_owned(),
            target_id: Some("col_a".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert!(
        matches!(rep_re, Reply::ActionAck { .. }),
        "reorder col_2: {rep_re:?}"
    );
    let v_b = get_beasts(&mut host)?;
    assert_eq!(v_b.colonies[0].colony_id, "col_2");
    assert_eq!(v_b.colonies[1].colony_id, "col_a");
    set_outliner_pins(&mut host, vec!["col_2".to_owned()])?;
    let mv = get_map(&mut host)?;
    assert_eq!(
        mv.outliner_items
            .iter()
            .find(|e| e.pin_id == "col_2")
            .map(|e| e.kind.as_str()),
        Some("colony")
    );

    // 2. Rename with 23 chars + trailing space at char 24 + suffix -> trims trailing space after truncation!
    let padded = format!("{} extra", "A".repeat(23));
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::RenameBeast {
                beast_id: wolf.to_string(),
                nickname: padded,
            },
        ),
        Reply::ActionAck { .. }
    ));
    let n1 = host
        .db()
        .people
        .get(wolf)
        .and_then(|b| b.nickname.clone())
        .ok_or("nick1")?;
    assert_eq!(
        n1,
        "A".repeat(23),
        "char-24 space must be trimmed after truncation"
    );

    // 3. Multibyte UTF-8 Vietnamese + CJK + control chars -> <=24 chars, no controls, exact sim_hash across TTD2.
    let utf8_name = "Bạch Hổ\n\tLinh Thú 灵兽王超长名字测试一二三四五";
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::RenameBeast {
                beast_id: wolf.to_string(),
                nickname: utf8_name.to_owned(),
            },
        ),
        Reply::ActionAck { .. }
    ));
    let n2 = host
        .db()
        .people
        .get(wolf)
        .and_then(|b| b.nickname.clone())
        .ok_or("nick2")?;
    assert!(n2.chars().count() <= 24);
    assert!(!n2.chars().any(char::is_control));
    assert_eq!(n2, n2.trim());
    let save_b64 = match send_cmd(&mut host, Command::SaveSnapshot) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    let mut loaded = SimHost::new(65_007);
    loaded.attach_game_data(Arc::clone(&data));
    assert!(!matches!(
        send_cmd(
            &mut loaded,
            Command::LoadTtd2 {
                base64_bytes: save_b64,
            },
        ),
        Reply::Error { .. }
    ));
    let hash_after_load1 = loaded.state_hash();
    let save_b64_2 = match send_cmd(&mut loaded, Command::SaveSnapshot) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot #2, got {other:?}")),
    };
    let mut loaded2 = SimHost::new(65_007);
    loaded2.attach_game_data(data);
    assert!(!matches!(
        send_cmd(
            &mut loaded2,
            Command::LoadTtd2 {
                base64_bytes: save_b64_2,
            },
        ),
        Reply::Error { .. }
    ));
    assert_eq!(loaded2.state_hash(), hash_after_load1);
    assert_eq!(
        loaded2
            .db()
            .people
            .get(wolf)
            .and_then(|b| b.nickname.as_deref()),
        Some(n2.as_str())
    );
    assert_eq!(get_beasts(&mut loaded2)?.colonies[0].colony_id, "col_2");
    Ok(())
}

#[test]
fn rc_w6ar5_07_alchemy_legacy_template_and_extras_plot_guards() -> Res {
    let data = gd()?;
    let (recipe_id, recipe_herbs) = find_alchemy_recipe(&data)?;
    let (mut host, p_id, _) = base_host(65_008, &data, 50_000.0)?;
    let p_str = p_id.to_string();

    // Herb planted only via `extras["plot"] = 0` (`plot: None`) must be rejected with `planted_herb`.
    let (first_tpl, _first_need, first_age, first_el) = &recipe_herbs[0];
    let mut extra_planted = make_herb(&p_str, first_tpl, 4.0, *first_age, first_el);
    extra_planted.plot = None;
    extra_planted.extras.insert("plot".to_owned(), json!(0));
    let ep_id = add_item(&mut host, 680, extra_planted);

    // Seed remaining herbs using legacy `template: Some(json!(tpl))` (`template_id: None`)!
    for (idx, (tpl, need, age, el)) in recipe_herbs.iter().enumerate() {
        let mut h = make_herb(&p_str, tpl, f64::from(*need + 2), *age, el);
        h.template_id = None;
        h.template = Some(json!(tpl));
        add_item(&mut host, 681 + idx as u32, h);
    }

    let rep_planted = send_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.clone(),
            qty: 1,
            target_item_id: None,
            herb_picks: Some(vec![ep_id.to_string()]),
        },
    );
    assert_eq!(err_code(&rep_planted), "planted_herb");
    assert_eq!(host.db().items.get(ep_id).and_then(|it| it.qty), Some(4.0));

    let rep_legacy = send_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id,
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        matches!(rep_legacy, Reply::ActionAck { .. }),
        "legacy template-only herbs must brew cleanly: {rep_legacy:?}"
    );
    Ok(())
}

#[test]
fn rc_w6ar5_08_t049_t052_boundary_guards() -> Res {
    let data = gd()?;
    let (recipe_id, recipe_herbs) = find_alchemy_recipe(&data)?;
    let (mut host, p_id, _) = base_host(65_009, &data, 50_000.0)?;
    let p_str = p_id.to_string();
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.capabilities = Some(json!([10]));
    }

    // 1. T-049: MainHerb under `min_age` refused with zero stack loss; Cap #10 step-by-step 0.5-season dual brew with `herb_picks`.
    let mut pick_ids = Vec::new();
    for (idx, (tpl, need, age, el)) in recipe_herbs.iter().enumerate() {
        let id = add_item(
            &mut host,
            690 + idx as u32,
            make_herb(&p_str, tpl, f64::from(*need * 6), *age, el),
        );
        for _ in 0..(*need * 2) {
            pick_ids.push(id.to_string());
        }
    }
    // Find a MainHerb with min_age > 1 if available to verify under-age refusal.
    if let Some((aged_rid, aged_tpl, aged_min)) =
        data.items_recipes.recipes.iter().find_map(|(_, k, r)| {
            if r.min_level > 4 {
                return None;
            }
            let parsed = sim_rules::crafting::alchemy::recipe_from_gd(&data, k)?;
            parsed.ingredients.iter().find_map(|ing| match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    ..
                } if *min_age > 2.0 => Some((k.to_owned(), herb_id.clone(), *min_age)),
                _ => None,
            })
        })
    {
        let young_id = add_item(
            &mut host,
            699,
            make_herb(&p_str, &aged_tpl, 2.0, aged_min - 1.0, "hoa"),
        );
        let rep_young = send_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: aged_rid,
                qty: 1,
                target_item_id: None,
                herb_picks: Some(vec![young_id.to_string()]),
            },
        );
        assert_eq!(err_code(&rep_young), "herb_mismatch");
        assert_eq!(
            host.db().items.get(young_id).and_then(|it| it.qty),
            Some(2.0)
        );
    }

    // Two sequential 0.5-season brews with Cap #10 + explicit `herb_picks` succeed; 3rd fails `season_budget_exceeded`.
    for step in 0..2 {
        let rep = send_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: recipe_id.clone(),
                qty: 1,
                target_item_id: None,
                herb_picks: Some(pick_ids.clone()),
            },
        );
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "step {step}: {rep:?}"
        );
    }
    let rep_3rd = send_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id,
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert_eq!(err_code(&rep_3rd), "season_spent");

    // 2. T-052: `bulk_tend_beasts` guards: insufficient season time, observer mode, dead player, pending modal.
    let (mut hb, pb, _) = base_host(65_010, &data, 5_000.0)?;
    let pb_s = pb.to_string();
    let w = spawn_beast(&mut hb, 700, &pb_s, "Guard Wolf", "hoa", 1, vec![]);
    if let Some(b) = hb.db_mut().people.get_mut(w) {
        b.injured_seasons = Some(2);
        b.loyalty = Some(40.0);
    }
    let tend_cmd = || Command::BeastColonyOp {
        op: "bulk_tend_beasts".to_owned(),
        entity_id: String::new(),
        target_id: None,
        value_i32: None,
        value_bool: None,
        material_ids: Vec::new(),
    };
    let bal0 = hb.db().ledger.balance(&Holder::Player);

    // Insufficient season time (0.5 already spent).
    if let Some(p) = hb.db_mut().people.get_mut(pb) {
        p.season_time_used = Some(0.5);
    }
    hb.session_mut().season_time_used = 0.5;
    assert_eq!(err_code(&send_cmd(&mut hb, tend_cmd())), "season_spent");

    // Reset time, test observer mode refusal.
    if let Some(p) = hb.db_mut().people.get_mut(pb) {
        p.season_time_used = Some(0.0);
    }
    hb.session_mut().season_time_used = 0.0;
    let db_snap = hb.db().clone();
    hb.install_world_state(10, 1, 65_010, 65_010, db_snap.clone(), true);
    assert_eq!(err_code(&send_cmd(&mut hb, tend_cmd())), "observer_mode");
    hb.install_world_state(10, 1, 65_010, 65_010, db_snap, false);

    // Pending modal blocker refusal.
    hb.session_mut().pending_event = json!({ "id": "ev_block", "title": "Blocker" });
    assert_eq!(err_code(&send_cmd(&mut hb, tend_cmd())), "event_waiting");
    hb.session_mut().pending_event = Value::Null;

    // Dead player refusal.
    if let Some(p) = hb.db_mut().people.get_mut(pb) {
        p.alive = false;
    }
    assert_eq!(err_code(&send_cmd(&mut hb, tend_cmd())), "life_over");

    // Zero LT burned and beast still injured after all 4 refused guards!
    assert!((hb.db().ledger.balance(&Holder::Player) - bal0).abs() < 1e-6);
    assert_eq!(
        hb.db().people.get(w).and_then(|b| b.injured_seasons),
        Some(2)
    );
    Ok(())
}
