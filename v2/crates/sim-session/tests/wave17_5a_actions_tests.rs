//! Wave 17 Sub-Lane `5A-actions` regression tests (`RC17-5A-01..10`):
//! - `RC17-5A-01` (`P0`, `IC-W17-M2-02`): Event `ascend_upper_realm` routes through 4-wave Ascension Tribulation.
//! - `RC17-5A-02` (`P1`, `IC-W17-M1-01`): Y200 bounty towns pay LT via regional market & remote sect members do local bounties.
//! - `RC17-5A-03` (`P1`, `[REGRESSION]`): Live 1v1 duels consume armed fight-prep talismans; friendly spars exempt slotted talismans & Phù Bảo.
//! - `RC17-5A-04` (`P1`, `[REGRESSION]`, `IC-W17-M3-INT-01`): `observer_pin_replay` accepts & archives `replay_descriptors` across eviction and TTD2 reload.
//! - `RC17-5A-05` (`P1`, `[REGRESSION]`, `IC-W17-M3-01`): Normal multi-offer Way glimpses omit `"way_id"` and allow 1-time reroll; fixed single-way grants stamp `"fixed_offer": true`.
//! - `RC17-5A-06` (`P1`, `IC-W17-M2-05`): Story stage transitions stamp `stage_entered_season` and terminal `"end": "done"` stages close automatically.
//! - `RC17-5A-07` (`P1`, `IC-W17-M2-06`): `seal_phu_bao`, `formation_build`, and `raise_diagram` advance active `"craft"` quests.
//! - `RC17-5A-08` (`P1`, `IC-W17-M1-01`): Defense-in-depth `Some("")` guards on Great Projects, abode rent, and shadow-lot maker attribution.
//! - `RC17-5A-09` (`P2`, `[REGRESSION]`): Multi-season permanent abode works (Layer 1 & Layer 2) charge all `N` full seasons.
//! - `RC17-5A-10` (`P2`, `IC-W17-M2-09`): Great Project `"refine"` verb opens `MODE_REFINEMENT` funding orders.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireError, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    AssetSource, DataVal, EventStoryRecord, FsAssetSource, GameData, GreatProjectRecord,
    ItemRecord, MarketRecord, PersonDiagramRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    QuestRecord, RegionRecord, SectRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, MoneyCause};
use sim_story::events::stories::{TemplateLibrary, materialize_event};
use sim_story::events::{EventChoice, EventEffect, LiveEvent, live_event_to_pending_json};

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

fn code_of(reply: &Reply) -> &str {
    match reply {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    }
}

#[track_caller]
fn assert_ack(reply: &Reply) {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
}

#[track_caller]
fn assert_err(reply: &Reply, want: &str) {
    assert_eq!(
        code_of(reply),
        want,
        "expected Error({want}), got {reply:?}"
    );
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
fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or(SectId::new(NonZeroU32::MIN))
}
fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or(RegionId::new(NonZeroU32::MIN))
}
fn prid(n: u32) -> ProvinceId {
    ProvinceId::from_raw(n).unwrap_or(ProvinceId::new(NonZeroU32::MIN))
}

