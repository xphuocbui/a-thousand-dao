//! `M20`: invariants migrated from 14 v1 suites, one or more tests per suite (named in each doc
//! comment). v1 rules with no v2 code to test are listed in the lane report, not faked here.

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{AuctionId, GodotPcg32, IdKey, RegionId, SectId};
use sim_data::{
    DataVal, EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord,
    SectRecord,
};
use sim_rules::cultivation::edges::co_duyen_limit;
use sim_session::SimHost;
use sim_session::views::fight::fight_compile::{CompileGraphs, build_full_sheet};
use sim_session::views::fight::person_to_sim_build_full;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_story::events::gates::{edge_state, mark_template_fired, pacing_allows, spend_co_duyen};
use sim_world::demographics::{DeathRequest, npc_death};

type Res<T = ()> = Result<T, String>;
type Game = (SimHost, Arc<GameData>);

fn gd() -> Res<Arc<GameData>> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn world(seed: u64) -> Res<WorldDb> {
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let made = generate_world(&*gd()?, seed, &opts);
    Ok(made.map_err(|e| e.to_string())?.1)
}

/// Observer worlds of two seeds, generated side by side.
fn worlds(a: u64, b: u64) -> Res<[WorldDb; 2]> {
    gd()?;
    std::thread::scope(|s| {
        let other = s.spawn(|| world(b));
        Ok([world(a)?, other.join().map_err(|_| "worldgen panicked")??])
    })
}

fn npc<'a>(db: &'a WorldDb, id: &str) -> Option<&'a PersonRecord> {
    db.people.get(id.parse().ok()?)
}
fn site<'a>(db: &'a WorldDb, id: &str) -> Option<&'a PlaceRecord> {
    db.places.get(id.parse().ok()?)
}
fn sect<'a>(db: &'a WorldDb, id: &str) -> Option<&'a SectRecord> {
    db.sects.get(id.parse().ok()?)
}

/// Posts one command in its wire form.
fn cmd(host: &mut SimHost, command: Value) -> Res<Reply> {
    let command: Command = rec(command)?;
    let locale = Some("en".to_owned());
    let req = serde_json::to_vec(&WireRequest::Command { command, locale });
    serde_json::from_slice(&host.post(&req.unwrap_or_default())).map_err(|e| e.to_string())
}

/// Clears any waiting event, runs one turn verb and returns its error code (`""` when it ran).
fn turn(host: &mut SimHost, verb: &str, target: &str) -> String {
    host.session_mut().pending_event = Value::Null;
    let to = (!target.is_empty()).then_some(target);
    let go = json!({"kind": "run_turn_verb", "verb": {"kind": verb}, "count": 1, "target_id": to});
    match cmd(host, go) {
        Ok(Reply::SeasonReport { .. }) => String::new(),
        Ok(Reply::Error { error }) => error.code,
        other => format!("{other:?}"),
    }
}
fn mint(h: &mut SimHost, who: &Holder, lt: f64) {
    let _ = (h.db_mut().ledger).mint(who, lt, &MoneyCause::Custom("test".to_owned()));
}
fn clock(h: &SimHost) -> i64 {
    i64::from(h.year()) * 4 + i64::from(h.season())
}
fn lt(h: &SimHost, who: Holder) -> f64 {
    h.db().ledger.balance(&who)
}

fn id<T: IdKey>(n: u32) -> Res<T> {
    T::from_raw(n).ok_or("id 0".to_owned())
}
fn rec<T: serde::de::DeserializeOwned>(raw: Value) -> Res<T> {
    serde_json::from_value(raw).map_err(|e| e.to_string())
}

fn with(mut raw: Value, extra: Value) -> Value {
    if let (Some(o), Value::Object(e)) = (raw.as_object_mut(), extra) {
        o.extend(e);
    }
    raw
}

/// Player `p1` at `l1`, first level of `realm`, with 100,000 stones and tribulations off.
fn base(seed: u64, realm: i64) -> Res<Game> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let r1 = json!({"id": "r1", "name": "Vale", "places": ["l1"]});
    let regions = &mut host.db_mut().regions;
    regions.insert_with_id(id::<RegionId>(1)?, rec(r1)?);
    place(&mut host, 1, json!({"tile": [50, 50]}))?;
    person(&mut host, 1, realm, json!({"is_player": true}))?;
    host.db_mut().ledger.set_player_id_raw(Some(id(1)?));
    host.db_mut().rebuild_indices();
    mint(&mut host, &Holder::Player, 100_000.0);
    let s = host.session_mut();
    s.player_id = "p1".to_owned();
    s.playthrough_mode = "continue".to_owned();
    s.playthrough_status = "active".to_owned();
    s.tribulation_enabled = false;
    Ok((host, g))
}

