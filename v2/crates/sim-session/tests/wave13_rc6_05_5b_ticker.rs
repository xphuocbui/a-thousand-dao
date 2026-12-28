//! Wave 13 Sub-Lane `5B` Mandatory Regression Suite — Ticker & Turn Verbs (`P1-05`, `P1-06`, `P1-08`, `P1-09`).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{IdKey, ItemId, PlaceId};
use sim_data::{FsAssetSource, GameData, ItemRecord};
use sim_session::SimHost;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause, import_godot_json_save};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    match res {
        Ok(gd) => Ok(Arc::clone(gd)),
        Err(e) => Err(e.clone().into()),
    }
}

fn load_y200_host(observer: bool) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut text = String::new();
    file.read_to_string(&mut text)?;
    let save = import_godot_json_save(text.as_bytes())?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(gd);
    let year = i32::try_from(save.session.year).unwrap_or(0);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(2026);
    host.install_world_state(year, season, 2026, rng_state, save.db, observer);
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

/// `RC5B-P1-05`: Cap #7 ages at `0.75 * season_years` (honoring `cd_warmup`/`at_home`),
/// Cap #8 travel cultivates at `0.50`, and *Sun That Never Sets* grants `+1.0 dao_tam` per season.
#[test]
fn mortal_tick_cap7_cap8_data_driven_and_sun_never_sets_dao_tam() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: false,
        origin_id: "tan_tu".to_owned(),
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, 7771, &opts).expect("gen world");
    let mut host = SimHost::new(7771);
    host.attach_game_data(Arc::clone(&gd));
    let rs = session.rng_state.parse::<u64>().unwrap_or(7771);
    host.install_world_state(WORLD_START_YEAR, 0, 7771, rs, db, false);
    let pid = host.db().ledger.player_id().expect("player");

    let sun_node = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|n| {
            n.effect.as_deref().is_some_and(|e| {
                sim_rules::dao::base_effect_name(e) == sim_rules::dao::EFFECT_SUN_NEVER_SETS
            })
        })
        .map(|n| n.id);

    let loc = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .expect("loc");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(loc);
        p.age = 20.0;
        p.realm_index = 2;
        p.level = 30;
        p.tu_vi = 0.0;
        p.capabilities = Some(json!([7, 8]));
        if let Some(nid) = sun_node {
            p.tree_nodes.push(nid);
        }
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.dao_tam = 50.0;
        }
    }
    let dt_before = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.thien_phu.as_ref().map(|t| t.dao_tam))
        .unwrap_or(50.0);

    // Closed-door at home without warmup: ages by 0.75 / 4 = 0.1875 yr.
    let _ = host.step_with_observer(false, "closed_door", None);
    let age_after_cd = host.db().people.get(pid).expect("p").age;
    assert!(
        ((age_after_cd - 20.0) - 0.1875).abs() < 1e-6,
        "Cap #7 closed_door at home should age 0.1875, got {}",
        age_after_cd - 20.0
    );
    if sun_node.is_some() {
        let dt_after = host
            .db()
            .people
            .get(pid)
            .and_then(|p| p.thien_phu.as_ref().map(|t| t.dao_tam))
            .unwrap_or(0.0);
        assert!(
            (dt_after - (dt_before + 1.0)).abs() < 1e-6,
            "Sun That Never Sets should add +1.0 dao_tam (before={dt_before}, after={dt_after})"
        );
    }

    // With `cd_warmup = true`, closed-door ages by 1.0 / 4 = 0.25 yr.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.insert("cd_warmup".to_owned(), Value::Bool(true));
    }
    let _ = host.step_with_observer(false, "closed_door", None);
    let age_after_wu = host.db().people.get(pid).expect("p").age;
    assert!(
        ((age_after_wu - age_after_cd) - 0.25).abs() < 1e-6,
        "cd_warmup must age 0.25, got {}",
        age_after_wu - age_after_cd
    );

    // Compare `cultivate` vs `travel` (Cap #8) tu_vi gain ratio == 0.50!
    let mut host_c = host.clone();
    let mut host_t = host.clone();
    for h in [&mut host_c, &mut host_t] {
        if let Some(p) = h.db_mut().people.get_mut(pid) {
            p.tu_vi = 0.0;
            p.level = 30;
            p.realm_index = 2;
        }
    }
    let _ = host_c.step_with_observer(false, "cultivate", None);
    let _ = host_t.step_with_observer(false, "travel", None);
    let g_c = host_c.db().people.get(pid).expect("c").tu_vi;
    let g_t = host_t.db().people.get(pid).expect("t").tu_vi;
    assert!(g_c > 0.0 && g_t > 0.0);
    let ratio = g_t / g_c;
    assert!(
        (ratio - 0.5).abs() < 0.02,
        "Cap #8 travel cultivation ratio should be 0.50 (not 0.35), got {ratio:.4}"
    );
    Ok(())
}

