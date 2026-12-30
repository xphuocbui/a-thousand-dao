//! `M18`: v1 achievements, codex, karma and succession suites migrated to v2.
//!
//! Sources: `unit/meta/achievements_{rules,test,query}`, `unit/codex/{one_life_achievements,
//! codex_knowledge,karmic_rules}`, `integration/codex/{one_life_reload,playthrough_modes,
//! succession_flow,rebirth_recognition}`, `integration/meta/achievements_{milestones,session}` and
//! `unit/world/world_chronicle_and_ascension_checks`.
//!
//! Not portable yet because v2 has no implementation: the rebirth 64-season tick and its refund,
//! rebirth recognition, the writer that latches `death_reloaded`, and the codex writing gate.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{EventId, OrdMap, PersonId, PlaceId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, RatingRecord, SkillEntryRecord,
};
use sim_session::SimHost;
use sim_session::views::lifecycle::{
    build_codex_state_with_locale, build_succession_detail_with_data,
};
use sim_state::{SessionState, WorldDb, import_godot_json_save};
use sim_story::cast_life::{LIVING_ERA_START_YEAR, living_era_index_for_year, tick_s8_living_era};
use sim_story::succession::{
    DeathKarmaRequest, compute_death_karma, heir_karma_cost, list_eligible_heirs,
};
use sim_world::tick_ctx::TickCtx;

type TestRes = Result<(), String>;

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("pid {n}"))
}

/// A fated, tribulation-on life in `mode` with an active playthrough id.
fn session(mode: &str) -> SessionState {
    SessionState {
        player_id: "p1".to_owned(),
        playthrough_mode: mode.to_owned(),
        playthrough_id: "run_1".to_owned(),
        playthrough_status: "active".to_owned(),
        tribulation_enabled: true,
        ..SessionState::default()
    }
}

fn hero(realm: i64, age: f64) -> PersonRecord {
    PersonRecord {
        id: "p1".to_owned(),
        name: "Hero".to_owned(),
        is_player: true,
        alive: true,
        birth_mode: Some("thien_dinh".to_owned()),
        realm_index: realm,
        level: 1,
        age,
        ..PersonRecord::default()
    }
}

fn db_with(p: PersonRecord) -> WorldDb {
    let mut db = WorldDb::default();
    db.upsert_person(pid(1), p);
    db.switch_player(Some(pid(1)));
    db
}

/// Unlocked achievement ids, read through the public codex view.
fn unlocked(gd: &GameData, s: &SessionState, db: &WorldDb) -> Vec<String> {
    let names = build_codex_state_with_locale(s, db, Some(gd), "en").achievements;
    gd.meta_achievements
        .achievements
        .iter()
        .filter(|(_, _, a)| names.contains(&a.name))
        .map(|(_, _, a)| a.id.clone())
        .collect()
}

fn has(ids: &[String], id: &str) -> bool {
    ids.iter().any(|x| x == id)
}

/// Game data plus one session, so a badge check fits on a line.
struct Life {
    gd: Arc<GameData>,
    s: SessionState,
}

impl Life {
    fn new(mode: &str) -> Result<Self, String> {
        let (gd, s) = (shared_gd()?, session(mode));
        Ok(Self { gd, s })
    }

    fn ids(&self, db: &WorldDb) -> Vec<String> {
        unlocked(&self.gd, &self.s, db)
    }

    /// Asserts whether `p` alone in the world holds badge `id`; `why` labels the case.
    fn check(&self, p: PersonRecord, id: &str, want: bool, why: &str) {
        let ids = self.ids(&db_with(p));
        assert_eq!(has(&ids, id), want, "{id}: {why}; unlocked {ids:?}");
    }
}

fn log_event(db: &mut WorldDb, kind: &str, who: &str, (year, season): (i64, i64)) -> TestRes {
    let id = EventId::from_u32(1).ok_or("event id")?;
    let event = EventRecord {
        id: id.to_string(),
        year,
        season,
        event_type: Some(kind.to_owned()),
        people: vec![json!(who)],
        data: Some(json!({ "refs": { "realm": "truc_co" } })),
        ..EventRecord::default()
    };
    db.upsert_event(id, event);
    Ok(())
}

