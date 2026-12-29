//! Wave 15 Sub-Lane `5B` Regression Suite — Lifecycle, God Mode & Save.
//!
//! Covers: `RC15-5B-01` (P0), `-02`, `-03`, `-04` (P1), `-11`, `-12`, `-14`, `-18`, `-21` (P2),
//! `-27`, `-31`, `-36`, `-37`, `-40` (P3), plus the watchlist cap, the mid-sealing death refund and
//! the failed-tribulation swarm loss ported from the v1 suites listed in `M19`.

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, Reply, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{AssetSource, FsAssetSource, GameData, ItemRecord, NpcTraitsRecord, PersonRecord};
use sim_session::god_mode::current_state_revision;
use sim_session::{
    SaveMeta, SimHost, decode_base64, decode_ttd2, decode_world_ttd2, encode_ttd2_raw,
};
use sim_state::{Holder, import_godot_json_save};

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

fn y200(observer: bool) -> TestRes<SimHost> {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let bytes = FsAssetSource::new(dir, None).read_bytes("y200_prestate.json")?;
    let save = import_godot_json_save(&bytes)?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(shared_gd()?);
    let year = i32::try_from(save.session.year)?;
    let season = u32::try_from(save.session.season)?;
    host.install_world_state(year, season, 2026, 2026, save.db, observer);
    Ok(host)
}