fn place(host: &mut SimHost, n: u32, extra: Value) -> Res {
    let raw = json!({"id": format!("l{n}"), "name": format!("Place {n}"), "region_id": "r1",
                     "kind": "town", "density": 2.0, "qi": {"land_density": 2.0}});
    host.db_mut().upsert_place(id(n)?, rec(with(raw, extra))?);
    Ok(())
}

fn item(host: &mut SimHost, n: u32, extra: Value) -> Res {
    let raw = json!({"id": format!("i{n}"), "owner_id": "p1", "qty": 1.0});
    host.db_mut().upsert_item(id(n)?, rec(with(raw, extra))?);
    Ok(())
}

fn person(host: &mut SimHost, n: u32, realm: i64, extra: Value) -> Res {
    let lo = sim_rules::cultivation::ladder::band(&*gd()?, realm)[0];
    let raw = json!({
        "id": format!("p{n}"), "name": format!("Person {n}"), "alive": true, "age": 25.0,
        "realm_index": realm, "level": lo, "level_peak": lo, "stage": 0, "vitality": 1.0,
        "location_id": "l1", "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
        "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0,
                      "dao_tam": 60.0, "mi_luc": 50.0}
    });
    host.db_mut().upsert_person(id(n)?, rec(with(raw, extra))?);
    Ok(())
}

fn edit(host: &mut SimHost, f: impl FnOnce(&mut PersonRecord)) {
    if let Some(p) = id(1).ok().and_then(|p| host.db_mut().people.get_mut(p)) {
        f(p);
    }
}
fn get(db: &WorldDb, n: u32) -> Res<&PersonRecord> {
    db.people.get(id(n)?).ok_or(format!("p{n} missing"))
}

/// A fresh host holding `host`'s save.
fn reloaded(host: &mut SimHost) -> Res<SimHost> {
    let save = json!({"kind": "save_to_slot", "slot_id": "slot_1", "label": ""});
    let Reply::SaveSnapshot { ttd2_base64, .. } = cmd(host, save)? else {
        return Err("save failed".to_owned());
    };
    let mut next = SimHost::new(1);
    next.attach_game_data(gd()?);
    match cmd(
        &mut next,
        json!({"kind": "load_ttd2", "base64_bytes": ttd2_base64}),
    )? {
        Reply::Error { error } => Err(error.code),
        _ => Ok(next),
    }
}

/// `unit/session/time_and_turn_hardening`: Cap #8 cultivates on the road at `rate_mult`, over what is left of the season only.
#[test]
fn time_turn_cap8_travel_gain_is_prorated_and_never_doubles() -> Res {
    let gain = |verb: &str, caps: Value, used: f64| -> Res<f64> {
        let (mut host, _) = base(8, 1)?;
        place(&mut host, 2, json!({"tile": [120, 50]}))?;
        edit(&mut host, |p| {
            p.capabilities = Some(caps);
            p.season_time_used = Some(used);
        });
        let before = get(host.db(), 1)?.tu_vi;
        let to = if verb == "travel" { "l2" } else { "" };
        assert_eq!(turn(&mut host, verb, to), "");
        Ok(get(host.db(), 1)?.tu_vi - before)
    };
    let full = gain("cultivate", json!([]), 0.0)?;
    assert!(full > 0.0);
    assert_eq!(gain("travel", json!([]), 0.0)?, 0.0, "no Cap #8");
    let left = gain("cultivate", json!([]), 0.6)?;
    assert!((left - full * 0.4).abs() < 1e-6 * full, "{left} of {full}");
    assert_eq!(gain("cultivate", json!([]), 1.0)?, 0.0);
    let road = gain("travel", json!([8]), 0.0)?;
    assert!(road > 0.0 && road <= full * 0.5 + 1e-6, "{road} of {full}");
    let (mut host, _) = base(8, 1)?;
    edit(&mut host, |p| p.season_time_used = Some(0.5));
    assert_eq!(turn(&mut host, "travel", "l1"), "season_spent");
    Ok(())
}

/// Step 17: the old-age check reads a sheet built after the season's own changes.
#[test]
fn time_turn_old_age_uses_the_fresh_lifespan() -> Res {
    let dies = |age: f64| -> Res<bool> {
        let (mut host, _) = base(17, 0)?;
        edit(&mut host, |p| p.age = age);
        turn(&mut host, "cultivate", "");
        Ok(!get(host.db(), 1)?.alive)
    };
    let (host, g) = base(17, 0)?;
    let me = get(host.db(), 1)?;
    let sheet = build_full_sheet(me, host.db(), &g, CompileGraphs::default());
    let max = sim_rules::character::rules::lifespan_max(me, &g, &sheet).total;
    assert!(!dies(max - 5.0)?, "still inside the lifespan");
    assert!(dies(max + 0.5)?, "past the lifespan");
    Ok(())
}

