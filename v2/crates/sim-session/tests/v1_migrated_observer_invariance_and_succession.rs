//! `M19` — v1 GdUnit contracts ported to v2 (observer non-perturbation, sandbox isolation,
//! possession, succession escrow, companions, save/load hardening).
//!
//! Source suites (9): `unit/meta/{observer_readonly_isolation,sandbox_isolation}`,
//! `integration/session/{observer_speed_invariance,observer_lifecycle,possess_detach_roundtrip,
//! save_load_hardening}`, `unit/session/{possess_validation,succession_escrow_and_legacy}`,
//! `integration/beasts/succession_and_save_roundtrip`.

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, SettingsPatch, ViewReq, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::{SimHost, decode_base64};
use sim_state::{Holder, parse_prefixed_id};
use sim_world::builder::{SeedPerson, WorldBootstrapSpec, bootstrap_world, seed_person};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

const START_YEAR: i32 = 1200;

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

/// Seeded small world with the full `GameData` and enough people to exercise deaths and pruning.
/// One save/load round trip first, so load-time normalisation is part of the baseline.
fn world(seed: u64, spawn_player: bool) -> TestRes<SimHost> {
    let spec = WorldBootstrapSpec {
        seed,
        start_year: START_YEAR,
        npcs_per_sect: 24,
        loose_npcs: 24,
        spawn_player,
        ..WorldBootstrapSpec::default()
    };
    let (db, rng) = bootstrap_world(&spec)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    host.install_world_state(START_YEAR, 0, seed, rng.state(), db, !spawn_player);
    if spawn_player {
        host.session_mut().playthrough_mode = "one_life".to_owned();
        host.session_mut().playthrough_status = "active".to_owned();
    }
    reload(&mut host)
}

fn send(host: &mut SimHost, req: &WireRequest) -> TestRes<Reply> {
    let bytes = host.post(&serde_json::to_vec(req)?);
    Ok(serde_json::from_slice(&bytes)?)
}

fn post(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let locale = Some("en".to_owned());
    send(host, &WireRequest::Command { command, locale })
}

fn pass(host: &mut SimHost) -> TestRes<Reply> {
    let observer_only = true;
    post_ok(host, Command::PassSeason { observer_only })
}

fn post_ok(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    match post(host, command)? {
        Reply::Error { error } => Err(format!("{}: {}", error.code, error.message).into()),
        r => Ok(r),
    }
}

/// Posts a command that must be refused with `code` and must leave the whole state untouched.
fn refused(host: &mut SimHost, command: Command, code: &str) -> TestRes {
    let before = (host.rng_state(), full_state(host)?);
    match post(host, command.clone())? {
        Reply::Error { error } => assert_eq!(error.code, code, "{command:?}: {}", error.message),
        r => return Err(format!("{command:?} must be refused with {code}, got {r:?}").into()),
    }
    assert_eq!(host.rng_state(), before.0, "{code}: rng changed");
    assert!(full_state(host)? == before.1, "{code}: state changed");
    Ok(())
}

fn full_state(host: &SimHost) -> TestRes<String> {
    Ok(serde_json::to_string(&(host.db(), host.session()))?)
}

/// Serialises to `TTD2` and loads the bytes into a brand-new host.
fn reload(host: &mut SimHost) -> TestRes<SimHost> {
    let b64 = save_b64(host)?;
    let mut fresh = SimHost::new(1);
    fresh.attach_game_data(shared_gd()?);
    post_ok(&mut fresh, Command::LoadTtd2 { base64_bytes: b64 })?;
    Ok(fresh)
}

fn save_b64(host: &mut SimHost) -> TestRes<String> {
    match post_ok(host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => Ok(ttd2_base64),
        r => Err(format!("expected SaveSnapshot, got {r:?}").into()),
    }
}

