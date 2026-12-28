//! Wave 15 Sub-Lane `5A` regression tests, Part 3: abode, travel, sect levers, beasts, ruins and
//! tournaments (`RC15-5A-04..07/16/17/19/22/23/25/27/28/29/33/34/35/40/55/56/58/59/61/63`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireError, WireRequest};
use sim_core::{IdKey, ItemId, PersonId, PlaceId, SectId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_world::sects::members::standing_key;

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

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    serde_json::from_slice(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
        .unwrap_or_else(|e| Reply::Error {
            error: WireError {
                code: "decode_err".to_owned(),
                message: e.to_string(),
            },
        })
}

#[track_caller]
fn ack(reply: &Reply) -> &str {
    let msg = match reply {
        Reply::ActionAck { message, .. } => Some(message.as_str()),
        _ => None,
    };
    assert!(msg.is_some(), "expected ActionAck, got {reply:?}");
    msg.unwrap_or("")
}

#[track_caller]
fn refused(reply: &Reply, want: &str) {
    let code = match reply {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    };
    assert_eq!(code, want, "expected Error({want}), got {reply:?}");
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

fn rec<T: serde::de::DeserializeOwned>(raw: Value) -> Result<T, String> {
    serde_json::from_value(raw).map_err(|e| e.to_string())
}

/// Player `p1` at their grade-2 abode `l1`, with 100,000 stones.
fn base(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    host.db_mut().regions.insert_with_id(
        sim_core::RegionId::from_raw(1).ok_or("r1")?,
        rec(json!({"id": "r1", "name": "Quiet Vale", "places": ["l1"]}))?,
    );
    place(
        &mut host,
        1,
        json!({"name": "Home Peak", "kind": "abode", "density": 2.0, "tile": [50, 50],
               "qi": {"land_density": 2.0, "abode": {"owner": "p1", "grade": 2, "state": "open",
                      "order": [], "dormant": []}}}),
    )?;
    person(
        &mut host,
        1,
        &g,
        realm,
        json!({"is_player": true, "home_id": "l1", "abode_grade": 2, "tu_vi": 10.0}),
    )?;
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    mint(&mut host, &Holder::Player, 100_000.0);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok((host, g))
}

fn mint(host: &mut SimHost, who: &Holder, lt: f64) {
    let cause = MoneyCause::Custom("t".to_owned());
    let _ = host.db_mut().ledger.mint(who, lt, &cause);
}

fn with(mut raw: Value, extra: Value) -> Value {
    if let (Some(o), Value::Object(e)) = (raw.as_object_mut(), extra) {
        o.extend(e);
    }
    raw
}

fn place(host: &mut SimHost, n: u32, extra: Value) -> Res {
    let raw = with(
        json!({"id": format!("l{n}"), "name": format!("Place {n}"), "region_id": "r1", "density": 1.0}),
        extra,
    );
    host.db_mut().upsert_place(lid(n), rec::<PlaceRecord>(raw)?);
    Ok(())
}

fn person(host: &mut SimHost, n: u32, g: &GameData, realm: i64, extra: Value) -> Res {
    let hi = sim_rules::cultivation::ladder::band(g, realm)[1];
    let raw = with(
        json!({
            "id": format!("p{n}"), "name": format!("Person {n}"), "alive": true, "age": 25.0,
            "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1, "vitality": 1.0,
            "location_id": "l1", "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
            "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0,
                          "dao_tam": 60.0, "mi_luc": 50.0}
        }),
        extra,
    );
    host.db_mut()
        .upsert_person(pid(n), rec::<PersonRecord>(raw)?);
    Ok(())
}

fn item(host: &mut SimHost, n: u32, extra: Value) -> Res {
    let raw = with(
        json!({"id": format!("i{n}"), "owner_id": "p1", "qty": 1.0}),
        extra,
    );
    host.db_mut().upsert_item(iid(n), rec(raw)?);
    Ok(())
}

/// Sect `s{n}`; the player joins it at `rank` when one is given.
fn sect(host: &mut SimHost, n: u32, key: &str, hq: &str, rank: Option<&str>) -> Res {
    let raw = json!({"id": format!("s{n}"), "key": key, "name": key, "kind": "great",
                     "status": "active", "hq_place_id": hq, "leans": ["kim"]});
    host.db_mut().upsert_sect(sid(n), rec(raw)?);
    if let Some(r) = rank {
        edit(host, 1, |p| {
            p.sect_id = Some(format!("s{n}"));
            p.sect_rank = Some(r.to_owned());
        });
        standing(host, n, 60.0, json!({}))?;
    }
    Ok(())
}

fn standing(host: &mut SimHost, n: u32, value: f64, extra: Value) -> Res {
    let key = standing_key(sid(n), pid(1));
    let raw = with(
        json!({"id": key, "sect": format!("s{n}"), "person": "p1", "standing": value,
               "contribution": 5_000.0}),
        extra,
    );
    host.db_mut().standing.insert(key, rec(raw)?);
    Ok(())
}

fn edit(host: &mut SimHost, n: u32, f: impl FnOnce(&mut PersonRecord)) {
    if let Some(p) = host.db_mut().people.get_mut(pid(n)) {
        f(p);
    }
}

fn me(host: &SimHost) -> Result<&PersonRecord, String> {
    host.db().people.get(pid(1)).ok_or("p1".to_owned())
}

fn lt(host: &SimHost, who: &Holder) -> f64 {
    host.db().ledger.balance(who)
}

/// Stands the player at `l{n}` with an unspent season and no event waiting.
fn stand_at(host: &mut SimHost, n: u32) {
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(n)));
    host.session_mut().pending_event = Value::Null;
    host.session_mut().season_time_used = 0.0;
    edit(host, 1, |p| p.season_time_used = Some(0.0));
}

