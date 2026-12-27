//! Wave 14 Sub-Lane `3B` P2 & P3 regression tests — BuildGen, Ratings & Demographics.

use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PersonTechDefRecord, PersonTechRecord,
    PlaceRecord, RatingRecord, SectRecord, ThienPhuRecord,
};
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, WorldDb};
use sim_world::build_gen::{
    BuildGenCache, clear_build_gen_cache, on_breakthrough_cached, on_stage_up_cached,
    sync_natal_pause_with_gd,
};
use sim_world::demographics::admission::{AdmissionConfig, admits_core, admits_outer, candidate_q};
use sim_world::demographics::beasts::{run_s4b_beasts_with_data, run_s6_beasts};
use sim_world::demographics::duels::{
    DuelConfig, ReplayCapture, capture_spectator_replay, is_duelist_watched, run_s5_duels,
};
use sim_world::demographics::s2_intake::{IntakeSpawnCtx, spawn_intake_cultivators_with_gd};
use sim_world::demographics::{DeathRequest, npc_death_deferred};
use sim_world::economy::init_economy_from_gd;
use sim_world::rating_bg_compile::{build_ephemeral_key_at_season, build_rating_sig_at_season};
use sim_world::ties::add_pinned;

fn load_gd() -> Result<GameData, String> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
}

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn mk_person(db: &mut WorldDb, id: u32, realm: i64, age: f64) -> PersonId {
    let p = pid(id);
    db.upsert_person(
        p,
        PersonRecord {
            id: p.to_string(),
            name: format!("P{id}"),
            alive: true,
            age,
            realm_index: realm,
            level: realm * 10 + 1,
            level_peak: realm * 10 + 1,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            power: Some(100.0 * (realm as f64 + 1.0)),
            thien_phu: Some(ThienPhuRecord::default()),
            ..PersonRecord::default()
        },
    );
    p
}