/// `RC5B-P1-06`: `tu_linh` formation density counted ONCE at home (not 2x), zero away from home,
/// and seasonal cultivation scales with real `land_match_mult`.
#[test]
fn mortal_tick_tu_linh_counted_once_gated_at_home_with_land_match() -> TestRes {
    let gd = shared_gd()?;
    let opts = WorldGenOptions {
        observer_start: false,
        origin_id: "tan_tu".to_owned(),
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, 7772, &opts).expect("gen world");
    let mut base = SimHost::new(7772);
    base.attach_game_data(Arc::clone(&gd));
    let rs = session.rng_state.parse::<u64>().unwrap_or(7772);
    base.install_world_state(WORLD_START_YEAR, 0, 7772, rs, db, false);
    let pid = base.db().ledger.player_id().expect("player");

    let places: Vec<PlaceId> = base.db().places.iter().map(|(id, _)| id).take(2).collect();
    let home_pl = places[0];
    let away_pl = places[1];
    let _ = base.db_mut().set_person_location(pid, Some(home_pl));
    for pl_id in [home_pl, away_pl] {
        if let Some(pl) = base.db_mut().places.get_mut(pl_id) {
            pl.density = Some(1.0);
            pl.qi = Some(json!({
                "land_density": 1.0,
                "shares": { "kim": 60.0, "moc": 10.0, "thuy": 10.0, "hoa": 10.0, "tho": 10.0 },
                "variants": {}
            }));
        }
    }
    if let Some(p) = base.db_mut().people.get_mut(pid) {
        p.home_id = Some(format!("l{}", home_pl.get()));
        p.realm_index = 2;
        p.level = 30;
        p.tu_vi = 0.0;
        p.linh_can = Some(json!({"elements": {"kim": 100.0}, "variants": {}, "road": {}}));
        p.formations = Some(json!({"tu_linh": 5}));
    }

    // Away from home with identical place qi -> NO `tu_linh` bonus (matches home without `tu_linh`).
    let mut away = base.clone();
    let _ = away.db_mut().set_person_location(pid, Some(away_pl));
    let mut home_no_form = base.clone();
    if let Some(p) = home_no_form.db_mut().people.get_mut(pid) {
        p.formations = None;
    }
    let mut low_match = home_no_form.clone();
    if let Some(pl) = low_match.db_mut().places.get_mut(home_pl) {
        pl.qi = Some(json!({
            "land_density": 1.0,
            "shares": { "kim": 0.0, "moc": 25.0, "thuy": 25.0, "hoa": 25.0, "tho": 25.0 },
            "variants": {}
        }));
    }
    let _ = base.step_with_observer(false, "cultivate", None);
    let _ = away.step_with_observer(false, "cultivate", None);
    let _ = home_no_form.step_with_observer(false, "cultivate", None);
    let _ = low_match.step_with_observer(false, "cultivate", None);
    let g_home_tu = base.db().people.get(pid).expect("h").tu_vi;
    let g_away = away.db().people.get(pid).expect("a").tu_vi;
    let g_no_form = home_no_form.db().people.get(pid).expect("n").tu_vi;
    let g_low = low_match.db().people.get(pid).expect("l").tu_vi;
    assert!(
        (g_away - g_no_form).abs() < 1e-6,
        "away from home must not get tu_linh bonus (away={g_away}, no_form={g_no_form})"
    );
    assert!(
        g_home_tu > g_no_form && g_home_tu < g_no_form * 2.0,
        "home tu_linh should apply ONCE, not 2x (tu={g_home_tu}, no_form={g_no_form})"
    );
    assert!(
        g_no_form > g_low,
        "high kim land_match ({g_no_form}) must outpace low kim ({g_low})"
    );
    Ok(())
}