fn milestone(p: &mut PersonRecord, name: &str) {
    let ms = p.player_milestones.get_or_insert_with(|| json!({}));
    ms[name] = Value::Bool(true);
}

fn skill(name: &str, level: i64) -> OrdMap<String, SkillEntryRecord> {
    let mut m = OrdMap::new();
    m.insert(name.to_owned(), SkillEntryRecord { level, xp: 0.0 });
    m
}

/// From `achievements_rules_test / achievements_test / achievements_query_test`.
#[test]
fn m18_achievement_eligibility_gates() -> TestRes {
    let gd = shared_gd()?;
    let base = session("continue");
    let ids = unlocked(&gd, &base, &db_with(hero(1, 60.0)));
    assert!(has(&ids, "truc_co"), "fated life earns truc_co: {ids:?}");
    assert!(!has(&ids, "ket_dan"));

    for (label, mode, birth, cheated) in [
        ("cheated", "continue", "thien_dinh", true),
        ("sandbox", "sandbox", "thien_dinh", false),
        ("observer", "observer", "thien_dinh", false),
        ("self-made", "continue", "tu_dinh", false),
    ] {
        let mut s = session(mode);
        s.cheated = cheated;
        let mut p = hero(4, 400.0);
        p.birth_mode = Some(birth.to_owned());
        assert!(unlocked(&gd, &s, &db_with(p)).is_empty(), "{label} life");
    }
    let mut no_player = base;
    no_player.player_id.clear();
    assert!(unlocked(&gd, &no_player, &WorldDb::default()).is_empty());
    Ok(())
}

#[test]
fn m18_breakthrough_age_uses_the_recorded_age() -> TestRes {
    let l = Life::new("continue")?;
    let id = "thieu_nien_truc_co";
    for (age, want) in [(45.0, true), (45.25, false)] {
        let mut p = hero(1, 200.0);
        p.breakthrough_ages = Some(json!({ "1": age }));
        l.check(p, id, want, "recorded breakthrough age");
    }
    // No record: the event history decides, keeping the fractional season.
    for (season, want) in [(0, true), (1, false)] {
        let mut p = hero(1, 200.0);
        p.born_year = Some(1000);
        let mut db = db_with(p);
        log_event(&mut db, "player_breakthrough", "p1", (1045, season))?;
        assert_eq!(has(&l.ids(&db), id), want, "broke through 1045 s{season}");
    }
    l.check(hero(1, 44.0), id, true, "current age fallback");
    Ok(())
}

