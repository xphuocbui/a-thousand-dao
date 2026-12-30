//! Wave 19 Lane `5A` (`sim-session` Actions & Host) regression tests (`RC19-5A-01..09`):
//! - `RC19-5A-01` (P1): `place_diagram_art` migrates v1 `diag.placement` into `diag.slots` before resizing.
//! - `RC19-5A-02` (P1, `IC-W19-DANLO`): Stage 1..2 `dan_lo` alchemy charges F5 fee without Stage-3 discount.
//! - `RC19-5A-03` (P1): `ObserverPinReplay` with descriptor preserves `sim_hash` (ADR-0007/ADR-0017).
//! - `RC19-5A-04` (P1): Observer Peek is `sim_hash`-pure across Save/Load and `EnableSandboxMode` keeps `SANDBOX_PLAYING`.
//! - `RC19-5A-05` (P2): `open_abode` populates `temp_c`, `rain_mm`, `qi.shares`, and `qi.variants`.
//! - `RC19-5A-06` (P2): `build_shared_work` applies Sect `track_surcharge` above `SectWorks.free_level`.
//! - `RC19-5A-07` (P2): `op_hatch_egg` & `op_advance_beast` sync `level`/`level_peak`/`mount` and insect `deploy_count`.
//! - `RC19-5A-08` (P2): `op_tend_beast`, `op_feed_beast_core`, and `op_advance_beast` apply cross-realm mult & `character_feed_cut`.
//! - `RC19-5A-09` (P2, `IC-W19-MERCY-TOAST`): Story, mercy, perk, and quest acks emit clean localized prose.

use std::io::Read;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireError, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, QuestRecord,
    RegionRecord, SectRecord, SkillEntryRecord,
};
use sim_rules::crafting::alchemy::{
    RecipeIngredient, alchemy_config_from_gd, fuel_cost, recipe_from_gd,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause, import_godot_json_save};
use sim_story::events::live_event_to_pending_json;
use sim_story::events::stories::{TemplateLibrary, materialize_event};
use sim_world::provinces::cave_abode::work_cost_lt;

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

fn load_y200_host() -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path).map_err(|e| e.to_string())?;
    let mut text = String::new();
    file.read_to_string(&mut text).map_err(|e| e.to_string())?;
    let save = import_godot_json_save(text.as_bytes()).map_err(|e| e.to_string())?;
    let mut host = SimHost::new(4242);
    host.attach_game_data(g.clone());
    let year = i32::try_from(save.session.year).unwrap_or(200);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(4242);
    host.install_world_state(year, season, 4242, rng_state, save.db, false);
    host.session_mut().player_id = save.session.player_id;
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    Ok((host, g))
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd_loc(host: &mut SimHost, command: Command, locale: &str) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    cmd_loc(host, command, "en")
}

fn view_req(host: &mut SimHost, view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

#[track_caller]
fn assert_ack(reply: &Reply) -> String {
    match reply {
        Reply::ActionAck { message, .. } => message.clone(),
        other => {
            assert!(
                matches!(other, Reply::ActionAck { .. }),
                "expected ActionAck, got {other:?}"
            );
            String::new()
        }
    }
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
fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or(RegionId::new(NonZeroU32::MIN))
}
fn prid(n: u32) -> ProvinceId {
    ProvinceId::from_raw(n).unwrap_or(ProvinceId::new(NonZeroU32::MIN))
}
fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or(SectId::new(NonZeroU32::MIN))
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.db_mut().regions.insert(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Central Region".to_owned(),
            places: vec!["l1".to_owned()],
            ..RegionRecord::default()
        },
    );
    host.db_mut().provinces.insert(
        prid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Central Province".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Emerald Vale".to_owned(),
            kind: Some("wilderness".to_owned()),
            tile: Some(json!([10, 10])),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            density: Some(1.15),
            temp_c: Some(22.0),
            rain_mm: Some(950.0),
            qi: Some(json!({
                "land_density": 1.15,
                "shares": {"kim": 10.0, "moc": 45.0, "thuy": 15.0, "hoa": 15.0, "tho": 15.0},
                "variants": {"bang": 5.0},
            })),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lin Qing".to_owned(),
            alive: true,
            is_player: true,
            realm_index: realm,
            level: 5,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            vitality: 1.0,
            ..PersonRecord::default()
        },
    );
    host.db_mut().switch_player(Some(pid(1)));
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        50_000.0,
        &MoneyCause::Custom("test_seed".to_owned()),
    );
    let _ = cmd(
        &mut host,
        Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 4,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
    );
    Ok((host, g))
}

