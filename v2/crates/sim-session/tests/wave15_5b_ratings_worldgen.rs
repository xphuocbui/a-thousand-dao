//! Wave 15 Sub-Lane `5B` Regression Suite — Ratings, Soak, Ticker, Craft & Worldgen.
//!
//! Covers: `RC15-5B-05` … `-09` (P1), `-10`, `-13`, `-15`, `-16`, `-17`, `-19`, `-20`, `-22` (P2),
//! `-26`, `-28`, `-29`, `-32`, `-35`, `-38`, `-39` (P3).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{AssetSource, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::SimHost;
use sim_session::soak_runner::{
    SoakConfig, compute_arc_timeout_pct, compute_headline_stats_masked, evaluate_35_checks,
    rating_setup_summary, run_seed_soak,
};
use sim_session::worldgen::{WorldGenOptions, generate_world};
use sim_state::{
    Holder, MoneyCause, SessionState, WorldDb, import_godot_json_save, parse_prefixed_id,
};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;
type World = (SessionState, WorldDb);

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

fn fresh_world() -> TestRes<World> {
    Ok(generate_world(
        &*shared_gd()?,
        1509,
        &WorldGenOptions::default(),
    )?)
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

/// Posts a command given as its wire JSON and fails on any refusal.
fn ok(host: &mut SimHost, command: Value) -> TestRes<Reply> {
    let parsed: Command = serde_json::from_value(command.clone())?;
    let req = WireRequest::Command {
        command: parsed,
        locale: Some("en".to_owned()),
    };
    match serde_json::from_slice(&host.post(&serde_json::to_vec(&req)?))? {
        Reply::Error { error } => {
            Err(format!("{command}: {} {}", error.code, error.message).into())
        }
        r => Ok(r),
    }
}

fn player(host: &SimHost) -> TestRes<PersonId> {
    let pid = host.db().ledger.player_id();
    pid.ok_or_else(|| "no player".into())
}

fn person(host: &mut SimHost, pid: PersonId) -> TestRes<&mut PersonRecord> {
    let found = host.db_mut().people.get_mut(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn look(db: &WorldDb, pid: PersonId) -> TestRes<&PersonRecord> {
    let found = db.people.get(pid);
    found.ok_or_else(|| format!("missing {pid}").into())
}

fn give(host: &mut SimHost, owner: PersonId, mut fields: Value) -> TestRes<ItemId> {
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("item id")?;
    fields["id"] = json!(iid.to_string());
    fields["owner_id"] = json!(owner.to_string());
    let item: ItemRecord = serde_json::from_value(fields)?;
    host.db_mut().upsert_item(iid, item);
    Ok(iid)
}

/// `RC15-5B-05` (P1) + `-19` (P2): a mortal session rolls ratings every season (observers keep the
/// Winter stride), full panels reach `"rated"`, and the data's knobs and version are used.
#[test]
fn rc15_5b_05_19_mortal_ratings_run_every_season_and_reach_rated() -> TestRes {
    let gd = shared_gd()?;
    let mut watcher = y200(true)?;
    // RC16-5B-07: first observer tick pins `observer_rating_anchor` and rates; next tick is idle.
    watcher.step_with_observer(true, "observer", None);
    assert!(
        !watcher.session().rating_pending.panels.is_empty(),
        "anchor observer season must plan a batch"
    );
    watcher.step_with_observer(true, "observer", None);
    let idle = &watcher.session().rating_pending.panels;
    assert!(idle.is_empty(), "off-stride observer season must stay idle");

    let mut host = y200(false)?;
    host.db_mut().ratings.clear();
    // Without named cast (who may be re-rated early) every batch is the player plus the tail.
    for pid in host.db().living().to_vec() {
        person(&mut host, pid)?.cast_key = None;
    }
    let me = player(&host)?.to_string();
    let mut last = 0;
    let mut rated_before = BTreeSet::new();
    for _ in 0..3 {
        host.step_with_observer(false, "cultivate", None);
        let batch = &host.session().rating_pending;
        assert!(batch.season > last, "a batch per season: {}", batch.season);
        last = batch.season;
        assert!(batch.panels.iter().any(|p| p.id == me), "player panel");
        for id in batch.panels.iter().map(|p| &p.id).filter(|id| **id != me) {
            assert!(rated_before.insert(id.clone()), "{id} re-rated at once");
        }
        for p in &batch.panels {
            assert!(!p.coarse, "{} ran a coarse panel in mortal mode", p.id);
            // `probe_fights` is 8; the old hard-coded coarse knob fought far shorter panels.
            assert!(p.result.probes.iter().all(|&(_, n, _)| n == 8), "{}", p.id);
        }
    }
    assert!(rated_before.len() >= 8, "{rated_before:?}");
    // Every cold panel opens at rung 0; a re-rated fighter opens at the rung of its last rating.
    let mut last_batch = host.session().rating_pending.panels.iter();
    let warm = last_batch.any(|p| p.result.probes.first().is_some_and(|&(k, _, _)| k != 0));
    assert!(warm, "re-rated fighters must warm-start");
    let rated = |id: &str| {
        let r = host.db().ratings.get(id);
        r.is_some_and(|r| r.state.as_deref() == Some("rated") && r.n.unwrap_or(0) > 0)
    };
    assert!(rated(&me), "{:?}", host.db().ratings.get(&me));
    let others: Vec<_> = host.db().ratings.keys().filter(|k| rated(k)).collect();
    assert!(others.len() > 10, "only {} rated", others.len());
    let version = &gd.combat_rankings.data_version;
    // `~season` is the batch sentinel, not a fighter.
    for (id, r) in host.db().ratings.iter().filter(|(k, _)| *k != "~season") {
        assert_eq!(r.version.as_ref(), Some(version), "{id}");
    }
    Ok(())
}

/// `RC15-5B-06` (P1): with no explicit JSON the soak ladder uses the five real typical fighters, all
/// 673 rungs and the `combat_rankings.json` panel knobs.
#[test]
fn rc15_5b_06_soak_ladder_uses_real_typicals_rungs_and_knobs() -> TestRes {
    let gd = shared_gd()?;
    let s = rating_setup_summary(&gd)?;
    assert_eq!(s.k_range, (-256, 416));
    assert_eq!(s.rungs_per_realm, [673; 5]);
    assert_eq!(s.typical_arts.len(), 5);
    assert!(
        s.typical_arts.iter().all(|&n| n > 0),
        "{:?}",
        s.typical_arts
    );
    assert_eq!(s.panel_knobs, (16, 64, 8, 4, 32));
    assert_eq!(s.data_version, gd.combat_rankings.data_version);
    Ok(())
}

/// `RC15-5B-07` (P1): the arc timeout rate uses the lifetime counters beyond the 64-entry archive,
/// counts only real timeouts, and is zero for a save that never closed an arc.
#[test]
fn rc15_5b_07_arc_timeout_rate_is_lifetime_and_timeouts_only() -> TestRes {
    let reason = |i: usize| match i {
        0..70 => ("RESOLVED", ""),
        70..95 => ("FALLBACK_RESOLVED", "actor_dead"),
        _ => ("FALLBACK_RESOLVED", "timeout"),
    };
    let arcs = (0..100).map(|i| {
        let (state, why) = reason(i);
        json!({"arc_id": format!("a{i}"), "state": state, "fallback_reason": why})
    });
    let arcs: Vec<Value> = arcs.collect();
    let mut db = WorldDb::new();
    let mut map = OrdMap::new();
    map.insert("arcs".to_owned(), json!(arcs[36..]));
    map.insert("closed_total".to_owned(), json!(100));
    map.insert("fallback_timeout_total".to_owned(), json!(5));
    db.world.w_npc_arcs = Some(map.clone());
    assert_eq!(compute_arc_timeout_pct(&db), (Some(5.0), 100));
    // Legacy snapshot without counters: scan, still ignoring deaths.
    map.shift_remove("closed_total");
    map.insert("arcs".to_owned(), json!(arcs));
    db.world.w_npc_arcs = Some(map);
    assert_eq!(compute_arc_timeout_pct(&db), (Some(5.0), 100));

    assert_eq!(compute_arc_timeout_pct(y200(true)?.db()), (Some(0.0), 0));
    Ok(())
}

struct Draw {
    ink: f64,
    talisman: Option<ItemRecord>,
}

/// Draws one Tier-2 Fireball Talisman from a clean bag at `phu_luc` level 5, subtracting
/// `works_upkeep` (`RC17-5B-07` Layer-1 `talisman_altar` seasonal upkeep) from the season purse delta.
fn draw(host: &mut SimHost, pid: PersonId, works_upkeep: f64) -> TestRes<Draw> {
    for iid in host.db().items_by_owner(&pid.to_string()).to_vec() {
        host.db_mut().remove_item(iid);
    }
    let mat = json!({
        "kind": "material", "element": "hoa", "qty": 3.0, "value": 500.0, "rarity": 4, "origin_market": "mk_w15"
    });
    give(host, pid, mat)?;
    let cause = MoneyCause::Custom("test".to_owned());
    host.db_mut()
        .ledger
        .mint(&Holder::Player, 5_000.0, &cause)?;
    let skills = json!({"phu_luc": {"level": 5, "xp": 0.0}});
    person(host, pid)?.skills = Some(serde_json::from_value(skills)?);
    host.session_mut().season_time_used = 0.0;
    host.session_mut().pending_event = Value::Null;
    person(host, pid)?.season_time_used = Some(0.0);
    let purse = host.db().ledger.balance(&Holder::Player);
    let verb = json!({
        "kind": "run_turn_verb", "verb": {"kind": "draw_talisman"}, "count": 1, "target_id": "hoa_cau:2"
    });
    ok(host, verb)?;
    let db = host.db();
    let bag = db.items_by_owner(&pid.to_string()).iter();
    let mut bag = bag.filter_map(|&i| db.items.get(i));
    Ok(Draw {
        ink: purse - db.ledger.balance(&Holder::Player) - works_upkeep,
        talisman: bag.find(|i| i.kind.as_deref() == Some("talisman")).cloned(),
    })
}

/// Computes expected `RC17-5B-07` Layer-1 `talisman_altar` seasonal upkeep from live `map_works.json`.
fn altar_upkeep(host: &SimHost, pid: PersonId, level: i64, dormant: bool) -> f64 {
    if dormant || level <= 0 {
        return 0.0;
    }
    let per_lv = shared_gd()
        .ok()
        .and_then(|gd| {
            gd.map_works
                .works
                .get("talisman_altar")
                .and_then(|w| w.get("upkeep"))
                .and_then(sim_data::DataVal::as_f64)
        })
        .unwrap_or(2.0);
    let tho = host
        .db()
        .people
        .get(pid)
        .map(|p| {
            sim_rules::character::LinhCan::from_person(p)
                .purity("tho")
                .max(0.0)
        })
        .unwrap_or(0.0);
    let cut = (tho * 0.004).clamp(0.0, 0.9);
    let raw = sim_core::gmath::snappedf(per_lv * (level as f64) * (1.0 - cut), 0.000_001);
    if raw > 0.0 { raw.ceil().max(1.0) } else { 0.0 }
}

/// `RC15-5B-08` (P1), `-16`, `-17` (P2), `-28` (P3): only the `talisman_altar` home work discounts
/// ink; only a Calligrapher salvages ink and gets the sure extra talisman; the altar adds a bonus
/// yield; the output keeps its paper's origin; mastery stops at level 9.
#[test]
fn rc15_5b_08_16_17_28_talisman_altar_calligrapher_yield_origin_and_mastery_cap() -> TestRes {
    let mut host = y200(false)?;
    let pid = player(&host)?;
    let p = person(&mut host, pid)?;
    (p.realm_index, p.level, p.level_peak) = (2, 60, 60);
    let mut roots = p.thien_phu.clone().ok_or("thien_phu")?;
    roots.khi_van = 0.0; // no crit yield
    p.thien_phu = Some(roots);
    let home = p.home_id.clone().ok_or("home")?;
    p.location_id = Some(home.clone());
    let lid = parse_prefixed_id::<PlaceId>("l", &home).ok_or("place id")?;
    let qi = host.db().places.get(lid).and_then(|p| p.qi.clone());
    let qi = qi.unwrap_or_else(|| json!({}));
    let altar = |host: &mut SimHost, level: i64, dormant: bool| -> TestRes {
        let mut qi = qi.clone();
        qi["layer1"][pid.to_string()] = json!({"talisman_altar": {"level": level}});
        let asleep = if dormant {
            json!(["talisman_altar"])
        } else {
            json!([])
        };
        qi["abode"] = json!({"owner": pid.to_string(), "grade": 3, "dormant": asleep});
        host.db_mut().places.get_mut(lid).ok_or("place")?.qi = Some(qi);
        Ok(())
    };

    altar(&mut host, 0, false)?;
    let plain = draw(&mut host, pid, 0.0)?.ink;
    assert!(plain > 0.0);
    person(&mut host, pid)?.formations = Some(json!({"thanh_mac_phu": 5}));
    assert_eq!(
        draw(&mut host, pid, 0.0)?.ink,
        plain,
        "a formation is no altar"
    );
    person(&mut host, pid)?.formations = Some(json!({}));
    altar(&mut host, 3, false)?;
    let lv3_upkeep = altar_upkeep(&host, pid, 3, false);
    assert!(lv3_upkeep > 0.0, "RC17-5B-07 bills active talisman_altar");
    let cut = draw(&mut host, pid, lv3_upkeep)?.ink;
    // d = 3 x 0.03 cuts 0.5d / (d + 0.5) = 7.6% of the ink.
    let want = plain * (1.0 - 0.5 * 0.09 / 0.59);
    assert!((cut - want).abs() <= 1.0, "{plain} -> {cut}, not {want}");
    altar(&mut host, 3, true)?;
    assert_eq!(
        draw(&mut host, pid, 0.0)?.ink,
        plain,
        "a dormant altar is off"
    );

    // (calligrapher, altar level) -> distinct ink burnt on failure, distinct yields on success.
    let mut sample = |calligrapher: bool, level: i64| -> TestRes<(Vec<f64>, BTreeSet<i64>)> {
        altar(&mut host, level, false)?;
        let upkeep = altar_upkeep(&host, pid, level, false);
        let lifestyle = calligrapher.then_some("calligrapher");
        person(&mut host, pid)?.npc_traits =
            Some(serde_json::from_value(json!({ "lifestyle": lifestyle }))?);
        let (mut burnt, mut yields) = (Vec::new(), BTreeSet::new());
        for _ in 0..12 {
            let d = draw(&mut host, pid, upkeep)?;
            let Some(t) = d.talisman else {
                burnt.push(d.ink);
                continue;
            };
            assert_eq!(t.origin_market.as_deref(), Some("mk_w15"));
            yields.insert(t.qty.unwrap_or(0.0) as i64);
        }
        assert!(
            !burnt.is_empty() && !yields.is_empty(),
            "need both outcomes"
        );
        Ok((burnt, yields))
    };
    let (burnt, yields) = sample(false, 0)?;
    assert!(burnt.iter().all(|&b| b == plain), "no salvage: {burnt:?}");
    let base = *yields.first().ok_or("yield")?;
    assert_eq!(yields, BTreeSet::from([base]));
    let (burnt, yields) = sample(true, 0)?;
    let half = plain - (plain * 0.5).floor();
    assert!(burnt.iter().all(|&b| b == half), "half salvaged: {burnt:?}");
    assert_eq!(yields, BTreeSet::from([base + 1]));
    let (_, yields) = sample(false, 9)?;
    assert_eq!(yields, BTreeSet::from([base, base + 1]), "altar bonus roll");
    Ok(())
}

/// `RC15-5B-28` (P3): `phu_luc` mastery follows the data curve and stops at `max_level` 9.
#[test]
fn rc15_5b_28_phu_luc_mastery_stops_at_the_data_max_level() -> TestRes {
    let mut host = y200(false)?;
    let pid = player(&host)?;
    for (level, xp, want) in [(8, 899.0, (9, 0.0)), (9, 0.0, (9, 0.0)), (0, 0.0, (0, 1.0))] {
        draw_setup(&mut host, pid, level, xp)?;
        let verb = json!({
            "kind": "run_turn_verb", "verb": {"kind": "draw_talisman"}, "count": 1, "target_id": "hoa_cau:0"
        });
        ok(&mut host, verb)?;
        let skills = look(host.db(), pid)?.skills.clone().ok_or("skills")?;
        let s = skills.get("phu_luc").ok_or("phu_luc")?;
        assert_eq!(s.level, want.0, "from level {level}");
        assert_eq!(s.xp > 0.0, want.1 > 0.0, "from level {level}: {}", s.xp);
    }
    Ok(())
}

fn draw_setup(host: &mut SimHost, pid: PersonId, level: i64, xp: f64) -> TestRes {
    give(
        host,
        pid,
        json!({"kind": "material", "element": "hoa", "qty": 1.0, "value": 50.0, "rarity": 2}),
    )?;
    let cause = MoneyCause::Custom("test".to_owned());
    host.db_mut().ledger.mint(&Holder::Player, 500.0, &cause)?;
    host.session_mut().season_time_used = 0.0;
    host.session_mut().pending_event = Value::Null;
    let p = person(host, pid)?;
    p.season_time_used = Some(0.0);
    let skills = json!({"phu_luc": {"level": level, "xp": xp}});
    p.skills = Some(serde_json::from_value(skills)?);
    Ok(())
}

/// `RC15-5B-15` (P2): natal nourishment is +2 with Capability #3, skips the attunement season, breaks
/// quietly when unequipped, and costs 8 heart-demon when the treasure is lost.
#[test]
fn rc15_5b_15_natal_treasure_growth_pause_and_severance() -> TestRes {
    // (capabilities, equipped, lost, attuned now) -> (natal seasons, heart demon)
    let run = |caps: Value, equipped: bool, lost: bool, attuned: bool| -> TestRes<_> {
        let mut host = y200(false)?;
        let pid = player(&host)?;
        let natal = json!({"kind": "artifact", "qty": 1.0, "tier": 1, "lost": lost});
        let iid = give(&mut host, pid, natal)?.to_string();
        let now = i64::from(host.year()) * 4 + i64::from(host.season());
        let p = person(&mut host, pid)?;
        p.capabilities = Some(caps);
        p.equipped = Some(if equipped { json!([iid]) } else { json!([]) });
        (p.natal_item_id, p.natal_seasons) = (Some(iid), Some(5.0));
        (p.natal_paused, p.tam_ma) = (Some(false), 0.0);
        if attuned {
            let key = "natal_attuned_this_season".to_owned();
            p.extras.insert(key, json!(now));
        }
        host.step_with_observer(false, "cultivate", None);
        let p = look(host.db(), pid)?;
        Ok((p.natal_seasons, p.tam_ma))
    };
    assert_eq!(run(json!([]), true, false, false)?.0, Some(6.0));
    assert_eq!(run(json!([3]), true, false, false)?.0, Some(7.0));
    assert_eq!(run(json!([3]), true, false, true)?.0, Some(5.0), "attuned");
    let quiet = run(json!([]), false, false, false)?;
    let broken = run(json!([]), true, true, false)?;
    assert_eq!((quiet.0, broken.0), (None, None));
    let cost = broken.1 - quiet.1;
    assert!((cost - 8.0).abs() < 0.5, "heart demon {cost}");
    Ok(())
}

/// `RC15-5B-10` (P2): `S9_traits` resolves opposed pairs inside `npc_traits` for any living NPC,
/// both `opposed_v2` groups and per-trait `opposed`.
#[test]
fn rc15_5b_10_s9_resolves_opposed_npc_traits_for_everyone() -> TestRes {
    let mut host = y200(true)?;
    let living = host.db().living().iter().copied();
    let mut plain = living.filter(|&p| {
        look(host.db(), p).is_ok_and(|r| !r.is_beast && !r.is_player && r.cast_key.is_none())
    });
    let pid = plain.next().ok_or("an ordinary NPC")?;
    drop(plain);
    let gained = |id: &str| json!({"id": id, "expires": -1});
    person(&mut host, pid)?.npc_traits = Some(serde_json::from_value(json!({
        "talent": [{"id": "sturdy_frame", "tier": 1}, {"id": "frail_frame", "tier": 1}],
        "gained": [gained("battle_hardened"), gained("shaken"), gained("scarred")]
    }))?);
    host.step_with_observer(true, "observer", None);
    let nt = look(host.db(), pid)?.npc_traits.clone().ok_or("traits")?;
    let nt = serde_json::to_string(&nt)?;
    let has = |id: &str| nt.contains(&format!("\"{id}\""));
    assert!(has("sturdy_frame") ^ has("frail_frame"), "{nt}");
    assert!(has("battle_hardened") ^ has("shaken"), "{nt}");
    assert!(has("scarred"), "an unopposed trait stays: {nt}");
    Ok(())
}

/// `RC15-5B-20` (P2) + `-35` (P3): in a Spring with more deaths than the 24-headline cap, the
/// `S10b` era shift still reaches the highlights.
#[test]
fn rc15_5b_20_35_dynamic_age_events_reach_the_capped_highlights() -> TestRes {
    let mut host = y200(true)?;
    while host.season() != 3 {
        host.step_with_observer(true, "observer", None);
    }
    let start = i64::from(host.year()) - 100;
    let ledgers = host.db_mut().world.w_world_ledgers.get_or_insert_default();
    ledgers.insert("active_era_start_year".to_owned(), json!(start));
    let living = host.db().living().iter().copied();
    let notable = living.filter(|&p| {
        look(host.db(), p).is_ok_and(|r| (2..=3).contains(&r.realm_index) && !r.is_beast)
    });
    let doomed: Vec<PersonId> = notable.take(40).collect();
    assert_eq!(doomed.len(), 40);
    for pid in doomed {
        person(&mut host, pid)?.age = 50_000.0;
    }
    let out = host.step_with_observer(true, "observer", None);
    assert_eq!(out.highlights.len(), 24);
    let count = |kind: &str| out.highlights.iter().filter(|h| h.category == kind).count();
    assert_eq!(count("dynamic_era_shift"), 1);
    // The cap really bit: more newsworthy events were logged that season than it can show.
    let (year, events) = (i64::from(host.year()), host.db().events.iter());
    let logged = events.filter(|(_, e)| (e.year, e.season, e.news) == (year, 0, Some(true)));
    assert!(logged.count() > 24);
    Ok(())
}

/// `RC15-5B-13` (P2) + `-29` (P3): headline statistics ignore case, punctuation and names; prose
/// checks fail with their gates; pool cover tolerates float dust and unsampled runs.
#[test]
fn rc15_5b_13_29_headline_masking_prose_gates_and_pool_cover() -> TestRes {
    let names: BTreeSet<String> = ["zhang", "wei"].map(str::to_owned).into();
    let lines = [
        "Zhang, slew the foe.",
        "WEI slew: the FOE",
        "zhang slew the foe",
    ];
    let lines = lines.map(str::to_owned);
    let st = compute_headline_stats_masked(&lines, &names);
    assert_eq!(st.distinct_stems, 1);
    // RC16-5B-05: exact duplicates are keyed on unmasked normalized headlines (2 of 3 are "zhang slew the foe").
    assert!((st.exact_dup_ratio - 1.0 / 3.0).abs() < 1e-9);

    let cfg = SoakConfig {
        seeds: 1,
        seasons: 1,
        ratings_mode: "off".to_owned(),
        ..SoakConfig::default()
    };
    let gd = Arc::new(GameData::empty());
    let (mut rep, _) = run_seed_soak(gd, 7, &cfg, None, None)?;
    (
        rep.headline_entropy,
        rep.headline_h_headline,
        rep.headline_h_stem,
    ) = (0.9, 0.9, 0.9);
    (rep.exact_dup_ratio, rep.top10_stem_ratio) = (0.0, 0.05);
    let check = |r: &_, name: &str| evaluate_35_checks(r, true, true).get(name).copied();
    assert_eq!(check(&rep, "pass_prose_en"), Some(true));
    for spoil in 0..3 {
        let mut bad = rep.clone();
        match spoil {
            0 => bad.headline_entropy = 0.5,
            1 => bad.exact_dup_ratio = 0.2,
            _ => bad.top10_stem_ratio = 0.5,
        }
        assert_eq!(check(&bad, "pass_prose_en"), Some(false), "gate {spoil}");
    }
    rep.pool_below_2s_dips = 0;
    for (sampled, cover, want) in [
        (true, 2.0 - 5e-7, true),
        (true, 1.9, false),
        (false, 0.0, true),
    ] {
        (rep.pool_cover_sampled, rep.pool_min_cover_seasons) = (sampled, cover);
        assert_eq!(check(&rep, "pass_pool_cover_ge_2s"), Some(want), "{cover}");
    }
    Ok(())
}

/// `RC15-5B-09` (P1) + `-22` (P2): all 42 special sites get climate and herbs, `main_herb` comes from
/// the ground, no hidden schedule is invented, and every reserve roll is in the ledger.
#[test]
fn rc15_5b_09_22_special_sites_have_climate_herbs_and_ledger_rows() -> TestRes {
    let (session, db) = fresh_world()?;
    let (mut famous, mut hidden, mut herb_sites) = (0, 0, 0);
    let known = session.knowledge.get("places").cloned();
    let known = known.unwrap_or_default().to_string();
    let knows = |id: &str| known.contains(&format!("\"{id}\""));
    for (_, p) in db.places.iter() {
        let (is_famous, is_hidden) = (p.famous == Some(true), p.hidden == Some(true));
        if is_famous || is_hidden {
            assert!(p.temp_c.is_some() && p.rain_mm.is_some(), "{}", p.id);
        }
        famous += usize::from(is_famous);
        hidden += usize::from(is_hidden);
        if is_hidden {
            assert!(p.cycle.is_none(), "{} invents a schedule", p.id);
            assert!(!knows(&p.id), "{} is a secret", p.id);
        } else if is_famous {
            assert!(knows(&p.id), "{} is famous", p.id);
        }
        let main = p.herb_site.as_ref().and_then(|h| h.main_herb.as_ref());
        if let Some(main) = main {
            herb_sites += 1;
            let grounds = p.herb_grounds.as_ref().ok_or("herb_grounds")?;
            assert!(grounds.iter().any(|g| &g.herb == main), "{} {main}", p.id);
        }
    }
    assert_eq!((famous, hidden), (14, 28));
    assert!(herb_sites > 100, "{herb_sites}");
    // Fallen sects' seats are ordinary ruins, unknown in v1 too.
    let active = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"));
    for hq in active.filter_map(|(_, s)| s.hq_place_id.as_ref()) {
        let secret = parse_prefixed_id::<PlaceId>("l", hq)
            .and_then(|l| db.places.get(l))
            .is_none_or(|p| p.hidden == Some(true));
        assert!(secret || knows(hq), "sect seat {hq}");
    }
    let me = db.ledger.player_id().ok_or("player")?;
    let me = look(&db, me)?;
    let start = me.location_id.as_ref().ok_or("start")?;
    assert!(knows(start));
    let visited = me.visited.clone().unwrap_or_default().to_string();
    assert!(visited.contains(&format!("\"{start}\"")), "{visited}");

    let ledger = &db.world.w_meta.as_ref().ok_or("w_meta")?;
    let ledger = ledger.get("ledger").and_then(Value::as_object);
    let rows = ledger.ok_or("ledger")?.iter();
    let rows: Vec<_> = rows.filter(|(k, _)| k.starts_with("reserve:")).collect();
    assert!(rows.len() > 100, "{}", rows.len());
    for (key, row) in rows {
        let place = row["place_id"].as_str().ok_or_else(|| key.clone())?;
        assert!(parse_prefixed_id::<PlaceId>("l", place).is_some(), "{key}");
        assert!(row.get("family").is_some() && row.get("candidate").is_some());
    }
    Ok(())
}

/// `RC15-5B-09` (P1): travelling adds the destination to `p.visited` and to the known map.
#[test]
fn rc15_5b_09_travel_expands_visited_and_known_places() -> TestRes {
    let mut host = y200(false)?;
    let pid = player(&host)?;
    let from = look(host.db(), pid)?.location_id.clone().ok_or("place")?;
    let lid = parse_prefixed_id::<PlaceId>("l", &from).ok_or("place id")?;
    let links = &host.db().places.get(lid).ok_or("place")?.links;
    let to = links.first().ok_or("a road out")?.to.clone();
    let quoted = format!("\"{to}\"");
    // Start from a traveller who knows only the place they stand in.
    let known = json!([from]);
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), known);
    let travel =
        json!({"kind": "run_turn_verb", "verb": {"kind": "travel"}, "count": 1, "target_id": to});
    ok(&mut host, travel)?;
    let p = look(host.db(), pid)?;
    assert_eq!(p.location_id.as_ref(), Some(&to));
    let visited = p.visited.clone().unwrap_or_default().to_string();
    assert!(visited.contains(&quoted), "{visited}");
    let known = host.session().knowledge.get("places").cloned();
    let known = known.unwrap_or_default().to_string();
    let lid = parse_prefixed_id::<PlaceId>("l", &to).ok_or("place id")?;
    let roads = &host.db().places.get(lid).ok_or("place")?.links;
    assert!(!roads.is_empty());
    for id in roads.iter().map(|l| &l.to).chain([&to]) {
        assert!(known.contains(&format!("\"{id}\"")), "{id}: {known}");
    }
    Ok(())
}

/// `RC15-5B-26`, `-32`, `-38`, `-39` (P3): Turn-1 regions, markets, arc state, sect leaders and the
/// starter diagram have the canonical shape.
#[test]
fn rc15_5b_26_32_38_39_turn_one_world_shape_matches_v1() -> TestRes {
    let (_, db) = fresh_world()?;
    for (_, r) in db.regions.iter() {
        assert!(r.centre_tile.is_some(), "{} centre_tile", r.id);
        assert!(r.population.is_some(), "{} population", r.id);
    }
    let classes = [
        "beast1", "beast2", "herb1", "herb2", "herb3", "ore1", "ore2", "special1", "special2",
    ];
    for (key, m) in db.markets.iter() {
        for field in ["hub_place_id", "hub_tile", "primary_market_place_id"] {
            let value = m.fields.get(field);
            assert!(value.is_some_and(|v| !v.is_null()), "{key} {field}");
        }
        assert!(m.fields.get("regions").is_some_and(Value::is_object));
        let have = m.fields.get("classes").ok_or("classes")?;
        assert!(classes.iter().all(|c| have.get(c).is_some()), "{key}");
    }
    let arcs = serde_json::to_value(&db.world.w_npc_arcs)?;
    assert_eq!(
        (&arcs["active"], &arcs["recent_closed_ids"]),
        (&json!([]), &json!([]))
    );
    let totals = (&arcs["closed_total"], &arcs["fallback_timeout_total"]);
    assert_eq!(totals, (&json!(0), &json!(0)));

    let rank_of = |pid: PersonId| look(&db, pid).map(|p| (p.realm_index, p.level));
    for (sid, s) in db.sects.iter() {
        let chiefs = db.people.iter().filter(|(_, p)| {
            p.alive && p.parsed_sect_id() == Some(sid) && p.sect_rank.as_deref() == Some("tong_chu")
        });
        let chiefs: Vec<PersonId> = chiefs.map(|(id, _)| id).collect();
        let Some(leader) = s.leader_id.as_ref() else {
            continue;
        };
        let leader: PersonId = leader.parse()?;
        assert!(chiefs.is_empty() || chiefs.contains(&leader), "{sid}");
        for &rival in &chiefs {
            assert!(rank_of(rival)? <= rank_of(leader)?, "{sid}: {rival}");
        }
    }
    assert!(db.sects.get(SectId::from_u32(1).ok_or("s1")?).is_some());

    let me = look(&db, db.ledger.player_id().ok_or("player")?)?;
    let diagram = me.known_diagrams.first().ok_or("starter diagram")?;
    assert!(
        diagram["id"].is_string() && diagram["level"] == 1,
        "{diagram}"
    );
    Ok(())
}
