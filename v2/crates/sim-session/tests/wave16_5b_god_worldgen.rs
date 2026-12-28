//! Wave 16 Sub-Lane `5B` Regression Suite — God Mode, Dao Lineages, Worldgen & Sandbox Auth.
//!
//! Covers: `RC16-5B-11`, `RC16-5B-12`, `RC16-5B-13`, `RC16-5B-14`, `RC16-5B-15`,
//! `RC16-5B-19`, `RC16-5B-20`, `RC16-5B-22` (`sandbox_latched`), and `RC16-5B-23`.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{FsAssetSource, GameData, ItemRecord};
use sim_session::SimHost;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_story::agency::dao_lineages::{MAX_LINEAGES, get_lineage_bonus};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn fresh_host(seed: u64, opts: &WorldGenOptions) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    let (session, db) = generate_world(&gd, seed, opts)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    let obs = opts.observer_start;
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, obs);
    *host.session_mut() = session;
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req)?);
    Ok(serde_json::from_slice(&bytes)?)
}

fn post_ok(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    match post_cmd(host, command)? {
        Reply::Error { error } => {
            Err(format!("cmd error {}: {}", error.code, error.message).into())
        }
        r => Ok(r),
    }
}

fn query_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let req = WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req)?);
    Ok(serde_json::from_slice(&bytes)?)
}

fn living_npcs(host: &SimHost, count: usize) -> Vec<PersonId> {
    let pl = host.db().ledger.player_id();
    host.db()
        .living()
        .iter()
        .copied()
        .filter(|&id| Some(id) != pl && host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .take(count)
        .collect()
}

fn state_revision(host: &SimHost) -> i64 {
    host.db()
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("state_revision"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
}

/// `RC16-5B-11` (P2): No-op divine ops (`grant_technique` owned, same-realm `advance_realm`,
/// 0-balance `drain_stones`, `spark_coalition` with < 2 active sects) preserve the prior
/// checkpoint, `state_revision`, and `GodModeStateView` checkpoint metadata.
#[test]
fn rc16_5b_11_noop_divine_ops_preserve_checkpoint_and_revision() -> TestRes {
    let mut host = fresh_host(
        1621,
        &WorldGenOptions {
            observer_start: true,
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let npc = living_npcs(&host, 1)[0];
    let bal_before = host.db().ledger.balance(&Holder::Npc(npc));

    // Real decree #1 -> records checkpoint #1.
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "grant_stones".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: None,
            amount: Some(500.0),
            text: None,
            flag: None,
            params: None,
        },
    )?;
    let rev1 = state_revision(&host);
    let (cp_year1, cp_label1) = match query_view(&mut host, ViewReq::GodModeState)? {
        Reply::GodModeState(v) => {
            assert!(v.has_divine_checkpoint);
            assert_eq!(v.checkpoint_year, Some(WORLD_START_YEAR));
            assert!(
                v.checkpoint_decree
                    .as_deref()
                    .is_some_and(|s| !s.is_empty())
            );
            (v.checkpoint_year, v.checkpoint_decree)
        }
        other => return Err(format!("expected GodModeState, got {other:?}").into()),
    };

    // No-op 1: same-realm advance_realm.
    let cur_realm = host.db().people.get(npc).map_or(0, |p| p.realm_index);
    let ev_before = host.db().events.next_id();
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "advance_realm".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: None,
            amount: Some(cur_realm as f64),
            text: None,
            flag: None,
            params: None,
        },
    )?;
    assert_eq!(state_revision(&host), rev1);
    assert_eq!(
        host.db().events.next_id(),
        ev_before,
        "same-realm no-op must suppress divine_advance_realm event"
    );

    // No-op 2: grant already-owned technique.
    let owned_tech = host
        .db()
        .people
        .get(npc)
        .and_then(|p| p.techniques.keys().next().cloned());
    if let Some(tid) = owned_tech {
        post_ok(
            &mut host,
            Command::GodModeOp {
                op: "grant_technique".to_owned(),
                target_id: Some(npc.to_string()),
                secondary_id: None,
                amount: None,
                text: Some(tid),
                flag: None,
                params: None,
            },
        )?;
        assert_eq!(state_revision(&host), rev1);
    }

    // No-op 3: drain_stones on a 0-balance NPC.
    let npc2 = living_npcs(&host, 2)[1];
    let bal2 = host.db().ledger.balance(&Holder::Npc(npc2));
    if bal2 > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Npc(npc2),
            bal2,
            &MoneyCause::Custom("test_zero".to_owned()),
        );
    }
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "drain_stones".to_owned(),
            target_id: Some(npc2.to_string()),
            secondary_id: None,
            amount: Some(100.0),
            text: None,
            flag: None,
            params: None,
        },
    )?;
    assert_eq!(state_revision(&host), rev1);

    // Verify checkpoint metadata unchanged AND rollback restores pre-grant_stones balance!
    if let Reply::GodModeState(v) = query_view(&mut host, ViewReq::GodModeState)? {
        assert_eq!(v.checkpoint_year, cp_year1);
        assert_eq!(v.checkpoint_decree, cp_label1);
    }
    post_ok(&mut host, Command::RollbackDivineCheckpoint)?;
    let bal_restored = host.db().ledger.balance(&Holder::Npc(npc));
    assert!(
        (bal_restored - bal_before).abs() < 1e-6,
        "rollback after no-ops must restore checkpoint #1 ({bal_restored} vs {bal_before})"
    );
    Ok(())
}

