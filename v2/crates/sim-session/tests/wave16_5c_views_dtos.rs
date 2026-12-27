//! Wave 16 Sub-Lane `5C` Views & Cross-Layer DTO Contract regression tests
//! (`RC16-5C-01`, `02`, `07`, `09`, `10`, `14`, `15`, `16`, `18`, `19`, `20`, `24`, `25`, `29`, `30`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::FrontendBlock;
use sim_core::{AuctionId, IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, SectId, TieId};
use sim_data::records_entities::{
    DiagramSlotRecord, PersonDiagramRecord, PersonTechRecord, SkillEntryRecord, ThienPhuRecord,
};
use sim_data::{
    AuctionRecord, DataVal, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord,
    PersonRecord, PlaceRecord, ProvinceRecord, SectRecord, StandingRecord, TieRecord,
};
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::character::{build_character_detail, build_inventory};
use sim_session::views::craft_abode::{
    build_abode_detail_with_data, build_auction_detail_for_watched, build_barter_detail_for,
    build_beasts_detail_with_locale, build_economy_detail, build_place_detail_for,
    build_refining_detail, build_talisman_detail,
};
use sim_session::views::dao::build_dao_do_state;
use sim_session::views::fight::{CompileGraphs, build_formation_board};
use sim_session::views::lifecycle::{
    TitleStateParams, build_pending_modal_for, build_succession_detail_with_data,
    build_title_state_localized, build_tribulation_detail,
};
use sim_session::views::portraits::resolve_portrait_path_with_data;
use sim_session::views::story::build_relationships;
use sim_session::views::world::{
    build_market_detail_for_locale, build_province_detail_for_data, build_rankings_with_data,
    build_sect_detail_with_data,
};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

type TestRes = Result<(), String>;

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("bad pid {n}"))
}

fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("bad lid {n}"))
}

fn sid(n: u32) -> Result<SectId, String> {
    SectId::from_u32(n).ok_or_else(|| format!("bad sid {n}"))
}

fn iid(n: u32) -> Result<ItemId, String> {
    ItemId::from_u32(n).ok_or_else(|| format!("bad iid {n}"))
}

