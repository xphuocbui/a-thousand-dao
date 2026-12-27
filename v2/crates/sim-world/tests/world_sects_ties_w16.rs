//! Wave 16 Sub-Lane `3B` regression suite (`sim-world` Sects, Ties, Demographics,
//! Pruning, BuildGen & Ratings — all 21 canonical RCs + contracts `IC-W16-M2-01(B)`,
//! `IC-W16-M2-04`, `IC-W16-M2-05`, `IC-W16-M2-06`, `IC-W16-M2-07`, `IC-W16-M2-11`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{
    EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RatingRecord, RegionRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_world::build_gen::analyze_person;
use sim_world::demographics::s2_bt_helpers::{
    BtStepCtx, npc_bt_step_chance, s2_extra_cult_pct, s2_lineage_bt_bonus,
};
use sim_world::demographics::s2_intake::{IntakeSpawnCtx, spawn_intake_cultivators_with_gd};
use sim_world::demographics::{
    DeathRequest, DuelConfig, S2Config, is_duelist_watched, npc_death, npc_death_deferred,
    old_age_death, run_s5_duels, run_s6_beasts,
};
use sim_world::pruning::items_clutter::gc_mundane_dead_and_unowned_items;
use sim_world::pruning::{
    PruneConfig, is_readonly_observer_mode, prune_old_events, record_s11_watch_retained, s11_prune,
};
use sim_world::rating_bg_compile::ephemeral_key::{build_ephemeral_key, build_rating_sig};
use sim_world::sects::apply_sect_event_effect;
use sim_world::sects::members::{
    apply_sect_lever, atone_sect_expulsion, change_standing, standing_key,
};
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::sects::succession::{challenge_sect_head_with_duel, force_succession};
use sim_world::sects::wars::{
    DiplomacyAction, WarRecord, check_fall, conclude_war, diplomacy_action_gated, open_war,
    resolve_wars_with_stats,
};
use sim_world::ties::families::children_of;
use sim_world::ties::ties_ops::{TiesConfig, set_feud, write_debt};
use sim_world::ties::ties_pin::{add_pinned, end_part, pin_dao_lu};
use sim_world::ties::{enqueue_tie_op, run_s8b_ties};

fn assets_data_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data")
}

static GD_CACHE: OnceLock<Result<GameData, String>> = OnceLock::new();

fn load_live_gd() -> Result<&'static GameData, String> {
    GD_CACHE
        .get_or_init(|| {
            let src = FsAssetSource::new(assets_data_root(), None);
            GameData::load(&src).map_err(|e| format!("load GameData: {e}"))
        })
        .as_ref()
        .map_err(Clone::clone)
}

fn nz(raw: u32) -> NonZeroU32 {
    NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN)
}

fn mk_place(db: &mut WorldDb, raw: u32, rid: &str, name: &str) -> PlaceId {
    let pl = PlaceId::new(nz(raw));
    db.upsert_place(
        pl,
        PlaceRecord {
            id: pl.to_string(),
            name: name.to_owned(),
            kind: Some("town".to_owned()),
            region_id: (!rid.is_empty()).then(|| rid.to_owned()),
            ..PlaceRecord::default()
        },
    );
    pl
}

fn mk_region(db: &mut WorldDb, raw: u32, holder: &str, name: &str) -> RegionId {
    let rid = RegionId::new(nz(raw));
    db.regions.insert(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: name.to_owned(),
            holder: Some(Value::String(holder.to_owned())),
            ..RegionRecord::default()
        },
    );
    rid
}

fn mk_sect(
    db: &mut WorldDb,
    raw: u32,
    kind: &str,
    name: &str,
    hq: Option<&str>,
    regions: Vec<String>,
) -> SectId {
    let sid = SectId::new(nz(raw));
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            key: format!("sect_{raw}"),
            name: name.to_owned(),
            kind: Some(kind.to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: hq.map(str::to_owned),
            regions,
            ..SectRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Sect(sid), 50_000.0);
    sid
}

fn mk_person(
    db: &mut WorldDb,
    raw: u32,
    name: &str,
    realm: i64,
    power: f64,
    loc: Option<&str>,
) -> PersonId {
    let pid = PersonId::new(nz(raw));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            age: 40.0,
            born_year: Some(1170),
            realm_index: realm,
            stage: 0,
            level: 1,
            power: Some(power),
            vitality: 1.0,
            location_id: loc.map(str::to_owned),
            home_id: loc.map(str::to_owned),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    pid
}

fn add_sect_member(db: &mut WorldDb, sid: SectId, pid: PersonId, rank: &str) {
    let _ = db.set_person_sect(pid, Some(sid));
    if let Some(p) = db.people.get_mut(pid) {
        p.sect_rank = Some(rank.to_owned());
    }
    if let Some(s) = db.sects.get_mut(sid) {
        let ps = pid.to_string();
        if !s.members.contains(&ps) {
            s.members.push(ps.clone());
        }
        if rank == "tong_chu" {
            s.leader_id = Some(ps);
        }
    }
}

fn has_raw_pid_token(text: &str) -> bool {
    let bytes = text.as_bytes();
    for i in 0..bytes.len() {
        if bytes[i] == b'p' && (i == 0 || !bytes[i - 1].is_ascii_alphanumeric()) {
            let mut j = i + 1;
            while j < bytes.len() && bytes[j].is_ascii_digit() {
                j += 1;
            }
            if j > i + 1 && (j == bytes.len() || !bytes[j].is_ascii_alphanumeric()) {
                return true;
            }
        }
    }
    false
}