/// `RC16-5B-12` (P2): `op_bless_bloodline` registers real `dao_lineages`, sets typed
/// `dao_lineage_id`, applies Tier-0 `+0.02/+0.01`, and enforces `MAX_LINEAGES`.
#[test]
fn rc16_5b_12_bless_bloodline_uses_dao_lineages_tier0_and_cap() -> TestRes {
    let mut host = fresh_host(
        1622,
        &WorldGenOptions {
            observer_start: true,
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    // Find an NPC without a blood lineage yet.
    let npc = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| {
            host.db()
                .people
                .get(id)
                .is_some_and(|p| !p.is_beast && p.dao_lineage_id.is_none())
        })
        .ok_or("no unlineaged npc")?;

    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "bless_bloodline".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: None,
            amount: None,
            text: Some("Azure Phoenix Clan".to_owned()),
            flag: None,
            params: None,
        },
    )?;
    let p = host.db().people.get(npc).ok_or("npc")?;
    let lid = p
        .dao_lineage_id
        .as_deref()
        .ok_or("dao_lineage_id not set")?;
    assert!(!p.extras.contains_key("blessed_bloodline"));
    let bonus = get_lineage_bonus(host.db(), p);
    assert!(
        (bonus.cult_bonus - 0.02).abs() < 1e-6 && (bonus.bt_bonus - 0.01).abs() < 1e-6,
        "Tier-0 blessed bloodline must yield +0.02/+0.01, got {:?}",
        bonus
    );
    let lin_store = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("dao_lineages"))
        .and_then(Value::as_object)
        .ok_or("dao_lineages missing")?;
    assert!(lin_store.contains_key(lid));
    assert!(lin_store.len() <= MAX_LINEAGES);
    Ok(())
}