/// Posts a command given as its wire JSON.
fn post(host: &mut SimHost, command: Value) -> TestRes<Reply> {
    let command: Command = serde_json::from_value(command)?;
    let locale = Some("en".to_owned());
    let bytes = serde_json::to_vec(&WireRequest::Command { command, locale })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn ok(host: &mut SimHost, command: Value) -> TestRes<Reply> {
    match post(host, command.clone())? {
        Reply::Error { error } => {
            Err(format!("{command}: {} {}", error.code, error.message).into())
        }
        r => Ok(r),
    }
}

fn refused(host: &mut SimHost, command: Value, code: &str) -> TestRes {
    match post(host, command.clone())? {
        Reply::Error { error } => assert_eq!(error.code, code, "{command}: {}", error.message),
        r => return Err(format!("{command} must be refused with {code}: {r:?}").into()),
    }
    Ok(())
}

fn god(op: &str, target: impl ToString, rest: Value) -> Value {
    let mut c = json!({"kind": "god_mode_op", "op": op, "target_id": target.to_string()});
    if let (Some(c), Some(rest)) = (c.as_object_mut(), rest.as_object()) {
        c.extend(rest.clone());
    }
    c
}

fn simple(kind: &str) -> Value {
    json!({ "kind": kind })
}

fn possess(pid: PersonId) -> Value {
    json!({"kind": "possess_npc", "person_id": pid.to_string()})
}

fn detach() -> Value {
    json!({"kind": "set_observer_mode", "enabled": true, "detach": true})
}

fn new_game(seed: u64, observer: bool, preset: &str) -> Value {
    json!({
        "kind": "new_game", "seed": seed.to_string(), "name": "W15", "origin_id": "tan_tu",
        "root_id": "balanced", "observer_start": observer, "storyteller_preset": preset
    })
}

fn save_slot(host: &mut SimHost, slot: &str) -> TestRes<String> {
    match ok(
        host,
        json!({"kind": "save_to_slot", "slot_id": slot, "label": ""}),
    )? {
        Reply::SaveSnapshot { ttd2_base64, .. } => Ok(ttd2_base64),
        r => Err(format!("expected SaveSnapshot, got {r:?}").into()),
    }
}

fn load(b64: &str) -> TestRes<SimHost> {
    let mut host = SimHost::new(1);
    host.attach_game_data(shared_gd()?);
    ok(&mut host, json!({"kind": "load_ttd2", "base64_bytes": b64}))?;
    Ok(host)
}

fn player(host: &SimHost) -> TestRes<PersonId> {
    let pid = host.db().ledger.player_id();
    pid.ok_or_else(|| "no player".into())
}

fn person(host: &mut SimHost, pid: PersonId) -> TestRes<&mut PersonRecord> {
    let found = host.db_mut().people.get_mut(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn look(host: &SimHost, pid: PersonId) -> TestRes<&PersonRecord> {
    let found = host.db().people.get(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn npcs(host: &SimHost, n: usize) -> Vec<PersonId> {
    let me = host.db().ledger.player_id();
    let living = host.db().living().iter().copied();
    living
        .filter(|&p| Some(p) != me && look(host, p).is_ok_and(|r| !r.is_beast))
        .take(n)
        .collect()
}

fn observer_flag(host: &SimHost, key: &str) -> Option<Value> {
    let obs = host.db().world.w_observer_state.as_ref();
    obs.and_then(|o| o.get(key)).cloned()
}

fn die_of_old_age(host: &mut SimHost) -> TestRes<PersonId> {
    let pid = player(host)?;
    person(host, pid)?.age = 5_000.0;
    host.step_with_observer(false, "cultivate", None);
    assert!(host.session().life_over && !look(host, pid)?.alive);
    Ok(pid)
}

/// Puts the player at the last step before ascension with an unprepared body, then attempts it.
fn die_in_tribulation(host: &mut SimHost) -> TestRes<PersonId> {
    let pid = player(host)?;
    host.session_mut().tribulation_enabled = true;
    let p = person(host, pid)?;
    (p.realm_index, p.level, p.level_peak, p.stage) = (4, 110, 110, 3);
    (p.equipped, p.vitality) = (Some(json!([])), 0.05);
    ok(host, simple("attempt_ascension"))?;
    assert!(host.session().life_over && !look(host, pid)?.alive);
    Ok(pid)
}

/// `RC15-5B-01` (P0): after a REAL sandbox death (old age and tribulation, both of which set
/// `playthrough_status = "ended"`) `FinalizeSandboxDeath` detaches to observer mode exactly once.
#[test]
fn rc15_5b_01_finalize_sandbox_death_works_after_every_real_death_path() -> TestRes {
    for die in [die_of_old_age, die_in_tribulation] {
        let mut host = y200(false)?;
        ok(&mut host, simple("enable_sandbox_mode"))?;
        host.session_mut().playthrough_mode = "sandbox".to_owned();
        let pid = die(&mut host)?;
        assert_eq!(host.session().playthrough_status, "ended", "a real death");
        ok(&mut host, simple("finalize_sandbox_death"))?;
        let prior = look(&host, pid)?.extras.get("prior_player");
        assert_eq!(prior, Some(&json!(true)));
        assert_eq!(host.db().ledger.player_id(), None);
        let s = host.session();
        assert!(s.player_id.is_empty() && !s.life_over);
        assert_eq!(s.playthrough_status, "observer");
        let mode = observer_flag(&host, "session_mode");
        assert_eq!(mode, Some(json!("OBSERVER_GOD")));
        refused(&mut host, simple("finalize_sandbox_death"), "no_player")?;
        // The world goes on without its former host.
        host.step_with_observer(true, "observer", None);
        assert!(host.db().ledger_gap().abs() < 1e-3);
    }
    Ok(())
}

/// `RC15-5B-02` (P1): starting World B after World A's Winter must not leak A's pending ratings
/// batch: B is bit-identical to a fresh host started on the same seed.
#[test]
fn rc15_5b_02_new_game_never_inherits_the_previous_worlds_winter_ratings() -> TestRes {
    let mut used = y200(true)?;
    ok(&mut used, detach())?;
    // RC16-5B-07: observer ratings fire on the anchored stride season.
    for _ in 0..6 {
        used.step_with_observer(true, "observer", None);
        if !used.session().rating_pending.panels.is_empty() {
            break;
        }
    }
    assert!(!used.session().rating_pending.panels.is_empty());
    let mut fresh = SimHost::new(5);
    fresh.attach_game_data(shared_gd()?);
    for host in [&mut used, &mut fresh] {
        ok(host, new_game(1502, true, "standard"))?;
        assert!(host.session().rating_pending.panels.is_empty(), "leaked");
        // Meta progress legitimately carries over; only world state is compared.
        host.session_mut().knowledge = OrdMap::new();
        host.step_with_observer(true, "observer", None);
    }
    let ratings = |h: &SimHost| serde_json::to_value(&h.db().ratings);
    assert!(ratings(&used)? == ratings(&fresh)?, "ratings differ");
    assert_eq!(used.sim_hash(), fresh.sim_hash());
    Ok(())
}

/// `RC15-5B-03` (P1): each trait category lands in its own `npc_traits` field, removal clears it,
/// and per-trait `opposed` pairs exclude each other.
#[test]
fn rc15_5b_03_edit_trait_routes_every_category_and_honours_opposed_pairs() -> TestRes {
    let mut host = y200(true)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    let pid = npcs(&host, 1)[0];
    person(&mut host, pid)?.npc_traits = Some(NpcTraitsRecord::default());
    let edit = |id: &str, add: bool| god("edit_trait", pid, json!({"text": id, "flag": add}));
    let traits = |h: &SimHost| -> TestRes<Value> {
        let nt = look(h, pid)?.npc_traits.clone();
        Ok(serde_json::to_value(nt.ok_or("npc_traits")?)?)
    };
    let cases = [
        ("strategist", "calling"),
        ("quick_minded", "talent"),
        ("battle_hardened", "gained"),
        ("drowns_in_wine", "coping"),
    ];
    for (id, field) in cases {
        ok(&mut host, edit(id, true))?;
        let nt = traits(&host)?;
        assert!(nt[field].to_string().contains(id), "{id} -> {nt}");
        assert_eq!(nt["personality"], json!([]), "{id} misrouted");
    }
    ok(&mut host, edit("shaken", true))?;
    let gained = traits(&host)?["gained"].to_string();
    assert!(gained.contains("shaken") && !gained.contains("battle_hardened"));
    for id in ["strategist", "quick_minded", "shaken", "drowns_in_wine"] {
        ok(&mut host, edit(id, false))?;
        assert!(!traits(&host)?.to_string().contains(id), "{id} not removed");
    }
    let nt = look(&host, pid)?.npc_traits.as_ref().ok_or("npc_traits")?;
    assert!(nt.coping.is_none());
    Ok(())
}

/// `RC15-5B-04` (P1): possessing `A` closes only `A`'s live arcs (`actor_possessed`), keeps closed
/// history, and never touches a former co-lead's unrelated arc or claim.
#[test]
fn rc15_5b_04_possession_releases_only_the_targets_active_arcs() -> TestRes {
    let mut host = y200(true)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    ok(&mut host, detach())?;
    let ids: Vec<String> = npcs(&host, 4).iter().map(ToString::to_string).collect();
    let [a, b, c, d] = &ids[..] else {
        return Err("four people".into());
    };
    let arc = |id: &str, state: &str, x: &str, y: &str| json!({"arc_id": id, "state": state, "roles": {"lead_a": x, "lead_b": y}});
    let claim = |id: &str| json!({"owner": "arc", "ref_id": id, "until_season": 99_999});
    let mut arcs = OrdMap::new();
    let active = json!([
        arc("arc_live", "STAGE_ACTIVE", b, c),
        arc("arc_mine", "STAGE_ACTIVE", a, d)
    ]);
    arcs.insert("active".to_owned(), active);
    arcs.insert("arcs".to_owned(), json!([arc("arc_old", "RESOLVED", a, b)]));
    arcs.insert("closed_total".to_owned(), json!(7));
    arcs.insert("fallback_timeout_total".to_owned(), json!(2));
    let claims = json!({a: claim("arc_mine"), d: claim("arc_mine"), b: claim("arc_live"), c: claim("arc_live")});
    arcs.insert("actor_claims".to_owned(), claims);
    host.db_mut().world.w_npc_arcs = Some(arcs);
    for (who, id) in [
        (a, "arc_mine"),
        (d, "arc_mine"),
        (b, "arc_live"),
        (c, "arc_live"),
    ] {
        person(&mut host, who.parse()?)?.agent = Some(json!({"arc_id": id, "state": "in_arc"}));
    }

    ok(&mut host, possess(a.parse()?))?;
    let arcs = serde_json::to_value(&host.db().world.w_npc_arcs)?;
    assert_eq!(
        arcs["active"],
        json!([arc("arc_live", "STAGE_ACTIVE", b, c)])
    );
    let history = arcs["arcs"].as_array().ok_or("history")?;
    assert_eq!(history[0], arc("arc_old", "RESOLVED", a, b));
    let closed = history.iter().find(|x| x["arc_id"] == "arc_mine");
    let closed = closed.ok_or("arc_mine must be archived")?;
    assert_eq!(closed["state"], "FALLBACK_RESOLVED");
    assert_eq!(closed["fallback_reason"], "actor_possessed");
    assert_eq!(arcs["closed_total"], 8);
    assert_eq!(arcs["fallback_timeout_total"], 2, "not a timeout");
    let kept = json!({b: claim("arc_live"), c: claim("arc_live")});
    assert_eq!(arcs["actor_claims"], kept);
    let arc_of = |p: &str| -> TestRes<Value> {
        let agent = look(&host, p.parse()?)?.agent.clone();
        Ok(agent.unwrap_or_default()["arc_id"].clone())
    };
    assert_eq!([arc_of(b)?, arc_of(c)?], ["arc_live", "arc_live"]);
    assert_eq!([arc_of(a)?, arc_of(d)?], [Value::Null, Value::Null]);
    // `pair_arc_cooldown_seasons` (40) from the data, on the calendar's own season count.
    let until = arcs["pair_cooldowns"].as_object().ok_or("cooldowns")?;
    let now = i64::from(host.year()) * 4 + i64::from(host.season());
    let until: Vec<i64> = until.values().filter_map(Value::as_i64).collect();
    assert_eq!(until, [now + 40]);
    Ok(())
}

/// `RC15-5B-11` (P2): the embodied player cannot found a sect by decree; a founded minor sect gets
/// its generated capacity.
#[test]
fn rc15_5b_11_found_sect_rejects_the_player_and_sets_capacity() -> TestRes {
    let mut host = y200(false)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    let hqs: Vec<String> = host
        .db()
        .sects
        .iter()
        .filter_map(|(_, s)| s.hq_place_id.clone())
        .collect();
    let mut places = host.db().places.iter().map(|(_, p)| p.id.clone());
    let place = places.find(|p| !hqs.contains(p)).ok_or("free place")?;
    drop(places);
    let args = json!({"secondary_id": place, "amount": 1000.0, "text": "W15 Sect"});
    let me = player(&host)?;
    let mine = god("found_sect", me, args.clone());
    refused(&mut host, mine, "player_cannot_found_sect")?;
    let founder = npcs(&host, usize::MAX).into_iter().find(|&p| {
        let id = p.to_string();
        let mut sects = host.db().sects.iter();
        !sects.any(|(_, s)| s.leader_id.as_ref() == Some(&id))
    });
    ok(
        &mut host,
        god("found_sect", founder.ok_or("founder")?, args),
    )?;
    let mut sects = host.db().sects.iter();
    let new = sects.find(|(_, s)| s.name == "W15 Sect").ok_or("sect")?.1;
    assert!(
        new.capacity.is_some_and(|c| c >= 25.0),
        "{:?}",
        new.capacity
    );
    Ok(())
}

/// `RC15-5B-12` + `-31`: `state_revision` only ever grows (season end, all four lifecycle moves,
/// decree, rollback), and a stale or malformed `expected_state_revision` is refused.
#[test]
fn rc15_5b_12_31_state_revision_is_monotonic_and_malformed_tokens_are_stale() -> TestRes {
    let mut host = y200(false)?;
    let mut last = current_state_revision(&host);
    let mut grew = |h: &SimHost, what: &str| {
        let now = current_state_revision(h);
        assert!(now > last, "{what}: {last} -> {now}");
        last = now;
    };
    host.step_with_observer(false, "cultivate", None);
    grew(&host, "season end");
    host.session_mut().pending_event = Value::Null;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    grew(&host, "enable sandbox");
    let ids = npcs(&host, 2);
    let grant = |text: Value| god("grant_stones", ids[0], json!({"amount": 5.0, "text": text}));
    ok(&mut host, grant(json!(null)))?;
    grew(&host, "decree");
    ok(&mut host, simple("rollback_divine_checkpoint"))?;
    grew(&host, "rollback");
    let now = current_state_revision(&host);
    for bad in ["abc".to_owned(), String::new(), (now - 1).to_string()] {
        let reply = post(
            &mut host,
            grant(json!(format!("expected_state_revision:{bad}"))),
        )?;
        assert!(matches!(reply, Reply::Error { .. }), "'{bad}' accepted");
    }
    ok(
        &mut host,
        grant(json!(format!("expected_state_revision:{now}"))),
    )?;
    grew(&host, "decree with the right revision");
    die_of_old_age(&mut host)?;
    grew(&host, "death season");
    ok(&mut host, simple("finalize_sandbox_death"))?;
    grew(&host, "finalize sandbox death");
    ok(&mut host, possess(ids[1]))?;
    grew(&host, "possess");

    let mut host = y200(false)?;
    host.session_mut().playthrough_mode = "continue".to_owned();
    die_of_old_age(&mut host)?;
    let before = current_state_revision(&host);
    let end = json!({"kind": "end_playthrough", "retire_peacefully": false});
    ok(&mut host, end)?;
    assert!(current_state_revision(&host) > before, "end playthrough");
    Ok(())
}

/// `RC15-5B-14` (P2): a dead player or an ended playthrough blocks as `life_over` even when the
/// `life_over` flag itself was never set.
#[test]
fn rc15_5b_14_blocker_reports_life_over_for_dead_or_ended_players() -> TestRes {
    for ended in [true, false] {
        let mut host = y200(false)?;
        let pid = player(&host)?;
        if ended {
            host.session_mut().playthrough_status = "ended".to_owned();
        } else {
            host.db_mut().set_person_alive(pid, false)?;
        }
        host.session_mut().life_over = false;
        let out = host.step_with_observer(false, "cultivate", None);
        let kind = out.blocker.map(|b| b.kind);
        assert_eq!(kind.as_deref(), Some("life_over"), "ended={ended}");
    }
    Ok(())
}

/// `RC15-5B-18` (P2): only `schema_version == 1` decodes, and the header year must match the
/// authenticated payload.
#[test]
fn rc15_5b_18_save_header_schema_and_year_are_validated() -> TestRes {
    let archive = |schema_version, year| -> TestRes<Vec<u8>> {
        let meta = SaveMeta {
            schema_version,
            year,
            season: 2,
            seed: "42".to_owned(),
            label: "w15".to_owned(),
        };
        let payload = json!({
            "year": 1207, "season": 2, "seed": "42", "rng_state": "42", "def_strings": [],
            "frontend": FrontendBlock::default()
        });
        let raw = rmp_serde::encode::to_vec_named(&payload)?;
        Ok(encode_ttd2_raw(&meta, &raw)?)
    };
    assert_eq!(decode_ttd2(&archive(1, 1207)?)?.0.year, 1207);
    for (schema, year) in [(0, 1207), (2, 1207), (999, 1207), (1, 1206), (1, 0)] {
        let decoded = decode_ttd2(&archive(schema, year)?);
        assert!(decoded.is_err(), "schema {schema}, year {year}");
    }
    Ok(())
}

/// `RC15-5B-21` (P2): switching between named presets keeps an active `bypass_caps`.
#[test]
fn rc15_5b_21_bypass_caps_survives_a_named_preset_switch() -> TestRes {
    let mut host = y200(true)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    let rules = |h: &SimHost, key: &str| {
        let r = h.db().world.w_storyteller_rules.as_ref();
        r.and_then(|r| r.get(key)).cloned()
    };
    let set =
        |text: &str| json!({"kind": "god_mode_op", "op": "set_storyteller_rules", "text": text});
    ok(&mut host, set("peaceful_dao"))?;
    assert_ne!(rules(&host, "bypass_caps"), Some(json!(true)));
    ok(&mut host, set("dial:bypass_caps=true"))?;
    ok(&mut host, set("turbulent_jianghu"))?;
    assert_eq!(rules(&host, "preset"), Some(json!("turbulent_jianghu")));
    assert_eq!(rules(&host, "bypass_caps"), Some(json!(true)));
    ok(&mut host, set("dial:bypass_caps=false"))?;
    ok(&mut host, set("peaceful_dao"))?;
    assert_ne!(rules(&host, "bypass_caps"), Some(json!(true)));
    Ok(())
}

/// `RC15-5B-27` (P3): a mortal sandbox start is latched at once, and a possessed wanderer without a
/// home gets their current place as home.
#[test]
fn rc15_5b_27_sandbox_start_is_latched_and_possession_falls_back_to_a_home() -> TestRes {
    let mut host = SimHost::new(9);
    host.attach_game_data(shared_gd()?);
    ok(&mut host, new_game(1527, false, "sandbox"))?;
    assert_eq!(observer_flag(&host, "sandbox_latched"), Some(json!(true)));
    let mode = observer_flag(&host, "session_mode");
    assert_eq!(mode, Some(json!("POSSESSED_SANDBOX")));
    // RC24-017 / RC-W1E-06: mortal NewGame seeds Turn-1 Birth Destiny Perk; living detach waits until claimed.
    refused(&mut host, detach(), "perk_waiting")?;
    let perk_id = host
        .session()
        .pending_perk_offer
        .first()
        .and_then(|o| o.get("options")?.as_array()?.first()?.as_str())
        .ok_or("missing Turn-1 birth perk offer")?
        .to_owned();
    ok(&mut host, json!({"kind": "commit_perk", "perk_id": perk_id}))?;
    ok(&mut host, detach())?;
    let pid = npcs(&host, 1)[0];
    person(&mut host, pid)?.home_id = None;
    ok(&mut host, possess(pid))?;
    let p = look(&host, pid)?;
    assert!(p.home_id.is_some() && p.home_id == p.location_id);
    Ok(())
}

fn give(host: &mut SimHost, owner: PersonId, mut fields: Value) -> TestRes<ItemId> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    fields["id"] = json!(iid.to_string());
    fields["owner_id"] = json!(owner.to_string());
    fields["qty"] = json!(1.0);
    let item: ItemRecord = serde_json::from_value(fields)?;
    host.db_mut().upsert_item(iid, item);
    Ok(iid)
}

/// `RC15-5B-36` (P3): a lost item cannot be transferred, and an NPC-forbidden named item is found
/// through its legacy `template` field too.
#[test]
fn rc15_5b_36_transfer_artifact_refuses_lost_and_npc_forbidden_items() -> TestRes {
    let mut host = y200(true)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    let [from, to] = npcs(&host, 2)[..] else {
        return Err("two people".into());
    };
    let gd = shared_gd()?;
    let mut named = gd.named_items.iter();
    let forbidden = named.find(|(_, _, n)| n.npc_allowed == Some(false));
    let key = forbidden.ok_or("an NPC-forbidden named item")?.1.to_owned();
    let send = |iid: ItemId| {
        god(
            "transfer_artifact",
            to,
            json!({"secondary_id": iid.to_string()}),
        )
    };
    let lost = give(&mut host, from, json!({"kind": "artifact", "lost": true}))?;
    refused(&mut host, send(lost), "item_lost")?;
    let bad = give(
        &mut host,
        from,
        json!({"kind": "artifact", "template": key}),
    )?;
    refused(&mut host, send(bad), "npc_item_forbidden")?;
    let good = give(&mut host, from, json!({"kind": "artifact", "tier": 1}))?;
    ok(&mut host, send(good))?;
    let owner = host.db().items.get(good).and_then(|i| i.owner_id.clone());
    assert_eq!(owner, Some(to.to_string()));
    Ok(())
}

/// `RC15-5B-37` + `-40`: a slot save writes "no event" as the v1 `{}`, and carries the fight
/// counter, so a forced duel after loading never reuses an earlier replay id or seed.
#[test]
fn rc15_5b_37_40_slot_save_keeps_event_shape_and_the_fight_counter() -> TestRes {
    let mut host = y200(true)?;
    ok(&mut host, simple("enable_sandbox_mode"))?;
    let ids = npcs(&host, 2);
    let duel = god(
        "force_duel",
        ids[0],
        json!({"secondary_id": ids[1].to_string()}),
    );
    ok(&mut host, duel.clone())?;
    ok(&mut host, duel.clone())?;
    let seq = host.session().next_fight_seq;
    assert!(seq >= 2, "{seq}");
    host.session_mut().pending_event = Value::Null;
    let b64 = save_slot(&mut host, "w15_slot")?;
    let (_, saved) = decode_world_ttd2(&decode_base64(&b64)?)?;
    assert_eq!(saved.session.pending_event, json!({}));
    assert_eq!(saved.session.next_fight_seq, seq);
    let mut host = load(&b64)?;
    ok(&mut host, duel)?;
    let replays = observer_flag(&host, "replay_descriptors").ok_or("replays")?;
    let rows = replays.as_array().ok_or("replay rows")?.iter();
    let ids: Vec<&str> = rows.filter_map(|r| r["replay_id"].as_str()).collect();
    assert_eq!(ids.len(), 3);
    let unique: BTreeSet<&str> = ids.into_iter().collect();
    assert_eq!(unique.len(), 3, "a replay id was reused after loading");
    Ok(())
}

/// v1 `possess_detach_roundtrip`: the NPC watchlist holds 32 entries, a 33rd is refused, watching a
/// listed person again is fine, and unwatching frees a slot; the flags survive a save.
#[test]
fn w15_5b_watchlist_cap_is_32_and_frees_a_slot_on_unwatch() -> TestRes {
    let mut host = y200(true)?;
    for pid in npcs(&host, usize::MAX) {
        person(&mut host, pid)?.observer_watched = None;
    }
    let ids = npcs(&host, 33);
    let watch = |pid: PersonId, on: bool| {
        let id = pid.to_string();
        json!({"kind": "observer_watch", "watch_kind": "person", "target_id": id, "watched": on})
    };
    for &pid in &ids[..32] {
        ok(&mut host, watch(pid, true))?;
    }
    refused(&mut host, watch(ids[32], true), "watchlist_full")?;
    ok(&mut host, watch(ids[0], true))?;
    ok(&mut host, watch(ids[0], false))?;
    ok(&mut host, watch(ids[32], true))?;
    let host = load(&save_slot(&mut host, "w15_watch")?)?;
    let people = host.db().people.iter();
    let flagged = people.filter(|(_, p)| p.observer_watched == Some(true));
    assert_eq!(flagged.count(), 32);
    Ok(())
}

/// Dying mid-sealing refunds the reserved ink into the held estate and frees the reserved
/// materials; the job used to be dropped before the world settlement could refund it.
#[test]
fn w15_5b_death_mid_sealing_refunds_ink_and_releases_materials() -> TestRes {
    let run = |ink: i64| -> TestRes<(f64, Option<bool>)> {
        let mut host = y200(false)?;
        host.session_mut().playthrough_mode = "continue".to_owned();
        let pid = player(&host)?;
        let mat = give(
            &mut host,
            pid,
            json!({"kind": "material", "reserved": true}),
        )?;
        person(&mut host, pid)?.sealing_job = Some(json!({
            "tier": 1, "sealed_art_id": "sword_slash", "seasons_remaining": 9,
            "reserved_ink": ink, "reserved_items": [mat.to_string()]
        }));
        die_of_old_age(&mut host)?;
        assert!(look(&host, pid)?.sealing_job.is_none());
        let reserved = host.db().items.get(mat).and_then(|i| i.reserved);
        Ok((host.db().ledger.balance(&Holder::Player), reserved))
    };
    let (base, _) = run(0)?;
    let (refunded, reserved) = run(275)?;
    assert_eq!(reserved, Some(false), "material left reserved");
    assert!((refunded - base - 275.0).abs() < 1e-6, "{base} {refunded}");
    Ok(())
}

/// v1 `succession_and_save_roundtrip`: a failed Continue tribulation costs 30% of the swarm before
/// the succession window opens, so the heir inherits the reduced colony.
#[test]
fn w15_5b_failed_continue_tribulation_costs_the_swarm_first() -> TestRes {
    let mut host = y200(false)?;
    host.session_mut().playthrough_mode = "continue".to_owned();
    let pid = player(&host)?;
    person(&mut host, pid)?.insect_colonies = Some(json!([{
        "id": "col_1", "species": "thiet_khai", "species_id": "thiet_khai", "tier": 4,
        "count": 100, "mode": "maintain", "deploy_count": 100, "dormant_seasons": 0
    }]));
    die_in_tribulation(&mut host)?;
    assert_eq!(host.session().playthrough_status, "succession");
    let colonies = look(&host, pid)?.insect_colonies.clone();
    assert_eq!(colonies.unwrap_or_default()[0]["count"], json!(70));
    Ok(())
}