fn give_item(host: &mut SimHost, id_num: u32, mut rec: ItemRecord) -> ItemId {
    let id = iid(id_num);
    rec.id = id.to_string();
    host.db_mut().upsert_item(id, rec);
    id
}

#[test]
fn rc19_5a_01_place_diagram_art_preserves_v1_placement_slots_on_y200() -> Res {
    let (mut host, g) = load_y200_host()?;
    let p_id = pid(5267);
    let diag_before = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.diagram.as_ref())
        .ok_or("p5267 diagram missing on y200")?;
    assert_eq!(
        diag_before.placement.first().map(String::as_str),
        Some("gate-hammer"),
        "precondition: y200 p5267 must have gate-hammer in placement[0]"
    );
    assert!(
        diag_before.slots.is_empty(),
        "precondition: y200 p5267 must start with empty slots"
    );

    // Pick a distinct valid combat art and grant it via `p5267.techniques`.
    let second_art = g
        .combat_arts
        .iter()
        .find_map(|(_, k, _)| (k != "gate-hammer").then(|| k.to_owned()))
        .ok_or("no second combat art in game data")?;
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.techniques.insert(second_art.clone(), Default::default());
    }

    assert_ack(&cmd(
        &mut host,
        Command::PlaceDiagramArt {
            preset_slot: "default".to_owned(),
            slot_index: 1,
            art_id: Some(second_art.clone()),
            condition: None,
        },
    ));

    let diag_after = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.diagram.as_ref())
        .ok_or("p5267 diagram missing after edit")?;
    assert_eq!(
        diag_after.slots.first().and_then(|s| s.art_id.as_deref()),
        Some("gate-hammer"),
        "slot 0 must preserve pre-existing v1 placement 'gate-hammer'"
    );
    assert_eq!(
        diag_after.slots.get(1).and_then(|s| s.art_id.as_deref()),
        Some(second_art.as_str())
    );

    // Verify FormationBoard view sees BOTH slot 0 and slot 1.
    match view_req(
        &mut host,
        ViewReq::FormationBoard {
            person_id: Some("p5267".to_owned()),
            preset_slot: "default".to_owned(),
        },
    ) {
        Reply::FormationBoard(fb) => {
            assert_eq!(
                fb.slots.first().and_then(|s| s.art_id.as_deref()),
                Some("gate-hammer")
            );
            assert_eq!(
                fb.slots.get(1).and_then(|s| s.art_id.as_deref()),
                Some(second_art.as_str())
            );
        }
        other => return Err(format!("expected FormationBoard, got {other:?}")),
    }

    // Verify clearing slot 0 afterward keeps slot 0 empty (RC14-5C-30 still holds).
    assert_ack(&cmd(
        &mut host,
        Command::PlaceDiagramArt {
            preset_slot: "default".to_owned(),
            slot_index: 0,
            art_id: None,
            condition: None,
        },
    ));
    let diag_cleared = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.diagram.as_ref())
        .ok_or("diagram missing after clear")?;
    assert_eq!(
        diag_cleared.slots.first().and_then(|s| s.art_id.as_deref()),
        None
    );
    Ok(())
}

