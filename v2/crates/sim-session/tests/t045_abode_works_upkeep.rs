//! Wave 2 `T-045` (`RC-034`, `RC-036`) integration & property tests:
//! 1. `private_spring`, `focus_array`, `qi_channel` feed shared density, land affinity, and herb growth.
//! 2. Standing formation yearly upkeep (`formations::upkeep_with_gp`) + graceful fade + `MoneyCause::Abode`.
//! 3. Recurring residence rent with 2-season grace, `origin: true` exemption, and `MoneyCause::Abode`.
//! 4. Grade `g` budget anchoring (`linh_thach_max[g - 1]`) killing the 3,750× realm-timing exploit.
//! 5. Lv.1 `earth_fire_furnace` / `talisman_altar` base cost tuning with uncapped `cost_growth`.
//! 6. 240-case randomized conservation property test (`|ledger_gap| < 1e-5`, zero partial drains).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord,
};
use sim_rules::crafting::formations::{TuLinhUpkeepDiscount, upkeep_with_gp};
use sim_session::SimHost;
use sim_session::views::craft_abode::{build_abode_detail_with_data, build_place_detail_with_data};
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::provinces::cave_abode::{
    grade_cost, grade_upkeep, init_cave_abode_from_gd, work_cost_lt, work_def,
};
use sim_world::provinces::{
    damped_share_density, effective_element_shares, herb_effective_density,
    share_works_density_bonus,
};

type TestRes<T = ()> = Result<T, String>;

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data")
}

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        GameData::load(&FsAssetSource::new(data_dir(), None))
            .map(Arc::new)
            .map_err(|e| format!("GameData load failed: {e}"))
    })
    .clone()
}

fn fresh_host(seed: u64) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);
    let (session, db) = generate_world(&gd, seed, &WorldGenOptions::default())
        .map_err(|e| format!("generate_world failed: {e}"))?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    host.session_mut().clone_from(&session);
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, false);
    Ok(host)
}

fn dispatch_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).map_err(|e| format!("encode cmd: {e}"))?;
    serde_json::from_slice(&host.post(&bytes)).map_err(|e| format!("decode reply: {e}"))
}

fn burned_for_cause(host: &SimHost, cause: &MoneyCause) -> f64 {
    serde_json::to_value(&host.db().ledger)
        .ok()
        .and_then(|v| v.get("burned")?.get(cause.as_key())?.as_f64())
        .unwrap_or(0.0)
}

fn player_id(host: &SimHost) -> TestRes<PersonId> {
    host.session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("bad player_id: {e}"))
}

fn set_player_purse(host: &mut SimHost, target: f64) {
    let cur = host.db().ledger.balance(&Holder::Player);
    if target > cur {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            (target - cur).round(),
            &MoneyCause::Custom("t045_seed".to_owned()),
        );
    } else if cur > target {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            (cur - target).round(),
            &MoneyCause::Custom("t045_trim".to_owned()),
        );
    }
}

fn clear_pending_modals(host: &mut SimHost) {
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    host.session_mut().pending_tribulation_reward = Value::Null;
}

fn isolate_player_home(host: &mut SimHost, pid: PersonId) -> TestRes<(String, PlaceId)> {
    let home_str = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("no player home")?;
    let home_lid = parse_prefixed_id::<PlaceId>("l", &home_str).ok_or("bad home id")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_str.clone());
        p.location_id = Some(home_str.clone());
        p.sect_id = None;
        p.sect_rank = None;
        p.formations = None;
        p.abode_grade = None;
        p.extras.shift_remove("abode_works");
        p.extras.shift_remove("abode_work_levels");
        p.extras.shift_remove("dormant_works");
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        let mut qi = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        qi.remove("abode");
        qi.remove("residences");
        qi.remove("layer1");
        qi.remove("layer2");
        pl.qi = Some(Value::Object(qi));
    }
    Ok((home_str, home_lid))
}