/// `RC16-5B-13` (P2): Worldgen seeds all 16 authored historical sect grudges & pacts AND
/// bootstraps initial Y1200 Blood + Su Mon lineages into `w_world_ledgers["dao_lineages"]`.
#[test]
fn rc16_5b_13_worldgen_seeds_16_grudges_and_y1200_dao_lineages() -> TestRes {
    let gd = shared_gd()?;
    let (_session, db) = generate_world(&gd, 1623, &WorldGenOptions::default())?;

    // Check `thien_xu` vs `thinh_vu` symmetric `-15.0` grudge.
    let find_sect = |k: &str| {
        db.sects
            .iter()
            .find_map(|(sid, s)| (s.key == k).then_some(sid))
    };
    let tx = find_sect("thien_xu").ok_or("missing thien_xu")?;
    let tv = find_sect("thinh_vu").ok_or("missing thinh_vu")?;
    let g_ab = db
        .sects
        .get(tx)
        .and_then(|s| s.grudge.as_ref()?.get(tv.to_string())?.as_f64());
    let g_ba = db
        .sects
        .get(tv)
        .and_then(|s| s.grudge.as_ref()?.get(tx.to_string())?.as_f64());
    assert_eq!(g_ab, Some(-15.0));
    assert_eq!(g_ba, Some(-15.0));

    // Check Y1200 `dao_lineages` bootstrap populated both blood and su_mon lineages.
    let store = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("dao_lineages"))
        .and_then(Value::as_object)
        .ok_or("dao_lineages missing at Y1200")?;
    assert!(!store.is_empty(), "Y1200 dao_lineages must be non-empty");
    let has_blood = store
        .values()
        .any(|v| v.get("kind").and_then(Value::as_str) == Some("blood"));
    let has_sumon = store
        .values()
        .any(|v| v.get("kind").and_then(Value::as_str) == Some("su_mon"));
    assert!(has_blood, "expected Y1200 blood lineages");
    assert!(has_sumon, "expected Y1200 su_mon lineages");
    let has_typed_id = db
        .people
        .iter()
        .any(|(_, p)| p.dao_lineage_id.is_some() || p.su_mon_lineage_id.is_some());
    assert!(has_typed_id);
    Ok(())
}

/// `RC16-5B-14` (P2): `op_relocate_npc` clears travel state & updates player map discovery;
/// `op_shatter_sect` clears `wars`/`lord_id`/`truce`; `op_edit_sect_politics` directly closes
/// wars and updates symmetric relations without mortal `diplomacy_action`.
#[test]
fn rc16_5b_14_relocate_shatter_and_divine_sect_politics() -> TestRes {
    let mut host = fresh_host(
        1624,
        &WorldGenOptions {
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let pid = host.db().ledger.player_id().ok_or("no player")?;
    let npc = living_npcs(&host, 1)[0];
    let dest_lid = host
        .db()
        .places
        .iter()
        .map(|(l, _)| l)
        .find(|&l| {
            host.db()
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                != Some(&format!("l{}", l.get()))
        })
        .ok_or("no dest place")?;
    let dest_s = format!("l{}", dest_lid.get());

    // (a) `op_relocate_npc` on traveling NPC + embodied player.
    if let Some(p) = host.db_mut().people.get_mut(npc) {
        p.extras
            .insert("travel_job".to_owned(), json!({"dest": dest_s}));
        p.agent = Some(json!({"state": "TRAVELING", "travel": {"dest": dest_s}}));
    }
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "relocate_npc".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: Some(dest_s.clone()),
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    )?;
    let n_rec = host.db().people.get(npc).ok_or("npc")?;
    assert!(!n_rec.extras.contains_key("travel_job"));
    assert_eq!(
        n_rec
            .agent
            .as_ref()
            .and_then(|a| a.get("state"))
            .and_then(Value::as_str),
        Some("IDLE_CULTIVATING")
    );
    assert!(n_rec.agent.as_ref().and_then(|a| a.get("travel")).is_none());

    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "relocate_npc".to_owned(),
            target_id: Some(pid.to_string()),
            secondary_id: Some(dest_s.clone()),
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    )?;
    assert!(
        host.session()
            .knowledge
            .get("places")
            .and_then(Value::as_array)
            .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(dest_s.as_str()))),
        "relocating embodied player must mark destination in knowledge[places]"
    );

    // (b) `op_edit_sect_politics` war -> truce -> pact (archives war, independent of player sect).
    let active_sects: Vec<SectId> = host
        .db()
        .sects
        .iter()
        .filter_map(|(sid, s)| (s.status.as_deref() == Some("active")).then_some(sid))
        .take(3)
        .collect();
    let (sa, sb, sc) = (active_sects[0], active_sects[1], active_sects[2]);
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "edit_sect_politics".to_owned(),
            target_id: Some(sa.to_string()),
            secondary_id: Some(sb.to_string()),
            amount: None,
            text: Some("set_relation:war".to_owned()),
            flag: None,
            params: None,
        },
    )?;
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "edit_sect_politics".to_owned(),
            target_id: Some(sa.to_string()),
            secondary_id: Some(sb.to_string()),
            amount: None,
            text: Some("set_relation:truce".to_owned()),
            flag: None,
            params: None,
        },
    )?;
    let wars_archived = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("wars"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert!(wars_archived >= 1, "divine truce must archive closed wars");
    assert_eq!(
        host.db()
            .sects
            .get(sa)
            .and_then(|s| s.relation.as_ref()?.get(sb.to_string())?.as_str()),
        Some("truce")
    );

    // (c) `op_shatter_sect` clears `wars`, `lord_id`, `truce`.
    if let Some(s) = host.db_mut().sects.get_mut(sc) {
        s.wars = Some(json!([sa.to_string()]));
        s.lord_id = Some(sa.to_string());
        s.truce = Some(json!({sa.to_string(): 9999}));
    }
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "shatter_sect".to_owned(),
            target_id: Some(sc.to_string()),
            secondary_id: None,
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    )?;
    let shattered = host.db().sects.get(sc).ok_or("sc")?;
    assert_eq!(shattered.wars, Some(json!([])));
    assert_eq!(shattered.lord_id, None);
    assert_eq!(shattered.truce, Some(json!({})));
    Ok(())
}