#[test]
fn m18_all_evaluator_types_have_a_positive_and_a_negative() -> TestRes {
    let l = Life::new("continue")?;
    let with = |f: &dyn Fn(&mut PersonRecord)| {
        let mut p = hero(0, 20.0);
        f(&mut p);
        p
    };
    // Realm with element and sect clauses.
    let five = json!({"elements": {"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}, "variants": {}});
    let four = json!({"elements": {"kim":25,"moc":25,"thuy":25,"hoa":25}, "variants": {}});
    for (root, want) in [(five, true), (four, false)] {
        let p = with(&|p| (p.realm_index, p.linh_can) = (2, Some(root.clone())));
        l.check(p, "ngu_hanh_ket_dan", want, "five elements");
    }
    for (joined, want) in [(false, true), (true, false)] {
        let p = with(&|p| (p.realm_index, p.ever_joined_sect) = (2, Some(joined)));
        l.check(p, "tan_tu_ket_dan", want, "never joined a sect");
    }
    l.check(hero(0, 300.0), "truong_tho", true, "age 300");
    l.check(hero(0, 299.75), "truong_tho", false, "age 299.75");
    for (variants, two, three) in [
        (json!({"bang": 30}), false, false),
        (json!({"bang": 30, "loi": 30}), true, false),
        (json!({"bang": 30, "loi": 30, "phong": 30}), true, true),
    ] {
        let p = with(&|p| p.linh_can = Some(json!({"elements": {}, "variants": variants.clone()})));
        l.check(p.clone(), "song_di_can", two, "two variants");
        l.check(p, "di_linh_can", three, "three variants");
    }
    for (sk, lv, id) in [
        ("dan_dao", 6, "dan_su"),
        ("luyen_khi", 5, "luyen_khi_su"),
        ("phu_luc", 5, "phu_su"),
        ("linh_thuc", 5, "linh_thuc_tong_su"),
    ] {
        for (have, want) in [(lv, true), (lv - 1, false)] {
            let p = with(&|p| p.skills = Some(skill(sk, have)));
            l.check(p, id, want, "skill level");
        }
    }
    for (lv, want) in [(5, true), (4, false)] {
        let by_diagram = with(&|p| p.known_diagrams = vec![json!({"id": "x", "level": lv})]);
        l.check(by_diagram, "tran_dao", want, "diagram level");
        let by_formation = with(&|p| p.formations = Some(json!({"x": {"level": lv}})));
        l.check(by_formation, "tran_dao", want, "formation level");
        let abode = with(&|p| p.abode_grade = Some(lv));
        l.check(abode, "thien_phu_ngu_giai", want, "abode grade");
    }
    let swarm = with(&|p| p.insect_colonies = Some(json!([{"id": "c1"}])));
    l.check(swarm, "linh_trung_dan", true, "one colony");
    l.check(hero(0, 20.0), "linh_trung_dan", false, "no colony");
    Ok(())
}

#[test]
fn m18_beast_and_dao_do_evaluators_count_only_live_unique_entries() -> TestRes {
    let l = Life::new("continue")?;
    let mut db = db_with(hero(0, 20.0));
    for n in 2..=4 {
        let beast = PersonRecord {
            id: format!("p{n}"),
            is_beast: true,
            alive: true,
            owner_id: Some("p1".to_owned()),
            ..PersonRecord::default()
        };
        db.upsert_person(pid(n), beast);
    }
    let tiers = |db: &WorldDb| {
        let ids = l.ids(db);
        (has(&ids, "ngu_thu"), has(&ids, "van_thu_chi_chu"))
    };
    assert_eq!(tiers(&db), (true, true));
    let _ = db.set_person_alive(pid(4), false);
    assert_eq!(tiers(&db), (true, false));

    let nodes = &l.gd.dao_do_map.nodes;
    let (keys, plain): (Vec<_>, Vec<_>) = nodes.iter().partition(|n| n.kind == "keystone");
    let plain: Vec<u32> = plain.iter().map(|n| n.id).take(99).collect();
    let key = keys.first().map(|n| n.id).ok_or("no keystone")?;
    let mut p = hero(0, 20.0);
    p.tree_nodes.clone_from(&plain);
    p.tree_nodes.push(plain[0]);
    l.check(p.clone(), "bach_van_dao_do", false, "99 unique marks");
    l.check(p.clone(), "khai_mo_dao_an", false, "no keystone");
    p.tree_nodes.push(key);
    l.check(p.clone(), "bach_van_dao_do", true, "100 unique marks");
    l.check(p, "khai_mo_dao_an", true, "one keystone");
    Ok(())
}

#[test]
fn m18_ranking_needs_a_rated_top_realm_player() -> TestRes {
    let gd = shared_gd()?;
    let s = session("continue");
    let rate = |db: &mut WorldDb, id: &str, base: f64, state: &str| {
        let rating = RatingRecord {
            id: id.to_owned(),
            base: Some(base),
            state: Some(state.to_owned()),
            ..RatingRecord::default()
        };
        db.ratings.insert(id.to_owned(), rating);
    };
    let mut db = db_with(hero(4, 500.0));
    for n in 2..=11 {
        let id = format!("p{n}");
        let rival = PersonRecord {
            id: id.clone(),
            alive: true,
            realm_index: 4,
            ..PersonRecord::default()
        };
        db.upsert_person(pid(n), rival);
        rate(&mut db, &id, 1000.0 + f64::from(n), "rated");
    }
    let grades = |db: &WorldDb| {
        let ids = unlocked(&gd, &s, db);
        let [ten, first] = ["van_dinh_thap_cuong", "van_dinh_de_nhat"].map(|id| has(&ids, id));
        (ten, first)
    };
    assert_eq!(grades(&db), (false, false), "unrated");
    rate(&mut db, "p1", 900.0, "rated");
    assert_eq!(grades(&db), (false, false), "rank 11");
    rate(&mut db, "p1", 1002.5, "rated");
    assert_eq!(grades(&db), (true, false), "rank 10");
    rate(&mut db, "p1", 2000.0, "rated");
    assert_eq!(grades(&db), (true, true), "rank 1");
    rate(&mut db, "p1", 2000.0, "provisional");
    assert_eq!(grades(&db), (false, false), "not rated yet");
    Ok(())
}

#[test]
fn m18_ngu_can_hoa_than_accumulates_across_lives() -> TestRes {
    let id = "ngu_can_hoa_than";
    let mut l = Life::new("continue")?;
    let mut p = hero(0, 20.0);
    p.hoa_than_root_tier = Some(5);
    for (carried, want) in [(json!([1, 2, 3]), false), (json!([1, 2, 3, 4]), true)] {
        l.s.knowledge
            .insert("hoa_than_root_tiers".to_owned(), carried);
        l.check(p.clone(), id, want, "carried tiers plus tier 5 now");
    }
    l.check(hero(4, 500.0), id, false, "this life added none");
    Ok(())
}

/// From `achievements_milestones_integration_test / achievements_session_integration_test`.
#[test]
fn m18_every_milestone_badge_needs_the_players_own_milestone() -> TestRes {
    let l = Life::new("continue")?;
    let mut tested = 0;
    for (_, _, a) in l.gd.meta_achievements.achievements.iter() {
        let Some(ms) = a.condition.get("milestone").and_then(|v| v.as_str()) else {
            continue;
        };
        tested += 1;
        l.check(hero(0, 20.0), &a.id, false, "no milestone");
        let mut p = hero(0, 20.0);
        milestone(&mut p, ms);
        l.check(p, &a.id, true, "own milestone");
        // The same milestone on an NPC, or an NPC's event, never leaks to the player.
        let mut npc = hero(0, 20.0);
        npc.id = "p2".to_owned();
        npc.is_player = false;
        milestone(&mut npc, ms);
        let mut db = db_with(hero(0, 20.0));
        db.upsert_person(pid(2), npc);
        log_event(&mut db, ms, "p2", (1200, 0))?;
        assert!(!has(&l.ids(&db), &a.id), "{} leaked", a.id);
    }
    assert!(tested >= 15, "only {tested} milestone badges");
    Ok(())
}

#[test]
fn m18_heir_does_not_inherit_the_predecessors_badges() -> TestRes {
    let gd = shared_gd()?;
    let mut s = session("continue");
    s.is_heir_life = true;
    s.start_realm_this_life = 2;
    for (k, v) in [("age", json!(350.0)), ("skill:dan_dao", json!(6))] {
        s.heir_baselines.insert(k.to_owned(), v);
    }
    let mut p = hero(2, 350.0);
    p.skills = Some(skill("dan_dao", 6));
    let ids = unlocked(&gd, &s, &db_with(p.clone()));
    assert!(ids.is_empty(), "turn-0 heir earns nothing: {ids:?}");
    // The legacy event fallback does not apply to an heir.
    let mut db = db_with(p.clone());
    log_event(&mut db, "natal_attuned", "p1", (1200, 0))?;
    assert!(!has(&unlocked(&gd, &s, &db), "ban_menh_phap_bao"));
    p.realm_index = 3;
    let ids = unlocked(&gd, &s, &db_with(p));
    assert!(has(&ids, "nguyen_anh"), "new realm counts: {ids:?}");
    Ok(())
}

#[test]
fn m18_one_life_prestige_gates() -> TestRes {
    let gd = shared_gd()?;
    let prestige = |s: &SessionState| {
        let ids = unlocked(&gd, s, &db_with(hero(4, 500.0)));
        assert!(has(&ids, "nguyen_anh"), "normal badges stay: {ids:?}");
        ["truc_co", "ket_dan", "nguyen_anh", "hoa_than"]
            .map(|r| has(&ids, &format!("one_life_{r}")))
    };
    let base = session("one_life");
    assert_eq!(prestige(&base), [true; 4], "unbroken One Life");
    let mut s = base.clone();
    s.death_reloaded = true;
    assert_eq!(prestige(&s), [false; 4], "reloaded after death");
    s = base.clone();
    s.playthrough_id.clear();
    assert_eq!(prestige(&s), [false; 4], "no playthrough id");
    assert_eq!(prestige(&session("continue")), [false; 4], "Continue mode");
    s = base;
    s.tribulation_enabled = false;
    assert_eq!(prestige(&s), [true, true, true, false], "tribulation off");
    let ids = unlocked(&gd, &s, &db_with(hero(4, 500.0)));
    assert!(!has(&ids, "do_kiep_nguyen_anh") && !has(&ids, "do_kiep_hoa_than"));
    Ok(())
}

fn load_host(mode: &str) -> Result<SimHost, String> {
    let save = import_godot_json_save(Y200).map_err(|e| format!("import: {e}"))?;
    let mut host = SimHost::new(4242);
    host.attach_game_data(shared_gd()?);
    host.install_world_state(1202, 0, 4242, 4242, save.db, false);
    let s = host.session_mut();
    s.playthrough_mode = mode.to_owned();
    s.playthrough_id = "run_1".to_owned();
    s.playthrough_status = "active".to_owned();
    s.tribulation_enabled = true;
    s.cheated = false;
    s.karma = 0;
    Ok(host)
}

/// Clears pending modals and puts the fated player at Hóa Thần `level`.
fn set_level(host: &mut SimHost, level: i64) -> Result<PersonId, String> {
    let id = &host.session().player_id;
    let me: PersonId = id.parse().map_err(|_| "no player".to_owned())?;
    host.session_mut().pending_event = Value::Null;
    let p = host.db_mut().people.get_mut(me).ok_or("player")?;
    (p.realm_index, p.level, p.level_peak) = (4, level, level);
    p.birth_mode = Some("thien_dinh".to_owned());
    Ok(me)
}

fn post(host: &mut SimHost, command: Command) -> Result<Reply, String> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).map_err(|e| e.to_string())?;
    serde_json::from_slice(&host.post(&bytes)).map_err(|e| e.to_string())
}

/// Posts `command` and requires it to be refused with error `code`.
fn refuse(host: &mut SimHost, command: Command, code: &str) -> TestRes {
    match post(host, command)? {
        Reply::Error { error } if error.code == code => Ok(()),
        other => Err(format!("wanted error {code}, got {other:?}")),
    }
}

fn accept(host: &mut SimHost, command: Command) -> TestRes {
    match post(host, command)? {
        Reply::ActionAck { .. } => Ok(()),
        other => Err(format!("wanted an ack, got {other:?}")),
    }
}

#[test]
fn m18_death_reloaded_and_cheated_survive_save_and_load() -> TestRes {
    let mut host = load_host("one_life")?;
    host.session_mut().death_reloaded = true;
    host.session_mut().cheated = true;
    let [slot_id, label] = ["m18", "m18"].map(str::to_owned);
    let save = Command::SaveToSlot { slot_id, label };
    let Reply::SaveSnapshot {
        ttd2_base64: base64_bytes,
        ..
    } = post(&mut host, save)?
    else {
        return Err("no snapshot".to_owned());
    };
    host.session_mut().death_reloaded = false;
    host.session_mut().cheated = false;
    if let Reply::Error { error } = post(&mut host, Command::LoadTtd2 { base64_bytes })? {
        return Err(format!("load failed: {error:?}"));
    }
    assert!(host.session().death_reloaded && host.session().cheated);
    assert_eq!(host.session().playthrough_id, "run_1");
    Ok(())
}

/// From `codex_knowledge_test`.
#[test]
fn m18_codex_books_states_and_masking() -> TestRes {
    let gd = shared_gd()?;
    let mut s = session("continue");
    let db = db_with(hero(0, 20.0));
    let view = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
    assert_eq!(view.books.len(), 10, "ten books: {:?}", view.books);
    assert_eq!(view.achievements_total, 50);
    let mut rows = view.entries.iter();
    let recipe = rows
        .find(|e| e.book == "recipes" && e.state == "unknown")
        .ok_or("no unknown recipe")?;
    assert!(recipe.title == "???" && recipe.summary.is_empty());
    let id = recipe.entry_id.clone();
    for state in ["seen", "known"] {
        s.knowledge
            .insert(state.to_owned(), json!({ id.as_str(): true }));
        let v = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
        let e = v.entries.iter().find(|e| e.entry_id == id).ok_or("entry")?;
        assert_eq!(e.state, state);
        assert_ne!(e.title, "???", "{state} recipe shows its title");
        assert_eq!(v.discovered_count, view.discovered_count + 1);
        assert_eq!(v.total_count, view.total_count);
    }
    Ok(())
}

#[test]
fn m18_codex_never_exposes_a_rolled_hidden_site() -> TestRes {
    let gd = shared_gd()?;
    let mut db = db_with(hero(0, 20.0));
    let site = "Rolled Hidden Site 7781";
    let hidden = PlaceRecord {
        id: "l1".to_owned(),
        name: site.to_owned(),
        hidden: Some(true),
        ..PlaceRecord::default()
    };
    db.upsert_place(PlaceId::from_u32(1).ok_or("place id")?, hidden);
    for locale in ["en", "vi", "zh"] {
        let v = build_codex_state_with_locale(&session("continue"), &db, Some(&gd), locale);
        let text = serde_json::to_string(&v).map_err(|e| e.to_string())?;
        assert!(!text.contains(site), "{locale} codex leaks the hidden site");
    }
    Ok(())
}

fn karma(realm: i64, k_new: i64) -> DeathKarmaRequest<'static> {
    DeathKarmaRequest {
        playthrough_mode: "continue",
        birth_mode: "thien_dinh",
        tainted: false,
        r_max: realm,
        is_heir_life: false,
        start_realm: 0,
        k_new,
        known_per_karma: 6,
        ascended: false,
        fresh_bonus: 0,
    }
}