/// `integration/session/plant_plan_and_retreat_until_ripe`: A refused retreat spends no season; an accepted one stops when the herb is ripe, unharvested.
#[test]
fn retreat_until_ripe_refuses_for_free_and_never_harvests() -> Res {
    let (mut host, g) = base(12, 1)?;
    let herb = g.items_herbs.herbs.get_by_key("ngung_khi_thao");
    let mature = herb.ok_or("herb")?.mature_years;
    let start = (clock(&host), lt(&host, Holder::Player));
    let refused = ["", "no_such"].map(|r| turn(&mut host, "retreat_until_ripe", r));
    assert_eq!(refused, ["unknown_recipe"; 2]);
    assert_eq!((clock(&host), lt(&host, Holder::Player)), start);
    let herb = json!({"kind": "herb", "plot": 0, "template_id": "ngung_khi_thao", "age": 0.0,
                      "location_id": "l1"});
    item(&mut host, 10, herb)?;
    let mut sleep = || turn(&mut host, "retreat_until_ripe", "ngung_khi_thao");
    assert_eq!([sleep(), sleep()], ["", "already_ripe"]);
    let slept = clock(&host) - start.0;
    assert!((1..=20).contains(&slept), "slept {slept} seasons");
    let plant = host.db().items.get(id(10)?).ok_or("herb gone")?;
    assert!(plant.age.unwrap_or(0.0) >= mature, "woken when ripe");
    assert!(plant.plot.is_some(), "zero auto-harvest");
    Ok(())
}

fn cast_facts(db: &WorldDb) -> Vec<Value> {
    let cast = db.people.iter().filter(|(_, p)| p.cast_key.is_some());
    let facts = |p: &PersonRecord| {
        let root = p.linh_can.as_ref();
        json!({"id": p.id, "key": p.cast_key, "name": p.name, "realm": p.realm_index,
               "born": p.born_year, "at": [p.birthplace, p.location_id], "alive": p.alive,
               "ties": [p.master_id, p.sect_id],
               "root": root.map(|r| [&r["elements"], &r["variants"]])})
    };
    cast.map(|(_, p)| facts(p)).collect()
}

/// Formula A: largest-remainder split of `n` people over the realm weights.
fn realm_targets(n: usize, weights: &[f64]) -> Vec<usize> {
    let sum: f64 = weights.iter().sum();
    let exact: Vec<f64> = weights.iter().map(|w| n as f64 * w / sum).collect();
    let mut out: Vec<usize> = exact.iter().map(|x| x.floor() as usize).collect();
    let mut order: Vec<usize> = (0..weights.len()).collect();
    order.sort_by(|&a, &b| exact[b].fract().total_cmp(&exact[a].fract()));
    let short = n - out.iter().sum::<usize>();
    for &r in order.iter().take(short) {
        out[r] += 1;
    }
    out
}

