//! Wave 15 Sub-Lane `5A` regression tests, Part 2: combat settlement, breakthroughs, tribulations,
//! and crafting (`RC15-5A-09/11/12/13/14/15/20/30/37/38/47/50/51/66/69`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireError, WireRequest};
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId, PlaceId};
use sim_data::{DataVal, FsAssetSource, GameData, PersonRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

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
    let bytes = host.post(&serde_json::to_vec(&req).unwrap_or_default());
    serde_json::from_slice(&bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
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
    assert!(
        matches!(reply, Reply::Error { error } if error.code == want),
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

fn person(host: &SimHost, n: u32) -> Result<&PersonRecord, String> {
    host.db().people.get(pid(n)).ok_or(format!("p{n} missing"))
}

fn edit(host: &mut SimHost, n: u32, f: impl FnOnce(&mut PersonRecord)) {
    if let Some(p) = host.db_mut().people.get_mut(pid(n)) {
        f(p);
    }
}

/// Player `p1` at the top of `realm`, at home in `l1`, with Realm-tribulations off.
fn host_at(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let place = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "town", "market": true, "density": 4.0,
        "qi": {"shares": {"moc": 30.0, "hoa": 30.0, "kim": 20.0, "thuy": 10.0, "tho": 10.0}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);
    for (n, name) in [(1, "Lin Mo"), (2, "Han Shi")] {
        let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
        let tv = sim_rules::cultivation::ladder::bar_cost(&g, realm) + 200.0;
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
            "tu_vi": tv, "vitality": 1.0, "location_id": "l1", "home_id": "l1", "attitude": 40, "met_player": true,
            "skills": {"luyen_khi": {"level": 7, "xp": 0.0}, "dan_dao": {"level": 5, "xp": 0.0}},
            "linh_can": {"elements": {"kim": 75.0, "moc": 75.0, "hoa": 75.0, "thuy": 75.0, "tho": 75.0}},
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
        .mint(&Holder::Player, 50_000.0, &MoneyCause::Custom("t".into()));
    let s = host.session_mut();
    s.player_id = "p1".to_owned();
    s.playthrough_mode = "continue".to_owned();
    s.playthrough_status = "active".to_owned();
    s.tribulation_enabled = false;
    Ok((host, g))
}

fn add_item(host: &mut SimHost, n: u32, raw: Value) -> Result<String, String> {
    let mut rec: sim_data::ItemRecord = serde_json::from_value(raw).map_err(|e| e.to_string())?;
    rec.id = format!("i{n}");
    host.db_mut().upsert_item(iid(n), rec);
    Ok(format!("i{n}"))
}

fn qty(host: &SimHost, n: u32) -> f64 {
    host.db()
        .items
        .get(iid(n))
        .map_or(0.0, |it| it.qty.unwrap_or(1.0))
}

fn talisman_where(g: &GameData, want: impl Fn(&str, bool) -> bool) -> Result<String, String> {
    g.crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            let dual = t.fields.get("dual_use_combat").and_then(DataVal::as_bool) == Some(true);
            want(&t.category, dual)
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no talisman of that category".to_owned())
}

fn slot(tpl: &str) -> Command {
    Command::CraftAction {
        action: "slot_talisman".to_owned(),
        recipe_id: tpl.to_owned(),
        qty: 1,
        target_item_id: None,
        herb_picks: None,
    }
}

fn refine(op: &str, item: Option<&str>, recipe: Option<&str>, mats: &[&str]) -> Command {
    Command::RefiningOp {
        op: op.to_owned(),
        item_id: item.map(str::to_owned),
        recipe_id: recipe.map(str::to_owned),
        tier: Some(1),
        material_ids: mats.iter().map(|m| (*m).to_owned()).collect(),
        extra_key: None,
        variant_elem: None,
        bound: None,
    }
}

fn breakthrough(pill: Option<&str>, burn_life: Option<bool>) -> Command {
    Command::AttemptBreakthrough {
        pill_item_id: pill.map(str::to_owned),
        use_talisman: false,
        burn_life,
        confirm_bare: None,
    }
}

/// First host seed whose opening RNG rolls satisfy `want` (the breakthrough roll comes first).
fn seed_where(want: impl Fn(f64, f64) -> bool) -> Result<u64, String> {
    (0..2_000_000_u64)
        .find(|&s| {
            let mut r = GodotPcg32::from_seed(s);
            let first = f64::from(r.randf());
            want(first, f64::from(r.randf()))
        })
        .ok_or("no seed with such rolls".to_owned())
}

fn next_realm_pill(g: &GameData, realm: usize) -> Result<String, String> {
    g.realms
        .iter()
        .nth(realm + 1)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref()?.get("item_tag")?.as_str())
        .map(str::to_owned)
        .ok_or("no breakthrough pill".to_owned())
}

fn give_pill(host: &mut SimHost, tpl: &str, n: f64, quality: i64) -> Result<String, String> {
    add_item(
        host,
        30,
        json!({"owner_id": "p1", "kind": "pill", "template_id": tpl, "qty": n, "quality": quality}),
    )
}

#[test]
fn rc15_5a_09_talisman_slot_checks_category_realm_and_template_fallback() -> Res {
    let (mut host, g) = host_at(9, 0)?;
    let prep = talisman_where(&g, |c, dual| c == "fight_prep" && !dual)?;
    let utility = talisman_where(&g, |c, dual| c == "world_utility" && !dual)?;
    for (n, tpl, tier) in [
        (10, "hoa_cau", 4),
        (11, prep.as_str(), 0),
        (12, utility.as_str(), 0),
    ] {
        add_item(
            &mut host,
            n,
            json!({"owner_id": "p1", "kind": "talisman", "template_id": tpl, "tier": tier, "qty": 2.0}),
        )?;
    }
    assert_err(&cmd(&mut host, slot("hoa_cau")), "realm_too_low");
    assert_err(&cmd(&mut host, slot(&prep)), "invalid_talisman_category");
    assert_err(&cmd(&mut host, slot(&utility)), "invalid_talisman_category");
    assert!(person(&host, 1)?.slotted_talismans.is_none());
    // Imported stacks may carry only the legacy `template` key.
    host.db_mut().remove_item(iid(10));
    add_item(
        &mut host,
        13,
        json!({"owner_id": "p1", "kind": "talisman", "template": "hoa_cau", "tier": 0, "qty": 2.0}),
    )?;
    assert_ack(&cmd(&mut host, slot("hoa_cau")));
    let slotted = person(&host, 1)?.slotted_talismans.clone();
    assert_eq!(slotted.and_then(|v| v.as_array().map(Vec::len)), Some(1));
    Ok(())
}

#[test]
fn rc15_5a_30_unslotting_shifts_the_guards_of_later_slots() -> Res {
    let (mut host, _) = host_at(30, 1)?;
    edit(&mut host, 1, |p| {
        p.slotted_talismans = Some(json!([
            {"template_id": "a", "slot": 0}, {"template_id": "b", "slot": 1},
            {"template_id": "c", "slot": 2}
        ]));
        p.extras.insert(
            "combat_talisman_guards".to_owned(),
            json!({"0": "guard_a", "2": "guard_c"}),
        );
    });
    assert_ack(&cmd(
        &mut host,
        Command::TalismanOp {
            op: "unslot_talisman".to_owned(),
            pattern_id: None,
            item_id: None,
            slot_index: Some(0),
            flag: None,
        },
    ));
    let p = person(&host, 1)?;
    let names: Vec<&str> = p
        .slotted_talismans
        .as_ref()
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|v| v["template_id"].as_str())
        .collect();
    assert_eq!(names, ["b", "c"]);
    let guards = p.extras.get("combat_talisman_guards").cloned();
    assert_eq!(guards, Some(json!({"1": "guard_c"})), "guards follow slots");
    Ok(())
}

#[test]
fn rc15_5a_11_burning_life_is_asked_for_per_command() -> Res {
    // Same seed, same failing first roll: only the explicit opt-in burns life and retries.
    let seed = seed_where(|first, _| first > 0.9995)?;
    let run = |burn: Option<bool>| -> Result<SimHost, String> {
        let (mut host, g) = host_at(seed, 0)?;
        edit(&mut host, 1, |p| p.capabilities = Some(json!([23])));
        let pill = give_pill(&mut host, &next_realm_pill(&g, 0)?, 3.0, 0)?;
        assert_ack(&cmd(&mut host, breakthrough(Some(&pill), burn)));
        Ok(host)
    };
    let used_23 = |p: &PersonRecord| p.cap_used.as_ref().is_some_and(|v| v.get("23").is_some());
    let (plain, declined, burned) = (run(None)?, run(Some(false))?, run(Some(true))?);
    let (plain, declined) = (person(&plain, 1)?, person(&declined, 1)?);
    let burned = person(&burned, 1)?;
    assert_eq!(plain.realm_index, 0, "the first roll must fail");
    assert!(!used_23(plain) && !used_23(declined));
    assert_eq!(plain.age, declined.age);
    assert_eq!(plain.attempt_log.len(), 1);
    assert!(used_23(burned));
    assert!(burned.age > plain.age + 0.5, "burning life costs years");
    assert_eq!(burned.attempt_log.len(), 2, "and buys a second roll");
    Ok(())
}

#[test]
fn rc15_5a_12_47_realm_step_awakens_variants_and_records_its_age() -> Res {
    let variants = |h: &SimHost| -> Result<usize, String> {
        let lc = person(h, 1)?.linh_can.clone().unwrap_or_default();
        Ok(lc
            .get("variants")
            .and_then(Value::as_object)
            .map_or(0, serde_json::Map::len))
    };
    // The first roll passes the breakthrough and the second forms the first eligible variant.
    let lucky = seed_where(|first, second| first < 0.001 && second < 0.01)?;
    let unlucky = seed_where(|first, second| first > 0.9995 && second < 0.01)?;
    for (seed, caps, realm, formed) in [
        (lucky, json!([24]), 1, true),
        (lucky, json!([]), 1, false),
        (unlucky, json!([24]), 0, false),
    ] {
        let (mut host, g) = host_at(seed, 0)?;
        edit(&mut host, 1, |p| p.capabilities = Some(caps.clone()));
        let pill = give_pill(&mut host, &next_realm_pill(&g, 0)?, 1.0, 3)?;
        assert_ack(&cmd(&mut host, breakthrough(Some(&pill), None)));
        let p = person(&host, 1)?;
        assert_eq!(p.realm_index, realm, "caps {caps}");
        assert_eq!(variants(&host)? > 0, formed, "caps {caps}, realm {realm}");
        let age = p.breakthrough_ages.as_ref().and_then(|a| a["1"].as_f64());
        assert_eq!(age.is_some(), realm == 1, "{age:?}");
    }
    Ok(())
}

#[test]
fn rc15_5a_38_unmet_condition_with_the_right_pill_asks_first() -> Res {
    // Realm 1 -> 2 needs dense land; the held pill must not be ignored for a silent bare roll.
    let g = gd()?;
    let mut proven = false;
    for realm in 0..4_usize {
        let (mut host, _) = host_at(38, realm as i64)?;
        if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
            pl.density = Some(0.1);
        }
        edit(&mut host, 1, |p| {
            p.linh_can = Some(json!({"elements": {"kim": 5.0}}));
            p.thien_phu = None;
        });
        let pill = give_pill(&mut host, &next_realm_pill(&g, realm)?, 1.0, 1)?;
        let reply = cmd(&mut host, breakthrough(None, None));
        if !matches!(&reply, Reply::Error { error } if error.code == "needs_confirm") {
            continue;
        }
        assert_eq!(qty(&host, 30), 1.0);
        assert_eq!(person(&host, 1)?.bare_attempts, 0);
        assert!(person(&host, 1)?.attempt_log.is_empty());
        assert_err(
            &cmd(&mut host, breakthrough(Some(&pill), None)),
            "needs_confirm",
        );
        proven = true;
    }
    assert!(
        proven,
        "no realm step has an unmet condition in this fixture"
    );
    Ok(())
}

fn arm(host: &mut SimHost, raw: &str) -> Reply {
    cmd(
        host,
        Command::WorldMiscOp {
            op: "set_combat_belt_pill".to_owned(),
            target_id: Some(raw.to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    )
}

fn healing_belt_pill(g: &GameData) -> Result<(String, String), String> {
    let find = |want: bool| {
        g.items_recipes
            .recipes
            .iter()
            .find(|(_, _, r)| {
                let trig = r
                    .combat_belt
                    .as_ref()
                    .and_then(|b| b.get("trigger")?.as_str());
                if want {
                    let tox = r
                        .combat_belt
                        .as_ref()
                        .and_then(|b| b.get("dan_doc")?.as_f64());
                    trig == Some("hp_below") && tox.unwrap_or(0.0) > 0.0
                } else {
                    r.combat_belt.is_none()
                }
            })
            .map(|(_, k, _)| k.to_owned())
    };
    Ok((
        find(true).ok_or("belt pill")?,
        find(false).ok_or("plain pill")?,
    ))
}

#[test]
fn rc15_5a_13_50_51_spar_uses_up_the_belt_pill_and_bruises_the_loser() -> Res {
    let (mut fired, mut losses) = (0, 0);
    for seed in 0..24_u64 {
        let (mut host, g) = host_at(seed, 2)?;
        // A far stronger rival on odd seeds, so both sides of the bout get to lose.
        edit(&mut host, 2, |p| {
            p.realm_index = if seed % 2 == 1 { 3 } else { 2 };
        });
        let (pill, _) = healing_belt_pill(&g)?;
        give_pill(&mut host, &pill, 1.0, 1)?;
        assert_ack(&arm(&mut host, "i30"));
        assert_ack(&cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".to_owned(),
                verb: "spar".to_owned(),
                note: None,
            },
        ));
        let p = person(&host, 1)?;
        let armed = p.extras.contains_key("combat_belt_pill");
        let used = qty(&host, 30) < 0.5;
        assert_eq!(used, !armed, "an empty stack leaves the belt");
        assert_eq!(
            used,
            p.dan_doc > 0.0,
            "toxicity comes only from a used pill"
        );
        assert!(p.fight_meters.is_none(), "RC15-5A-50: spars save no meters");
        fired += usize::from(used);
        // RC15-5A-51: exactly one side is bruised, and nobody dies.
        let v = [p.vitality, person(&host, 2)?.vitality];
        assert_eq!(v.iter().filter(|x| **x < 1.0 - 1e-9).count(), 1, "{v:?}");
        assert!(v.iter().all(|x| *x > 0.0));
        losses += usize::from(v[0] < 1.0 - 1e-9);
        if fired > 0 && losses > 0 {
            break;
        }
    }
    assert!(fired > 0, "the belt pill never fired");
    assert!(losses > 0, "the player never lost");
    Ok(())
}

#[test]
fn rc15_5a_66_belt_takes_only_owned_combat_pills_up_to_its_size() -> Res {
    let (mut host, g) = host_at(66, 2)?;
    let (belt, plain) = healing_belt_pill(&g)?;
    give_pill(&mut host, &belt, 5.0, 1)?;
    add_item(
        &mut host,
        31,
        json!({"owner_id": "p1", "kind": "pill", "template": plain, "qty": 1.0}),
    )?;
    assert_err(&arm(&mut host, "i99"), "not_owned");
    assert_err(&arm(&mut host, "i31"), "not_combat_pill");
    assert_err(&arm(&mut host, "i30,i30,i30,i30"), "belt_full");
    assert_ack(&arm(&mut host, "i30"));
    assert!(person(&host, 1)?.extras.contains_key("combat_belt_pill"));
    assert_ack(&arm(&mut host, ""));
    assert!(!person(&host, 1)?.extras.contains_key("combat_belt_pill"));
    Ok(())
}

fn build_pavilion(host: &mut SimHost) -> Res {
    let gp = serde_json::from_value(json!({
        "id": "l1", "place_id": "l1", "kind": "tinh_that", "owner_player_id": "p1",
        "stage": 9, "refinement": 4, "standing_state": "intact"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().great_projects.insert("l1".to_owned(), gp);
    Ok(())
}

#[test]
fn rc15_5a_13_15_sanctuary_and_belt_pills_stay_out_of_realm_tribulations() -> Res {
    let result_of = |h: &SimHost| -> Result<Option<Value>, String> {
        Ok(person(h, 1)?.extras.get("last_tribulation_result").cloned())
    };
    let (mut host, g) = host_at(seed_where(|first, _| first < 0.0005)?, 2)?;
    host.session_mut().tribulation_enabled = true;
    build_pavilion(&mut host)?;
    let (belt, _) = healing_belt_pill(&g)?;
    add_item(
        &mut host,
        40,
        json!({"owner_id": "p1", "kind": "pill", "template_id": belt, "qty": 1.0, "quality": 1}),
    )?;
    assert_ack(&arm(&mut host, "i40"));
    let pill = give_pill(&mut host, &next_realm_pill(&g, 2)?, 1.0, 3)?;
    assert_ack(&cmd(&mut host, breakthrough(Some(&pill), None)));
    let res = result_of(&host)?.ok_or("the breakthrough must reach its tribulation")?;
    assert_eq!(res["sanctuary_prep_mult"].as_f64(), Some(1.0));
    assert_eq!(res["bonus_rest_pulses"].as_u64(), Some(0));
    assert_eq!(qty(&host, 40), 1.0, "belt pills never enter a tribulation");

    let (mut host, _) = host_at(15, 4)?;
    host.session_mut().tribulation_enabled = true;
    build_pavilion(&mut host)?;
    edit(&mut host, 1, |p| {
        p.level = 110;
        p.level_peak = 110;
    });
    assert_ack(&cmd(&mut host, Command::AttemptAscension));
    let res = result_of(&host)?.ok_or("ascension must record a result")?;
    assert!(res["sanctuary_prep_mult"].as_f64().unwrap_or(0.0) > 1.0);
    Ok(())
}

/// Stones paid to temper one artifact, given the home works and formations.
fn temper_cost(qi: Value, formations: Value) -> Result<f64, String> {
    let (mut host, _) = host_at(14, 3)?;
    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.qi = Some(qi);
    }
    edit(&mut host, 1, |p| p.formations = Some(formations));
    let art = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "artifact", "base": "phi_kiem", "element": "kim",
               "tier": 1, "grade": 1, "qty": 1.0, "attack": 12.0,
               "affixes": [{"id": "duong_cong", "word": "DC", "stat": "attack", "op": "add",
                            "value": 5.0, "scope": "combat"}]}),
    )?;
    let mat = add_item(
        &mut host,
        11,
        json!({"owner_id": "p1", "kind": "material", "template_id": "han_ngoc",
               "element": "thuy", "rarity": 2, "value": 200.0, "qty": 2.0}),
    )?;
    let before = host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut host,
        refine("temper_affixes", Some(&art), None, &[&mat]),
    ));
    Ok(before - host.db().ledger.balance(&Holder::Player))
}