#[test]
fn m18_karma_formula_a_and_heir_costs() {
    for (realm, k_new, want) in [(1, 25, 5), (1, 0, 1), (3, 30, 9), (4, 60, 16), (0, 5, 0)] {
        let got = compute_death_karma(&karma(realm, k_new));
        assert_eq!(got, want, "realm {realm}, {k_new} new entries");
    }
    let heir = |r_max, start_realm, k_new| {
        compute_death_karma(&DeathKarmaRequest {
            is_heir_life: true,
            start_realm,
            ..karma(r_max, k_new)
        })
    };
    assert_eq!(heir(2, 2, 0), 0, "heir with no realm gained");
    assert_eq!(heir(2, 2, 15), 2, "heir discoveries still count");
    assert_eq!(heir(3, 2, 0), 4, "heir who rose a realm");
    let ascended = DeathKarmaRequest {
        ascended: true,
        ..karma(4, 0)
    };
    assert_eq!(compute_death_karma(&ascended), 31);
    for (playthrough_mode, birth_mode, tainted) in [
        ("one_life", "thien_dinh", false),
        ("sandbox", "thien_dinh", false),
        ("continue", "tu_dinh", false),
        ("continue", "thien_dinh", true),
    ] {
        let req = DeathKarmaRequest {
            playthrough_mode,
            birth_mode,
            tainted,
            ..karma(4, 60)
        };
        let label = (playthrough_mode, birth_mode, tainted);
        assert_eq!(compute_death_karma(&req), 0, "{label:?} earns nothing");
    }
    assert_eq!([0, 1, 2, 3, 4].map(heir_karma_cost), [0, 1, 3, 6, 10]);
}