#[test]
fn t045_rc034_abode_works_boost_density_land_match_and_herb_growth() -> TestRes {
    let gd = shared_gd()?;
    // Pure helper checks: `qi_channel`, `private_spring`, `focus_array` feed shares + damped density.
    let base_place = PlaceRecord {
        id: "l10".to_owned(),
        name: "Test Valley".to_owned(),
        kind: Some("abode".to_owned()),
        density: Some(0.8),
        temp_c: Some(20.0),
        rain_mm: Some(1200.0),
        qi: Some(json!({
            "land_density": 0.8,
            "shares": {"kim": 10.0, "moc": 10.0, "thuy": 10.0, "hoa": 10.0, "tho": 10.0},
            "variants": {}
        })),
        ..PlaceRecord::default()
    };
    let mut boosted_place = base_place.clone();
    boosted_place.qi = Some(json!({
        "land_density": 0.8,
        "shares": {"kim": 10.0, "moc": 10.0, "thuy": 10.0, "hoa": 10.0, "tho": 10.0},
        "variants": {},
        "layer2": {
            "qi_channel": {"level": 3, "element": "hoa"}
        },
        "layer1": {
            "p1": {
                "private_spring": {"level": 2, "element": "hoa", "unpaid": 0},
                "focus_array": {"level": 2, "element": "hoa", "unpaid": 0}
            }
        },
        "abode": {"owner": "p1", "grade": 3, "state": "open", "dormant": []}
    }));
    let (sh_base, _) = effective_element_shares(&gd, &base_place, Some("p1"), None, true);
    let (sh_boost, _) = effective_element_shares(&gd, &boosted_place, Some("p1"), None, true);
    // qi_channel Lv3 (+6) + private_spring Lv2 (+4) + focus_array Lv2 (+8) = +18 hoa share!
    assert!(
        ((sh_boost.get("hoa").copied().unwrap_or(0.0)
            - sh_base.get("hoa").copied().unwrap_or(0.0))
            - 18.0)
            .abs()
            < 1e-6,
        "expected +18 hoa share from qi_channel+private_spring+focus_array"
    );
    let (l2_d, l1_d) = share_works_density_bonus(&gd, &boosted_place, Some("p1"), None);
    assert!(l2_d > 0.0 && l1_d > 0.0, "expected positive damped density");
    assert!(
        damped_share_density(100.0) > damped_share_density(50.0)
            && damped_share_density(50.0) > damped_share_density(10.0),
        "damped_share_density must be strictly monotonic and uncapped"
    );
    let d_base = herb_effective_density(&gd, &base_place, Some("p1"), None);
    let d_boost = herb_effective_density(&gd, &boosted_place, Some("p1"), None);
    assert!(
        d_boost > d_base + 0.05,
        "herb d_eff must rise with abode share works ({d_base} -> {d_boost})"
    );

    // Dormant & left Layer-1 works must contribute 0.0.
    let mut dormant_place = boosted_place.clone();
    if let Some(q) = dormant_place.qi.as_mut().and_then(Value::as_object_mut) {
        q.insert(
            "abode".to_owned(),
            json!({"owner": "p1", "grade": 3, "state": "open", "dormant": ["w:private_spring", "focus_array"]}),
        );
    }
    let (_, l1_d_dorm) = share_works_density_bonus(&gd, &dormant_place, Some("p1"), None);
    assert!(
        l1_d_dorm.abs() < 1e-12,
        "dormant layer-1 share works must contribute 0 density, got {l1_d_dorm}"
    );

    // Live ticker check: two identical seeded hosts, one with `private_spring` + `focus_array` + `qi_channel`
    // targeting Fire (`hoa`), proving both seasonal cultivation `tu_vi` AND planted Fire herb aging increase!
    let fire_herb_id = gd
        .items_herbs
        .herbs
        .iter()
        .find(|(_, _, h)| {
            (h.element == "hoa" || h.elements.iter().any(|e| e == "hoa")) && h.rarity >= 3
        })
        .or_else(|| {
            gd.items_herbs
                .herbs
                .iter()
                .find(|(_, _, h)| h.element == "hoa" || h.elements.iter().any(|e| e == "hoa"))
        })
        .map(|(_, _, h)| h.id.clone())
        .ok_or("no fire herb in GameData")?;
    let fire_hdef = gd
        .items_herbs
        .herbs
        .get_by_key(&fire_herb_id)
        .ok_or("missing fire hdef")?;

    let setup_run = |with_works: bool| -> TestRes<(f64, f64)> {
        let mut host = fresh_host(4501)?;
        let pid = player_id(&host)?;
        let pid_s = pid.to_string();
        let (_home_str, home_lid) = isolate_player_home(&mut host, pid)?;
        set_player_purse(&mut host, 5_000.0);
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.linh_can = Some(json!({"elements": {"hoa": 90.0}, "variants": {}}));
            p.tu_vi = 0.0;
        }
        if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
            pl.kind = Some("abode".to_owned());
            pl.density = Some(0.8);
            // Climate matched to the chosen fire herb so only element share + density differentiate growth.
            pl.temp_c = Some(-20.0 + fire_hdef.temp_ideal / 100.0 * 50.0);
            pl.rain_mm = Some(fire_hdef.rain_ideal / 100.0 * 4000.0);
            let mut qi = json!({
                "land_density": 0.8,
                "shares": {"kim": 25.0, "moc": 25.0, "thuy": 25.0, "hoa": 5.0, "tho": 20.0},
                "variants": {},
                "abode": {"owner": pid_s, "grade": 3, "state": "open", "claim_season": true, "dormant": []}
            });
            if with_works {
                qi["layer2"] = json!({"qi_channel": {"level": 4, "element": "hoa"}});
                qi["layer1"] = json!({
                    pid_s.clone(): {
                        "private_spring": {"level": 3, "element": "hoa", "unpaid": 0},
                        "focus_array": {"level": 3, "element": "hoa", "unpaid": 0}
                    }
                });
            }
            pl.qi = Some(qi);
        }
        let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc item")?;
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(fire_herb_id.clone()),
                name: Some(fire_hdef.name.clone()),
                kind: Some("herb".to_owned()),
                owner_id: Some(pid_s),
                qty: Some(1.0),
                plot: Some(json!(0)),
                age: Some(0.0),
                ..ItemRecord::default()
            },
        );
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
        let tu_vi = host.db().people.get(pid).map_or(0.0, |p| p.tu_vi);
        let age = host.db().items.get(iid).and_then(|i| i.age).unwrap_or(0.0);
        Ok((tu_vi, age))
    };

    let (tu_vi_plain, age_plain) = setup_run(false)?;
    let (tu_vi_works, age_works) = setup_run(true)?;
    assert!(
        tu_vi_works > tu_vi_plain * 1.15,
        "abode share works must boost cultivation tu_vi via land match + density ({tu_vi_plain} -> {tu_vi_works})"
    );
    assert!(
        age_works > age_plain * 1.25,
        "abode share works must boost planted herb aging ({age_plain} -> {age_works})"
    );
    Ok(())
}

#[test]
fn t045_rc034_standing_formations_yearly_upkeep_gp_discount_and_graceful_fade() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4502)?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let (home_str, home_lid) = isolate_player_home(&mut host, pid)?;

    // Place a completed intact `tu_linh_dai_tran` GP (refinement=1) at home so GP discount fires.
    // Clear place sect/holder and leave `owner_player_id: None` so `check_gp_access` returns `Ok(())`
    // without S7a billing separate GP upkeep into the isolated formation upkeep check.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.sect_id = None;
        pl.holder = None;
    }
    host.db_mut().great_projects.insert(
        home_str.clone(),
        sim_data::GreatProjectRecord {
            id: home_str.clone(),
            place_id: home_str.clone(),
            kind: "tu_linh_dai_tran".to_owned(),
            stage: 5,
            refinement: 1,
            standing_state: "intact".to_owned(),
            ..sim_data::GreatProjectRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.linh_can = Some(json!({"elements": {"tho": 50.0}, "variants": {}}));
        p.formations = Some(json!({"tu_linh": 3, "thanh_moc": 2, "ho_son": 2}));
        p.skills =
            Some(serde_json::from_value(json!({"tran_phap": {"level": 2, "xp": 0.0}})).unwrap());
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        let mut qi = pl
            .qi
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        // Mark `ho_son` dormant so only `tu_linh` (Lv.3) and `thanh_moc` (Lv.2) are billed.
        qi.insert(
            "abode".to_owned(),
            json!({
                "owner": pid_s,
                "grade": 2,
                "state": "open",
                "dormant": ["f:ho_son"],
                "formations": {"tu_linh": 3, "thanh_moc": 2, "ho_son": 2}
            }),
        );
        // Keep `pl.kind != "abode"` so `S6_abode` grade upkeep doesn't mix with formation upkeep.
        pl.kind = Some("town".to_owned());
        pl.qi = Some(Value::Object(qi));
    }

    let mut active_lvls: OrdMap<String, i64> = OrdMap::new();
    active_lvls.insert("tu_linh".to_owned(), 3);
    active_lvls.insert("thanh_moc".to_owned(), 2);
    let expected_yearly_bill = upkeep_with_gp(
        &gd,
        &active_lvls,
        50.0,
        3,
        1.0,
        false,
        Some(TuLinhUpkeepDiscount {
            active: true,
            mult: 1.0 / (1.0 + 0.20 * 2.0),
            min_upkeep: 1,
        }),
    ) as f64;
    let un_discounted = upkeep_with_gp(&gd, &active_lvls, 50.0, 3, 1.0, false, None) as f64;
    assert!(
        expected_yearly_bill < un_discounted,
        "tu_linh_dai_tran GP must discount yearly tu_linh upkeep ({expected_yearly_bill} < {un_discounted})"
    );

    // Advance seasons 0->1, 1->2, 2->3 (non-Spring): 0 formation upkeep billed.
    set_player_purse(&mut host, 1_000.0);
    for _ in 0..3 {
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
        assert!(
            (host.db().ledger.balance(&Holder::Player) - 1_000.0).abs() < 1e-6,
            "non-Spring season must not bill yearly formation upkeep"
        );
    }

    // Season 3 -> Year+1 Spring (season 0): exact `upkeep_with_gp` burned under `MoneyCause::Abode`.
    clear_pending_modals(&mut host);
    let out_yr = host.step_with_observer(false, "cultivate", None);
    assert!(out_yr.year_rolled, "expected Spring rollover");
    assert!(out_yr.money_gap.abs() < 1e-5, "gap={}", out_yr.money_gap);
    let spent = 1_000.0 - host.db().ledger.balance(&Holder::Player);
    assert!(
        (spent - expected_yearly_bill).abs() < 1e-6,
        "expected yearly formation upkeep = {expected_yearly_bill} LT, got {spent}"
    );
    let abode_burned = burned_for_cause(&host, &MoneyCause::Abode);
    assert!(
        abode_burned + 1e-6 >= expected_yearly_bill,
        "formation upkeep must book to MoneyCause::Abode (burned={abode_burned})"
    );

    // Next year with short purse (3 LT < bill): zero partial drain, active arrays fade -1, dormant unchanged.
    set_player_purse(&mut host, 3.0);
    for _ in 0..4 {
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
    }
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 3.0).abs() < 1e-6,
        "unpaid formation upkeep must NOT partial-drain short purse"
    );
    let fobj = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.formations.as_ref()?.as_object())
        .ok_or("formations missing after fade")?;
    assert_eq!(fobj.get("tu_linh").and_then(Value::as_i64), Some(2));
    assert_eq!(fobj.get("thanh_moc").and_then(Value::as_i64), Some(1));
    assert_eq!(
        fobj.get("ho_son").and_then(Value::as_i64),
        Some(2),
        "dormant formation must never lapse"
    );
    Ok(())
}

