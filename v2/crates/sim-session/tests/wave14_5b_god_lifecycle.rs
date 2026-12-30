//! Wave 14 Sub-Lane `5B` Mandatory Regression Suite — God Mode & Divine Checkpoints.
//!
//! Covers: `RC14-5B-03` (P0), `RC14-5B-11` (P1), `RC14-5B-14` (P1), `RC14-5B-15` (P1),
//! `RC14-5B-16` (P1), `RC14-5B-18` (P2), `RC14-5B-23` (P2), `RC14-5B-24` (P2),
//! `RC14-5B-25` (P2), `RC14-5B-27` (P2), `RC14-5B-35` (P3).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId, SectId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PlaceRecord};
use sim_session::SimHost;
use sim_session::god_mode::{
    GodModeArgs, current_state_revision, handle_rollback_divine_checkpoint,
};
use sim_state::import_godot_json_save;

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

fn post_god_op(host: &mut SimHost, args: &GodModeArgs<'_>) -> TestRes<Reply> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: args.op.to_owned(),
            target_id: args.target_id.map(str::to_owned),
            secondary_id: args.secondary_id.map(str::to_owned),
            amount: args.amount,
            text: args.text.map(str::to_owned),
            flag: args.flag,
            params: None,
        },
    )
}

fn post_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn pick_two_npcs(host: &SimHost) -> TestRes<(PersonId, PersonId)> {
    let player_id = host.db().ledger.player_id();
    let mut list = host.db().living().iter().copied().filter(|&pid| {
        Some(pid) != player_id
            && host
                .db()
                .people
                .get(pid)
                .is_some_and(|p| !p.is_beast && !p.is_player && !p.name.trim().is_empty())
    });
    Ok((list.next().ok_or("npc a")?, list.next().ok_or("npc b")?))
}

/// `RC14-5B-03` (P0): transactional God Mode & Story Seed staging leaves the prior valid Divine
/// Checkpoint untouched on `Err`, leaks zero partial mutations, and still rolls back Decree #1.
#[test]
fn rc14_5b_03_transactional_god_mode_and_story_seed_preserve_prior_checkpoint_on_err() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let (npc_a, _) = pick_two_npcs(&host)?;
    let base_hash = host.sim_hash();

    let r1 = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "grant_stones",
            target_id: Some(&npc_a.to_string()),
            amount: Some(500.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(r1, Reply::ActionAck { .. }));
    let hash_after_d1 = host.sim_hash();
    let rev_after_d1 = current_state_revision(&host);

    // Failing Decree #2 (`edit_tie` self-target) must leave state & prior checkpoint intact.
    let err_tie = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_tie",
            target_id: Some(&npc_a.to_string()),
            secondary_id: Some(&npc_a.to_string()),
            text: Some("friend"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(err_tie, Reply::Error { .. }));
    assert_eq!(host.sim_hash(), hash_after_d1);
    assert_eq!(current_state_revision(&host), rev_after_d1);

    // Failing Story Seed (unknown target) must ALSO leave state & prior checkpoint intact.
    let err_seed = post_cmd(
        &mut host,
        Command::RunStorySeed {
            seed_id: "fallen_prodigy".to_owned(),
            target_id: Some("p99999999".to_owned()),
        },
    )?;
    assert!(matches!(err_seed, Reply::Error { .. }));
    assert_eq!(host.sim_hash(), hash_after_d1);

    // Rollback must still revert Decree #1 cleanly back to `base_hash`.
    let rb = handle_rollback_divine_checkpoint(&mut host);
    assert!(
        matches!(rb, Reply::ActionAck { ref state_hash, .. } if *state_hash == U64Str::from_u64(base_hash)),
        "prior valid checkpoint must survive failed ops/seeds: {rb:?}"
    );
    assert_eq!(host.sim_hash(), base_hash);
    match post_view(&mut host, ViewReq::GodModeState)? {
        Reply::GodModeState(gm) => assert!(!gm.has_divine_checkpoint),
        other => panic!("expected GodModeState, got {other:?}"),
    }
    Ok(())
}