#[test]
fn rc15_5a_14_only_a_standing_furnace_work_cuts_refining_fuel() -> Res {
    let furnace = |lv: i64| json!({"layer1": {"p1": {"earth_fire_furnace": {"level": lv}}}});
    let bare = temper_cost(json!({}), json!({}))?;
    let alchemy_formation = temper_cost(json!({}), json!({"dia_hoa_dan": 5}))?;
    assert_eq!(alchemy_formation, bare, "dia_hoa_dan is no furnace");
    assert!(temper_cost(furnace(3), json!({}))? < bare);
    for key in ["earth_fire_furnace", "w:earth_fire_furnace"] {
        let mut dormant = furnace(3);
        dormant["abode"] = json!({"dormant": [key]});
        assert_eq!(temper_cost(dormant, json!({}))?, bare, "{key} is dormant");
    }
    let left = json!({"layer1": {"p1": {"earth_fire_furnace": {"level": 3, "left": true}}}});
    assert_eq!(temper_cost(left, json!({}))?, bare);
    Ok(())
}

#[test]
fn rc15_5a_20_one_brew_a_season_two_with_capability_10() -> Res {
    let brew = |caps: Value, n: u32| -> Result<(Reply, f64), String> {
        let (mut host, _) = host_at(20, 1)?;
        edit(&mut host, 1, |p| p.capabilities = Some(caps));
        add_item(
            &mut host,
            10,
            json!({"owner_id": "p1", "kind": "herb", "template_id": "ngung_khi_thao",
                   "age": 10.0, "qty": 12.0}),
        )?;
        let reply = cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: "tu_khi_dan".to_owned(),
                qty: n,
                target_item_id: None,
                herb_picks: None,
            },
        );
        let used = person(&host, 1)?.season_time_used.unwrap_or(0.0);
        Ok((reply, used))
    };
    let (one, used) = brew(json!([]), 1)?;
    assert_ack(&one);
    assert!((used - 1.0).abs() < 1e-9);
    assert_err(&brew(json!([]), 2)?.0, "invalid_qty");
    let (one, used) = brew(json!([10]), 1)?;
    assert_ack(&one);
    assert!((used - 0.5).abs() < 1e-9);
    let (two, used) = brew(json!([10]), 2)?;
    assert_ack(&two);
    assert!((used - 1.0).abs() < 1e-9);
    assert_err(&brew(json!([10]), 3)?.0, "invalid_qty");
    Ok(())
}