fn abs_season(host: &SimHost) -> i64 {
    i64::from(host.year()) * 4 + i64::from(host.season())
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let reg: RegionRecord = serde_json::from_value(json!({
        "id": "r1", "name": "Central Vale", "holder": "s1", "places": ["l1", "l2"]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().regions.insert(rid(1), reg);
    let prov: ProvinceRecord = serde_json::from_value(json!({
        "id": "v1", "region_id": "r1", "kind": "settlement", "seat_kind": "city",
        "seat_place": "l2", "population": 20000.0, "places": ["l1", "l2"]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().provinces.insert(prid(1), prov);
    let sect: SectRecord = serde_json::from_value(json!({
        "id": "s1", "key": "jade_sect", "name": "Jade Sect", "status": "active",
        "hq_place_id": "l2"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_sect(sid(1), sect);
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("region_id".to_owned(), Value::String("r1".to_owned()));
    mk_fields.insert("regions".to_owned(), json!(["r1"]));
    host.db_mut().markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk_fields,
        },
    );
    let _ = host.db_mut().ledger.mint(
        &Holder::Pool(MarketKey("s1".to_owned())),
        50_000.0,
        &MoneyCause::Custom("init_pool".into()),
    );
    let _ = host.db_mut().ledger.mint(
        &Holder::Sect(sid(1)),
        50_000.0,
        &MoneyCause::Custom("init_sect".into()),
    );
    let pl1: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "region_id": "r1", "province_id": "v1",
        "density": 2.0, "tile": [50, 50], "owner_key": "p1",
        "qi": {
            "land_density": 2.0,
            "shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
            "abode": {"owner": "p1", "grade": 2, "state": "open", "dormant": []}
        }
    }))
    .map_err(|e| e.to_string())?;
    let pl2: PlaceRecord = serde_json::from_value(json!({
        "id": "l2", "name": "Jade City", "kind": "city", "region_id": "r1", "province_id": "v1",
        "density": 1.8, "tile": [52, 50], "bounties": true, "market": true,
        "qi": {"land_density": 1.8, "settled": true}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl1);
    host.db_mut().upsert_place(lid(2), pl2);
    for (n, name) in [(1, "Test Cultivator"), (2, "Rival Cultivator")] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
            "tu_vi": 10.0, "vitality": 1.0, "birth_mode": "thien_dinh",
            "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
            "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0, "kim": 50.0, "thuy": 55.0}},
            "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0,
                          "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(n), rec);
    }
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 100_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().tribulation_enabled = true;
    Ok((host, g))
}

#[test]
fn rc17_5a_01_ascend_upper_realm_event_launches_4_wave_tribulation() -> Res {
    let (mut host, g) = host_with_player(1701, 4)?;
    let lib = TemplateLibrary::from_game_data(&g);
    let tpl = lib
        .get_event("ev_hook_pinnacle_hoa_than_110")
        .ok_or("missing ev_hook_pinnacle_hoa_than_110 template")?;
    let asc_choice_idx = tpl
        .choices
        .iter()
        .position(|c| {
            c.on_success
                .effects
                .iter()
                .chain(c.always.iter())
                .any(|e| matches!(e, EventEffect::Custom { effect_type, .. } if effect_type == "ascend_upper_realm"))
        })
        .ok_or("missing ascend_upper_realm choice on ev_hook_pinnacle_hoa_than_110")?;
    assert_eq!(
        asc_choice_idx, 3,
        "expected choice 3 to be ascension choice"
    );

    // Part A: Under-leveled player triggers attempt_ascension error -> pending_event restored!
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.level = 100;
        p.level_peak = 100;
    }
    let live_err = materialize_event(host.db(), tpl, "p1", "", "", "hook", "");
    let choice_id = live_err.choices[asc_choice_idx].id.clone();
    host.session_mut().pending_event = live_event_to_pending_json(&live_err);
    assert_err(
        &cmd(
            &mut host,
            Command::ResolveEventChoice {
                event_id: "ev_hook_pinnacle_hoa_than_110".to_owned(),
                choice_id: choice_id.clone(),
                use_check_talisman: None,
                prep_preset: None,
            },
        ),
        "not_ready_for_ascension",
    );
    assert!(
        !host.session().life_over,
        "failed attempt_ascension must not end player life"
    );
    assert!(
        !host.session().pending_event.is_null(),
        "failed attempt_ascension must restore pending_event"
    );

    // Part B: Realm-4 Lv.110 with weak combat loadout and tribulation_enabled == true ->
    // MUST execute 4-wave Ascension Tribulation (`hoa_than_to_ascension`) instead of instant win.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 4;
        p.level = 110;
        p.level_peak = 110;
        p.vitality = 0.25;
        p.techniques.clear();
        p.main_tech = None;
    }
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_hook_pinnacle_hoa_than_110".to_owned(),
            choice_id: choice_id.clone(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    let p_after = host.db().people.get(pid(1)).ok_or("missing p1")?;
    let trib_res = p_after.extras.get("last_tribulation_result").ok_or(
        "ascend_upper_realm must run 4-wave tribulation and record last_tribulation_result",
    )?;
    assert_eq!(
        trib_res.get("step_id").and_then(Value::as_str),
        Some("hoa_than_to_ascension")
    );
    assert_eq!(trib_res.get("wave_count").and_then(Value::as_i64), Some(4));
    assert!(host.session().life_over);
    if trib_res.get("survived").and_then(Value::as_bool) == Some(false) {
        assert!(
            p_after
                .player_milestones
                .as_ref()
                .and_then(|m| m.get("player_tribulation_failed"))
                .and_then(Value::as_bool)
                == Some(true)
                || p_after
                    .death_cause
                    .as_deref()
                    .is_some_and(|c| c.contains("Thiên Kiếp")),
            "lethal failure must record tribulation failure, not instant ascension"
        );
        assert_ne!(
            p_after
                .player_milestones
                .as_ref()
                .and_then(|m| m.get("player_ascended"))
                .and_then(Value::as_bool),
            Some(true),
            "failed tribulation must NOT grant player_ascended"
        );
    }

    // Part C: With tribulation_enabled == false, direct ascension still succeeds cleanly.
    let (mut host_off, _) = host_with_player(1702, 4)?;
    host_off.session_mut().tribulation_enabled = false;
    if let Some(p) = host_off.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 4;
        p.level = 110;
        p.level_peak = 110;
    }
    let live_off = materialize_event(host_off.db(), tpl, "p1", "", "", "hook", "");
    host_off.session_mut().pending_event = live_event_to_pending_json(&live_off);
    assert_ack(&cmd(
        &mut host_off,
        Command::ResolveEventChoice {
            event_id: "ev_hook_pinnacle_hoa_than_110".to_owned(),
            choice_id,
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    assert!(host_off.session().life_over);
    let p_off = host_off.db().people.get(pid(1)).ok_or("missing p1 off")?;
    assert_eq!(
        p_off
            .player_milestones
            .as_ref()
            .and_then(|m| m.get("player_ascended"))
            .and_then(Value::as_bool),
        Some(true)
    );
    Ok(())
}

#[test]
fn rc17_5a_02_y200_bounty_towns_pay_lt_and_remote_sect_member_does_bounty() -> Res {
    let g = gd()?;
    let fixture_dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw_bytes = FsAssetSource::new(fixture_dir, None)
        .read_bytes("y200_prestate.json")
        .map_err(|e| format!("failed reading y200_prestate.json: {e}"))?;
    let raw_json = String::from_utf8(raw_bytes)
        .map_err(|e| format!("invalid utf8 in y200_prestate.json: {e}"))?;
    let mut host = SimHost::new(1702);
    host.attach_game_data(g);
    let imp = cmd(&mut host, Command::ImportGodotJson { json: raw_json });
    assert!(
        !matches!(imp, Reply::Error { .. }),
        "expected Y200 import success, got {imp:?}"
    );
    // Clear any pending modal on import so TurnVerb::Mission can run.
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    host.session_mut().pending_tribulation_reward = Value::Null;

    let player_pid = host
        .session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("invalid player_id: {e}"))?;
    // Pick a real Y200 bounty town whose region has a funded regional market pool.
    let (bounty_lid, bounty_mk_key) = host
        .db()
        .places
        .iter()
        .find_map(|(pl_id, pl)| {
            if pl.bounties != Some(true) {
                return None;
            }
            let rid_s = pl.region_id.as_deref().filter(|s| !s.is_empty())?;
            let mk_id = sim_world::economy::market_of_region(host.db(), rid_s);
            let mk_slug = mk_id.strip_prefix("mk:")?;
            let bal = host
                .db()
                .ledger
                .balance(&Holder::Pool(MarketKey(mk_slug.to_owned())));
            (bal > 500.0).then_some((pl_id, MarketKey(mk_slug.to_owned())))
        })
        .ok_or("no funded Y200 bounty town found")?;

    // Explicitly stamp unnormalized `sect_id: Some("")` to verify defense-in-depth too!
    if let Some(pl) = host.db_mut().places.get_mut(bounty_lid) {
        pl.sect_id = Some(String::new());
    }
    let _ = host.db_mut().set_person_sect(player_pid, None);
    let _ = host
        .db_mut()
        .set_person_location(player_pid, Some(bounty_lid));
    if let Some(p) = host.db_mut().people.get_mut(player_pid) {
        p.season_time_used = Some(0.0);
        p.extras.shift_remove("mission_year");
        p.extras.shift_remove("mission_count_year");
    }
    host.session_mut().season_time_used = 0.0;

    let p_before = host.db().ledger.balance(&Holder::Player);
    let rep = cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    );
    assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
    let p_after = host.db().ledger.balance(&Holder::Player);
    assert!(
        p_after > p_before,
        "Y200 bounty town must pay positive LT to player (before={p_before}, after={p_after})"
    );

    // Part B: Join an active sect whose HQ is NOT this bounty town, stand at the remote bounty
    // town (`!at_sect_site && has_bounty`), and verify sect treasury is NOT drained by a mission
    // while the player receives local bounty pay from the regional market pool.
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    host.session_mut().pending_tribulation_reward = Value::Null;

    let bounty_loc_s = bounty_lid.to_string();
    let remote_sect = host
        .db()
        .sects
        .iter()
        .find_map(|(s_id, s)| {
            (s.status.as_deref() == Some("active")
                && s.hq_place_id.as_deref() != Some(bounty_loc_s.as_str())
                && !sim_world::sects::members::is_at_sect_seat_or_hall(
                    host.db(),
                    s_id,
                    &bounty_loc_s,
                ))
            .then_some(s_id)
        })
        .ok_or("no remote active sect found in Y200 fixture")?;
    let _ = host.db_mut().set_person_sect(player_pid, Some(remote_sect));
    let _ = host
        .db_mut()
        .set_person_location(player_pid, Some(bounty_lid));
    if let Some(p) = host.db_mut().people.get_mut(player_pid) {
        p.sect_rank = Some("ngoai_mon".to_owned());
        p.season_time_used = Some(0.0);
        p.extras.shift_remove("mission_year");
        p.extras.shift_remove("mission_count_year");
    }
    host.session_mut().season_time_used = 0.0;
    // Record player's sect standing & pool/player balances before remote bounty work.
    let st_key = sim_world::sects::members::standing_key(remote_sect, player_pid);
    let contrib_before = host
        .db()
        .standing
        .get(&st_key)
        .map_or(0.0, |st| st.contribution);
    let p_bal_before2 = host.db().ledger.balance(&Holder::Player);
    let _pool_before = host
        .db()
        .ledger
        .balance(&Holder::Pool(bounty_mk_key.clone()));

    let rep2 = cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    );
    assert!(matches!(rep2, Reply::SeasonReport { .. }), "got {rep2:?}");
    let contrib_after = host
        .db()
        .standing
        .get(&st_key)
        .map_or(0.0, |st| st.contribution);
    assert!(
        (contrib_after - contrib_before).abs() < 1e-6,
        "remote sect member at bounty town must run local bounty, not sect mission (contrib {contrib_before} -> {contrib_after})"
    );
    assert!(
        host.db().ledger.balance(&Holder::Player) > p_bal_before2,
        "remote sect member at bounty town must receive positive local bounty payout"
    );
    Ok(())
}

#[test]
fn rc17_5a_03_live_duel_consumes_prep_talismans_and_spar_preserves_slotted() -> Res {
    let (mut host, g) = host_with_player(1703, 2)?;
    let off_prep_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields.get("category").and_then(DataVal::as_str) == Some("fight_prep")
                && t.fields.get("use").and_then(DataVal::as_str) == Some("prep_offense")
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no prep_offense talisman in GameData")?;
    let combat_tal_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields.get("category").and_then(DataVal::as_str) == Some("slotted_combat")
                && t.fields
                    .get("art_spec")
                    .and_then(|a| a.get("c_art"))
                    .and_then(DataVal::as_f64)
                    .is_some_and(|c| c > 0.0)
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no slotted_combat attack talisman in GameData")?;
    let attack_art_id = g
        .combat_arts
        .iter()
        .find(|(_, _, a)| {
            a.fields
                .get("c_art")
                .and_then(DataVal::as_f64)
                .is_some_and(|c| c > 0.0)
        })
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "answering-cut".to_owned());

    // Part A: Arm 1 offense fight-prep talisman in `foreseen` and run a live provoked duel.
    let prep_item: ItemRecord = serde_json::from_value(json!({
        "id": "i70", "kind": "talisman", "template_id": off_prep_tpl,
        "owner_id": "p1", "tier": 1, "qty": 1.0, "value": 50.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(70), prep_item);
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::SetFightPrep {
            preset_slot: "foreseen".to_owned(),
            offense_talisman: Some("i70".to_owned()),
            defense_talisman: None,
        },
    ));
    assert_eq!(
        host.db().people.get(pid(1)).and_then(|p| p
            .diagram_preset_foreseen
            .as_ref()?
            .offense_talisman
            .as_deref()),
        Some("i70")
    );
    host.db_mut().event_store.flags.insert(
        "flag:p1|open_provoke_p2".to_owned(),
        sim_data::EventFlagRecord {
            id: "flag:p1|open_provoke_p2".to_owned(),
            kind: "flag".to_owned(),
            scope_id: "p1".to_owned(),
            name: "open_provoke_p2".to_owned(),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..sim_data::EventFlagRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "greet".to_owned(),
            note: None,
        },
    ));
    assert!(
        host.db().items.get(iid(70)).is_none(),
        "live provoked duel must consume the armed fight-prep talisman"
    );
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p
                .diagram_preset_foreseen
                .as_ref()?
                .offense_talisman
                .as_ref())
            .is_none(),
        "exhausted fight-prep preset slot must be cleared after consumption"
    );

    // Part B: Friendly spar must NEVER burn slotted combat talismans, Phù Bảo charges, or prep talismans!
    let (mut host2, _) = host_with_player(1704, 2)?;
    let combat_tal: ItemRecord = serde_json::from_value(json!({
        "id": "i71", "kind": "talisman", "template_id": combat_tal_tpl,
        "owner_id": "p1", "tier": 1, "qty": 3.0, "value": 80.0
    }))
    .map_err(|e| e.to_string())?;
    let phu_bao: ItemRecord = serde_json::from_value(json!({
        "id": "i72", "kind": "talisman", "template_id": "phu_bao", "is_phu_bao": true,
        "owner_id": "p1", "tier": 2, "qty": 1.0, "charges": 1.0, "max_charges": 1.0,
        "default_guard": "always", "sealed_art_id": attack_art_id, "value": 400.0
    }))
    .map_err(|e| e.to_string())?;
    let prep_spar: ItemRecord = serde_json::from_value(json!({
        "id": "i73", "kind": "talisman", "template_id": off_prep_tpl,
        "owner_id": "p1", "tier": 1, "qty": 1.0, "value": 50.0
    }))
    .map_err(|e| e.to_string())?;
    host2.db_mut().upsert_item(iid(71), combat_tal);
    host2.db_mut().upsert_item(iid(72), phu_bao);
    host2.db_mut().upsert_item(iid(73), prep_spar);
    if let Some(p) = host2.db_mut().people.get_mut(pid(1)) {
        p.slotted_talismans = Some(json!([{
            "slot": 0, "item_id": "i71", "template_id": combat_tal_tpl, "tier": 1, "guard": "always"
        }]));
        p.slotted_phu_bao = Some(json!({"item_id": "i72", "guard": "always"}));
        p.diagram_preset_foreseen = Some(PersonDiagramRecord {
            id: "tam_tai".to_owned(),
            diagram_id: Some("tam_tai".to_owned()),
            level: 1,
            lay: false,
            offense_talisman: Some("i73".to_owned()),
            ..PersonDiagramRecord::default()
        });
    }
    if let Some(p2) = host2.db_mut().people.get_mut(pid(2)) {
        p2.attitude = Some(json!(40));
    }
    host2.db_mut().rebuild_indices();

    assert_ack(&cmd(
        &mut host2,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "greet".to_owned(),
            note: None,
        },
    ));
    host2.session_mut().pending_event = Value::Null;
    sim_story::events::clear_pending_event(host2.db_mut());
    assert_ack(&cmd(
        &mut host2,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "spar".to_owned(),
            note: None,
        },
    ));
    assert_eq!(
        host2.db().items.get(iid(71)).and_then(|it| it.qty),
        Some(3.0),
        "friendly spar must NOT deduct slotted combat talisman stock"
    );
    assert_eq!(
        host2.db().items.get(iid(72)).and_then(|it| it.charges),
        Some(1.0),
        "friendly spar must NOT burn Phù Bảo charges"
    );
    assert!(
        host2
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.slotted_phu_bao.as_ref())
            .is_some(),
        "friendly spar must NOT unslot Phù Bảo"
    );
    assert_eq!(
        host2.db().items.get(iid(73)).and_then(|it| it.qty),
        Some(1.0),
        "friendly spar must NOT consume fight-prep talisman"
    );
    Ok(())
}