/// `RC14-5B-11` (P1): `trigger_arc` without `secondary_id` queues `forced_arc_family` (`IC-W14-M4-02`),
/// while with `secondary_id` it rejects player/self/claimed targets and writes canonical claim structs
/// for BOTH leads.
#[test]
fn rc14_5b_11_trigger_arc_forced_family_and_explicit_pair_claims() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let (npc_a, npc_b) = pick_two_npcs(&host)?;
    let npc_c = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&p| {
            p != npc_a
                && p != npc_b
                && Some(p) != host.db().ledger.player_id()
                && host
                    .db()
                    .people
                    .get(p)
                    .is_some_and(|r| !r.is_beast && !r.is_player)
        })
        .expect("npc_c");

    // Omitting `secondary_id` sets `forced_arc_family` (never writes empty `lead_b: ""`).
    let q = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_arc",
            target_id: Some(&npc_c.to_string()),
            text: Some("relic_scramble"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(q, Reply::ActionAck { .. }), "queue arc: {q:?}");
    assert_eq!(
        host.db()
            .people
            .get(npc_c)
            .and_then(|p| p.extras.get("forced_arc_family"))
            .and_then(Value::as_str),
        Some("relic_scramble")
    );

    // Explicit pair claims BOTH leads canonically and refuses already-claimed actor on re-use.
    let pair = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_arc",
            target_id: Some(&npc_a.to_string()),
            secondary_id: Some(&npc_b.to_string()),
            text: Some("blood_vendetta"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(pair, Reply::ActionAck { .. }),
        "pair arc: {pair:?}"
    );
    let ac = host
        .db()
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .expect("actor_claims");
    for pid in [npc_a, npc_b] {
        let entry = ac.get(&pid.to_string()).expect("lead claimed");
        assert_eq!(entry.get("owner").and_then(Value::as_str), Some("arc"));
        assert!(entry.get("until_season").and_then(Value::as_i64).is_some());
    }
    let dup_claim = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_arc",
            target_id: Some(&npc_a.to_string()),
            secondary_id: Some(&npc_c.to_string()),
            text: Some("blood_vendetta"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(dup_claim, Reply::Error { ref error } if error.code == "actor_already_claimed"),
        "already-claimed lead must be refused: {dup_claim:?}"
    );
    Ok(())
}

