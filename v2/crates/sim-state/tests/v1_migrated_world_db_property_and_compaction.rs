//! Wave 15 v1 Historical Test Migration `M21` (`sim-state`):
//! Migrated from 4 v1 GdUnit4 suites in `my-game-oracle/tests/unit/world/`:
//! - `world_db_index_test.gd` (randomized secondary-index property verification)
//! - `world_db_hardening_test.gd` (cyclic containment, malformed IDs, next_id, hook_dirty, events)
//! - `y1400_compaction_and_v3_test.gd` (22 tables, `_tech_defs`/`_tref` exact guard, dead stubs)
//! - `test_cycle15_perf_lvr_mdk.gd` (full `_sm`/`_td_sub`/`_ll_tk`/`_ev_tk` & JSON float hydration)

use serde_json::json;
use sim_core::{
    EventId, GodotPcg32, IdKey, ItemId, MAX_TABLE_ID, PersonId, PlaceId, ProvinceId, SectId,
    SimError, TieId,
};
use sim_data::{EventRecord, ItemRecord, PersonRecord, PlaceRecord, TieRecord};
use sim_state::{WORLD_DB_TABLES, WorldDb, import_godot_json_save, parse_prefixed_id};

fn brute_living(db: &WorldDb) -> Vec<PersonId> {
    db.people
        .iter()
        .filter_map(|(id, p)| p.alive.then_some(id))
        .collect()
}
fn brute_by_sect(db: &WorldDb, sect: SectId) -> Vec<PersonId> {
    let want = sect.to_string();
    db.people
        .iter()
        .filter_map(|(id, p)| {
            (p.alive && p.sect_id.as_deref() == Some(want.as_str())).then_some(id)
        })
        .collect()
}
fn brute_by_place(db: &WorldDb, place: PlaceId) -> Vec<PersonId> {
    let want = format!("l{}", place.get());
    db.people
        .iter()
        .filter_map(|(id, p)| {
            (p.alive && p.location_id.as_deref() == Some(want.as_str())).then_some(id)
        })
        .collect()
}
fn brute_by_province(db: &WorldDb, prov: ProvinceId) -> Vec<PersonId> {
    let want = format!("v{}", prov.get());
    db.people
        .iter()
        .filter_map(|(id, p)| {
            let pl: PlaceId = p
                .alive
                .then_some(p.location_id.as_deref())
                .flatten()
                .and_then(|s| parse_prefixed_id("l", s))?;
            (db.places.get(pl)?.province_id.as_deref() == Some(want.as_str())).then_some(id)
        })
        .collect()
}
fn brute_by_clan(db: &WorldDb, clan: &str) -> Vec<PersonId> {
    let want = clan.trim().to_lowercase();
    db.people
        .iter()
        .filter_map(|(id, p)| {
            (p.alive
                && !p.is_player
                && !p.is_beast
                && p.clan_id
                    .as_deref()
                    .is_some_and(|c| c.trim().to_lowercase() == want))
            .then_some(id)
        })
        .collect()
}
fn brute_items_by_owner(db: &WorldDb, owner: &str) -> Vec<ItemId> {
    db.items
        .iter()
        .filter_map(|(id, it)| (it.owner_id.as_deref() == Some(owner)).then_some(id))
        .collect()
}
fn brute_items_by_named(db: &WorldDb) -> Vec<ItemId> {
    db.items
        .iter()
        .filter_map(|(id, it)| {
            it.named
                .as_deref()
                .is_some_and(|s| !s.is_empty())
                .then_some(id)
        })
        .collect()
}
fn brute_ties_by_person(db: &WorldDb, person: PersonId) -> Vec<TieId> {
    let want = person.to_string();
    db.ties
        .iter()
        .filter_map(|(id, t)| (t.a == want || t.b == want).then_some(id))
        .collect()
}
fn brute_tie_by_pair(db: &WorldDb, a: PersonId, b: PersonId) -> Option<TieId> {
    let pair = (a.get().min(b.get()), a.get().max(b.get()));
    db.ties
        .iter()
        .filter_map(|(id, t)| {
            let pa = parse_prefixed_id::<PersonId>("p", &t.a)?;
            let pb = parse_prefixed_id::<PersonId>("p", &t.b)?;
            ((pa.get().min(pb.get()), pa.get().max(pb.get())) == pair).then_some(id)
        })
        .last()
}