#[test]
fn t045_rc034_residence_rent_recurring_2_season_grace_and_origin_exemption() -> TestRes {
    let mut host = fresh_host(4503)?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let (home_str, home_lid) = isolate_player_home(&mut host, pid)?;

    // Configure home as a town settlement so we can rent a Grade-2 residence via real command.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.sect_id = None;
        pl.holder = None;
        pl.density = Some(1.2);
    }
    set_player_purse(&mut host, 5_000.0);
    clear_pending_modals(&mut host);
    let reply = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some("rent".to_owned()),
            plot_index: None,
            seasons: Some(2),
        },
    )?;
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "take_residence failed: {reply:?}"
    );
    let rent = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| {
            pl.qi
                .as_ref()?
                .get("residences")?
                .get(&pid_s)?
                .get("rent")?
                .as_f64()
        })
        .unwrap_or(0.0);
    assert!(rent >= 1.0, "expected positive residence rent, got {rent}");

    // Seed 3 active layer-1 works so lease lapse to Grade 1 (2 slots) must push 1 work dormant.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qi.insert(
            "layer1".to_owned(),
            json!({
                pid_s.clone(): {
                    "tended_abode": {"level": 1, "unpaid": 0},
                    "private_spring": {"level": 1, "element": "moc", "unpaid": 0},
                    "focus_array": {"level": 1, "element": "moc", "unpaid": 0}
                }
            }),
        );
    }
    // Turn 1 (same season as `take_residence` upfront payment): must NOT double-bill rent!
    let bal_after_take = host.db().ledger.balance(&Holder::Player);
    clear_pending_modals(&mut host);
    let out1 = host.step_with_observer(false, "cultivate", None);
    assert!(out1.money_gap.abs() < 1e-5, "gap={}", out1.money_gap);
    // Only focus_array upkeep (3 LT) may burn on Turn 1; rent itself is NOT double-billed.
    let turn1_spent = bal_after_take - host.db().ledger.balance(&Holder::Player);
    assert!(
        turn1_spent < rent + 3.0 - 0.5 || rent <= 3.0,
        "Turn 1 must not double-bill rent on the season take_residence paid upfront (spent={turn1_spent}, rent={rent})"
    );
    // Remove focus_array upkeep noise for exact rent isolation on subsequent turns.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(l1) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("layer1")?.get_mut(&pid_s)?.as_object_mut())
    {
        l1.insert(
            "focus_array".to_owned(),
            json!({"level": 1, "element": "moc", "unpaid": 0}),
        );
    }
    // Remove upkept work so recurring rent is isolated cleanly while keeping 3 permanent works/formations for slot test.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qi.insert(
            "layer1".to_owned(),
            json!({
                pid_s.clone(): {
                    "tended_abode": {"level": 1, "unpaid": 0},
                    "private_spring": {"level": 1, "element": "moc", "unpaid": 0},
                    "private_spring:hoa": {"level": 1, "element": "hoa", "unpaid": 0}
                }
            }),
        );
    }

    // Turn 2: funded purse pays exact recurring rent via `MoneyCause::Abode`.
    set_player_purse(&mut host, 1_000.0);
    clear_pending_modals(&mut host);
    let out2 = host.step_with_observer(false, "cultivate", None);
    assert!(out2.money_gap.abs() < 1e-5, "gap={}", out2.money_gap);
    let paid_turn2 = 1_000.0 - host.db().ledger.balance(&Holder::Player);
    assert!(
        (paid_turn2 - rent).abs() < 1e-6,
        "expected recurring residence rent = {rent} LT, got {paid_turn2}"
    );
    assert!(
        burned_for_cause(&host, &MoneyCause::Abode) + 1e-6 >= rent,
        "recurring residence rent must book under MoneyCause::Abode"
    );

    // Turn 3 (Unpaid Season 1 — 2-season grace): purse = 0, grade stays 2, rent_unpaid = 1.
    set_player_purse(&mut host, 0.0);
    clear_pending_modals(&mut host);
    let out3 = host.step_with_observer(false, "cultivate", None);
    assert!(out3.money_gap.abs() < 1e-5, "gap={}", out3.money_gap);
    let rec3 = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after grace 1")?;
    assert_eq!(rec3.get("grade").and_then(Value::as_i64), Some(2));
    assert_eq!(rec3.get("rent_unpaid").and_then(Value::as_i64), Some(1));

    // Turn 4 (Unpaid Season 2 — grace exhausted): demotes to free grade-1 origin room, 1 excess work dormant.
    clear_pending_modals(&mut host);
    let out4 = host.step_with_observer(false, "cultivate", None);
    assert!(out4.money_gap.abs() < 1e-5, "gap={}", out4.money_gap);
    let rec4 = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after lapse")?;
    assert_eq!(rec4.get("grade").and_then(Value::as_i64), Some(1));
    assert_eq!(rec4.get("rent").and_then(Value::as_i64), Some(0));
    assert_eq!(rec4.get("origin").and_then(Value::as_bool), Some(true));
    assert_eq!(
        rec4.get("lease_lapsed").and_then(Value::as_bool),
        Some(true)
    );
    let dormant_len = rec4
        .get("dormant")
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert!(
        dormant_len >= 1,
        "lease lapse to grade-1 (2 slots) must move excess active works to dormant"
    );

    // Turn 5: free `origin: true` room charges 0 LT even when player has plenty of stones.
    set_player_purse(&mut host, 500.0);
    clear_pending_modals(&mut host);
    let out5 = host.step_with_observer(false, "cultivate", None);
    assert!(out5.money_gap.abs() < 1e-5, "gap={}", out5.money_gap);
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 500.0).abs() < 1e-6,
        "origin: true room must remain rent-free (home={home_str})"
    );
    Ok(())
}

