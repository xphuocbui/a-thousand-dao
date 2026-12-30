//! `T-087` integration tests: `record_codex_discovery` writing `ACCOUNT_CODEX_KEYS` +
//! `k_new_this_life`, World History `0/1,011` unlock via `uncover_chronicle` + NewGame carryover,
//! and typed `AchievementEligibilityDto` + `hoa_than_root_tiers` on `CodexStateView`.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_core::{ItemId, PersonId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::SimHost;
use sim_session::codex_discovery::{
    can_write_codex, codex_book_entry_level, parse_event_granted_item_id, record_codex_cast_met,
    record_codex_discovery, record_codex_from_event_lines, record_codex_history, record_codex_item,
    record_codex_player_variants,
};
use sim_session::views::lifecycle::build_codex_state_with_locale;
use sim_state::{SessionState, WorldDb};

type Res = Result<(), String>;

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
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("valid pid {n}"))
}

fn fated_session(mode: &str) -> SessionState {
    SessionState {
        player_id: "p1".to_owned(),
        playthrough_mode: mode.to_owned(),
        playthrough_id: "pt_t087".to_owned(),
        playthrough_status: "active".to_owned(),
        tribulation_enabled: true,
        ..SessionState::default()
    }
}

fn fated_db(birth_mode: &str) -> WorldDb {
    let mut db = WorldDb::default();
    db.upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lâm Tĩnh".to_owned(),
            is_player: true,
            alive: true,
            birth_mode: Some(birth_mode.to_owned()),
            realm_index: 1,
            level: 10,
            age: 24.0,
            ..PersonRecord::default()
        },
    );
    db.switch_player(Some(pid(1)));
    db
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, String> {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let raw = serde_json::to_vec(&req).map_err(|e| e.to_string())?;
    serde_json::from_slice(&host.post(&raw)).map_err(|e| e.to_string())
}

fn post_view(host: &mut SimHost, view: ViewReq, locale: &str) -> Result<Reply, String> {
    let req = WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    };
    let raw = serde_json::to_vec(&req).map_err(|e| e.to_string())?;
    serde_json::from_slice(&host.post(&raw)).map_err(|e| e.to_string())
}

fn new_game_cmd(seed: u64, preset: &str, mode: &str) -> Command {
    Command::NewGame {
        seed: U64Str::from_u64(seed),
        name: "Tô Bạch".to_owned(),
        origin_id: "tan_tu".to_owned(),
        root_id: "kim".to_owned(),
        observer_start: false,
        storyteller_preset: preset.to_owned(),
        playthrough_mode: Some(mode.to_owned()),
        birth_mode: Some("thien_dinh".to_owned()),
        tribulation_enabled: Some(true),
        gender: Some("male".to_owned()),
        fighter_preset: None,
        portrait_key: None,
        custom_talents: None,
        custom_purities: None,
        custom_variants: None,
        starting_sect_id: None,
    }
}

#[test]
fn t087_record_codex_discovery_gates_monotonic_and_k_new_this_life() -> Res {
    let db = fated_db("thien_dinh");
    let mut s = fated_session("continue");
    assert!(can_write_codex(&s, &db));

    // "" -> "seen" writes account key without incrementing k_new_this_life.
    assert!(!record_codex_discovery(
        &mut s,
        &db,
        "recipes",
        "tu_khi_dan",
        "seen"
    ));
    assert_eq!(codex_book_entry_level(&s, "recipes", "tu_khi_dan"), "seen");
    assert_eq!(s.k_new_this_life, 0);

    // "seen" -> "known" promotes and increments k_new_this_life once.
    assert!(record_codex_discovery(
        &mut s,
        &db,
        "recipes",
        "tu_khi_dan",
        "known"
    ));
    assert_eq!(codex_book_entry_level(&s, "recipes", "tu_khi_dan"), "known");
    assert_eq!(s.k_new_this_life, 1);

    // Duplicate "known" and downgrade attempt to "seen" are idempotent no-ops.
    assert!(!record_codex_discovery(
        &mut s,
        &db,
        "recipes",
        "tu_khi_dan",
        "known"
    ));
    assert!(!record_codex_discovery(
        &mut s,
        &db,
        "recipes",
        "tu_khi_dan",
        "seen"
    ));
    assert_eq!(codex_book_entry_level(&s, "recipes", "tu_khi_dan"), "known");
    assert_eq!(s.k_new_this_life, 1);

    // Rule 9 / ADR-0017 quarantine gates block writes & karma completely.
    let db_custom = fated_db("tu_dinh");
    let mut s_custom = fated_session("continue");
    assert!(!can_write_codex(&s_custom, &db_custom));
    assert!(!record_codex_discovery(
        &mut s_custom,
        &db_custom,
        "history",
        "C001",
        "known"
    ));
    assert_eq!(s_custom.k_new_this_life, 0);
    assert!(s_custom.knowledge.get("history").is_none());

    for (mode, cheated, latched) in [
        ("continue", true, false),
        ("sandbox", false, false),
        ("observer", false, false),
        ("continue", false, true),
    ] {
        let mut s_bad = fated_session(mode);
        s_bad.cheated = cheated;
        let mut db_bad = fated_db("thien_dinh");
        if latched {
            let obs = db_bad
                .world
                .w_observer_state
                .get_or_insert_with(Default::default);
            obs.insert("sandbox_latched".to_owned(), Value::Bool(true));
        }
        assert!(!record_codex_history(&mut s_bad, &db_bad, "C001", "known"));
        assert_eq!(s_bad.k_new_this_life, 0);
        assert!(s_bad.knowledge.get("history").is_none());
    }
    Ok(())
}