fn succeed(heir: Option<PersonId>) -> Command {
    let heir_id = heir.map(|id| id.to_string());
    Command::SucceedLife { heir_id, inherit_abode: None, reattune_abode: None, priority_item_ids: None, extra_perks: None, rebirth_name: None, rebirth_gender: None, rebirth_birth_mode: None, rebirth_origin_id: None, rebirth_custom_talents: None, rebirth_custom_purities: None, rebirth_custom_variants: None, }
}

/// Puts the player at the pinnacle with children `kids`, then retires them.
fn retire_with_children(host: &mut SimHost, kids: &[PersonId]) -> Result<PersonId, String> {
    let old = set_level(host, 110)?;
    let me = old.to_string();
    for &k in kids {
        let c = host.db_mut().people.get_mut(k).ok_or("child")?;
        c.parent_id = Some(me.clone());
    }
    host.db_mut().rebuild_indices();
    let retire = Command::EndPlaythrough {
        retire_peacefully: true,
    };
    accept(host, retire)?;
    Ok(old)
}

fn mortals(host: &SimHost, realm: i64, n: usize) -> Vec<PersonId> {
    let (db, me) = (host.db(), &host.session().player_id);
    let fits = |id: &PersonId| {
        let p = db.people.get(*id);
        p.is_some_and(|p| !p.is_beast && p.id != *me && p.realm_index == realm)
    };
    db.living().iter().copied().filter(fits).take(n).collect()
}