struct IndexPools<'a> {
    people: &'a [PersonId],
    sects: &'a [SectId],
    places: &'a [PlaceId],
    provs: &'a [ProvinceId],
    clans: &'a [&'a str],
    owners: &'a [&'a str],
}

fn assert_all_indices_match_scans(db: &WorldDb, pools: &IndexPools<'_>, ctx: &str) {
    assert_eq!(db.living(), brute_living(db).as_slice(), "{ctx}: living");
    for &s in pools.sects {
        assert_eq!(
            db.by_sect(s),
            brute_by_sect(db, s).as_slice(),
            "{ctx}: by_sect {s}"
        );
    }
    for &pl in pools.places {
        assert_eq!(
            db.by_place(pl),
            brute_by_place(db, pl).as_slice(),
            "{ctx}: by_place {pl}"
        );
    }
    for &pr in pools.provs {
        assert_eq!(
            db.by_province(pr),
            brute_by_province(db, pr).as_slice(),
            "{ctx}: by_province {pr}"
        );
    }
    for &c in pools.clans {
        assert_eq!(
            db.by_clan(c),
            brute_by_clan(db, c).as_slice(),
            "{ctx}: by_clan {c}"
        );
    }
    for &o in pools.owners {
        assert_eq!(
            db.items_by_owner(o),
            brute_items_by_owner(db, o).as_slice(),
            "{ctx}: items_by_owner {o}"
        );
    }
    assert_eq!(
        db.items_by_named(),
        brute_items_by_named(db).as_slice(),
        "{ctx}: items_by_named"
    );
    for &p in pools.people {
        assert_eq!(
            db.ties_by_person(p),
            brute_ties_by_person(db, p).as_slice(),
            "{ctx}: ties_by_person {p}"
        );
    }
    for (idx, &a) in pools.people.iter().enumerate() {
        for &b in &pools.people[idx..] {
            assert_eq!(
                db.tie_by_pair(a, b),
                brute_tie_by_pair(db, a, b),
                "{ctx}: tie_by_pair ({a}, {b})"
            );
        }
    }
    let audit_res = db.audit();
    assert!(audit_res.is_ok(), "{ctx}: audit failed: {audit_res:?}");
}

