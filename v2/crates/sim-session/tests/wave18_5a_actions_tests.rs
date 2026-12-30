//! Wave 18 Sub-Lane `5A-actions-lifecycle` regression tests (`RC18-5A-01..09`):
//! - `RC18-5A-01` (`P1`, `IC-W18-M3-01`): Non-detached observer peek returns `observer_peek_only`
//!   for both `observer_only: true|false` and preserves `playthrough_status` / embodied `session_mode`.
//! - `RC18-5A-02` (`P1`): Hatch & swarm evolution set season-grace flags (`hatched_this_season` /
//!   `evolved_this_season`), and hatched beasts initialize `vitality = 1.0`, `level`, and `tags`.
//! - `RC18-5A-03` (`P1`): `tend_beast` clears `injured_seasons`/`injured_this_season`, enforces
//!   `tend_healthy_min`, and unblocks `advance_beast`.
//! - `RC18-5A-04` (`P1`): `build_shared_work` updates `place.site["works_prod"]` for Formula H.
//! - `RC18-5A-05` (`P1`, `IC-W18-M1-02`): `Thousand Talismans` (`5586`) exempts the first 2 uses
//!   per slotted combat talisman in live settled duels.
//! - `RC18-5A-06` (`P1`, `IC-W18-M2-03..04`, ADR-0007): Resolved player events stamp deterministic
//!   bilingual `text_params` + `l10n_*` metadata, localize `ActionAck` toasts via `ctx.locale`,
//!   keep `sim_hash` locale-invariant, and route fallback `interact_npc` via `ctx.locale`.
//! - `RC18-5A-07` (`P2`): `set_colony_mode` preserves `deploy_count`/`deployed`/`active` across
//!   `"breed"`/`"maintain"` while zeroing on `"dormant"` and still rejecting invalid modes.
//! - `RC18-5A-08` (`P2`): `open_abode` stamps `"claim_season": true` so the digging season bills
//!   0 extra upkeep and leaves `unpaid == 0`.
//! - `RC18-5A-09` (`P2`): Fresh `NewGame` Turn 0, `op_teleport`, and `op_blink` refresh the local
//!   quest board immediately.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireError, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId};
use sim_data::{
    DataVal, EventFlagRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RegionRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_story::events::live_event_to_pending_json;
use sim_story::events::stories::{TemplateLibrary, materialize_event};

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
fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or(RegionId::new(NonZeroU32::MIN))
}
fn prid(n: u32) -> ProvinceId {
    ProvinceId::from_raw(n).unwrap_or(ProvinceId::new(NonZeroU32::MIN))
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
            places: vec!["l1".to_owned(), "l2".to_owned()],
            ..RegionRecord::default()
        },
    );
    host.db_mut().provinces.insert(
        prid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Central Province".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned(), "l2".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Jade Town".to_owned(),
            place_type: Some("town".to_owned()),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            tile: Some(json!([10, 10])),
            array: Some(Value::Bool(true)),
            density: Some(1.0),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Cloud City".to_owned(),
            place_type: Some("city".to_owned()),
            kind: Some("city".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            tile: Some(json!([22, 10])),
            array: Some(Value::Bool(true)),
            density: Some(1.2),
            ..PlaceRecord::default()
        },
    );
    let lv = sim_rules::cultivation::ladder::stage_first_level(&g, realm, 0);
    let player = PersonRecord {
        id: "p1".to_owned(),
        name: "Lin Qing".to_owned(),
        alive: true,
        is_player: true,
        age: 20.0,
        realm_index: realm,
        level: lv,
        stage: 0,
        vitality: 1.0,
        location_id: Some("l1".to_owned()),
        linh_can: Some(json!({"elements": {"kim": 60.0, "tho": 60.0}, "variants": {}})),
        ..PersonRecord::default()
    };
    let peer = PersonRecord {
        id: "p2".to_owned(),
        name: "Zhou Ming".to_owned(),
        alive: true,
        age: 22.0,
        realm_index: realm,
        level: lv,
        stage: 0,
        vitality: 1.0,
        location_id: Some("l1".to_owned()),
        linh_can: Some(json!({"elements": {"moc": 60.0}, "variants": {}})),
        ..PersonRecord::default()
    };
    host.db_mut().upsert_person(pid(1), player);
    host.db_mut().upsert_person(pid(2), peer);
    host.db_mut().switch_player(Some(pid(1)));
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        200_000.0,
        &MoneyCause::Custom("test_init".to_owned()),
    );
    host.db_mut().rebuild_indices();
    Ok((host, g))
}

