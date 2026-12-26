//! Wave 3a Lane 3A-2 verification suite:
//! - `TieTick` proptest (100 random tie/betrayal/death/inheritance graphs, Mutation Bug #9)
//! - Conquest loyalist-drift regression test (Mutation Bug #6, commit `64b8fa496`)
//! - Player death `ledger.migrate_player` test (Mutation Bug #1, commit `64b8fa496`)
//! - `build_preflight_analyzer` `art_tag_grant` / `root_lacks` test (Mutation Bug #7)
//! - `rating_bg_compile` 1T == 2T == 16T bit-identical hash test (under `--features parallel`)
//! - `S2_people`, `S4_admission`, `S4b_beasts`, `S5_duels`, `memories`, `build_gen`, `builder`

use std::path::PathBuf;

use proptest::prelude::*;
use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::Profile;
use sim_core::{OrdMap, PersonId, ProvinceId, RegionId, SectId};
use sim_data::{FsAssetSource, GameData, PersonRecord, SectRecord};
use sim_rules::dao::RootState;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::build_gen::{
    ArtTagGrantRule, PreflightArt, PreflightInput, PreflightScopedMod, allocate_npc_build,
    analyze as analyze_preflight,
};
use sim_world::builder::{WorldBootstrapSpec, bootstrap_minimal_sect_world, bootstrap_world};
use sim_world::demographics::{
    AdmissionConfig, DeathRequest, DuelConfig, S2Config, allocate_claims, capture_spectator_replay,
    duel_is_underdog, duel_kill_chance, effective_lifespan_for_mortality, ht_breakthrough_dampener,
    ht_floor_bt_mult, kd_fated_bt_mult, kill_npc, npc_death, old_age_death, run_s2_people,
    run_s4b_beasts,
};
use sim_world::memories::{
    MAX_MEMORIES, MAX_MEMORIES_PER_COUNTERPART, MemoryInput, decay_memories_season,
    maybe_evolve_personality_trait, query_memories, record_memory, record_structured_memory,
};
use sim_world::rating_bg_compile::{
    DEFAULT_LIVE_BUDGET, DEFAULT_STRESS_BUDGET, PairJob, RatingBgService, RatingBudgetConfig,
    SeasonBatchInput, run_batch_with_threads,
};
use sim_world::sects::{
    FallenDriftConfig, S3Config, SectEconomyConfig, apply_sect_event_effect, check_fall,
    level_cost, level_of, run_s3_sects, tick_fallen_loyalist_drift, total_cost,
};
use sim_world::ties::{
    Families, TiesConfig, add_pinned, enqueue_tie_op, has_pin, pin_dao_lu, run_s8b_ties,
};

fn load_game_data() -> Result<GameData, String> {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let assets_data = root
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data");
    let src = FsAssetSource::new(assets_data, None);
    GameData::load(&src).map_err(|e| format!("load GameData failed: {e}"))
}

fn minimal_build(name: &str, realm: i32, crit: f64, evade: f64) -> Value {
    json!({
        "name": name,
        "realm": realm,
        "M": 3.0,
        "layers": null,
        "n_body": 1.0,
        "n_qi": 1.0,
        "crit": crit,
        "crit_mult": 1.7,
        "evade": evade,
        "acc": 0.0,
        "ward_pts": 0.0,
        "ward_layer": 1.0,
        "ward_bill_pct": 0.0,
        "drain": 0.0,
        "block": 0.0,
        "body_pts": 0.0,
        "body_block": 0.0,
        "bs_mult": 1.0,
        "regen_bonus": 0.0,
        "hregen": 0.0,
        "healing": 0.0,
        "cost_red": 0.0,
        "hp_pay": 0.0,
        "gain_on_hit": 0.0,
        "leech_qi": 0.0,
        "leech_hp": 0.0,
        "reserved": 0.0,
        "stage_mult": 1.0,
        "art_speed_pct": 0.0,
        "basic_speed_pct": 0.0,
        "opening_haste_pct": 0.0,
        "arts": [{
            "id": "strike",
            "c": 1.2,
            "cd": 2.0,
            "dtype": "phys",
            "role": "",
            "cost": null
        }],
        "effects": [],
    })
}