#[test]
fn rc15_5a_37_shield_prep_needs_a_real_shield() -> Res {
    let (mut host, _) = host_at(37, 2)?;
    let prep = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "talisman", "template_id": "huyen_thuan_phu",
               "tier": 1, "qty": 2.0}),
    )?;
    let set = |id: &str| Command::SetFightPrep {
        preset_slot: "foreseen".to_owned(),
        offense_talisman: None,
        defense_talisman: Some(id.to_owned()),
    };
    let refused = cmd(&mut host, set(&prep));
    assert!(matches!(refused, Reply::Error { .. }), "got {refused:?}");
    let ward = add_item(
        &mut host,
        11,
        json!({"owner_id": "p1", "kind": "talisman", "template_id": "kim_cuong",
               "tier": 1, "qty": 1.0}),
    )?;
    edit(&mut host, 1, |p| {
        p.slotted_talismans = Some(json!([{"item_id": ward, "template_id": "kim_cuong"}]));
    });
    assert_ack(&cmd(&mut host, set(&prep)));
    Ok(())
}

#[test]
fn rc15_5a_69_variant_forge_validates_the_material_mix() -> Res {
    let (mut host, _) = host_at(69, 3)?;
    let kim = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "material", "template_id": "tinh_thiet",
               "element": "kim", "rarity": 3, "value": 900.0, "qty": 2.0}),
    )?;
    let forge = |variant: &str| Command::RefiningOp {
        op: "custom_forge".to_owned(),
        item_id: None,
        recipe_id: Some("phi_kiem".to_owned()),
        tier: Some(1),
        material_ids: vec![kim.clone()],
        extra_key: None,
        variant_elem: Some(variant.to_owned()),
        bound: None,
    };
    let lt0 = host.db().ledger.balance(&Holder::Player);
    let refused = cmd(&mut host, forge("loi"));
    assert!(matches!(refused, Reply::Error { .. }), "got {refused:?}");
    assert_eq!(host.db().ledger.balance(&Holder::Player), lt0);
    assert_eq!(qty(&host, 10), 2.0, "a refused forge costs nothing");
    Ok(())
}