#[test]
fn t045_rc036_grade_g_anchoring_kills_3750x_realm_timing_exploit() -> TestRes {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);

    // Pure formula check across every Grade g in 1..=5: Realm 0 vs Realm 4 must be IDENTICAL (1.0x, not 3,750x).
    let expected_costs = [0_i64, 150, 3_750, 80_000, 1_500_000];
    let expected_upkeeps_tho0 = [1_i64, 1, 13, 200, 3_000];
    for g in 1..=5_i64 {
        let c_r0 = grade_cost(g, 0);
        let c_r4 = grade_cost(g, 4);
        assert_eq!(
            c_r0, c_r4,
            "grade_cost({g}) must NOT depend on owner realm_index (r0={c_r0} vs r4={c_r4})"
        );
        assert_eq!(
            c_r0,
            expected_costs[(g - 1) as usize],
            "grade_cost({g}) must anchor to linh_thach_max[g-1]"
        );

        for tho in [0.0_f64, 80.0_f64] {
            let u_r0 = grade_upkeep(g, 0, tho);
            let u_r4 = grade_upkeep(g, 4, tho);
            assert_eq!(
                u_r0, u_r4,
                "grade_upkeep({g}, tho={tho}) must NOT depend on owner realm_index (r0={u_r0} vs r4={u_r4})"
            );
            if tho == 0.0 {
                assert_eq!(u_r0, expected_upkeeps_tho0[(g - 1) as usize]);
            }
        }
    }

    // Live `s6_abode` check: player with Grade-3 cave abode at Realm 0 vs Realm 4 pays identical upkeep!
    let run_upkeep_at_realm = |realm_idx: i64| -> TestRes<f64> {
        let mut host = fresh_host(4504)?;
        let pid = player_id(&host)?;
        let pid_s = pid.to_string();
        let (_home_str, home_lid) = isolate_player_home(&mut host, pid)?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = realm_idx;
            p.abode_grade = Some(3);
            p.linh_can = Some(json!({"elements": {"moc": 80.0}, "variants": {}}));
        }
        if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
            pl.kind = Some("abode".to_owned());
            pl.qi = Some(json!({
                "abode": {"owner": pid_s, "grade": 3, "state": "open", "unpaid": 0}
            }));
        }
        set_player_purse(&mut host, 50_000.0);
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
        Ok(50_000.0 - host.db().ledger.balance(&Holder::Player))
    };
    let up_r0 = run_upkeep_at_realm(0)?;
    let up_r4 = run_upkeep_at_realm(4)?;
    assert!(
        (up_r0 - up_r4).abs() < 1e-6 && (up_r0 - 13.0).abs() < 1e-6,
        "live Grade-3 abode upkeep must equal 13 LT at both Realm 0 ({up_r0}) and Realm 4 ({up_r4})"
    );
    Ok(())
}

#[test]
fn t045_rc036_lv1_furnace_altar_base_cost_and_uncapped_cost_growth() -> TestRes {
    let gd = shared_gd()?;
    for (wid, exp_cost, exp_upkeep, min_g, max_g) in [
        ("earth_fire_furnace", 200.0_f64, 3.0_f64, 2.5_f64, 3.0_f64),
        ("talisman_altar", 150.0_f64, 2.0_f64, 2.5_f64, 3.0_f64),
    ] {
        let def = work_def(&gd, wid).ok_or_else(|| format!("missing {wid}"))?;
        let base_lt = def.get("cost_lt").and_then(DataVal::as_f64).unwrap_or(0.0);
        let upkeep = def.get("upkeep").and_then(DataVal::as_f64).unwrap_or(0.0);
        let growth = def
            .get("cost_growth")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        assert!(
            (base_lt - exp_cost).abs() < 1e-6,
            "{wid} Lv.1 cost_lt expected {exp_cost}, got {base_lt}"
        );
        assert!(
            (upkeep - exp_upkeep).abs() < 1e-6,
            "{wid} upkeep expected {exp_upkeep}, got {upkeep}"
        );
        assert!(
            growth >= min_g && growth <= max_g,
            "{wid} cost_growth must remain steep in [{min_g}, {max_g}], got {growth}"
        );
        assert!(
            def.get("max_level").is_none(),
            "{wid} must remain uncapped (`scale-without-caps.md`)"
        );
        // Strictly monotonically increasing costs through Lv.10 without hitting any cap.
        let mut prev = 0.0;
        for lv in 1..=10_i64 {
            let c = work_cost_lt(&gd, wid, lv).ok_or("work_cost_lt")?;
            assert!(
                c > prev,
                "{wid} Lv.{lv} cost {c} must exceed Lv.{} ({prev})",
                lv - 1
            );
            prev = c;
        }
    }
    Ok(())
}