#[derive(Debug, Clone)]
enum GraphOp {
    PinDaoLu(u32, u32),
    PinKetNghia(u32, u32),
    PinSuDo(u32, u32),
    LinkFamily(u32, u32),
    Betray(u32, u32),
    Soft(u32, u32, bool, i64),
    Death(u32, Option<u32>),
}

fn graph_op_strategy() -> impl Strategy<Value = GraphOp> {
    let idx = 1u32..=12u32;
    prop_oneof![
        (idx.clone(), idx.clone()).prop_map(|(a, b)| GraphOp::PinDaoLu(a, b)),
        (idx.clone(), idx.clone()).prop_map(|(a, b)| GraphOp::PinKetNghia(a, b)),
        (idx.clone(), idx.clone()).prop_map(|(a, b)| GraphOp::PinSuDo(a, b)),
        (idx.clone(), idx.clone()).prop_map(|(a, b)| GraphOp::LinkFamily(a, b)),
        (idx.clone(), idx.clone()).prop_map(|(a, b)| GraphOp::Betray(a, b)),
        (idx.clone(), idx.clone(), any::<bool>(), 5i64..=95i64)
            .prop_map(|(a, b, en, d)| GraphOp::Soft(a, b, en, d)),
        (idx.clone(), proptest::option::of(idx)).prop_map(|(d, k)| GraphOp::Death(d, k)),
    ]
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(100))]

    #[test]
    fn tie_tick_proptest_no_dangling_bonds_and_numeric_determinism(
        ops in prop::collection::vec(graph_op_strategy(), 1..28),
    ) {
        let cfg = TiesConfig::default();

        // Run identically twice with reversed insertion order of people (p1..p12 vs p12..p1)
        // to prove numeric `_id_key` determinism independent of lexical `"p10" < "p2"`.
        type TieGraphSnap = (Vec<String>, Vec<(String, Option<String>, Option<String>)>);
        let run_once = |reverse_seed: bool| -> TieGraphSnap {
            let mut db = WorldDb::new();
            let mut pids = Vec::new();
            let order: Vec<u32> = if reverse_seed {
                (1..=12).rev().collect()
            } else {
                (1..=12).collect()
            };
            for raw in order {
                let pid = PersonId::from_u32(raw).expect("pid");
                db.upsert_person(pid, PersonRecord {
                    id: pid.to_string(),
                    name: format!("NPC {raw}"),
                    alive: true,
                    age: 20.0 + f64::from(raw),
                    born_year: Some(1180 - i64::from(raw)),
                    realm_index: i64::from(raw % 4),
                    location_id: Some("l1".to_owned()),
                    ..PersonRecord::default()
                });
                pids.push(pid);
            }
            db.people.set_next_id_floor(13);

            let mut betrayed_pairs: Vec<(PersonId, PersonId)> = Vec::new();
            let mut season = 4800_i64;
            for op in &ops {
                match *op {
                    GraphOp::PinDaoLu(a, b) if a != b => {
                        let (pa, pb) = (PersonId::from_u32(a).unwrap(), PersonId::from_u32(b).unwrap());
                        let _ = pin_dao_lu(&mut db, pa, pb, season, false);
                    }
                    GraphOp::PinKetNghia(a, b) if a != b => {
                        let (pa, pb) = (PersonId::from_u32(a).unwrap(), PersonId::from_u32(b).unwrap());
                        let _ = add_pinned(&mut db, pa, pb, "ket_nghia", season);
                    }
                    GraphOp::PinSuDo(a, b) if a != b => {
                        let (pa, pb) = (PersonId::from_u32(a).unwrap(), PersonId::from_u32(b).unwrap());
                        let _ = add_pinned(&mut db, pa, pb, "su_do", season);
                    }
                    GraphOp::LinkFamily(c, p) if c != p => {
                        let (pc, pp) = (PersonId::from_u32(c).unwrap(), PersonId::from_u32(p).unwrap());
                        Families::link(&mut db, pc, pp, season);
                    }
                    GraphOp::Betray(a, b) if a != b => {
                        let (pa, pb) = (PersonId::from_u32(a).unwrap(), PersonId::from_u32(b).unwrap());
                        enqueue_tie_op(&mut db, "betrayal", pa, pb, json!({"delta": 70}));
                        betrayed_pairs.push((pa, pb));
                        let _ = run_s8b_ties(&mut db, &cfg, season);
                        season += 1;

                        // Mutation Bug #9 invariant: immediately after betrayal, zero active
                        // `dao_lu`, `ket_nghia`, or `su_do` pin and zero dangling `spouse_id`.
                        assert!(!has_pin(&db, pa, pb, "dao_lu"), "dangling dao_lu pin after betrayal");
                        assert!(!has_pin(&db, pa, pb, "ket_nghia"), "dangling ket_nghia pin after betrayal");
                        assert!(!has_pin(&db, pa, pb, "su_do"), "dangling su_do pin after betrayal");
                        let pa_sp = db.people.get(pa).and_then(|p| p.spouse_id.as_deref());
                        let pb_sp = db.people.get(pb).and_then(|p| p.spouse_id.as_deref());
                        assert_ne!(pa_sp, Some(pb.to_string().as_str()), "dangling spouse_id on betrayed");
                        assert_ne!(pb_sp, Some(pa.to_string().as_str()), "dangling spouse_id on betrayer");
                    }
                    GraphOp::Soft(a, b, is_enm, delta) if a != b => {
                        let (pa, pb) = (PersonId::from_u32(a).unwrap(), PersonId::from_u32(b).unwrap());
                        let sk = if is_enm { "enmity" } else { "friend" };
                        enqueue_tie_op(&mut db, "soft", pa, pb, json!({"sk": sk, "delta": delta}));
                    }
                    GraphOp::Death(d, k_opt) => {
                        let pd = PersonId::from_u32(d).unwrap();
                        if let Some(k) = k_opt.filter(|&k| k != d) {
                            let pk = PersonId::from_u32(k).unwrap();
                            enqueue_tie_op(&mut db, "death", pd, pk, json!({"dead": pd.to_string(), "killer": pk.to_string(), "known": true}));
                        } else {
                            enqueue_tie_op(&mut db, "death", pd, pd, json!({"dead": pd.to_string(), "known": false}));
                        }
                        let _ = db.set_person_alive(pd, false);
                    }
                    _ => {}
                }
            }

            let _ = run_s8b_ties(&mut db, &cfg, season);
            assert_eq!(db.audit().err(), None, "WorldDb::audit failed");

            let _ = betrayed_pairs;
            let mut tie_snap: Vec<String> = db
                .ties
                .iter()
                .map(|(_, t)| format!("{}|{}|{:?}|{:?}|{:?}", t.a, t.b, t.pin, t.feud, t.soft))
                .collect();
            tie_snap.sort();
            let mut person_snap: Vec<(String, Option<String>, Option<String>)> = (1..=12u32)
                .map(|r| {
                    let pid = PersonId::from_u32(r).unwrap();
                    let p = db.people.get(pid).unwrap();
                    (p.id.clone(), p.spouse_id.clone(), p.master_id.clone())
                })
                .collect();
            person_snap.sort();
            (tie_snap, person_snap)
        };

        let a = run_once(false);
        let b = run_once(true);
        prop_assert_eq!(a, b, "TieTick must be deterministic regardless of table insertion order");
    }
}