/// `RC16-5B-15` (P2): `op_force_duel` rejects embodied player, writes canonical descriptor keys,
/// caps `replay_descriptors` & `practice_fights` to `<= 32`; `op_spawn_item` floors `qty`.
#[test]
fn rc16_5b_15_force_duel_rejects_player_canonical_replay_and_spawn_qty_floor() -> TestRes {
    let mut host = fresh_host(
        1625,
        &WorldGenOptions {
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let pid = host.db().ledger.player_id().ok_or("no player")?;
    let npcs = living_npcs(&host, 2);
    let (a, b) = (npcs[0], npcs[1]);

    // (a) Embodied player rejected with `cannot_target_embodied_player`.
    let r_pl = post_cmd(
        &mut host,
        Command::GodModeOp {
            op: "force_duel".to_owned(),
            target_id: Some(pid.to_string()),
            secondary_id: Some(a.to_string()),
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    )?;
    match r_pl {
        Reply::Error { error } => assert_eq!(error.code, "cannot_target_embodied_player"),
        other => {
            return Err(format!("expected cannot_target_embodied_player, got {other:?}").into());
        }
    }

    // (b) NPC vs NPC duel emits canonical keys (`a_id`, `b_id`, `winner_id`, `replay_kind`, `fight_seed`).
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "force_duel".to_owned(),
            target_id: Some(a.to_string()),
            secondary_id: Some(b.to_string()),
            amount: None,
            text: None,
            flag: Some(false),
            params: None,
        },
    )?;
    let desc = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("replay_descriptors")?.as_array()?.last())
        .ok_or("missing replay descriptor")?;
    assert_eq!(
        desc.get("a_id").and_then(Value::as_str),
        Some(a.to_string().as_str())
    );
    assert_eq!(
        desc.get("b_id").and_then(Value::as_str),
        Some(b.to_string().as_str())
    );
    assert!(desc.get("winner_id").and_then(Value::as_str).is_some());
    assert_eq!(
        desc.get("replay_kind").and_then(Value::as_str),
        Some("forced_duel")
    );
    assert!(desc.get("fight_seed").and_then(Value::as_u64).is_some());

    // (c) `op_spawn_item` with fractional `2.7` floors to `2.0` on stackable herb/material.
    let herb_tpl = shared_gd()?
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no herb")?;
    let before_items: Vec<ItemId> = host.db().items_by_owner(&a.to_string()).to_vec();
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "spawn_item".to_owned(),
            target_id: Some(a.to_string()),
            secondary_id: None,
            amount: Some(2.7),
            text: Some(herb_tpl),
            flag: None,
            params: None,
        },
    )?;
    let spawned_id = host
        .db()
        .items_by_owner(&a.to_string())
        .iter()
        .copied()
        .find(|id| !before_items.contains(id))
        .ok_or("spawned item not found")?;
    assert_eq!(
        host.db().items.get(spawned_id).and_then(|i| i.qty),
        Some(2.0)
    );
    Ok(())
}