#[test]
fn m18_succession_offers_heirs_and_refuses_overspending() -> TestRes {
    let mut host = load_host("continue")?;
    refuse(&mut host, succeed(None), "life_not_over")?;
    let kids = [mortals(&host, 1, 1), mortals(&host, 0, 2)].concat();
    let [dear, killer, cheap] = kids[..] else {
        return Err(format!("too few candidates: {kids:?}"));
    };
    let old = retire_with_children(&mut host, &kids)?;
    assert_eq!(host.session().playthrough_status, "succession");
    assert_eq!(host.session().karma, 6, "Hóa Thần life earns 6 karma");
    // The settlement ran before heirs were offered, and the killer is not one of them.
    let dead = host.db_mut().people.get_mut(old).ok_or("old")?;
    assert!(!dead.alive);
    dead.extras
        .insert("last_death_killer".to_owned(), json!(killer.to_string()));
    let heirs = list_eligible_heirs(host.db(), old, Some(killer));
    assert!(heirs.contains(&dear) && heirs.contains(&cheap) && !heirs.contains(&killer));
    let gd = shared_gd()?;
    let view = build_succession_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(view.post_death);
    assert!(view.heirs.iter().all(|h| h.person_id != killer.to_string()));
    let shown = view.heirs.iter().find(|h| h.person_id == dear.to_string());
    assert_eq!(shown.map(|h| h.karma_cost), Some(1));

    refuse(&mut host, succeed(Some(killer)), "ineligible_heir")?;
    host.session_mut().karma = 0;
    refuse(&mut host, succeed(Some(dear)), "insufficient_karma")?;
    assert_eq!(host.session().karma, 0, "a refusal spends nothing");
    assert_eq!(host.session().player_id, old.to_string());
    host.session_mut().karma = 5;
    host.session_mut().cheated = true;
    accept(&mut host, succeed(Some(dear)))?;
    let s = host.session();
    assert_eq!((s.karma, s.start_realm_this_life), (4, 1));
    assert_eq!(s.player_id, dear.to_string());
    assert!(s.is_heir_life && !s.life_over && s.k_new_this_life == 0);
    assert!(s.cheated, "cheated persists across succession");
    assert_eq!((s.continue_generation, s.recognition_used), (2, 0));
    assert!(s.fated_continue_generation < 2, "cheated line is not fated");
    assert_eq!(s.past_ties.len(), 1);
    Ok(())
}

