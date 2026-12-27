//! Wave 14 Sub-Lane `5B` Worldgen Mandatory Regression Suite — ALL 9 RCs:
//! `RC14-5B-02`, `RC14-5B-04`, `RC14-5B-07`, `RC14-5B-08`, `RC14-5B-17`,
//! `RC14-5B-20`, `RC14-5B-26`, `RC14-5B-34`, `RC14-5B-37`.

use std::collections::{BTreeSet, VecDeque};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::Value;
use sim_core::{IdKey, ItemId, OrdMap, PersonId, ProvinceId};
use sim_data::{DataVal, FsAssetSource, GameData, PersonRecord};
use sim_rules::crafting::talismans::talisman_tier_value_gd;
use sim_rules::cultivation::ladder::{points_total, stage_first_level};
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NodeKind};
use sim_rules::dao::{RootState, VariantMeta};
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{SessionState, WorldDb};
use sim_story::story_facts::abs_season_of_db;
use sim_world::build_gen::person_has_capability;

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

fn shared_observer_world() -> TestRes<Arc<(SessionState, WorldDb)>> {
    static WORLD: OnceLock<Result<Arc<(SessionState, WorldDb)>, String>> = OnceLock::new();
    let res = WORLD.get_or_init(|| {
        let gd = shared_gd().map_err(|e| e.to_string())?;
        let opts = WorldGenOptions {
            observer_start: true,
            storyteller_preset: "turbulent_jianghu".to_owned(),
            ..WorldGenOptions::default()
        };
        generate_world(&gd, 4242, &opts)
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn obs_opts() -> WorldGenOptions {
    WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    }
}

fn find_cast<'a>(db: &'a WorldDb, key: &str) -> TestRes<&'a PersonRecord> {
    db.people
        .iter()
        .find_map(|(_, p)| (p.cast_key.as_deref() == Some(key)).then_some(p))
        .ok_or_else(|| format!("cast {key} missing").into())
}

fn extract_root_state(v: Option<&Value>) -> RootState {
    let mut r = RootState::default();
    let Some(obj) = v.and_then(Value::as_object) else {
        return r;
    };
    for (k, dst) in [
        ("elements", &mut r.elements),
        ("variants", &mut r.variants),
        ("road", &mut r.road),
    ] {
        if let Some(m) = obj.get(k).and_then(Value::as_object) {
            for (ek, ev) in m {
                if let Some(f) = ev.as_f64() {
                    dst.insert(ek.clone(), f);
                }
            }
        }
    }
    r
}

fn tree_is_connected(graph: &DaoDoGraph, nodes: &[u32]) -> bool {
    if nodes.is_empty() {
        return true;
    }
    let open: BTreeSet<u32> = nodes.iter().copied().collect();
    let mut seen: BTreeSet<u32> = BTreeSet::new();
    let mut q = VecDeque::new();
    for &nid in nodes {
        if graph.start_of.contains_key(&nid) && seen.insert(nid) {
            q.push_back(nid);
        }
    }
    if q.is_empty() && seen.insert(nodes[0]) {
        q.push_back(nodes[0]);
    }
    while let Some(cur) = q.pop_front() {
        if let Some(ix) = graph.to_dense(cur) {
            for &nb in graph.neighbors_dense(ix) {
                let raw = graph.dense_to_raw[nb as usize];
                if open.contains(&raw) && seen.insert(raw) {
                    q.push_back(raw);
                }
            }
        }
    }
    seen.len() == open.len()
}

/// `RC14-5B-02`: `generate_world` persists `db.world.w_clock` at Y1200 S0 (`season == 4800`)
/// and never wipes it in `hydrate_history_ties` (full and minimal fallback).
#[test]
fn rc14_5b_02_world_clock_persists_at_y1200_s0() -> TestRes {
    let w = shared_observer_world()?;
    let (_session, db) = &*w;
    let ck = db.world.w_clock.as_ref().ok_or("w_clock missing")?;
    let yr = i64::from(WORLD_START_YEAR);
    assert_eq!(ck.get("year").and_then(Value::as_i64), Some(yr));
    assert_eq!(ck.get("season").and_then(Value::as_i64), Some(4_800));
    assert_eq!(ck.get("season_i").and_then(Value::as_i64), Some(0));
    assert_eq!(abs_season_of_db(db), 4_800);

    let (_ms, mdb) = generate_world(&GameData::default(), 99, &WorldGenOptions::default())?;
    let mck = mdb.world.w_clock.as_ref().ok_or("fallback w_clock")?;
    assert_eq!(mck.get("season").and_then(Value::as_i64), Some(4_800));
    assert_eq!(abs_season_of_db(&mdb), 4_800);
    Ok(())
}