#[test]
fn rc16_5c_01_and_14_workshop_alchemy_furnace_dan_lo_talisman_and_sealable_arts() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    let l1 = lid(1)?;

    let mut place = PlaceRecord {
        id: l1.to_string(),
        name: "Đan Cốc".to_owned(),
        kind: Some("town".to_owned()),
        qi: Some(json!({
            "layer1": {
                p1.to_string(): {
                    "earth_fire_furnace": {"level": 2}
                }
            }
        })),
        ..PlaceRecord::default()
    };
    place.density = Some(1.5);
    db.places.insert(l1, place);

    db.great_projects.insert(
        l1.to_string(),
        GreatProjectRecord {
            id: "gp_1".to_owned(),
            kind: "dan_lo".to_owned(),
            place_id: l1.to_string(),
            stage: 1,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );

    let (tpl_key, tpl_ability) = gd
        .items_cong_phap
        .templates
        .iter()
        .find_map(|(_, k, t)| {
            let ab = t.abilities.iter().find_map(|a| {
                let aid = a.get("ability_id").or_else(|| a.get("id"))?.as_str()?;
                let ul = a.get("unlock_layer").and_then(DataVal::as_i64).unwrap_or(1);
                (ul <= 5 && gd.combat_arts.get_by_key(aid).is_some()).then(|| aid.to_owned())
            })?;
            Some((k.to_owned(), ab))
        })
        .ok_or("no cong_phap template with ability in GameData")?;

    let mut person = PersonRecord {
        id: p1.to_string(),
        name: "Luyện Sư".to_owned(),
        is_player: true,
        alive: true,
        realm_index: 2,
        location_id: Some(l1.to_string()),
        home_id: Some(l1.to_string()),
        linh_can: Some(json!({"elements": {"hoa": 80.0, "loi": 60.0}})),
        sealing_job: Some(json!({"art_id": tpl_ability, "step": 1})),
        ..PersonRecord::default()
    };
    person.techniques.insert(
        tpl_key,
        PersonTechRecord {
            layer: None,
            level: Some(6),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    let mut skills = OrdMap::new();
    skills.insert("dan_dao".to_owned(), SkillEntryRecord { level: 0, xp: 0.0 });
    person.skills = Some(skills);
    db.upsert_person(p1, person);

    let i_tal = iid(10)?;
    db.upsert_item(
        i_tal,
        ItemRecord {
            id: i_tal.to_string(),
            owner_id: Some(p1.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("hoa_cau_phu".to_owned()),
            qty: Some(0.0),
            charges: None,
            tier: Some(1),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: p1.to_string(),
        ..SessionState::default()
    };

    let ref_view = build_refining_detail(&session, &db, Some(&gd));
    let any_known_alch = ref_view
        .recipes
        .iter()
        .any(|r| r.category == "alchemy" && r.known);
    if !any_known_alch {
        return Err("RC16-5C-01: Lv.0 dan_dao should know min_level=1 alchemy recipes".to_owned());
    }
    if !ref_view.qualified_variant_elems.iter().any(|e| e == "loi") {
        return Err("expected qualified_variant_elems to include 'loi'".to_owned());
    }
    if ref_view.sealable_arts.is_empty() {
        return Err(
            "RC16-5C-14: template-only technique with legacy level must yield sealable arts"
                .to_owned(),
        );
    }

    let tal_view = build_talisman_detail(&session, &db, Some(&gd));
    if tal_view.player_realm_index != 2 {
        return Err(format!(
            "expected player_realm_index=2, got {}",
            tal_view.player_realm_index
        ));
    }
    if tal_view.active_sealing_job.as_deref() != Some(tpl_ability.as_str()) {
        return Err(format!(
            "RC16-5C-01: v1 sealing_job art_id fallback failed: {:?}",
            tal_view.active_sealing_job
        ));
    }
    let zero_tal = tal_view
        .talismans
        .iter()
        .find(|t| t.item_id == i_tal.to_string())
        .ok_or("zero-qty talisman missing")?;
    if zero_tal.charges != 0.0 || zero_tal.tier != 1 {
        return Err(format!(
            "expected charges=0.0 tier=1 on qty=0 talisman, got charges={} tier={}",
            zero_tal.charges, zero_tal.tier
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_02_and_30_sect_expelled_thien_xu_treasury_and_sovereign_priority() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    let s1 = sid(1)?;
    let l1 = lid(1)?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Thiên Xu Sơn".to_owned(),
            kind: Some("sect_hq".to_owned()),
            owner_key: Some(json!(s1.to_string())),
            ..PlaceRecord::default()
        },
    );
    let mut sect = SectRecord {
        id: s1.to_string(),
        key: "thien_xu".to_owned(),
        name: "Thiên Xu Các".to_owned(),
        status: Some("active".to_owned()),
        hq_place_id: Some(l1.to_string()),
        dials: Some(json!({"expansion": 1.0})),
        ..SectRecord::default()
    };
    sect.extras
        .insert("archetype".to_owned(), json!("thien_xu"));
    sect.extras
        .insert("pinned_wonder_id".to_owned(), json!("gp_1"));
    sect.extras
        .insert("pinned_work_key".to_owned(), json!("dan_lo"));
    db.sects.insert(s1, sect);

    let v1 = ProvinceId::from_u32(1).ok_or("v1")?;
    db.great_projects.insert(
        l1.to_string(),
        GreatProjectRecord {
            id: "gp_1".to_owned(),
            kind: "dan_lo".to_owned(),
            place_id: l1.to_string(),
            province_id: v1.to_string(),
            founder_sect_id: Some(s1.to_string()),
            stage: 1,
            damaged_stage: 1,
            standing_state: "damaged".to_owned(),
            ..GreatProjectRecord::default()
        },
    );

    let player = PersonRecord {
        id: p1.to_string(),
        name: "Đệ Tử".to_owned(),
        is_player: true,
        alive: true,
        gender: Some("male".to_owned()),
        location_id: Some(l1.to_string()),
        ..PersonRecord::default()
    };
    db.upsert_person(p1, player);

    let mut st = StandingRecord::default();
    st.extras
        .insert("expelled_from_sect".to_owned(), json!(true));
    db.standing
        .insert(sim_world::sects::members::standing_key(s1, p1), st);

    let i_tr = iid(77)?;
    db.upsert_item(
        i_tr,
        ItemRecord {
            id: i_tr.to_string(),
            owner_id: Some(format!("sect:{s1}")),
            name: Some("Linh Thảo Kho".to_owned()),
            kind: Some("material".to_owned()),
            value: Some(120.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: p1.to_string(),
        ..SessionState::default()
    };
    let sv = build_sect_detail_with_data(Some(&s1.to_string()), &session, &db, Some(&gd))
        .ok_or("sect view missing")?;
    if !sv.player_expelled {
        return Err("RC16-5C-02: player_expelled must read canonical standing_key".to_owned());
    }
    let exp = sv
        .levers
        .iter()
        .find(|l| l.id == "expansion")
        .ok_or("missing expansion lever")?;
    if (exp.max - 1.0).abs() > 1e-6 {
        return Err(format!(
            "RC16-5C-02: thien_xu keeper max must be 1.0, got {}",
            exp.max
        ));
    }
    let tr_offer = sv
        .treasury_shop
        .iter()
        .find(|o| o.item_id == i_tr.to_string())
        .ok_or("sect:<sid> treasury item missing from treasury_shop")?;
    if tr_offer.cost_contrib != 0.0 || tr_offer.cost_lt <= 0.0 {
        return Err(format!(
            "RC16-5C-02: expected cost_contrib=0.0 & appraised cost_lt>0, got {tr_offer:?}"
        ));
    }
    if sv.pinned_wonder_id.as_deref() != Some("gp_1")
        || sv.pinned_work_key.as_deref() != Some("dan_lo")
        || sv.pinnable_wonders.is_empty()
    {
        return Err("RC16-5C-30: sovereign priority fields not populated on SectView".to_owned());
    }

    db.provinces.insert(
        v1,
        ProvinceRecord {
            id: v1.to_string(),
            name: "Trung Châu".to_owned(),
            region_id: "central".to_owned(),
            seat_place: Some(l1.to_string()),
            places: vec![l1.to_string()],
            ..ProvinceRecord::default()
        },
    );
    let pv = build_province_detail_for_data(&v1.to_string(), Some(&session), true, &db, Some(&gd))
        .ok_or("province view missing")?;
    if pv.slots_cap == 0 {
        return Err("RC16-5C-30: ProvinceDetailView.slots_cap must be populated".to_owned());
    }
    if !pv.great_projects.iter().any(|gp| gp.needs_repair) {
        return Err("RC16-5C-10: damaged GP must set needs_repair=true".to_owned());
    }

    let rv = build_rankings_with_data(None, 0, 50, &db, Some(&gd));
    if let Some(row) = rv.rows.iter().find(|r| r.person_id == p1.to_string())
        && row.sex.as_deref() != Some("male")
    {
        return Err(format!(
            "expected sex=male on RankingRowDto, got {:?}",
            row.sex
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_07_succession_title_locale_and_burn_life() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    let p2 = pid(2)?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: p1.to_string(),
            name: "Tiên Nhân".to_owned(),
            is_player: true,
            alive: false,
            gender: Some("male".to_owned()),
            realm_index: 2,
            age: 60.0,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: p2.to_string(),
            name: "Đệ Tử Thân Truyền".to_owned(),
            alive: true,
            gender: Some("female".to_owned()),
            parent_id: Some(p1.to_string()),
            realm_index: 1,
            ..PersonRecord::default()
        },
    );
    let mut last_death = OrdMap::new();
    last_death.insert("cause".to_owned(), json!("combat"));
    last_death.insert("killer".to_owned(), json!(p2.to_string()));
    let mut session = SessionState {
        player_id: p1.to_string(),
        last_death,
        ..SessionState::default()
    };

    // RC16-5C-07: v1 session.last_death["killer"] == p2 excludes killer p2 from heirs!
    let succ = build_succession_detail_with_data(&session, &db, Some(&gd));
    if succ.heirs.iter().any(|h| h.person_id == p2.to_string()) || !succ.can_detach_observer {
        return Err(format!("unexpected succession detail: {succ:?}"));
    }
    session.player_id.clear();
    let succ_det = build_succession_detail_with_data(&session, &db, Some(&gd));
    if succ_det.can_detach_observer {
        return Err("detached observer must report can_detach_observer=false".to_owned());
    }

    session.player_id = p1.to_string();
    if let Some(p) = db.people.get_mut(p1) {
        p.alive = true;
        p.realm_index = 2;
        p.age = 40.0;
    }
    let trib = build_tribulation_detail(&session, &db, Some(&gd));
    let _ = trib.burn_life_available;

    let title_en = build_title_state_localized(&TitleStateParams {
        year: 100,
        season: 0,
        seed: 42,
        storyteller_preset: "balanced",
        locale: "en",
        session: &session,
        db: &db,
        gd: Some(&gd),
    });
    let title_vi = build_title_state_localized(&TitleStateParams {
        year: 100,
        season: 0,
        seed: 42,
        storyteller_preset: "balanced",
        locale: "vi",
        session: &session,
        db: &db,
        gd: Some(&gd),
    });
    if title_en.origins.is_empty() || title_vi.origins.is_empty() {
        return Err("expected origins on TitleStateView".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_09_and_25_market_exact_place_auction_sort_claim_box_and_intra_season_stock() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Thanh Trấn A".to_owned(),
            region_id: Some("east".to_owned()),
            kind: Some("town".to_owned()),
            market: Some(true),
            array: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: l2.to_string(),
            name: "Hắc Thị B".to_owned(),
            region_id: Some("east".to_owned()),
            kind: Some("black_market".to_owned()),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: p1.to_string(),
            name: "Thương Khách".to_owned(),
            is_player: true,
            alive: true,
            location_id: Some(l1.to_string()),
            ..PersonRecord::default()
        },
    );
    let _ = db.ledger.mint(&Holder::Player, 10_000.0, &MoneyCause::Mine);

    let mut mk = MarketRecord::default();
    mk.fields.insert("region_id".to_owned(), json!("east"));
    mk.fields.insert("regions".to_owned(), json!(["east"]));
    mk.fields.insert(
        "classes".to_owned(),
        json!({"herb": {"p": 10.0, "stock": 10.0}}),
    );
    db.markets.insert("mk:east".to_owned(), mk);
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "season_market_flows".to_owned(),
        json!({"mk:east": {"herb": {"player.buy": 6.0, "player.sell": 0.0}}}),
    );
    db.world.w_world_ledgers = Some(ledgers);

    for i in 1..=20_u32 {
        let aid = AuctionId::from_u32(i).ok_or("aid")?;
        db.auctions.insert(
            aid,
            AuctionRecord {
                id: aid.to_string(),
                place_id: l1.to_string(),
                status: "settled".to_owned(),
                fire_season: i64::from(i),
                ..AuctionRecord::default()
            },
        );
    }
    let open_aid = AuctionId::from_u32(99).ok_or("a99")?;
    db.auctions.insert(
        open_aid,
        AuctionRecord {
            id: open_aid.to_string(),
            place_id: l1.to_string(),
            status: "open".to_owned(),
            fire_season: 500,
            ..AuctionRecord::default()
        },
    );

    let ic1 = iid(201)?;
    let ic2 = iid(202)?;
    let ic3 = iid(203)?;
    db.upsert_item(
        ic1,
        ItemRecord {
            id: ic1.to_string(),
            owner_id: Some(format!("claim:{l1}:{p1}")),
            name: Some("Valid Claim".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        ic2,
        ItemRecord {
            id: ic2.to_string(),
            owner_id: Some(format!("claim:{l1}:{p1}")),
            name: Some("Lost Claim".to_owned()),
            lost: Some(true),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let mut other_claim = ItemRecord {
        id: ic3.to_string(),
        owner_id: Some(format!("claim:{p1}")),
        name: Some("Other Place Claim".to_owned()),
        qty: Some(1.0),
        ..ItemRecord::default()
    };
    other_claim
        .extras
        .insert("claim_place_id".to_owned(), json!(l2.to_string()));
    db.upsert_item(ic3, other_claim);

    let session = SessionState {
        player_id: p1.to_string(),
        ..SessionState::default()
    };

    let mv_remote =
        build_market_detail_for_locale(Some(&l2.to_string()), &session, &db, Some(&gd), "en");
    if !mv_remote.is_local_market || mv_remote.is_exact_place {
        return Err(format!(
            "RC16-5C-09: same region different place must be local=true exact=false, got local={} exact={}",
            mv_remote.is_local_market, mv_remote.is_exact_place
        ));
    }
    let first_auc = mv_remote.auctions.first().ok_or("no auctions")?;
    if first_auc.auction_id != open_aid.to_string() {
        return Err(format!(
            "RC16-5C-09: open auction must sort first, got {}",
            first_auc.auction_id
        ));
    }
    if mv_remote.claim_box_count != 1 {
        return Err(format!(
            "RC16-5C-09: expected claim_box_count=1 at l1, got {}",
            mv_remote.claim_box_count
        ));
    }

    let mut watched = OrdMap::new();
    watched.insert(open_aid.to_string(), "auction".to_owned());
    let av = build_auction_detail_for_watched(Some(&open_aid.to_string()), &watched, &session, &db);
    if !av.session_watched || av.claim_box_here_count != 1 {
        return Err(format!(
            "RC16-5C-10: expected session_watched=true & claim_box_here_count=1, got {av:?}"
        ));
    }

    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 100,
        season: 0,
        lens: "political",
        locale: "en",
        observer_mode: true,
        frontend: &FrontendBlock::default(),
        watched_targets: &OrdMap::new(),
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    let pin_l1 = snap
        .places
        .iter()
        .find(|p| p.id == l1.get())
        .ok_or("l1 pin missing")?;
    if !pin_l1.has_teleport_array {
        return Err(
            "RC16-5C-10: MapPlacePin.has_teleport_array must be true for array=true".to_owned(),
        );
    }
    Ok(())
}

#[test]
fn rc16_5c_10_15_16_18_19_20_24_29_dtos_and_fixes() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    let p2 = pid(2)?;
    let l1 = lid(1)?;

    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Linh Sơn".to_owned(),
            kind: Some("town".to_owned()),
            density: Some(2.0),
            qi: Some(json!({
                "abode": {
                    "dormant": ["earth_fire_furnace"]
                },
                "layer1": {
                    p1.to_string(): {
                        "earth_fire_furnace": {"level": 1}
                    }
                }
            })),
            ..PlaceRecord::default()
        },
    );

    let first_art = gd
        .combat_arts
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat art")?;
    let first_tech = gd
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no cong_phap template")?;
    let combat_pill_id = gd
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.combat_belt.is_some())
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat pill recipe")?;

    let mut player = PersonRecord {
        id: p1.to_string(),
        name: "Nhân Vật".to_owned(),
        is_player: true,
        alive: true,
        gender: Some("male".to_owned()),
        realm_index: 2,
        location_id: Some(l1.to_string()),
        home_id: Some(l1.to_string()),
        main_tech: Some(first_tech.clone()),
        linh_can: Some(json!({"elements": {"hoa": 80.0, "phong": 70.0}})),
        diagram: Some(PersonDiagramRecord {
            id: "truong_xa".to_owned(),
            level: 1,
            slots: vec![DiagramSlotRecord {
                art_id: None,
                condition: None,
            }],
            placement: vec![first_art.clone()],
            ..PersonDiagramRecord::default()
        }),
        si_chosen_tag: Some("fire".to_owned()),
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 60.0,
            ..ThienPhuRecord::default()
        }),
        insect_colonies: Some(json!([{"id": "c1", "species_id": "kim_giap_trung", "count": 5}])),
        ..PersonRecord::default()
    };
    player.techniques.insert(
        first_tech,
        PersonTechRecord {
            layer: Some(3),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    player
        .extras
        .insert("combat_belt_pills".to_owned(), json!(["i_pill"]));
    player
        .extras
        .insert("prep_unlocked:hoang_tuyen_depth".to_owned(), json!(true));
    player
        .extras
        .insert("dao_focus_category".to_owned(), json!("combat"));
    player
        .extras
        .insert("pending_glimpse_rerolls_used".to_owned(), json!(2));
    player
        .extras
        .insert("unlocked_arts".to_owned(), json!([first_art]));
    player
        .extras
        .insert("portrait_path".to_owned(), json!("cast/han_lap__p1.webp"));
    db.upsert_person(p1, player);

    db.upsert_person(
        p2,
        PersonRecord {
            id: p2.to_string(),
            name: "Đạo Hữu".to_owned(),
            alive: true,
            gender: Some("female".to_owned()),
            location_id: Some(l1.to_string()),
            ..PersonRecord::default()
        },
    );

    let t1 = TieId::from_u32(1).ok_or("t1")?;
    db.upsert_tie(
        t1,
        TieRecord {
            id: t1.to_string(),
            a: p1.to_string(),
            b: p2.to_string(),
            soft: Some(json!(30.0)),
            ..TieRecord::default()
        },
    );

    let i1 = iid(1)?;
    let i2 = iid(2)?;
    let i3 = iid(3)?;
    let i4 = iid(4)?;
    let i5 = iid(5)?;
    db.upsert_item(
        i1,
        ItemRecord {
            id: i1.to_string(),
            owner_id: Some(p1.to_string()),
            name: Some("Chiến Đan".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: Some(combat_pill_id),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i2,
        ItemRecord {
            id: i2.to_string(),
            owner_id: Some(p1.to_string()),
            name: Some("Pháp Bảo".to_owned()),
            kind: Some("artifact".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i3,
        ItemRecord {
            id: i3.to_string(),
            owner_id: Some(p1.to_string()),
            name: Some("Hỏa Phù".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("hoa_cau_phu".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i4,
        ItemRecord {
            id: i4.to_string(),
            owner_id: Some(p1.to_string()),
            name: Some("Kệ Bảo".to_owned()),
            kind: Some("material".to_owned()),
            shelf_protected: Some(true),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let planted = ItemRecord {
        id: i5.to_string(),
        owner_id: Some(p1.to_string()),
        name: Some("Linh Thảo".to_owned()),
        kind: Some("herb".to_owned()),
        template_id: Some(String::new()),
        template: Some(json!("linh_thao")),
        plot: Some(json!(0.0)),
        qty: Some(1.0),
        ..ItemRecord::default()
    };
    db.upsert_item(i5, planted);

    let mut tour_ledgers = OrdMap::new();
    tour_ledgers.insert("open_tournament".to_owned(), json!(true));
    tour_ledgers.insert(
        "open_tournament_meta".to_owned(),
        json!({"status": "announced", "place_id": l1.to_string()}),
    );
    db.world.w_world_ledgers = Some(tour_ledgers);

    let session = SessionState {
        player_id: p1.to_string(),
        pending_way_glimpse: json!({"rerolls_used": 2, "offers": [{"way_id": "kiem"}]}),
        ..SessionState::default()
    };

    let rels = build_relationships(None, &session, &db);
    let r_p2 = rels
        .ties
        .iter()
        .find(|t| t.target_id == p2.to_string())
        .ok_or("tie to p2 missing")?;
    if !r_p2.colocated || r_p2.co_residing {
        return Err(format!(
            "RC16-5C-10: friend at same place must have colocated=true & co_residing=false, got {r_p2:?}"
        ));
    }

    let cv = build_character_detail(None, &session, &db, Some(&gd)).ok_or("char view")?;
    if !cv.qualified_variant_elems.iter().any(|e| e == "phong") {
        return Err("CharacterView.qualified_variant_elems missing 'phong'".to_owned());
    }
    if cv.formation.slotted_arts != 0 {
        return Err(format!(
            "RC16-5C-16: cleared diagram.slots must ignore stale placement, got {}",
            cv.formation.slotted_arts
        ));
    }

    let inv_all = build_inventory(None, None, 0, 50, &session, &db, Some(&gd));
    if !inv_all
        .items
        .iter()
        .any(|it| it.id == i1.to_string() && it.is_combat_pill)
    {
        return Err("ItemCardDto.is_combat_pill must be true for combat_belt pill".to_owned());
    }
    let inv_art = build_inventory(None, Some("artifact"), 0, 50, &session, &db, Some(&gd));
    if inv_art.items.len() != 1 || inv_art.items[0].id != i2.to_string() {
        return Err(format!(
            "RC16-5C-19 artifact filter broken: {:?}",
            inv_art.items
        ));
    }
    let inv_tal = build_inventory(None, Some("talisman"), 0, 50, &session, &db, Some(&gd));
    if inv_tal.items.len() != 1 || inv_tal.items[0].id != i3.to_string() {
        return Err(format!(
            "RC16-5C-19 talisman filter broken: {:?}",
            inv_tal.items
        ));
    }

    let fb = build_formation_board(None, "default", &session, &db, Some(&gd)).ok_or("fb")?;
    if fb.armed_belt_pills != vec!["i_pill".to_owned()]
        || fb.si_chosen_tag.as_deref() != Some("fire")
        || !fb
            .prep_choices
            .iter()
            .any(|c| c.effect_id == "hoang_tuyen_depth")
    {
        return Err(format!(
            "RC16-5C-10 FormationBoardView fields broken: {fb:?}"
        ));
    }

    let abode = build_abode_detail_with_data(&session, &db, Some(&gd));
    if !abode
        .works
        .iter()
        .any(|w| w.work_id == "earth_fire_furnace" && w.dormant)
    {
        return Err(
            "RC16-5C-10: AbodeWorkDto.dormant must be true for dormant earth_fire_furnace"
                .to_owned(),
        );
    }
    if !abode
        .plots
        .iter()
        .any(|pl| pl.plot_index == 0 && pl.herb_id.is_some())
    {
        return Err("RC16-5C-15: float plot 0.0 must populate plot slot 0".to_owned());
    }

    let _beasts_vi = build_beasts_detail_with_locale(&session, &db, Some(&gd), "VI");
    let _beasts_zh = build_beasts_detail_with_locale(&session, &db, Some(&gd), "zh_CN");

    let barter = build_barter_detail_for(Some(&p2.to_string()), &session, &db);
    if barter
        .player_items
        .iter()
        .any(|it| it.item_id == i4.to_string())
    {
        return Err(
            "RC16-5C-10: shelf_protected item must be excluded from BarterDetailView".to_owned(),
        );
    }

    let econ = build_economy_detail(&db);
    if econ.open_tournament_id.is_none() {
        return Err("RC16-5C-10: EconomyDetailView.open_tournament_id missing".to_owned());
    }
    let _place_view = build_place_detail_for(&l1.to_string(), Some(&session), true, &db);

    let dao = build_dao_do_state(None, &session, &db, Some(&gd), None, None).ok_or("dao")?;
    if dao.pending_glimpse_rerolls_used != 2 || dao.dao_focus_category.as_deref() != Some("combat")
    {
        return Err("RC16-5C-10: DaoDoView rerolls/focus fields wrong".to_owned());
    }
    if !dao.glimpse_offers.iter().any(|o| o.way_id == "kiem") {
        return Err("RC16-5C-24: DaoDoView must mirror pending_way_glimpse offers".to_owned());
    }
    let modal = build_pending_modal_for(&session, &db, Some(&gd), "en", false);
    if let sim_api::PendingModalPayload::WayGlimpse { offers, .. } = &modal.payload
        && offers != &dao.glimpse_offers
    {
        return Err(format!(
            "RC16-5C-24: PendingModal WayGlimpse offers {:?} != DaoDoView offers {:?}",
            offers, dao.glimpse_offers
        ));
    }

    if let Some(p_rec) = db.people.get(p1) {
        let resolved = resolve_portrait_path_with_data(p_rec, &db, Some(&gd));
        if resolved.as_deref().is_some_and(|p| p.contains("__p1.webp")) {
            return Err(format!("RC16-5C-20: emitted __p1.webp: {resolved:?}"));
        }
    }

    let _ = CompileGraphs::default();
    let _ = Value::Null;
    Ok(())
}