fn give_item(host: &mut SimHost, id_num: u32, mut rec: ItemRecord) -> ItemId {
    let id = iid(id_num);
    rec.id = id.to_string();
    host.db_mut().upsert_item(id, rec);
    host.db_mut().rebuild_indices();
    id
}

#[test]
fn rc18_5a_01_non_detached_observer_peek_returns_peek_only_and_preserves_status() -> Res {
    let (mut host, _) = host_with_player(1801, 1)?;
    // Pre-populate `w_observer_state` to verify non-detached peek does not flip it to OBSERVER_READONLY.
    let mut obs_map = OrdMap::new();
    obs_map.insert(
        "session_mode".to_owned(),
        Value::String("EMBODIED".to_owned()),
    );
    host.db_mut().world.w_observer_state = Some(obs_map);

    // (1) Outside observer mode, PassSeason { observer_only: true } keeps returning `not_observer_mode`.
    assert_err(
        &cmd(
            &mut host,
            Command::PassSeason {
                observer_only: true,
            },
        ),
        "not_observer_mode",
    );

    // (2) Toggle non-detached Observer Peek on a living playthrough.
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    ));
    assert_eq!(host.session().player_id, "p1");
    assert_eq!(host.session().playthrough_status, "active");
    let sess_mode = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("session_mode"))
        .and_then(Value::as_str);
    assert_ne!(
        sess_mode,
        Some("OBSERVER_READONLY"),
        "non-detached peek must not mark w_observer_state as OBSERVER_READONLY"
    );

    // (3) Both observer_only: true and false return `observer_peek_only`.
    assert_err(
        &cmd(
            &mut host,
            Command::PassSeason {
                observer_only: true,
            },
        ),
        "observer_peek_only",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::PassSeason {
                observer_only: false,
            },
        ),
        "observer_peek_only",
    );

    // (4) Truly detached observer clears player_id, sets status="observer", and advances cleanly.
    let before = (host.year(), host.season());
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    assert!(host.session().player_id.is_empty());
    assert_eq!(host.session().playthrough_status, "observer");
    let rep = cmd(
        &mut host,
        Command::PassSeason {
            observer_only: true,
        },
    );
    assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
    assert_ne!((host.year(), host.season()), before);
    Ok(())
}