/// `unit/world/world_builder`.
#[test]
fn world_structure_sects_routes_headcounts_and_relics() -> Res {
    let g = gd()?;
    let [db, other] = worlds(4242, 9001)?;
    let status = |s: &str| {
        let rows = db.sects.iter();
        rows.filter(|(_, x)| x.status.as_deref() == Some(s)).count()
    };
    assert_eq!((status("active"), status("fallen")), (50, 11));
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let head = npc(&db, s.leader_id.as_deref().unwrap_or("")).ok_or("no head")?;
        assert!(head.alive, "{}", s.key);
        assert_eq!(head.sect_rank.as_deref(), Some("tong_chu"), "{}", s.key);
        let hq = site(&db, s.hq_place_id.as_deref().unwrap_or("")).ok_or("no hq")?;
        assert_eq!(hq.sect_id, Some(sid.to_string()), "{}", s.key);
    }
    let thien_xu = db.sects.iter().find(|(_, s)| s.key == "thien_xu");
    let (tx, row) = thien_xu.ok_or("thien_xu")?;
    assert_eq!(db.ledger.balance(&Holder::Sect(tx)), 140_000.0);
    assert_eq!(row.alignment.as_deref(), Some("trung"));

    for (_, p) in db.places.iter() {
        for l in &p.links {
            let back = &site(&db, &l.to).ok_or("dangling link")?.links;
            let ways = back.iter().filter(|b| b.to == p.id).count();
            assert_eq!(ways, 1, "{} -> {}", p.id, l.to);
            assert!(l.seasons > 0.0);
        }
    }

    let v1 = realm_targets(5_000, &[3936.0, 844.0, 191.0, 27.0, 3.0]);
    assert_eq!(v1, [3935, 844, 191, 27, 3], "Formula A at 5,000");
    let rows = g.world_generation.realm_distribution.iter();
    let weights: Vec<f64> = rows.filter_map(|r| r.get("weight")?.as_f64()).collect();
    let heads = |db: &WorldDb, cast_only: bool| {
        let mut by = vec![0_usize; 5];
        for (_, p) in db.people.iter().filter(|(_, p)| p.alive && !p.is_beast) {
            if !cast_only || p.cast_key.is_some() {
                by[p.realm_index.clamp(0, 4) as usize] += 1;
            }
        }
        by
    };
    let (all, cast) = (heads(&db, false), heads(&db, true));
    let targets = realm_targets(5_000, &weights);
    // RC16-5B-20: v2 fills living humans (excluding 44 authored beasts) to TARGET_LIVING_COUNT
    // (5,050), distributing the +50 buffer above v1's 5,000 exact T_r across realms 0 and 1.
    let want: Vec<usize> = (0..5).map(|r| targets[r].max(cast[r])).collect();
    assert_eq!(all[2..], want[2..], "Formula B: the high realms are exact");
    assert_eq!(all.iter().sum::<usize>(), 5_050, "living humans == 5,050");
    let over = |r: usize| all[r].checked_sub(want[r]).unwrap_or(usize::MAX);
    assert!(
        over(0) + over(1) == 50 && over(1) <= 15,
        "{all:?} vs {want:?}"
    );
    assert_eq!(all, heads(&other, false), "the same in every world");

    // Every canonical relic exists exactly once: held by a living holder or lost at a real place.
    for (_, _, leg) in g.world_history.legendary_items.iter() {
        let mut named = g.named_items.iter();
        let tpl = named.find(|(_, _, n)| n.legendary_key == leg.key);
        let tpl = tpl.map_or(leg.key.as_str(), |(_, k, _)| k);
        let same = |it: &ItemRecord| it.named.as_deref() == Some(tpl);
        let found: Vec<_> = db.items.iter().filter(|(_, it)| same(it)).collect();
        assert_eq!(found.len(), 1, "{} ({tpl})", leg.key);
        let owner = found[0].1.owner_id.as_deref().unwrap_or("");
        let held = npc(&db, owner).is_some_and(|h| h.alive);
        assert!(held || site(&db, owner).is_some(), "{}: '{owner}'", leg.key);
    }
    Ok(())
}

/// `unit/world/world_generator_history`.
#[test]
fn world_history_and_hidden_slots_are_consistent() -> Res {
    let g = gd()?;
    let [db, other] = worlds(4242, 9001)?;
    let real = |e: &EventRecord| Some(e.data.as_ref()?["authored"] == json!(true));
    let authored = db.events.iter().filter(|(_, e)| real(e) == Some(true));
    let authored: Vec<_> = authored.collect();
    assert_eq!(authored.len(), g.world_history.events.len());
    let mut last = i64::MIN;
    let mut broke: BTreeMap<&str, i64> = BTreeMap::new();
    for (id, e) in &authored {
        assert!(e.year >= last, "{id} is out of order");
        assert!(e.year <= i64::from(WORLD_START_YEAR));
        last = e.year;
        for who in e.people.iter().filter_map(Value::as_str) {
            let known = npc(&db, who).is_some() || sect(&db, who).is_some();
            assert!(known, "{id} names '{who}'");
        }
        for at in e.places.iter().filter_map(Value::as_str) {
            assert!(site(&db, at).is_some(), "{id} happened at '{at}'");
        }
        if e.event_type.as_deref() == Some("breakthrough")
            && let Some(who) = e.people.first().and_then(Value::as_str)
        {
            let n = broke.entry(who).or_insert(0);
            *n += 1;
            let peak = npc(&db, who).map_or(0, |p| p.realm_index);
            assert!(*n <= peak, "{who}: more breakthroughs than realms");
        }
    }

    let ledger = |db: &WorldDb, slot: &str| {
        let meta = db.world.w_meta.as_ref().and_then(|m| m.get("ledger"));
        meta.and_then(|l| l.get(slot)).cloned()
    };
    let mut moved = 0;
    for (_, _, s) in g.world_history.hidden_slots.iter() {
        let roll = ledger(&db, &s.slot).ok_or(format!("{} was not rolled", s.slot))?;
        let pl = site(&db, roll["place_id"].as_str().unwrap_or("")).ok_or("slot place")?;
        assert_eq!(pl.hidden, Some(true), "{}", s.slot);
        assert_eq!(pl.tile, Some(roll["tile"].clone()), "{}", s.slot);
        let mut spots = s.candidates.iter();
        assert!(spots.any(|c| json!(c) == roll["tile"]), "{}", s.slot);
        let there = ledger(&other, &s.slot).unwrap_or_default();
        moved += usize::from(there["tile"] != roll["tile"]);
    }
    assert!(moved > 0, "another seed moves some hidden places");
    Ok(())
}

