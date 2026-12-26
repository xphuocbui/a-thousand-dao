//! Canonical world tick event emission for demographics (`"tick_death"`, `"tick_duel_kill"`,
//! `"tick_breakthrough"`, `IC-W15-M2-05`).

use serde_json::json;
use sim_core::PersonId;
use sim_state::WorldDb;

use crate::bilingual::{BilingualEvent, log_bilingual};

fn realm_label_en(realm_index: i64) -> &'static str {
    match realm_index {
        0 => "Qi Refining",
        1 => "Foundation Building",
        2 => "Core Formation",
        3 => "Nascent Soul",
        _ => "Soul Formation",
    }
}

fn realm_label_vi(realm_index: i64) -> &'static str {
    match realm_index {
        0 => "Luyện Khí",
        1 => "Trúc Cơ",
        2 => "Kết Đan",
        3 => "Nguyên Anh",
        _ => "Hóa Thần",
    }
}

fn is_person_notable_for_news(db: &WorldDb, pid: PersonId) -> bool {
    db.people.get(pid).is_some_and(|p| {
        p.is_player
            || p.cast_key.as_deref().is_some_and(|k| !k.is_empty())
            || p.met_player == Some(true)
            || p.attitude
                .as_ref()
                .and_then(serde_json::Value::as_f64)
                .unwrap_or(0.0)
                .abs()
                > 1e-9
    })
}

/// Parameters for logging a canonical `"tick_death"` world event.
pub(crate) struct TickDeathLog<'a> {
    pub pid: PersonId,
    pub year: i32,
    pub season: u32,
    pub cause_key: &'a str,
    pub killer: Option<PersonId>,
    pub place: &'a str,
    pub realm_index: i64,
    pub was_leader: bool,
    pub was_player: bool,
}

/// Logs a canonical `"tick_death"` world event (`IC-W15-M2-05`) for `S10b` telemetry & ADR-0017.
pub(crate) fn log_tick_death(db: &mut WorldDb, log: &TickDeathLog<'_>) {
    let pid_s = log.pid.to_string();
    let killer_s = log.killer.map(|k| k.to_string()).unwrap_or_default();
    let mut people = vec![pid_s.clone()];
    if !killer_s.is_empty() {
        people.push(killer_s.clone());
    }
    let places = if log.place.is_empty() {
        Vec::new()
    } else {
        vec![log.place.to_owned()]
    };
    let news = log.was_player
        || log.was_leader
        || log.realm_index >= 2
        || is_person_notable_for_news(db, log.pid)
        || log
            .killer
            .is_some_and(|k| is_person_notable_for_news(db, k));
    let data = json!({
        "dead": pid_s,
        "victim_id": pid_s,
        "cause": log.cause_key,
        "killer": killer_s,
        "realm_index": log.realm_index,
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(log.year),
            season: i64::from(log.season),
            event_type: "tick_death".to_owned(),
            en: format!("{pid_s} passed away ({}).", log.cause_key),
            vi: format!("{pid_s} đã vẫn lạc ({}).", log.cause_key),
            people,
            places,
            data,
            news,
        },
    );
}

/// Logs a canonical `"tick_duel_kill"` world event (`IC-W15-M2-05`) for all lethal `S5_duels`.
pub(crate) fn log_tick_duel_kill(
    db: &mut WorldDb,
    winner: PersonId,
    loser: PersonId,
    year: i32,
    season: u32,
    place: &str,
    upset: bool,
) {
    let winner_s = winner.to_string();
    let loser_s = loser.to_string();
    let loser_realm = db.people.get(loser).map_or(0, |p| p.realm_index);
    let news = loser_realm >= 2
        || is_person_notable_for_news(db, winner)
        || is_person_notable_for_news(db, loser);
    let places = if place.is_empty() {
        Vec::new()
    } else {
        vec![place.to_owned()]
    };
    let data = json!({
        "winner": winner_s,
        "loser": loser_s,
        "victim_id": loser_s,
        "dead": loser_s,
        "lethal": true,
        "upset": upset,
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(year),
            season: i64::from(season),
            event_type: "tick_duel_kill".to_owned(),
            en: format!("{winner_s} slew {loser_s} in a duel."),
            vi: format!("{winner_s} giao đấu chém giết {loser_s}."),
            people: vec![winner_s, loser_s],
            places,
            data,
            news,
        },
    );
}

/// Logs a canonical `"tick_breakthrough"` world event (`IC-W15-M2-05`) for `final_r >= 2`.
pub(crate) fn log_tick_breakthrough(
    db: &mut WorldDb,
    pid: PersonId,
    year: i32,
    season: u32,
    final_r: usize,
    place: &str,
) {
    if final_r < 2 {
        return;
    }
    let pid_s = pid.to_string();
    let realm_index = final_r as i64;
    let news = final_r >= 3 || is_person_notable_for_news(db, pid);
    let places = if place.is_empty() {
        Vec::new()
    } else {
        vec![place.to_owned()]
    };
    let data = json!({
        "person_id": pid_s,
        "realm_index": realm_index,
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(year),
            season: i64::from(season),
            event_type: "tick_breakthrough".to_owned(),
            en: format!("{pid_s} broke through to {}.", realm_label_en(realm_index)),
            vi: format!("{pid_s} đột phá cảnh giới {}.", realm_label_vi(realm_index)),
            people: vec![pid_s],
            places,
            data,
            news,
        },
    );
}