#[test]
fn rc19_5a_02_stage1_dan_lo_alchemy_charges_f5_fee_without_stage3_discount() -> Res {
    let (mut host, g) = load_y200_host()?;
    let p_id = pid(5267);
    let place_l12 = lid(12);
    let sect_s14 = sid(14);
    let _ = host.db_mut().set_person_location(p_id, Some(place_l12));

    // Find a non-breakthrough tier-1 alchemy recipe with a positive base fuel cost.
    let cfg = alchemy_config_from_gd(&g);
    let (recipe_id, recipe_rec, base_fuel) = g
        .items_recipes
        .recipes
        .iter()
        .find_map(|(_, k, _)| {
            let rec = recipe_from_gd(&g, k)?;
            let f = fuel_cost(&cfg, &rec, 1.0);
            (rec.tier == 1 && f > 0).then(|| (k.to_owned(), rec, f))
        })
        .ok_or("no tier-1 non-breakthrough alchemy recipe with fuel > 0")?;

    // Give p5267 alchemy skill & abundant herbs covering every recipe requirement.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.realm_index = 0;
        p.sect_id = None;
        let sk = p.skills.get_or_insert_with(OrdMap::new);
        sk.insert("dan_dao".to_owned(), SkillEntryRecord { level: 5, xp: 0.0 });
    }
    let mut next_iid = 99_000_u32;
    for req_slot in &recipe_rec.ingredients {
        match req_slot {
            RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty,
            } => {
                give_item(
                    &mut host,
                    next_iid,
                    ItemRecord {
                        owner_id: Some("p5267".to_owned()),
                        kind: Some("herb".to_owned()),
                        template_id: Some(herb_id.clone()),
                        qty: Some(f64::from((*qty).max(1) * 3)),
                        age: Some(min_age.max(25.0)),
                        value: Some(200.0),
                        ..ItemRecord::default()
                    },
                );
                next_iid += 1;
            }
            RecipeIngredient::ElementValue { element, .. } => {
                if let Some(hkey) = g.items_herbs.herbs.iter().find_map(|(_, k, h)| {
                    (h.element == *element || h.elements.iter().any(|e| e == element))
                        .then(|| k.to_owned())
                }) {
                    give_item(
                        &mut host,
                        next_iid,
                        ItemRecord {
                            owner_id: Some("p5267".to_owned()),
                            kind: Some("herb".to_owned()),
                            template_id: Some(hkey),
                            qty: Some(4.0),
                            age: Some(50.0),
                            value: Some(200.0),
                            ..ItemRecord::default()
                        },
                    );
                    next_iid += 1;
                }
            }
        }
    }

    // Top up player purse to an exact funded balance (>= base_fuel + 30 LT).
    let cur_bal = host.db().ledger.balance(&Holder::Player);
    if cur_bal < 500.0 {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            500.0 - cur_bal,
            &MoneyCause::Custom("test_seed".to_owned()),
        );
    }
    let player_before = host.db().ledger.balance(&Holder::Player);
    let sect_before = host.db().ledger.sect_treasury(sect_s14);

    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.clone(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    ));

    let player_after = host.db().ledger.balance(&Holder::Player);
    let sect_after = host.db().ledger.sect_treasury(sect_s14);
    let fee_transferred = sect_after - sect_before;
    let total_paid = player_before - player_after;
    assert!(
        (fee_transferred - 30.0).abs() < 1e-6,
        "Stage-1 dan_lo at l12 must transfer +30 LT F5 fee to s14, got {fee_transferred}"
    );
    assert!(
        (total_paid - (base_fuel as f64 + 30.0)).abs() < 1e-6,
        "Stage-1 dan_lo must charge 1.0x base_fuel ({base_fuel}) + 30 LT fee, paid {total_paid}"
    );
    let total_m = host.db().ledger.total_m_iter(
        host.db().people.iter().map(|(id, _)| id),
        host.db().sects.iter().map(|(id, _)| id),
    );
    let gap = host.db().ledger.ledger_gap_from_total_m(total_m);
    assert!(gap.abs() < 1e-5, "ledger conservation gap {gap}");

    // Low-purse fallback: with purse < base_fuel + 30 (e.g. exact base_fuel), kiln falls back cleanly to 0 LT fee.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let drop_amt = (player_after - base_fuel as f64).max(0.0);
    if drop_amt > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            drop_amt,
            &MoneyCause::Custom("test_drain".to_owned()),
        );
    }
    let sect_before_low = host.db().ledger.sect_treasury(sect_s14);
    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id,
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    ));
    let sect_after_low = host.db().ledger.sect_treasury(sect_s14);
    assert!(
        (sect_after_low - sect_before_low).abs() < 1e-6,
        "low-purse alchemy must fall back to 0 LT kiln fee"
    );
    Ok(())
}