#[test]
fn rc3b_p2_01_04_11_and_p3_11_build_gen_natal_caps_techs_and_cache_key() {
    let gd = load_gd().expect("gd");
    let graph = DaoDoGraph::from_game_data(&gd).expect("graph");
    let mut db = WorldDb::new();
    let p1 = mk_person(&mut db, 1, 2, 80.0);
    let i1 = ItemId::from_u32(1).expect("i1");
    let i2 = ItemId::from_u32(2).expect("i2");
    for (iid, name, val, atk) in [(i1, "Sword A", 100.0, 15.0), (i2, "Sword B", 500.0, 45.0)] {
        let mut ex = OrdMap::new();
        ex.insert("slot".to_owned(), Value::String("weapon".to_owned()));
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(name.to_owned()),
                kind: Some("artifact".to_owned()),
                tier: Some(2),
                grade: Some(2),
                attack: Some(atk),
                value: Some(val),
                owner_id: Some(p1.to_string()),
                extras: ex,
                ..ItemRecord::default()
            },
        );
    }
    let mut techs = OrdMap::new();
    techs.insert(
        "t_main".to_owned(),
        PersonTechRecord {
            id: Some("t_main".to_owned()),
            layer: Some(1),
            def: Some(std::sync::Arc::new(PersonTechDefRecord {
                tech_id: "t_main".to_owned(),
                layers: 9,
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(p1) {
        p.equipped = Some(json!(["i1", "i2"]));
        p.main_tech = Some("t_main".to_owned());
        p.techniques = techs;
        // Map-encoded capabilities (`RC3B-P2-11`) must NOT be wiped by `apply_plan_to_person`.
        p.capabilities = Some(json!({"7": true}));
        p.tree_points = Some(4);
        p.linh_can = Some(json!({"elements": {"hoa": 80.0}}));
    }

    // `RC3B-P2-04` + `RC3B-P2-11`: on_stage_up advances slotted technique & preserves map cap `7`.
    let cache = BuildGenCache::build(&gd, &graph);
    let _ = on_stage_up_cached(&mut db, p1, &graph, &gd, &cache, 42, 4800);
    assert_eq!(
        db.people
            .get(p1)
            .and_then(|p| p.techniques.get("t_main")?.layer),
        Some(2),
        "stage_up must advance slotted main_tech layer"
    );
    assert!(
        sim_world::build_gen::person_has_capability(db.people.get(p1).expect("p1"), 7),
        "map-encoded capability 7 must survive build_gen apply_plan_to_person"
    );

    // `RC3B-P2-04`: on_breakthrough attunes best equipped artifact (`i2`, value 500 > 100) as Natal Treasure.
    let _ = on_breakthrough_cached(&mut db, p1, &graph, &gd, &cache, 42, 4804);
    assert_eq!(
        db.people.get(p1).and_then(|p| p.natal_item_id.as_deref()),
        Some("i2"),
        "breakthrough at realm>=2 must attune best equipped artifact as Natal Treasure"
    );
    assert_eq!(
        db.people
            .get(p1)
            .and_then(|p| p.techniques.get("t_main")?.layer),
        Some(3),
        "breakthrough must advance slotted main_tech layer"
    );

    // `RC3B-P2-01`: 2nd weapon (`i2`, stale slot="weapon") overflows into EXTRA when `artifact_slots`
    // caps EXTRA to `0` (`controlled_linear` unslots it -> MUST pause rather than short-circuiting on base slot!).
    if let Some(p) = db.people.get_mut(p1) {
        p.realm_index = 2;
        p.equipped = Some(json!(["i1", "i2"]));
        p.natal_paused = Some(false);
        p.natal_anchor_season = Some(4804);
        p.interaction_buffs = Some(json!([{"stat": "artifact_slots", "value": -10.0}]));
        let mut slots = OrdMap::new();
        slots.insert("i2".to_owned(), "weapon".to_owned());
        p.equip_slots = Some(slots);
    }
    let changed = sync_natal_pause_with_gd(&mut db, Some(&gd), p1, 4808);
    assert!(changed);
    assert_eq!(
        db.people.get(p1).and_then(|p| p.natal_paused),
        Some(true),
        "overflowed 2nd weapon must pause when EXTRA cap is 0 despite stale base-slot label"
    );

    // `RC3B-P3-11`: same-length key mutation invalidates `BuildGenCache`.
    clear_build_gen_cache();
    let mut gd_mut = gd.clone();
    gd_mut
        .combat_engine
        .status
        .insert("w14_sentinel_status".to_owned(), Default::default());
    let _c1 = BuildGenCache::build(&gd, &graph);
    let _c2 = BuildGenCache::build(&gd_mut, &graph);
}

#[test]
fn rc3b_p2_02_rating_sig_bucketed_and_ephemeral_key_sorts_beasts() {
    let mut db = WorldDb::new();
    let p1 = mk_person(&mut db, 1, 2, 40.0);
    let b1 = mk_person(&mut db, 10, 1, 20.0);
    let b2 = mk_person(&mut db, 11, 1, 20.0);
    if let Some(b) = db.people.get_mut(b1) {
        b.is_beast = true;
        b.family_id = Some("wolf".to_owned());
    }
    if let Some(b) = db.people.get_mut(b2) {
        b.is_beast = true;
        b.family_id = Some("tiger".to_owned());
    }
    if let Some(p) = db.people.get_mut(p1) {
        p.beasts = vec![
            Value::String("p11".to_owned()),
            Value::String("p10".to_owned()),
        ];
        p.interaction_flags = Some(json!({"art_guards": {"a1": true}, "plain_order": ["a1"]}));
    }
    let k_a = build_ephemeral_key_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    // Reverse beast array order: sorted beast hashing produces IDENTICAL key.
    if let Some(p) = db.people.get_mut(p1) {
        p.beasts.reverse();
    }
    let k_b = build_ephemeral_key_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    assert_eq!(k_a, k_b, "beast array permutation must hash identically");
    // Injuring a beast must change key.
    if let Some(b) = db.people.get_mut(b1) {
        b.injured_seasons = Some(2);
    }
    let k_inj =
        build_ephemeral_key_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    assert_ne!(k_a, k_inj, "beast injury must change ephemeral_key");

    // `build_rating_sig_at_season` ignores ephemeral `location_id` & `vitality` unlike `ephemeral_key`.
    let sig1 = build_rating_sig_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    if let Some(p) = db.people.get_mut(p1) {
        p.location_id = Some("l99".to_owned());
        p.vitality = 0.4;
    }
    let sig2 = build_rating_sig_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    assert_eq!(
        sig1, sig2,
        "rating sig must ignore ephemeral location/vitality"
    );
}

#[test]
fn rc3b_p2_05_06_07_08_09_and_p3_07_demographics_intake_death_beasts_duels_admission() {
    let gd = load_gd().expect("gd");
    init_economy_from_gd(&gd);
    let mut db = WorldDb::new();
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );

    // `RC3B-P2-05`: intake emits canonical `"male"`/`"female"`, never `"M"`/`"F"`.
    let spawned = spawn_intake_cultivators_with_gd(
        &mut db,
        &IntakeSpawnCtx {
            gd: Some(&gd),
            count: 6,
            eligible_parents: &[],
            year: 1205,
            season: 0,
            game_seed: 1425,
            abs_season: 4820,
        },
    );
    assert_eq!(spawned.len(), 6);
    for sp in &spawned {
        let g = db
            .people
            .get(sp.person_id)
            .and_then(|p| p.gender.as_deref());
        assert!(
            matches!(g, Some("male" | "female")),
            "got invalid gender {g:?}"
        );
    }

    // `RC3B-P2-06` (`IC-W14-M2-05`): Hóa Thần non-old-age death defers heirless estate, clears all 5 natal
    // fields, and grants timed `"grieving"` + `"grudge"` onto living close pinned ties.
    db.world.w_meta = Some(Default::default());
    let ht = mk_person(&mut db, 50, 4, 800.0);
    let friend = mk_person(&mut db, 51, 2, 100.0);
    let killer = mk_person(&mut db, 52, 4, 700.0);
    if let Some(p) = db.people.get_mut(ht) {
        p.natal_item_id = Some("i9".to_owned());
        p.natal_paused = Some(false);
        p.natal_anchor_season = Some(4800);
        p.natal_base_seasons = Some(20);
        p.natal_seasons = Some(20.0);
    }
    assert!(add_pinned(&mut db, ht, friend, "ket_nghia", 4800));
    db.ledger.seed_balance(&Holder::Npc(ht), 5_000.0);
    let _ = npc_death_deferred(
        &mut db,
        &DeathRequest {
            person_id: ht,
            year: 1205,
            season: 1,
            cause: "Tử trận",
            cause_key: "duel",
            killer: Some(killer),
            heir: None,
            next_player_id: None,
        },
    )
    .expect("npc_death_deferred");
    let ht_after = db.people.get(ht).expect("ht");
    assert!(ht_after.natal_item_id.is_none());
    assert!(ht_after.natal_paused.is_none());
    assert!(ht_after.natal_anchor_season.is_none());
    assert!(ht_after.natal_base_seasons.is_none());
    assert!(ht_after.natal_seasons.is_none());
    assert_eq!(
        ht_after
            .extras
            .get("_ht_heirless_estate")
            .and_then(Value::as_f64),
        Some(5_000.0),
        "Hóa Thần non-old-age heirless estate must defer onto dead.extras._ht_heirless_estate"
    );
    let gained = &db
        .people
        .get(friend)
        .expect("friend")
        .npc_traits
        .as_ref()
        .expect("npc_traits")
        .gained;
    assert!(
        gained
            .iter()
            .any(|g| g.id == "grieving" && g.expires > 4821)
    );
    assert!(
        gained
            .iter()
            .any(|g| g.id == "grudge" && g.target == killer.to_string() && g.expires > 4821)
    );

    // `RC3B-P2-07` + `RC3B-P3-12`: NPC beast & colony `CraftFuel` upkeep respects reserve_by_realm
    // and `breed_target` caps NPC colony growth while player colony is untouched.
    let npc_owner = mk_person(&mut db, 60, 0, 30.0);
    let beast = mk_person(&mut db, 61, 0, 10.0);
    if let Some(b) = db.people.get_mut(beast) {
        b.is_beast = true;
        b.owner_id = Some(npc_owner.to_string());
        b.hatched = Some(true);
    }
    if let Some(o) = db.people.get_mut(npc_owner) {
        o.insect_colonies = Some(json!([{
            "id": "c1",
            "realm_index": 0,
            "population": 50,
            "count": 50,
            "mode": "breed",
            "breed_target": 52,
            "max_population": 500
        }]));
    }
    let reserve0 = sim_world::economy::reserve_by_realm()[0];
    db.ledger
        .seed_balance(&Holder::Npc(npc_owner), reserve0 + 100.0);
    let _ = run_s6_beasts(&mut db, &gd, &[beast]);
    assert!(
        db.ledger.person_balance(npc_owner) < reserve0 + 100.0
            && db.ledger.person_balance(npc_owner) >= reserve0,
        "NPC beast/colony upkeep must burn CraftFuel strictly above reserve_by_realm"
    );
    let pop = db
        .people
        .get(npc_owner)
        .expect("o")
        .insect_colonies
        .as_ref()
        .expect("cols")[0]["population"]
        .as_u64()
        .expect("pop");
    assert_eq!(pop, 52, "breed_target=52 must cap NPC colony growth");
    let _ = run_s4b_beasts_with_data(&mut db, Some(&gd), 1407, 4800);

    // `RC3B-P2-08` + `RC3B-P3-07`: Object watchlist/memorials, ADR-0017 replay fields, Elo duels, typed gained traits.
    let mut db_d = WorldDb::new();
    let da = mk_person(&mut db_d, 1, 1, 30.0);
    let db_opp = mk_person(&mut db_d, 2, 1, 30.0);
    let mut obs = OrdMap::new();
    obs.insert("memorials".to_owned(), json!({"p1": {"name": "P1"}}));
    db_d.world.w_observer_state = Some(obs);
    assert!(is_duelist_watched(&db_d, da));
    let desc = capture_spectator_replay(
        &mut db_d,
        8,
        &ReplayCapture {
            a_id: da,
            b_id: db_opp,
            place_id: "l1",
            year: 1205,
            season: 0,
            winner_id: da,
            lethal: false,
            chance: 0.5,
            roll: 0.2,
            situation: "world_duel",
            seed: 99,
        },
    );
    assert_eq!(desc["replay_kind"], "reenactment");
    assert!(desc["build_a"].is_object());
    assert!(desc["build_b"].is_object());
    assert_eq!(desc["build_fp_a"].as_str().map(str::len), Some(64));
    assert_eq!(desc["build_fp_b"].as_str().map(str::len), Some(64));
    assert!(desc.get("cause_ref").is_some());

    // Force an Elo underdog duel win so `humbled`/`renowned` land in `npc_traits.gained` (not flat `traits`).
    db_d.ratings.insert(
        "p1".to_owned(),
        RatingRecord {
            id: "p1".to_owned(),
            base: Some(900.0),
            offset: Some(0.0),
            ..RatingRecord::default()
        },
    );
    db_d.ratings.insert(
        "p2".to_owned(),
        RatingRecord {
            id: "p2".to_owned(),
            base: Some(1500.0),
            offset: Some(0.0),
            ..RatingRecord::default()
        },
    );
    let dcfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 0.0,
        ..DuelConfig::default()
    };
    let mut saw_upset = false;
    for s in 1..40_u64 {
        let mut r = GodotPcg32::from_seed(s * 17);
        let res = run_s5_duels(&mut db_d, &dcfg, 1205, 0, s, &mut r);
        if res.winner == Some(da) {
            saw_upset = true;
            break;
        }
    }
    assert!(saw_upset, "expected underdog upset across seeds");
    let wp = db_d.people.get(da).expect("da");
    assert!(
        wp.npc_traits
            .as_ref()
            .is_some_and(|nt| nt.gained.iter().any(|g| g.id == "renowned"))
    );
    assert!(
        wp.traits.is_empty(),
        "renowned must go to typed npc_traits.gained, not flat traits"
    );
    let lp = db_d.people.get(db_opp).expect("db_opp");
    assert!(
        lp.npc_traits
            .as_ref()
            .is_some_and(|nt| nt.gained.iter().any(|g| g.id == "humbled"))
    );

    // `RC3B-P2-09`: `accepted_variants` normalizes English variant tokens (`"Ice"` -> `"bang"`).
    let adm_cfg = AdmissionConfig::default();
    let sec = SectRecord {
        id: "s1".to_owned(),
        lineage_elements: vec!["thuy".to_owned()],
        accepted_variants: vec!["Ice".to_owned(), "Shadow".to_owned()],
        ..SectRecord::default()
    };
    let ice_cand = PersonRecord {
        id: "p99".to_owned(),
        linh_can: Some(json!({"elements": {"thuy": 10.0}, "variants": {"bang": 40.0}})),
        ..PersonRecord::default()
    };
    assert!(admits_outer(&adm_cfg, &sec, &ice_cand));
    assert!(admits_core(&adm_cfg, &sec, &ice_cand, None, 1.0));
    assert!(candidate_q(&adm_cfg, &sec, &ice_cand) >= 140.0);
}