#[test]
fn rc18_5a_02_hatch_and_evolve_set_grace_flags_and_beast_stats() -> Res {
    let (mut host, g) = host_with_player(1802, 2)?;
    // (1) Insect brood hatch sets `hatched_this_season: true`; tick 1 skips unpaid shock/cull.
    let brood = give_item(
        &mut host,
        10,
        ItemRecord {
            template_id: Some("thiet_khai".to_owned()),
            species_id: Some("thiet_khai".to_owned()),
            kind: Some("insect_brood".to_owned()),
            element: Some("kim".to_owned()),
            owner_id: Some("p1".to_owned()),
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
    let col0 = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("hatched colony missing")?;
    assert_eq!(
        col0.get("hatched_this_season").and_then(Value::as_bool),
        Some(true)
    );
    let _ = host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = Value::Null;
    let col1 = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing after grace")?;
    assert_eq!(col1.get("count").and_then(Value::as_i64), Some(20));
    assert_eq!(col1.get("mode").and_then(Value::as_str), Some("breed"));
    assert_eq!(
        col1.get("hatched_this_season").and_then(Value::as_bool),
        Some(false)
    );

    // (2) Swarm evolution sets `evolved_this_season: true` on BOTH success and failure seeds,
    // and the following tick skips shock/double-billing and clears the flag.
    let mut saw_success = false;
    let mut saw_failure = false;
    for seed_try in 1_u64..80 {
        if saw_success && saw_failure {
            break;
        }
        let (mut eh, _) = host_with_player(18000 + seed_try, 2)?;
        let b_item = give_item(
            &mut eh,
            10,
            ItemRecord {
                template_id: Some("thiet_khai".to_owned()),
                species_id: Some("thiet_khai".to_owned()),
                kind: Some("insect_brood".to_owned()),
                element: Some("kim".to_owned()),
                owner_id: Some("p1".to_owned()),
                tier: Some(0),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        assert_ack(&cmd(
            &mut eh,
            Command::BeastColonyOp {
                op: "hatch_insect".to_owned(),
                entity_id: b_item.to_string(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ));
        let cid = eh
            .db()
            .people
            .get(pid(1))
            .and_then(|p| {
                p.insect_colonies
                    .as_ref()?
                    .as_array()?
                    .first()?
                    .get("id")?
                    .as_str()
            })
            .ok_or("colony id missing")?
            .to_owned();
        if let Some(p) = eh.db_mut().people.get_mut(pid(1)) {
            p.season_time_used = Some(0.0);
            if let Some(c) = p
                .insect_colonies
                .as_mut()
                .and_then(|v| v.as_array_mut()?.first_mut()?.as_object_mut())
            {
                c.insert("hatched_this_season".to_owned(), Value::Bool(false));
                c.insert("count".to_owned(), json!(120));
                c.insert("population".to_owned(), json!(120));
            }
        }
        eh.session_mut().season_time_used = 0.0;
        let mut mat_ids = Vec::new();
        for mid in 11_u32..15 {
            let m = give_item(
                &mut eh,
                mid,
                ItemRecord {
                    template_id: Some("huyen_thiet".to_owned()),
                    kind: Some("material".to_owned()),
                    element: Some("kim".to_owned()),
                    rarity: Some(2),
                    tier: Some(2),
                    owner_id: Some("p1".to_owned()),
                    qty: Some(5.0),
                    value: Some(35.0),
                    ..ItemRecord::default()
                },
            );
            mat_ids.push(m.to_string());
        }
        let rep = cmd(
            &mut eh,
            Command::BeastColonyOp {
                op: "evolve_swarm".to_owned(),
                entity_id: cid,
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: mat_ids,
            },
        );
        assert_ack(&rep);
        let c_ev = eh
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
            .ok_or("colony missing after evolve")?;
        assert_eq!(
            c_ev.get("evolved_this_season").and_then(Value::as_bool),
            Some(true),
            "evolve_swarm must stamp evolved_this_season=true"
        );
        let tier_after = c_ev.get("tier").and_then(Value::as_i64).unwrap_or(0);
        let cnt_after_ev = c_ev.get("count").and_then(Value::as_i64).unwrap_or(0);
        if tier_after == 1 {
            saw_success = true;
        } else {
            saw_failure = true;
        }
        // Step 1 season with 0 diet materials: grace tick skips shock and clears evolved_this_season.
        let _ = eh.step_with_observer(false, "cultivate", None);
        let c_next = eh
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
            .ok_or("colony missing after evolve grace")?;
        assert_eq!(
            c_next.get("evolved_this_season").and_then(Value::as_bool),
            Some(false)
        );
        assert_eq!(
            c_next.get("count").and_then(Value::as_i64),
            Some(cnt_after_ev),
            "evolve grace season must not shock/shrink the swarm"
        );
    }
    assert!(
        saw_success && saw_failure,
        "expected to exercise both success and failure evolve_swarm branches"
    );

    // (3) Spirit beast hatch sets vitality=1.0, level=stage_first_level, tags w/ "companion" &
    // oracle `sync_mount_maturation` (`RC19-5A-07`: R1 `wolf_hound` unlocks `"mount"`),
    // injured_seasons=0, injured_this_season=false, hatched_this_season=true; tick 1 skips feed & aging.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let egg = give_item(
        &mut host,
        20,
        ItemRecord {
            template_id: Some("wolf_hound".to_owned()),
            family_id: Some("wolf_hound".to_owned()),
            kind: Some("beast_egg".to_owned()),
            element: Some("phong".to_owned()),
            owner_id: Some("p1".to_owned()),
            realm_index: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: egg.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let bid: PersonId = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.beasts.last()?.as_str()?.parse::<PersonId>().ok())
        .ok_or("hatched beast missing")?;
    let b = host.db().people.get(bid).ok_or("beast record missing")?;
    assert!((b.vitality - 1.0).abs() < 1e-9);
    assert_eq!(
        b.level,
        sim_rules::cultivation::ladder::stage_first_level(&g, 1, 0)
    );
    assert!(b.tags.iter().any(|t| t.as_str() == Some("companion")));
    assert!(b.tags.iter().any(|t| t.as_str() == Some("mount")));
    assert_eq!(b.injured_seasons, Some(0));
    assert_eq!(b.injured_this_season, Some(false));
    assert_eq!(b.hatched_this_season, Some(true));
    let age_before = b.age;
    let lt_before = host.db().ledger.balance(&Holder::Player);
    let _ = host.step_with_observer(false, "cultivate", None);
    let b_after = host
        .db()
        .people
        .get(bid)
        .ok_or("beast missing after tick")?;
    assert_eq!(b_after.hatched_this_season, Some(false));
    assert!((b_after.age - age_before).abs() < 1e-9);
    assert!((host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc18_5a_03_tend_beast_heals_injury_and_unblocks_advance_beast() -> Res {
    let (mut host, _) = host_with_player(1803, 1)?;
    let egg = give_item(
        &mut host,
        30,
        ItemRecord {
            template_id: Some("wolf_hound".to_owned()),
            family_id: Some("wolf_hound".to_owned()),
            kind: Some("beast_egg".to_owned()),
            element: Some("phong".to_owned()),
            owner_id: Some("p1".to_owned()),
            realm_index: Some(0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: egg.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let bid: PersonId = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.beasts.last()?.as_str()?.parse::<PersonId>().ok())
        .ok_or("hatched beast missing")?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;

    // (1) Healthy loyal beast refuses `tend_beast` with `already_healthy` (0 LT, 0 season spent).
    let lt_before = host.db().ledger.balance(&Holder::Player);
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "tend_beast".to_owned(),
                entity_id: bid.to_string(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "already_healthy",
    );
    assert!((host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6);
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.season_time_used)
            .unwrap_or(0.0)
            < 1e-6
    );

    // (2) Injured peak-stage beast is blocked from `advance_beast` with `beast_injured`,
    // then `tend_beast` clears injury and unblocks `advance_beast`.
    if let Some(b) = host.db_mut().people.get_mut(bid) {
        b.stage = 3;
        b.injured_seasons = Some(2);
        b.injured_this_season = Some(true);
    }
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "advance_beast".to_owned(),
                entity_id: bid.to_string(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "injured",
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "tend_beast".to_owned(),
            entity_id: bid.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let b_healed = host.db().people.get(bid).ok_or("beast missing")?;
    assert_eq!(b_healed.injured_seasons, Some(0));
    assert_eq!(b_healed.injured_this_season, Some(false));
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let adv = cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "advance_beast".to_owned(),
            entity_id: bid.to_string(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    );
    assert_ne!(
        code_of(&adv),
        "injured",
        "tended beast must pass injured gate, got {adv:?}"
    );
    Ok(())
}

#[test]
fn rc18_5a_04_build_shared_work_updates_site_works_prod_for_formula_h() -> Res {
    let (mut host, g) = host_with_player(1804, 2)?;
    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.owner_key = Some(Value::String("p1".to_owned()));
        pl.site = Some(json!({
            "resource": "ore",
            "kind": "mine",
            "base_output": 10.0,
            "reserve": 100.0,
            "reserve_max": 100.0,
            "worked": true,
        }));
    }
    // Give every material template from GameData so `pay_work` finds matching resource kinds & elements.
    for (next_item, (_, key, mdef)) in (40_u32..).zip(g.items_materials.iter()) {
        give_item(
            &mut host,
            next_item,
            ItemRecord {
                template_id: Some(key.to_owned()),
                kind: Some("material".to_owned()),
                element: Some(mdef.element.clone()),
                rarity: Some(i64::from(mdef.rarity).max(4)),
                tier: Some(3),
                owner_id: Some("p1".to_owned()),
                qty: Some(50.0),
                value: Some(100.0),
                ..ItemRecord::default()
            },
        );
    }
    let vd_per = sim_world::provinces::cave_abode::work_def(&g, "vein_dressing")
        .and_then(|w| w.get("per_level"))
        .and_then(DataVal::as_f64)
        .ok_or("vein_dressing per_level missing")?;
    let wm_per = sim_world::provinces::cave_abode::work_def(&g, "worked_mine")
        .and_then(|w| w.get("per_level"))
        .and_then(DataVal::as_f64)
        .ok_or("worked_mine per_level missing")?;
    assert!(vd_per > 0.0 && wm_per > 0.0);

    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "build_work".to_owned(),
            place_id: None,
            work_id: Some("vein_dressing".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let wp1 = host
        .db()
        .places
        .get(lid(1))
        .and_then(|pl| pl.site.as_ref()?.get("works_prod")?.as_f64())
        .unwrap_or(0.0);
    assert!(
        (wp1 - vd_per).abs() < 1e-9,
        "expected works_prod={vd_per}, got {wp1}"
    );

    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
        p.extras.shift_remove("pending_build_work_seasons");
    }
    host.session_mut().season_time_used = 0.0;
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "build_work".to_owned(),
            place_id: None,
            work_id: Some("worked_mine".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let wp2 = host
        .db()
        .places
        .get(lid(1))
        .and_then(|pl| pl.site.as_ref()?.get("works_prod")?.as_f64())
        .unwrap_or(0.0);
    assert!(
        (wp2 - (vd_per + wm_per)).abs() < 1e-9,
        "expected works_prod={}, got {wp2}",
        vd_per + wm_per
    );
    Ok(())
}

#[test]
fn rc18_5a_05_thousand_talismans_exempts_first_two_uses_in_live_duel() -> Res {
    let g = gd()?;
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

    let run_duel_case = |seed: u64,
                         with_keystone: bool,
                         opp_realm: i64,
                         opp_lv: i64,
                         opp_vit: f64|
     -> Result<(f64, i32), String> {
        let (mut host, g_local) = host_with_player(seed, 2)?;
        if with_keystone && let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.tree_nodes.push(5586);
        }
        if let Some(opp) = host.db_mut().people.get_mut(pid(2)) {
            opp.realm_index = opp_realm;
            opp.level = opp_lv;
            opp.vitality = opp_vit;
        }
        give_item(
            &mut host,
            71,
            ItemRecord {
                kind: Some("talisman".to_owned()),
                template_id: Some(combat_tal_tpl.clone()),
                owner_id: Some("p1".to_owned()),
                tier: Some(2),
                qty: Some(5.0),
                value: Some(100.0),
                ..ItemRecord::default()
            },
        );
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.slotted_talismans = Some(json!([{
                "slot": 0,
                "item_id": "i71",
                "template_id": combat_tal_tpl,
                "tier": 2,
                "guard": "always",
            }]));
        }
        let free_n = {
            let p = host.db().people.get(pid(1)).ok_or("player missing")?;
            let dao_g = sim_rules::dao::tree::DaoDoGraph::from_game_data(&g_local)
                .map_err(|e| e.to_string())?;
            let graphs = sim_session::views::fight::CompileGraphs {
                dao_graph: Some(&dao_g),
                ..sim_session::views::fight::CompileGraphs::default()
            };
            let sheet = sim_session::views::fight::build_full_sheet(p, host.db(), &g_local, graphs);
            sim_rules::crafting::talismans::free_uses_per_talisman(sheet.held_effects())
        };
        host.db_mut().event_store.flags.insert(
            "flag:p1|open_provoke_p2".to_owned(),
            EventFlagRecord {
                id: "flag:p1|open_provoke_p2".to_owned(),
                kind: "flag".to_owned(),
                scope_id: "p1".to_owned(),
                name: "open_provoke_p2".to_owned(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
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
        let rem = host
            .db()
            .items
            .get(iid(71))
            .and_then(|it| it.qty)
            .unwrap_or(0.0);
        Ok((rem, free_n))
    };

    // Case A: medium fight where talisman fires 1..=2 times -> plain deducts >= 1, Thousand Talismans (`5586`) deducts 0.
    let mut verified_zero = false;
    'find_zero: for opp_vit in [0.40_f64, 0.55, 0.70, 0.85] {
        for s in 1805_u64..1815 {
            let (rem_plain, free_plain) = run_duel_case(s, false, 2, 41, opp_vit)?;
            assert_eq!(free_plain, 0);
            let used_plain = (5.0 - rem_plain).round() as i32;
            if used_plain >= 1 {
                let (rem_ks, free_ks) = run_duel_case(s, true, 2, 41, opp_vit)?;
                assert_eq!(free_ks, 2, "keystone 5586 must grant 2 free talisman uses");
                let used_ks = (5.0 - rem_ks).round() as i32;
                if used_ks == 0 {
                    verified_zero = true;
                    break 'find_zero;
                }
            }
        }
    }
    assert!(
        verified_zero,
        "expected a live duel where plain consumed >= 1 talisman and Thousand Talismans (5586) consumed 0"
    );

    // Case B: longer fight (seed 1805 vs sturdy R2 peer) where 5586 fires 3 times -> at most 1 billable deduction (`3 - 2 = 1`),
    // strictly fewer deductions than plain (`2`).
    let (rem_plain_long, _) = run_duel_case(1805, false, 2, 55, 1.0)?;
    let (rem_ks_long, free_ks_long) = run_duel_case(1805, true, 2, 55, 1.0)?;
    assert_eq!(free_ks_long, 2);
    let used_plain_long = (5.0 - rem_plain_long).round() as i32;
    let used_ks_long = (5.0 - rem_ks_long).round() as i32;
    assert!(
        used_plain_long >= 2 && used_ks_long <= 1,
        "long fight: plain used {used_plain_long}, keystone 5586 should deduct <= 1, got {used_ks_long}"
    );
    Ok(())
}

#[test]
fn rc18_5a_06_resolved_player_event_stamps_bilingual_l10n_and_en_toast_adr0007() -> Res {
    let g = gd()?;
    let tlib = TemplateLibrary::from_game_data(&g);
    let tpl = tlib
        .get_event("ev_a7h_201")
        .ok_or("ev_a7h_201 missing from TemplateLibrary")?;

    let setup_host = |seed: u64| -> Result<SimHost, String> {
        let (mut host, _) = host_with_player(seed, 0)?;
        let live = materialize_event(host.db(), tpl, "p1", "p2", "", "hook", "");
        host.session_mut().pending_event = live_event_to_pending_json(&live);
        Ok(host)
    };

    let mut host_en = setup_host(1806)?;
    let mut host_vi = setup_host(1806)?;
    let first_choice = host_en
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
        .unwrap_or("choice_0")
        .to_owned();

    let rep_en = cmd_loc(
        &mut host_en,
        Command::ResolveEventChoice {
            event_id: "ev_a7h_201".to_owned(),
            choice_id: first_choice.clone(),
            use_check_talisman: None,
            prep_preset: None,
        },
        "en",
    );
    let rep_vi = cmd_loc(
        &mut host_vi,
        Command::ResolveEventChoice {
            event_id: "ev_a7h_201".to_owned(),
            choice_id: first_choice,
            use_check_talisman: None,
            prep_preset: None,
        },
        "vi",
    );

    let msg_en = match rep_en {
        Reply::ActionAck { message, .. } => message,
        other => return Err(format!("expected EN ActionAck, got {other:?}")),
    };
    let msg_vi = match rep_vi {
        Reply::ActionAck { message, .. } => message,
        other => return Err(format!("expected VI ActionAck, got {other:?}")),
    };
    assert!(!msg_en.is_empty() && !msg_vi.is_empty());
    assert_ne!(
        msg_en, msg_vi,
        "EN and VI ActionAck toasts must localize distinctly"
    );
    assert!(
        msg_en.is_ascii()
            || !msg_en.chars().any(|c| {
                "ăâđêôơưĂÂĐÊÔƠƯáàảãạấầẩẫậắằẳẵặéèẻẽẹếềểễệíìỉĩịóòỏõọốồổỗộớờởỡợúùủũụứừửữựýỳỷỹỵ"
                    .contains(c)
            }),
        "EN toast must not leak Vietnamese diacritics: {msg_en}"
    );
    assert_eq!(
        host_en.state_hash(),
        host_vi.state_hash(),
        "ADR-0007: resolving an event in EN vs VI must produce identical sim_hash"
    );

    let ev = host_en
        .db()
        .events
        .iter()
        .filter_map(|(_, e)| (e.kind.as_deref() == Some("ev_a7h_201")).then_some(e))
        .next_back()
        .ok_or("persisted story EventRecord missing")?;
    let tp = ev.text_params.as_ref().ok_or("text_params missing")?;
    let tp_en = tp.get("en").and_then(Value::as_str).unwrap_or("");
    let tp_vi = tp.get("vi").and_then(Value::as_str).unwrap_or("");
    assert!(!tp_en.is_empty() && !tp_vi.is_empty() && tp_en != tp_vi);
    let data = ev.data.as_ref().ok_or("event data missing")?;
    assert_eq!(
        data.get("l10n_domain").and_then(Value::as_str),
        Some("events_hooks")
    );
    assert_eq!(
        data.get("l10n_id").and_then(Value::as_str),
        Some("ev_a7h_201")
    );
    assert_eq!(data.get("l10n_field").and_then(Value::as_str), Some("log"));
    assert!(data.get("l10n_subs").is_some_and(Value::is_object));
    Ok(())
}

#[test]
fn rc18_5a_07_set_colony_mode_preserves_deploy_between_breed_and_maintain() -> Res {
    let (mut host, _) = host_with_player(1807, 1)?;
    let brood = give_item(
        &mut host,
        60,
        ItemRecord {
            template_id: Some("thiet_khai".to_owned()),
            species_id: Some("thiet_khai".to_owned()),
            kind: Some("insect_brood".to_owned()),
            element: Some("kim".to_owned()),
            owner_id: Some("p1".to_owned()),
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
    let cid = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| {
            p.insect_colonies
                .as_ref()?
                .as_array()?
                .first()?
                .get("id")?
                .as_str()
        })
        .ok_or("colony id missing")?
        .to_owned();

    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_deploy".to_owned(),
            entity_id: cid.clone(),
            target_id: None,
            value_i32: Some(12),
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    for next_mode in ["maintain", "breed"] {
        assert_ack(&cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "set_colony_mode".to_owned(),
                entity_id: cid.clone(),
                target_id: Some(next_mode.to_owned()),
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ));
        let c = host
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
            .ok_or("colony missing")?;
        assert_eq!(c.get("deployed").and_then(Value::as_bool), Some(true));
        assert_eq!(c.get("active").and_then(Value::as_bool), Some(true));
        assert_eq!(c.get("deploy_count").and_then(Value::as_i64), Some(12));
    }

    // Step 1 season so deploy wake-lock expires before hibernating to `"dormant"`.
    let _ = host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = Value::Null;
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".to_owned(),
            entity_id: cid.clone(),
            target_id: Some("dormant".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let c_dorm = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("colony missing")?;
    assert_eq!(c_dorm.get("deployed").and_then(Value::as_bool), Some(false));
    assert_eq!(c_dorm.get("active").and_then(Value::as_bool), Some(false));
    assert_eq!(c_dorm.get("deploy_count").and_then(Value::as_i64), Some(0));

    // Preserve existing contract: invalid modes still rejected.
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "set_colony_mode".to_owned(),
                entity_id: cid,
                target_id: Some("harvest".to_owned()),
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "invalid_mode",
    );
    Ok(())
}

#[test]
fn rc18_5a_08_open_abode_skips_digging_season_upkeep_and_unpaid() -> Res {
    let g = gd()?;
    let mut host = SimHost::new(1808);
    host.attach_game_data(g.clone());
    let ng = cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(1808),
            name: "Abode Digger".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: String::new(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("one_life".to_owned()),
            birth_mode: Some("natural".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    );
    assert!(matches!(ng, Reply::WorldSummary(_)), "got {ng:?}");
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_perk_context.clear();
    let p_id: PersonId = host
        .session()
        .player_id
        .parse()
        .map_err(|e| format!("{e}"))?;
    let cur_tile = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.location_id.as_deref())
        .and_then(|ls| ls.strip_prefix('l')?.parse::<u32>().ok())
        .and_then(|n| host.db().places.get(lid(n)))
        .and_then(|pl| pl.tile.as_ref()?.as_array())
        .and_then(|a| Some((a.first()?.as_i64()? as i32, a.get(1)?.as_i64()? as i32)))
        .ok_or("player start tile missing")?;

    // Find an adjacent unoccupied land wilderness tile `(tx, ty)` within 1..=3 tiles.
    let mut target_tile = None;
    'outer: for dx in -3..=3_i32 {
        for dy in -3..=3_i32 {
            if dx == 0 && dy == 0 {
                continue;
            }
            let (tx, ty) = (cur_tile.0 + dx, cur_tile.1 + dy);
            let occupied = host.db().places.iter().any(|(_, pl)| {
                pl.tile.as_ref().and_then(Value::as_array).is_some_and(|a| {
                    a.first().and_then(Value::as_i64) == Some(i64::from(tx))
                        && a.get(1).and_then(Value::as_i64) == Some(i64::from(ty))
                })
            });
            if !occupied {
                target_tile = Some((tx, ty));
                break 'outer;
            }
        }
    }
    let (tx, ty) = target_tile.ok_or("no adjacent wilderness tile found")?;
    let cur_bal = host.db().ledger.balance(&Holder::Player);
    if cur_bal > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            cur_bal,
            &MoneyCause::Custom("test_reset".to_owned()),
        );
    }
    // Fund exact expected opening cost (`map_works.config["abode_cost_frac"] * realm_lt_max`).
    let open_frac = g
        .map_works
        .config
        .get("abode_cost_frac")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let r0_max = g
        .realms
        .iter()
        .next()
        .and_then(|(_, _, r)| g.events_budgets.per_realm.get(&r.id))
        .and_then(|m| m.get("linh_thach_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(80.0);
    let exact_cost = sim_core::gmath::round(r0_max * open_frac).max(1.0);
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        exact_cost,
        &MoneyCause::Custom("test_fund".to_owned()),
    );

    let rep = cmd(
        &mut host,
        Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some(format!("{tx},{ty}")),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    );
    assert!(
        matches!(rep, Reply::SeasonReport { .. } | Reply::ActionAck { .. }),
        "expected open_abode success, got {rep:?}"
    );
    let end_lt = host.db().ledger.balance(&Holder::Player);
    assert!(
        end_lt.abs() < 1e-6,
        "expected exact opening cost burned with 0 extra upkeep (end_lt={end_lt})"
    );
    let home_id = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.home_id.clone())
        .ok_or("new abode home_id missing")?;
    let home_lid = home_id
        .strip_prefix('l')
        .and_then(|s| s.parse::<u32>().ok())
        .map(lid)
        .ok_or("invalid home_id")?;
    let ab = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.qi.as_ref()?.get("abode"))
        .ok_or("abode qi block missing")?;
    assert_eq!(
        ab.get("unpaid").and_then(Value::as_i64),
        Some(0),
        "claim_season grace must prevent unpaid=1 on digging season"
    );
    assert_ne!(
        ab.get("claim_season").and_then(Value::as_bool),
        Some(true),
        "digging season S6_abode tick must consume claim_season"
    );
    Ok(())
}

#[test]
fn rc18_5a_09_teleport_blink_and_new_game_refresh_local_quest_board() -> Res {
    let g = gd()?;
    // (1) Fresh NewGame Turn 0 populates local quest board immediately.
    let mut host = SimHost::new(1809);
    host.attach_game_data(g.clone());
    let ng = cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(1809),
            name: "Board Seeker".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: String::new(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("one_life".to_owned()),
            birth_mode: Some("natural".to_owned()),
            tribulation_enabled: Some(true),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    );
    assert!(matches!(ng, Reply::WorldSummary(_)), "got {ng:?}");
    let qv = view_req(&mut host, ViewReq::QuestsState);
    match qv {
        Reply::QuestsState(q) => {
            assert!(
                !q.board_offers.is_empty(),
                "NewGame Turn 0 must populate local quest board offers"
            );
        }
        other => return Err(format!("expected QuestsState reply, got {other:?}")),
    }

    // (2) op_teleport and op_blink populate db.quest_boards at destination without passing a season.
    let (mut th, _) = host_with_player(1810, 1)?;
    assert!(!th.db().quest_boards.contains_key("l2"));
    assert_ack(&cmd(
        &mut th,
        Command::WorldMiscOp {
            op: "teleport".to_owned(),
            target_id: Some("l2".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    ));
    let offers_tp = th.db().quest_boards.get("l2").map_or(0, |b| b.slots.len());
    assert!(
        offers_tp > 0,
        "op_teleport must refresh destination quest board immediately"
    );

    // Grant Cap #21 (Blink Mark) and blink back to l1 after clearing l1's quest board.
    th.db_mut().quest_boards.shift_remove("l1");
    if let Some(p) = th.db_mut().people.get_mut(pid(1)) {
        p.capabilities = Some(json!([21]));
        p.visited = Some(json!({"l1": true, "l2": true}));
        p.season_time_used = Some(0.0);
    }
    th.session_mut().season_time_used = 0.0;
    assert_ack(&cmd(
        &mut th,
        Command::WorldMiscOp {
            op: "blink".to_owned(),
            target_id: Some("l1".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    ));
    let offers_blink = th.db().quest_boards.get("l1").map_or(0, |b| b.slots.len());
    assert!(
        offers_blink > 0,
        "op_blink must refresh destination quest board immediately"
    );
    Ok(())
}