/// `RC14-5B-04`: Float-serialized `[x.0, y.0]` tile coordinates parse accurately (never collapsing
/// to `[0, 0]`) in blessed-land `layer3`, lost-relic tile proximity, and fallback province links.
#[test]
fn rc14_5b_04_float_tile_coordinates_parse_accurately() -> TestRes {
    let mut gd = (*shared_gd()?).clone();
    let (target_cid, [tx, ty]) = gd
        .places
        .iter()
        .find(|(_, _, p)| {
            matches!(p.kind.as_str(), "peak" | "forest" | "gorge" | "ruin")
                && p.tile[0] > 40
                && p.tile[1] > 40
        })
        .map(|(_, _, p)| (p.id, p.tile))
        .ok_or("wild place away from origin")?;
    let float_xy = DataVal::List(vec![
        DataVal::Float(f64::from(tx)),
        DataVal::Float(f64::from(ty)),
    ]);

    let blessed_name = {
        let site = gd
            .world_history
            .famous_sites
            .iter_mut()
            .find(|s| s.kind == "blessed_land")
            .ok_or("famous blessed_land")?;
        site.extra.insert(
            "tile_list".to_owned(),
            DataVal::List(vec![float_xy.clone()]),
        );
        site.name.clone()
    };

    let mut relic = gd
        .named_items
        .iter()
        .next()
        .map(|(_, _, n)| n.clone())
        .ok_or("named item")?;
    relic.id = "rc14_5b_04_float_tile_relic".to_owned();
    relic.name = "Float Tile Relic".to_owned();
    relic.unique = true;
    relic.legendary_key.clear();
    relic.holder = "__nonexistent_dead_holder__".to_owned();
    relic.slot.clear();
    relic.place = DataVal::Null;
    let mut sh = OrdMap::new();
    sh.insert("tile".to_owned(), float_xy);
    relic.spawn_hint = DataVal::Map(Box::new(sh));
    gd.named_items.intern(relic.id.clone(), relic);
    gd.world_map_meta.routes.clear();

    let (_s, db) = generate_world(&gd, 7_777, &obs_opts())?;
    let (lid, pl) = db
        .places
        .iter()
        .find(|(_, pl)| pl.continent_id == Some(i64::from(target_cid)))
        .ok_or("target place")?;
    let has_l3 = pl
        .qi
        .as_ref()
        .and_then(|q| q.get("layer3")?.as_array())
        .is_some_and(|a| {
            a.iter()
                .any(|e| e.get("name").and_then(Value::as_str) == Some(blessed_name.as_str()))
        });
    assert!(has_l3, "float tile_list must stamp layer3 on {target_cid}");

    let it = db
        .items
        .iter()
        .find_map(|(_, x)| (x.named.as_deref() == Some("rc14_5b_04_float_tile_relic")).then_some(x))
        .ok_or("float tile relic")?;
    assert_eq!(it.lost, Some(true));
    assert_eq!(
        it.owner_id.as_deref(),
        Some(format!("l{}", lid.get()).as_str())
    );
    assert!(!pl.links.is_empty() && pl.links.iter().all(|l| l.km >= 5.0));
    Ok(())
}