#[test]
fn rc17_5a_04_observer_pin_replay_accepts_seasonal_descriptors_and_survives_reload() -> Res {
    let (mut host, g) = host_with_player(1704, 1)?;
    let rep_id = "rep_1202_0_deadbeef";
    let desc = json!({
        "replay_id": rep_id,
        "fight_seed": 987654321_u64,
        "a_id": "p1",
        "b_id": "p2",
        "year": 1202,
        "season": 0,
        "cause_ref": "seasonal_duel",
    });
    let obs = host
        .db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    obs.insert("replay_descriptors".to_owned(), json!([desc]));

    assert_ack(&cmd(
        &mut host,
        Command::ObserverPinReplay {
            replay_id: rep_id.to_owned(),
            pinned: true,
        },
    ));
    let has_archived = |h: &SimHost| -> bool {
        h.db()
            .world
            .w_observer_state
            .as_ref()
            .and_then(|o| o.get("pinned_replay_descriptors")?.as_array())
            .is_some_and(|arr| {
                arr.iter()
                    .any(|v| v.get("replay_id").and_then(Value::as_str) == Some(rep_id))
            })
    };
    assert!(
        has_archived(&host),
        "pinning must archive descriptor into w_observer_state.pinned_replay_descriptors"
    );

    // Simulate cap-32 ring-buffer eviction of `replay_descriptors`.
    if let Some(obs_mut) = host.db_mut().world.w_observer_state.as_mut() {
        obs_mut.insert("replay_descriptors".to_owned(), json!([]));
    }
    // Save & reload through TTD2 snapshot.
    let ttd2_b64 = match cmd(&mut host, Command::SaveSnapshot) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    let mut loaded = SimHost::new(999);
    loaded.attach_game_data(g);
    let lr = cmd(
        &mut loaded,
        Command::LoadTtd2 {
            base64_bytes: ttd2_b64,
        },
    );
    assert!(
        !matches!(lr, Reply::Error { .. }),
        "LoadTtd2 failed: {lr:?}"
    );
    assert!(
        has_archived(&loaded),
        "archived pinned descriptor must survive eviction + TTD2 reload"
    );
    assert!(
        loaded
            .db()
            .world
            .w_observer_state
            .as_ref()
            .and_then(|o| o.get("pinned_replays")?.as_array())
            .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(rep_id))),
        "pinned_replays list must survive TTD2 reload"
    );
    // Unpinning removes both the ID and the archived descriptor cleanly.
    assert_ack(&cmd(
        &mut loaded,
        Command::ObserverPinReplay {
            replay_id: rep_id.to_owned(),
            pinned: false,
        },
    ));
    assert!(
        !has_archived(&loaded),
        "unpinning must remove archived descriptor from pinned_replay_descriptors"
    );
    Ok(())
}