#[test]
fn t045_proptest_abode_formation_rent_conservation_zero_ledger_gap() -> TestRes {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);
    // Compact sandbox WorldDb runs 240 randomized full seasonal ticker steps in < 2s while
    // exercising `s1_begin_season`, `S6_abode`, `S7a_money`, and post-tick formation/rent upkeep.
    let mut host = SimHost::new(4505);
    host.attach_game_data(gd.clone());
    let pid = PersonId::from_u32(1).ok_or("pid")?;
    let home_lid = PlaceId::from_u32(1).ok_or("lid")?;
    let r1 = RegionId::from_u32(1).ok_or("rid")?;
    let pid_s = pid.to_string();
    let home_str = "l1".to_owned();
    host.db_mut().regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Test Region".to_owned(),
            places: vec![home_str.clone()],
            ..RegionRecord::default()
        },
    );
    host.db_mut().upsert_place(
        home_lid,
        PlaceRecord {
            id: home_str.clone(),
            name: "Proptest Abode".to_owned(),
            kind: Some("abode".to_owned()),
            region_id: Some("r1".to_owned()),
            tile: Some(json!([10, 10])),
            density: Some(1.2),
            qi: Some(json!({
                "land_density": 1.2,
                "shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}
            })),
            ..PlaceRecord::default()
        },
    );
    let p_rec: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Proptest Cultivator", "alive": true, "is_player": true,
        "age": 20.0, "realm_index": 0, "level": 1, "level_peak": 1, "stage": 0,
        "vitality": 1.0, "location_id": "l1", "home_id": "l1",
        "linh_can": {"elements": {"tho": 40.0}, "variants": {}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid, p_rec);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().rebuild_indices();
    host.session_mut().player_id = pid_s.clone();
    host.session_mut().year = 1200;
    host.session_mut().season = 0;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();

    let mut rng = GodotPcg32::from_seed(0x7045_C0A5_E200);
    // 240 randomized season configurations exercising formation upkeep, residence rent,
    // 2-season grace, GP discounts, Earth purity, and cave-abode grade upkeep.
    for case in 0..240_u32 {
        let mode_roll = rng.randi_range(0, 2); // 0=cave abode, 1=rented residence, 2=origin/owned residence
        let grade = i64::from(rng.randi_range(1, 5));
        let realm = i64::from(rng.randi_range(0, 4));
        let tho = f64::from(rng.randi_range(0, 100));
        let purse = f64::from(rng.randi_range(0, 400));
        let tl_lv = i64::from(rng.randi_range(0, 4));
        let tm_lv = i64::from(rng.randi_range(0, 3));
        let has_gp = rng.randi_range(0, 1) == 1;

        set_player_purse(&mut host, purse);
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = realm;
            p.linh_can = Some(json!({"elements": {"tho": tho}, "variants": {}}));
            let mut fm = serde_json::Map::new();
            if tl_lv > 0 {
                fm.insert("tu_linh".to_owned(), json!(tl_lv));
            }
            if tm_lv > 0 {
                fm.insert("thanh_moc".to_owned(), json!(tm_lv));
            }
            p.formations = (!fm.is_empty()).then_some(Value::Object(fm));
            p.abode_grade = (mode_roll == 0).then_some(grade);
            p.abode_unpaid = Some(0);
        }
        if has_gp {
            host.db_mut().great_projects.insert(
                home_str.clone(),
                sim_data::GreatProjectRecord {
                    id: home_str.clone(),
                    place_id: home_str.clone(),
                    kind: "tu_linh_dai_tran".to_owned(),
                    stage: 5,
                    refinement: i64::from(rng.randi_range(0, 3)),
                    standing_state: "intact".to_owned(),
                    ..sim_data::GreatProjectRecord::default()
                },
            );
        } else {
            host.db_mut().great_projects.shift_remove(&home_str);
        }
        if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
            match mode_roll {
                0 => {
                    pl.kind = Some("abode".to_owned());
                    pl.qi = Some(json!({
                        "abode": {
                            "owner": pid_s,
                            "grade": grade,
                            "state": "open",
                            "unpaid": 0
                        }
                    }));
                }
                1 => {
                    let rent = i64::from(rng.randi_range(5, 120));
                    pl.kind = Some("town".to_owned());
                    pl.qi = Some(json!({
                        "residences": {
                            pid_s.clone(): {
                                "grade": grade.min(3),
                                "own": false,
                                "origin": false,
                                "rent": rent,
                                "rent_unpaid": i64::from(rng.randi_range(0, 1))
                            }
                        }
                    }));
                }
                _ => {
                    let own = rng.randi_range(0, 1) == 1;
                    pl.kind = Some("town".to_owned());
                    pl.qi = Some(json!({
                        "residences": {
                            pid_s.clone(): {
                                "grade": 1,
                                "own": own,
                                "origin": !own,
                                "rent": 25
                            }
                        }
                    }));
                }
            }
        }
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(
            out.money_gap.abs() < 1e-5,
            "case {case}: non-zero ledger_gap {}",
            out.money_gap
        );
        let bal_after = host.db().ledger.balance(&Holder::Player);
        assert!(
            bal_after >= 0.0 && (bal_after - bal_after.round()).abs() < 1e-9,
            "case {case}: player purse must remain non-negative whole stones, got {bal_after}"
        );
        // Stop early if mortal player died of old age after ~60 years (240 seasons), re-healing age.
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.age = 20.0;
        }
    }
    Ok(())
}

#[test]
fn t045_rc_w2d_05_rerent_clears_origin_and_pays_landlord_sect() -> TestRes {
    let mut host = fresh_host(4551)?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let (_home_str, home_lid) = isolate_player_home(&mut host, pid)?;

    // Configure an active landlord sect holding the town.
    let landlord_sid = SectId::from_u32(777).ok_or("sid")?;
    let landlord_s = landlord_sid.to_string();
    let mut srec = SectRecord {
        id: landlord_s.clone(),
        name: "Landlord Pavilion".to_owned(),
        status: Some("active".to_owned()),
        ..SectRecord::default()
    };
    srec.key = "landlord_test".to_owned();
    host.db_mut().upsert_sect(landlord_sid, srec);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Sect(landlord_sid), 500.0);

    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.holder = Some(Value::String(landlord_s.clone()));
        pl.sect_id = Some(landlord_s.clone());
        pl.density = Some(1.2);
        pl.qi = Some(json!({
            "land_density": 1.2,
            "residences": {
                pid_s.clone(): {
                    "grade": 1,
                    "origin": true,
                    "own": false,
                    "rent": 0
                }
            }
        }));
    }

    // Path A: Upgrading a starting `origin: true` room clears `origin` and charges recurring rent.
    set_player_purse(&mut host, 5_000.0);
    clear_pending_modals(&mut host);
    let reply = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some("rent".to_owned()),
            plot_index: None,
            seasons: Some(3),
        },
    )?;
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "upgrade failed: {reply:?}"
    );
    let rec_a = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after Path A")?;
    assert_eq!(rec_a.get("origin").and_then(Value::as_bool), Some(false));
    let rent_a = rec_a.get("rent").and_then(Value::as_f64).unwrap_or(0.0);
    assert!(
        rent_a >= 1.0,
        "expected positive rent after upgrade, got {rent_a}"
    );

    // Turn 1: upfront rent already paid -> 0 extra rent charged.
    let bal1 = host.db().ledger.balance(&Holder::Player);
    clear_pending_modals(&mut host);
    let out1 = host.step_with_observer(false, "cultivate", None);
    assert!(out1.money_gap.abs() < 1e-5, "gap={}", out1.money_gap);
    assert!(
        (bal1 - host.db().ledger.balance(&Holder::Player)).abs() < 1e-6,
        "Turn 1 must not double-bill upfront rent"
    );

    // Path D (F-11A): Zero landlord treasury via conserved burn so S7a sect upkeep cannot spend
    // from it during Turn 2, then verify Turn 2 recurring rent transfers exact `rent_a` into it!
    let landlord_cur = host.db().ledger.balance(&Holder::Sect(landlord_sid));
    if landlord_cur > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Sect(landlord_sid),
            landlord_cur,
            &sim_state::MoneyCause::Abode,
        );
    }
    let bal2 = host.db().ledger.balance(&Holder::Player);
    let sect_bal_before = host.db().ledger.balance(&Holder::Sect(landlord_sid));
    clear_pending_modals(&mut host);
    let out2 = host.step_with_observer(false, "cultivate", None);
    assert!(out2.money_gap.abs() < 1e-5, "gap={}", out2.money_gap);
    let paid_t2 = bal2 - host.db().ledger.balance(&Holder::Player);
    assert!(
        (paid_t2 - rent_a).abs() < 1e-6,
        "Path A/D Turn 2 must charge exact rent {rent_a}, got {paid_t2}"
    );
    let sect_delta = host.db().ledger.balance(&Holder::Sect(landlord_sid)) - sect_bal_before;
    assert!(
        sect_delta + 1e-6 >= rent_a,
        "Path D recurring rent must credit active landlord sect (delta={sect_delta}, rent={rent_a})"
    );

    // Path B: Let lease lapse (2 unpaid seasons -> `origin: true, lease_lapsed: true`), then re-rent.
    set_player_purse(&mut host, 0.0);
    for _ in 0..2 {
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
    }
    let rec_lapsed = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after lapse")?;
    assert_eq!(
        rec_lapsed.get("origin").and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(
        rec_lapsed.get("lease_lapsed").and_then(Value::as_bool),
        Some(true)
    );

    set_player_purse(&mut host, 5_000.0);
    clear_pending_modals(&mut host);
    let rerent = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some("rent".to_owned()),
            plot_index: None,
            seasons: Some(3),
        },
    )?;
    assert!(
        matches!(rerent, Reply::ActionAck { .. }),
        "re-rent failed: {rerent:?}"
    );
    let rec_b = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after re-rent")?;
    assert_eq!(rec_b.get("origin").and_then(Value::as_bool), Some(false));
    assert!(rec_b.get("lease_lapsed").is_none());
    assert_eq!(rec_b.get("rent_unpaid").and_then(Value::as_i64), Some(0));
    let rent_b = rec_b.get("rent").and_then(Value::as_f64).unwrap_or(0.0);
    // Step Turn 1 (upfront paid) and Turn 2 (must charge recurring rent!).
    clear_pending_modals(&mut host);
    let _ = host.step_with_observer(false, "cultivate", None);
    let bal_b = host.db().ledger.balance(&Holder::Player);
    clear_pending_modals(&mut host);
    let out_b = host.step_with_observer(false, "cultivate", None);
    assert!(out_b.money_gap.abs() < 1e-5, "gap={}", out_b.money_gap);
    assert!(
        ((bal_b - host.db().ledger.balance(&Holder::Player)) - rent_b).abs() < 1e-6,
        "Path B re-rented residence must resume recurring rent {rent_b}"
    );

    // Path C: Upgrading during Grace Season 1 resets `rent_unpaid` so full 2-season grace applies.
    set_player_purse(&mut host, 0.0);
    clear_pending_modals(&mut host);
    let _ = host.step_with_observer(false, "cultivate", None);
    assert_eq!(
        host.db().places.get(home_lid).and_then(|pl| pl
            .qi
            .as_ref()?
            .get("residences")?
            .get(&pid_s)?
            .get("rent_unpaid")?
            .as_i64()),
        Some(1)
    );
    set_player_purse(&mut host, 5_000.0);
    clear_pending_modals(&mut host);
    let _ = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some("rent".to_owned()),
            plot_index: None,
            seasons: Some(2),
        },
    )?;
    assert_eq!(
        host.db().places.get(home_lid).and_then(|pl| pl
            .qi
            .as_ref()?
            .get("residences")?
            .get(&pid_s)?
            .get("rent_unpaid")?
            .as_i64()),
        Some(0),
        "Path C upgrade during grace must reset rent_unpaid to 0"
    );
    // Step Turn 1 (upfront paid), then go broke for 1 season -> must stay in Grace Season 1 (grade 2, NOT lapsed!).
    clear_pending_modals(&mut host);
    let _ = host.step_with_observer(false, "cultivate", None);
    set_player_purse(&mut host, 0.0);
    clear_pending_modals(&mut host);
    let _ = host.step_with_observer(false, "cultivate", None);
    let rec_c = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get(&pid_s)?.as_object())
        .ok_or("residence missing after Path C grace")?;
    assert_eq!(rec_c.get("grade").and_then(Value::as_i64), Some(2));
    assert_eq!(rec_c.get("rent_unpaid").and_then(Value::as_i64), Some(1));
    assert!(rec_c.get("lease_lapsed").is_none());
    Ok(())
}