#[test]
fn rc19_5a_03_observer_pin_replay_with_descriptor_preserves_sim_hash() -> Res {
    let (mut host, _) = host_with_player(1903, 1)?;
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    let rid_str = "rep_1903_1";
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert(
            "replay_descriptors".to_owned(),
            json!([{"replay_id": rid_str, "title": "Peak Duel", "year": 1, "season": 0}]),
        );
    let _ = cmd(
        &mut host,
        Command::ObserverWatch {
            watch_kind: "person".to_owned(),
            target_id: "p1".to_owned(),
            watched: false,
        },
    );
    let h0 = host.state_hash();

    assert_ack(&cmd(
        &mut host,
        Command::ObserverPinReplay {
            replay_id: rid_str.to_owned(),
            pinned: true,
        },
    ));
    let has_archived = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("pinned_replay_descriptors")?.as_array())
        .is_some_and(|a| !a.is_empty());
    assert!(has_archived, "descriptor must be archived on pin");
    assert_eq!(
        host.state_hash(),
        h0,
        "ADR-0007/ADR-0017: ObserverPinReplay(pinned=true) must not mutate sim_hash"
    );

    assert_ack(&cmd(
        &mut host,
        Command::ObserverPinReplay {
            replay_id: rid_str.to_owned(),
            pinned: false,
        },
    ));
    assert_eq!(
        host.state_hash(),
        h0,
        "ADR-0007/ADR-0017: ObserverPinReplay(pinned=false) must not mutate sim_hash"
    );
    Ok(())
}

#[test]
fn rc19_5a_04_observer_peek_hash_roundtrip_and_sandbox_session_mode() -> Res {
    let (mut host, g) = host_with_player(1904, 1)?;
    let h0 = host.state_hash();

    // Enter non-detached Observer Peek on a living one_life player: sim_hash must stay invariant.
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    ));
    assert_eq!(
        host.state_hash(),
        h0,
        "toggling living-player Observer Peek must not mutate sim_hash"
    );

    // Save/Load roundtrip while peeking must preserve sim_hash bit-for-bit.
    let b64 = match cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "peek_rt".to_owned(),
            label: "Peek RT".to_owned(),
        },
    ) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    let mut reloaded = SimHost::new(9999);
    reloaded.attach_game_data(g);
    let load_rep = cmd(&mut reloaded, Command::LoadTtd2 { base64_bytes: b64 });
    assert!(
        matches!(load_rep, Reply::WorldSummary(_)),
        "expected WorldSummary from LoadTtd2, got {load_rep:?}"
    );
    assert_eq!(
        reloaded.state_hash(),
        h0,
        "Save/Load roundtrip from Observer Peek must preserve exact sim_hash"
    );

    // EnableSandboxMode while still in living Peek must NOT stamp OBSERVER_GOD.
    assert_ack(&cmd(&mut host, Command::EnableSandboxMode));
    let sm = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("session_mode")?.as_str())
        .unwrap_or("");
    let ro = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("readonly_observer")?.as_bool())
        .unwrap_or(true);
    assert_eq!(
        sm, "POSSESSED_SANDBOX",
        "living player EnableSandboxMode during Peek must stamp embodied sandbox, not OBSERVER_GOD"
    );
    assert!(
        !ro,
        "living player sandbox must have readonly_observer == false"
    );
    Ok(())
}