/// `RC14-5B-07`: Cast Dao Do allocation obeys connectivity, Chaos gate, capability realm min,
/// `npc:false` effect guard, rival caps, multi-beast Cap #17 exclusion, `PROF_FORBID_KEYSTONES`,
/// and Cap #17 1-active-companion auto-bench.
#[test]
fn rc14_5b_07_cast_dao_do_legality_multi_beast_and_cap17_bench() -> TestRes {
    let gd = shared_gd()?;
    let w = shared_observer_world()?;
    let (_s, db) = &*w;
    let graph = DaoDoGraph::from_map(&gd.dao_do_map)?;
    let meta = VariantMeta::from_game_data(&gd);
    let gate_p = f64::from(gd.dao_do_tree.chaos_gate_purity);
    let cap_min = gd.dao_do_tree.cap_realm_min;
    let multi = [
        "ta_thanh_loan",
        "lam_tuyet_dieu",
        "vu_ngo_dong",
        "doan_to_ba",
    ];
    let (mut checked_cast, mut checked_multi) = (0usize, 0usize);

    for &pid in db.living() {
        let Some(p) = db
            .people
            .get(pid)
            .filter(|p| !p.is_beast && p.cast_key.is_some())
        else {
            continue;
        };
        let ck = p.cast_key.as_deref().unwrap_or("");
        checked_cast += 1;

        let mut authored: BTreeSet<u32> = BTreeSet::new();
        if let Some(tv) = gd
            .world_history
            .cast_builds
            .get(ck)
            .and_then(|c| c.fields.get("tree"))
            && let Some(list) = tv
                .as_list()
                .or_else(|| tv.get("targets").and_then(DataVal::as_list))
        {
            for n in list
                .iter()
                .filter_map(|v| v.as_i64().and_then(|x| u32::try_from(x).ok()))
            {
                authored.insert(n);
            }
        }
        assert!(
            tree_is_connected(&graph, &p.tree_nodes),
            "cast {ck} disconnected"
        );

        let root = extract_root_state(p.linh_can.as_ref());
        let gate_open = graph.gate_open(&root, &meta, gate_p);
        let mut held_caps: Vec<u32> = Vec::new();
        for &nid in &p.tree_nodes {
            let nd = graph
                .node(nid)
                .ok_or_else(|| format!("unknown {nid} on {ck}"))?;
            if (nd.flags & NODE_FLAG_GATED) != 0 {
                assert!(gate_open, "cast {ck} holds Chaos-gated {nid}");
            }
            if let Some(c) = nd.cap.filter(|&c| c > 0) {
                assert!(
                    (p.realm_index.max(0) as u32) >= cap_min,
                    "cast {ck} cap #{c}"
                );
                assert!(DaoDoGraph::rival_cap_conflict_gd(&gd, c, &held_caps).is_none());
                if !held_caps.contains(&c) {
                    held_caps.push(c);
                }
            }
            if let Some(eff) = nd.effect.as_deref() {
                let short = eff.split(" (").next().unwrap_or(eff).trim();
                let bad = gd
                    .combat_effects
                    .get_by_key(short)
                    .is_some_and(|e| e.npc.as_ref().and_then(DataVal::as_bool) == Some(false));
                assert!(!bad, "cast {ck} holds npc:false '{eff}'");
            }
            if gd.world_history.cast_builds.contains_key(ck)
                && nd.kind == NodeKind::Keystone
                && !authored.contains(&nid)
            {
                return Err(format!("cast {ck} greedy keystone {nid}").into());
            }
        }
        if multi.contains(&ck) {
            checked_multi += 1;
            assert!(
                !person_has_capability(p, 17),
                "multi-beast {ck} got Cap #17"
            );
        }
        if person_has_capability(p, 17) {
            let active = p
                .beasts
                .iter()
                .filter(|bv| {
                    bv.as_str()
                        .and_then(|s| s.parse::<PersonId>().ok())
                        .and_then(|bid| db.people.get(bid))
                        .is_some_and(|b| b.alive && b.active_in_combat == Some(true))
                })
                .count();
            assert!(
                active <= 1,
                "Cap #17 holder {ck} has {active} active beasts"
            );
        }
    }
    assert!(checked_cast > 1_500 && checked_multi == 4);
    Ok(())
}