#[test]
fn m18_third_fated_generation_earns_ke_thua_tam_dai() -> TestRes {
    let id = "ke_thua_tam_dai";
    let mut l = Life::new("continue")?;
    for (generation, want) in [(1, false), (2, false), (3, true)] {
        l.s.fated_continue_generation = generation;
        l.check(hero(0, 20.0), id, want, "fated generation");
    }
    l.s.playthrough_mode = "one_life".to_owned();
    l.check(hero(0, 20.0), id, false, "Continue mode only");
    Ok(())
}

#[test]
fn m18_one_life_ends_without_heirs_or_karma() -> TestRes {
    let mut host = load_host("one_life")?;
    let kids = mortals(&host, 0, 1);
    retire_with_children(&mut host, &kids)?;
    let s = host.session();
    // Base death karma in `one_life` mode remains 0; T-029 credits only earned One-Life
    // milestones (`ol_foundation_seal` = 2) into both `session.karma` and `one_life_karma_bank`.
    let banked = s
        .knowledge
        .get("one_life_karma_bank")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!((s.playthrough_status.as_str(), s.karma, banked), ("ended", 2, 2));
    // RC16-5B-01: ending a one_life playthrough detaches cleanly to POST_DEATH_OBSERVER
    // (`life_over = false`, `observer_mode = true`), blocking SucceedLife as `observer_mode`.
    assert!(!s.life_over && s.player_id.is_empty());
    refuse(&mut host, succeed(None), "observer_mode")?;
    // Before detaching (`life_over = true` in one_life mode), SucceedLife still returns
    // `continue_not_enabled`.
    let mut dead_host = load_host("one_life")?;
    dead_host.session_mut().life_over = true;
    refuse(&mut dead_host, succeed(None), "continue_not_enabled")
}