#[test]
fn t087_uncover_chronicle_unblocks_world_history_and_carries_over_new_game() -> Res {
    let gd = shared_gd()?;
    let cid = "N-lang_dao-03".to_owned();
    assert!(
        gd.world_history.events.iter().any(|e| e.id == cid),
        "world_history must contain authored secret chronicle {cid}"
    );
    let expected_entry_id = format!("history:{cid}");

    let mut host = SimHost::new(8701);
    host.attach_game_data(Arc::clone(&gd));
    let start_rep = post_cmd(&mut host, new_game_cmd(8701, "standard", "continue"))?;
    assert!(matches!(start_rep, Reply::WorldSummary(_)));
    host.session_mut().pending_perk_offer.clear();

    // Before uncovering: World History entry starts locked/unknown (`0/1,011`).
    let Reply::CodexState(before) = post_view(&mut host, ViewReq::CodexState, "en")? else {
        return Err("expected CodexState".to_owned());
    };
    let hist_before: Vec<_> = before
        .entries
        .iter()
        .filter(|e| e.book == "history")
        .collect();
    assert_eq!(hist_before.len(), gd.world_history.events.len());
    let row_before = hist_before
        .iter()
        .find(|e| e.entry_id == expected_entry_id)
        .ok_or("missing history entry before uncover")?;
    assert_eq!(row_before.state, "unknown");
    assert_eq!(row_before.title, "???");
    assert!(row_before.summary.is_empty());

    // Arm the real authored story template `st_lang_dao_3` whose choice 0 runs
    // `{"type": "uncover_chronicle", "chronicle_id": "N-lang_dao-03"}`.
    let player_id = host.session().player_id.clone();
    host.session_mut().pending_event = json!({
        "id": "st_lang_dao_3",
        "template_id": "st_lang_dao_3",
        "root_id": player_id,
    });

    let k_before = host.session().k_new_this_life;
    let res = post_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "st_lang_dao_3".to_owned(),
            choice_id: "0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    )?;
    assert!(
        matches!(res, Reply::ActionAck { .. }),
        "expected ActionAck resolving uncover_chronicle, got {res:?}"
    );
    assert_eq!(
        host.session().k_new_this_life,
        k_before + 1,
        "uncover_chronicle must increment k_new_this_life"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "history", &cid),
        "known"
    );

    // CodexState now unmasks that World History entry with real prose.
    let Reply::CodexState(after) = post_view(&mut host, ViewReq::CodexState, "en")? else {
        return Err("expected CodexState after uncover".to_owned());
    };
    let row_after = after
        .entries
        .iter()
        .find(|e| e.entry_id == expected_entry_id)
        .ok_or("missing history entry after uncover")?;
    assert_eq!(row_after.state, "known");
    assert_ne!(row_after.title, "???");
    assert!(!row_after.summary.is_empty());

    // Starting a clean NewGame carries ACCOUNT_CODEX_KEYS (`history`) forward across worlds!
    let next_rep = post_cmd(&mut host, new_game_cmd(8702, "standard", "continue"))?;
    assert!(matches!(next_rep, Reply::WorldSummary(_)));
    assert_eq!(
        codex_book_entry_level(host.session(), "history", &cid),
        "known",
        "account-level World History must carry over across clean NewGame"
    );
    let Reply::CodexState(carried) = post_view(&mut host, ViewReq::CodexState, "en")? else {
        return Err("expected CodexState after NewGame".to_owned());
    };
    let row_carried = carried
        .entries
        .iter()
        .find(|e| e.entry_id == expected_entry_id)
        .ok_or("missing carried history entry")?;
    assert_eq!(row_carried.state, "known");
    assert!(!row_carried.summary.is_empty());
    Ok(())
}

#[test]
fn t087_codex_emits_typed_achievement_eligibility_and_hoa_than_root_tiers() -> Res {
    let gd = shared_gd()?;
    let mut db = fated_db("thien_dinh");

    // 1. Clean One Life + Tribulation ON -> all 3 eligibility gates true, 0 reasons.
    let mut s = fated_session("one_life");
    s.knowledge
        .insert("hoa_than_root_tiers".to_owned(), json!([4, 1, 4, 99, 0]));
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.hoa_than_root_tier = Some(2);
    }
    let view_ol = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
    let elig_ol = view_ol.eligibility.as_ref().ok_or("missing eligibility")?;
    assert!(elig_ol.can_earn_normal);
    assert!(elig_ol.can_earn_one_life);
    assert!(elig_ol.can_earn_tribulation);
    assert!(elig_ol.reasons.is_empty(), "got {:?}", elig_ol.reasons);
    assert_eq!(view_ol.eligibility_ok, Some(true));
    assert_eq!(view_ol.hoa_than_root_tiers, Some(vec![1, 2, 4]));

    // 2. Continue mode -> normal & tribulation true, one_life false (`continue_mode`).
    let s_cont = fated_session("continue");
    let view_cont = build_codex_state_with_locale(&s_cont, &db, Some(&gd), "en");
    let elig_cont = view_cont.eligibility.as_ref().ok_or("missing elig")?;
    assert!(elig_cont.can_earn_normal);
    assert!(!elig_cont.can_earn_one_life);
    assert!(elig_cont.can_earn_tribulation);
    assert!(elig_cont.reasons.iter().any(|r| r == "continue_mode"));

    // 3. One Life + death_reloaded + tribulation_enabled=false -> normal true, both others false.
    let mut s_dr = fated_session("one_life");
    s_dr.death_reloaded = true;
    s_dr.tribulation_enabled = false;
    let view_dr = build_codex_state_with_locale(&s_dr, &db, Some(&gd), "en");
    let elig_dr = view_dr.eligibility.as_ref().ok_or("missing elig")?;
    assert!(elig_dr.can_earn_normal);
    assert!(!elig_dr.can_earn_one_life);
    assert!(!elig_dr.can_earn_tribulation);
    assert!(elig_dr.reasons.iter().any(|r| r == "death_reloaded"));
    assert!(elig_dr.reasons.iter().any(|r| r == "tribulation_off"));

    // 4. Custom birth (`tu_dinh`) & cheated -> all 3 false.
    let db_tu = fated_db("tu_dinh");
    let mut s_ch = fated_session("one_life");
    s_ch.cheated = true;
    let view_bad = build_codex_state_with_locale(&s_ch, &db_tu, Some(&gd), "en");
    let elig_bad = view_bad.eligibility.as_ref().ok_or("missing elig")?;
    assert!(!elig_bad.can_earn_normal);
    assert!(!elig_bad.can_earn_one_life);
    assert!(!elig_bad.can_earn_tribulation);
    assert!(elig_bad.reasons.iter().any(|r| r == "custom_birth_mode"));
    assert!(elig_bad.reasons.iter().any(|r| r == "cheated"));
    assert_eq!(view_bad.eligibility_ok, Some(false));
    Ok(())
}

