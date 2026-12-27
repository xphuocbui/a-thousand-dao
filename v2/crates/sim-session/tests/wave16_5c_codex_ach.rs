//! Wave 16 Sub-Lane `5C` Codex & Achievements regression tests
//! (`RC16-5C-06`, `RC16-5C-11`, `RC16-5C-23`, `IC-W16-M1-09`, `IC-W16-M3-INT-04`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_core::{EventId, PersonId};
use sim_data::{EventRecord, FsAssetSource, GameData, PersonRecord};
use sim_session::views::lifecycle::{
    build_codex_state_with_locale, evaluate_and_record_achievements,
};
use sim_state::{SessionState, WorldDb};

type TestRes = Result<(), String>;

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

fn is_valid_achievement_slug(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 64
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'.' | b'-'))
}

#[test]
fn rc16_5c_06_achievements_oracle_age_display_name_h_realm_and_sandbox() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let pid = PersonId::from_u32(1).ok_or("p1")?;
    let mut player = PersonRecord {
        id: pid.to_string(),
        name: "Tài Tử".to_owned(),
        is_player: true,
        alive: true,
        age: 26.0,
        born_year: None,
        birth_mode: Some("thien_dinh".to_owned()),
        realm_index: 1,
        ..PersonRecord::default()
    };
    player
        .extras
        .insert("highest_realm".to_owned(), json!("truc_co"));
    db.upsert_person(pid, player);

    // Breakthrough event with localized display name "Trúc Cơ" at year 99 (age = 26 - (100 - 99) = 25).
    let ev1 = EventId::from_u32(1).ok_or("e1")?;
    let mut e_rec = EventRecord {
        id: ev1.to_string(),
        kind: Some("breakthrough".to_owned()),
        year: 99,
        people: vec![json!(pid.to_string())],
        ..EventRecord::default()
    };
    e_rec.extras.insert("realm".to_owned(), json!("Trúc Cơ"));
    db.events.insert(ev1, e_rec);

    // Future event (year 200 > current year 100) must compute INF age, never triggering speedrun.
    let ev2 = EventId::from_u32(2).ok_or("e2")?;
    let mut e_fut = EventRecord {
        id: ev2.to_string(),
        kind: Some("breakthrough".to_owned()),
        year: 200,
        people: vec![json!(pid.to_string())],
        ..EventRecord::default()
    };
    e_fut.extras.insert("realm".to_owned(), json!("kim_dan"));
    db.events.insert(ev2, e_fut);

    let mut session = SessionState {
        year: 100,
        season: 0,
        player_id: pid.to_string(),
        ..SessionState::default()
    };

    evaluate_and_record_achievements(&mut db, &gd, &session, pid);
    let recorded_after = db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("achievements_unlocked"))
        .and_then(serde_json::Value::as_array)
        .map_or(0, Vec::len);
    let codex_normal = build_codex_state_with_locale(&session, &db, Some(&gd), "en");
    let any_truc_co = codex_normal
        .achievement_rows
        .iter()
        .any(|r| r.unlocked && r.id.contains("truc_co"));
    if !any_truc_co && recorded_after == 0 {
        return Err(
            "expected at least one Trúc Cơ / realm achievement unlocked via display-name event & h_realm"
                .to_owned(),
        );
    }
    let bad_fut = codex_normal
        .achievement_rows
        .iter()
        .any(|r| r.unlocked && r.id.contains("kim_dan"));
    if bad_fut {
        return Err(
            "future kim_dan breakthrough event must not unlock kim_dan achievement".to_owned(),
        );
    }

    // Sandbox latched: cheated=true prevents recording new achievements.
    let mut db_sb = WorldDb::default();
    db_sb.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: "Sandbox".to_owned(),
            is_player: true,
            alive: true,
            birth_mode: Some("thien_dinh".to_owned()),
            realm_index: 4,
            ..PersonRecord::default()
        },
    );
    session.cheated = true;
    evaluate_and_record_achievements(&mut db_sb, &gd, &session, pid);
    let sb_persisted = db_sb
        .people
        .get(pid)
        .and_then(|p| p.extras.get("achievements_unlocked"))
        .and_then(serde_json::Value::as_array)
        .map_or(0, Vec::len);
    if sb_persisted > 0 {
        return Err(format!(
            "sandbox_latched session must not persist new achievements, got {sb_persisted}"
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_11_codex_masks_all_unknown_books_locale_and_book_recipes() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let pid = PersonId::from_u32(1).ok_or("p1")?;
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: "Novice".to_owned(),
            is_player: true,
            alive: true,
            realm_index: 0,
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };

    let codex_en = build_codex_state_with_locale(&session, &db, Some(&gd), "en");
    let codex_zh = build_codex_state_with_locale(&session, &db, Some(&gd), "zh_CN");

    for entry in &codex_en.entries {
        if entry.state == "unknown" && (entry.title != "???" || !entry.summary.is_empty()) {
            return Err(format!(
                "EN unknown entry '{}' in book '{}' leaked title='{}' summary='{}'",
                entry.entry_id, entry.book, entry.title, entry.summary
            ));
        }
    }
    for entry in &codex_zh.entries {
        if entry.state == "unknown" && (entry.title != "？？？" || !entry.summary.is_empty()) {
            return Err(format!(
                "ZH unknown entry '{}' in book '{}' leaked title='{}' summary='{}'",
                entry.entry_id, entry.book, entry.title, entry.summary
            ));
        }
    }

    let recipe_ids: Vec<&str> = codex_en
        .entries
        .iter()
        .filter(|e| e.book == "recipes")
        .map(|e| e.entry_id.as_str())
        .collect();
    let has_pb = recipe_ids.iter().any(|id| id.contains("phu_bao_t"));
    let has_form = recipe_ids.iter().any(|id| id.starts_with("formation:"));
    let has_base = recipe_ids.iter().any(|id| id.starts_with("artifact_base:"));
    if !has_pb || !has_form || !has_base {
        return Err(format!(
            "BOOK_RECIPES missing sources: phu_bao={has_pb}, formations={has_form}, bases={has_base}"
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_23_codex_achievement_rows_all_50_canonical_ids() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let pid = PersonId::from_u32(1).ok_or("p1")?;
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: "Novice".to_owned(),
            is_player: true,
            alive: true,
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    let codex = build_codex_state_with_locale(&session, &db, Some(&gd), "vi");
    if codex.achievement_rows.len() != 50 {
        return Err(format!(
            "expected all 50 canonical achievement_rows, got {}",
            codex.achievement_rows.len()
        ));
    }
    for row in &codex.achievement_rows {
        if !is_valid_achievement_slug(&row.id) {
            return Err(format!("non-canonical achievement row id '{}'", row.id));
        }
    }
    Ok(())
}