#[test]
fn t045_rc_w2d_06_dormant_residence_works_freeze_upkeep_decay_and_effects() -> TestRes {
    let mut host = fresh_host(4561)?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let (_home_str, home_lid) = isolate_player_home(&mut host, pid)?;

    // 1. Seed a settlement residence with dormant works including `:element` key and frozen `unpaid: 1`,
    //    plus a dormant insect colony past grace to verify dormant `beast_pen` grants NO pen protection.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.insect_colonies = Some(json!([{
            "id": "c_dorm_pen_test",
            "species": "thanh_linh_trung",
            "tier": 1,
            "count": 100,
            "mode": "dormant",
            "dormant": true,
            "dormant_seasons": 10
        }]));
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.sect_id = None;
        pl.holder = None;
        pl.qi = Some(json!({
            "land_density": 1.0,
            "residences": {
                pid_s.clone(): {
                    "grade": 1,
                    "origin": true,
                    "own": false,
                    "rent": 0,
                    "dormant": ["w:focus_array", "w:focus_array:hoa", "w:earth_fire_furnace", "w:beast_pen"]
                }
            },
            "layer1": {
                pid_s.clone(): {
                    "focus_array": {"level": 2, "element": "moc", "unpaid": 0},
                    "focus_array:hoa": {"level": 2, "element": "hoa", "unpaid": 1},
                    "earth_fire_furnace": {"level": 2, "unpaid": 0},
                    "beast_pen": {"level": 2, "unpaid": 0}
                }
            }
        }));
    }

    // Funded purse: 2 seasons must charge 0 LT for dormant residence works, and dormant `beast_pen`
    // must NOT protect the dormant insect colony (`home_work_eff_at_home(..., "beast_pen") == 0`).
    set_player_purse(&mut host, 1_000.0);
    for _ in 0..2 {
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
    }
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 1_000.0).abs() < 1e-6,
        "dormant residence works must burn 0 LT"
    );
    let col_count = host
        .db()
        .people
        .get(pid)
        .and_then(|p| {
            p.insect_colonies
                .as_ref()?
                .as_array()?
                .first()?
                .get("count")?
                .as_i64()
        })
        .unwrap_or(100);
    assert!(
        col_count < 100,
        "dormant residence beast_pen must treat pen_prot as 0 (colony must shrink from 100, got {col_count})"
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.insect_colonies = None;
    }

    // Broke purse: 5 seasons (> fade_seasons 2 and 4) must cause ZERO level decay or removal.
    set_player_purse(&mut host, 0.0);
    for _ in 0..5 {
        clear_pending_modals(&mut host);
        let out = host.step_with_observer(false, "cultivate", None);
        assert!(out.money_gap.abs() < 1e-5, "gap={}", out.money_gap);
    }
    let l1 = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("layer1")?.get(&pid_s)?.as_object())
        .ok_or("layer1 missing")?;
    for (k, exp_unpaid) in [
        ("focus_array", 0_i64),
        ("focus_array:hoa", 1),
        ("earth_fire_furnace", 0),
        ("beast_pen", 0),
    ] {
        let entry = l1
            .get(k)
            .ok_or_else(|| format!("dormant work '{k}' vanished!"))?;
        assert_eq!(
            entry.get("level").and_then(Value::as_i64),
            Some(2),
            "{k} decayed"
        );
        assert_eq!(
            entry.get("unpaid").and_then(Value::as_i64),
            Some(exp_unpaid),
            "{k} unpaid drifted"
        );
    }

    // 2. Real 2-season lease lapse pushing an active upkept `earth_fire_furnace` dormant freezes it.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.qi = Some(json!({
            "land_density": 1.0,
            "residences": {
                pid_s.clone(): {
                    "grade": 2,
                    "origin": false,
                    "own": false,
                    "rent": 50,
                    "rent_unpaid": 0,
                    "dormant": []
                }
            },
            "layer1": {
                pid_s.clone(): {
                    "a_tended_abode": {"level": 1, "unpaid": 0},
                    "b_private_spring": {"level": 1, "element": "moc", "unpaid": 0},
                    "earth_fire_furnace": {"level": 2, "unpaid": 0}
                }
            }
        }));
    }
    set_player_purse(&mut host, 0.0);
    // 2 unpaid seasons trigger lease lapse -> `w:earth_fire_furnace` (lexicographically last) pushed dormant.
    for _ in 0..2 {
        clear_pending_modals(&mut host);
        let _ = host.step_with_observer(false, "cultivate", None);
    }
    let furn_dormant = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| {
            pl.qi
                .as_ref()?
                .get("residences")?
                .get(&pid_s)?
                .get("dormant")?
                .as_array()
        })
        .is_some_and(|arr| {
            arr.iter()
                .any(|v| v.as_str() == Some("w:earth_fire_furnace"))
        });
    assert!(
        furn_dormant,
        "lease lapse must push excess earth_fire_furnace dormant"
    );
    // Step 4 more broke seasons: dormant furnace must NOT decay/vanish.
    for _ in 0..4 {
        clear_pending_modals(&mut host);
        let _ = host.step_with_observer(false, "cultivate", None);
    }
    let furn = host.db().places.get(home_lid).and_then(|pl| {
        pl.qi
            .as_ref()?
            .get("layer1")?
            .get(&pid_s)?
            .get("earth_fire_furnace")
    });
    assert!(
        furn.and_then(|f| f.get("level")).and_then(Value::as_i64) == Some(1),
        "dormant furnace after lease lapse must stay intact at Lv.1, got {furn:?}"
    );
    // 3. Dead-actor guard (`F-12`): `!person.alive` skips abode works upkeep with 0 LT burn / 0 decay.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.qi = Some(json!({
            "land_density": 1.0,
            "layer1": {
                pid_s.clone(): {
                    "earth_fire_furnace": {"level": 2, "unpaid": 0}
                }
            }
        }));
    }
    set_player_purse(&mut host, 500.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.alive = false;
    }
    clear_pending_modals(&mut host);
    let _ = host.step_with_observer(false, "cultivate", None);
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 500.0).abs() < 1e-6,
        "dead player must not be billed for abode works upkeep"
    );
    Ok(())
}