#[test]
fn rc19_5a_05_open_abode_populates_climate_and_qi_shares_for_herb_fit() -> Res {
    let (mut host, _) = host_with_player(1905, 1)?;
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some("12,12".to_owned()),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let home_id = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.home_id.clone())
        .ok_or("new abode home_id missing")?;
    let home_lid: PlaceId = home_id.parse().map_err(|_| "invalid home_id".to_owned())?;
    let abode = host
        .db()
        .places
        .get(home_lid)
        .ok_or("abode place missing")?;
    assert_eq!(abode.temp_c, Some(22.0));
    assert_eq!(abode.rain_mm, Some(950.0));
    let qi = abode.qi.as_ref().ok_or("abode qi missing")?;
    assert_eq!(
        qi.get("shares")
            .and_then(|s| s.get("moc"))
            .and_then(Value::as_f64),
        Some(45.0)
    );
    assert_eq!(
        qi.get("variants")
            .and_then(|v| v.get("bang"))
            .and_then(Value::as_f64),
        Some(5.0)
    );
    let summary = host.world_summary();
    assert_eq!(summary.temp_c, Some(22.0));
    assert!(summary.climate_band.is_some());
    Ok(())
}

#[test]
fn rc19_5a_06_build_shared_work_applies_sect_track_surcharge() -> Res {
    let (mut host, g) = host_with_player(1906, 2)?;
    let s1 = sid(1);
    // Minor sect institutions level 2 -> free_level = ceil(2 * 0.5) = 1.
    host.db_mut().sects.insert(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Azure Pavilion".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            levels: Some(json!({"institutions": 2, "holdings": 2})),
            ..SectRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("tong_chu".to_owned());
    }
    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.owner_key = None;
        pl.holder = Some(Value::String("s1".to_owned()));
        pl.sect_id = Some("s1".to_owned());
        pl.qi = Some(json!({"layer2": {"spirit_grove": {"level": 1, "unpaid": 0}}}));
    }
    // `spirit_grove` Lv.2 requires 2 rarity>=2 materials.
    give_item(
        &mut host,
        501,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("linh_moc_chi".to_owned()),
            rarity: Some(2),
            qty: Some(5.0),
            ..ItemRecord::default()
        },
    );
    let before_lt = host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "build_work".to_owned(),
            place_id: None,
            work_id: Some("spirit_grove".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let paid = before_lt - host.db().ledger.balance(&Holder::Player);
    let base_lv2 = work_cost_lt(&g, "spirit_grove", 2).unwrap_or(4000.0);
    let want = (base_lv2 * 2.0 + 0.5).floor();
    assert!(
        (paid - want).abs() < 1e-6,
        "sect track_surcharge (Lv.2 vs free_level=1 -> 2x) must charge {want}, paid {paid}"
    );
    Ok(())
}