#[test]
fn t087_item_cast_variant_secret_hooks_populate_codex_view() -> Res {
    let gd = shared_gd()?;
    let mut db = fated_db("thien_dinh");
    let mut s = fated_session("continue");

    if let Some(p) = db.people.get_mut(pid(1)) {
        p.linh_can = Some(json!({"elements": {"kim": 40.0}, "variants": {"loi": 35.0}}));
    }
    record_codex_player_variants(&mut s, &db);

    let cast_key = gd
        .world_history
        .people
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no cast")?;
    let npc = PersonRecord {
        id: "p2".to_owned(),
        cast_key: Some(cast_key.clone()),
        linh_can: Some(json!({"elements": {}, "variants": {"bang": 25.0}})),
        ..PersonRecord::default()
    };
    record_codex_cast_met(&mut s, &db, &npc);

    let named_key = gd
        .named_items
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no named item")?;
    let item = ItemRecord {
        id: ItemId::from_u32(10).ok_or("iid")?.to_string(),
        kind: Some("artifact".to_owned()),
        named: Some(named_key.clone()),
        ..ItemRecord::default()
    };
    record_codex_item(&mut s, &db, &item);

    let view = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
    let state_of = |eid: &str| {
        view.entries
            .iter()
            .find(|e| e.entry_id == eid)
            .map(|e| e.state.as_str())
    };
    assert_eq!(state_of("variant:loi"), Some("known"));
    assert_eq!(state_of("variant:bang"), Some("seen"));
    assert_eq!(state_of(&format!("cast:{cast_key}")), Some("seen"));
    assert_eq!(state_of(&format!("item:{named_key}")), Some("known"));
    assert!(s.k_new_this_life >= 2);
    Ok(())
}