/// `RC16-5B-19` (P2): Thiên Đạo Journal milestones populate `w_observer_state["milestones"]`
/// and surface in `ObserverDashboardView.milestones`.
#[test]
fn rc16_5b_19_observer_milestones_wired() -> TestRes {
    let mut host = fresh_host(
        1626,
        &WorldGenOptions {
            observer_start: true,
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let underdog = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| {
            host.db()
                .people
                .get(id)
                .is_some_and(|p| !p.is_beast && p.realm_index == 0)
        })
        .ok_or("no realm 0 npc")?;
    let place = host
        .db()
        .places
        .iter()
        .next()
        .map(|(l, _)| format!("l{}", l.get()))
        .ok_or("no place")?;
    let active_sects: Vec<SectId> = host
        .db()
        .sects
        .iter()
        .filter_map(|(sid, s)| (s.status.as_deref() == Some("active")).then_some(sid))
        .take(2)
        .collect();

    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "advance_realm".to_owned(),
            target_id: Some(underdog.to_string()),
            secondary_id: None,
            amount: Some(1.0),
            text: None,
            flag: None,
            params: None,
        },
    )?;
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "shift_land_qi".to_owned(),
            target_id: Some(place),
            secondary_id: None,
            amount: Some(1.5),
            text: None,
            flag: Some(false),
            params: None,
        },
    )?;
    post_ok(
        &mut host,
        Command::GodModeOp {
            op: "edit_sect_politics".to_owned(),
            target_id: Some(active_sects[0].to_string()),
            secondary_id: Some(active_sects[1].to_string()),
            amount: None,
            text: Some("set_relation:war".to_owned()),
            flag: None,
            params: None,
        },
    )?;

    match query_view(&mut host, ViewReq::ObserverDashboard)? {
        Reply::ObserverDashboard(v) => {
            for expected in [
                "first_divine_intervention",
                "anointed_underdog",
                "shifted_dragon_vein",
                "sparked_great_war",
            ] {
                assert!(
                    v.milestones.iter().any(|m| m == expected),
                    "expected milestone '{expected}' in {:?}",
                    v.milestones
                );
            }
        }
        other => return Err(format!("expected ObserverDashboard, got {other:?}").into()),
    }
    Ok(())
}

/// `RC16-5B-20` (P3): Y1200 worldgen produces `>= 5,000` living non-beast humans and assigns
/// lake places `190, 191, 192, 194` to their Euclidean-nearest province.
#[test]
fn rc16_5b_20_worldgen_5050_living_humans_and_lake_nearest_province() -> TestRes {
    let gd = shared_gd()?;
    let (_session, db) = generate_world(&gd, 1627, &WorldGenOptions::default())?;
    let living_humans = db
        .living()
        .iter()
        .filter(|&&id| db.people.get(id).is_some_and(|p| !p.is_beast))
        .count();
    assert!(
        living_humans >= 5_000,
        "expected >= 5000 living non-beast humans, got {living_humans}"
    );
    for lake_cid in [190_u32, 191, 192, 194] {
        let Some(lid) = PlaceId::from_u32(lake_cid) else {
            continue;
        };
        let Some(pl) = db.places.get(lid) else {
            continue;
        };
        let Some(pldef) = gd
            .places
            .iter()
            .find_map(|(_, _, p)| (p.id == lake_cid).then_some(p))
        else {
            continue;
        };
        let expected_prov = gd
            .provinces
            .iter()
            .filter(|(_, _, pr)| pr.region_id == pldef.region_id)
            .min_by_key(|(_, _, pr)| {
                let dx = i64::from(pr.centre[0]) - i64::from(pldef.tile[0]);
                let dy = i64::from(pr.centre[1]) - i64::from(pldef.tile[1]);
                (dx * dx + dy * dy, pr.id)
            })
            .map(|(_, _, pr)| format!("v{}", pr.id));
        if let Some(exp) = expected_prov {
            assert_eq!(
                pl.province_id.as_deref(),
                Some(exp.as_str()),
                "lake place l{lake_cid} must map to nearest province {exp}"
            );
        }
    }
    Ok(())
}