fn abode(op: &str, place: Option<&str>, work: Option<&str>, herb: Option<&str>, n: u32) -> Command {
    Command::AbodeOp {
        op: op.to_owned(),
        place_id: place.map(str::to_owned),
        work_id: work.map(str::to_owned),
        herb_id: herb.map(str::to_owned),
        plot_index: None,
        seasons: Some(n),
    }
}

fn misc(op: &str, target: Option<&str>, aux: Option<&str>) -> Command {
    Command::WorldMiscOp {
        op: op.to_owned(),
        target_id: target.map(str::to_owned),
        aux_id: aux.map(str::to_owned),
        flag: None,
            use_treasury_copay: false,
}
}

fn ledgers(host: &mut SimHost, raw: Value) -> Res {
    host.db_mut().world.w_world_ledgers = Some(rec(raw)?);
    Ok(())
}

#[test]
fn rc15_5a_04_build_work_uses_only_real_spare_materials() -> Res {
    let (mut host, _) = base(4, 1)?;
    for (n, raw) in [
        (
            20,
            json!({"kind": "artifact", "base": "phi_kiem", "rarity": 3}),
        ),
        (21, json!({"kind": "pill", "rarity": 3, "bound": true})),
        (22, json!({"kind": "talisman", "rarity": 3})),
        (23, json!({"kind": "herb", "rarity": 3, "plot": 0})),
        (24, json!({"kind": "material", "rarity": 3, "bound": true})),
    ] {
        item(&mut host, n, raw)?;
    }
    edit(&mut host, 1, |p| {
        p.natal_item_id = Some("i20".to_owned());
        p.equipped = Some(json!(["i20"]));
    });
    let build = || abode("build_work", None, Some("tended_abode"), None, 1);
    let before = lt(&host, &Holder::Player);
    refused(&cmd(&mut host, build()), "insufficient_materials");
    assert_eq!(lt(&host, &Holder::Player), before);
    item(
        &mut host,
        25,
        json!({"kind": "material", "template_id": "tinh_thiet", "rarity": 2}),
    )?;
    ack(&cmd(&mut host, build()));
    for n in 20..25 {
        assert!(host.db().items.get(iid(n)).is_some(), "i{n} must survive");
    }
    assert!(
        host.db()
            .items
            .get(iid(25))
            .is_none_or(|i| i.qty < Some(0.5))
    );
    Ok(())
}