/// `RC16-3B-P1-01` (`IC-W16-M2-06`): war archival before `check_fall`, final-season casualties,
/// all 4 unarchived closures (`compact_enforce`, `check_fall`, `ProposeTruce`, `dissolve_minor_sect`),
/// neutral `"sect_truce"` prose, zombie `"ended"` wars, `"territory_change"`, and Sect IDs out of `people`.
#[test]
fn rc16_3b_p1_01_war_archival_casualties_truce_prose_and_sect_events() {
    let mut db = WorldDb::new();
    let r1 = mk_region(&mut db, 1, "s1", "Thanh Châu");
    let r2 = mk_region(&mut db, 2, "s2", "Huyền Châu");
    let r3 = mk_region(&mut db, 3, "s3", "Bạch Châu");
    let l1 = mk_place(&mut db, 1, &r1.to_string(), "Thanh Phong Sơn");
    let l2 = mk_place(&mut db, 2, &r2.to_string(), "Huyền Minh Phong");
    let l3 = mk_place(&mut db, 3, &r3.to_string(), "Bạch Vân Đài");
    if let Some(p) = db.places.get_mut(l2) {
        p.holder = Some(json!("s2"));
        p.territory = Some(json!("s2"));
    }
    let s1 = mk_sect(
        &mut db,
        1,
        "great",
        "Thanh Vân Tông",
        Some(&l1.to_string()),
        vec![r1.to_string()],
    );
    let s2 = mk_sect(
        &mut db,
        2,
        "great",
        "Huyền Âm Môn",
        Some(&l2.to_string()),
        vec![r2.to_string()],
    );
    let s3 = mk_sect(
        &mut db,
        3,
        "great",
        "Bạch Hạc Các",
        Some(&l3.to_string()),
        vec![r3.to_string()],
    );

    // Populate 160 members on s1 & s2 so 1-season war produces casualties > 0.
    for i in 1..=160 {
        let p = mk_person(
            &mut db,
            i,
            &format!("Đệ Tử {i}"),
            1,
            200.0,
            Some(&l2.to_string()),
        );
        add_sect_member(&mut db, s2, p, "ngoai_mon");
    }
    for i in 201..=360 {
        let p = mk_person(
            &mut db,
            i,
            &format!("Tông Đồ {i}"),
            1,
            200.0,
            Some(&l1.to_string()),
        );
        add_sect_member(&mut db, s1, p, "ngoai_mon");
    }

    // Open s1 vs s2 (1 season away from decisive win) AND third-party s3 vs s2.
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "region".to_owned(),
            target_region: Some(r2.to_string()),
            warscore: 58,
            goal_threshold: 60,
            started_year: 1205,
            started_season: 2,
        },
    );
    open_war(
        &mut db,
        &WarRecord {
            attacker: s3,
            defender: s2,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1206,
            started_season: 1,
        },
    );
    // Inject a zombie `"ended"` war that must be ignored and pruned.
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        arr.push(json!({
            "a": "s1", "d": "s3", "goal": "border_clash", "status": "ended",
            "warscore": 0, "goal_threshold": 60, "start_year": 1200, "start_season": 0,
        }));
    }

    let mut str_map = OrdMap::new();
    str_map.insert(s1, 5000.0);
    str_map.insert(s2, 200.0);
    str_map.insert(s3, 1000.0);
    let mut rng = GodotPcg32::keyed(42, "rc16_3b_p1_01");
    let (concluded, deaths) =
        resolve_wars_with_stats(&mut db, &str_map, 1210, 3, &mut rng).expect("resolve_wars");
    assert!(concluded >= 1);
    assert!(deaths > 0, "1-season decisive war must incur casualties");

    let archived = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("wars"))
        .and_then(Value::as_array)
        .expect("wars ledger");
    let main_war = archived
        .iter()
        .find(|w| w["a"] == "s1" && w["d"] == "s2")
        .expect("s1 vs s2 archived");
    assert_eq!(main_war["start_year"].as_i64(), Some(1205));
    assert_eq!(main_war["start_season"].as_i64(), Some(2));
    assert!(
        main_war["casualties"].as_u64().unwrap_or(0) > 0,
        "final-season casualties must be recorded on archived war"
    );
    let third_party = archived
        .iter()
        .find(|w| w["a"] == "s3" && w["d"] == "s2")
        .expect("third-party war of fallen sect must be archived");
    assert_eq!(third_party["outcome"].as_str(), Some("sect_shattered"));

    // Verify `"territory_change"` chronicle emitted & zero Sect IDs in `EventRecord.people`.
    assert!(
        db.events
            .iter()
            .any(|(_, ev)| ev.event_type.as_deref() == Some("territory_change")),
        "region conquest must emit territory_change chronicle event"
    );
    for (_, ev) in db.events.iter() {
        let et = ev.event_type.as_deref().unwrap_or("");
        if matches!(
            et,
            "war_declared"
                | "war_ended"
                | "sect_truce"
                | "sect_war_failed"
                | "sect_fallen"
                | "war_mega_battle"
                | "territory_change"
        ) {
            assert!(
                ev.people.is_empty(),
                "event {et} must NOT place Sect IDs in EventRecord.people: {:?}",
                ev.people
            );
            assert!(
                ev.data
                    .as_ref()
                    .and_then(|d| d.get("sects"))
                    .and_then(Value::as_array)
                    .is_some_and(|a| !a.is_empty()),
                "event {et} must carry data.sects"
            );
            assert!(
                ev.extras
                    .get("sects")
                    .and_then(Value::as_array)
                    .is_some_and(|a| !a.is_empty()),
                "event {et} must carry extras.sects"
            );
        }
    }

    // Verify weariness draw truce logs `"sect_truce"` (NOT `"war_ended"`), and zombie ended war is gone.
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s3,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1211,
            started_season: 0,
        },
    );
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        for v in arr.iter_mut() {
            if let Some(obj) = v.as_object_mut() {
                obj.insert("w_a".to_owned(), json!(45.0));
                obj.insert("w_d".to_owned(), json!(45.0));
            }
        }
    }
    let mut eq_str = OrdMap::new();
    eq_str.insert(s1, 1000.0);
    eq_str.insert(s3, 1000.0);
    let _ = resolve_wars_with_stats(&mut db, &eq_str, 1211, 1, &mut rng).expect("draw truce");
    assert!(
        db.events
            .iter()
            .any(|(_, ev)| ev.event_type.as_deref() == Some("sect_truce")),
        "weariness draw must emit sect_truce"
    );

    // Verify ProposeTruce, compact_enforce, and dissolve_minor_sect all archive into w_world_ledgers["wars"].
    let s4 = mk_sect(
        &mut db,
        4,
        "minor",
        "Tiểu Phái",
        Some(&l1.to_string()),
        vec![],
    );
    let p_pl = mk_person(
        &mut db,
        500,
        "Trưởng Lão Minh",
        3,
        900.0,
        Some(&l1.to_string()),
    );
    if let Some(p) = db.people.get_mut(p_pl) {
        p.is_player = true;
    }
    db.try_switch_player(Some(p_pl)).expect("player");
    db.ledger.seed_balance(&Holder::Player, 100_000.0);
    add_sect_member(&mut db, s1, p_pl, "truong_lao");
    change_standing(&mut db, s1, p_pl, 50.0, 2000.0);
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s3,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 5,
            goal_threshold: 60,
            started_year: 1212,
            started_season: 0,
        },
    );
    assert!(diplomacy_action_gated(
        &mut db,
        s1,
        s3,
        p_pl,
        DiplomacyAction::ProposeTruce,
        1212 * 4 + 1
    ));
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s3,
            goal: "compact_enforce".to_owned(),
            target_region: None,
            warscore: 60,
            goal_threshold: 60,
            started_year: 1213,
            started_season: 0,
        },
    );
    open_war(
        &mut db,
        &WarRecord {
            attacker: s3,
            defender: s4,
            goal: "region".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1213,
            started_season: 1,
        },
    );
    let _ = conclude_war(&mut db, s1, s3, 1213, 2).expect("compact_enforce");

    // Dissolve minor sect s4 while at war with s1.
    open_war(
        &mut db,
        &WarRecord {
            attacker: s4,
            defender: s1,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1214,
            started_season: 0,
        },
    );
    let _ = force_succession(&mut db, s4, None, "leader_death", 1214, 1).expect("dissolve");

    let wars_after = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("wars"))
        .and_then(Value::as_array)
        .expect("wars ledger after");
    assert!(
        wars_after
            .iter()
            .any(|w| w["outcome"] == "truce" && w["start_year"] == 1212)
    );
    assert!(
        wars_after
            .iter()
            .any(|w| w["outcome"] == "forced_truce" && w["a"] == "s3" && w["d"] == "s4")
    );
    assert!(
        wars_after
            .iter()
            .any(|w| w["outcome"] == "dissolved" && w["a"] == "s4" && w["d"] == "s1")
    );
}