#[test]
fn conquest_preserves_loyalists_then_drifts_over_seasons() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(11).expect("bootstrap");
    let s1 = SectId::from_u32(1).unwrap();
    let s2 = SectId::from_u32(2).unwrap();
    let r2 = RegionId::from_u32(2).unwrap();
    let prov2 = ProvinceId::from_u32(2).unwrap();
    assert!(db.provinces.get(prov2).is_some());

    // Capture surviving non-player loyalist IDs in s2 before conquest.
    let pre_loyalists: Vec<PersonId> = db.by_sect(s2).to_vec();
    assert!(!pre_loyalists.is_empty());

    // Conquer s2's only region (transfer holder from s2 -> s1).
    db.regions.get_mut(r2).unwrap().holder = Some(json!(s1.to_string()));
    let fell = check_fall(&mut db, s2, s1, 1205, 1).expect("check_fall");
    assert!(fell);
    assert_eq!(db.sects.get(s2).unwrap().status.as_deref(), Some("fallen"));

    // Mutation Bug #6: loyalists MUST stay attached immediately on conquest fall!
    let post_fall_loyalists: Vec<PersonId> = db.by_sect(s2).to_vec();
    assert_eq!(
        post_fall_loyalists, pre_loyalists,
        "conquest fall must preserve surviving loyalists on fallen sect"
    );

    // Same-season drift check (cur_abs_s == fell_abs_season) must NOT detach loyalists.
    let drift_cfg = FallenDriftConfig {
        base_chance: 1.0,
        max_chance: 1.0,
        per_season_step: 0.0,
        leader_mult: 1.0,
        elder_mult: 1.0,
        ..FallenDriftConfig::default()
    };
    let adm_cfg = AdmissionConfig::default();
    let same_s = tick_fallen_loyalist_drift(&mut db, &drift_cfg, &adm_cfg, 1205, 1, 11);
    assert_eq!(same_s.checked, 0);
    assert_eq!(db.by_sect(s2).len(), pre_loyalists.len());

    // Next season: loyalists drift out to active sects or become loose cultivators, with former_sect_id set.
    let next_s = tick_fallen_loyalist_drift(&mut db, &drift_cfg, &adm_cfg, 1205, 2, 11);
    assert_eq!(next_s.checked, pre_loyalists.len());
    assert_eq!(
        next_s.transferred + next_s.became_loose,
        pre_loyalists.len()
    );
    assert!(db.by_sect(s2).is_empty());
    for pid in pre_loyalists {
        let p = db.people.get(pid).unwrap();
        assert_eq!(p.former_sect_id.as_deref(), Some("s2"));
    }
    assert!(db.audit().is_ok());
}