#[test]
fn rc15_5a_05_formations_survive_a_residence_upgrade_and_stay_behind_on_moving() -> Res {
    let (mut host, _) = base(5, 1)?;
    place(&mut host, 2, json!({"kind": "town", "tile": [52, 50]}))?;
    place(&mut host, 3, json!({"kind": "town", "tile": [54, 50]}))?;
    let level = |h: &SimHost| -> Result<Option<i64>, String> {
        let p = me(h)?;
        Ok(p.formations
            .as_ref()
            .and_then(|f| f["dia_hoa_dan"].as_i64()))
    };
    let rent = |g| abode("take_residence", None, None, None, g);
    stand_at(&mut host, 2);
    ack(&cmd(&mut host, rent(1)));
    item(
        &mut host,
        20,
        json!({"kind": "material", "template_id": "tinh_thiet", "rarity": 2, "qty": 3.0}),
    )?;
    stand_at(&mut host, 2);
    let form = abode("formation_build", None, Some("dia_hoa_dan"), None, 1);
    ack(&cmd(&mut host, form));
    assert_eq!(level(&host)?, Some(1));
    stand_at(&mut host, 2);
    ack(&cmd(&mut host, rent(2)));
    assert_eq!(level(&host)?, Some(1), "same town: the array stays");
    stand_at(&mut host, 3);
    ack(&cmd(&mut host, rent(1)));
    assert_eq!(level(&host)?, None, "another town: it is left behind");
    Ok(())
}

#[test]
fn rc15_5a_06_blink_reaches_every_place_the_player_walked_to() -> Res {
    let (mut host, _) = base(6, 1)?;
    for n in 2..5 {
        place(
            &mut host,
            n,
            json!({"kind": "town", "tile": [50 + 2 * n, 50]}),
        )?;
    }
    edit(&mut host, 1, |p| p.capabilities = Some(json!([21])));
    for dest in ["l2", "l3"] {
        for _ in 0..6 {
            if me(&host)?.location_id.as_deref() == Some(dest) {
                break;
            }
            host.session_mut().pending_event = Value::Null;
            let walk = Command::RunTurnVerb {
                verb: TurnVerb::Travel,
                count: 1,
                target_id: Some(dest.to_owned()),
                route_posture: None,
                travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
};
            let reply = cmd(&mut host, walk);
            assert!(matches!(reply, Reply::SeasonReport { .. }), "{reply:?}");
        }
        assert_eq!(me(&host)?.location_id.as_deref(), Some(dest));
    }
    host.session_mut().pending_event = Value::Null;
    refused(
        &cmd(&mut host, misc("blink", Some("l4"), None)),
        "not_visited",
    );
    ack(&cmd(&mut host, misc("blink", Some("l2"), None)));
    assert_eq!(me(&host)?.location_id.as_deref(), Some("l2"));
    Ok(())
}

#[test]
fn rc15_5a_07_petition_reads_and_writes_the_typed_breach() -> Res {
    let (mut host, _) = base(7, 2)?;
    sect(&mut host, 1, "kiem_tong", "l1", Some("tong_chu"))?;
    sect(&mut host, 2, "thien_xu", "l1", None)?;
    sect(&mut host, 3, "hac_sat", "l1", None)?;
    let petition = || misc("use_sect_lever_petition_thien_xu", Some("s3"), None);
    refused(&cmd(&mut host, petition()), "insufficient_breach");
    if let Some(s) = host.db_mut().sects.get_mut(sid(3)) {
        s.compact_breach = Some(2.0);
    }
    ack(&cmd(&mut host, petition()));
    let s = host.db().sects.get(sid(3)).ok_or("s3")?;
    assert_eq!(s.compact_breach, Some(2.75));
    assert!(!s.extras.contains_key("compact_breach"));
    Ok(())
}

#[test]
fn rc15_5a_16_34_sect_ground_is_not_rented_and_abodes_are_raised_at_home() -> Res {
    let (mut host, _) = base(16, 2)?;
    place(
        &mut host,
        2,
        json!({"kind": "great_seat", "sect_id": "s1", "holder": "s1", "tile": [52, 50]}),
    )?;
    sect(&mut host, 1, "kiem_tong", "l2", Some("noi_mon"))?;
    stand_at(&mut host, 2);
    let before = lt(&host, &Holder::Player);
    let rent = abode("take_residence", None, None, None, 2);
    refused(&cmd(&mut host, rent), "sect_houses_you");
    refused(
        &cmd(&mut host, abode("raise_abode", None, None, None, 1)),
        "not_at_home",
    );
    assert_eq!(lt(&host, &Holder::Player), before);
    assert_eq!(me(&host)?.abode_grade, Some(2));
    Ok(())
}