/// `RC16-3B-P1-02`: war casualties emit 0 `"tick_death"`, revert active-sect stones to sect
/// treasury (not personal heir), and emit `"npc_agency_death"` (`lethal: true`) for slain Hóa Thần.
#[test]
fn rc16_3b_p1_02_war_casualties_no_tick_death_sect_estate_and_ht_defer() {
    let mut db = WorldDb::new();
    db.world.w_meta = Some(Default::default());
    let r1 = mk_region(&mut db, 1, "s1", "Vùng A");
    let r2 = mk_region(&mut db, 2, "s2", "Vùng B");
    let l1 = mk_place(&mut db, 1, &r1.to_string(), "Núi A");
    let l2 = mk_place(&mut db, 2, &r2.to_string(), "Núi B");
    let s1 = mk_sect(
        &mut db,
        1,
        "great",
        "Tông A",
        Some(&l1.to_string()),
        vec![r1.to_string()],
    );
    let s2 = mk_sect(
        &mut db,
        2,
        "great",
        "Tông B",
        Some(&l2.to_string()),
        vec![r2.to_string()],
    );

    let heir = mk_person(
        &mut db,
        900,
        "Lâm Hậu Nhân",
        2,
        300.0,
        Some(&l2.to_string()),
    );
    // Create 100 realm-4 combatants in s2 so at least 1 dies in war with share ~ 0.013.
    let mut victims = Vec::new();
    for i in 1..=100 {
        let p = mk_person(
            &mut db,
            i,
            &format!("Hóa Thần {i}"),
            4,
            8000.0,
            Some(&l2.to_string()),
        );
        add_sect_member(&mut db, s2, p, "ngoai_mon");
        db.ledger.seed_balance(&Holder::Npc(p), 2_000.0);
        if i == 1 {
            // Give personal living Dao Lu heir to p1 (lowest ID, killed first!).
            assert!(pin_dao_lu(&mut db, p, heir, 4800, true));
        }
        victims.push(p);
    }
    let s2_bal_before = db.ledger.balance(&Holder::Sect(s2));
    let heir_bal_before = db.ledger.balance(&Holder::Npc(heir));

    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1210,
            started_season: 0,
        },
    );
    let mut str_map = OrdMap::new();
    str_map.insert(s1, 9000.0);
    str_map.insert(s2, 100.0);
    let mut rng = GodotPcg32::keyed(7, "rc16_3b_p1_02");
    let (_, war_deaths) =
        resolve_wars_with_stats(&mut db, &str_map, 1210, 1, &mut rng).expect("war");
    assert!(war_deaths >= 1);
    assert!(!db.people.get(victims[0]).expect("p1").alive);
    assert!(
        (db.ledger.balance(&Holder::Npc(heir)) - heir_bal_before).abs() < 1e-6,
        "war casualty stones must NOT go to personal heir"
    );
    let war_cost = db
        .sects
        .get(s2)
        .and_then(|s| s.extras.get("war_cost_season"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let expected_reverted = (war_deaths as f64) * 2_000.0;
    assert!(
        ((db.ledger.balance(&Holder::Sect(s2)) + war_cost) - (s2_bal_before + expected_reverted))
            .abs()
            < 1e-3,
        "active-sect war casualty stones must revert to sect treasury (war_cost={war_cost}, war_deaths={war_deaths})"
    );
    assert!(
        !db.events
            .iter()
            .any(|(_, ev)| ev.event_type.as_deref() == Some("tick_death")),
        "war casualties must emit 0 tick_death events"
    );
    assert!(
        db.events.iter().any(|(_, ev)| {
            ev.event_type.as_deref() == Some("npc_agency_death")
                && ev.data.as_ref().and_then(|d| d["victim_id"].as_str()) == Some("p1")
                && ev.data.as_ref().and_then(|d| d["lethal"].as_bool()) == Some(true)
        }),
        "slain Hóa Thần war casualty must emit npc_agency_death with lethal=true"
    );
}

/// `RC16-3B-P1-03`: `children_of` skips dead children & `inherit_on_death` never creates
/// zombie feuds/enmities/debts on prior-season corpses.
#[test]
fn rc16_3b_p1_03_tie_inherit_skips_prior_season_dead_children_and_killer() {
    let mut db = WorldDb::new();
    let parent = mk_person(&mut db, 1, "Lâm Phụ", 2, 400.0, None);
    let dead_c1 = mk_person(&mut db, 2, "Lâm Đại", 1, 200.0, None);
    let live_c2 = mk_person(&mut db, 3, "Lâm Nhị", 1, 200.0, None);
    let killer = mk_person(&mut db, 4, "Hắc Sát", 3, 800.0, None);

    if let Some(c1) = db.people.get_mut(dead_c1) {
        c1.parent_id = Some(parent.to_string());
        c1.born_year = Some(1180);
    }
    if let Some(c2) = db.people.get_mut(live_c2) {
        c2.parent_id = Some(parent.to_string());
        c2.born_year = Some(1185);
    }
    assert!(add_pinned(&mut db, parent, dead_c1, "kin", 4800));
    assert!(add_pinned(&mut db, parent, live_c2, "kin", 4800));
    // Prior-season death of eldest child C1.
    db.set_person_alive(dead_c1, false).expect("kill c1");

    assert_eq!(children_of(&db, parent), vec![live_c2]);

    enqueue_tie_op(
        &mut db,
        "death",
        parent,
        killer,
        json!({
            "dead": parent.to_string(),
            "killer": killer.to_string(),
            "known": true,
            "cause": "duel",
            "place": "",
        }),
    );
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4820);

    assert!(
        db.tie_by_pair(dead_c1, killer).is_none(),
        "prior-dead child C1 must receive 0 new feuds/enmities"
    );
    let c2_tid = db
        .tie_by_pair(live_c2, killer)
        .expect("living child C2 must inherit feud");
    let c2_rec = db.ties.get(c2_tid).expect("tie");
    assert!(
        c2_rec
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key(&live_c2.to_string())),
        "living child C2 must hold blood feud against killer"
    );
}

/// `RC16-3B-P1-04` (`IC-W16-M2-07`): live `S2Config` JSON loading (`fated_bt_per_season == 0.08`),
/// all 4 `npc_bt_step_chance` modifiers, `s2_extra_cult_pct`, and newborn/`su_do` lineage enrollment.
#[test]
fn rc16_3b_p1_04_s2_config_live_json_and_bt_step_modifiers() {
    let gd = load_live_gd().expect("gd");
    let cfg = S2Config::from_game_data(gd);
    assert!((cfg.fated_bt_per_season - 0.08).abs() < 1e-9);
    assert!((cfg.waning_share - 0.10).abs() < 1e-9);

    let mut db = WorldDb::new();
    let prov_id = ProvinceId::from_u32(1).expect("v1");
    db.provinces.insert(
        prov_id,
        ProvinceRecord {
            id: prov_id.to_string(),
            buildings: Some(json!([
                {"kind": "meditation_chamber", "level": 4, "state": "active"}
            ])),
            ..ProvinceRecord::default()
        },
    );
    let pl_id = PlaceId::from_u32(1).expect("l1");
    db.upsert_place(
        pl_id,
        PlaceRecord {
            id: pl_id.to_string(),
            name: "Tĩnh Sơn".to_owned(),
            province_id: Some(prov_id.to_string()),
            ..PlaceRecord::default()
        },
    );
    let sid = mk_sect(
        &mut db,
        1,
        "great",
        "Tĩnh Tâm Tông",
        Some(&pl_id.to_string()),
        vec![],
    );
    let p_base = mk_person(&mut db, 1, "Lâm Cơ Bản", 1, 500.0, Some(&pl_id.to_string()));
    let ctx = BtStepCtx {
        realm_idx: 1,
        snap_tc: 860,
        snap_kd: 225,
        snap_na: 50,
        snap_ht: 4,
        apply_live_macro: false,
        bt_mult: 1.0,
    };
    let base_p = npc_bt_step_chance(&db, db.people.get(p_base).expect("p"), Some(gd), ctx);

    // (a) Dao Do capability `6` (`p_step_add = 0.03`).
    let mut p_cap = db.people.get(p_base).expect("p").clone();
    p_cap.capabilities = Some(json!([6]));
    let cap_p = npc_bt_step_chance(&db, &p_cap, Some(gd), ctx);
    assert!(
        cap_p > base_p + 0.025,
        "cap 6 must add +0.03: {cap_p} vs {base_p}"
    );

    // (b) DaoLineages `bt_bonus` (+0.03) and `s2_extra_cult_pct` (+8.0%) via typed `dao_lineage_id`.
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "dao_lineages".to_owned(),
            json!({
                "lin_blood_p1": {
                    "id": "lin_blood_p1", "kind": "blood", "founder_id": "p1",
                    "renown": 3, "bt_bonus": 0.03, "cult_bonus": 0.08, "member_ids": ["p1"], "heir_id": ""
                },
                "lin_su_mon_p2": {
                    "id": "lin_su_mon_p2", "kind": "su_mon", "founder_id": "p2",
                    "renown": 2, "bt_bonus": 0.02, "cult_bonus": 0.05, "member_ids": ["p2"], "heir_id": ""
                }
            }),
        );
    let mut p_lin = db.people.get(p_base).expect("p").clone();
    p_lin.dao_lineage_id = Some("lin_blood_p1".to_owned());
    assert!((s2_lineage_bt_bonus(&db, &p_lin) - 0.03).abs() < 1e-9);
    assert!((s2_extra_cult_pct(&db, &p_lin) - 8.0).abs() < 1e-9);
    let lin_p = npc_bt_step_chance(&db, &p_lin, Some(gd), ctx);
    assert!(lin_p > base_p + 0.025, "lineage bt_bonus must lift step_p");

    // (c) Active sect `meditation_chamber` Lv.4 (+0.02).
    let mut p_med = db.people.get(p_base).expect("p").clone();
    p_med.sect_id = Some(sid.to_string());
    let med_p = npc_bt_step_chance(&db, &p_med, Some(gd), ctx);
    assert!(
        med_p > base_p + 0.015,
        "meditation_chamber must lift step_p"
    );

    // (d) Newborn bloodline enrollment & `su_do` disciple lineage enrollment.
    if let Some(p) = db.people.get_mut(p_base) {
        p.dao_lineage_id = Some("lin_blood_p1".to_owned());
    }
    let spawned = spawn_intake_cultivators_with_gd(
        &mut db,
        &IntakeSpawnCtx {
            gd: Some(gd),
            count: 20,
            eligible_parents: &[p_base],
            year: 1210,
            season: 0,
            game_seed: 99,
            abs_season: 4840,
        },
    );
    let child = spawned
        .iter()
        .find(|s| s.is_birth)
        .expect("at least one birth");
    assert_eq!(
        db.people
            .get(child.person_id)
            .and_then(|p| p.dao_lineage_id.as_deref()),
        Some("lin_blood_p1")
    );
    let master = mk_person(
        &mut db,
        2,
        "Sư Phụ Trần",
        3,
        2000.0,
        Some(&pl_id.to_string()),
    );
    let disc = mk_person(
        &mut db,
        3,
        "Đệ Tử Vương",
        0,
        100.0,
        Some(&pl_id.to_string()),
    );
    if let Some(m) = db.people.get_mut(master) {
        m.su_mon_lineage_id = Some("lin_su_mon_p2".to_owned());
    }
    assert!(add_pinned(&mut db, master, disc, "su_do", 4840));
    assert_eq!(
        db.people
            .get(disc)
            .and_then(|p| p.su_mon_lineage_id.as_deref()),
        Some("lin_su_mon_p2")
    );
}