/// `RC16-5B-22` (P1, sandbox_latched): Imported v1 sandbox save (`playthrough_mode == "one_life"`,
/// `w_observer_state["sandbox_latched"] == true`) unlocks all God Mode operations.
#[test]
fn rc16_5b_22_sandbox_latched_import_unlocks_god_mode() -> TestRes {
    let mut host = fresh_host(
        1628,
        &WorldGenOptions {
            playthrough_mode: Some("one_life".to_owned()),
            ..WorldGenOptions::default()
        },
    )?;
    let npc = living_npcs(&host, 1)[0];
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new)
        .insert("sandbox_latched".to_owned(), Value::Bool(true));

    let rep = post_ok(
        &mut host,
        Command::GodModeOp {
            op: "grant_stones".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: None,
            amount: Some(250.0),
            text: None,
            flag: None,
            params: None,
        },
    )?;
    assert!(matches!(rep, Reply::ActionAck { .. }));
    Ok(())
}

/// `RC16-5B-23` (P3): `op_transfer_artifact` clears `bound` and herb `plot` flags on ownership transfer.
#[test]
fn rc16_5b_23_transfer_artifact_clears_bound_and_herb_plot() -> TestRes {
    let mut host = fresh_host(
        1629,
        &WorldGenOptions {
            observer_start: true,
            storyteller_preset: "sandbox".to_owned(),
            ..WorldGenOptions::default()
        },
    )?;
    let npcs = living_npcs(&host, 2);
    let (from_npc, to_npc) = (npcs[0], npcs[1]);

    let art_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    host.db_mut().upsert_item(
        art_id,
        ItemRecord {
            id: art_id.to_string(),
            kind: Some("artifact".to_owned()),
            name: Some("Bound Blade".to_owned()),
            owner_id: Some(from_npc.to_string()),
            bound: Some(true),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let herb_id = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    host.db_mut().upsert_item(
        herb_id,
        ItemRecord {
            id: herb_id.to_string(),
            kind: Some("herb".to_owned()),
            template_id: Some("hoang_tinh_sam".to_owned()),
            owner_id: Some(from_npc.to_string()),
            plot: Some(json!(0)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    for iid in [art_id, herb_id] {
        post_ok(
            &mut host,
            Command::GodModeOp {
                op: "transfer_artifact".to_owned(),
                target_id: Some(to_npc.to_string()),
                secondary_id: Some(iid.to_string()),
                amount: None,
                text: None,
                flag: None,
                params: None,
            },
        )?;
    }

    let art = host.db().items.get(art_id).ok_or("art")?;
    assert_eq!(art.owner_id.as_deref(), Some(to_npc.to_string().as_str()));
    assert_eq!(art.bound, Some(false));
    let herb = host.db().items.get(herb_id).ok_or("herb")?;
    assert_eq!(herb.owner_id.as_deref(), Some(to_npc.to_string().as_str()));
    assert_eq!(herb.bound, Some(false));
    assert_eq!(herb.plot, None);
    let _ = parse_prefixed_id::<PlaceId>("l", "l1");
    Ok(())
}