/// From `world_chronicle_and_ascension_checks_test`.
#[test]
fn m18_living_era_chronicle_is_deterministic_and_spaced() {
    let ctx = |year, season| TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed: 4242,
        player_id: None,
        observer_only: true,
        news: Vec::new(),
    };
    let too_early = LIVING_ERA_START_YEAR - 1;
    assert_eq!(living_era_index_for_year(4242, too_early), -1);
    let run = || {
        let mut db = db_with(hero(4, 500.0));
        let mut fired = Vec::new();
        for year in 1340..1600 {
            for season in 0..4 {
                let r = tick_s8_living_era(&mut db, &mut ctx(year, season));
                if r.event_id.is_some() {
                    assert_eq!(season, 0, "eras begin in spring");
                    fired.push((year, r.kind.unwrap_or_default()));
                    let again = tick_s8_living_era(&mut db, &mut ctx(year, season));
                    assert!(again.event_id.is_none(), "one era per year");
                }
            }
        }
        fired
    };
    let fired = run();
    assert_eq!(fired, run(), "same seed, same chronicle");
    assert!(fired.len() >= 7, "{fired:?}");
    assert!((1355..=1365).contains(&fired[0].0), "{fired:?}");
    for w in fired.windows(2) {
        assert!((25..=35).contains(&(w[1].0 - w[0].0)), "{fired:?}");
    }
}

#[test]
fn m18_ascension_needs_level_110_and_pays_25_karma() -> TestRes {
    let mut host = load_host("continue")?;
    host.session_mut().tribulation_enabled = false;
    let old = set_level(&mut host, 109)?;
    let ascend = || Command::AttemptAscension;
    refuse(&mut host, ascend(), "not_ready_for_ascension")?;
    set_level(&mut host, 110)?;
    accept(&mut host, ascend())?;
    assert_eq!(host.session().karma, 31, "6 for the realm, 25 to ascend");
    assert!(host.session().life_over);
    let p = host.db().people.get(old).ok_or("player")?;
    assert_eq!(p.extras.get("ascended"), Some(&Value::Bool(true)));
    let mut events = host.db().events.iter();
    assert!(events.any(|(_, e)| e.event_type.as_deref() == Some("player_ascended")));
    Ok(())
}