/// v1 `WorldTicker.sim_projection_hash` port: the whole `WorldDb` plus clock and RNG, without
/// `w_observer_state` and `observer_watched`. Dead people in `watched`
/// (their ratings, events naming them) may be kept longer by the watchlist, as v1 also allows.
fn projection(host: &SimHost, watched: &BTreeSet<String>) -> TestRes<Value> {
    let mut v = serde_json::to_value(host.db())?;
    if let Some(w) = v.get_mut("world").and_then(Value::as_object_mut) {
        w.remove("w_observer_state");
    }
    let mut dead = BTreeSet::new();
    for_each_record(&mut v["people"], &mut |rec| {
        rec.remove("observer_watched");
        let id = rec["id"].as_str().unwrap_or("").to_owned();
        if watched.contains(&id) && rec.get("alive") != Some(&json!(true)) {
            rec.retain(|k, _| matches!(k.as_str(), "id" | "name" | "gender"));
            dead.insert(id);
        }
    });
    if let Some(ratings) = v.get_mut("ratings").and_then(Value::as_object_mut) {
        ratings.retain(|id, _| !dead.contains(id));
    }
    let mut events = Vec::new();
    for_each_record(&mut v["events"], &mut |rec| {
        let people = rec.get("people").and_then(Value::as_array).cloned();
        let names = |set: &BTreeSet<String>| {
            let mut ids = people.iter().flatten().filter_map(Value::as_str);
            ids.any(|s| set.contains(s))
        };
        if !names(&dead) {
            events.push(Value::Object(rec.clone()));
        }
    });
    v["events"] = Value::Array(events);
    v["clock"] = json!([host.year(), host.season(), host.rng_state().to_string()]);
    Ok(v)
}

/// Visits every record of a serialised table (map keyed by id, list, or list of pairs).
fn for_each_record(table: &mut Value, f: &mut dyn FnMut(&mut serde_json::Map<String, Value>)) {
    match table {
        Value::Object(m) if m.contains_key("id") => f(m),
        Value::Object(m) => m.values_mut().for_each(|v| for_each_record(v, f)),
        Value::Array(a) => a.iter_mut().for_each(|v| for_each_record(v, f)),
        _ => {}
    }
}

/// Names the first difference so a failure is readable.
fn first_diff(path: &str, a: &Value, b: &Value) -> Option<String> {
    match (a, b) {
        (Value::Object(x), Value::Object(y)) => x
            .keys()
            .chain(y.keys())
            .find_map(|k| first_diff(&format!("{path}.{k}"), &a[k.as_str()], &b[k.as_str()])),
        (Value::Array(x), Value::Array(y)) if x.len() == y.len() => x
            .iter()
            .zip(y)
            .enumerate()
            .find_map(|(i, (p, q))| first_diff(&format!("{path}[{i}]"), p, q)),
        _ if a == b => None,
        _ => Some(format!("{path}: {a:.200} != {b:.200}")),
    }
}

fn humans(host: &SimHost, n: usize) -> Vec<PersonId> {
    let player = host.db().ledger.player_id();
    let living = host.db().living().iter().copied();
    living
        .filter(|&p| Some(p) != player && look(host, p).is_ok_and(|r| !r.is_beast))
        .take(n)
        .collect()
}