#[test]
fn m21_randomized_secondary_indices_match_linear_scans_across_mutations_and_reloads() {
    let sects: Vec<SectId> = (1..=3).filter_map(SectId::from_u32).collect();
    let places: Vec<PlaceId> = (1..=4).filter_map(PlaceId::from_u32).collect();
    let provs: Vec<ProvinceId> = (1..=2).filter_map(ProvinceId::from_u32).collect();
    let clans = ["tieu", "Đỗ", "lam"];
    let owners = ["p1", "p2", "p3", "p4", "l1", "l2", "vault:s1"];

    for seed in 0..8_u64 {
        let mut rng = GodotPcg32::from_seed(0x4D21_0000_u64 ^ seed.wrapping_mul(4242));
        let mut db = WorldDb::new();
        for (idx, &pl) in places.iter().enumerate() {
            let pr = provs[idx % provs.len()];
            db.upsert_place(
                pl,
                PlaceRecord {
                    id: format!("l{}", pl.get()),
                    province_id: Some(format!("v{}", pr.get())),
                    ..PlaceRecord::default()
                },
            );
        }
        let mut people_pool: Vec<PersonId> = Vec::new();
        let mut item_pool: Vec<ItemId> = Vec::new();
        let mut tie_pool: Vec<TieId> = Vec::new();

        for _ in 0..10 {
            let raw = db.alloc_id("people");
            let pid = PersonId::from_u32(raw).expect("pid");
            let sect = sects[(rng.next_u32() as usize) % sects.len()];
            let pl = places[(rng.next_u32() as usize) % places.len()];
            let clan = clans[(rng.next_u32() as usize) % clans.len()];
            db.upsert_person(
                pid,
                PersonRecord {
                    id: pid.to_string(),
                    alive: true,
                    sect_id: Some(sect.to_string()),
                    location_id: Some(format!("l{}", pl.get())),
                    clan_id: Some(clan.to_owned()),
                    ..PersonRecord::default()
                },
            );
            people_pool.push(pid);
        }

        for step in 0..220_usize {
            let op = rng.next_u32() % 14;
            match op {
                0 => {
                    let raw = db.alloc_id("people");
                    let pid = PersonId::from_u32(raw).expect("pid");
                    let alive = !rng.next_u32().is_multiple_of(5);
                    let sect = (!rng.next_u32().is_multiple_of(3))
                        .then(|| sects[(rng.next_u32() as usize) % sects.len()].to_string());
                    let loc = Some(format!(
                        "l{}",
                        places[(rng.next_u32() as usize) % places.len()].get()
                    ));
                    let clan = (!rng.next_u32().is_multiple_of(2))
                        .then(|| clans[(rng.next_u32() as usize) % clans.len()].to_owned());
                    db.upsert_person(
                        pid,
                        PersonRecord {
                            id: pid.to_string(),
                            alive,
                            sect_id: sect,
                            location_id: loc,
                            clan_id: clan,
                            is_beast: rng.next_u32().is_multiple_of(7),
                            ..PersonRecord::default()
                        },
                    );
                    people_pool.push(pid);
                }
                1 if !people_pool.is_empty() => {
                    let pid = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    let alive = !rng.next_u32().is_multiple_of(2);
                    let _ = db.set_person_alive(pid, alive);
                }
                2 if !people_pool.is_empty() => {
                    let pid = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    let sect = (!rng.next_u32().is_multiple_of(3))
                        .then(|| sects[(rng.next_u32() as usize) % sects.len()]);
                    let _ = db.set_person_sect(pid, sect);
                }
                3 if !people_pool.is_empty() => {
                    let pid = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    let pl = (!rng.next_u32().is_multiple_of(4))
                        .then(|| places[(rng.next_u32() as usize) % places.len()]);
                    let _ = db.set_person_location(pid, pl);
                }
                4 if !people_pool.is_empty() => {
                    let pid = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    let clan = (!rng.next_u32().is_multiple_of(3))
                        .then(|| clans[(rng.next_u32() as usize) % clans.len()].to_owned());
                    let _ = db.set_person_clan(pid, clan);
                }
                5 if !people_pool.is_empty() => {
                    let target = if rng.next_u32().is_multiple_of(4) {
                        None
                    } else {
                        Some(people_pool[(rng.next_u32() as usize) % people_pool.len()])
                    };
                    let _ = db.try_switch_player(target);
                }
                6 if people_pool.len() > 6 => {
                    let idx = (rng.next_u32() as usize) % people_pool.len();
                    let pid = people_pool[idx];
                    if db.remove_person(pid).is_ok_and(|r| r.is_some()) {
                        people_pool.remove(idx);
                    }
                }
                7 => {
                    let pl = places[(rng.next_u32() as usize) % places.len()];
                    let pr = (!rng.next_u32().is_multiple_of(5))
                        .then(|| provs[(rng.next_u32() as usize) % provs.len()]);
                    let _ = db.set_place_province(pl, pr);
                }
                8 => {
                    let raw = db.alloc_id("items");
                    let iid = ItemId::from_u32(raw).expect("iid");
                    let owner = (!rng.next_u32().is_multiple_of(6))
                        .then(|| owners[(rng.next_u32() as usize) % owners.len()].to_owned());
                    let named = rng
                        .next_u32()
                        .is_multiple_of(4)
                        .then(|| format!("relic_{raw}"));
                    db.upsert_item(
                        iid,
                        ItemRecord {
                            id: iid.to_string(),
                            owner_id: owner,
                            named,
                            ..ItemRecord::default()
                        },
                    );
                    item_pool.push(iid);
                }
                9 if !item_pool.is_empty() => {
                    let iid = item_pool[(rng.next_u32() as usize) % item_pool.len()];
                    let owner = (!rng.next_u32().is_multiple_of(5))
                        .then(|| owners[(rng.next_u32() as usize) % owners.len()].to_owned());
                    let _ = db.set_item_owner(iid, owner);
                }
                10 if !item_pool.is_empty() => {
                    let idx = (rng.next_u32() as usize) % item_pool.len();
                    let iid = item_pool[idx];
                    if rng.next_u32().is_multiple_of(2) {
                        let named = rng
                            .next_u32()
                            .is_multiple_of(2)
                            .then(|| format!("named_{step}"));
                        let _ = db.set_item_named(iid, named);
                    } else if db.remove_item(iid).is_some() {
                        item_pool.remove(idx);
                    }
                }
                11 if people_pool.len() >= 2 => {
                    let raw = db.alloc_id("ties");
                    let tid = TieId::from_u32(raw).expect("tid");
                    let a = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    let b = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                    db.upsert_tie(
                        tid,
                        TieRecord {
                            id: tid.to_string(),
                            a: a.to_string(),
                            b: b.to_string(),
                            ..TieRecord::default()
                        },
                    );
                    tie_pool.push(tid);
                }
                12 if !tie_pool.is_empty() && people_pool.len() >= 2 => {
                    let idx = (rng.next_u32() as usize) % tie_pool.len();
                    let tid = tie_pool[idx];
                    if rng.next_u32().is_multiple_of(2) {
                        let a = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                        let b = people_pool[(rng.next_u32() as usize) % people_pool.len()];
                        let _ = db.set_tie_endpoints(tid, a.to_string(), b.to_string());
                    } else if db.remove_tie(tid).is_some() {
                        tie_pool.remove(idx);
                    }
                }
                _ => {
                    // Periodic serialization roundtrip rebuilds all 9 private secondary indices.
                    let encoded = rmp_serde::encode::to_vec(&db).expect("encode db");
                    db = rmp_serde::from_slice(&encoded).expect("decode db");
                }
            }
            if step % 10 == 0 || op == 13 {
                let pools = IndexPools {
                    people: &people_pool,
                    sects: &sects,
                    places: &places,
                    provs: &provs,
                    clans: &clans,
                    owners: &owners,
                };
                assert_all_indices_match_scans(
                    &db,
                    &pools,
                    &format!("seed {seed} step {step} op {op}"),
                );
            }
        }
        let pools = IndexPools {
            people: &people_pool,
            sects: &sects,
            places: &places,
            provs: &provs,
            clans: &clans,
            owners: &owners,
        };
        assert_all_indices_match_scans(&db, &pools, &format!("seed {seed} final"));
    }
}