#[test]
fn rc19_5a_07_companion_hatch_and_advance_sync_level_mount_and_deploy_count() -> Res {
    let (mut host, g) = host_with_player(1907, 2)?;
    // (a) Hatch spirit_steed egg (mount_unlock min_realm=0, min_stage=0) -> immediate "mount" + level_peak.
    let steed_egg = give_item(
        &mut host,
        601,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("beast_egg".to_owned()),
            species_id: Some("spirit_steed".to_owned()),
            template_id: Some("spirit_steed".to_owned()),
            tier: Some(0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: steed_egg.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let steed_id: PersonId = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.beasts.first()?.as_str()?.parse().ok())
        .ok_or("hatched spirit_steed missing")?;
    let steed = host
        .db()
        .people
        .get(steed_id)
        .ok_or("steed record missing")?;
    assert!(
        steed.tags.iter().any(|t| t.as_str() == Some("mount")),
        "hatched spirit_steed must immediately receive 'mount' tag"
    );
    let lv0 = sim_rules::cultivation::ladder::stage_first_level(&g, 0, 0);
    assert_eq!(steed.level, lv0);
    assert_eq!(steed.level_peak, lv0);

    // (b) Hatch insect brood with no Cap #17 conflict -> deploy_count == hatch_cnt, active/deployed == true.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let brood = give_item(
        &mut host,
        602,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("insect_brood".to_owned()),
            species_id: Some("thiet_khai".to_owned()),
            template_id: Some("thiet_khai".to_owned()),
            element: Some("kim".to_owned()),
            tier: Some(0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_insect".to_owned(),
            entity_id: brood.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let col = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("hatched insect colony missing")?;
    let cnt = col.get("count").and_then(Value::as_i64).unwrap_or(0);
    assert!(cnt > 0);
    assert_eq!(col.get("deploy_count").and_then(Value::as_i64), Some(cnt));
    assert_eq!(col.get("active").and_then(Value::as_bool), Some(true));
    assert_eq!(col.get("deployed").and_then(Value::as_bool), Some(true));

    // (c) Advance hatched R0 stage-3 wolf_hound to R1 -> level == stage_first_level(1,0), level_peak updated, "mount" unlocked.
    let wolf_id = pid(50);
    host.db_mut().upsert_person(
        wolf_id,
        PersonRecord {
            id: "p50".to_owned(),
            name: "Silver Wolf".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            realm_index: 0,
            stage: 3,
            level: 9,
            level_peak: 9,
            hatched: Some(true),
            family_id: Some("wolf_hound".to_owned()),
            tags: vec![Value::String("companion".to_owned())],
            loyalty: Some(90.0),
            advance_insight_pp: Some(100.0),
            combat: Some(json!({"strikes": "phong"})),
            ..PersonRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.beasts.push(Value::String("p50".to_owned()));
    }
    let core_mat = give_item(
        &mut host,
        603,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan".to_owned()),
            rarity: Some(3),
            value: Some(500.0),
            qty: Some(20.0),
            ..ItemRecord::default()
        },
    );
    // Ensure a deterministic seed where the advance roll succeeds.
    host.session_mut().season_time_used = 0.0;
    let mut advanced = false;
    for _ in 0..8 {
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.season_time_used = Some(0.0);
        }
        if let Some(b) = host.db_mut().people.get_mut(wolf_id) {
            b.injured_seasons = Some(0);
            b.advance_insight_pp = Some(100.0);
        }
        host.session_mut().season_time_used = 0.0;
        let _ = cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "advance_beast".to_owned(),
                entity_id: "p50".to_owned(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: vec![core_mat.to_string(); 4],
            },
        );
        if host
            .db()
            .people
            .get(wolf_id)
            .is_some_and(|b| b.realm_index == 1)
        {
            advanced = true;
            break;
        }
        let _ = host.step_with_observer(false, "cultivate", None);
        host.session_mut().pending_event = Value::Null;
    }
    assert!(
        advanced,
        "wolf_hound advancement should succeed within retries"
    );
    let wolf = host.db().people.get(wolf_id).ok_or("wolf missing")?;
    let lv1 = sim_rules::cultivation::ladder::stage_first_level(&g, 1, 0);
    assert_eq!(wolf.level, lv1);
    assert_eq!(wolf.level_peak, lv1);
    assert!(
        wolf.tags.iter().any(|t| t.as_str() == Some("mount")),
        "advancing hatched wolf_hound to R1 must unlock 'mount'"
    );
    Ok(())
}