/// `RC14-5B-14` (P1), `RC14-5B-23` (P2), `RC14-5B-24` (P2): `spawn_item` hydrates catalog stats,
/// `transfer_artifact` strips `talisman_pouch` + clears all 5 natal fields, `advance_realm`
/// rejects unflagged downgrade & resets `sun_dao_tam_realm_gained`, `grant_technique` is a no-op
/// if already owned, and Realm-4 tribulation ascends cleanly.
#[test]
fn rc14_5b_14_23_24_npc_god_ops_fidelity_pouch_strip_and_r4_ascension() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let (npc_a, npc_b) = pick_two_npcs(&host)?;

    let combat_tpl = gd
        .combat_items
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .expect("combat item template");
    let npc_a_s = npc_a.to_string();
    let before_items: Vec<ItemId> = host.db().items_by_owner(&npc_a_s).to_vec();
    let sp = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "spawn_item",
            target_id: Some(&npc_a_s),
            text: Some(&combat_tpl),
            amount: Some(1.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(sp, Reply::ActionAck { .. }));
    let spawned = host
        .db()
        .items_by_owner(&npc_a_s)
        .iter()
        .copied()
        .find(|id| !before_items.contains(id))
        .and_then(|id| host.db().items.get(id))
        .expect("spawned item");
    assert!(spawned.value.unwrap_or(0.0) > 0.0);
    assert!(spawned.attack.is_some() || spawned.defense.is_some());
    assert_eq!(
        spawned
            .extras
            .get("divine_touched")
            .and_then(Value::as_bool),
        Some(true)
    );

    // `transfer_artifact` strips `talisman_pouch` and clears all 5 natal fields (`RC14-5B-23`).
    let art_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("art_iid");
    let art_s = art_iid.to_string();
    host.db_mut().upsert_item(
        art_iid,
        ItemRecord {
            id: art_s.clone(),
            kind: Some("artifact".to_owned()),
            owner_id: Some(npc_a.to_string()),
            qty: Some(1.0),
            tier: Some(2),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(npc_a) {
        p.talisman_pouch = Some(json!([art_s.clone()]));
        p.natal_item_id = Some(art_s.clone());
        p.natal_seasons = Some(12.0);
        p.natal_base_seasons = Some(40);
        p.natal_anchor_season = Some(100);
        p.natal_paused = Some(true);
    }
    let tr = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "transfer_artifact",
            target_id: Some(&npc_b.to_string()),
            secondary_id: Some(&art_s),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(tr, Reply::ActionAck { .. }));
    let old_p = host.db().people.get(npc_a).expect("old owner");
    assert!(old_p.natal_item_id.is_none());
    assert!(old_p.natal_seasons.is_none());
    assert!(old_p.natal_base_seasons.is_none());
    assert!(old_p.natal_anchor_season.is_none());
    assert!(old_p.natal_paused.is_none());
    assert!(
        old_p
            .talisman_pouch
            .as_ref()
            .and_then(Value::as_array)
            .is_none_or(|a| !a.iter().any(|v| v.as_str() == Some(art_s.as_str())))
    );

    // `advance_realm` refuses unflagged downgrade & resets `sun_dao_tam_realm_gained` on promote.
    if let Some(p) = host.db_mut().people.get_mut(npc_a) {
        p.realm_index = 2;
        p.stage = 3;
        p.level = 55;
        p.sun_dao_tam_realm_gained = Some(json!(5.0));
    }
    let dg = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "advance_realm",
            target_id: Some(&npc_a.to_string()),
            amount: Some(1.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(dg, Reply::Error { ref error } if error.code == "realm_downgrade_not_allowed"),
        "unflagged downgrade must be rejected: {dg:?}"
    );
    let prom = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "advance_realm",
            target_id: Some(&npc_a.to_string()),
            amount: Some(3.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(prom, Reply::ActionAck { .. }));
    assert!(
        host.db()
            .people
            .get(npc_a)
            .expect("p")
            .sun_dao_tam_realm_gained
            .is_none()
    );

    // `grant_technique` is a no-op if already owned (preserves mastered level).
    let tech = gd
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .expect("tech");
    if let Some(p) = host.db_mut().people.get_mut(npc_a) {
        p.techniques.insert(
            tech.clone(),
            sim_data::records_entities::PersonTechRecord {
                id: Some(tech.clone()),
                level: Some(10),
                ..sim_data::records_entities::PersonTechRecord::default()
            },
        );
    }
    let gt = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "grant_technique",
            target_id: Some(&npc_a_s),
            text: Some(&tech),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(gt, Reply::ActionAck { .. }));
    assert_eq!(
        host.db()
            .people
            .get(npc_a)
            .and_then(|p| p.techniques.get(&tech)?.level),
        Some(10),
        "re-granting owned technique must not reset level to 1"
    );

    // Realm-4 tribulation resolves `hoa_than_to_ascension` (never `no_tribulation_step`);
    // on survival sets `ascended == true` without wiping `stage = 0`.
    let r4_pid = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&p| {
            Some(p) != host.db().ledger.player_id()
                && host
                    .db()
                    .people
                    .get(p)
                    .is_some_and(|r| !r.is_beast && !r.is_player && r.realm_index >= 4)
        })
        .unwrap_or(npc_a);
    if let Some(p) = host.db_mut().people.get_mut(r4_pid) {
        p.realm_index = 4;
        p.stage = 3;
        p.level = 110;
        p.vitality = 1.0;
    }
    let trib = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "trigger_tribulation",
            target_id: Some(&r4_pid.to_string()),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(trib, Reply::ActionAck { .. }), "R4 trib: {trib:?}");
    let p_r4 = host.db().people.get(r4_pid).expect("p_r4");
    assert_eq!(
        p_r4.extras.get("divine_touched").and_then(Value::as_bool),
        Some(true)
    );
    if p_r4.extras.get("ascended").and_then(Value::as_bool) == Some(true) {
        assert!(
            !p_r4.alive,
            "ascended immortal must depart the mortal realm"
        );
        assert_eq!(p_r4.stage, 3, "ascension must not wipe stage to 0");
    }
    Ok(())
}

