//! Wave 2 `T-064` `sim-story` regression tests (`RC-004`, `RC-039`):
//! 1. Same-season marriage (`tick_s8_marriages`) + death leaves zero living-to-dead spouse links
//!    and recovers stale dead `spouse_id` references without treating survivors as married.
//! 2. `dao_lineages` `take_protege` milestone routes `master_id` strictly through
//!    `sim_world::ties::Ties::set_master`, keeping `master_id` and `pin["su_do"]` symmetric.

use serde_json::json;
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId};
use sim_data::{
    DataVal, InteractionVerbDef, Interner, NpcDialogueLinesDef, NpcInteractionsDef, PersonRecord,
    PlaceRecord,
};
use sim_state::WorldDb;
use sim_story::agency::milestones::step_milestones;
use sim_story::cast_life::marriages::{can_pair_marry, has_living_spouse_id, tick_s8_marriages};
use sim_story::interaction::{VerbExecReq, exec_verb_from_data};
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::tick_ctx::TickCtx;
use sim_world::ties::{Ties, TiesConfig, has_pin, master_of, run_s8b_ties};

fn mk_place(db: &mut WorldDb, raw: u32) -> PlaceId {
    let lid = PlaceId::from_u32(raw).unwrap_or_else(|| unreachable!());
    db.upsert_place(
        lid,
        PlaceRecord {
            id: format!("l{raw}"),
            name: format!("Town {raw}"),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    lid
}

fn mk_npc(db: &mut WorldDb, raw: u32, name: &str, gender: &str, realm: i64, loc: &str) -> PersonId {
    let pid = PersonId::from_u32(raw).unwrap_or_else(|| unreachable!());
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            gender: Some(gender.to_owned()),
            alive: true,
            age: 25.0,
            realm_index: realm,
            location_id: Some(loc.to_owned()),
            home_id: Some(loc.to_owned()),
            ..PersonRecord::default()
        },
    );
    pid
}

fn mk_ctx(year: i32, season: u32, seed: u64) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id: None,
        observer_only: false,
        news: Vec::new(),
    }
}

#[test]
fn rc004_procedural_marriage_then_same_season_death_and_stale_corpse_recovery() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_npc(&mut db, 1, "Tran Minh", "male", 2, "l1");
    let b = mk_npc(&mut db, 2, "Le Hoa", "female", 2, "l1");
    let c = mk_npc(&mut db, 3, "Pham An", "male", 2, "l1");
    let dead_legacy = mk_npc(&mut db, 4, "Dead Legacy", "female", 2, "l1");
    if let Some(dl) = db.people.get_mut(dead_legacy) {
        dl.alive = false;
    }
    // Legacy corrupt state: `c` still holds `spouse_id = Some("p4")` pointing to a dead person!
    if let Some(pc) = db.people.get_mut(c) {
        pc.spouse_id = Some(dead_legacy.to_string());
        pc.marital_status = Some("married".to_owned());
    }
    assert!(
        !has_living_spouse_id(&db, db.people.get(c).expect("c")),
        "dead spouse_id must not count as living spouse"
    );

    // Year 1201 Season 0: `tick_s8_marriages` pairs a couple AND cleans `c`'s stale dead spouse_id.
    let mut rng = GodotPcg32::from_seed(42);
    let mut ctx = mk_ctx(1201, 0, 42);
    let mres = tick_s8_marriages(&mut db, &mut rng, &mut ctx);
    assert!(
        !mres.pairs.is_empty(),
        "expected at least one marriage pair"
    );

    // Verify `c`'s legacy dead spouse_id was cleared (not stuck pointing to corpse `p4`).
    assert_ne!(
        db.people.get(c).and_then(|p| p.spouse_id.as_deref()),
        Some("p4")
    );

    // Kill the first newlywed in the SAME season before `S8b_ties` drains `w_tie_queue`!
    let (bride_or_groom, survivor) = mres.pairs[0];
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: bride_or_groom,
            year: 1201,
            season: 0,
            cause: "Ambush",
            cause_key: "slain",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("npc_death");

    // Survivor must immediately have zero corpse-spouse link!
    let ps = db.people.get(survivor).expect("survivor");
    assert_eq!(ps.spouse_id, None);
    assert!(!has_living_spouse_id(&db, ps));
    assert_eq!(ps.marital_status.as_deref(), Some("widowed_open"));

    // Drain `S8b_ties` at end of season: still zero `dao_lu` to dead partner.
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), ctx.abs_season);
    assert!(!has_pin(&db, bride_or_groom, survivor, "dao_lu"));
    assert_eq!(db.people.get(survivor).expect("s").spouse_id, None);

    // Verify survivor is eligible to remarry a fresh unmarried partner once mourning ends.
    let d_gender = if db.people.get(survivor).and_then(|p| p.gender.as_deref()) == Some("male") {
        "female"
    } else {
        "male"
    };
    let d = mk_npc(&mut db, 5, "Nguyen Linh", d_gender, 2, "l1");
    if let Some(ps_mut) = db.people.get_mut(survivor) {
        ps_mut.extras.shift_remove("mourning_until");
    }
    assert!(
        can_pair_marry(&db, survivor, d, None),
        "widowed survivor with cleared corpse spouse can remarry after mourning"
    );
    let _ = (a, b);
}