#[test]
fn player_death_invokes_migrate_player_zero_ledger_gap() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(23).expect("bootstrap");
    let player_id = db.ledger.player_id().expect("player exists");
    let heir_id = db
        .living()
        .iter()
        .copied()
        .find(|&pid| pid != player_id && !db.people.get(pid).unwrap().is_beast)
        .expect("heir exists");

    // Case 1: player dies with succession to heir (Mutation Bug #1).
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: player_id,
            year: 1210,
            season: 0,
            cause: "Thọ nguyên cạn kiệt",
            cause_key: "old_age",
            killer: None,
            heir: Some(heir_id),
            next_player_id: Some(heir_id),
        },
    )
    .expect("npc_death player -> heir");
    assert_eq!(db.ledger.player_id(), Some(heir_id));
    assert_eq!(db.ledger.balance(&Holder::Npc(player_id)), 0.0);
    assert!(
        db.ledger_gap().abs() < 1e-9,
        "ledger gap leaked after player->heir transition: {}",
        db.ledger_gap()
    );
    assert!(db.audit().is_ok());

    // Case 2: new player dies with no successor (detach to observer).
    let _ = old_age_death(&mut db, heir_id, 1215, 1, None, None).expect("old_age_death");
    assert_eq!(db.ledger.player_id(), None);
    assert!(
        db.ledger_gap().abs() < 1e-9,
        "ledger gap leaked after player->None transition: {}",
        db.ledger_gap()
    );
    assert!(db.audit().is_ok());

    // Case 3: kill_npc cross-crate seam with an active player.
    let p3 = db.living().iter().copied().next().expect("living npc");
    db.ledger.migrate_player(None, Some(p3));
    kill_npc(&mut db, p3, 1220, "duel").expect("kill_npc");
    assert_eq!(db.ledger.player_id(), None);
    assert!(!db.people.get(p3).unwrap().alive);
    assert!(db.ledger_gap().abs() < 1e-9);
    assert!(db.audit().is_ok());
}