fn person(host: &mut SimHost, pid: PersonId) -> TestRes<&mut PersonRecord> {
    let found = host.db_mut().people.get_mut(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn look(host: &SimHost, pid: PersonId) -> TestRes<&PersonRecord> {
    let found = host.db().people.get(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn cash(host: &SimHost, holder: Holder) -> f64 {
    host.db().ledger.balance(&holder)
}

fn player(host: &SimHost) -> TestRes<PersonId> {
    let pid = host.db().ledger.player_id();
    pid.ok_or_else(|| "no player".into())
}

fn watch_cmd(kind: &str, id: &str, watched: bool) -> Command {
    Command::ObserverWatch {
        watch_kind: kind.to_owned(),
        target_id: id.to_owned(),
        watched,
    }
}

fn possess(pid: impl ToString) -> Command {
    let person_id = pid.to_string();
    Command::PossessNpc { person_id }
}

fn succeed(heir: impl ToString) -> Command {
    let heir_id = Some(heir.to_string());
    Command::SucceedLife { heir_id, inherit_abode: None, reattune_abode: None, priority_item_ids: None, extra_perks: None, rebirth_name: None, rebirth_gender: None, rebirth_birth_mode: None, rebirth_origin_id: None, rebirth_custom_talents: None, rebirth_custom_purities: None, rebirth_custom_variants: None, }
}

const DETACH: Command = Command::SetObserverMode {
    enabled: true,
    detach: true,
};

fn latched(host: &SimHost) -> bool {
    let obs = host.db().world.w_observer_state.as_ref();
    obs.and_then(|o| o.get("sandbox_latched")) == Some(&json!(true))
}

fn achievements(host: &SimHost) -> Vec<Value> {
    let key = "achievements_unlocked";
    let people = host.db().people.iter();
    let own = people.filter_map(|(_, p)| p.extras.get(key).cloned());
    own.chain(host.session().knowledge.get(key).cloned())
        .collect()
}

/// `observer_readonly_isolation`: identical seeds with different watchlists, memorials and pinned
/// replays share one simulation projection past Y1215; an unwatched mutation does not.
#[test]
fn m19_twin_worlds_with_different_watchlists_share_one_projection_past_y1215() -> TestRes {
    let mut plain = world(1215, false)?;
    let mut watching = world(1215, false)?;
    let people = humans(&watching, 32);
    let ids: Vec<String> = people.iter().map(ToString::to_string).collect();
    for id in &ids {
        post_ok(&mut watching, watch_cmd("person", id, true))?;
    }
    let sects = watching.db().sects.iter();
    for sid in sects.map(|(s, _)| s.to_string()).collect::<Vec<_>>() {
        post_ok(&mut watching, watch_cmd("sect", &sid, true))?;
    }
    if let Some(obs) = watching.db_mut().world.w_observer_state.as_mut() {
        let list: Vec<Value> = ids.iter().map(|i| json!({"pid": i, "star": 1})).collect();
        obs.insert("watchlist_npcs".to_owned(), json!(list));
        obs.insert("memorials".to_owned(), json!(list));
        obs.insert("pinned_replays".to_owned(), json!(["fight_1", "fight_2"]));
    }
    let watched: BTreeSet<String> = ids.into_iter().collect();
    let diff = |a: &SimHost, b: &SimHost| -> TestRes<Option<String>> {
        let (a, b) = (projection(a, &watched)?, projection(b, &watched)?);
        Ok(first_diff("db", &a, &b))
    };
    for s in 0..64 {
        let a = plain.step_with_observer(true, "cultivate", None);
        let b = watching.step_with_observer(true, "cultivate", None);
        let [a, b] = [a, b].map(|r| (r.year, r.season, r.rng_state));
        assert_eq!(a, b, "season {s}");
        if s % 8 == 7 {
            assert_eq!(diff(&plain, &watching)?, None, "season {s}");
        }
    }
    assert!(plain.year() > 1215, "past Y1215, got {}", plain.year());
    let survives = |p: &&PersonId| look(&watching, **p).is_ok_and(|r| r.alive);
    let survivors = people.iter().filter(survives).count();
    assert!(survivors < 32, "the run must cover a watched death");
    // Negative control: the smallest change to an UNWATCHED person must be visible.
    let outsider = humans(&watching, usize::MAX)
        .into_iter()
        .find(|p| !watched.contains(&p.to_string()))
        .ok_or("an unwatched survivor")?;
    person(&mut watching, outsider)?.vitality += 1e-9;
    assert!(diff(&plain, &watching)?.is_some(), "negative control");
    Ok(())
}

/// `observer_speed_invariance`: 40 direct seasons and 40 churned ones (speed, pause, settings,
/// views, autosaves, two reloads) share every `sim_hash`; observing never unlocks an achievement.
#[test]
fn m19_speed_pause_autosave_and_reload_are_bit_identical_over_40_seasons() -> TestRes {
    let mut direct = world(77, false)?;
    let mut churned = world(77, false)?;
    let before = (achievements(&churned), churned.session().karma);
    for s in 0..40_u8 {
        direct.step_with_observer(true, "cultivate", None);
        pass(&mut churned)?;
        let frontend = sim_api::FrontendBlock {
            observer_last_run_speed: ["1x", "3x", "10x", "paused"][usize::from(s) % 4].to_owned(),
            ..sim_api::FrontendBlock::default()
        };
        post_ok(&mut churned, Command::SetFrontendBlock { frontend })?;
        let settings = SettingsPatch {
            audio_master: Some(s),
            ..SettingsPatch::default()
        };
        post_ok(&mut churned, Command::UpdateSettings { settings })?;
        for view in [ViewReq::WorldSummary, ViewReq::HudSummary] {
            let _ = send(&mut churned, &WireRequest::View { view, locale: None })?;
        }
        if s % 4 == 3 {
            let (slot_id, label) = (format!("autosave_{}", s % 3), String::new());
            post_ok(&mut churned, Command::SaveToSlot { slot_id, label })?;
        }
        if s == 13 || s == 30 {
            churned = reload(&mut churned)?;
        }
        assert_eq!(direct.sim_hash(), churned.sim_hash(), "season {s}");
    }
    assert_eq!(direct.rng_state(), churned.rng_state());
    assert_eq!((achievements(&churned), churned.session().karma), before);
    Ok(())
}

/// `sandbox_isolation`: consent is required, refusals leave zero taint, the latch and the cheat
/// flag survive save/load, and no sandbox path writes karma or achievements.
#[test]
fn m19_sandbox_latch_is_irreversible_and_never_feeds_meta_progress() -> TestRes {
    let mut host = world(91, false)?;
    let target = humans(&host, 1)[0];
    refused(&mut host, possess(target), "needs_sandbox_consent")?;
    let grant = Command::GodModeOp {
        op: "grant_stones".to_owned(),
        target_id: Some(target.to_string()),
        secondary_id: None,
        amount: Some(100.0),
        text: None,
        flag: None,
        params: None,
    };
    refused(&mut host, grant.clone(), "needs_sandbox_consent")?;
    assert!(!latched(&host) && !host.session().cheated);

    let meta = (achievements(&host), host.session().karma);
    post_ok(&mut host, Command::EnableSandboxMode)?;
    post_ok(&mut host, grant)?;
    assert!(latched(&host) && host.session().cheated);
    let mut host = reload(&mut host)?;
    assert!(latched(&host) && host.session().cheated, "lost on reload");

    post_ok(&mut host, possess(target))?;
    for _ in 0..4 {
        live_on(&mut host);
    }
    if host.session().life_over {
        post_ok(&mut host, Command::FinalizeSandboxDeath)?;
    } else {
        post_ok(&mut host, DETACH)?;
    }
    let host = reload(&mut host)?;
    assert!(latched(&host) && host.session().cheated, "lost on detach");
    assert_eq!((achievements(&host), host.session().karma), meta);
    Ok(())
}

/// `possess_validation`: dead, beast, compacted, archived, unknown and empty targets and direct
/// host-to-host possession are all refused without touching hash, RNG or state.
#[test]
fn m19_possess_rejects_every_invalid_target_with_zero_taint() -> TestRes {
    let mut host = world(8201, false)?;
    post_ok(&mut host, Command::EnableSandboxMode)?;
    let p = humans(&host, 6);
    host.db_mut().set_person_alive(p[0], false)?;
    person(&mut host, p[1])?.is_beast = true;
    person(&mut host, p[2])?.compacted = Some(true);
    let extras = &mut person(&mut host, p[3])?.extras;
    extras.insert("archived_stub".to_owned(), json!(true));
    refused(&mut host, possess(p[0]), "dead_person")?;
    refused(&mut host, possess(p[1]), "target_is_beast")?;
    refused(&mut host, possess(p[2]), "target_compacted")?;
    refused(&mut host, possess(p[3]), "target_compacted")?;
    refused(&mut host, possess("p999999"), "not_found")?;
    refused(&mut host, possess(""), "invalid_person")?;
    post_ok(&mut host, possess(p[4]))?;
    refused(&mut host, possess(p[5]), "already_embodied")?;
    assert_eq!(player(&host)?, p[4]);

    // An embodied mortal is refused as well, before any sandbox taint.
    let mut mortal = world(8202, true)?;
    let other = humans(&mortal, 1)[0];
    refused(&mut mortal, possess(other), "already_embodied")?;
    assert!(!latched(&mortal) && !mortal.session().cheated);
    Ok(())
}

/// `possess_detach_roundtrip`: possession initialises home, map and transient state; detaching
/// returns the purse, and an unclaimed tribulation reward blocks it but never leaks to a new host.
#[test]
fn m19_possess_lifecycle_and_detach_conserve_money_and_isolate_hosts() -> TestRes {
    let mut host = world(8301, false)?;
    post_ok(&mut host, Command::EnableSandboxMode)?;
    let [a, b] = humans(&host, 2)[..] else {
        return Err("two people".into());
    };
    let loc = look(&host, a)?.location_id.clone().ok_or("place")?;
    person(&mut host, a)?.home_id = None;
    let s = host.session_mut();
    s.season_time_used = 0.75;
    s.pending_event = json!({"id": "stale_ev", "text": "stale"});
    s.pending_tribulation_reward = json!({"choices": [{"reward_id": "x"}]});
    let gap0 = host.db().ledger_gap();
    let purse0 = cash(&host, Holder::Npc(a));

    post_ok(&mut host, possess(a))?;
    assert_eq!(look(&host, a)?.home_id, Some(loc.clone()));
    let known = host.session().knowledge.get("places");
    assert!(known.is_some_and(|k| k.to_string().contains(&format!("\"{loc}\""))));
    let s = host.session();
    assert!(s.pending_event.is_null() && s.pending_tribulation_reward.is_null());
    assert!(s.season_time_used == 0.0 && !s.life_over);
    assert_eq!(s.playthrough_status, "active");
    assert!((cash(&host, Holder::Player) - purse0).abs() < 1.0);

    host.session_mut().pending_tribulation_reward = json!({"choices": [{"reward_id": "a"}]});
    refused(&mut host, DETACH, "tribulation_reward_waiting")?;
    host.session_mut().pending_tribulation_reward = Value::Null;
    let held = cash(&host, Holder::Player);
    post_ok(&mut host, DETACH)?;
    assert_eq!(host.db().ledger.player_id(), None);
    assert!(host.session().player_id.is_empty() && cash(&host, Holder::Player) == 0.0);
    assert!((cash(&host, Holder::Npc(a)) - held).abs() < 1e-9);
    assert_eq!(look(&host, a)?.observer_watched, Some(true));

    host.session_mut().pending_tribulation_reward = json!({"choices": [{"reward_id": "leak"}]});
    post_ok(&mut host, possess(b))?;
    let leaked = &host.session().pending_tribulation_reward;
    assert!(leaked.is_null(), "leaked");
    post_ok(&mut host, DETACH)?;
    assert!((host.db().ledger_gap() - gap0).abs() < 1e-5, "money gap");
    host.db().audit()?;
    Ok(())
}

/// Adds a living disciple of `master` who stands where `master` stands.
fn add_heir(host: &mut SimHost, master: PersonId, name: &str, realm: i64) -> TestRes<PersonId> {
    let spec = SeedPerson {
        name: name.to_owned(),
        age: 22.0,
        born_year: i64::from(START_YEAR) - 22,
        realm_index: realm,
        sect_id: None,
        rank: None,
        location: person(host, master)?.location_id.clone(),
        element: "kim",
        purse: 50.0,
        is_player: false,
        cast_key: None,
    };
    let heir = seed_person(host.db_mut(), &spec).ok_or("seed heir")?;
    let rec = person(host, heir)?;
    rec.master_id = Some(master.to_string());
    rec.home_id = None;
    Ok(heir)
}

/// Gives `owner` one item described by the JSON fields.
fn give(host: &mut SimHost, owner: PersonId, mut fields: Value) -> TestRes<ItemId> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    fields["id"] = json!(iid.to_string());
    fields["owner_id"] = json!(owner.to_string());
    fields["qty"] = json!(1.0);
    let item: ItemRecord = serde_json::from_value(fields)?;
    host.db_mut().upsert_item(iid, item);
    Ok(iid)
}

/// Opens a grade-3 Cave Abode for the player at their home place.
fn open_abode(host: &mut SimHost, pid: PersonId) -> TestRes<PlaceId> {
    let home = person(host, pid)?.home_id.clone().ok_or("home")?;
    person(host, pid)?.abode_grade = Some(3);
    let lid = parse_prefixed_id::<PlaceId>("l", &home).ok_or("place id")?;
    let place = host.db_mut().places.get_mut(lid).ok_or("place")?;
    place.qi = Some(json!({
        "abode": {"owner": pid.to_string(), "grade": 3, "state": "claimed", "dormant": []}
    }));
    Ok(lid)
}

fn abode(host: &SimHost, lid: PlaceId, key: &str) -> Value {
    let place = host.db().places.get(lid);
    let qi = place.and_then(|p| p.qi.as_ref());
    qi.map_or(Value::Null, |q| q["abode"][key].clone())
}

fn mortal(seed: u64, mode: &str) -> TestRes<(SimHost, PersonId)> {
    let mut host = world(seed, true)?;
    host.session_mut().playthrough_mode = mode.to_owned();
    let pid = player(&host)?;
    Ok((host, pid))
}

/// One mortal season with any event dismissed.
fn live_on(host: &mut SimHost) {
    host.step_with_observer(false, "cultivate", None);
    host.session_mut().pending_event = json!(null);
}

/// Ages the player past any lifespan and lets the real season pipeline kill them.
fn die_of_old_age(host: &mut SimHost) -> TestRes {
    let pid = player(host)?;
    person(host, pid)?.age = 5_000.0;
    host.step_with_observer(false, "cultivate", None);
    assert!(host.session().life_over, "old age must end the life");
    assert!(host.db().people.get(pid).is_some_and(|p| !p.alive));
    Ok(())
}

/// `succession_escrow_and_legacy`: a Continue death holds the Cave Abode for the heir, who takes
/// it over one grade lower; One-Life and ending the playthrough ruin it.
#[test]
fn m19_continue_death_escrows_abode_and_one_life_or_ending_ruins_it() -> TestRes {
    let (mut host, dead) = mortal(8401, "continue")?;
    let lid = open_abode(&mut host, dead)?;
    let heir = add_heir(&mut host, dead, "Abode Heir", 0)?;
    die_of_old_age(&mut host)?;
    assert_eq!(host.session().playthrough_status, "succession");
    assert_eq!(abode(&host, lid, "state"), "claimed", "held, not ruined");
    assert_eq!(abode(&host, lid, "grade"), 3);
    refused(&mut host, succeed("p999999"), "ineligible_heir")?;

    let mut host = reload(&mut host)?;
    assert_eq!(host.session().playthrough_status, "succession");
    post_ok(&mut host, succeed(heir))?;
    assert_eq!(player(&host)?, heir);
    assert_eq!(abode(&host, lid, "owner"), heir.to_string());
    assert_eq!(abode(&host, lid, "grade"), 2, "max(1, 3 - 1)");
    let rec = look(&host, heir)?;
    assert_eq!(rec.abode_grade, Some(2));
    assert_eq!(rec.extras.get("abode_reattune_needed"), Some(&json!(true)));

    for mode in ["one_life", "continue"] {
        let (mut host, dead) = mortal(8401, mode)?;
        let lid = open_abode(&mut host, dead)?;
        die_of_old_age(&mut host)?;
        if mode == "continue" {
            refused(&mut host, Command::SucceedLife { heir_id: None, inherit_abode: None, reattune_abode: None, priority_item_ids: None, extra_perks: None, rebirth_name: None, rebirth_gender: None, rebirth_birth_mode: None, rebirth_origin_id: None, rebirth_custom_talents: None, rebirth_custom_purities: None, rebirth_custom_variants: None, }, "no_heir")?;
            let retire_peacefully = false;
            post_ok(&mut host, Command::EndPlaythrough { retire_peacefully })?;
        }
        assert_eq!(abode(&host, lid, "state"), "ruin", "{mode}");
    }
    Ok(())
}

/// `succession_escrow_and_legacy`: heirs pay Karma by realm, the purse is taxed and capped, at most
/// three heirlooms move, bound items and breakthrough pills never do, and no money leaks.
#[test]
fn m19_heir_estate_caps_heirlooms_excludes_bound_and_records_gen2_baseline() -> TestRes {
    let (mut host, dead) = mortal(7001, "continue")?;
    let heir = add_heir(&mut host, dead, "Estate Heir", 0)?;
    let senior = add_heir(&mut host, dead, "Senior Disciple", 2)?;
    let mut named = Vec::new();
    for i in 0..4 {
        let relic = json!({"kind": "artifact", "named": format!("relic_{i}"), "tier": 1});
        named.push(give(&mut host, dead, relic)?);
    }
    let lock = json!({"kind": "artifact", "named": "soul_lock", "tier": 4, "bound": true});
    let bound = give(&mut host, dead, lock)?;
    let pill = json!({"kind": "pill", "tier": 1, "template_id": "truc_co_dan"});
    let pill = give(&mut host, dead, pill)?;
    die_of_old_age(&mut host)?;
    let gap0 = host.db().ledger_gap();
    let purse = cash(&host, Holder::Player);
    let senior_purse = cash(&host, Holder::Npc(senior));
    let heir_purse = cash(&host, Holder::Npc(heir));

    host.session_mut().karma = 0;
    refused(&mut host, succeed(senior), "insufficient_karma")?;
    host.session_mut().karma = 5;
    post_ok(&mut host, succeed(heir))?;
    assert_eq!(host.session().karma, 5, "a Qi Refining heir is free");

    let owner = |iid: ItemId| host.db().items.get(iid).and_then(|i| i.owner_id.clone());
    let heir_s = Some(heir.to_string());
    let moved = named.iter().filter(|&&i| owner(i) == heir_s).count();
    assert_eq!(moved, 3, "heirloom cap");
    assert_ne!(owner(bound), heir_s, "bound item moved");
    assert_ne!(owner(pill), heir_s, "breakthrough pill moved");
    let share = (purse * 0.5).floor().min(200.0);
    let gain = cash(&host, Holder::Player) - heir_purse;
    assert!((gain - share).abs() < 1.0, "{gain} vs {share}");
    let senior_now = cash(&host, Holder::Npc(senior));
    assert!((senior_now - senior_purse).abs() < 1e-9);
    assert!((host.db().ledger_gap() - gap0).abs() < 1e-5, "money leak");

    let s = host.session();
    assert!(s.is_heir_life && !s.life_over);
    assert_eq!(s.continue_generation, 2);
    let base = |k: &str| s.heir_baselines.get(k).cloned();
    assert_eq!(base("heir_id"), Some(json!(heir.to_string())));
    assert_eq!(base("start_realm"), Some(json!(0)));
    let from = s.past_ties.last().map(|t| t["from_id"].clone());
    assert_eq!(from, Some(json!(dead.to_string())));
    host.db().audit()?;
    Ok(())
}

fn add_beast(host: &mut SimHost, owner: PersonId, realm: i64) -> TestRes<PersonId> {
    let bid = add_heir(host, owner, "Crane", realm)?;
    let rec = person(host, bid)?;
    rec.master_id = None;
    rec.is_beast = true;
    rec.owner_id = Some(owner.to_string());
    rec.is_natal = Some(true);
    rec.bond_years = Some(12.0);
    rec.loyalty = Some(95.0);
    person(host, owner)?.beasts.push(json!(bid.to_string()));
    Ok(bid)
}

fn colony(species: &str, tier: i64) -> Value {
    json!({
        "id": format!("col_{species}"), "species": species, "species_id": species, "tier": tier,
        "count": 100, "mode": "maintain", "deploy_count": 100, "dormant_seasons": 0
    })
}

/// `succession_and_save_roundtrip`: companions wait through the succession window and save/load;
/// the heir gets in-reach ones, the rest go wild or dormant. One-Life releases them all.
#[test]
fn m19_companions_are_held_then_transferred_or_released() -> TestRes {
    let (mut host, dead) = mortal(7002, "continue")?;
    let heir = add_heir(&mut host, dead, "Beast Heir", 0)?;
    person(&mut host, dead)?.realm_index = 2;
    let near = add_beast(&mut host, dead, 1)?;
    let far = add_beast(&mut host, dead, 3)?;
    person(&mut host, dead)?.insect_colonies =
        Some(json!([colony("thiet_khai", 2), colony("han_tam", 1)]));
    let skills = json!({"ngu_thu": {"level": 6, "xp": 0.0}});
    person(&mut host, heir)?.skills = Some(serde_json::from_value(skills)?);
    die_of_old_age(&mut host)?;
    let mut host = reload(&mut host)?;
    let owner = |h: &SimHost, b: PersonId| {
        let rec = look(h, b).ok();
        rec.and_then(|r| r.owner_id.clone()).unwrap_or_default()
    };
    for b in [near, far] {
        assert_eq!(owner(&host, b), dead.to_string(), "held for the heir");
    }
    post_ok(&mut host, succeed(heir))?;
    assert_eq!(owner(&host, near), heir.to_string());
    assert_eq!(owner(&host, far), "", "over-realm beast goes wild");
    let nb = look(&host, near)?;
    assert_eq!((nb.loyalty, nb.bond_years), (Some(60.0), Some(0.0)));
    assert_eq!(nb.is_natal, Some(false));
    assert!(look(&host, dead)?.beasts.is_empty());
    let cols = look(&host, heir)?.insect_colonies.clone();
    let cols = cols.unwrap_or_default();
    let of = |species: &str| {
        cols.as_array()
            .and_then(|a| a.iter().find(|c| c["species"] == species))
            .map(|c| (c["mode"].clone(), c["heirloom_locked"].clone()))
    };
    assert_eq!(of("han_tam"), Some((json!("maintain"), json!(false))));
    assert_eq!(of("thiet_khai"), Some((json!("dormant"), json!(true))));

    let (mut one, dead) = mortal(7003, "one_life")?;
    let beast = add_beast(&mut one, dead, 0)?;
    die_of_old_age(&mut one)?;
    assert_eq!(owner(&one, beast), "", "One-Life releases beasts");
    Ok(())
}

/// `save_load_hardening`: malformed saves are refused before any mutation, a 64-bit seed and a
/// negative `int64` RNG state round-trip exactly, and a loaded world never aliases its writer.
#[test]
fn m19_bad_saves_leave_the_live_session_untouched_and_64bit_seeds_roundtrip() -> TestRes {
    let big_seed: u64 = 9_007_199_254_740_993;
    let neg_state = (-4_242_424_242_424_242_421_i64) as u64;
    let mut host = world(big_seed, true)?;
    let db = host.db().clone();
    host.install_world_state(START_YEAR, 2, big_seed, neg_state, db, false);
    let bytes = decode_base64(&save_b64(&mut host)?)?;

    let flip = |at: usize| {
        let mut b = bytes.clone();
        b[at] ^= 0xFF;
        b
    };
    let half = bytes[..bytes.len() / 2].to_vec();
    for bad in [flip(0), flip(4), flip(bytes.len() - 1), half, Vec::new()] {
        let base64_bytes = sim_session::encode_base64(&bad);
        refused(&mut host, Command::LoadTtd2 { base64_bytes }, "load_failed")?;
    }
    let base64_bytes = "!!!not-base64!!!".to_owned();
    refused(&mut host, Command::LoadTtd2 { base64_bytes }, "load_failed")?;
    for bad in ["null", "[]", "{}", "{\"version\": 99}", "{"] {
        let import = Command::ImportGodotJson { json: bad.into() };
        refused(&mut host, import, "import_failed")?;
    }

    let mut twin = reload(&mut host)?;
    assert_eq!((twin.seed(), twin.rng_state()), (big_seed, neg_state));
    assert_eq!(twin.sim_hash(), host.sim_hash());
    host.step_with_observer(false, "cultivate", None);
    twin.step_with_observer(false, "cultivate", None);
    assert_eq!(twin.rng_state(), host.rng_state(), "next draws");
    assert_eq!(twin.sim_hash(), host.sim_hash());

    let copy = reload(&mut host)?;
    let kept = full_state(&copy)?;
    let pid = player(&host)?;
    person(&mut host, pid)?.name = "Mutated".to_owned();
    host.session_mut().karma += 7;
    host.step_with_observer(false, "cultivate", None);
    assert!(full_state(&copy)? == kept, "aliases the writer");
    Ok(())
}

/// `observer_lifecycle`: the player may leave mid-run; the body lives on as an ordinary NPC, keeps
/// its purse, stays in the world for the following seasons and the ledger never leaks.
#[test]
fn m19_mid_run_detach_keeps_the_former_player_alive_in_a_conserved_world() -> TestRes {
    let (mut host, pid) = mortal(7302, "one_life")?;
    for _ in 0..3 {
        live_on(&mut host);
    }
    let gap0 = host.db().ledger_gap();
    let purse = cash(&host, Holder::Player);
    post_ok(&mut host, DETACH)?;
    let rec = look(&host, pid)?;
    assert!(rec.alive && !rec.is_player);
    assert!((cash(&host, Holder::Npc(pid)) - purse).abs() < 1e-9);
    assert_eq!(host.session().playthrough_status, "observer");
    assert_eq!(host.session().playthrough_mode, "one_life");
    for _ in 0..8 {
        pass(&mut host)?;
        assert!((host.db().ledger_gap() - gap0).abs() < 1e-3, "money leak");
        host.db().audit()?;
    }
    assert!(host.db().people.get(pid).is_some(), "former player pruned");
    Ok(())
}