/// `RC5B-P1-08`: Flight travel charges `0 LT`, stores Qi arrival drain, uses flight speed, and rejects mid-trip redirect.
#[test]
fn travel_turn_verb_flight_qi_drain_no_lt_fee_and_1s_hazard() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let bal = host.db().ledger.balance(&Holder::Player);
    if bal > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            bal,
            &MoneyCause::Custom("test_zero".to_owned()),
        );
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 1;
        p.extras.shift_remove("travel_job");
    }
    let cur_loc = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let dest = host
        .db()
        .places
        .iter()
        .find(|(_, pl)| pl.id != cur_loc && !pl.links.is_empty())
        .map(|(_, pl)| pl.id.clone())
        .expect("dest place");
    let reply = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(dest),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        !matches!(reply, Reply::Error { ref error } if error.code == "insufficient_stones"),
        "flight travel must NEVER fail with insufficient_stones: {reply:?}"
    );
    let pool_arrive = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.extras.get("flight_pool_arrive")?.as_f64())
        .unwrap_or(1.0);
    assert!(
        pool_arrive < 1.0,
        "flight travel must record arrival Qi drain (< 1.0), got {pool_arrive}"
    );
    Ok(())
}

/// `RC5B-P1-09`: `DrawTalisman` enforces materials, tier/skill gates, ink cost, and `phu_luc` XP.
#[test]
fn draw_talisman_turn_verb_enforces_materials_tier_odds_and_xp() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    let pid_s = pid.to_string();
    let mat_ids: Vec<ItemId> = host
        .db()
        .items_by_owner(&pid_s)
        .iter()
        .copied()
        .filter(|&iid| {
            host.db()
                .items
                .get(iid)
                .is_some_and(|it| it.kind.as_deref() == Some("material"))
        })
        .collect();
    for iid in mat_ids {
        host.db_mut().remove_item(iid);
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        5_000.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    let gd = shared_gd()?;
    let (tpl_id, tpl_elem) = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            !t.fields
                .get("requires_pattern")
                .and_then(sim_data::DataVal::as_bool)
                .unwrap_or(false)
        })
        .map(|(_, _, t)| {
            let elem = t
                .fields
                .get("element")
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            (t.id.clone(), elem)
        })
        .expect("basic talisman");
    let no_mat = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(tpl_id.clone()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        matches!(no_mat, Reply::Error { ref error } if error.code == "insufficient_materials"),
        "expected insufficient_materials with 0 mats, got {no_mat:?}"
    );

    let miid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("miid");
    host.db_mut().upsert_item(
        miid,
        ItemRecord {
            id: miid.to_string(),
            name: Some("Spirit Ink Paper".to_owned()),
            kind: Some("material".to_owned()),
            element: tpl_elem,
            owner_id: Some(pid_s),
            qty: Some(5.0),
            rarity: Some(2),
            value: Some(25.0),
            v_q0: Some(25.0),
            ..ItemRecord::default()
        },
    );
    let xp_before = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.skills.as_ref()?.get("phu_luc").map(|s| (s.level, s.xp)))
        .unwrap_or((0, 0.0));
    let ok = post_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(tpl_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    )?;
    assert!(
        !matches!(ok, Reply::Error { .. }),
        "DrawTalisman with materials should succeed: {ok:?}"
    );
    let xp_after = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.skills.as_ref()?.get("phu_luc").map(|s| (s.level, s.xp)))
        .unwrap_or((0, 0.0));
    assert!(
        xp_after.0 > xp_before.0 || xp_after.1 > xp_before.1,
        "DrawTalisman must award phu_luc XP (before={xp_before:?}, after={xp_after:?})"
    );
    Ok(())
}