#[test]
fn m21_cyclic_containment_id_hardening_hook_dirty_event_pruning_and_dead_bloat() {
    let mut db = WorldDb::new();
    let i1 = ItemId::from_u32(1).expect("i1");
    let i2 = ItemId::from_u32(2).expect("i2");
    let i3 = ItemId::from_u32(3).expect("i3");
    let i4 = ItemId::from_u32(4).expect("i4");
    let i5 = ItemId::from_u32(5).expect("i5");

    // Self-cycle (i1 -> i1), 2-cycle (i2 <-> i3), and 2-node chain (i4 -> i5 -> i4).
    for (id, owner) in [(i1, "i1"), (i2, "i3"), (i3, "i2"), (i4, "i5"), (i5, "i4")] {
        db.upsert_item(
            id,
            ItemRecord {
                id: id.to_string(),
                owner_id: Some(owner.to_owned()),
                ..ItemRecord::default()
            },
        );
    }
    assert_eq!(db.items_by_owner("i1"), &[i1]);
    assert_eq!(db.items_by_owner("i2"), &[i3]);
    assert_eq!(db.items_by_owner("i3"), &[i2]);
    db.rebuild_indices();
    db.audit().expect("cyclic containment audits cleanly");
    let encoded = rmp_serde::encode::to_vec(&db).expect("encode cyclic db");
    let decoded: WorldDb = rmp_serde::from_slice(&encoded).expect("decode cyclic db");
    assert_eq!(decoded.items_by_owner("i1"), &[i1]);
    assert_eq!(decoded.items_by_owner("i2"), &[i3]);
    decoded.audit().expect("decoded cyclic db audits cleanly");

    // Canonical prefixed ID parsing rejects signed, zero, and zero-padded forms.
    assert!(parse_prefixed_id::<PersonId>("p", "p1").is_some());
    assert!(parse_prefixed_id::<PersonId>("p", "p42").is_some());
    for bad in ["p0", "p-1", "p+1", "p007", "p", "q1", "p1a"] {
        assert!(
            parse_prefixed_id::<PersonId>("p", bad).is_none(),
            "must reject {bad}"
        );
    }

    // Preassigned numeric ID advances monotonic next_id without reuse.
    let mut id_db = WorldDb::new();
    let p5 = PersonId::from_u32(5).expect("p5");
    id_db.upsert_person(
        p5,
        PersonRecord {
            id: "p5".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    assert_eq!(id_db.alloc_id("people"), 6);
    assert_eq!(id_db.try_alloc_id("people"), Some(7));
    id_db.next_ids.insert("people".to_owned(), MAX_TABLE_ID);
    assert_eq!(id_db.try_alloc_id("people"), Some(MAX_TABLE_ID));
    assert_eq!(id_db.try_alloc_id("people"), None);

    // hook_dirty_people survives rebuild_indices and drains in sorted numeric order.
    let p1 = PersonId::from_u32(1).expect("p1");
    let p10 = PersonId::from_u32(10).expect("p10");
    let p2 = PersonId::from_u32(2).expect("p2");
    let mut hdb = WorldDb::new();
    hdb.mark_hook_dirty(p10);
    hdb.mark_hook_dirty(p2);
    hdb.mark_hook_dirty(p1);
    hdb.mark_hook_dirty(p2);
    hdb.rebuild_indices();
    assert_eq!(hdb.take_hook_dirty(), vec![p1, p2, p10]);
    assert!(hdb.take_hook_dirty().is_empty());

    // Event removal preserves tie cause payloads referencing the pruned event.
    let e1 = EventId::from_u32(1).expect("e1");
    let t1 = TieId::from_u32(1).expect("t1");
    hdb.upsert_event(
        e1,
        EventRecord {
            id: "e1".to_owned(),
            year: 1100,
            season: 0,
            text: "old".to_owned(),
            ..EventRecord::default()
        },
    );
    let cause_payload = json!({"kind": "event", "event": "e1", "detail": "slain_kin"});
    hdb.upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            soft: Some(json!({"dir": {"p1": {"cause": cause_payload}}})),
            ..TieRecord::default()
        },
    );
    assert!(hdb.remove_event(e1).is_some());
    assert!(hdb.events.get(e1).is_none());
    let tie = hdb.ties.get(t1).expect("tie preserved");
    assert_eq!(
        tie.soft.as_ref().expect("soft")["dir"]["p1"]["cause"]["event"],
        json!("e1")
    );

    // Dead-bloat isolation: 300 living + 900 dead keeps living() exact and audit clean.
    let mut bloat = WorldDb::new();
    for i in 1..=1_200_u32 {
        let pid = PersonId::from_u32(i).expect("pid");
        bloat.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                alive: i <= 300,
                sect_id: Some("s1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    assert_eq!((bloat.people.len(), bloat.living().len()), (1_200, 300));
    assert_eq!(bloat.by_sect(SectId::from_u32(1).expect("s1")).len(), 300);
    bloat.audit().expect("bloated world audit clean");
}

#[test]
fn m21_lossless_v3_compaction_dead_stubs_tref_guard_and_json_float_hydration() {
    assert_eq!(
        WORLD_DB_TABLES.len(),
        22,
        "WorldDB must remain strictly 22 tables"
    );

    let tree_nodes_b64 = "AQACAAEERyM=";
    let raw = json!({
        "version": 3,
        "seed": "73",
        "rng_state": "73",
        "rng_seed": "73",
        "year": 1220,
        "season": 1,
        "player_id": "",
        "db": {
            "_td_shared": [{ "tier": 2, "tech_kind": "main", "layers": 12 }],
            "_td_sub": [
                [{"ability_id": "a_slash", "unlock_layer": 1}, {"ability_id": "a_guard", "unlock_layer": 3}],
                [{"stat": "attack_pct", "value": 10.0}],
                ["kim", "hoa"]
            ],
            "_tech_defs": {
                "shared_t": {
                    "name": "Shared Canon",
                    "_s": 0,
                    "_ab": 0,
                    "_bn": 1,
                    "_nm": 2,
                    "passives": [],
                    "seal_clusters": [],
                    "origin": "ancient_sect_alpha"
                }
            },
            "_ll_tk": ["l_grand_hall", "s_azure_peak", "core_stage"],
            "_ev_tk": ["breakthrough", "history.breakthrough", "year,season,actor_name", "actor"],
            "tables": {
                "people": {
                    "p1": {
                        "id": "p1",
                        "name": "Hero One",
                        "alive": true,
                        "_sm": 197.0,
                        "realm_index": 2,
                        "stage": 1,
                        "tree_nodes": tree_nodes_b64,
                        "thien_phu": [60, 55, 50, 45, 70, 40],
                        "npc_traits": { "personality": ["calm"], "_nm": 31.0 },
                        "linh_can": { "elements": { "kim": 80.0 }, "_lm": 7.0 },
                        "agent": { "_am": 511.0 },
                        "techniques": {
                            "shared_t": 5.0,
                            "proc_t1": {
                                "def": { "name": "Crimson Art", "_ab": 0, "_bn": 1, "_nm": 2 },
                                "_tf": 15.0,
                                "layer": 3
                            }
                        },
                        "life_ledger": [
                            [1205.0, 1.0, 0.0, "e1", 0.0, 1.0, 2.0, "", "", ""]
                        ]
                    },
                    "p2": {
                        "id": "p2",
                        "name": "Ancient Dead Stub",
                        "alive": false,
                        "_sm": 275.0,
                        "realm_index": 2,
                        "born_year": 1100,
                        "death_year": 1160,
                        "ever_joined_sect": true,
                        "breakthrough_ages": { "1": 40 },
                        "co_parent_id": "p9",
                        "dao_lineage_id": "lin_1"
                    },
                    "p3": {
                        "id": "p3",
                        "name": "Dead Cast Legend",
                        "alive": false,
                        "_sm": 512,
                        "realm_index": 3,
                        "death_year": 1150,
                        "cast_key": "hero_legend",
                        "authored_rank": "noi_mon",
                        "memories": [[1120, 0, "duel_win", "e1"]],
                        "life_ledger": [
                            {"y": 1110, "sn": 0, "kind": "sect_elder", "sect_id": "s2"},
                            {"y": 1115, "sn": 1, "kind": "lineage_founded", "detail": "clan:do"},
                            {"y": 1125, "sn": 2, "kind": "relic_forged", "item_name": "Thiên Kiếm"}
                        ]
                    }
                },
                "items": {
                    "i1": {
                        "id": "i1",
                        "owner_id": "p1",
                        "_tref": "shared_t",
                        "_tm": 1023
                    },
                    "i2": {
                        "id": "i2",
                        "owner_id": "p1",
                        "_tref": "shared_t",
                        "_tm": 2047
                    }
                },
                "events": {
                    "e1": {
                        "id": "e1",
                        "_ty": 0,
                        "year": 1205,
                        "season": 1,
                        "people": ["p1"],
                        "places": ["l_grand_hall"],
                        "_dt": 3,
                        "data": {
                            "_tk": 1,
                            "_nf": 7,
                            "_er": 5,
                            "_tp_i": 2,
                            "_rf_i": 3,
                            "text_params": { "actor": "Hero One" },
                            "refs": {}
                        }
                    }
                }
            },
            "next_id": { "people": 10, "items": 10, "events": 10 }
        }
    });

    let bytes = serde_json::to_vec(&raw).expect("serialize fixture");
    let imported = import_godot_json_save(&bytes).expect("import compacted v3 fixture");
    assert!(imported.report.unconsumed_paths.is_empty());

    let pid = |n| PersonId::from_u32(n).expect("pid");
    let iid = |n| ItemId::from_u32(n).expect("iid");
    let p1 = imported.db.people.get(pid(1)).expect("p1");
    assert_eq!(p1.created_by.as_deref(), Some("worldgen"));
    assert_eq!(p1.gender.as_deref(), Some("male"));
    assert_eq!(p1.sect_rank.as_deref(), Some("noi_mon"));
    assert_eq!(p1.home_id.as_deref(), Some(""));
    assert_eq!(p1.tree_nodes, vec![1, 2, 1025, 9031]);
    assert_eq!(p1.thien_phu.as_ref().expect("tp").ngo_tinh, 60.0);
    let shared_tv = p1.techniques.get("shared_t").expect("shared_t");
    assert_eq!(shared_tv.layer, Some(5));
    let shared_def = shared_tv.def.as_ref().expect("shared_def");
    assert_eq!(
        (shared_def.abilities.len(), shared_def.bonuses.len()),
        (2, 1)
    );
    assert_eq!(shared_def.names, vec!["kim", "hoa"]);
    let proc_tv = p1.techniques.get("proc_t1").expect("proc_t1");
    assert_eq!(proc_tv.def.as_ref().expect("proc_def").tech_id, "proc_t1");
    let ll0 = &p1.life_ledger[0];
    assert_eq!(ll0["kind"], json!("breakthrough"));
    assert_eq!(ll0["place_id"], json!("l_grand_hall"));
    assert_eq!(ll0["sect_id"], json!("s_azure_peak"));
    assert_eq!(ll0["detail"], json!("core_stage"));

    let p2 = imported.db.people.get(pid(2)).expect("p2");
    assert_eq!(
        (p2.compacted, p2.level, p2.born_year),
        (Some(true), 21, Some(1100))
    );
    assert_eq!(p2.tree_baseline.as_deref(), Some("v5"));
    assert!(p2.tree_nodes.is_empty());
    assert_eq!(p2.ever_joined_sect, Some(true));
    assert_eq!(p2.co_parent_id.as_deref(), Some("p9"));
    assert_eq!(p2.dao_lineage_id.as_deref(), Some("lin_1"));
    assert_eq!(p2.death_cause.as_deref(), Some("Thọ nguyên cạn kiệt"));
    assert_eq!(p2.has_ledger_or_biography_milestone, Some(true));

    let p3 = imported.db.people.get(pid(3)).expect("p3");
    assert_eq!(p3.cast_compacted, Some(true));
    assert_eq!(p3.sect_id.as_deref(), Some("s2"));
    assert_eq!(p3.sect_rank.as_deref(), Some("truong_lao"));
    assert_eq!(p3.authored_rank.as_deref(), Some(""));
    assert_eq!(p3.milestone_founded_clan, Some(true));
    assert_eq!(p3.signature_forged_item_name.as_deref(), Some("Thiên Kiếm"));
    assert_eq!(p3.memories.len(), 1);
    assert_eq!(p3.memories[0]["kind"], json!("duel_win"));

    let i1 = imported.db.items.get(iid(1)).expect("i1");
    let i2 = imported.db.items.get(iid(2)).expect("i2");
    assert_eq!(
        i1.origin, None,
        "_tm without origin bit must never synthesize origin"
    );
    assert_eq!(i2.origin, Some(json!("ancient_sect_alpha")));
    assert_eq!(i1.name.as_deref(), Some("Shared Canon"));

    let e1 = imported
        .db
        .events
        .get(EventId::from_u32(1).expect("e1"))
        .expect("e1");
    assert_eq!(e1.event_type.as_deref(), Some("breakthrough"));
    assert_eq!(e1.text_key.as_deref(), Some("history.breakthrough"));
    let edata = e1.data.as_ref().expect("e1.data");
    assert_eq!(
        (&edata["news"], &edata["chronicle"]),
        (&json!(true), &json!(true))
    );
    assert_eq!(
        (&edata["a"], &edata["place"]),
        (&json!("p1"), &json!("l_grand_hall"))
    );
    assert_eq!(edata["text_params"]["year"], json!(1205));
    assert_eq!(edata["text_params"]["actor_name"], json!("Hero One"));
    assert_eq!(edata["refs"]["actor"], json!("Hero One"));

    // Full rmp_serde roundtrip preserves dead stubs, hydrated fields, next_ids, and secondary indices.
    let rt_bytes = rmp_serde::encode::to_vec(&imported.db).expect("encode db");
    let rt_db: WorldDb = rmp_serde::from_slice(&rt_bytes).expect("decode db");
    rt_db.audit().expect("roundtrip audit");
    assert_eq!(rt_db.living(), imported.db.living());
    assert_eq!(rt_db.people.next_id(), imported.db.people.next_id());
    assert_eq!(rt_db.items.next_id(), imported.db.items.next_id());
    assert_eq!(rt_db.people.get(pid(2)).expect("p2").compacted, Some(true));

    // Mismatched table key vs record.id fails closed on both JSON import and WorldDb::deserialize.
    let bad_key = json!({
        "version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1",
        "year": 1, "season": 0, "player_id": "",
        "db": { "tables": { "items": { "i1": { "id": "i9999", "owner_id": "p1" } } }, "next_id": {} }
    });
    assert!(matches!(
        import_godot_json_save(&serde_json::to_vec(&bad_key).expect("ser")),
        Err(SimError::SaveCorrupt { .. })
    ));
    let mut bad_db = WorldDb::new();
    bad_db.items.insert_with_id(
        ItemId::from_u32(1).expect("i1"),
        ItemRecord {
            id: "i9999".to_owned(),
            owner_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    );
    let bad_mp = rmp_serde::encode::to_vec(&bad_db).expect("encode bad_db");
    assert!(rmp_serde::from_slice::<WorldDb>(&bad_mp).is_err());
}