#[test]
fn t045_rc_w2d_07_upkeep_shortfall_wakes_on_formation_fade_and_lease_lapse() -> TestRes {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);
    // Compact sandbox SimHost eliminates unrelated worldgen NPC modal events while running the
    // exact production `Command::SetRetreatWakePrefs` + `Command::RunTurnVerb(ClosedDoor)` +
    // `ticker::step_season` + `retreat_wake` pipeline.
    let mut host = SimHost::new(4571);
    host.attach_game_data(gd);
    let pid = PersonId::from_u32(1).ok_or("pid")?;
    let home_lid = PlaceId::from_u32(1).ok_or("lid")?;
    let r1 = RegionId::from_u32(1).ok_or("rid")?;
    let pid_s = pid.to_string();
    let home_str = "l1".to_owned();
    host.db_mut().regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Retreat Region".to_owned(),
            places: vec![home_str.clone()],
            ..RegionRecord::default()
        },
    );
    host.db_mut().upsert_place(
        home_lid,
        PlaceRecord {
            id: home_str,
            name: "Retreat Town".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            tile: Some(json!([10, 10])),
            density: Some(1.0),
            qi: Some(json!({"land_density": 1.0})),
            ..PlaceRecord::default()
        },
    );
    let p_rec: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Retreat Cultivator", "alive": true, "is_player": true,
        "age": 20.0, "realm_index": 0, "level": 1, "level_peak": 1, "stage": 0,
        "vitality": 1.0, "location_id": "l1", "home_id": "l1",
        "linh_can": {"elements": {"moc": 80.0}, "variants": {}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid, p_rec);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().rebuild_indices();
    host.session_mut().player_id = pid_s.clone();
    host.session_mut().year = 1200;
    host.session_mut().season = 0;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();

    // Configure ONLY `upkeep_shortfall = true`, silence `wake_on_event = false`.
    let _ = dispatch_cmd(
        &mut host,
        Command::SetRetreatWakePrefs {
            wake_on_event: false,
            wake_on_season_cap: false,
            max_seasons: 20,
            wake_ripe_herb: Some(false),
            wake_heart_demon: Some(false),
            wake_quest_deadline: Some(false),
            wake_watched_auction: Some(false),
            wake_open_secret_realm: Some(false),
            wake_upkeep_shortfall: Some(true),
        },
    )?;

    // Advance to Autumn (season = 2) so Spring rollover (season = 0) is 2 steps away.
    set_player_purse(&mut host, 500.0);
    for _ in 0..4 {
        if host.session().season == 2 {
            break;
        }
        clear_pending_modals(&mut host);
        let _ = host.step_with_observer(false, "cultivate", None);
    }
    assert_eq!(host.session().season, 2);

    // 1. Seed Lv.2 `tu_linh` formation with `purse = 1.0` (< yearly bill).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.formations = Some(json!({"tu_linh": 2}));
        p.abode_unpaid = Some(0);
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.qi = Some(json!({
            "land_density": 1.0,
            "abode": {"owner": pid_s, "grade": 2, "state": "open", "dormant": [], "formations": {"tu_linh": 2}}
        }));
    }
    set_player_purse(&mut host, 1.0);
    clear_pending_modals(&mut host);
    let reply = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 8,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(reply, Reply::SeasonReport { blocker: None, .. }),
        "ClosedDoor expected clean SeasonReport wake without blocker, got: {reply:?}"
    );
    assert_eq!(
        host.session().season,
        0,
        "upkeep_shortfall must wake on exact Spring rollover (elapsed=2) when tu_linh fades"
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.formations.as_ref()?.get("tu_linh")?.as_i64()),
        Some(1),
        "tu_linh must have faded 2 -> 1"
    );
    // Next 3-season ClosedDoor (Summer/Autumn/Winter, no Spring rollover): must NOT stale-loop!
    clear_pending_modals(&mut host);
    let reply2 = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 3,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(reply2, Reply::SeasonReport { blocker: None, .. }),
        "non-Spring ClosedDoor(3) unexpected reply: {reply2:?}"
    );
    assert_eq!(
        host.session().season,
        3,
        "subsequent non-Spring ClosedDoor(3) must not falsely re-wake on stale shortfall"
    );

    // 2. Rented Grade-2 residence already at `rent_unpaid = 1, abode_unpaid = 0`, broke purse ->
    //    ClosedDoor(5) must wake at elapsed == 1 on the exact lease-lapse season!
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.formations = None;
        p.abode_unpaid = Some(0);
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.qi = Some(json!({
            "land_density": 1.0,
            "residences": {
                pid_s.clone(): {
                    "grade": 2,
                    "origin": false,
                    "own": false,
                    "rent": 50,
                    "rent_unpaid": 1,
                    "dormant": []
                }
            }
        }));
    }
    let season_before_lapse = host.session().year * 4 + host.session().season;
    set_player_purse(&mut host, 0.0);
    clear_pending_modals(&mut host);
    let reply3 = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 5,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(reply3, Reply::SeasonReport { blocker: None, .. }),
        "lease-lapse ClosedDoor unexpected reply: {reply3:?}"
    );
    let season_after_lapse = host.session().year * 4 + host.session().season;
    assert_eq!(
        season_after_lapse - season_before_lapse,
        1,
        "upkeep_shortfall must wake at elapsed == 1 on exact residence lease lapse"
    );

    // 3. Dormant residence work with frozen `unpaid: 1` and funded purse must NOT cause spurious wake.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.qi = Some(json!({
            "land_density": 1.0,
            "residences": {
                pid_s.clone(): {
                    "grade": 1,
                    "origin": true,
                    "own": false,
                    "rent": 0,
                    "dormant": ["w:earth_fire_furnace"]
                }
            },
            "layer1": {
                pid_s.clone(): {
                    "earth_fire_furnace": {"level": 1, "unpaid": 1}
                }
            }
        }));
    }
    set_player_purse(&mut host, 1_000.0);
    let season_before_dorm = host.session().year * 4 + host.session().season;
    clear_pending_modals(&mut host);
    let reply4 = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 4,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(reply4, Reply::SeasonReport { blocker: None, .. }),
        "dormant-work ClosedDoor unexpected reply: {reply4:?}"
    );
    let season_after_dorm = host.session().year * 4 + host.session().season;
    assert_eq!(
        season_after_dorm - season_before_dorm,
        4,
        "dormant residence work with frozen unpaid=1 must NOT trigger spurious upkeep_shortfall wake"
    );
    Ok(())
}

