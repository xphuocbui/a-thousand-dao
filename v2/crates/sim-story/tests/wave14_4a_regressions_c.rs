//! Wave 14 Sub-Lane `4A` regression tests (`RC4A-P1-11`, `RC4A-P1-12`, and Scripted P2 + P3).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::data_cache::install_from_game_data;
use sim_story::events::resolve_choice;
use sim_story::events::stories::{ChoiceOutcome, EventChoice, EventEffect, LiveEvent};
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}
impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn nz(n: u32) -> std::num::NonZeroU32 {
    std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn plid(n: u32) -> PlaceId {
    PlaceId::new(nz(n))
}
fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}
fn rid(n: u32) -> RegionId {
    RegionId::new(nz(n))
}

fn load_gd() -> Res<GameData> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&data_dir, None)).must("load assets/data")
}

fn make_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: false,
        news: Vec::new(),
    }
}

fn make_person(n: u32, name: &str, gender: Option<&str>, realm: i64) -> PersonRecord {
    PersonRecord {
        id: pid(n).to_string(),
        name: name.to_owned(),
        alive: true,
        gender: gender.map(str::to_owned),
        realm_index: realm,
        age: 24.0,
        location_id: Some("l1".to_owned()),
        vitality: 1.0,
        ..PersonRecord::default()
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Region 1".to_owned(),
            continent_id: Some(1),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Place 1".to_owned(),
            continent_id: Some(1),
            province_id: Some("v1".to_owned()),
            region_id: Some("r1".to_owned()),
            sect_id: Some("s1".to_owned()),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Place 2".to_owned(),
            continent_id: Some(2),
            province_id: Some("v1".to_owned()),
            region_id: None,
            sect_id: Some("s2".to_owned()),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    for (n, key) in [(1u32, "alpha"), (2, "beta")] {
        db.sects.insert_with_id(
            sid(n),
            SectRecord {
                id: format!("s{n}"),
                key: key.to_owned(),
                name: format!("Sect {n}"),
                status: Some("active".to_owned()),
                hq_place_id: Some(format!("l{n}")),
                region_id: Some("r1".to_owned()),
                ..SectRecord::default()
            },
        );
    }
    let mut mf = OrdMap::new();
    mf.insert("regions".to_owned(), json!({ "r1": true }));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    let mut p1 = make_person(1, "Player", Some("male"), 0);
    p1.is_player = true;
    p1.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 400.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 400.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 1000.0);
    db.ledger.begin_season(&[pid(1)], &[sid(1), sid(2)]);
    db
}