/// `unit/world/cast_builds`.
#[test]
fn fixed_cast_is_complete_and_the_same_in_every_game() -> Res {
    let g = gd()?;
    let [db, other] = worlds(4242, 9001)?;
    assert_eq!(cast_facts(&db), cast_facts(&other), "the cast is fixed");
    let by_key = |k: &str| {
        let mut rows = db.people.iter();
        rows.find(|(_, p)| p.cast_key.as_deref() == Some(k))
            .ok_or(format!("{k} missing"))
    };
    let mut living = 0;
    for (_, key, def) in g.world_history.people.iter() {
        let (_, p) = by_key(key)?;
        assert_eq!(p.alive, def.alive, "{key}");
        if !p.alive {
            continue;
        }
        living += 1;
        assert_eq!(p.born_year, Some(i64::from(def.born)), "{key}");
        let realm = g.realms.iter().nth(p.realm_index as usize).map(|r| r.1);
        assert_eq!(realm, Some(&*def.realm), "{key}");
        assert!(p.thien_phu.is_some() && p.linh_can.is_some(), "{key}");
        assert!(p.birthplace.is_some(), "{key} has a birthplace");
    }
    assert_eq!(living, 1_851, "v1's own suite pins 1,851 living cast");
    let masters = "tham_chieu_anh:tu_nhat_minh van_thanh_le:thai_le_tuyet \
        do_thanh_tieu:bo_hanh_lam tong_hong_tu:nghe_hong_dau ve_tinh_han:tu_nhat_minh \
        du_chuc_nhi:phan_co_dang";
    for pair in masters.split(' ') {
        let (pupil, master) = pair.split_once(':').ok_or("pair")?;
        let want = by_key(master)?.0.to_string();
        assert_eq!(by_key(pupil)?.1.master_id, Some(want), "{pupil}");
    }
    Ok(())
}

/// `unit/world/world_gen_admission` AC-WG-44/46: random members sit on real rosters, and one seed always makes one world.
#[test]
fn ordinary_people_are_settled_enrolled_and_deterministic() -> Res {
    let [db, again] = worlds(77, 77)?;
    let (mut ordinary, mut members) = (0, 0);
    for (id, p) in db.people.iter() {
        if !p.alive || p.is_beast || p.cast_key.is_some() {
            continue;
        }
        ordinary += 1;
        let home = site(&db, p.location_id.as_deref().unwrap_or(""));
        assert!(home.is_some(), "{id} is nowhere");
        if let Some(s) = p.parsed_sect_id().and_then(|s| db.sects.get(s)) {
            members += 1;
            assert_eq!(s.status.as_deref(), Some("active"), "{id}");
        }
    }
    assert!(ordinary > 3_000 && members > 0, "{ordinary} / {members}");
    for (sid, s) in db.sects.iter() {
        let unique: BTreeSet<&String> = s.members.iter().collect();
        assert_eq!(unique.len(), s.members.len(), "{sid} lists a member twice");
        for m in &s.members {
            let of = npc(&db, m).and_then(PersonRecord::parsed_sect_id);
            assert_eq!(of, Some(sid), "{sid}: {m}");
        }
    }
    let all = |d: &WorldDb| -> Vec<Value> { d.people.iter().map(|(_, p)| json!(p)).collect() };
    assert!(all(&db) == all(&again), "the same seed is the same world");
    Ok(())
}

/// `integration/world/progression_edges_npc_fate`: An authored fate decides the breakthrough: it is recorded as authored and draws no fate roll.
#[test]
fn authored_fates_decide_without_a_roll() -> Res {
    let fate = |fates: Value| -> Res<Option<Value>> {
        let (mut host, g) = base(61, 0)?;
        let hi = sim_rules::cultivation::ladder::band(&g, 1)[1];
        let top = json!({"stage": 9, "level": hi, "level_peak": hi, "extras": {"fates": fates}});
        person(&mut host, 2, 1, top)?;
        turn(&mut host, "cultivate", "");
        let p = get(host.db(), 2)?;
        Ok((p.realm_index == 1).then(|| json!(p.bt_fate)))
    };
    let cases = json!([[{"1": "wont"}, false], [{"1": "WON'T"}, false], [{"1": false}, false],
                       [[null, false], false], [{"1": "will"}, true], [[null, true], true]]);
    for case in cases.as_array().ok_or("cases")? {
        let (raw, ok) = (&case[0], case[1] == json!(true));
        match fate(raw.clone())? {
            Some(f) => assert_eq!(f, json!({"realm": 1, "ok": ok, "authored": true}), "{raw}"),
            None => assert!(ok, "{raw}: a refused fate never advances"),
        }
    }
    for raw in [json!({"2": "will"}), json!({"1": null}), json!("will")] {
        let rolled = fate(raw.clone())?.unwrap_or_default();
        assert!(rolled.get("authored").is_none(), "{raw}: {rolled}");
    }
    Ok(())
}