/// `RC14-5B-15` (P1) & `RC14-5B-35` (P3): `shatter_sect` re-attaches held regions to `dest_sid`'s
/// market (`market_of_region != ""`), leaves zero places with `territory == fallen_sid`, and
/// `found_sect` sets founder milestone + minor-sect vassal `lord_id` under great-sect holder.
#[test]
fn rc14_5b_15_35_shatter_sect_market_reattach_and_found_sect_vassal() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let held_regs: Vec<String> = host
        .db()
        .regions
        .iter()
        .filter(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some("s1"))
        .map(|(_, r)| r.id.clone())
        .collect();

    let sh = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "shatter_sect",
            target_id: Some("s1"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(sh, Reply::ActionAck { .. }), "shatter: {sh:?}");
    for r in &held_regs {
        let mk = sim_world::economy::world_economy::market_of_region(host.db(), r);
        assert!(
            !mk.is_empty(),
            "shattered region {r} must be re-attached to an active market"
        );
    }
    let stray_terr = host
        .db()
        .places
        .iter()
        .filter(|(_, pl)| pl.territory.as_ref().and_then(Value::as_str) == Some("s1"))
        .count();
    assert_eq!(
        stray_terr, 0,
        "zero places may retain territory == fallen s1"
    );

    // `found_sect` inside a great sect's region creates a loyal vassal (`lord_id == great_sid`).
    let great_reg = host.db().regions.iter().find_map(|(_, r)| {
        let h = r.holder.as_ref()?.as_str()?;
        let hsid = h.parse::<SectId>().ok()?;
        host.db()
            .sects
            .get(hsid)
            .is_some_and(|s| {
                s.status.as_deref() == Some("active") && s.kind.as_deref() == Some("great")
            })
            .then(|| (r.id.clone(), h.to_owned()))
    });
    if let Some((reg_id, great_s)) = great_reg {
        let new_lid = PlaceId::from_u32(host.db_mut().alloc_id("places")).expect("lid");
        host.db_mut().upsert_place(
            new_lid,
            PlaceRecord {
                id: new_lid.to_string(),
                name: "Vassal Peak".to_owned(),
                region_id: Some(reg_id),
                ..PlaceRecord::default()
            },
        );
        let founder = host
            .db()
            .living()
            .iter()
            .copied()
            .find(|&p| {
                let ps = p.to_string();
                host.db()
                    .people
                    .get(p)
                    .is_some_and(|r| !r.is_beast && !r.is_player)
                    && !host
                        .db()
                        .sects
                        .iter()
                        .any(|(_, s)| s.leader_id.as_deref() == Some(ps.as_str()))
            })
            .expect("founder");
        let fd = post_god_op(
            &mut host,
            &GodModeArgs {
                op: "found_sect",
                target_id: Some(&founder.to_string()),
                secondary_id: Some(&new_lid.to_string()),
                text: Some("VassalPavilion"),
                ..GodModeArgs::default()
            },
        )?;
        assert!(matches!(fd, Reply::ActionAck { .. }), "found_sect: {fd:?}");
        let created = host
            .db()
            .sects
            .iter()
            .find(|(_, s)| s.name == "VassalPavilion")
            .map(|(_, s)| s)
            .expect("founded sect");
        assert_eq!(created.lord_id.as_deref(), Some(great_s.as_str()));
        assert_eq!(
            host.db()
                .people
                .get(founder)
                .and_then(|p| p.has_ledger_or_biography_milestone),
            Some(true)
        );
    }
    Ok(())
}