#[test]
fn rc039_dao_lineages_take_protege_routes_through_ties_set_master() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let master = mk_npc(&mut db, 1, "Sword Patriarch", "male", 4, "l1");
    let protege = mk_npc(&mut db, 2, "Young Disciple", "female", 1, "l1");

    // Arm a `take_protege` milestone finishing at Year 1205 Season 0.
    let abs_s = 1205 * 4;
    if let Some(pm) = db.people.get_mut(master) {
        pm.agent = Some(json!({
            "milestone": {
                "kind": "take_protege",
                "primary": "legacy",
                "finish_season": abs_s,
                "is_sc": true,
            }
        }));
    }
    let _ = db.take_hook_dirty();

    let ctx = mk_ctx(1205, 0, 77);
    let res = step_milestones(&mut db, &ctx);
    assert_eq!(res.resolved, 1);

    // `dao_lineages` MUST have routed through `Ties::set_master`:
    // both `protege.master_id` AND the `pin["su_do"]` tie MUST exist symmetrically!
    assert_eq!(
        db.people.get(protege).and_then(|p| p.master_id.as_deref()),
        Some("p1"),
        "protege.master_id set"
    );
    assert!(
        has_pin(&db, master, protege, "su_do"),
        "symmetric su_do tie created via Ties::set_master"
    );
    assert_eq!(master_of(&db, protege), Some(master));
    let dirty = db.hook_dirty_snapshot();
    assert!(dirty.contains(&master));
    assert!(dirty.contains(&protege));
}

#[test]
fn rc_w2c_03_interaction_su_do_routes_through_ties_set_master() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let m1 = mk_npc(&mut db, 1, "Master One", "male", 4, "l1");
    let d1 = mk_npc(&mut db, 2, "Disciple One", "female", 1, "l1");
    let m2 = mk_npc(&mut db, 3, "Master Two", "male", 4, "l1");
    let c3 = mk_npc(&mut db, 4, "Grand-Disciple", "male", 1, "l1");
    let sworn_ex = mk_npc(&mut db, 5, "Former Sworn", "male", 1, "l1");
    if let Some(p) = db.people.get_mut(sworn_ex) {
        p.extras.insert("past_ket_nghia".to_owned(), json!(["p1"]));
    }

    let mut eff = OrdMap::new();
    eff.insert("type".to_owned(), DataVal::Str("form_bond".to_owned()));
    eff.insert("bond".to_owned(), DataVal::Str("su_do".to_owned()));
    let mut verbs = Interner::new();
    verbs.intern(
        "take_disciple".to_owned(),
        InteractionVerbDef {
            id: "take_disciple".to_owned(),
            accept_effects: vec![DataVal::Map(Box::new(eff))],
            ..InteractionVerbDef::default()
        },
    );
    let interactions = NpcInteractionsDef {
        verbs,
        ..NpcInteractionsDef::default()
    };
    let dialogue = NpcDialogueLinesDef::default();

    // 1. Valid pair: synchronously sets BOTH `master_id` AND `pin["su_do"]` BEFORE `S8b_ties`.
    let ok_out = exec_verb_from_data(&mut VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dialogue,
        actor_id: m1,
        npc_id: d1,
        verb_id: "take_disciple",
        param: None,
        year: 1205,
        season: 0,
        abs_season: 4820,
        locale: "en",
    });
    assert!(ok_out.ok, "valid su_do verb must accept: {ok_out:?}");
    assert_eq!(
        db.people.get(d1).and_then(|p| p.master_id.as_deref()),
        Some("p1")
    );
    assert!(
        has_pin(&db, m1, d1, "su_do"),
        "pin['su_do'] must exist synchronously before S8b_ties"
    );

    // 2. Rejects overwriting an existing different living master without corrupting `master_id`.
    let dup_out = exec_verb_from_data(&mut VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dialogue,
        actor_id: m2,
        npc_id: d1,
        verb_id: "take_disciple",
        param: None,
        year: 1205,
        season: 0,
        abs_season: 4820,
        locale: "en",
    });
    assert!(!dup_out.ok);
    assert_eq!(dup_out.reason.as_str(), "bond_exclusion");
    assert_eq!(
        db.people.get(d1).and_then(|p| p.master_id.as_deref()),
        Some("p1"),
        "existing master_id must remain untouched on rejection"
    );

    // 3. Rejects 3-node cycle (`m1 -> d1 -> c3`, attempting `c3` as master of `m1`).
    assert!(Ties::set_master(&mut db, c3, Some(d1), 4820));
    let cyc_out = exec_verb_from_data(&mut VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dialogue,
        actor_id: c3,
        npc_id: m1,
        verb_id: "take_disciple",
        param: None,
        year: 1205,
        season: 0,
        abs_season: 4820,
        locale: "en",
    });
    assert!(!cyc_out.ok);
    assert_eq!(cyc_out.reason.as_str(), "bond_exclusion");
    assert_eq!(db.people.get(m1).and_then(|p| p.master_id.as_deref()), None);

    // 4. Rejects `past_ket_nghia` exclusion cleanly without writing `master_id`.
    let ex_out = exec_verb_from_data(&mut VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dialogue,
        actor_id: m1,
        npc_id: sworn_ex,
        verb_id: "take_disciple",
        param: None,
        year: 1205,
        season: 0,
        abs_season: 4820,
        locale: "en",
    });
    assert!(!ex_out.ok);
    assert_eq!(ex_out.reason.as_str(), "bond_exclusion");
    assert_eq!(
        db.people.get(sworn_ex).and_then(|p| p.master_id.as_deref()),
        None
    );
}