#[test]
fn t087_rc_w4r6_01_event_granted_items_record_codex_entries() -> Res {
    let gd = shared_gd()?;
    let mut host = SimHost::new(8711);
    host.attach_game_data(Arc::clone(&gd));
    let start = post_cmd(&mut host, new_game_cmd(8711, "standard", "continue"))?;
    assert!(matches!(start, Reply::WorldSummary(_)));
    host.session_mut().pending_perk_offer.clear();

    // 1. Live ResolveEventChoice on `st_thai_chi_3` choice 0 executes BOTH `uncover_chronicle`
    // ("N-thai_chi-04") and `{"type": "herb", ...}` which emits `"item:herb:iN"`.
    let player_id = host.session().player_id.clone();
    host.session_mut().pending_event = json!({
        "id": "st_thai_chi_3",
        "template_id": "st_thai_chi_3",
        "root_id": player_id,
    });
    let k0 = host.session().k_new_this_life;
    let res = post_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "st_thai_chi_3".to_owned(),
            choice_id: "0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    )?;
    assert!(
        matches!(res, Reply::ActionAck { .. }),
        "expected ActionAck on st_thai_chi_3, got {res:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "history", "N-thai_chi-04"),
        "known"
    );
    let herbs_known = host
        .session()
        .knowledge
        .get("herbs")
        .and_then(Value::as_object)
        .map_or(0, |m| {
            m.values().filter(|v| v.as_str() == Some("known")).count()
        });
    assert!(
        herbs_known >= 1,
        "item:herb:{{iid}} from st_thai_chi_3 must record a known herb in account Codex"
    );
    assert_eq!(host.session().k_new_this_life, k0 + 2);

    // 2. Parser & `record_codex_from_event_lines` across `item:treasure:`, `item:cong_phap:`,
    // `plan_herb:`, and rejection of unrelated/empty lines.
    assert!(parse_event_granted_item_id("memory:i1").is_none());
    assert!(parse_event_granted_item_id("flag:x=i2").is_none());
    assert!(parse_event_granted_item_id("item:treasure:empty").is_none());

    let mut db = fated_db("thien_dinh");
    let mut s = fated_session("continue");
    let treasure_tpl = gd
        .items_treasures
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no treasure")?;
    let tech_id = gd
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no cong_phap")?;
    let herb_tpl = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no herb")?;
    let iid1 = ItemId::from_u32(101).ok_or("iid1")?;
    let iid2 = ItemId::from_u32(102).ok_or("iid2")?;
    let iid3 = ItemId::from_u32(103).ok_or("iid3")?;
    db.upsert_item(
        iid1,
        ItemRecord {
            id: iid1.to_string(),
            kind: Some("treasure".to_owned()),
            template_id: Some(treasure_tpl.clone()),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid2,
        ItemRecord {
            id: iid2.to_string(),
            kind: Some("cong_phap".to_owned()),
            tech_id: Some(tech_id.clone()),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid3,
        ItemRecord {
            id: iid3.to_string(),
            kind: Some("herb".to_owned()),
            template_id: Some(herb_tpl.clone()),
            ..ItemRecord::default()
        },
    );
    let lines = vec![
        format!("item:treasure:{iid1}"),
        format!("item:cong_phap:{iid2}"),
        format!("plan_herb:{iid3}"),
        "memory:i101".to_owned(),
    ];
    record_codex_from_event_lines(&mut s, &db, &lines);
    assert_eq!(codex_book_entry_level(&s, "items", &treasure_tpl), "known");
    assert_eq!(codex_book_entry_level(&s, "techniques", &tech_id), "seen");
    assert_eq!(codex_book_entry_level(&s, "herbs", &herb_tpl), "known");
    assert_eq!(
        s.k_new_this_life, 2,
        "only newly known treasure + plan_herb increment k_new_this_life (not seen cong_phap)"
    );
    Ok(())
}

#[test]
fn t087_rc_w4r6_03_quarantine_blocks_observer_status_and_tu_dinh_hoa_than_leak() -> Res {
    let gd = shared_gd()?;

    // Part 1: `playthrough_status == "observer"` blocks eligibility & realm achievements even when
    // `playthrough_mode == "one_life"` and `birth_mode == "thien_dinh"`.
    let mut db = fated_db("thien_dinh");
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.realm_index = 4;
        p.level = 100;
    }
    let mut s_obs = fated_session("one_life");
    s_obs.playthrough_status = "observer".to_owned();
    let view_obs = build_codex_state_with_locale(&s_obs, &db, Some(&gd), "en");
    let elig_obs = view_obs.eligibility.as_ref().ok_or("missing obs elig")?;
    assert!(!elig_obs.can_earn_normal);
    assert!(!elig_obs.can_earn_one_life);
    assert!(elig_obs.reasons.iter().any(|r| r == "mode_observer"));
    assert!(
        view_obs.achievement_rows.iter().all(|r| !r.unlocked),
        "observer status must not unlock realm achievements"
    );

    // Trap #1 guard: `playthrough_status == "ended"` on an ascended `one_life` Fated player
    // MUST still unlock `ascended_upper_realm` / `one_life` badges before detach.
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.player_milestones = Some(json!({ "ascended": true }));
    }
    let mut s_end = fated_session("one_life");
    s_end.playthrough_status = "ended".to_owned();
    let view_end = build_codex_state_with_locale(&s_end, &db, Some(&gd), "en");
    assert!(
        view_end
            .achievement_rows
            .iter()
            .any(|r| r.id == "hoa_than" && r.unlocked),
        "playthrough_status=ended must still unlock Fated realm/one_life badges before detach"
    );

    // Part 2: `tu_dinh` Hoa Than breakthrough must NOT write `hoa_than_root_tiers` into
    // `session.knowledge`, surface in CodexState, or carry over into a clean Fated NewGame.
    let mut host = SimHost::new(8713);
    host.attach_game_data(Arc::clone(&gd));
    // Part 2: REAL `tu_dinh` Hoa Than breakthrough (`realm_index 3 -> 4`) through live
    // `turn_cult_bt.rs` must NOT write `hoa_than_root_tiers` into `session.knowledge`,
    // must NOT surface `player.hoa_than_root_tier` in `CodexState`, and must NOT carry
    // `hoa_than_root_tiers` or tainted `player.extras["achievements_unlocked"]` into a clean Fated `NewGame`.
    let mut host = SimHost::new(8713);
    host.attach_game_data(Arc::clone(&gd));
    let mut cmd_tu = new_game_cmd(8713, "standard", "continue");
    if let Command::NewGame {
        ref mut birth_mode, ..
    } = cmd_tu
    {
        *birth_mode = Some("tu_dinh".to_owned());
    }
    assert!(matches!(
        post_cmd(&mut host, cmd_tu)?,
        Reply::WorldSummary(_)
    ));
    host.session_mut().pending_perk_offer.clear();
    let p_str = host.session().player_id.clone();
    let p_id: PersonId = p_str
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;
    let bar = sim_rules::cultivation::ladder::bar_cost(&gd, 3);
    let max_lv_r3 = gd
        .realms
        .iter()
        .nth(3)
        .map_or(80, |(_, _, r)| i64::from(r.levels[1]));
    let bt_pill_tag = gd
        .realms
        .iter()
        .nth(4)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(sim_data::DataVal::as_str)
        .map(str::to_owned);
    // Boost player's current place density so Hoa Than realm condition (`check_realm_condition`) is met.
    if let Some(loc_s) = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.location_id.clone())
        && let Some(lid) = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", &loc_s)
        && let Some(pl) = host.db_mut().places.get_mut(lid)
    {
        pl.density = Some(10.0);
    }
    host.session_mut().tribulation_enabled = false;
    for _ in 0..512 {
        if host
            .db()
            .people
            .get(p_id)
            .is_some_and(|p| p.realm_index >= 4)
        {
            break;
        }
        let pill_arg = if let Some(ref tag) = bt_pill_tag {
            let pi = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("bt_pill_iid")?;
            host.db_mut().upsert_item(
                pi,
                ItemRecord {
                    id: pi.to_string(),
                    kind: Some("pill".to_owned()),
                    template_id: Some(tag.clone()),
                    owner_id: Some(p_str.clone()),
                    quality: Some(json!(5)),
                    qty: Some(1.0),
                    ..ItemRecord::default()
                },
            );
            Some(pi.to_string())
        } else {
            None
        };
        if let Some(p) = host.db_mut().people.get_mut(p_id) {
            p.realm_index = 3;
            p.stage = 3;
            p.level = max_lv_r3;
            p.level_peak = max_lv_r3;
            p.tu_vi = bar + 10.0;
            p.has_insight = Some(true);
            p.tam_ma = 0.0;
            p.dan_doc = 0.0;
            p.vitality = 1.0;
            p.bare_attempts = 0;
            p.season_time_used = Some(0.0);
            p.birth_mode = Some("tu_dinh".to_owned());
        }
        host.session_mut().season_time_used = 0.0;
        host.session_mut().pending_event = Value::Null;
        let bt_rep = post_cmd(
            &mut host,
            Command::AttemptBreakthrough {
                pill_item_id: pill_arg,
                use_talisman: false,
                burn_life: None,
                confirm_bare: Some(true),
            },
        )?;
        assert!(
            !matches!(bt_rep, Reply::Error { .. }),
            "tu_dinh breakthrough should not error, got {bt_rep:?}"
        );
    }
    let p_after_bt = host.db().people.get(p_id).ok_or("missing tu_dinh player")?;
    assert_eq!(
        p_after_bt.realm_index, 4,
        "test must legitimately advance tu_dinh player through turn_cult_bt.rs to Hoa Than (realm 4)"
    );
    assert!(
        p_after_bt.hoa_than_root_tier.is_some(),
        "live turn_cult_bt.rs must stamp player.hoa_than_root_tier on realm 3 -> 4"
    );
    assert!(
        host.session()
            .knowledge
            .get("hoa_than_root_tiers")
            .is_none(),
        "tu_dinh Hoa Than must never write session.knowledge['hoa_than_root_tiers']"
    );
    let Reply::CodexState(tu_codex) = post_view(&mut host, ViewReq::CodexState, "en")? else {
        return Err("expected CodexState for tu_dinh".to_owned());
    };
    assert_eq!(
        tu_codex.hoa_than_root_tiers.as_deref(),
        Some(&[][..]),
        "tu_dinh CodexState must not leak player.hoa_than_root_tier"
    );
    // Seed tainted achievement on the tu_dinh character and verify clean Fated NewGame carries
    // NEITHER `hoa_than_root_tiers` NOR `"fake_sandbox_badge"`.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.extras.insert(
            "achievements_unlocked".to_owned(),
            json!(["fake_sandbox_badge"]),
        );
    }
    assert!(matches!(
        post_cmd(&mut host, new_game_cmd(8716, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    assert!(
        host.session()
            .knowledge
            .get("hoa_than_root_tiers")
            .is_none(),
        "tu_dinh hoa_than_root_tiers must not carry over into clean Fated NewGame"
    );
    let carried_ach = host
        .session()
        .knowledge
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .is_some_and(|a| a.iter().any(|v| v.as_str() == Some("fake_sandbox_badge")));
    assert!(
        !carried_ach,
        "tu_dinh player.extras['achievements_unlocked'] must not carry over into clean Fated NewGame"
    );

    // Part 3 (Trap #2 guard): Clean Fated carryover survives an Observer session into NewGame,
    // while tainted observer-session `player.extras["achievements_unlocked"]` is quarantined.
    let mut host_clean = SimHost::new(8714);
    host_clean.attach_game_data(Arc::clone(&gd));
    assert!(matches!(
        post_cmd(&mut host_clean, new_game_cmd(8714, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    let db_clean_snap = host_clean.db().clone();
    assert!(record_codex_history(
        host_clean.session_mut(),
        &db_clean_snap,
        "N-lang_dao-03",
        "known"
    ));
    let clean_pid: PersonId = host_clean
        .session()
        .player_id
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;
    if let Some(p) = host_clean.db_mut().people.get_mut(clean_pid) {
        p.extras.insert(
            "achievements_unlocked".to_owned(),
            json!(["fake_observer_badge"]),
        );
    }
    host_clean.session_mut().playthrough_status = "observer".to_owned();
    assert!(matches!(
        post_cmd(&mut host_clean, new_game_cmd(8715, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    assert_eq!(
        codex_book_entry_level(host_clean.session(), "history", "N-lang_dao-03"),
        "known",
        "clean Fated Codex progress must survive non-sandbox Observer -> NewGame"
    );
    let carried_obs_ach = host_clean
        .session()
        .knowledge
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .is_some_and(|a| a.iter().any(|v| v.as_str() == Some("fake_observer_badge")));
    assert!(
        !carried_obs_ach,
        "observer-status player.extras['achievements_unlocked'] must not carry over"
    );
    Ok(())
}

#[test]
fn t087_rc_w4r6_04_succession_rebirth_and_ascension_rollback_codex_ordering() -> Res {
    let gd = shared_gd()?;
    let make_succeed = |heir_id: Option<String>, birth_mode: Option<String>| Command::SucceedLife {
        heir_id,
        inherit_abode: Some(false),
        reattune_abode: Some(false),
        priority_item_ids: None,
        extra_perks: Some(0),
        rebirth_name: Some("Hậu Nhân".to_owned()),
        rebirth_gender: Some("M".to_owned()),
        rebirth_birth_mode: birth_mode,
        rebirth_origin_id: Some("standard".to_owned()),
        rebirth_custom_talents: None,
        rebirth_custom_purities: None,
        rebirth_custom_variants: None,
    };

    // 1. Heir Succession (`thien_dinh` -> NPC heir with `birth_mode = None` & variant `"loi"`).
    let mut host = SimHost::new(8720);
    host.attach_game_data(Arc::clone(&gd));
    assert!(matches!(
        post_cmd(&mut host, new_game_cmd(8720, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    host.session_mut().pending_perk_offer.clear();
    let old_pid: PersonId = host
        .session()
        .player_id
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;
    let heir_pid = host
        .db()
        .people
        .iter()
        .find(|&(id, p)| id != old_pid && p.alive && !p.is_beast)
        .map(|(id, _)| id)
        .ok_or("missing living NPC heir")?;
    if let Some(hp) = host.db_mut().people.get_mut(heir_pid) {
        hp.parent_id = Some(old_pid.to_string());
        hp.realm_index = 0;
        hp.age = 18.0;
        hp.birth_mode = None;
        hp.linh_can = Some(json!({"elements": {"kim": 40.0}, "variants": {"loi": 30.0}}));
    }
    host.db_mut().rebuild_indices();
    host.session_mut().karma = 20;
    host.session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["S1-1", "S1-2"]));
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    let rep = post_cmd(&mut host, make_succeed(Some(heir_pid.to_string()), None))?;
    assert!(
        !matches!(rep, Reply::Error { .. }),
        "heir succession failed: {rep:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "secrets", "S1-1"),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "secrets", "S1-2"),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "variants", "loi"),
        "known"
    );
    assert_eq!(
        host.session().k_new_this_life,
        1,
        "only heir's own new variant (`loi`) may count in heir's k_new_this_life, not predecessor S1-1/S1-2"
    );

    // 2. Rebirth (`thien_dinh` -> `thien_dinh`): predecessor secrets preserved, `k_new_this_life == 0`
    // (when new life has no unrecorded variants).
    host.session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["S1-3"]));
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    let rep2 = post_cmd(&mut host, make_succeed(None, Some("thien_dinh".to_owned())))?;
    assert!(
        !matches!(rep2, Reply::Error { .. }),
        "rebirth failed: {rep2:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "secrets", "S1-3"),
        "known"
    );
    let new_pid2: PersonId = host
        .session()
        .player_id
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;
    let new_variants = host
        .db()
        .people
        .get(new_pid2)
        .map(|p| {
            sim_rules::character::linh_can::LinhCan::from_person(p)
                .variants
                .keys()
                .filter(|v| v.as_str() != "loi")
                .count() as i64
        })
        .unwrap_or(0);
    assert_eq!(
        host.session().k_new_this_life,
        new_variants,
        "predecessor S1-3 must NOT inflate reborn thien_dinh k_new_this_life"
    );

    // 3. Rebirth (`thien_dinh` -> `tu_dinh`): predecessor's Fated secrets MUST still be preserved.
    host.session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["S1-4"]));
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    let rep3 = post_cmd(&mut host, make_succeed(None, Some("tu_dinh".to_owned())))?;
    assert!(
        !matches!(rep3, Reply::Error { .. }),
        "thien_dinh -> tu_dinh rebirth failed: {rep3:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "secrets", "S1-4"),
        "known"
    );

    // 4. Event `pending_ascension_tribulation` rollback: Realm-1 Fated player resolves
    // `ev_hook_pinnacle_hoa_than_110` choice 3 (`ascend_upper_realm`) -> Reply::Error -> 0 Codex writes!
    let mut host4 = SimHost::new(8724);
    host4.attach_game_data(Arc::clone(&gd));
    assert!(matches!(
        post_cmd(&mut host4, new_game_cmd(8724, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    host4.session_mut().pending_perk_offer.clear();
    let p4 = host4.session().player_id.clone();
    let cast_key = gd
        .world_history
        .people
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no cast")?;
    let npc_id = PersonId::from_u32(990_001).ok_or("npc_id")?;
    host4.db_mut().upsert_person(
        npc_id,
        PersonRecord {
            id: npc_id.to_string(),
            name: "Cố Nhân".to_owned(),
            alive: true,
            cast_key: Some(cast_key.clone()),
            ..PersonRecord::default()
        },
    );
    host4
        .session_mut()
        .knowledge
        .insert("found".to_owned(), json!(["S1-9"]));
    host4.session_mut().pending_event = json!({
        "id": "ev_hook_pinnacle_hoa_than_110",
        "template_id": "ev_hook_pinnacle_hoa_than_110",
        "root_id": p4,
        "npc_id": npc_id.to_string(),
    });
    let k4 = host4.session().k_new_this_life;
    let asc_err = post_cmd(
        &mut host4,
        Command::ResolveEventChoice {
            event_id: "ev_hook_pinnacle_hoa_than_110".to_owned(),
            choice_id: "3".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    )?;
    assert!(
        matches!(asc_err, Reply::Error { .. }),
        "realm-1 ascend_upper_realm must fail with Reply::Error, got {asc_err:?}"
    );
    assert_eq!(
        codex_book_entry_level(host4.session(), "secrets", "S1-9"),
        ""
    );
    assert_eq!(
        codex_book_entry_level(host4.session(), "cast", &cast_key),
        ""
    );
    assert_eq!(host4.session().k_new_this_life, k4);
    Ok(())
}

#[test]
fn t087_rc_w4r6_05_primary_gameplay_paths_record_codex_entries() -> Res {
    let gd = shared_gd()?;
    let mut host = SimHost::new(8730);
    host.attach_game_data(Arc::clone(&gd));
    assert!(matches!(
        post_cmd(&mut host, new_game_cmd(8730, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    host.session_mut().pending_perk_offer.clear();
    let p_str = host.session().player_id.clone();
    let p_id: PersonId = p_str
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;
    let k0 = host.session().k_new_this_life;

    // 1. Item-backed herb harvest via `CraftAction { action: "harvest" }`.
    let herb_id = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no herb")?;
    let h_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("h_iid")?;
    host.db_mut().upsert_item(
        h_iid,
        ItemRecord {
            id: h_iid.to_string(),
            template_id: Some(herb_id.clone()),
            kind: Some("herb".to_owned()),
            owner_id: Some(p_str.clone()),
            plot: Some(json!(0)),
            age: Some(20.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let r_harv = post_cmd(
        &mut host,
        Command::CraftAction {
            action: "harvest".to_owned(),
            recipe_id: "0".to_owned(),
            qty: 1,
            target_item_id: Some("0".to_owned()),
            herb_picks: None,
        },
    )?;
    assert!(
        matches!(r_harv, Reply::ActionAck { .. }),
        "harvest: {r_harv:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "herbs", &herb_id),
        "known"
    );

    // 2. Local Market Claim Box (`auction_id: None`) with a named artifact.
    let named_key = gd
        .named_items
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no named item")?;
    let claim_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("claim_iid")?;
    host.db_mut().upsert_item(
        claim_iid,
        ItemRecord {
            id: claim_iid.to_string(),
            kind: Some("artifact".to_owned()),
            named: Some(named_key.clone()),
            owner_id: Some(format!("claim:{p_str}")),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let r_claim = post_cmd(
        &mut host,
        Command::CollectClaimBox {
            auction_id: None,
            item_ids: Some(vec![claim_iid.to_string()]),
        },
    )?;
    assert!(
        matches!(r_claim, Reply::ActionAck { .. }),
        "claim: {r_claim:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "items", &named_key),
        "known"
    );

    // 3. Successful alchemy craft via `CraftAction { action: "craft" }`.
    let recipe_id = gd
        .items_recipes
        .recipes
        .iter()
        .find_map(|(_, k, _)| {
            sim_rules::crafting::alchemy::recipe_from_gd(&gd, k)
                .filter(|r| r.tier <= 1)
                .map(|_| k.to_owned())
        })
        .ok_or("no tier<=1 recipe")?;
    let parsed_recipe =
        sim_rules::crafting::alchemy::recipe_from_gd(&gd, &recipe_id).ok_or("parse recipe")?;
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.realm_index = 4;
        p.skills.get_or_insert_with(Default::default).insert(
            "dan_dao".to_owned(),
            sim_data::SkillEntryRecord { level: 9, xp: 0.0 },
        );
        let mut recs = p
            .extras
            .get("known_recipes")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        recs.push(Value::String(recipe_id.clone()));
        p.extras
            .insert("known_recipes".to_owned(), Value::Array(recs));
    }
    let _ = host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        50_000.0,
        &sim_state::MoneyCause::Mine,
    );
    for ing in &parsed_recipe.ingredients {
        match ing {
            sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                herb_id: h_tpl,
                min_age,
                qty: need_q,
            } => {
                let ii = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("ing_iid")?;
                host.db_mut().upsert_item(
                    ii,
                    ItemRecord {
                        id: ii.to_string(),
                        template_id: Some(h_tpl.clone()),
                        kind: Some("herb".to_owned()),
                        owner_id: Some(p_str.clone()),
                        age: Some(min_age.max(100.0)),
                        qty: Some(f64::from((*need_q).max(1)) * 2.0),
                        value: Some(500.0),
                        ..ItemRecord::default()
                    },
                );
            }
            sim_rules::crafting::alchemy::RecipeIngredient::ElementValue { element, value } => {
                let h_tpl = gd
                    .items_herbs
                    .herbs
                    .iter()
                    .find(|(_, _, h)| {
                        h.element == *element || h.elements.iter().any(|e| e == element)
                    })
                    .map(|(_, k, _)| k.to_owned())
                    .unwrap_or_else(|| herb_id.clone());
                let ii = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("ing_iid")?;
                host.db_mut().upsert_item(
                    ii,
                    ItemRecord {
                        id: ii.to_string(),
                        template_id: Some(h_tpl),
                        kind: Some("herb".to_owned()),
                        owner_id: Some(p_str.clone()),
                        age: Some(200.0),
                        qty: Some(4.0),
                        value: Some(value.max(200.0)),
                        ..ItemRecord::default()
                    },
                );
            }
        }
    }
    let mut crafted_ok = false;
    for _ in 0..8 {
        host.session_mut().season_time_used = 0.0;
        if let Some(p) = host.db_mut().people.get_mut(p_id) {
            p.season_time_used = Some(0.0);
        }
        let r_craft = post_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: recipe_id.clone(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        )?;
        assert!(
            matches!(r_craft, Reply::ActionAck { .. }),
            "craft: {r_craft:?}"
        );
        if matches!(
            r_craft,
            Reply::ActionAck {
                craft_outcome: Some(ref co),
                ..
            } if co.succeeded
        ) {
            crafted_ok = true;
            break;
        }
    }
    assert!(crafted_ok, "expected at least one successful alchemy craft");
    assert_eq!(
        codex_book_entry_level(host.session(), "recipes", &recipe_id),
        "known"
    );

    // 4. `InteractNpc { verb: "greet" }` on a co-located fixed-cast NPC.
    let cast_key = gd
        .world_history
        .people
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no cast")?;
    let p_loc = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.location_id.clone());
    let cast_pid = PersonId::from_u32(host.db_mut().alloc_id("people")).ok_or("cast_pid")?;
    host.db_mut().upsert_person(
        cast_pid,
        PersonRecord {
            id: cast_pid.to_string(),
            name: "Trần Đạo Hữu".to_owned(),
            alive: true,
            location_id: p_loc,
            cast_key: Some(cast_key.clone()),
            ..PersonRecord::default()
        },
    );
    let r_greet = post_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: cast_pid.to_string(),
            verb: "greet".to_owned(),
            note: None,
        },
    )?;
    assert!(
        matches!(r_greet, Reply::ActionAck { .. }),
        "greet: {r_greet:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "cast", &cast_key),
        "seen"
    );

    // 5. `RefiningOp { op: "learn_pattern" }` on a talisman pattern scroll.
    let pat_id = gd
        .crafting_talismans
        .talismans
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no talisman pattern")?;
    let scroll_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("scroll_iid")?;
    let mut scroll_extras = sim_core::OrdMap::new();
    scroll_extras.insert("pattern_id".to_owned(), Value::String(pat_id.clone()));
    host.db_mut().upsert_item(
        scroll_iid,
        ItemRecord {
            id: scroll_iid.to_string(),
            kind: Some("talisman_pattern".to_owned()),
            template_id: Some(pat_id.clone()),
            owner_id: Some(p_str.clone()),
            qty: Some(1.0),
            extras: scroll_extras,
            ..ItemRecord::default()
        },
    );
    let r_pat = post_cmd(
        &mut host,
        Command::TalismanOp {
            op: "learn_talisman_pattern".to_owned(),
            pattern_id: None,
            item_id: Some(scroll_iid.to_string()),
            slot_index: None,
            flag: None,
        },
    )?;
    assert!(
        matches!(r_pat, Reply::ActionAck { .. }),
        "learn_pattern: {r_pat:?}"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "recipes", &pat_id),
        "known"
    );

    assert_eq!(
        host.session().k_new_this_life,
        k0 + 4,
        "4 newly known entries (herb, named item, alchemy recipe, talisman pattern); seen cast must not increment"
    );

    // Carryover across `NewGame`.
    assert!(matches!(
        post_cmd(&mut host, new_game_cmd(8731, "standard", "continue"))?,
        Reply::WorldSummary(_)
    ));
    assert_eq!(
        codex_book_entry_level(host.session(), "herbs", &herb_id),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "items", &named_key),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "recipes", &recipe_id),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "recipes", &pat_id),
        "known"
    );
    assert_eq!(
        codex_book_entry_level(host.session(), "cast", &cast_key),
        "seen"
    );
    Ok(())
}

#[test]
fn t087_rc_w4r6_08_seen_secrets_mask_authored_name_and_lore() -> Res {
    let gd = shared_gd()?;
    let db = fated_db("thien_dinh");
    let (ts_key, ts_def) = gd
        .world_history
        .tile_secrets
        .iter()
        .find(|(_, _, d)| !d.name.is_empty() && !d.lore.is_empty())
        .map(|(_, k, d)| (k.to_owned(), d))
        .ok_or("no tile_secret")?;
    let (hs_key, hs_def) = gd
        .world_history
        .hidden_slots
        .iter()
        .find(|(_, _, d)| !d.name.is_empty() && !d.lore.is_empty())
        .map(|(_, k, d)| (k.to_owned(), d))
        .ok_or("no hidden_slot")?;

    // Clue-only ("seen"): must show generic rumor copy, NEVER authored name or lore.
    let mut s = fated_session("continue");
    s.knowledge.insert(
        "clues".to_owned(),
        json!([{"slot": ts_key}, {"slot": hs_key}]),
    );
    let view_seen = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
    let ts_row = view_seen
        .entries
        .iter()
        .find(|e| e.entry_id == format!("secret:{ts_key}"))
        .ok_or("missing tile_secret row")?;
    assert_eq!(ts_row.state, "seen");
    assert_ne!(ts_row.title, "???");
    assert!(!ts_row.title.contains(&ts_def.name));
    assert!(!ts_row.summary.contains(&ts_def.lore));

    let hs_row = view_seen
        .entries
        .iter()
        .find(|e| e.entry_id == format!("hidden_slot:{hs_key}"))
        .ok_or("missing hidden_slot row")?;
    assert_eq!(hs_row.state, "seen");
    assert_ne!(hs_row.title, "???");
    assert!(!hs_row.title.contains(&hs_def.name));
    assert!(!hs_row.summary.contains(&hs_def.lore));

    // Promote to "known": authored name and lore appear verbatim.
    assert!(record_codex_discovery(
        &mut s, &db, "secrets", &ts_key, "known"
    ));
    assert!(record_codex_discovery(
        &mut s, &db, "secrets", &hs_key, "known"
    ));
    let view_known = build_codex_state_with_locale(&s, &db, Some(&gd), "en");
    let ts_k = view_known
        .entries
        .iter()
        .find(|e| e.entry_id == format!("secret:{ts_key}"))
        .ok_or("missing known tile_secret")?;
    assert_eq!(ts_k.state, "known");
    assert_eq!(ts_k.title, ts_def.name);
    assert_eq!(ts_k.summary, ts_def.lore);
    let hs_k = view_known
        .entries
        .iter()
        .find(|e| e.entry_id == format!("hidden_slot:{hs_key}"))
        .ok_or("missing known hidden_slot")?;
    assert_eq!(hs_k.state, "known");
    assert_eq!(hs_k.title, hs_def.name);
    assert_eq!(hs_k.summary, hs_def.lore);
    Ok(())
}