/// `unit/cultivation/progression_edges_co_duyen`: Lucky encounters: a decline keeps the allowance but starts the cooldown; a grant spends one.
#[test]
fn co_duyen_is_charged_at_grant_time_only() -> Res {
    let (mut host, g) = base(71, 1)?;
    edit(&mut host, |p| p.has_edge = Some(true));
    let limit = co_duyen_limit(&g, 1);
    assert!(limit > 0);
    assert_eq!((co_duyen_limit(&g, 4), co_duyen_limit(&g, -1)), (0, 0));
    let lib = sim_story::events::convert::populate_template_library(&g);
    let mut rows = lib.pulse_events.iter().map(|(_, t)| t);
    let tpl = rows.find(|t| t.id == "co_duyen_di_dan").ok_or("template")?;
    let left = |h: &SimHost| edge_state(h.db(), npc(h.db(), "p1")).co_duyen_left;
    assert!(pacing_allows(host.db(), tpl, "p1", 100));
    mark_template_fired(host.db_mut(), tpl, "p1", 100);
    assert_eq!(left(&host), limit, "an offer costs nothing");
    let open = |h: &SimHost, s: i64| pacing_allows(h.db(), tpl, "p1", s);
    assert_eq!([101, 102].map(|s| open(&host, s)), [false, true]);
    for n in 1..=limit + 2 {
        spend_co_duyen(host.db_mut(), "p1");
        assert_eq!(left(&host), (limit - n).max(0));
    }
    let after = reloaded(&mut host)?;
    assert_eq!(left(&after), 0, "the count survives a save");
    assert_eq!([101, 102].map(|s| open(&after, s)), [false, true]);
    edit(&mut host, |p| p.realm_index = 2);
    assert_eq!(left(&host), co_duyen_limit(&g, 2), "per realm");
    edit(&mut host, |p| p.has_edge = Some(false));
    assert_eq!(left(&host), 0, "no edge, no lucky encounters");
    Ok(())
}

/// `unit/world/discovery`: Formula F: an exact map always finds its place, a false clue reads the same and never does.
#[test]
fn discovery_maps_find_and_false_clues_never_do() -> Res {
    for (seed, fake) in (0..6).map(|n| (n / 2, n % 2 == 1)) {
        let (mut host, _) = base(seed, 1)?;
        let hidden = json!({"kind": "secret_realm", "hidden": true, "tile": [52, 50]});
        place(&mut host, 9, hidden)?;
        assert_eq!(turn(&mut host, "travel", "l9"), "unknown_place");
        let clue = json!([{"id": "c1", "slot": "S-9", "place_id": "l9", "kind": "map",
                           "quality": 1.0, "region": "r1", "false": fake}]);
        (host.session_mut().knowledge).insert("clues".to_owned(), clue);
        let r = cmd(&mut host, json!({"kind": "world_misc_op", "op": "search"}))?;
        assert!(matches!(r, Reply::ActionAck { .. }), "{r:?}");
        let mut host = reloaded(&mut host)?;
        edit(&mut host, |p| p.season_time_used = Some(0.0));
        let want = if fake { "unknown_place" } else { "" };
        assert_eq!(turn(&mut host, "travel", "l9"), want, "seed {seed}");
    }
    Ok(())
}

/// `unit/world/{travel,travel_grid}`: Whole seasons, a one-season floor, a twelve-season cap, and flight from Foundation up.
#[test]
fn travel_spends_whole_seasons_and_flight_is_faster() -> Res {
    let trip = |realm: i64, link: f64| -> Res<i64> {
        let (mut host, _) = base(81, realm)?;
        for (n, x, to) in [(1, 50, "l2"), (2, 90, "l1")] {
            let road = json!([{"to": to, "seasons": link, "kind": "road", "km": 100.0}]);
            place(&mut host, n, json!({"tile": [x, 50], "links": road}))?;
        }
        host.db_mut().rebuild_indices();
        let start = clock(&host);
        while get(host.db(), 1)?.location_id.as_deref() != Some("l2") {
            assert_eq!(turn(&mut host, "travel", "l2"), "");
            assert!(clock(&host) - start <= 12, "never more than twelve");
        }
        Ok(clock(&host) - start)
    };
    assert_eq!(trip(0, 0.2)?, 1, "a short hop still takes the season");
    assert_eq!(trip(0, 3.4)?, 4, "whole seasons");
    assert_eq!(trip(0, 40.0)?, 12);
    assert!(trip(1, 3.4)? < 4, "flight opens at Foundation");
    let (mut host, _) = base(82, 0)?;
    let refused = ["l1", "l77"].map(|to| turn(&mut host, "travel", to));
    assert_eq!(refused, ["already_there", "invalid_place"]);
    Ok(())
}