#[test]
fn build_preflight_art_tag_grant_and_root_lacks_parity() {
    let mut root_purity = OrdMap::new();
    root_purity.insert("hoa".to_owned(), 60.0);
    root_purity.insert("bang".to_owned(), 25.0);

    let input = PreflightInput {
        candidate_arts: vec![
            // Fire art receives "sword" + extra_element "kim" via art_tag_grant -> survives only_tag("sword")!
            PreflightArt {
                id: "fire_palm".to_owned(),
                name: "Fire Palm".to_owned(),
                element: "fire".to_owned(),
                tags: vec!["palm".to_owned()],
                is_offensive: true,
                ..PreflightArt::default()
            },
            // Blocked by root_lacks: ice (mapped to "bang", owned at 25.0 > 0.0).
            PreflightArt {
                id: "anti_frost_art".to_owned(),
                name: "Anti Frost".to_owned(),
                element: "fire".to_owned(),
                tags: vec!["sword".to_owned()],
                is_offensive: true,
                root_lacks: vec!["ice".to_owned()],
                ..PreflightArt::default()
            },
            // Blocked by root_has: thunder ("loi", unowned 0.0).
            PreflightArt {
                id: "thunder_cut".to_owned(),
                name: "Thunder Cut".to_owned(),
                element: "thunder".to_owned(),
                tags: vec!["sword".to_owned()],
                is_offensive: true,
                root_has: vec!["thunder".to_owned()],
                ..PreflightArt::default()
            },
            // Adapted copy bypasses root_lacks.
            PreflightArt {
                id: "adapted_anti_frost".to_owned(),
                name: "Adapted Anti Frost".to_owned(),
                element: "fire".to_owned(),
                tags: vec!["sword".to_owned()],
                is_offensive: true,
                adapted_copy: true,
                root_lacks: vec!["bang".to_owned()],
                ..PreflightArt::default()
            },
            // Lacks "sword" and is not "fire" -> stripped by only_tag.
            PreflightArt {
                id: "earth_wall".to_owned(),
                name: "Earth Wall".to_owned(),
                element: "earth".to_owned(),
                tags: vec!["shield".to_owned()],
                ..PreflightArt::default()
            },
        ],
        art_tag_grants: vec![ArtTagGrantRule {
            if_tag: "hoa".to_owned(),
            add_tags: vec!["sword".to_owned()],
            also_element: Some("metal".to_owned()),
        }],
        only_tags: vec![("sword".to_owned(), "Sword Oath".to_owned())],
        root_purity,
        scoped_mods: vec![
            PreflightScopedMod {
                source_id: "metal_blade_node".to_owned(),
                source_name: "Metal Blade".to_owned(),
                source_kind: "node".to_owned(),
                stat: "damage_pct".to_owned(),
                scope: vec!["kim".to_owned(), "sword".to_owned()],
                value: 15.0,
            },
            PreflightScopedMod {
                source_id: "phantom_beast_node".to_owned(),
                source_name: "Beast Lord".to_owned(),
                source_kind: "node".to_owned(),
                stat: "companion_damage_pct".to_owned(),
                scope: vec!["companion".to_owned()],
                value: 20.0,
            },
        ],
        active_companion_count: 0,
        has_summon_art: false,
        has_dot_or_free_hit: false,
    };

    let rep = analyze_preflight(&input);
    assert_eq!(rep.stripped_art_ids, vec!["earth_wall".to_owned()]);
    assert_eq!(
        rep.active_art_ids,
        vec!["fire_palm".to_owned(), "adapted_anti_frost".to_owned()]
    );
    assert_eq!(rep.active_art_ratio, "2 / 5");
    assert_eq!(rep.adapted_art_ids, vec!["adapted_anti_frost".to_owned()]);
    assert_eq!(rep.root_locked_arts.len(), 2);
    let frost_lock = rep
        .root_locked_arts
        .iter()
        .find(|l| l.art_id == "anti_frost_art")
        .expect("anti_frost_art locked");
    assert_eq!(frost_lock.gate, "root_lacks");
    assert_eq!(frost_lock.required, 0);
    assert_eq!(frost_lock.elem_key, "bang");
    let thunder_lock = rep
        .root_locked_arts
        .iter()
        .find(|l| l.art_id == "thunder_cut")
        .expect("thunder_cut locked");
    assert_eq!(thunder_lock.gate, "root_has");
    assert_eq!(thunder_lock.required, 1);
    // `fire_palm` and `adapted_anti_frost` both have element `fire` (`hoa`) and tag `sword`
    // after `art_tag_grant` adds `kim` + `sword`, so both match `metal_blade_node`!
    assert_eq!(rep.scoped_matches.len(), 1);
    assert_eq!(
        rep.scoped_matches[0].matched_art_ids,
        vec!["fire_palm".to_owned(), "adapted_anti_frost".to_owned()]
    );
    assert_eq!(
        rep.phantom_companion_sources,
        vec!["phantom_beast_node".to_owned()]
    );
    assert!(!rep.has_zero_offense);
}