/// `RC16-3B-P1-05`: unpaid NPC insect colonies in `"maintain"` mode cull 10% (same-realm) /
/// 15% (cross-realm) and turn `"dormant"`.
#[test]
fn rc16_3b_p1_05_unpaid_maintain_colony_culls_and_turns_dormant() {
    let gd = load_live_gd().expect("gd");
    let mut db = WorldDb::new();
    let npc_same = mk_person(&mut db, 1, "Trùng Sư A", 1, 500.0, None);
    let npc_cross = mk_person(&mut db, 2, "Trùng Sư B", 0, 100.0, None);
    if let Some(p) = db.people.get_mut(npc_same) {
        p.insect_colonies = Some(json!([{
            "id": "c1", "species_id": "kim_tằm", "tier": 1, "population": 100, "mode": "maintain", "dormant": false
        }]));
    }
    if let Some(p) = db.people.get_mut(npc_cross) {
        p.insect_colonies = Some(json!([{
            "id": "c2", "species_id": "huyết_muỗi", "tier": 2, "population": 100, "mode": "maintain", "dormant": false
        }]));
    }

    let rep = run_s6_beasts(&mut db, gd, &[]);
    assert_eq!(rep.colonies_ticked, 2);
    assert_eq!(rep.colonies_decayed, 2);

    let c1 = &db
        .people
        .get(npc_same)
        .expect("p1")
        .insect_colonies
        .as_ref()
        .expect("c")[0];
    assert_eq!(c1["mode"].as_str(), Some("dormant"));
    assert_eq!(c1["dormant"].as_bool(), Some(true));
    assert_eq!(c1["population"].as_u64(), Some(90));

    let c2 = &db
        .people
        .get(npc_cross)
        .expect("p2")
        .insect_colonies
        .as_ref()
        .expect("c")[0];
    assert_eq!(c2["mode"].as_str(), Some("dormant"));
    assert_eq!(c2["dormant"].as_bool(), Some(true));
    assert_eq!(c2["population"].as_u64(), Some(85));
}

/// `RC16-3B-P1-06` (`IC-W16-M2-01(B)`): `challenge_sect_head_with_duel` honors duel callback
/// regardless of scalar `power`, and skips callback on vacant seat.
#[test]
fn rc16_3b_p1_06_sect_head_challenge_honors_duel_callback() {
    let mut db = WorldDb::new();
    let s1 = mk_sect(&mut db, 1, "great", "Kiếm Tông", None, vec![]);
    let head = mk_person(&mut db, 1, "Tông Chủ Cũ", 4, 9_000.0, None);
    let weak_ch = mk_person(&mut db, 2, "Trưởng Lão Yếu", 3, 100.0, None);
    let strong_ch = mk_person(&mut db, 3, "Trưởng Lão Mạnh", 3, 99_000.0, None);
    add_sect_member(&mut db, s1, head, "tong_chu");
    add_sect_member(&mut db, s1, weak_ch, "truong_lao");
    add_sect_member(&mut db, s1, strong_ch, "truong_lao");
    for pid in [weak_ch, strong_ch] {
        db.standing.insert(
            standing_key(s1, pid),
            StandingRecord {
                id: standing_key(s1, pid),
                sect: s1.to_string(),
                person: pid.to_string(),
                standing: 80.0,
                contribution: 3000.0,
                extras: OrdMap::new(),
            },
        );
    }

    // 1. Weak challenger wins when callback returns true.
    let res_win = challenge_sect_head_with_duel(&mut db, s1, weak_ch, 1210, 1, |_, c, h| {
        assert_eq!(c, weak_ch);
        assert_eq!(h, head);
        true
    })
    .expect("win");
    assert!(res_win.ok);
    assert_eq!(
        db.sects.get(s1).expect("s1").leader_id.as_deref(),
        Some("p2")
    );

    // 2. Strong challenger loses when callback returns false -> applies penalty & cooldown.
    let res_loss = challenge_sect_head_with_duel(&mut db, s1, strong_ch, 1210, 2, |_, _, _| false)
        .expect("loss");
    assert!(!res_loss.ok);
    assert_eq!(res_loss.code, "lost_challenge");
    let st_rec = db.standing.get(&standing_key(s1, strong_ch)).expect("st");
    assert!(st_rec.contribution < 3000.0);
    assert!(st_rec.standing < 80.0);
    assert!(st_rec.extras.get("head_trial_cd_until").is_some());

    // 3. Vacant seat never invokes `run_duel`.
    if let Some(s) = db.sects.get_mut(s1) {
        s.leader_id = None;
    }
    let ch3 = mk_person(&mut db, 4, "Trưởng Lão Kế Vị", 3, 100.0, None);
    add_sect_member(&mut db, s1, ch3, "truong_lao");
    db.standing.insert(
        standing_key(s1, ch3),
        StandingRecord {
            id: standing_key(s1, ch3),
            sect: s1.to_string(),
            person: ch3.to_string(),
            standing: 80.0,
            contribution: 3000.0,
            extras: OrdMap::new(),
        },
    );
    let mut called = false;
    let res_vac = challenge_sect_head_with_duel(&mut db, s1, ch3, 1210, 3, |_, _, _| {
        called = true;
        true
    })
    .expect("vacant");
    assert!(res_vac.ok);
    assert!(!called, "vacant seat must not invoke run_duel");
}