/// `unit/beasts/beast_power_mult_by_realm`: Beast size follows the per-realm table, the scalar when it is absent, and never drops to zero.
#[test]
fn beast_power_mult_by_realm_lookup_fallback_and_floor() -> Res {
    let (mut host, g) = base(91, 0)?;
    for realm in 0..5 {
        let beast = json!({"is_beast": true});
        person(&mut host, 10 + realm, i64::from(realm), beast)?;
    }
    let body = |g: &GameData, n: u32| -> Res<f64> {
        let p = get(host.db(), n)?;
        let b = person_to_sim_build_full(p, host.db(), g, CompileGraphs::default());
        b["n_body"].as_f64().ok_or("n_body".to_owned())
    };
    let sized = |list: Option<Vec<f64>>, scalar: f64| {
        let mut g = GameData::clone(&g);
        let b = &mut g.combat_rules.beast;
        b.insert("power_mult".to_owned(), DataVal::Float(scalar));
        b.shift_remove("power_mult_by_realm");
        if let Some(l) = list {
            let l = l.into_iter().map(DataVal::Float).collect();
            b.insert("power_mult_by_realm".to_owned(), DataVal::List(l));
        }
        g
    };
    let unit = sized(None, 1.0);
    let table = [0.7, 3.0, 60.0, 1000.0, 155_000.0];
    let (scalar, zero) = (sized(Some(vec![]), 4.0), sized(Some(vec![0.0; 5]), 1.0));
    let negative = sized(Some(vec![-5.0; 5]), 1.0);
    for (n, want) in (10..).zip(table) {
        let cases = [
            (&*g, want),
            (&scalar, 4.0),
            (&zero, 0.01),
            (&negative, 0.01),
        ];
        for (data, power) in cases {
            let got = body(data, n)? / body(&unit, n)? / f64::sqrt(power);
            assert!((got - 1.0).abs() < 1e-9, "p{n}: {got} of sqrt({power})");
        }
    }
    assert_eq!(body(&g, 1)?, body(&unit, 1)?, "people are not beasts");
    Ok(())
}

/// `integration/tribulation/tribulation_run`: AC-TK-05/10/11 and the new-game switch: only the player runs one, and a reload replays it.
#[test]
fn tribulation_reload_is_deterministic_and_the_switch_persists() -> Res {
    let seed = (0..2_000_000_u64)
        .find(|&s| f64::from(GodotPcg32::from_seed(s).randf()) < 0.0005)
        .ok_or("seed")?;
    let at_gate = |enabled: bool| -> Res<SimHost> {
        let (mut host, g) = base(seed, 2)?;
        let hi = sim_rules::cultivation::ladder::band(&g, 2)[1];
        let tv = sim_rules::cultivation::ladder::bar_cost(&g, 2) + 200.0;
        let top = json!({"level": hi, "level_peak": hi, "stage": 3, "tu_vi": tv});
        let fated = json!({"extras": {"fates": {"2": "will"}}});
        let me = with(top.clone(), json!({"is_player": true}));
        person(&mut host, 1, 2, me)?;
        person(&mut host, 2, 2, with(top, fated))?;
        let next = g.realms.iter().nth(3).ok_or("realm")?.2;
        let pill = next.entry_requirement.as_ref().ok_or("pill")?;
        let pill = pill.get("item_tag").and_then(DataVal::as_str);
        let pill = json!({"kind": "pill", "quality": 3, "template_id": pill});
        item(&mut host, 30, pill)?;
        host.session_mut().tribulation_enabled = enabled;
        Ok(host)
    };
    let attempt = |host: &mut SimHost| -> Res<Value> {
        let go = json!({"kind": "attempt_breakthrough", "pill_item_id": "i30",
                        "use_talisman": false});
        let reply = cmd(host, go)?;
        let p = get(host.db(), 1)?;
        let run = p.extras.get("last_tribulation_result");
        Ok(json!([reply, run, p.alive, p.realm_index, p.level]))
    };
    let mut host = at_gate(true)?;
    let (mut again, mut third) = (reloaded(&mut host)?, reloaded(&mut host)?);
    assert!(third.session().tribulation_enabled, "the switch is saved");
    let first = attempt(&mut host)?;
    assert!(first[1].is_object(), "no tribulation: {first}");
    assert_eq!([&attempt(&mut again)?, &attempt(&mut third)?], [&first; 2]);
    let won = first[1]["survived"].as_bool().ok_or("survived")?;
    assert_eq!(first[2], json!(won), "a lost tribulation has no mercy");
    assert_eq!(first[3], json!(if won { 3 } else { 2 }));

    let mut host = reloaded(&mut at_gate(false)?)?;
    assert!(!host.session().tribulation_enabled, "off is saved too");
    let calm = attempt(&mut host)?;
    assert_eq!((&calm[1], &calm[3]), (&Value::Null, &json!(3)), "{calm}");
    host.session_mut().tribulation_enabled = true;
    for _ in 0..8 {
        turn(&mut host, "cultivate", "");
    }
    let fated = get(host.db(), 2)?.extras.get("last_tribulation_result");
    assert!(fated.is_none());
    Ok(())
}