#[test]
fn t045_rc_w2d_08_abode_and_place_detail_view_parity() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4581)?;
    let pid = player_id(&host)?;
    let pid_s = pid.to_string();
    let (home_str, home_lid) = isolate_player_home(&mut host, pid)?;

    // Find a distant place with low density for away-location check.
    let away_lid = host
        .db()
        .places
        .iter()
        .find_map(|(lid, _)| (lid != home_lid).then_some(lid))
        .ok_or("no away place")?;
    let away_str = format!("l{}", sim_core::IdKey::get(away_lid));
    if let Some(pl) = host.db_mut().places.get_mut(away_lid) {
        pl.density = Some(0.5);
        pl.qi = Some(json!({"land_density": 0.5}));
    }

    // 1. Grade-3 Cave Abode (`tho = 0.0` -> 13 LT/season), active Lv.1 `earth_fire_furnace` (3 LT),
    //    active Lv.2 `tu_linh` (20/yr -> 5 LT/season), dormant `f:ho_son` + dormant `w:focus_array:hoa`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.linh_can = Some(json!({"elements": {"moc": 80.0}, "variants": {}}));
        p.abode_grade = Some(3);
        p.formations = Some(json!({"tu_linh": 2, "ho_son": 2}));
        p.skills =
            Some(serde_json::from_value(json!({"tran_phap": {"level": 3, "xp": 0.0}})).unwrap());
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("abode".to_owned());
        pl.density = Some(1.65);
        pl.qi = Some(json!({
            "land_density": 1.65,
            "shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 10.0, "tho": 30.0},
            "abode": {
                "owner": pid_s,
                "grade": 3,
                "state": "open",
                "dormant": ["f:ho_son", "w:focus_array:hoa"]
            },
            "layer1": {
                pid_s.clone(): {
                    "earth_fire_furnace": {"level": 1, "unpaid": 0},
                    "focus_array:hoa": {"level": 2, "element": "hoa", "unpaid": 0}
                }
            }
        }));
    }

    let view1 = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        (view1.upkeep_lt - 21.0).abs() < 1e-6,
        "expected AbodeDetailView.upkeep_lt == 21.0 (13 grade + 3 furnace + 5 tu_linh), got {}",
        view1.upkeep_lt
    );
    assert!(
        view1
            .works
            .iter()
            .any(|w| w.work_id == "ho_son" && w.dormant),
        "dormant f:ho_son must surface as dormant in AbodeDetailView"
    );
    assert!(
        view1
            .works
            .iter()
            .any(|w| w.work_id == "focus_array" && w.dormant),
        "dormant w:focus_array:hoa must surface as dormant in AbodeDetailView"
    );

    // 2. Move player away to low-density `away_str` (0.5): AbodeDetailView.qi_density must still
    //    reflect the abode's own density (>= 1.5) and `here == false`.
    let _ = host.db_mut().set_person_location(pid, Some(away_lid));
    let view_away = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        !view_away.here,
        "player at {away_str} must have here == false"
    );
    assert!(
        view_away.qi_density >= 1.5,
        "AbodeDetailView.qi_density while away must reflect home density (>= 1.5), got {}",
        view_away.qi_density
    );

    // 3. Rented Grade-2 settlement residence (`rent = 80, origin = false`) vs `origin = true` / `own = true`.
    let _ = host.db_mut().set_person_location(pid, Some(home_lid));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = None;
        p.formations = None;
        p.extras.insert("residence_grade".to_owned(), json!(2));
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        pl.qi = Some(json!({
            "land_density": 0.8,
            "shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 10.0, "tho": 30.0},
            "layer2": {"qi_channel": {"level": 2, "element": "hoa"}},
            "layer1": {pid_s.clone(): {"private_spring": {"level": 2, "element": "hoa", "unpaid": 0}}},
            "residences": {pid_s.clone(): {"grade": 2, "own": false, "origin": false, "rent": 80}}
        }));
    }
    let view_rent = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        (view_rent.upkeep_lt - 80.0).abs() < 1e-6,
        "rented residence upkeep_lt expected 80.0, got {}",
        view_rent.upkeep_lt
    );
    // Flip `origin = true` -> base housing upkeep drops to 0.0.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(rec) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("residences")?.get_mut(&pid_s)?.as_object_mut())
    {
        rec.insert("origin".to_owned(), Value::Bool(true));
    }
    let view_origin = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        view_origin.upkeep_lt.abs() < 1e-6,
        "origin: true residence upkeep_lt expected 0.0, got {}",
        view_origin.upkeep_lt
    );

    // 4. `PlaceDetailView` via `build_place_detail_with_data`: canonical `qi.shares` + `qi_channel` (+4)
    //    + `private_spring` (+4) => `element_shares["hoa"] == 18.0`, `qi_density > 0.8 + 0.05`.
    let pview =
        build_place_detail_with_data(&home_str, Some(host.session()), false, host.db(), Some(&gd))
            .ok_or("PlaceDetailView missing")?;
    assert!(
        (pview.element_shares.get("hoa").copied().unwrap_or(0.0) - 18.0).abs() < 1e-6,
        "PlaceDetailView.element_shares['hoa'] expected 18.0, got {:?}",
        pview.element_shares
    );
    assert!(
        pview.qi_density > 0.8 + 0.05,
        "PlaceDetailView.qi_density must reflect work density (> 0.85), got {}",
        pview.qi_density
    );
    Ok(())
}