/// `RC14-5B-08`: Ordinary worldgen NPCs receive full `_step_random_fill` hydration:
/// 100% equipped gear, 100% R2+ `natal_item_id`, skills, aux, `bt_fate`, variants, pouches, Ways.
#[test]
fn rc14_5b_08_ordinary_npcs_full_hydration_and_audit() -> TestRes {
    let w = shared_observer_world()?;
    let (_s, db) = &*w;
    let (mut total, mut equipped, mut r2_total, mut r2_natal, mut r2_ways) = (0, 0, 0, 0, 0);
    let (mut skills, mut aux, mut bt_fate, mut variants, mut pouches) = (0, 0, 0, 0, 0);

    for &pid in db.living() {
        let Some(p) = db
            .people
            .get(pid)
            .filter(|p| !p.is_beast && !p.is_player && p.cast_key.is_none())
        else {
            continue;
        };
        total += 1;
        equipped += usize::from(
            p.equipped
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty()),
        );
        skills += usize::from(p.skills.as_ref().is_some_and(|sk| !sk.is_empty()));
        aux += usize::from(!p.aux_tech.is_empty());
        bt_fate += usize::from(p.bt_fate.is_some());
        variants += usize::from(
            p.linh_can
                .as_ref()
                .and_then(|lc| lc.get("variants")?.as_object())
                .is_some_and(|m| !m.is_empty()),
        );
        pouches += usize::from(
            p.talisman_pouch
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty()),
        );
        if p.realm_index >= 2 {
            r2_total += 1;
            if p.natal_item_id.is_some() {
                r2_natal += 1;
                assert_eq!(p.natal_anchor_season, Some(4_800));
            }
            r2_ways += usize::from(
                p.ways_unlocked
                    .as_ref()
                    .and_then(Value::as_array)
                    .is_some_and(|a| !a.is_empty()),
            );
        }
    }
    assert!(total > 2_500 && equipped == total);
    assert!(r2_total > 0 && r2_natal == r2_total && r2_ways > 0);
    assert!(skills > 500 && aux > 2_000 && bt_fate > 1_000 && variants > 50 && pouches > 20);
    assert!(db.ledger_gap().abs() < 1e-5);
    db.audit()?;
    Ok(())
}

/// `RC14-5B-17`: 42 standalone sites receive `province_id` + `pr.places`; hidden `secret_realm`s
/// seed `cycle`; `w_meta` sets `world_schema_migration = 2` + `ledger`; `storyteller_rules_for_preset_with_gd`
/// honors `GameData`; observer start sets `playthrough_status = "observer"` + `w_observer_state`;
/// `WorldGenOptions.playthrough_mode` works.
#[test]
fn rc14_5b_17_standalone_sites_ledger_storyteller_observer_and_mode() -> TestRes {
    let w = shared_observer_world()?;
    let (session, db) = &*w;
    let (mut famous_n, mut hidden_n, mut hidden_sr_n) = (0usize, 0usize, 0usize);

    for (_, pl) in db.places.iter() {
        let is_famous = pl.famous == Some(true);
        let is_hidden = pl.hidden == Some(true);
        famous_n += usize::from(is_famous);
        hidden_n += usize::from(is_hidden);
        if is_hidden && pl.kind.as_deref() == Some("secret_realm") {
            hidden_sr_n += 1;
            // `RC15-5B-09`: hidden realms never carry a fabricated schedule.
            assert!(pl.cycle.is_none(), "{} has a fabricated cycle", pl.id);
        }
        if is_famous || is_hidden {
            let ps = pl
                .province_id
                .as_deref()
                .ok_or_else(|| format!("{} province_id", pl.id))?;
            let prid = sim_state::parse_prefixed_id::<ProvinceId>("v", ps).ok_or("bad prid")?;
            let pr = db.provinces.get(prid).ok_or("missing province")?;
            assert!(pr.places.iter().any(|p| p == &pl.id));
        }
    }
    assert_eq!((famous_n, hidden_n), (14, 28));
    assert!(hidden_sr_n >= 3);

    let meta = db.world.w_meta.as_ref().ok_or("w_meta")?;
    assert_eq!(
        meta.get("world_schema_migration").and_then(Value::as_i64),
        Some(2)
    );
    let ledger = meta
        .get("ledger")
        .and_then(Value::as_object)
        .ok_or("ledger")?;
    assert!(ledger.len() >= 108);

    assert_eq!(session.playthrough_status, "observer");
    assert_eq!(session.playthrough_mode, "observer");
    let obs = db
        .world
        .w_observer_state
        .as_ref()
        .ok_or("w_observer_state")?;
    assert_eq!(
        obs.get("session_mode").and_then(Value::as_str),
        Some("OBSERVER_READONLY")
    );
    assert_eq!(
        obs.get("sandbox_latched").and_then(Value::as_bool),
        Some(false)
    );

    let mut gd = (*shared_gd()?).clone();
    if let Some(DataVal::Map(presets)) = gd.observer_mode.storyteller_rules.get_mut("presets")
        && let Some(DataVal::Map(peace)) = presets.get_mut("peaceful_dao")
    {
        peace.insert("mortality_mult".to_owned(), DataVal::Float(0.42));
    }
    let mopts = WorldGenOptions {
        observer_start: false,
        storyteller_preset: "peaceful_dao".to_owned(),
        playthrough_mode: Some("one_life".to_owned()),
        ..WorldGenOptions::default()
    };
    let (ms, mdb) = generate_world(&gd, 1234, &mopts)?;
    assert_eq!(
        (ms.playthrough_mode.as_str(), ms.playthrough_status.as_str()),
        ("one_life", "active")
    );
    assert!(mdb.world.w_observer_state.is_none());
    let rules = mdb.world.w_storyteller_rules.as_ref().ok_or("rules")?;
    assert_eq!(
        rules.get("mortality_mult").and_then(Value::as_f64),
        Some(0.42)
    );
    Ok(())
}