#[test]
fn rc17_5a_05_normal_way_glimpse_omits_fixed_way_id_and_allows_reroll() -> Res {
    let (mut host, g) = host_with_player(1705, 1)?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.ways_unlocked = Some(json!([]));
        p.way_glimpses_used = Some(json!({}));
    }
    assert_ack(&cmd(&mut host, Command::WayGlimpse { slot_index: 0 }));
    assert!(
        host.session().pending_way_glimpse.get("way_id").is_none(),
        "normal multi-offer WayGlimpse must NOT stamp way_id: {:?}",
        host.session().pending_way_glimpse
    );
    let offers_len = host
        .session()
        .pending_way_glimpse
        .get("offers")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert!(
        offers_len >= 2,
        "expected multi-offer glimpse, got {offers_len}"
    );

    // Second WayGlimpse executes the 1-time reroll cleanly and still omits way_id.
    assert_ack(&cmd(&mut host, Command::WayGlimpse { slot_index: 0 }));
    assert_eq!(
        host.session()
            .pending_way_glimpse
            .get("rerolls_used")
            .and_then(Value::as_i64),
        Some(1)
    );
    assert!(
        host.session().pending_way_glimpse.get("way_id").is_none(),
        "rerolled multi-offer glimpse must still omit way_id"
    );
    assert_err(
        &cmd(&mut host, Command::WayGlimpse { slot_index: 0 }),
        "reroll_exhausted",
    );

    // Fixed single-way event grant stamps `fixed_offer: true` + `way_id` and rejects reroll.
    host.session_mut().pending_way_glimpse = Value::Null;
    let first_way = g
        .dao_ways
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "kiem_dao".to_owned());
    host.session_mut().pending_event = serde_json::to_value(LiveEvent {
        template_id: "ev_fixed_way_slip".to_owned(),
        root_id: "p1".to_owned(),
        title: "Bound Dao Slip".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Study slip".to_owned(),
            always: vec![EventEffect::Custom {
                effect_type: "dao_glimpse".to_owned(),
                payload: json!({
                    "way_id": first_way,
                    "source_event": "dao_slip:1"
                }),
            }],
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default();
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_fixed_way_slip".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    assert_eq!(
        host.session()
            .pending_way_glimpse
            .get("fixed_offer")
            .and_then(Value::as_bool),
        Some(true),
        "fixed single-way grant must stamp fixed_offer: true"
    );
    assert_eq!(
        host.session()
            .pending_way_glimpse
            .get("way_id")
            .and_then(Value::as_str),
        Some(first_way.as_str())
    );
    assert_err(
        &cmd(&mut host, Command::WayGlimpse { slot_index: 0 }),
        "reroll_not_allowed",
    );
    Ok(())
}