/// `RC4A-P1-11`: Blocked `royal_marriage` (without `pact_fallback` key) applies diplomatic pact
/// fallback + `:pact_only`; blocked wedding with no active sects withholds partial mutations.
#[test]
fn rc4a_p1_11_blocked_royal_marriage_applies_pact_fallback_and_withholds_partial_mutations() -> Res
{
    let mut db = base_world();
    let mut wars = OrdMap::new();
    wars.insert(
        "wars".to_owned(),
        json!([{ "attacker": "s1", "defender": "s2", "status": "active" }]),
    );
    db.world.w_wars = Some(wars);

    let mut groom = make_person(2, "Groom", Some("male"), 2);
    groom.cast_key = Some("groom_ck".to_owned());
    groom.sect_id = Some("s1".to_owned());
    let mut bride = make_person(3, "Bride", Some("female"), 2);
    bride.cast_key = Some("bride_ck".to_owned());
    bride.sect_id = Some("s2".to_owned());
    bride.spouse_id = Some("p1".to_owned());
    db.upsert_person(pid(2), groom);
    db.upsert_person(pid(3), bride);

    // (a) `swe_geo_19`-shaped royal_marriage WITHOUT `pact_fallback` key -> diplomatic pact + `:pact_only`.
    let mut muts = OrdMap::new();
    muts.insert(
        "royal_marriage".to_owned(),
        json!({
            "spouse_a": "groom_ck",
            "spouse_b": "bride_ck",
            "sect_a": "alpha",
            "sect_b": "beta",
            "end_war": true,
            "set_pact": true,
            "attitude_delta": 25.0
        }),
    );
    let ev_pact = ScriptedEventDef {
        id: "swe_geo_19_test".to_owned(),
        year: 1205,
        season: 0,
        required_cast: vec!["groom_ck".to_owned(), "bride_ck".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "wed".to_owned(),
            text: "Dynastic Wedding".to_owned(),
            mutations: muts,
            pact_fallback: None,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut rng = GodotPcg32::from_seed(3);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 3, Some(pid(1)));
    let r1 = tick_s8_scripted(&mut db, &[ev_pact], &mut rng, &mut claims, &mut ctx);
    assert_eq!(r1.fired, vec!["swe_geo_19_test"]);
    assert_eq!(
        db.sects
            .get(sid(1))
            .and_then(|s| s.relation.as_ref())
            .and_then(|r| r.get("s2"))
            .and_then(Value::as_str),
        Some("pact")
    );
    let fired_label = db
        .world
        .w_scripted_events
        .as_ref()
        .and_then(|m| m.get("fired"))
        .and_then(|f| f.get("swe_geo_19_test"))
        .and_then(Value::as_str);
    assert_eq!(fired_label, Some("wed:pact_only"));

    // (b) Blocked wedding with NO active sects -> withholds clear_world_flags & treasury delta.
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id: "flag:world|keep_me".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "keep_me".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..sim_data::EventFlagRecord::default()
    });
    let s1_bal_before = db.ledger.balance(&Holder::Sect(sid(1)));
    let mut muts2 = OrdMap::new();
    muts2.insert("clear_world_flags".to_owned(), json!(["keep_me"]));
    muts2.insert(
        "royal_marriage".to_owned(),
        json!({
            "spouse_a": "groom_ck",
            "spouse_b": "bride_ck",
            "sect_a": "missing_a",
            "sect_b": "missing_b"
        }),
    );
    let ev_block = ScriptedEventDef {
        id: "swe_block_no_pact".to_owned(),
        year: 1205,
        season: 1,
        required_cast: vec!["groom_ck".to_owned(), "bride_ck".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "wed".to_owned(),
            sect_id: Some("alpha".to_owned()),
            sect_treasury_delta: -100.0,
            mutations: muts2,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut ctx2 = make_ctx(1205, 1, 3, Some(pid(1)));
    let mut claims2 = ActorClaims::new();
    let _ = tick_s8_scripted(&mut db, &[ev_block], &mut rng, &mut claims2, &mut ctx2);
    assert!(
        db.event_store.get_flag("flag:world|keep_me").is_some(),
        "clear_world_flags must NOT leak"
    );
    assert!((db.ledger.balance(&Holder::Sect(sid(1))) - s1_bal_before).abs() < 1e-6);
    let label2 = db
        .world
        .w_scripted_events
        .as_ref()
        .and_then(|m| m.get("fired"))
        .and_then(|f| f.get("swe_block_no_pact"))
        .and_then(Value::as_str);
    assert_eq!(label2, Some("wed:marriage_blocked"));
    Ok(())
}

/// `RC4A-P1-12`: `"other"` scope in `relationship`, `npc_dao_awaken`, `set_npc_flag`, and
/// `kill_npc` targets `story_anchor_id` (`p10`), leaving stage cameo `npc_id` (`p20`) untouched.
#[test]
fn rc4a_p1_12_other_scope_targets_story_anchor_not_cameo() -> Res {
    let mut db = base_world();
    db.upsert_person(pid(10), make_person(10, "Anchor", Some("female"), 2));
    db.upsert_person(pid(20), make_person(20, "Cameo", Some("male"), 2));
    let ev = LiveEvent {
        template_id: "ev_anchor_4".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p20".to_owned(),
        story_anchor_id: "p10".to_owned(),
        choices: vec![EventChoice {
            label: "Resolve".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "relationship".to_owned(),
                        payload: json!({ "npc": "other", "amount": 15 }),
                    },
                    EventEffect::Custom {
                        effect_type: "npc_dao_awaken".to_owned(),
                        payload: json!({ "scope": "other", "way_id": "kiem" }),
                    },
                    EventEffect::Custom {
                        effect_type: "set_npc_flag".to_owned(),
                        payload: json!({ "scope": "other", "flag": "anchor_marked" }),
                    },
                    EventEffect::Custom {
                        effect_type: "kill_npc".to_owned(),
                        payload: json!({ "scope": "other", "cause": "duel" }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = GodotPcg32::from_seed(17);
    let out = resolve_choice(&mut db, &mut rng, &ev, 0, 1205, 0, 4820);
    assert!(out.ok);
    let anchor = db.people.get(pid(10)).must("p10")?;
    let cameo = db.people.get(pid(20)).must("p20")?;
    assert_eq!(
        sim_story::events::conditions_custom::attitude_of(anchor),
        15
    );
    assert!(
        sim_story::story_facts::ways_of(anchor)
            .iter()
            .any(|w| w == "kiem")
    );
    assert!(db.event_store.get_flag("flag:p10|anchor_marked").is_some());
    assert!(!anchor.alive);
    assert_eq!(sim_story::events::conditions_custom::attitude_of(cameo), 0);
    assert!(sim_story::story_facts::ways_of(cameo).is_empty());
    assert!(db.event_store.get_flag("flag:p20|anchor_marked").is_none());
    assert!(cameo.alive);
    Ok(())
}

/// `RC4A-P2-07`, `RC4A-P2-09`, `RC4A-P2-11`..`P2-15`, `RC4A-P3-05`..`P3-09`:
/// Scripted world events P2 + P3 bundle.
#[test]
fn rc4a_scripted_p2_p3_bundle() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = base_world();

    let mut dead0 = make_person(2, "DeadSlot0", Some("male"), 1);
    dead0.alive = false;
    dead0.cast_key = Some("slot0_ck".to_owned());
    dead0.sect_id = Some("s1".to_owned());
    let mut live1 = make_person(3, "LiveSlot1", Some("female"), 2);
    live1.cast_key = Some("slot1_ck".to_owned());
    live1.sect_id = Some("s1".to_owned());
    live1.sect_rank = Some("truong_lao".to_owned());
    let mut elder4 = make_person(4, "ElderFour", Some("male"), 1);
    elder4.sect_id = Some("s1".to_owned());
    elder4.sect_rank = Some("truong_lao".to_owned());
    let mut claimed5 = make_person(5, "ClaimedDisciple", Some("male"), 1);
    claimed5.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(2), dead0);
    db.upsert_person(pid(3), live1);
    db.upsert_person(pid(4), elder4);
    db.upsert_person(pid(5), claimed5);

    let mut arcs = OrdMap::new();
    arcs.insert(
        "actor_claims".to_owned(),
        json!({ "p5": { "owner": "arc", "ref_id": "arc:lock", "until_season": 4830 } }),
    );
    db.world.w_npc_arcs = Some(arcs);

    let coping_id = gd
        .traits
        .iter()
        .find(|(_, _, t)| t.category == "coping")
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "brooding".to_owned());
    let valid_tech = gd
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .must("at least one tech")?;

    let mut muts = OrdMap::new();
    muts.insert("realm".to_owned(), json!(2));
    muts.insert("stage".to_owned(), json!(1));
    muts.insert("set_coping".to_owned(), json!(coping_id));
    muts.insert(
        "grant_gear".to_owned(),
        json!({ "base": "phi_kiem", "grade": 2, "element": "kim" }),
    );
    muts.insert(
        "add_tech".to_owned(),
        json!([
            { "tech": "totally_unknown_tech_xyz", "layer": 2 },
            { "tech": valid_tech, "layer": 2 }
        ]),
    );
    muts.insert(
        "technique_dissemination".to_owned(),
        json!({ "tech_id": valid_tech, "sect": "alpha", "recipients": 4 }),
    );
    muts.insert(
        "great_project_start".to_owned(),
        json!([
            { "place": 1, "kind": "invalid_kind_xyz", "sect": "alpha" },
            { "place": 1, "kind": "thien_the", "sect": "alpha" },
            { "place": 2, "kind": "thien_the", "sect": "alpha" }
        ]),
    );
    muts.insert(
        "sect_war_start".to_owned(),
        json!({ "attacker": "alpha", "defender": "beta", "goal_name": "mine_claim", "threshold": 75 }),
    );

    let def = ScriptedEventDef {
        id: "swe_bundle".to_owned(),
        year: 1205,
        season: 0,
        sect: "alpha".to_owned(),
        required_cast: vec!["slot0_ck".to_owned(), "slot1_ck".to_owned()],
        fallback_actors: vec!["unknown_role_xyz".to_owned(), "elder".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "main".to_owned(),
            text_en: "Alpha Sect issued an edict naming ElderFour.".to_owned(),
            chronicle_en: "Alpha Sect issued an edict naming ElderFour.".to_owned(),
            chronicle_sects: vec!["alpha".to_owned()],
            chronicle_place: Some(json!(1)),
            mutations: muts,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut rng = GodotPcg32::from_seed(13);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 13, Some(pid(1)));
    let res = tick_s8_scripted(&mut db, &[def], &mut rng, &mut claims, &mut ctx);
    assert_eq!(res.fired, vec!["swe_bundle"]);

    let p4 = db.people.get(pid(4)).must("p4")?;
    assert_eq!(p4.realm_index, 2);
    assert!(p4.extras.get("lifespan").is_some() && p4.extras.get("max_tu_vi").is_some());
    assert!(!p4.extras.contains_key("tu_vi_cap_dirty"));
    let coping = p4
        .npc_traits
        .as_ref()
        .and_then(|nt| nt.coping.as_ref())
        .must("coping")?;
    assert!(!coping.hardened && coping.expires > ctx.abs_season);
    assert!(!p4.techniques.contains_key("totally_unknown_tech_xyz"));
    assert!(p4.techniques.contains_key(&valid_tech));
    assert!(
        !db.people
            .get(pid(5))
            .must("p5")?
            .techniques
            .contains_key(&valid_tech)
    );
    let g_it = db
        .items_by_owner("p4")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.base.as_deref() == Some("phi_kiem"))
        .must("scripted gear")?;
    assert!(g_it.attack.unwrap_or(0.0) > 0.0);
    assert_eq!(db.great_projects.len(), 1);
    let gp = db.great_projects.get("l1").must("gp l1")?;
    assert_eq!(
        gp.target_cost,
        sim_world::provinces::great_projects::stage_upgrade_cost(&gd, "thien_the", 1)
    );
    let ev_rec = db.events.get(res.event_ids[0]).must("chronicle")?;
    assert!(ev_rec.people.contains(&json!("p4")));
    assert!(ev_rec.people.contains(&json!("s1")));
    assert!(!ev_rec.people.contains(&json!("p3")));
    assert_eq!(ev_rec.places, vec![json!("l1")]);
    let wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|w| w.get("wars"))
        .and_then(Value::as_array)
        .must("wars")?;
    assert_eq!(
        wars[0].get("goal").and_then(Value::as_str),
        Some("mine_claim")
    );
    assert_eq!(
        wars[0].get("goal_threshold").and_then(Value::as_i64),
        Some(75)
    );
    let p4_claim = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(|m| m.get("p4"))
        .must("p4 claim")?;
    assert_eq!(
        p4_claim.get("until_season").and_then(Value::as_i64),
        Some(ctx.abs_season)
    );

    db.sects.get_mut(sid(1)).must("s1")?.truce = Some(json!({ "s2": 12 }));
    let mut end_m = OrdMap::new();
    end_m.insert(
        "sect_war_end".to_owned(),
        json!({ "a": "alpha", "b": "beta", "relation": "pact", "truce_seasons": 0 }),
    );
    let def_end = ScriptedEventDef {
        id: "swe_end_pact".to_owned(),
        year: 1205,
        season: 1,
        branches: vec![ScriptedBranch {
            branch_id: "end".to_owned(),
            text_en: "Pact signed.".to_owned(),
            mutations: end_m,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut ctx2 = make_ctx(1205, 1, 13, Some(pid(1)));
    let _ = tick_s8_scripted(&mut db, &[def_end], &mut rng, &mut claims, &mut ctx2);
    assert!(
        db.sects
            .get(sid(1))
            .and_then(|s| s.truce.as_ref())
            .and_then(|t| t.get("s2"))
            .is_none()
    );

    let mut rm_m = OrdMap::new();
    rm_m.insert(
        "royal_marriage".to_owned(),
        json!({ "spouse_a": "p4", "spouse_b": "p3", "sect_a": "alpha", "sect_b": "beta", "set_pact": false, "truce_seasons": 16 }),
    );
    let def_rm = ScriptedEventDef {
        id: "swe_rm_peace".to_owned(),
        year: 1205,
        season: 2,
        branches: vec![ScriptedBranch {
            branch_id: "rm".to_owned(),
            text_en: "Peaceful wedding.".to_owned(),
            mutations: rm_m,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut ctx3 = make_ctx(1205, 2, 13, Some(pid(1)));
    let _ = tick_s8_scripted(&mut db, &[def_rm], &mut rng, &mut claims, &mut ctx3);
    assert_eq!(
        db.sects
            .get(sid(1))
            .and_then(|s| s.relation.as_ref())
            .and_then(|r| r.get("s2"))
            .and_then(Value::as_str),
        Some("peace")
    );
    Ok(())
}