#[test]
fn rating_bg_compile_1t_2t_16t_bit_identical() -> Result<(), String> {
    let gd = load_game_data()?;
    let mut k = constants_from_game_data(&gd).expect("constants");
    let _lib = compile_library(&mut k, &gd).expect("library");

    let profiles: Vec<Profile> = (0..=4)
        .map(|r| {
            let b = minimal_build(&format!("typ_{r}"), r, 0.15, 0.10);
            compile_sim_build_json(&k, &b).expect("compile profile")
        })
        .collect();
    let typ_refs: Vec<&Profile> = profiles.iter().collect();
    let ladders: Vec<Vec<f64>> = (0..profiles.len())
        .map(|r| {
            (-32..=32)
                .map(|rk| 1000.0 + r as f64 * 400.0 + rk as f64 * 15.0)
                .collect()
        })
        .collect();
    let ladder = build_ladder_data(&typ_refs, ladders, -32, 32, 8).expect("ladder");
    let knobs = PanelKnobs {
        warm_step: 8,
        cold_step: 16,
        probe_fights: 4,
        coarse_probe_fights: 2,
        coarse_bracket: 8,
        prior_games: 1.0,
    };
    let pair_jobs = vec![
        PairJob {
            lo_id: "p10".to_owned(),
            hi_id: "p2".to_owned(),
            a_idx: 0,
            b_idx: 1,
            duel_idx: 0,
            as_a: true,
        },
        PairJob {
            lo_id: "p1".to_owned(),
            hi_id: "p3".to_owned(),
            a_idx: 1,
            b_idx: 2,
            duel_idx: 1,
            as_a: false,
        },
        PairJob {
            lo_id: "p2".to_owned(),
            hi_id: "p4".to_owned(),
            a_idx: 2,
            b_idx: 3,
            duel_idx: 0,
            as_a: true,
        },
        PairJob {
            lo_id: "p1".to_owned(),
            hi_id: "p4".to_owned(),
            a_idx: 0,
            b_idx: 4,
            duel_idx: 2,
            as_a: true,
        },
    ];
    let panel_jobs: Vec<PanelJobIn> = (0..5)
        .map(|i| PanelJobIn {
            profile: profiles[i % profiles.len()].clone(),
            id: format!("p{}", 10 - i),
            realm: i % profiles.len(),
            warm: i % 2 == 0,
            start_k: 0,
            coarse: false,
            counts: Vec::new(),
        })
        .collect();
    let input = SeasonBatchInput {
        season: 4801,
        game_seed: 11,
        constants: k,
        ladder,
        profiles,
        pair_jobs,
        panel_jobs,
        knobs,
        budget: RatingBudgetConfig::default(),
        stress_mode: false,
    };
    assert_eq!(input.budget.live_budget, DEFAULT_LIVE_BUDGET);
    assert_eq!(input.budget.stress_budget, DEFAULT_STRESS_BUDGET);

    let r1 = run_batch_with_threads(&input, 1);
    let r2 = run_batch_with_threads(&input, 2);
    let r16 = run_batch_with_threads(&input, 16);
    assert_eq!(r1.digest_hex, r2.digest_hex, "1T vs 2T digest mismatch");
    assert_eq!(r1.digest_hex, r16.digest_hex, "1T vs 16T digest mismatch");
    assert_eq!(r1.pair_scores, r2.pair_scores);
    assert_eq!(r1.pair_scores, r16.pair_scores);
    assert_eq!(r1.pair_score_fold.to_bits(), r2.pair_score_fold.to_bits());
    assert_eq!(r1.pair_score_fold.to_bits(), r16.pair_score_fold.to_bits());
    assert_eq!(r1.panel_outputs, r2.panel_outputs);
    assert_eq!(r1.panel_outputs, r16.panel_outputs);

    let (mut db, _rng) = bootstrap_minimal_sect_world(11).expect("bootstrap");
    db.ratings.insert(
        "~season".to_owned(),
        sim_data::RatingRecord {
            id: "~season".to_owned(),
            kd_ids: Some(vec!["p1".to_owned()]),
            kd_year: Some(serde_json::json!(1200)),
            ..sim_data::RatingRecord::default()
        },
    );
    // Match v1 `rating_service.gd:1991-1993`: pair-fight actors already hold rating rows.
    for id in ["p1", "p2", "p3", "p4"] {
        let base = Some(1200.0);
        let rec = sim_data::RatingRecord {
            id: id.into(),
            base,
            realm: Some(1),
            ..Default::default()
        };
        db.ratings.insert(id.into(), rec);
    }
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.start_ratings_batch(&input);
    let ids: Vec<PersonId> = (1..=5).filter_map(PersonId::from_u32).collect();
    assert_eq!(svc.roll_ratings_into_db(&mut db, &ids), Some(4801));
    let srec = db.ratings.get(&"~season".to_owned()).expect("~season");
    assert_eq!(srec.kd_ids.as_deref(), Some(&["p1".to_owned()][..]));
    assert_eq!(srec.kd_year, Some(serde_json::json!(1200)));
    let p4 = db.ratings.get("p4").expect("pair fighter p4");
    assert!(p4.prev.is_some() || p4.prev_realm.is_some());
    Ok(())
}