#[test]
fn rc15_5a_17_beast_activation_keeps_the_cross_realm_and_cap_17_rules() -> Res {
    let (mut host, g) = base(17, 1)?;
    for n in [2, 3] {
        let raw = json!({"is_beast": true, "owner_id": "p1", "active_in_combat": false});
        person(&mut host, n, &g, 2, raw)?;
    }
    edit(&mut host, 1, |p| p.beasts = vec![json!("p2"), json!("p3")]);
    let toggle = |id: &str| Command::BeastColonyOp {
        op: "toggle_beast_active".to_owned(),
        entity_id: id.to_owned(),
        target_id: None,
        value_i32: None,
        value_bool: Some(true),
        material_ids: Vec::new(),
    };
    let active = |h: &SimHost, n| h.db().people.get(pid(n)).and_then(|b| b.active_in_combat);
    ack(&cmd(&mut host, toggle("p2")));
    refused(
        &cmd(&mut host, toggle("p3")),
        "cross_realm_beast_cap_reached",
    );
    assert_eq!(active(&host, 3), Some(false));
    edit(&mut host, 1, |p| p.capabilities = Some(json!([17])));
    ack(&cmd(&mut host, toggle("p3")));
    assert_eq!(
        (active(&host, 2), active(&host, 3)),
        (Some(false), Some(true))
    );
    Ok(())
}

#[test]
fn rc15_5a_19_quest_items_are_not_discarded() -> Res {
    let (mut host, _) = base(19, 1)?;
    let blade = json!({"kind": "artifact", "base": "phi_kiem", "rarity": 3, "bound": true});
    item(&mut host, 20, blade)?;
    for (status, kept) in [("active", true), ("completed", false)] {
        let quest = json!({"id": "q1", "fields": {"player_id": "p1", "status": status, "stage": 0,
                           "stages": [{"kind": "deliver", "item_id": "i20"}]}});
        host.db_mut().quests.insert("q1".to_owned(), rec(quest)?);
        let discard = Command::DiscardBoundArtifact {
            item_id: "i20".to_owned(),
        };
        let reply = cmd(&mut host, discard);
        if kept {
            refused(&reply, "quest_required");
        } else {
            ack(&reply);
        }
        assert_eq!(host.db().items.get(iid(20)).is_some(), kept);
    }
    Ok(())
}

#[test]
fn rc15_5a_22_sovereign_priority_pins_what_the_sect_ai_reads() -> Res {
    let (mut host, _) = base(22, 2)?;
    sect(&mut host, 1, "kiem_tong", "l1", Some("tong_chu"))?;
    let pin = |v: &str| misc("pin_sovereign_priority", None, Some(v));
    let pinned = |h: &SimHost| {
        let s = h.db().sects.get(sid(1));
        s.and_then(|s| s.extras.get("pinned_work_key"))
            .and_then(Value::as_str)
            .map(str::to_owned)
    };
    refused(&cmd(&mut host, pin("nonsense")), "invalid_priority");
    ack(&cmd(&mut host, pin("defense")));
    assert_eq!(pinned(&host).as_deref(), Some("military"));
    ack(&cmd(&mut host, pin("mine_works")));
    assert_eq!(pinned(&host).as_deref(), Some("mine_works"));
    ack(&cmd(&mut host, pin("balanced")));
    assert_eq!(pinned(&host), None);
    Ok(())
}

#[test]
fn rc15_5a_23_clues_and_set_rumours_charge_only_for_an_answer() -> Res {
    let (mut host, g) = base(23, 1)?;
    person(&mut host, 2, &g, 1, json!({"attitude": 0}))?;
    let clues = json!([{"id": "c1", "quality": 0.6}, {"id": "c2", "quality": 0.6, "false": true}]);
    host.session_mut()
        .knowledge
        .insert("clues".to_owned(), clues);
    let check = |c: &str| misc("corroborate_discovery_clue", Some(c), Some("p2"));
    let start = lt(&host, &Holder::Player);
    ack(&cmd(&mut host, check("c1")));
    let once = lt(&host, &Holder::Player);
    assert_eq!(once, start - 5.0);
    refused(&cmd(&mut host, check("c1")), "already_corroborated");
    assert_eq!(lt(&host, &Holder::Player), once);
    ack(&cmd(&mut host, check("c2")));
    let clues = host.session().knowledge.get("clues").cloned();
    let clues = clues.unwrap_or_default();
    assert_eq!(clues.as_array().map(Vec::len), Some(1), "{clues}");
    assert_eq!(clues[0]["corroborated"], json!(true));

    let mut sets = g.items_sets.sets.iter();
    let set = sets.find(|(_, _, s)| s.pieces.len() >= 2).ok_or("no set")?;
    let set_id = set.1.to_owned();
    let track = || misc("track_set_rumor", Some(&set_id), None);
    let before = lt(&host, &Holder::Player);
    refused(&cmd(&mut host, track()), "no_lead");
    assert_eq!(lt(&host, &Holder::Player), before);
    place(&mut host, 2, json!({"kind": "market", "tile": [52, 50]}))?;
    ack(&cmd(&mut host, track()));
    assert_eq!(lt(&host, &Holder::Player), before - 10.0);
    Ok(())
}