/// `unit/session/session_and_world_regressions`: BUG-0014/0017/0018: a death conserves money, pays the player heir and leaves the sect roster.
#[test]
fn bug_0014_0017_0018_deaths_settle_everything_once() -> Res {
    for (n, cause) in ["old_age", "event", "war"].into_iter().enumerate() {
        let (mut host, _) = base(14 + n as u64, 1)?;
        let (s1, p1, p2) = (id::<SectId>(1)?, id(1)?, id(2)?);
        let home = json!({"id": "s1", "key": "k", "name": "K", "status": "active",
                          "members": ["p2"], "leader_id": "p2"});
        host.db_mut().upsert_sect(s1, rec(home)?);
        person(&mut host, 2, 0, json!({"master_id": "p1", "sect_id": "s1"}))?;
        host.db_mut().rebuild_indices();
        mint(&mut host, &Holder::Npc(p2), 123.5);
        let who = || [Holder::Player, Holder::Npc(p2), Holder::Sect(s1)];
        let purses = |h: &SimHost| who().map(|w| lt(h, w));
        let before = purses(&host);
        let req = DeathRequest {
            person_id: p2,
            year: 1,
            season: 0,
            cause,
            cause_key: cause,
            killer: None,
            heir: None,
            next_player_id: None,
        };
        let die = |h: &mut SimHost| npc_death(h.db_mut(), &req).map_err(|e| e.to_string());
        assert_eq!(die(&mut host)?, Some(p1), "{cause}: the master inherits");
        // Non-war deaths send whole stones to the player heir and the fraction to the sect;
        // war deaths (`RC16-3B-P1-02`, oracle `sect_politics.gd:3112`) revert an active-sect
        // member's entire purse directly to the sect treasury. Nothing is lost in either case.
        let after = purses(&host);
        let expected = if cause == "war" {
            [before[0], 0.0, before[2] + 123.5]
        } else {
            [before[0] + 123.0, 0.0, before[2] + 0.5]
        };
        assert_eq!(after, expected, "{cause}");
        let again = die(&mut host)?;
        assert_eq!((again, purses(&host)), (None, after), "{cause}: only once");
        let row = host.db().sects.get(s1).ok_or("s1")?;
        assert!(!row.members.contains(&"p2".to_owned()), "{cause}");
        assert_ne!(row.leader_id.as_deref(), Some("p2"), "{cause}");
    }
    Ok(())
}

/// BUG-0015 / BUG-0051 / BUG-0004: vault returns, a one-season mark, and save parity.
#[test]
fn bug_0015_0051_0004_vault_attunement_and_reload_parity() -> Res {
    let (mut host, _) = base(15, 1)?;
    let mut lots = vec![];
    for (n, tag) in [(10, Some("pawned")), (11, Some("pawn")), (12, None)] {
        let art = json!({"kind": "artifact", "owner_id": "auc:c1", "consigned": true,
            "consigned_auction_id": "c1", "extras": {"pavilion_source": tag}});
        item(&mut host, n, art)?;
        lots.push(json!({"lot_id": format!("lot_{n}"), "item_id": format!("i{n}")}));
    }
    let auc = json!({"id": "c1", "place_id": "l1", "status": "open", "lots": lots});
    let auctions = &mut host.db_mut().auctions;
    auctions.insert_with_id(id::<AuctionId>(1)?, rec(auc)?);
    sim_world::auctions::cancel_auction(host.db_mut(), "c1", "test");
    let vault = sim_world::economy::pavilion::vault_owner("l1");
    for n in [10, 11] {
        let it = host.db().items.get(id(n)?).ok_or("pawned item deleted")?;
        assert_eq!(it.owner_id.as_deref(), Some(vault.as_str()));
        assert_ne!(it.consigned, Some(true));
    }
    assert!(host.db().items.get(id(12)?).is_none(), "generated: gone");

    let key = "natal_attuned_this_season";
    edit(&mut host, |p| {
        p.extras = [(key.to_owned(), json!(0))].into_iter().collect()
    });
    let mut twin = reloaded(&mut host)?;
    let mut twin2 = reloaded(&mut twin)?;
    for _ in 0..4 {
        for h in [&mut twin, &mut twin2] {
            turn(h, "cultivate", "");
            let kept = get(h.db(), 1)?.extras.contains_key(key);
            assert!(!kept, "the mark lasts one season");
        }
        assert_eq!(twin.sim_hash(), twin2.sim_hash(), "same after a reload");
    }
    Ok(())
}