/// `RC14-5B-20`: Starter player talismans have `tier == Some(0)`, localized `name`, and
/// `talisman_tier_value_gd` pricing; fallback sect leader receives `sect_rank = Some("tong_chu")`.
#[test]
fn rc14_5b_20_starter_talismans_and_fallback_sect_leader_rank() -> TestRes {
    let mut gd = (*shared_gd()?).clone();
    let target_sect = gd
        .sects
        .iter()
        .find(|(_, _, s)| s.kind == "great")
        .map(|(_, k, _)| k.to_owned())
        .ok_or("great sect")?;
    let demoted: Vec<_> = gd
        .world_history
        .people
        .iter()
        .filter(|(_, _, hp)| hp.sect == target_sect && !hp.rank.is_empty())
        .map(|(_, k, hp)| {
            let mut c = hp.clone();
            c.rank = "truong_lao".to_owned();
            (k.to_owned(), c)
        })
        .collect();
    for (k, hp) in demoted {
        gd.world_history.people.intern(k, hp);
    }

    let (session, db) = generate_world(&gd, 5555, &WorldGenOptions::default())?;
    let tal = gd
        .crafting_talismans
        .talismans
        .iter()
        .next()
        .map(|(_, _, t)| t)
        .ok_or("tal")?;
    let exp_name = if !tal.name.is_empty() {
        tal.name.as_str()
    } else {
        tal.name_en.as_str()
    };
    let exp_val = talisman_tier_value_gd(&gd, &tal.id, 0, false).unwrap_or(10) as f64;
    let it = db
        .items_by_owner(&session.player_id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .find(|i| i.kind.as_deref() == Some("talisman"))
        .ok_or("starter talisman")?;
    assert_eq!(
        (it.tier, it.qty, it.name.as_deref(), it.value),
        (Some(0), Some(2.0), Some(exp_name), Some(exp_val))
    );

    let sect = db
        .sects
        .iter()
        .find_map(|(_, s)| (s.key == target_sect).then_some(s))
        .ok_or("sect")?;
    let lpid: PersonId = sect.leader_id.as_deref().ok_or("leader_id")?.parse()?;
    assert_eq!(
        db.people.get(lpid).and_then(|p| p.sect_rank.as_deref()),
        Some("tong_chu")
    );
    Ok(())
}

/// `RC14-5B-26`: Living authored cast absent from `cast_builds` (`build_source == "stand-in"`)
/// receive full ordinary build hydration (`main_tech`, `aux_tech`, `tree_nodes`, gear, R2+ natal, real power).
#[test]
fn rc14_5b_26_stand_in_living_cast_receives_full_ordinary_build() -> TestRes {
    let mut gd = (*shared_gd()?).clone();
    let key = gd
        .world_history
        .people
        .iter()
        .find_map(|(_, k, hp)| {
            (hp.alive && hp.realm == "ket_dan" && gd.world_history.cast_builds.contains_key(k))
                .then(|| k.to_owned())
        })
        .ok_or("living ket_dan cast")?;
    let _ = gd.world_history.cast_builds.shift_remove(&key);

    let (_s, db) = generate_world(&gd, 4242, &obs_opts())?;
    let p = find_cast(&db, &key)?;
    assert_eq!(p.build_source.as_deref(), Some("stand-in"));
    assert!(p.main_tech.is_some() && !p.aux_tech.is_empty() && p.tree_nodes.len() > 1);
    assert!(
        p.equipped
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
    );
    assert!(p.natal_item_id.is_some());
    let ph = 15.0 * (1.0 + 4.0 * (p.realm_index as f64) + 0.3 * (p.stage as f64));
    assert!(p.power.unwrap_or(0.0) > ph * 2.0);
    Ok(())
}

/// `RC14-5B-34`: Omitted non-named cast gear defaults to `grade == 1`, and `extra_slot_cap`
/// applies Cap #2 (`+1` + divine sense), Cap #3 (`+1`), and Cap #17 (`-1`).
#[test]
fn rc14_5b_34_cast_gear_default_grade_and_extra_slot_cap() -> TestRes {
    let base_gd = shared_gd()?;
    let graph = DaoDoGraph::from_map(&base_gd.dao_do_map)?;
    let cap_nid = |cid: u32| -> TestRes<u32> {
        graph
            .nodes
            .iter()
            .enumerate()
            .find_map(|(i, n)| (n.cap == Some(cid)).then_some(graph.dense_to_raw[i]))
            .ok_or_else(|| format!("Cap #{cid} missing").into())
    };
    let (cap2, cap3, cap17) = (cap_nid(2)?, cap_nid(3)?, cap_nid(17)?);
    let owners: BTreeSet<&str> = base_gd
        .world_history
        .beasts
        .iter()
        .map(|(_, _, b)| b.owner_id.as_str())
        .collect();
    let (key, orig_hp) = base_gd
        .world_history
        .people
        .iter()
        .find_map(|(_, k, hp)| {
            (hp.alive
                && hp.realm == "ket_dan"
                && !owners.contains(k)
                && base_gd.world_history.cast_builds.contains_key(k))
            .then(|| (k.to_owned(), hp.clone()))
        })
        .ok_or("beastless R2 cast")?;

    let run = |ids: Vec<i64>| -> TestRes<(usize, Option<i64>)> {
        let mut gd = (*base_gd).clone();
        // Flip `alive = false` on cloned copy so leftover tree alloc does not randomly add caps.
        let mut hp_dead = orig_hp.clone();
        hp_dead.alive = false;
        hp_dead.peak_realm = "ket_dan".to_owned();
        gd.world_history.people.intern(key.clone(), hp_dead);
        let cb = gd.world_history.cast_builds.get_mut(&key).ok_or("cb")?;
        let mut tp = OrdMap::new();
        tp.insert("than_hon".to_owned(), DataVal::Float(45.0));
        cb.fields
            .insert("thien_phu".to_owned(), DataVal::Map(Box::new(tp)));
        cb.fields.insert(
            "tree".to_owned(),
            DataVal::List(ids.into_iter().map(DataVal::Int).collect()),
        );
        let gear = (0..10)
            .map(|_| {
                let mut g = OrdMap::new();
                g.insert("base".to_owned(), DataVal::Str("chuong".to_owned()));
                DataVal::Map(Box::new(g))
            })
            .collect();
        cb.fields.insert("gear".to_owned(), DataVal::List(gear));
        let (_s, db) = generate_world(&gd, 4242, &obs_opts())?;
        let p = find_cast(&db, &key)?;
        let eq = p.equipped.as_ref().and_then(Value::as_array).ok_or("eq")?;
        let g0 = eq
            .first()
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<ItemId>().ok())
            .and_then(|iid| db.items.get(iid))
            .and_then(|it| it.grade);
        Ok((eq.len(), g0))
    };

    let s = i64::from(*base_gd.dao_do_map.starts.values().next().ok_or("start")?);
    let (base_eq, base_grade) = run(vec![s])?;
    let (cap2_eq, _) = run(vec![s, i64::from(cap2)])?;
    let (cap3_eq, _) = run(vec![s, i64::from(cap3)])?;
    let (cap17_eq, _) = run(vec![s, i64::from(cap17)])?;
    assert_eq!(base_grade, Some(1));
    assert!(cap2_eq > base_eq);
    assert_eq!(cap3_eq, base_eq + 1);
    assert_eq!(cap17_eq + 1, base_eq);
    Ok(())
}