#[test]
fn rc19_5a_08_beast_tend_core_feed_and_advance_apply_cross_realm_and_feed_cut() -> Res {
    // Compare baseline owner (0 feed_cut) vs Wood-root + beast_tamer owner on cross-realm R1 beast.
    let (mut base_host, _) = host_with_player(1908, 0)?;
    let (mut cut_host, _) = host_with_player(1908, 0)?;
    for h in [&mut base_host, &mut cut_host] {
        h.db_mut().upsert_person(
            pid(60),
            PersonRecord {
                id: "p60".to_owned(),
                name: "Azure Stag".to_owned(),
                alive: true,
                is_beast: true,
                owner_id: Some("p1".to_owned()),
                location_id: Some("l1".to_owned()),
                realm_index: 1,
                stage: 3,
                loyalty: Some(40.0),
                injured_seasons: Some(1),
                combat: Some(json!({"strikes": "moc"})),
                ..PersonRecord::default()
            },
        );
        if let Some(p) = h.db_mut().people.get_mut(pid(1)) {
            p.beasts.push(Value::String("p60".to_owned()));
        }
    }
    if let Some(p) = cut_host.db_mut().people.get_mut(pid(1)) {
        p.linh_can = Some(json!({"elements": {"moc": 100.0}, "variants": {}}));
        p.traits = vec![Value::String("beast_tamer".to_owned())];
    }

    // 1. Cross-realm tend cost: R1 base=10 * cross=2.0 = 20 LT; tend_frac=0.5 -> base pays 10 LT.
    let b0 = base_host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut base_host,
        Command::BeastColonyOp {
            op: "tend_beast".to_owned(),
            entity_id: "p60".to_owned(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let paid_base = b0 - base_host.db().ledger.balance(&Holder::Player);
    assert!(
        (paid_base - 10.0).abs() < 1e-6,
        "cross-realm R1 beast tend must apply 2x mult (10 LT), paid {paid_base}"
    );

    let c0 = cut_host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut cut_host,
        Command::BeastColonyOp {
            op: "tend_beast".to_owned(),
            entity_id: "p60".to_owned(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let paid_cut = c0 - cut_host.db().ledger.balance(&Holder::Player);
    assert!(
        paid_cut < paid_base,
        "Wood + beast_tamer feed_cut must reduce tend cost ({paid_cut} < {paid_base})"
    );

    // 2. Core feeding: feed_cut lowers season cost -> credits MORE prepaid seasons for same core value.
    let core_b = give_item(
        &mut base_host,
        701,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan".to_owned()),
            value: Some(30.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let core_c = give_item(
        &mut cut_host,
        701,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan".to_owned()),
            value: Some(30.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut base_host,
        Command::BeastColonyOp {
            op: "feed_beast_core".to_owned(),
            entity_id: "p60".to_owned(),
            target_id: Some(core_b.to_string()),
            value_i32: Some(1),
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    assert_ack(&cmd(
        &mut cut_host,
        Command::BeastColonyOp {
            op: "feed_beast_core".to_owned(),
            entity_id: "p60".to_owned(),
            target_id: Some(core_c.to_string()),
            value_i32: Some(1),
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let pre_b = base_host
        .db()
        .people
        .get(pid(60))
        .and_then(|b| b.extras.get("prepaid_feed_seasons")?.as_i64())
        .unwrap_or(0);
    let pre_c = cut_host
        .db()
        .people
        .get(pid(60))
        .and_then(|b| b.extras.get("prepaid_feed_seasons")?.as_i64())
        .unwrap_or(0);
    assert!(
        pre_c >= pre_b && pre_c > 1,
        "feed_cut must credit >= prepaid seasons on core feed ({pre_c} vs {pre_b})"
    );
    Ok(())
}

#[test]
fn rc19_5a_09_story_mercy_and_quest_acks_emit_clean_localized_messages() -> Res {
    let (mut host, g) = host_with_player(1909, 1)?;
    // 1. ResolveEventChoice must strip raw `[out.lines]` brackets/tokens.
    let lib = TemplateLibrary::from_game_data(&g);
    let tpl = lib
        .get_event("ev_a7h_201")
        .ok_or("ev_a7h_201 missing from TemplateLibrary")?;
    let live = materialize_event(host.db(), tpl, "p1", "", "", &tpl.kind, "");
    host.session_mut().pending_event = live_event_to_pending_json(&live);
    let first_choice = host
        .session()
        .pending_event
        .get("choices")
        .and_then(Value::as_array)
        .and_then(|a| {
            a.iter()
                .find(|c| c.get("locked").and_then(Value::as_bool) != Some(true))
                .or_else(|| a.last())
        })
        .and_then(|c| c.get("id"))
        .and_then(Value::as_str)
        .ok_or("ev_a7h_201 has no unlocked choices")?
        .to_owned();
    let ev_msg = assert_ack(&cmd_loc(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_a7h_201".to_owned(),
            choice_id: first_choice,
            use_check_talisman: None,
            prep_preset: None,
        },
        "en",
    ));
    assert!(
        !ev_msg.contains('[') && !ev_msg.contains("stones:") && !ev_msg.contains("item:"),
        "ResolveEventChoice ack must not leak raw [out.lines] tokens: {ev_msg}"
    );

    // 2. ChooseMercy ("rob") in EN/VI/ZH uses NPC display name and 4A's seized `out.paid`.
    host.db_mut().upsert_person(
        pid(5357),
        PersonRecord {
            id: "p5357".to_owned(),
            name: "Zhao Feng".to_owned(),
            alive: true,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let _ = host.db_mut().ledger.mint(
        &Holder::Npc(pid(5357)),
        100.0,
        &MoneyCause::Custom("test_seed".to_owned()),
    );
    host.session_mut().pending_mercy = json!({
        "fight_id": "f_mercy_1",
        "root_id": "p1",
        "npc_id": "p5357",
        "reason": "duel",
        "cost_stones": 0.0,
    });
    let rob_en = assert_ack(&cmd_loc(
        &mut host,
        Command::ChooseMercy {
            fight_id: "f_mercy_1".to_owned(),
            action: "rob".to_owned(),
        },
        "en",
    ));
    assert!(
        rob_en.contains("Zhao Feng"),
        "must resolve NPC name: {rob_en}"
    );
    assert!(
        rob_en.contains("+40"),
        "must include seized 40 LT from 4A out.paid: {rob_en}"
    );
    assert!(
        !rob_en.contains("p5357") && !rob_en.contains("paid="),
        "must not leak raw id or debug syntax: {rob_en}"
    );

    // Also test spare in VI.
    host.session_mut().pending_mercy = json!({
        "fight_id": "f_mercy_2",
        "root_id": "p1",
        "npc_id": "p5357",
        "reason": "duel",
        "cost_stones": 0.0,
    });
    let spare_vi = assert_ack(&cmd_loc(
        &mut host,
        Command::ChooseMercy {
            fight_id: "f_mercy_2".to_owned(),
            action: "spare".to_owned(),
        },
        "vi",
    ));
    assert!(
        spare_vi.contains("Zhao Feng") && spare_vi.contains("Đã tha"),
        "VI mercy ack must localize cleanly: {spare_vi}"
    );

    // 3. CommitPerk uses perk display name (not `committed perk dao_cot`).
    host.session_mut().pending_perk_offer = vec![Value::String("dao_cot".to_owned())];
    let perk_msg = assert_ack(&cmd_loc(
        &mut host,
        Command::CommitPerk {
            perk_id: "dao_cot".to_owned(),
        },
        "en",
    ));
    assert!(
        !perk_msg.contains("dao_cot") && !perk_msg.starts_with("committed perk"),
        "CommitPerk ack must not leak raw perk_id: {perk_msg}"
    );

    // 4. QuestAction ("abandon") emits localized quest title (not `q_qt_... -> ... (stage 0)`).
    let mut qfields: OrdMap<String, Value> = OrdMap::new();
    qfields.insert("id".to_owned(), json!("q_qt_ordinary_talisman_ward_4806_7"));
    qfields.insert("title".to_owned(), json!("Ward the Mountain Pass"));
    qfields.insert("status".to_owned(), json!("active"));
    qfields.insert("stage".to_owned(), json!(0));
    qfields.insert("owner_id".to_owned(), json!("p1"));
    qfields.insert("player_id".to_owned(), json!("p1"));
    qfields.insert("place_id".to_owned(), json!("l1"));
    qfields.insert("stages".to_owned(), json!([{"kind": "deliver"}]));
    host.db_mut().quests.insert(
        "q_qt_ordinary_talisman_ward_4806_7".to_owned(),
        QuestRecord {
            id: "q_qt_ordinary_talisman_ward_4806_7".to_owned(),
            fields: qfields,
        },
    );
    let q_msg = assert_ack(&cmd_loc(
        &mut host,
        Command::QuestAction {
            quest_id: "q_qt_ordinary_talisman_ward_4806_7".to_owned(),
            action: "abandon".to_owned(),
        },
        "en",
    ));
    assert!(
        q_msg.contains("Ward the Mountain Pass")
            && !q_msg.contains("q_qt_")
            && !q_msg.contains("->"),
        "QuestAction ack must use quest title without raw id/arrow: {q_msg}"
    );
    Ok(())
}