#[test]
fn s2_admission_memories_duels_sects_and_build_gen_smoke() -> Result<(), String> {
    let gd = load_game_data()?;
    let (mut db, mut rng) = bootstrap_world(&WorldBootstrapSpec::default()).expect("bootstrap");

    // S2_people pure formulas
    assert!((effective_lifespan_for_mortality(100.0, 1.0) - 100.0).abs() < 1e-9);
    assert!(effective_lifespan_for_mortality(100.0, 2.0) < 100.0);
    assert_eq!(ht_breakthrough_dampener(4, false, 0.35, 0.10), 1.0);
    assert!(
        ht_breakthrough_dampener(6, false, 0.35, 0.10)
            < ht_breakthrough_dampener(5, false, 0.35, 0.10)
    );
    assert_eq!(ht_breakthrough_dampener(8, true, 0.35, 0.10), 1.0);
    assert_eq!(kd_fated_bt_mult(222, 5000), 0.0);
    assert_eq!(ht_floor_bt_mult(2), 12.0);
    let s2_out = run_s2_people(
        &mut db,
        &S2Config::from_game_data(&gd),
        1200,
        0,
        11,
        &mut rng,
    );
    assert!(s2_out.cultivators > 0);

    // S3_sects
    let _s3 = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &s2_out.sect_realm_counts,
        1200,
        0,
        11,
        &mut rng,
    )
    .expect("s3");
    let s1 = SectId::from_u32(1).unwrap();
    apply_sect_event_effect(
        &mut db,
        s1,
        100.0,
        -5.0,
        &MoneyCause::Custom("ev".to_owned()),
    )
    .expect("sect fx");
    assert!(db.ledger_gap().abs() < 1e-9);
    let eco = SectEconomyConfig::default();
    let lv2_cost = total_cost(&eco, "holdings", 2.0);
    assert!((level_of(&eco, "holdings", lv2_cost) - 2.0).abs() < 1e-9);
    assert!(level_cost(&eco, "holdings", 2) > level_cost(&eco, "holdings", 1));

    // S4b_beasts consumes 0 RNG draws
    let before_rng = rng.state();
    assert_eq!(run_s4b_beasts(&mut db), 0);
    assert_eq!(rng.state(), before_rng);

    // S4_admission rejects road-only purity & tie-breaks numerically (p2 before p10)
    let sect_kim = SectRecord {
        id: "s1".to_owned(),
        lineage_elements: vec!["kim".to_owned()],
        ..SectRecord::default()
    };
    let road_only = PersonRecord {
        id: "p1".to_owned(),
        linh_can: Some(json!({"elements": {"moc": 50.0}, "variants": {}, "road": {"kim": 80.0}})),
        ..PersonRecord::default()
    };
    let p2 = PersonRecord {
        id: "p2".to_owned(),
        linh_can: Some(json!({"elements": {"kim": 40.0}, "variants": {}, "road": {}})),
        ..PersonRecord::default()
    };
    let p10 = PersonRecord {
        id: "p10".to_owned(),
        linh_can: Some(json!({"elements": {"kim": 40.0}, "variants": {}, "road": {}})),
        ..PersonRecord::default()
    };
    let mut claims = OrdMap::new();
    claims.insert(s1, 1);
    let pool = [
        (PersonId::from_u32(1).unwrap(), &road_only),
        (PersonId::from_u32(10).unwrap(), &p10),
        (PersonId::from_u32(2).unwrap(), &p2),
    ];
    let adm = allocate_claims(
        &AdmissionConfig::default(),
        &[(s1, &sect_kim)],
        &claims,
        &pool,
    );
    assert_eq!(
        adm.admitted.get(&s1).unwrap(),
        &vec![PersonId::from_u32(2).unwrap()]
    );

    // S5_duels pure checks & 0-RNG replay capture
    assert!(duel_is_underdog(10.0, 20.0));
    assert!(duel_kill_chance(1200.0, 1000.0, true, &DuelConfig::default()) > 0.05);
    let rng_snap = rng.state();
    let _ = capture_spectator_replay(
        &mut db,
        32,
        &sim_world::demographics::duels::ReplayCapture {
            a_id: PersonId::from_u32(1).unwrap(),
            b_id: PersonId::from_u32(2).unwrap(),
            place_id: "l1",
            year: 1200,
            season: 0,
            winner_id: PersonId::from_u32(1).unwrap(),
            lethal: false,
            chance: 0.5,
            roll: 0.25,
            situation: "world_duel",
            seed: 11,
        },
    );
    assert_eq!(rng.state(), rng_snap);

    // Memories caps, decay & cooldown
    let mpid = PersonId::from_u32(1).unwrap();
    let cp = PersonId::from_u32(2).unwrap();
    for i in 0..5 {
        record_structured_memory(
            &mut db,
            mpid,
            MemoryInput {
                kind: "duel_win",
                event_id: &format!("e{i}"),
                text_key: "mem.duel_win",
                counterpart: Some(cp),
                year: 1200,
                season: i,
            },
        );
    }
    assert_eq!(
        query_memories(&db, mpid, Some("duel_win"), 10).len(),
        MAX_MEMORIES_PER_COUNTERPART
    );
    for i in 0..25 {
        record_memory(
            &mut db,
            mpid,
            json!({"kind": "prestige_gain", "abs_season": 100 + i}),
        );
    }
    assert!(db.people.get(mpid).unwrap().memories.len() <= MAX_MEMORIES);
    let _ = decay_memories_season(&mut db, 500, 240);
    let _ = maybe_evolve_personality_trait(&mut db, mpid, "betrayal", 500, 11);

    // build_gen cross-crate seam calls real Dao Do allocator
    let graph = DaoDoGraph::from_map(&gd.dao_do_map).expect("graph");
    let start_id = gd.dao_do_map.starts.values().copied().next().unwrap_or(0);
    let mut root = RootState::default();
    root.elements.insert("moc".to_owned(), 60.0);
    let plan = allocate_npc_build(&graph, &[start_id], 5, &root, 2, &gd, 2_000);
    assert!(!plan.opened.is_empty());
    assert!(db.audit().is_ok());
    let _ = Holder::Player;
    Ok(())
}