#[test]
fn rc15_5a_25_33_refused_tournament_entries_cost_nothing() -> Res {
    let (mut host, g) = base(25, 2)?;
    sect(&mut host, 1, "kiem_tong", "l1", None)?;
    let open = |incumbent: &str, until: i64| {
        json!({"open_tournament": true, "open_tournament_place_id": "l1",
               "open_tournament_fee": 50.0, "open_tournament_expires": until,
               "open_tournament_meta": {"host_sect_id": "s1", "place_id": "l1",
                                        "incumbent_id": incumbent, "status": "open"}})
    };
    let enter = || misc("enter_evergreen_tournament", None, None);
    let before = lt(&host, &Holder::Player);
    ledgers(&mut host, open("", i64::MAX))?;
    refused(&cmd(&mut host, enter()), "no_incumbent");
    person(&mut host, 2, &g, 0, json!({}))?;
    ledgers(&mut host, open("p2", 1))?;
    refused(&cmd(&mut host, enter()), "window_expired");
    assert_eq!(lt(&host, &Holder::Player), before);
    Ok(())
}

#[test]
fn rc15_5a_27_shared_works_need_held_ground_and_live_in_layer_2() -> Res {
    let (mut host, _) = base(27, 2)?;
    place(
        &mut host,
        2,
        json!({"kind": "town", "holder": "s1", "tile": [52, 50]}),
    )?;
    sect(&mut host, 1, "kiem_tong", "l2", Some("noi_mon"))?;
    for (n, el) in [(20, "moc"), (21, "hoa")] {
        let raw = json!({"kind": "material", "element": el, "rarity": 3, "qty": 3.0});
        item(&mut host, n, raw)?;
    }
    let build = |el: Option<&str>| abode("build_work", None, Some("qi_channel"), el, 1);
    stand_at(&mut host, 2);
    refused(&cmd(&mut host, build(None)), "not_place_holder");
    edit(&mut host, 1, |p| p.sect_rank = Some("tong_chu".to_owned()));
    refused(&cmd(&mut host, build(Some("mud"))), "invalid_element");
    ack(&cmd(&mut host, build(Some("hoa"))));
    let qi = host.db().places.get(lid(2)).and_then(|p| p.qi.clone());
    let qi = qi.ok_or("l2 has no qi")?;
    assert_eq!(qi["layer2"]["qi_channel"]["level"], json!(1));
    assert_eq!(qi["layer2"]["qi_channel"]["element"], json!("hoa"));
    assert!(qi["layer1"]["p1"].get("qi_channel").is_none());
    assert_eq!(host.db().items.get(iid(21)).and_then(|i| i.qty), Some(2.0));
    Ok(())
}

#[test]
fn rc15_5a_28_opening_an_abode_takes_the_trip_and_the_lands_own_density() -> Res {
    let (mut host, _) = base(28, 1)?;
    let seat = json!({"kind": "great_seat", "density": 9.0, "tile": [60, 50]});
    place(&mut host, 2, seat)?;
    let wild = json!({"kind": "site", "density": 1.25, "tile": [70, 50]});
    place(&mut host, 3, wild)?;
    let open = |tile: &str| abode("open_abode", Some(tile), None, None, 1);
    refused(&cmd(&mut host, open("90,50")), "too_far");
    edit(&mut host, 1, |p| {
        p.extras
            .insert("travel_job".to_owned(), json!({"to": "l3"}));
    });
    let at = i64::from(host.year()) * 4 + i64::from(host.season());
    ack(&cmd(&mut host, open("61,50")));
    let now = i64::from(host.year()) * 4 + i64::from(host.season());
    assert!(now > at, "the trip passes at least one season");
    let p = me(&host)?;
    assert!(!p.extras.contains_key("travel_job"));
    let home = p.home_id.as_deref().and_then(|h| h.strip_prefix('l'));
    let home = home.and_then(|h| h.parse().ok()).ok_or("home")?;
    let density = host.db().places.get(lid(home)).and_then(|l| l.density);
    assert!(density.is_some_and(|d| d < 3.0), "{density:?}");
    Ok(())
}