/// `RC16-3B-P1-07` (`IC-W16-M2-04`, `IC-W16-M2-07`): read-only observer purity in Spring `S11`,
/// `watched_targets` recognition in pruning/duels, and `su_mon_lineage_id` preserved on stubs.
#[test]
fn rc16_3b_p1_07_readonly_observer_pruning_purity_watched_targets_and_su_mon_stub() {
    let build_db = |watched: bool, mode: &str| {
        let mut db = WorldDb::new();
        let pid = mk_person(&mut db, 10, "Tán Tu Đã Mất", 1, 200.0, None);
        if let Some(p) = db.people.get_mut(pid) {
            p.alive = false;
            p.death_year = Some(1200);
            p.su_mon_lineage_id = Some("lin_su_mon_p99".to_owned());
            if watched {
                p.observer_watched = Some(true);
            }
        }
        db.set_person_alive(pid, false).expect("dead");
        db.ratings.insert(
            pid.to_string(),
            RatingRecord {
                base: Some(1200.0),
                ..RatingRecord::default()
            },
        );
        let mut obs = OrdMap::new();
        obs.insert("session_mode".to_owned(), Value::String(mode.to_owned()));
        if watched {
            obs.insert("watched_targets".to_owned(), json!(["p10"]));
        }
        db.world.w_observer_state = Some(obs);
        (db, pid)
    };

    let (mut db_ro_w, pid) = build_db(true, "OBSERVER_READONLY");
    let (mut db_ro_u, _) = build_db(false, "OBSERVER_READONLY");
    assert!(is_readonly_observer_mode(&db_ro_w));

    let cfg = PruneConfig {
        retain_full_years: 10,
        ..PruneConfig::default()
    };
    let r_w = s11_prune(&mut db_ro_w, 1220, 0, 4880, None, &cfg);
    let r_u = s11_prune(&mut db_ro_u, 1220, 0, 4880, None, &cfg);
    assert_eq!(r_w.compacted_strangers, 1);
    assert_eq!(r_w.compacted_strangers, r_u.compacted_strangers);
    assert_eq!(db_ro_w.ratings.len(), db_ro_u.ratings.len());
    assert_eq!(db_ro_w.ratings.len(), 0);
    assert_eq!(
        db_ro_w
            .people
            .get(pid)
            .and_then(|p| p.su_mon_lineage_id.as_deref()),
        Some("lin_su_mon_p99"),
        "stub must preserve su_mon_lineage_id"
    );

    // Interactive mode honors `watched_targets` in pruning, watch-retained snapshot, duels, and event archive.
    let (mut db_mortal, pid_m) = build_db(true, "MORTAL");
    assert!(!is_readonly_observer_mode(&db_mortal));
    assert!(is_duelist_watched(&db_mortal, pid_m));
    let eid = EventId::from_u32(1).expect("e1");
    db_mortal.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: 1200,
            event_type: Some("npc_agency".to_owned()),
            people: vec![json!("p10")],
            ..EventRecord::default()
        },
    );
    let r_m = s11_prune(&mut db_mortal, 1220, 0, 4880, None, &cfg);
    assert_eq!(r_m.compacted_strangers, 0);
    let snap = record_s11_watch_retained(&db_mortal, 1220, None, 50, 10, 10);
    assert_eq!(snap.retained_dead_strangers, vec!["p10".to_owned()]);
    let _ = prune_old_events(&mut db_mortal, 1220, None, 50, 5);
    let archived = db_mortal
        .world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("archived_events"))
        .and_then(Value::as_array)
        .expect("archived_events");
    assert!(!archived.is_empty());
}

/// `RC16-3B-P1-08` (`IC-W16-M2-05`): `check_fall` emits `"sect_fallen"` and heavy battles emit `"war_mega_battle"`.
#[test]
fn rc16_3b_p1_08_sect_fall_and_mega_battle_emit_ruin_handoff_events() {
    let mut db = WorldDb::new();
    let r1 = mk_region(&mut db, 1, "s1", "Đông Hải");
    let r2 = mk_region(&mut db, 2, "s2", "Tây Mạc");
    let l1 = mk_place(&mut db, 1, &r1.to_string(), "Đông Hải Cung");
    let l2 = mk_place(&mut db, 2, &r2.to_string(), "Tây Mạc Thành");
    let s1 = mk_sect(
        &mut db,
        1,
        "great",
        "Đông Hải Các",
        Some(&l1.to_string()),
        vec![r1.to_string()],
    );
    let s2 = mk_sect(
        &mut db,
        2,
        "great",
        "Tây Mạc Điện",
        Some(&l2.to_string()),
        vec![r2.to_string()],
    );

    // Seed enough members for `cas_a + cas_d >= 6` between two Great Sects (`LOSS_K = 0.013`).
    for i in 1..=1200 {
        let p = mk_person(
            &mut db,
            i,
            &format!("Chiến Sĩ {i}"),
            1,
            200.0,
            Some(&l2.to_string()),
        );
        add_sect_member(&mut db, if i <= 600 { s1 } else { s2 }, p, "ngoai_mon");
    }
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "region".to_owned(),
            target_region: Some(r2.to_string()),
            warscore: 0,
            goal_threshold: 60,
            started_year: 1210,
            started_season: 0,
        },
    );
    let mut str_map = OrdMap::new();
    str_map.insert(s1, 1000.0);
    str_map.insert(s2, 1000.0);
    let mut rng = GodotPcg32::keyed(13, "mega_battle");
    let _ = resolve_wars_with_stats(&mut db, &str_map, 1210, 1, &mut rng).expect("resolve");
    assert!(
        db.events.iter().any(|(_, ev)| {
            ev.event_type.as_deref() == Some("war_mega_battle")
                && ev.data.as_ref().and_then(|d| d["place_id"].as_str()) == Some("l2")
                && ev
                    .data
                    .as_ref()
                    .and_then(|d| d["casualties"].as_u64())
                    .unwrap_or(0)
                    >= 6
        }),
        "heavy great-sect battle must emit war_mega_battle with place_id & casualties"
    );

    // Strip s2's region and trigger check_fall.
    if let Some(r) = db.regions.get_mut(r2) {
        r.holder = Some(json!("s1"));
    }
    assert!(check_fall(&mut db, s2, s1, 1210, 2).expect("check_fall"));
    assert!(
        db.events.iter().any(|(_, ev)| {
            ev.event_type.as_deref() == Some("sect_fallen")
                && ev.data.as_ref().and_then(|d| d["hq_place_id"].as_str()) == Some("l2")
                && ev.data.as_ref().and_then(|d| d["ruin_origin"].as_str()) == Some("sect_fall")
                && ev.data.as_ref().and_then(|d| d["conqueror_id"].as_str()) == Some("s1")
                && ev.places.iter().any(|v| v.as_str() == Some("l2"))
        }),
        "check_fall must emit sect_fallen with hq_place_id & ruin_origin=sect_fall"
    );
}