#[test]
fn rc17_5a_06_story_stage_entered_season_and_terminal_done_closure() -> Res {
    let (mut host, g) = host_with_player(1706, 2)?;
    let lib = TemplateLibrary::from_game_data(&g);

    // Part A: Advancing a story stage stamps `extras["stage_entered_season"] = abs_s`.
    let (st_id_wait, stg1_id, stg2_id, wait_s) = lib
        .stories
        .iter()
        .find_map(|(sid_k, sdef)| {
            if sdef.stages.len() < 2 {
                return None;
            }
            let s1 = &sdef.stages[0];
            let s2 = sdef.stages.iter().skip(1).find(|st| st.wait_seasons > 0)?;
            Some((sid_k.clone(), s1.id.clone(), s2.id.clone(), s2.wait_seasons))
        })
        .ok_or("no multi-stage story with wait_seasons > 0 found in GameData")?;
    assert!(wait_s > 0);
    let cur_abs = abs_season(&host);
    let inst_wait = "st_inst_wait_1".to_owned();
    host.db_mut().event_store.stories.insert(
        inst_wait.clone(),
        EventStoryRecord {
            id: inst_wait.clone(),
            story_id: st_id_wait.clone(),
            root_id: "p1".to_owned(),
            stage: stg1_id.clone(),
            status: "active".to_owned(),
            started_season: cur_abs - 10,
            ..EventStoryRecord::default()
        },
    );
    host.session_mut().pending_event = serde_json::to_value(LiveEvent {
        template_id: "ev_stage_adv_test".to_owned(),
        root_id: "p1".to_owned(),
        story_id: st_id_wait,
        story_instance_id: inst_wait.clone(),
        story_stage: stg1_id,
        title: "Advance Stage".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Continue".to_owned(),
            always: vec![EventEffect::AdvanceStory {
                next_stage: stg2_id.clone(),
            }],
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default();
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_stage_adv_test".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    let srec_wait = host
        .db()
        .event_store
        .stories
        .get(&inst_wait)
        .ok_or("missing wait story instance")?;
    assert_eq!(srec_wait.stage, stg2_id);
    assert_eq!(
        srec_wait
            .extras
            .get("stage_entered_season")
            .and_then(Value::as_i64),
        Some(cur_abs),
        "advance_stages must stamp rec.extras['stage_entered_season'] = abs_s"
    );

    // Part B: Resolving a terminal stage with `end_status == "done"` and zero `story_end` effects
    // closes the story cleanly via `close_story_if_terminal_stage`.
    let (st_id_term, term_stage_id) = lib
        .stories
        .iter()
        .find_map(|(sid_k, sdef)| {
            let term = sdef.stages.iter().find(|st| st.end_status == "done")?;
            Some((sid_k.clone(), term.id.clone()))
        })
        .ok_or("no terminal end_status=='done' story stage found in GameData")?;
    let inst_term = "st_inst_term_1".to_owned();
    host.db_mut().event_store.stories.insert(
        inst_term.clone(),
        EventStoryRecord {
            id: inst_term.clone(),
            story_id: st_id_term.clone(),
            root_id: "p1".to_owned(),
            stage: term_stage_id.clone(),
            status: "active".to_owned(),
            started_season: cur_abs - 4,
            ..EventStoryRecord::default()
        },
    );
    host.session_mut().pending_event = serde_json::to_value(LiveEvent {
        template_id: "ev_term_done_test".to_owned(),
        root_id: "p1".to_owned(),
        story_id: st_id_term,
        story_instance_id: inst_term.clone(),
        story_stage: term_stage_id,
        title: "Terminal Choice".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Conclude".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default();
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_term_done_test".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    let srec_term = host
        .db()
        .event_store
        .stories
        .get(&inst_term)
        .ok_or("missing terminal story instance")?;
    assert_eq!(srec_term.status, "done");
    assert_eq!(srec_term.ended_season, Some(cur_abs));
    Ok(())
}

fn seed_craft_quest(host: &mut SimHost, qid: &str, item_class: &str) {
    let cur = abs_season(host);
    let mut fields = OrdMap::new();
    fields.insert("id".to_owned(), json!(qid));
    fields.insert("status".to_owned(), json!("active"));
    fields.insert("player_id".to_owned(), json!("p1"));
    fields.insert("assignee_id".to_owned(), json!("p1"));
    fields.insert("stage".to_owned(), json!(0));
    fields.insert("deadline_season".to_owned(), json!(cur + 40));
    fields.insert(
        "stages".to_owned(),
        json!([
            {"kind": "craft", "item_class": item_class, "title": "Craft"},
            {"kind": "deliver", "place_id": "l2", "title": "Deliver"}
        ]),
    );
    host.db_mut().quests.insert(
        qid.to_owned(),
        QuestRecord {
            id: qid.to_owned(),
            fields,
        },
    );
}

#[test]
fn rc17_5a_07_seal_phu_bao_and_formation_build_advance_craft_quests() -> Res {
    let (mut host, g) = host_with_player(1707, 3)?;
    seed_craft_quest(&mut host, "q_form_abode", "formation");
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        let mut sk = OrdMap::new();
        sk.insert(
            "tran_phap".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
        sk.insert(
            "phu_luc".to_owned(),
            sim_data::SkillEntryRecord { level: 8, xp: 0.0 },
        );
        p.skills = Some(sk);
        p.known_diagrams = vec![json!({"id": "tam_tai", "level": 1})];
    }
    let mat_tpl = g
        .items_materials
        .iter()
        .find(|(_, _, m)| m.id != "linh_thach_khoang" && m.rarity >= 3)
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "tinh_thiet".to_owned());
    let mat: ItemRecord = serde_json::from_value(json!({
        "id": "i80", "kind": "material", "template_id": mat_tpl,
        "owner_id": "p1", "qty": 30.0, "rarity": 4, "value": 200.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(80), mat);
    host.db_mut().rebuild_indices();

    // 1. `formation_build` advances active `"formation"` craft quest.
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "formation_build".to_owned(),
            place_id: None,
            work_id: Some("tu_linh".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    assert_eq!(
        host.db()
            .quests
            .get("q_form_abode")
            .and_then(|q| q.fields.get("stage")?.as_i64()),
        Some(1),
        "op_formation_build must call on_formation_crafted and advance formation craft quest"
    );

    // 2. `raise_diagram` advances active `"formation"` craft quest.
    host.session_mut().pending_event = Value::Null;
    seed_craft_quest(&mut host, "q_form_diag", "formation");
    assert_ack(&cmd(
        &mut host,
        Command::RaiseDiagram {
            diagram_id: "tam_tai".to_owned(),
        },
    ));
    assert_eq!(
        host.db()
            .quests
            .get("q_form_diag")
            .and_then(|q| q.fields.get("stage")?.as_i64()),
        Some(1),
        "raise_diagram must call on_formation_crafted and advance formation craft quest"
    );

    // 3. `seal_phu_bao` success advances active `"talisman"` craft quest via `on_item_crafted`.
    let mut sealed_ok = false;
    for seed in 1710..1740_u64 {
        let (mut shost, sg) = host_with_player(seed, 3)?;
        seed_craft_quest(&mut shost, "q_tal_pb", "talisman");
        let seal_mat_tpl = sg
            .items_materials
            .iter()
            .find(|(_, _, m)| m.id != "linh_thach_khoang" && m.rarity >= 4)
            .map(|(_, k, _)| k.to_owned())
            .unwrap_or_else(|| "tinh_thiet".to_owned());
        let seal_mat: ItemRecord = serde_json::from_value(json!({
            "id": "i81", "kind": "material", "template_id": seal_mat_tpl,
            "owner_id": "p1", "qty": 10.0, "rarity": 4, "element": "kim", "value": 300.0
        }))
        .map_err(|e| e.to_string())?;
        shost.db_mut().upsert_item(iid(81), seal_mat);
        if let Some(p) = shost.db_mut().people.get_mut(pid(1)) {
            p.known_talisman_patterns = vec![json!("phu_bao_t2"), json!("phu_bao_t3")];
            p.extras
                .insert("known_phu_bao_tiers".to_owned(), json!([2, 3, 4]));
            p.techniques.insert(
                "tech_answering_cut".to_owned(),
                sim_data::PersonTechRecord {
                    layer: Some(5),
                    def: Some(Arc::new(sim_data::PersonTechDefRecord {
                        abilities: vec![sim_data::ItemAbilityEntry {
                            ability_id: "answering-cut".to_owned(),
                            unlock_layer: 1.0,
                        }],
                        ..sim_data::PersonTechDefRecord::default()
                    })),
                    ..sim_data::PersonTechRecord::default()
                },
            );
            let mut sk = OrdMap::new();
            sk.insert(
                "phu_luc".to_owned(),
                sim_data::SkillEntryRecord { level: 9, xp: 0.0 },
            );
            p.skills = Some(sk);
            if let Some(tp) = p.thien_phu.as_mut() {
                tp.than_hon = 95.0;
            }
        }
        shost.db_mut().rebuild_indices();
        assert_ack(&cmd(
            &mut shost,
            Command::RefiningOp {
                op: "multi_begin".to_owned(),
                item_id: None,
                recipe_id: Some("seal_phu_bao".to_owned()),
                tier: Some(3),
                material_ids: vec!["i81".to_owned(); 4],
                extra_key: Some("answering-cut".to_owned()),
                variant_elem: None,
                bound: None,
            },
        ));
        let mut last_msg = String::new();
        for _ in 0..8 {
            if shost
                .db()
                .people
                .get(pid(1))
                .and_then(|p| p.sealing_job.as_ref())
                .is_none()
            {
                break;
            }
            shost.session_mut().season_time_used = 0.0;
            if let Some(p) = shost.db_mut().people.get_mut(pid(1)) {
                p.season_time_used = Some(0.0);
            }
            if let Reply::ActionAck { message, .. } = cmd(
                &mut shost,
                Command::RefiningOp {
                    op: "multi_step".to_owned(),
                    item_id: None,
                    recipe_id: None,
                    tier: None,
                    material_ids: Vec::new(),
                    extra_key: None,
                    variant_elem: None,
                    bound: None,
                },
            ) {
                last_msg = message;
            }
        }
        if last_msg.contains("completed seal_phu_bao") {
            assert_eq!(
                shost
                    .db()
                    .quests
                    .get("q_tal_pb")
                    .and_then(|q| q.fields.get("stage")?.as_i64()),
                Some(1),
                "successful seal_phu_bao must advance active talisman craft quest"
            );
            sealed_ok = true;
            break;
        }
    }
    assert!(
        sealed_ok,
        "expected seal_phu_bao to succeed on at least one seed"
    );
    Ok(())
}

#[test]
fn rc17_5a_08_empty_string_sentinel_defense_in_depth_gp_abode_shadow() -> Res {
    let (mut host, _) = host_with_player(1708, 2)?;
    // 1. Great Project remote fund / rename / toggle_access with `Some("") == Some("")` sentinel.
    let pl181: PlaceRecord = serde_json::from_value(json!({
        "id": "l181", "name": "Distant Monument", "kind": "city", "region_id": "r1",
        "province_id": "v1", "density": 1.8
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(181), pl181);
    host.db_mut().great_projects.insert(
        "l181".to_owned(),
        GreatProjectRecord {
            id: "l181".to_owned(),
            place_id: "l181".to_owned(),
            province_id: "v1".to_owned(),
            kind: "tu_linh_dai_tran".to_owned(),
            stage: 1,
            standing_state: "intact".to_owned(),
            work_phase: "funding".to_owned(),
            work_mode: "stage".to_owned(),
            founder_sect_id: Some(String::new()),
            owner_player_id: None,
            target_cost: 5000.0,
            ..GreatProjectRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some(String::new());
        p.sect_rank = Some("tong_chu".to_owned());
        p.location_id = Some("l1".to_owned());
        p.home_id = Some("l1".to_owned());
    }
    assert_err(
        &cmd(
            &mut host,
            Command::GreatProjectAction {
                project_id: "l181".to_owned(),
                action: "fund".to_owned(),
                amount_lt: 100.0,
            },
        ),
        "not_at_project",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::GreatProjectAction {
                project_id: "l181".to_owned(),
                action: "name:Hijacked".to_owned(),
                amount_lt: 0.0,
            },
        ),
        "forbidden",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "toggle_great_project_access".to_owned(),
                target_id: Some("l181".to_owned()),
                aux_id: None,
                flag: Some(true),
            use_treasury_copay: false,
},
        ),
        "forbidden",
    );

    // 2. Abode rent pays `Holder::Sect(s1)` even when `pl.holder == Some("")` and `pl.sect_id == Some("s1")`.
    if let Some(pl2) = host.db_mut().places.get_mut(lid(2)) {
        pl2.holder = Some(Value::String(String::new()));
        pl2.sect_id = Some("s1".to_owned());
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = None;
        p.location_id = Some("l2".to_owned());
    }
    let sect_before = host.db().ledger.balance(&Holder::Sect(sid(1)));
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: Some(1),
        },
    ));
    let sect_after = host.db().ledger.balance(&Holder::Sect(sid(1)));
    assert!(
        sect_after > sect_before,
        "abode rent must pay Holder::Sect(s1) when holder is empty sentinel (before={sect_before}, after={sect_after})"
    );

    // 3. Shadow-lot purchase fills `maker_id` when backing item has `maker_id: Some("")`.
    let bm_place: PlaceRecord = serde_json::from_value(json!({
        "id": "l90", "name": "Shadow Hub", "kind": "black_market", "region_id": "r1",
        "province_id": "v1", "market": true, "density": 1.2
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(90), bm_place);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.location_id = Some("l90".to_owned());
    }
    let shadow_item: ItemRecord = serde_json::from_value(json!({
        "id": "i91", "kind": "artifact", "name": "Dark Blade",
        "owner_id": "black_market", "maker_id": "", "grade": 1, "tier": 1, "qty": 1.0, "value": 500.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(91), shadow_item);
    let ledgers = host
        .db_mut()
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    ledgers.insert(
        "shadow_lots".to_owned(),
        json!([{
            "id": "lot_91", "place_id": "l90", "item_id": "i91",
            "price": 300.0, "maker_id": "p9", "sold": false
        }]),
    );
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "buy_shadow_lot".to_owned(),
            auction_id: String::new(),
            lot_id: Some("lot_91".to_owned()),
            bid_lt: Some(300.0),
            watch: None,
        },
    ));
    assert_eq!(
        host.db()
            .items
            .get(iid(91))
            .and_then(|it| it.maker_id.as_deref()),
        Some("p9"),
        "buy_shadow_lot must replace empty maker_id sentinel with lot maker_id"
    );
    Ok(())
}

#[test]
fn rc17_5a_09_permanent_abode_works_charge_full_n_seasons_l1_and_l2() -> Res {
    let (mut host, g) = host_with_player(1709, 2)?;
    let mat_tpl = g
        .items_materials
        .iter()
        .find(|(_, _, m)| m.id != "linh_thach_khoang" && m.rarity >= 3)
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "tinh_thiet".to_owned());
    let mat: ItemRecord = serde_json::from_value(json!({
        "id": "i95", "kind": "material", "template_id": mat_tpl,
        "owner_id": "p1", "qty": 50.0, "rarity": 3, "value": 100.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(95), mat);
    // Pre-seed Lv.1 for both Layer-1 `tended_abode` and Layer-2 `spirit_grove` so the next build
    // is Lv.2 (`seasons_per_level: 1` * 2 = 2 full seasons each).
    if let Some(pl) = host.db_mut().places.get_mut(lid(1))
        && let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qobj.insert(
            "layer1".to_owned(),
            json!({"p1": {"tended_abode": {"level": 1, "unpaid": 0}}}),
        );
        qobj.insert(
            "layer2".to_owned(),
            json!({"spirit_grove": {"level": 1, "unpaid": 0}}),
        );
    }
    host.db_mut().rebuild_indices();

    // Disable random event pulses interrupting the multi-season step by keeping world minimal,
    // and assert exact 2-season advance on Layer-1 Lv.2 `tended_abode`.
    let s0 = abs_season(&host);
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "build_work".to_owned(),
            place_id: None,
            work_id: Some("tended_abode".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let s1 = abs_season(&host);
    assert_eq!(
        s1 - s0,
        2,
        "Layer-1 tended_abode Lv.2 must advance exactly 2 full seasons (got {})",
        s1 - s0
    );

    // Clear any modal that may have opened during stepping, then build Layer-2 Lv.2 `spirit_grove`.
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    host.session_mut().season_time_used = 0.0;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    let s2 = abs_season(&host);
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
    let s3 = abs_season(&host);
    assert_eq!(
        s3 - s2,
        2,
        "Layer-2 spirit_grove Lv.2 must advance exactly 2 full seasons (got {})",
        s3 - s2
    );
    Ok(())
}

#[test]
fn rc17_5a_10_great_project_refine_verb_opens_refinement_order() -> Res {
    let (mut host, g) = host_with_player(1710, 3)?;
    sim_world::provinces::init_province_configs_from_gd(&g);
    let max_stages = g
        .great_projects
        .kinds
        .get_by_key("tu_linh_dai_tran")
        .and_then(|k| k.fields.get("max_stages")?.as_i64())
        .unwrap_or(5);
    host.db_mut().great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "tu_linh_dai_tran".to_owned(),
            stage: max_stages,
            damaged_stage: 0,
            refinement: 0,
            standing_state: "intact".to_owned(),
            work_phase: "idle".to_owned(),
            work_mode: "stage".to_owned(),
            founder_sect_id: None,
            owner_player_id: Some("p1".to_owned()),
            target_cost: 0.0,
            pool_lt: 0.0,
            ..GreatProjectRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "refine".to_owned(),
            amount_lt: 0.0,
        },
    ));
    let rec = host
        .db()
        .great_projects
        .get("l1")
        .ok_or("missing l1 great project")?;
    assert_eq!(rec.work_mode, "refinement");
    assert_eq!(rec.work_phase, "funding");
    assert!(rec.target_cost > 0.0);

    // Subsequent `"fund"` contributes cleanly into the opened refinement order.
    let contrib = rec.target_cost.clamp(50.0, 500.0);
    assert_ack(&cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: "l1".to_owned(),
            action: "fund".to_owned(),
            amount_lt: contrib,
        },
    ));
    let rec2 = host
        .db()
        .great_projects
        .get("l1")
        .ok_or("missing l1 great project after fund")?;
    assert!(
        rec2.pool_lt >= contrib - 1e-6,
        "fund after refine must credit pool_lt (got {})",
        rec2.pool_lt
    );
    Ok(())
}