#[test]
fn rc15_5a_29_55_ruins_teach_through_the_ladder_and_yield_typed_relics() -> Res {
    let (mut host, g) = base(29, 1)?;
    let lo = sim_rules::cultivation::ladder::band(&g, 1)[0];
    edit(&mut host, 1, |p| {
        p.level = lo;
        p.level_peak = lo;
        p.tu_vi = 0.0;
    });
    place(
        &mut host,
        2,
        json!({"kind": "site", "tile": [52, 50], "extras": {"npc_ruin": true, "ruin_season": 1,
               "ruin_cache": {"original_realm_index": 2, "dominant_element": "hoa",
                              "relic_note": {"tu_vi_bonus": 5.0e6, "has_material_relic": true}}}}),
    )?;
    stand_at(&mut host, 2);
    ack(&cmd(&mut host, misc("scavenge_ruin", Some("l2"), None)));
    assert!(me(&host)?.level > lo, "the insight must raise levels");
    let mut items = host.db().items.iter().map(|(_, it)| it);
    let relic = items.find(|it| it.kind.as_deref() == Some("material"));
    let relic = relic.ok_or("no relic")?;
    assert!(relic.rarity.is_some_and(|r| r >= 1));
    assert!(relic.element.as_deref().is_some_and(|e| !e.is_empty()));
    Ok(())
}

#[test]
fn rc15_5a_35_building_funds_read_plain_levels_and_standing() -> Res {
    let (mut host, _) = base(35, 2)?;
    place(
        &mut host,
        2,
        json!({"kind": "town", "holder": "s1", "province_id": "v1", "tile": [52, 50]}),
    )?;
    sect(&mut host, 1, "kiem_tong", "l2", Some("truong_lao"))?;
    let v1 = sim_core::ProvinceId::from_raw(1).ok_or("v1")?;
    let prov = json!({"id": "v1", "name": "V", "region_id": "r1", "seat_place": "l2",
                      "places": ["l2"], "buildings": {"road": 2}});
    host.db_mut().provinces.insert_with_id(v1, rec(prov)?);
    stand_at(&mut host, 2);
    let fund = || abode("fund_building", Some("v1"), Some("road#3"), None, 1);
    standing(&mut host, 1, -5.0, json!({}))?;
    refused(&cmd(&mut host, fund()), "hostile_standing");
    standing(
        &mut host,
        1,
        60.0,
        json!({"extras": {"expelled_from_sect": true}}),
    )?;
    refused(&cmd(&mut host, fund()), "hostile_standing");
    standing(&mut host, 1, 60.0, json!({}))?;
    ack(&cmd(&mut host, fund()));
    let b = host
        .db()
        .provinces
        .get(v1)
        .and_then(|p| p.buildings.clone());
    let road = b.map(|b| b["road"].clone()).unwrap_or_default();
    // RC16-5A-19: `fund_building` queues a timed order (`state: "building"`, `target: 3`) instead of instant level bump.
    let level = road.as_i64().or_else(|| road["level"].as_i64());
    assert_eq!(level, Some(2), "{road}");
    assert_eq!(road["target"].as_i64(), Some(3), "{road}");
    assert_eq!(road["state"].as_str(), Some("building"), "{road}");
    Ok(())
}

#[test]
fn rc15_5a_40_treasury_goods_keep_the_shelf_gates() -> Res {
    let (mut host, _) = base(40, 2)?;
    sect(&mut host, 1, "kiem_tong", "l1", Some("ngoai_mon"))?;
    for (n, rarity, lost) in [(20, 3, false), (21, 1, true), (22, 1, false)] {
        let raw = json!({"owner_id": "sect:s1", "kind": "material", "template_id": "tinh_thiet",
                         "rarity": rarity, "value": 20.0, "lost": lost});
        item(&mut host, n, raw)?;
    }
    host.db_mut().rebuild_indices();
    let buy = |id: &str| Command::SectBuyItem {
        item_id: id.to_owned(),
        qty: 1,
    };
    refused(&cmd(&mut host, buy("i20")), "rank_too_low");
    assert!(matches!(cmd(&mut host, buy("i21")), Reply::Error { .. }));
    ack(&cmd(&mut host, buy("i22")));
    let owner = host
        .db()
        .items
        .get(iid(22))
        .and_then(|i| i.owner_id.clone());
    assert_eq!(owner.as_deref(), Some("p1"));
    Ok(())
}