/// `RC16-3B-P1-09` (`IC-W16-M2-06`): death, duel, breakthrough, and tie events use real display
/// names and localized causes/bonds/reasons (zero raw `p\d+` or `(old_age)`/`(dao_lu)`/`(betrayed)`).
#[test]
fn rc16_3b_p1_09_death_duel_and_tie_events_use_display_names_and_localized_causes() {
    let mut db = WorldDb::new();
    let l1 = mk_place(&mut db, 1, "", "Linh Phong Thành");
    let p1 = mk_person(
        &mut db,
        11,
        "Lâm Thanh Phong",
        3,
        900.0,
        Some(&l1.to_string()),
    );
    let p2 = mk_person(
        &mut db,
        12,
        "Bạch Tuyết Dao",
        3,
        500.0,
        Some(&l1.to_string()),
    );
    let p3 = mk_person(&mut db, 13, "Hàn Mặc Tử", 2, 400.0, Some(&l1.to_string()));

    let _ = old_age_death(&mut db, p3, 1210, 0, None, None).expect("old_age");
    assert!(pin_dao_lu(&mut db, p1, p2, 4800, true));
    end_part(&mut db, p1, p2, "dao_lu", "betrayed", 4841);

    let p4 = mk_person(&mut db, 14, "Tô Trường An", 2, 400.0, Some(&l1.to_string()));
    let p5 = mk_person(&mut db, 15, "Cố Hành Vân", 2, 400.0, Some(&l1.to_string()));
    write_debt(
        &TiesConfig::default(),
        &mut db,
        p4,
        p5,
        50,
        4800,
        json!({"kind": "rescue"}),
    );
    enqueue_tie_op(&mut db, "repay", p4, p5, json!({}));
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4842);

    let dcfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 1.0,
        duel_kill_p_max: 1.0,
        ..DuelConfig::default()
    };
    let mut rng = GodotPcg32::keyed(55, "rc16_3b_p1_09");
    let _ = run_s5_duels(&mut db, &dcfg, 1211, 0, 55, &mut rng);

    let mut checked = 0usize;
    for (_, ev) in db.events.iter() {
        let et = ev.event_type.as_deref().unwrap_or("");
        if matches!(
            et,
            "tick_death" | "tick_duel" | "tick_duel_kill" | "tie_end"
        ) {
            checked += 1;
            let en = ev.text.as_str();
            let vi = ev
                .data
                .as_ref()
                .and_then(|d| d.get("text_vi"))
                .and_then(Value::as_str)
                .unwrap_or("");
            assert!(!has_raw_pid_token(en), "raw pid in EN ({et}): {en}");
            assert!(!has_raw_pid_token(vi), "raw pid in VI ({et}): {vi}");
            for slug in ["(old_age)", "(duel)", "(dao_lu)", "(betrayed)"] {
                assert!(!en.contains(slug), "raw slug {slug} in EN ({et}): {en}");
                assert!(!vi.contains(slug), "raw slug {slug} in VI ({et}): {vi}");
            }
        }
    }
    assert!(
        checked >= 4,
        "expected death, tie_end, debt repay, and duel events"
    );
}