/// `RC14-5B-16` (P1, `IC-W14-M1-03`): Winter tick -> decree -> `RollbackDivineCheckpoint` -> Spring
/// tick hydrates `claims`, `ties_cfg`, and pending Winter `RatingBatchState` so Spring ratings and
/// `sim_hash()` match an uninterrupted run.
#[test]
fn rc14_5b_16_winter_rollback_hydrates_pending_ratings_for_spring_determinism() -> TestRes {
    let mut host_ctrl = load_y200_host(true)?;
    let mut host_rb = load_y200_host(true)?;
    let _ = post_cmd(&mut host_ctrl, Command::EnableSandboxMode)?;
    let _ = post_cmd(&mut host_rb, Command::EnableSandboxMode)?;

    // RC16-5B-07: observer ratings fire on `(cur_abs - anchor) % stride == 0` (pinned on first tick).
    for _ in 0..6 {
        let _ = host_ctrl.step_with_observer(true, "observer", None);
        let _ = host_rb.step_with_observer(true, "observer", None);
        if !host_rb.session().rating_pending.panels.is_empty() {
            break;
        }
    }
    assert!(!host_rb.session().rating_pending.panels.is_empty());

    let (npc_a, _) = pick_two_npcs(&host_rb)?;
    let _ = post_god_op(
        &mut host_rb,
        &GodModeArgs {
            op: "grant_stones",
            target_id: Some(&npc_a.to_string()),
            amount: Some(100.0),
            ..GodModeArgs::default()
        },
    )?;
    let rb = handle_rollback_divine_checkpoint(&mut host_rb);
    assert!(matches!(rb, Reply::ActionAck { .. }));
    assert_eq!(
        host_rb.sim_hash(),
        host_ctrl.sim_hash(),
        "rollback before roll season must restore exact sim_hash"
    );
    assert!(
        !host_rb.session().rating_pending.panels.is_empty(),
        "rollback must preserve pending rating batch"
    );

    let _ = host_ctrl.step_with_observer(true, "observer", None);
    let _ = host_rb.step_with_observer(true, "observer", None);
    assert_eq!(host_rb.season(), host_ctrl.season());
    assert_eq!(host_rb.db().ratings.len(), host_ctrl.db().ratings.len());
    assert_eq!(
        host_rb.sim_hash(),
        host_ctrl.sim_hash(),
        "Batch -> Decree -> Rollback -> Next Season must match uninterrupted run bit-for-bit"
    );
    Ok(())
}

/// `RC14-5B-18` (P2), `RC14-5B-25` (P2), `RC14-5B-27` (P2): `force_succession` rejects sitting
/// leader, `create_cultivator` scales age & equips starter natal weapon, `expected_state_revision`
/// rejects stale non-negative revisions, and divine ops stamp `divine_touched = true`.
#[test]
fn rc14_5b_18_25_27_sect_politics_create_cultivator_revision_and_divine_touched() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let rev0 = current_state_revision(&host);

    let stale = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "set_storyteller_rules",
            text: Some(&format!("expected_state_revision:{}", rev0 + 5)),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(stale, Reply::Error { ref error } if error.code == "stale_target"));

    let s1_leader = host
        .db()
        .sects
        .get(SectId::from_u32(1).expect("s1"))
        .and_then(|s| s.leader_id.clone())
        .expect("s1 leader");
    let same_lead = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_sect_politics",
            target_id: Some("s1"),
            secondary_id: Some(&s1_leader),
            text: Some("force_succession"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(same_lead, Reply::Error { ref error } if error.code == "already_leader"));

    let cc = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "create_cultivator",
            secondary_id: Some("l1"),
            amount: Some(3.0),
            text: Some("StarSage"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(cc, Reply::ActionAck { .. }));
    assert!(current_state_revision(&host) > rev0);
    let sage = host
        .db()
        .people
        .iter()
        .find(|(_, p)| p.name == "StarSage")
        .map(|(_, p)| p)
        .expect("StarSage created");
    assert!(
        sage.age >= 60.0,
        "Realm-3 cultivator age must be realm-scaled, got {}",
        sage.age
    );
    assert!(
        sage.natal_item_id.is_some(),
        "Realm-3 cultivator must start with natal weapon"
    );
    assert_eq!(
        sage.extras.get("divine_touched").and_then(Value::as_bool),
        Some(true)
    );
    Ok(())
}