#[test]
fn rc15_5a_56_58_array_fees_reach_the_keeper_and_l_kinds_are_projects() -> Res {
    let (mut host, _) = base(56, 2)?;
    for (n, holder) in [(2, "s1"), (3, "")] {
        let raw = json!({"kind": "city", "holder": holder, "tile": [60 * n, 50],
                         "array": {"teleport": true}});
        place(&mut host, n, raw)?;
    }
    sect(&mut host, 1, "kiem_tong", "l2", None)?;
    stand_at(&mut host, 2);
    let before = lt(&host, &Holder::Player);
    ack(&cmd(&mut host, misc("teleport", Some("l3"), None)));
    let fee = before - lt(&host, &Holder::Player);
    let kept = lt(&host, &Holder::Sect(sid(1)));
    assert!(0.0 < kept && kept < fee, "keeper got {kept} of {fee}");
    let back = lt(&host, &Holder::Player);
    ack(&cmd(&mut host, misc("teleport", Some("l2"), None)));
    assert!(lt(&host, &Holder::Player) < back);
    assert_eq!(lt(&host, &Holder::Sect(sid(1))), kept, "unheld: all burned");

    edit(&mut host, 1, |p| p.abode_grade = Some(4));
    stand_at(&mut host, 1);
    let found = misc("commission_own_great_project", Some("linh_dien"), None);
    ack(&cmd(&mut host, found));
    let kind = host.db().great_projects.get("l1").map(|g| g.kind.clone());
    assert_eq!(kind.as_deref(), Some("linh_dien"));
    Ok(())
}

#[test]
fn rc15_5a_59_prep_choices_need_their_way_node() -> Res {
    let (mut host, g) = base(59, 1)?;
    let gated = g.dao_prep_choices.iter().find(|d| {
        d.get("requires_effect")
            .and_then(sim_data::DataVal::as_str)
            .is_some_and(|s| !s.is_empty())
    });
    let id = gated
        .and_then(|d| d.get("id")?.as_str())
        .ok_or("no gated choice")?;
    for slot in [id, "made_up"] {
        let set = misc("set_prep_choice_preset", Some(slot), Some("default"));
        refused(&cmd(&mut host, set), "prep_not_unlocked");
    }
    assert!(me(&host)?.prep_choice_presets.is_none());
    Ok(())
}

#[test]
fn rc15_5a_61_plant_plan_counts_only_plots_it_replanted() -> Res {
    let (mut host, g) = base(61, 1)?;
    let recipe = g
        .items_recipes
        .recipes
        .iter()
        .map(|(_, k, _)| k.to_owned())
        .find(|k| {
            sim_rules::crafting::alchemy::recipe_from_gd(&g, k).is_some_and(|r| {
                r.ingredients.iter().any(|i| {
                    matches!(
                        i,
                        sim_rules::crafting::alchemy::RecipeIngredient::MainHerb { .. }
                    )
                })
            })
        })
        .ok_or("no recipe with a main herb")?;
    let herb = json!({"kind": "herb", "template_id": "ngung_khi_thao", "plot": 0, "age": 90.0});
    item(&mut host, 20, herb)?;
    // No market serves this home, so the ripe plot is harvested but no seed can be bought.
    let reply = cmd(
        &mut host,
        abode("apply_plant_plan", None, None, Some(&recipe), 1),
    );
    let msg = ack(&reply);
    assert!(msg.contains("harvested=1, planted=0"), "{msg}");
    Ok(())
}

#[test]
fn rc15_5a_63_full_id_tables_refuse_before_any_charge() -> Res {
    let (mut host, _) = base(63, 1)?;
    host.db_mut()
        .next_ids
        .insert("places".to_owned(), sim_core::MAX_TABLE_ID + 1);
    let before = lt(&host, &Holder::Player);
    let open = abode("open_abode", Some("55,50"), None, None, 1);
    refused(&cmd(&mut host, open), "alloc_failed");
    assert_eq!(lt(&host, &Holder::Player), before);
    assert_eq!(me(&host)?.home_id.as_deref(), Some("l1"));
    Ok(())
}