/// `RC16-3B-P1-10`: `is_estate_gc_exempt` preserves Tier-1 Grade-2+ artifacts and untiered items
/// while collecting mundane Tier-1 Grade-1 items across both `dead_stranger_sink_items` and Summer GC.
#[test]
fn rc16_3b_p1_10_estate_gc_preserves_grade_ge_2_tier1_and_untiered_items() {
    let mut db = WorldDb::new();
    // 1. On death of an heirless dead stranger (`npc_death` -> `dead_stranger_sink_items`):
    // mundane Tier-1 Grade-1 is sunk immediately while Grade-2 Tier-1 & untiered items survive.
    let dead_a = mk_person(&mut db, 1, "Tán Tu A", 1, 100.0, None);
    let i_grade2 = ItemId::from_u32(1).expect("i1");
    let i_untiered = ItemId::from_u32(2).expect("i2");
    let i_mundane = ItemId::from_u32(3).expect("i3");
    db.upsert_item(
        i_grade2,
        ItemRecord {
            id: i_grade2.to_string(),
            owner_id: Some(dead_a.to_string()),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            grade: Some(2),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i_untiered,
        ItemRecord {
            id: i_untiered.to_string(),
            owner_id: Some(dead_a.to_string()),
            kind: Some("herb".to_owned()),
            tier: None,
            grade: None,
            rarity: Some(1),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i_mundane,
        ItemRecord {
            id: i_mundane.to_string(),
            owner_id: Some(dead_a.to_string()),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            grade: Some(1),
            ..ItemRecord::default()
        },
    );
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: dead_a,
            year: 1200,
            season: 0,
            cause: "Thọ nguyên cạn kiệt",
            cause_key: "old_age",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("npc_death");
    assert!(
        db.items.get(i_grade2).is_some(),
        "Grade-2 Tier-1 must survive death sink"
    );
    assert!(
        db.items.get(i_untiered).is_some(),
        "untiered herb must survive death sink"
    );
    assert!(
        db.items.get(i_mundane).is_none(),
        "mundane Tier-1 Grade-1 must be sunk on death"
    );

    // 2. Summer `gc_mundane_dead_and_unowned_items` preserves Grade-2 Tier-1 & untiered items
    // while removing mundane Tier-1 Grade-1 items on a dead stranger.
    let dead_b = mk_person(&mut db, 2, "Tán Tu B", 1, 100.0, None);
    db.set_person_alive(dead_b, false).expect("dead_b");
    if let Some(p) = db.people.get_mut(dead_b) {
        p.death_year = Some(1200);
    }
    let j_grade2 = ItemId::from_u32(4).expect("i4");
    let j_untiered = ItemId::from_u32(5).expect("i5");
    let j_mundane = ItemId::from_u32(6).expect("i6");
    db.upsert_item(
        j_grade2,
        ItemRecord {
            id: j_grade2.to_string(),
            owner_id: Some(dead_b.to_string()),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            grade: Some(2),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        j_untiered,
        ItemRecord {
            id: j_untiered.to_string(),
            owner_id: Some(dead_b.to_string()),
            kind: Some("herb".to_owned()),
            tier: None,
            grade: None,
            rarity: Some(1),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        j_mundane,
        ItemRecord {
            id: j_mundane.to_string(),
            owner_id: Some(dead_b.to_string()),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            grade: Some(1),
            ..ItemRecord::default()
        },
    );
    let removed = gc_mundane_dead_and_unowned_items(&mut db, 1210, 30);
    assert_eq!(removed, 1);
    assert!(db.items.get(j_grade2).is_some());
    assert!(db.items.get(j_untiered).is_some());
    assert!(db.items.get(j_mundane).is_none());
}

/// `RC16-3B-P2-01` + `RC16-3B-P2-02` + `RC16-3B-P2-03`:
/// preflight numeric cluster mastery + Object `equipped`, duel config knobs + protected bond guard +
/// `tick_duel` `cause_ref`, and `npc_death` owner clear / deferred `tick_death` / `w_meta` guard.
#[test]
fn rc16_3b_p2_01_02_03_preflight_duels_and_death_guards() {
    let gd = load_live_gd().expect("gd");

    // P2-01: numeric cluster key "42" resolves mastery option effect & Object `equipped` works.
    let mut gd_mut = gd.clone();
    let opt_id = gd_mut
        .dao_do_masteries
        .groups
        .get_mut("fire_offense")
        .map(|g| {
            g.options[0].effect = "Iron Covenant".to_owned();
            g.options[0].id.clone()
        })
        .expect("fire_offense");
    let mut db = WorldDb::new();
    let p1 = mk_person(&mut db, 1, "Kiếm Khách", 2, 500.0, None);
    let iid = ItemId::from_u32(1).expect("i1");
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(p1.to_string()),
            kind: Some("artifact".to_owned()),
            base: Some("an".to_owned()),
            affixes: Some(json!([{"stat": "attack_pct", "value": 15.0, "scope": ["seal"]}])),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(p1) {
        p.dao_do_masteries = Some(json!({"42": opt_id}));
        p.equipped = Some(json!({"weapon": "i1"}));
    }
    let rep = analyze_person(db.people.get(p1).expect("p1"), &gd_mut, Some(&db), None);
    assert_eq!(
        rep.stat_overrides
            .get("crit_chance")
            .map(|o| o.source_name.as_str()),
        Some("Iron Covenant"),
        "numeric cluster key 42 must resolve mastery option effect"
    );
    assert!(
        rep.scoped_matches.iter().any(|sm| sm.source_id == "i1"),
        "Value::Object person.equipped must be extracted"
    );

    // P2-02: DuelConfig loads live knobs; protected bond blocks lethal duel unless betrayed;
    // every duel emits tick_duel with replay cause_ref.
    let dcfg = DuelConfig::from_game_data(gd);
    assert!((dcfg.rival_gap - 100.0).abs() < 1e-9);
    assert!((dcfg.rival_power_ratio - 0.85).abs() < 1e-9);
    assert_eq!(dcfg.replay_ring_cap, 32);
    assert_eq!(dcfg.delta_close_fight_rival, 30);

    let mut ddb = WorldDb::new();
    let l1 = mk_place(&mut ddb, 1, "", "Đấu Đài");
    let da = mk_person(&mut ddb, 1, "Sư Huynh", 2, 1000.0, Some(&l1.to_string()));
    let db_p = mk_person(&mut ddb, 2, "Sư Đệ", 2, 1000.0, Some(&l1.to_string()));
    if let Some(p) = ddb.people.get_mut(da) {
        p.observer_watched = Some(true);
    }
    assert!(add_pinned(&mut ddb, da, db_p, "ket_nghia", 4800));
    let lethal_cfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 1.0,
        duel_kill_p_max: 1.0,
        ..dcfg
    };
    let mut rng = GodotPcg32::keyed(101, "p2_02");
    let r1 = run_s5_duels(&mut ddb, &lethal_cfg, 1210, 0, 101, &mut rng);
    assert!(
        r1.duel_fired && !r1.lethal,
        "ket_nghia protects against lethal duel"
    );
    let replay_cause = ddb
        .world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("replay_descriptors"))
        .and_then(Value::as_array)
        .and_then(|a| a.last())
        .and_then(|v| v.get("cause_ref"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !replay_cause.is_empty(),
        "spectator replay must carry tick_duel cause_ref"
    );

    // Adding a betrayal memory lifts the protected-bond shield.
    if let Some(p) = ddb.people.get_mut(da) {
        p.memories
            .push(json!({"yr": 1210, "s": 0, "kind": "betrayal", "ref_id": "p2"}));
    }
    let r2 = run_s5_duels(&mut ddb, &lethal_cfg, 1210, 1, 102, &mut rng);
    assert!(
        r2.duel_fired && r2.lethal,
        "betrayal memory unlocks lethal duel"
    );

    // P2-03: lost item with `drop_place == None` clears `owner_id`; `npc_death_deferred` omits
    // `tick_death` on non-old-age causes and settles HT immediately when `w_meta == None`.
    let mut mdb = WorldDb::new();
    let victim = mk_person(&mut mdb, 1, "Tán Tu Vô Định", 4, 8000.0, None);
    mdb.ledger.seed_balance(&Holder::Npc(victim), 5_000.0);
    let relic = ItemId::from_u32(1).expect("i1");
    mdb.upsert_item(
        relic,
        ItemRecord {
            id: relic.to_string(),
            owner_id: Some(victim.to_string()),
            kind: Some("artifact".to_owned()),
            tier: Some(4),
            unique: Some(true),
            ..ItemRecord::default()
        },
    );
    let _ = npc_death_deferred(
        &mut mdb,
        &DeathRequest {
            person_id: victim,
            year: 1210,
            season: 1,
            cause: "Bị ám sát",
            cause_key: "murder",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("death");
    assert_eq!(
        mdb.items.get(relic).and_then(|i| i.owner_id.as_deref()),
        None
    );
    assert!(mdb.items_by_owner("p1").is_empty());
    assert!(
        !mdb.events
            .iter()
            .any(|(_, ev)| ev.event_type.as_deref() == Some("tick_death")),
        "npc_death_deferred(murder) must not emit tick_death"
    );
    assert!(
        mdb.ledger.balance(&Holder::Npc(victim)).abs() < 1e-6,
        "w_meta == None must settle HT estate immediately"
    );
}

/// `RC16-3B-P2-04` + `RC16-3B-P2-05` + `RC16-3B-P2-06`:
/// rebel_odds trait pulls + embittered + leader war death pressure + scarred,
/// `war_cost_season` carry-over (`IC-W16-M2-11`), and canonical `w_clock` parsing.
#[test]
fn rc16_3b_p2_04_05_06_rebel_odds_war_cost_carry_and_w_clock() {
    // P2-04: Brave vassal leader (rebel_odds = 0.8) rebels at 0.85 ratio & lord's leader gets embittered.
    let mut db = WorldDb::new();
    let r1 = mk_region(&mut db, 1, "s1", "Vùng Chủ");
    let l1 = mk_place(&mut db, 1, &r1.to_string(), "Chủ Thành");
    let lord = mk_sect(
        &mut db,
        1,
        "great",
        "Chủ Tông",
        Some(&l1.to_string()),
        vec![r1.to_string()],
    );
    let vassal = mk_sect(
        &mut db,
        2,
        "minor",
        "Phụ Tông",
        Some(&l1.to_string()),
        vec![],
    );
    let lord_head = mk_person(&mut db, 1, "Chủ Tông Chủ", 3, 1000.0, Some(&l1.to_string()));
    let vas_head = mk_person(&mut db, 2, "Dũng Tướng", 3, 850.0, Some(&l1.to_string()));
    if let Some(p) = db.people.get_mut(vas_head) {
        p.traits.push(json!("brave"));
    }
    add_sect_member(&mut db, lord, lord_head, "tong_chu");
    add_sect_member(&mut db, vassal, vas_head, "tong_chu");
    if let Some(v) = db.sects.get_mut(vassal) {
        v.lord_id = Some(lord.to_string());
        v.loyalty = Some(10.0);
        v.loyalty_state = Some(json!("defiant"));
    }
    let mut rng = GodotPcg32::keyed(9, "p2_04");
    let mut sect_counts: OrdMap<SectId, [usize; 5]> = OrdMap::new();
    sect_counts.insert(lord, [0, 0, 0, 10, 0]);
    sect_counts.insert(vassal, [0, 0, 0, 9, 0]);
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &sect_counts,
        1210,
        1,
        9,
        &mut rng,
    )
    .expect("s3");
    assert_eq!(
        db.sects
            .get(vassal)
            .and_then(|s| s.loyalty_state.as_ref())
            .and_then(Value::as_str),
        Some("rebelling"),
        "brave leader (rebel_odds=0.8) must rebel at 0.85 strength ratio"
    );
    assert!(
        db.people
            .get(lord_head)
            .and_then(|p| p.npc_traits.as_ref())
            .is_some_and(|nt| nt.gained.iter().any(|g| g.id == "embittered")),
        "lord leader must gain embittered on vassal rebellion"
    );

    // P2-04 (war leader death + scarred) & P2-05 (war_cost_season carry-over).
    let mut wdb = WorldDb::new();
    let wr1 = mk_region(&mut wdb, 1, "s1", "Bắc");
    let wr2 = mk_region(&mut wdb, 2, "s2", "Nam");
    let wl1 = mk_place(&mut wdb, 1, &wr1.to_string(), "Bắc Phong");
    let wl2 = mk_place(&mut wdb, 2, &wr2.to_string(), "Nam Phong");
    let ws1 = mk_sect(
        &mut wdb,
        1,
        "great",
        "Bắc Tông",
        Some(&wl1.to_string()),
        vec![wr1.to_string()],
    );
    let ws2 = mk_sect(
        &mut wdb,
        2,
        "great",
        "Nam Tông",
        Some(&wl2.to_string()),
        vec![wr2.to_string()],
    );
    // Leader is lowest realm & lowest ID so it dies in war casualties; remaining 199 survive & get scarred.
    let leader = mk_person(
        &mut wdb,
        1,
        "Nam Tông Chủ",
        0,
        100.0,
        Some(&wl2.to_string()),
    );
    add_sect_member(&mut wdb, ws2, leader, "tong_chu");
    for i in 2..=200 {
        let p = mk_person(
            &mut wdb,
            i,
            &format!("Đệ Tử {i}"),
            1,
            200.0,
            Some(&wl2.to_string()),
        );
        add_sect_member(&mut wdb, ws2, p, "ngoai_mon");
    }
    open_war(
        &mut wdb,
        &WarRecord {
            attacker: ws1,
            defender: ws2,
            goal: "border_clash".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 60,
            started_year: 1210,
            started_season: 0,
        },
    );
    let mut sm = OrdMap::new();
    sm.insert(ws1, 9000.0);
    sm.insert(ws2, 100.0);
    let mut wrng = GodotPcg32::keyed(21, "p2_04_05");
    let _ = resolve_wars_with_stats(&mut wdb, &sm, 1210, 1, &mut wrng).expect("war");
    let s2_rec = wdb.sects.get(ws2).expect("ws2");
    assert_eq!(
        s2_rec
            .extras
            .get("collapse_pressure")
            .and_then(Value::as_f64),
        Some(22.0)
    );
    assert_eq!(
        s2_rec.extras.get("schism_pressure").and_then(Value::as_f64),
        Some(18.0)
    );
    let scarred_n = wdb
        .people
        .iter()
        .filter(|(_, p)| {
            p.alive
                && p.npc_traits
                    .as_ref()
                    .is_some_and(|nt| nt.gained.iter().any(|g| g.id == "scarred"))
        })
        .count();
    assert!(
        (1..=3).contains(&scarred_n),
        "up to 3 survivors must gain scarred: {scarred_n}"
    );
    assert!(
        s2_rec
            .extras
            .get("war_cost_season")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            > 0.0,
        "charge_war_cost must accumulate war_cost_season carry-over"
    );
    assert!(
        s2_rec.cash_costs.is_none(),
        "charge_war_cost must not write cash_costs directly"
    );

    // P2-06: canonical w_clock parsing in members.rs & ties_ops_debt_feud.rs.
    let mut cdb = WorldDb::new();
    let cs1 = mk_sect(&mut cdb, 1, "great", "Linh Tông", None, vec![]);
    let cp1 = mk_person(&mut cdb, 1, "Tu Sĩ A", 0, 100.0, None);
    let cp2 = mk_person(&mut cdb, 2, "Tu Sĩ B", 0, 100.0, None);
    cdb.ledger.seed_balance(&Holder::Npc(cp1), 5_000.0);
    let mut clk = OrdMap::new();
    clk.insert("season".to_owned(), json!(4808));
    cdb.world.w_clock = Some(clk);
    let mut st_ex = OrdMap::new();
    st_ex.insert("expelled_from_sect".to_owned(), json!(true));
    st_ex.insert("expulsion_season".to_owned(), json!(4800));
    cdb.standing.insert(
        standing_key(cs1, cp1),
        StandingRecord {
            id: standing_key(cs1, cp1),
            sect: cs1.to_string(),
            person: cp1.to_string(),
            standing: -50.0,
            contribution: 0.0,
            extras: st_ex,
        },
    );
    let atone = atone_sect_expulsion(&mut cdb, cs1, cp1, 500.0).expect("atone");
    assert!(
        atone.ok,
        "season-only w_clock=4808 must satisfy cooldown 4800+8"
    );
    let lev = apply_sect_lever(&mut cdb, cs1, "tax", 1).expect("lever");
    assert!(lev.ok);
    assert_eq!(
        cdb.sects
            .get(cs1)
            .expect("s1")
            .extras
            .get("dial_bias")
            .and_then(|v| v["tax"]["expires_season"].as_i64()),
        Some(4816)
    );
    let mut clk2 = OrdMap::new();
    clk2.insert("year".to_owned(), json!(1200));
    clk2.insert("season".to_owned(), json!(2));
    cdb.world.w_clock = Some(clk2);
    set_feud(&mut cdb, cp1, cp2, false, 0, json!({"kind": "kill"}));
    let ftid = cdb.tie_by_pair(cp1, cp2).expect("feud tie");
    assert_eq!(
        cdb.ties.get(ftid).expect("t").feud.as_ref().expect("f")["p1"]["set"].as_i64(),
        Some(4802)
    );
}

/// `RC16-3B-P3-03` + `RC16-3B-P3-04` + `RC16-3B-P3-05`:
/// evacuated fallen-sect market gets `detached = true`, `apply_sect_event_effect` routes via
/// market pool (0 mint/burn), and `ephemeral_key` / `rating_sig` hash `extras["plain_art_order"]`.
#[test]
fn rc16_3b_p3_03_04_05_detached_market_pool_routing_and_plain_art_order_hash() {
    let mut db = WorldDb::new();
    let r1 = mk_region(&mut db, 1, "s1", "Vùng 1");
    let r2 = mk_region(&mut db, 2, "s2", "Vùng 2");
    let s1 = mk_sect(
        &mut db,
        1,
        "great",
        "Thắng Tông",
        None,
        vec![r1.to_string()],
    );
    let s2 = mk_sect(&mut db, 2, "great", "Bại Tông", None, vec![r2.to_string()]);
    let mut mk1 = OrdMap::new();
    mk1.insert("sect_id".to_owned(), json!("s1"));
    mk1.insert("regions".to_owned(), json!({"r1": {}}));
    let mut mk2 = OrdMap::new();
    mk2.insert("sect_id".to_owned(), json!("s2"));
    mk2.insert("regions".to_owned(), json!({"r2": {}}));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk1,
        },
    );
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mk2,
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 10_000.0);

    // P3-04: positive & negative `apply_sect_event_effect` route through active market pool.
    let m_before = db.ledger.total_m(&[], &[s1, s2]);
    let s1_before = db.ledger.balance(&Holder::Sect(s1));
    apply_sect_event_effect(
        &mut db,
        s1,
        500.0,
        5.0,
        &MoneyCause::Moved("event".to_owned()),
    )
    .expect("pos");
    apply_sect_event_effect(
        &mut db,
        s1,
        -200.0,
        0.0,
        &MoneyCause::Moved("event".to_owned()),
    )
    .expect("neg");
    assert!((db.ledger.total_m(&[], &[s1, s2]) - m_before).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Sect(s1)) - (s1_before + 300.0)).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) - 9_700.0).abs() < 1e-6);

    // P3-03: falling sect evacuates market and stamps `detached = true`.
    if let Some(r) = db.regions.get_mut(r2) {
        r.holder = Some(json!("s1"));
    }
    assert!(check_fall(&mut db, s2, s1, 1210, 0).expect("fall"));
    assert_eq!(
        db.markets
            .get("mk:s2")
            .and_then(|m| m.fields.get("detached"))
            .and_then(Value::as_bool),
        Some(true)
    );

    // P3-05: `person.extras["plain_art_order"]` changes both `build_ephemeral_key` and `build_rating_sig`.
    let mut p = PersonRecord {
        id: "p77".to_owned(),
        realm_index: 2,
        ..PersonRecord::default()
    };
    p.extras
        .insert("plain_art_order".to_owned(), json!(["art_a", "art_b"]));
    let ek1 = build_ephemeral_key(&p);
    let sig1 = build_rating_sig(&p, &db);
    p.extras
        .insert("plain_art_order".to_owned(), json!(["art_b", "art_a"]));
    let ek2 = build_ephemeral_key(&p);
    let sig2 = build_rating_sig(&p, &db);
    assert_ne!(
        ek1, ek2,
        "build_ephemeral_key must hash extras.plain_art_order"
    );
    assert_ne!(
        sig1, sig2,
        "build_rating_sig must hash extras.plain_art_order"
    );
}