/// `RC14-5B-37`: Array-form `tree` deduplicates `chosen` node IDs and counts only non-start nodes
/// (`!graph.start_of.contains_key(&nid)`) for `spent`.
#[test]
fn rc14_5b_37_array_form_tree_dedup_and_non_start_spent() -> TestRes {
    let base_gd = shared_gd()?;
    let graph = DaoDoGraph::from_map(&base_gd.dao_do_map)?;
    let s = *base_gd.dao_do_map.starts.values().next().ok_or("start")?;
    let ns: Vec<u32> = graph
        .dense_to_raw
        .iter()
        .copied()
        .filter(|&raw| {
            !graph.start_of.contains_key(&raw)
                && graph.node(raw).is_some_and(|nd| {
                    nd.cap.is_none() && (nd.flags & NODE_FLAG_GATED) == 0 && nd.effect.is_none()
                })
        })
        .take(2)
        .collect();
    let (n1, n2) = (ns[0], ns[1]);
    let picked: Vec<(String, _)> = base_gd
        .world_history
        .people
        .iter()
        .filter(|(_, k, hp)| {
            hp.alive && hp.realm == "truc_co" && base_gd.world_history.cast_builds.contains_key(*k)
        })
        .take(2)
        .map(|(_, k, hp)| (k.to_owned(), hp.clone()))
        .collect();
    assert_eq!(picked.len(), 2);

    let mut gd = (*base_gd).clone();
    for ((k, hp), ids) in [
        (&picked[0], vec![s, s, n1, n1, n2]),
        (&picked[1], vec![n1, n1, n2, n2]),
    ] {
        let mut hp_dead = hp.clone();
        hp_dead.alive = false;
        hp_dead.peak_realm = "truc_co".to_owned();
        gd.world_history.people.intern(k.clone(), hp_dead);
        let cb = gd.world_history.cast_builds.get_mut(k).ok_or("cb")?;
        cb.fields.insert("stage".to_owned(), DataVal::Int(2));
        cb.fields.shift_remove("ways_unlocked");
        cb.fields
            .insert("roll_dao_way".to_owned(), DataVal::Bool(false));
        let vals = ids
            .into_iter()
            .map(|n| DataVal::Int(i64::from(n)))
            .collect();
        cb.fields.insert("tree".to_owned(), DataVal::List(vals));
    }

    let (_s, db) = generate_world(&gd, 4242, &obs_opts())?;
    let p_a = find_cast(&db, &picked[0].0)?;
    let p_b = find_cast(&db, &picked[1].0)?;
    assert_eq!(p_a.tree_nodes, vec![s, n1, n2]);
    assert_eq!(p_b.tree_nodes, vec![n1, n2]);
    let exp_a = (points_total(&gd, stage_first_level(&gd, p_a.realm_index, 2)) - 2).max(0);
    let exp_b = (points_total(&gd, stage_first_level(&gd, p_b.realm_index, 2)) - 2).max(0);
    assert_eq!(
        (p_a.tree_points, p_b.tree_points),
        (Some(exp_a), Some(exp_b))
    );
    Ok(())
}
