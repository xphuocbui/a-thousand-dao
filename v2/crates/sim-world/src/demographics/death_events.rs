//! Canonical world tick event emission for demographics, duels, and ties
//! (`"tick_death"`, `"tick_duel"`, `"tick_duel_kill"`, `"tick_breakthrough"`, `"tie_end"`,
//! `IC-W15-M2-05`, `IC-W16-M2-06`, `RC16-3B-P1-09`).
//!
//! Resolves real cultivator and place display names with localized EN/VI causes, bond labels,
//! and deterministic varied phrasing (zero raw `p\d+` IDs or raw internal slugs in player prose).

use serde_json::{Value, json};
use sim_core::{EventId, PersonId, fnv1a_32_str};
use sim_state::WorldDb;

use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::demographics::s2_people::fast_parse_place_id;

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

/// Resolves a cultivator's display name for prose (never leaking raw `p123` IDs).
pub(crate) fn person_display_name(db: &WorldDb, pid: PersonId, vi: bool) -> String {
    if let Some(name) = db
        .people
        .get(pid)
        .map(|p| p.name.trim())
        .filter(|s| !s.is_empty())
    {
        return name.to_owned();
    }
    if vi {
        "Một tu sĩ vô danh".to_owned()
    } else {
        "An unnamed cultivator".to_owned()
    }
}

fn place_display_name(db: &WorldDb, place_id: &str) -> String {
    fast_parse_place_id(place_id)
        .and_then(|pl| db.places.get(pl))
        .map(|pl| pl.name.trim())
        .filter(|s| !s.is_empty())
        .map_or_else(String::new, str::to_owned)
}

fn cause_phrases(cause_key: &str) -> (&'static str, &'static str) {
    match cause_key.trim().to_ascii_lowercase().as_str() {
        "old_age" => ("of old age", "vì thọ nguyên cạn kiệt"),
        "duel" | "arc_duel" | "coloc_duel" => ("in a duel", "trong trận tỉ thí"),
        "war" => ("in sect warfare", "giữa chiến trận tông môn"),
        "tribulation" => ("under heavenly tribulation", "dưới thiên kiếp"),
        "murder" | "slain" => ("at another's hand", "bởi họa sát thân"),
        "combat" => ("in battle", "giữa trận giao chiến"),
        "qi_deviation" => ("from qi deviation", "do tẩu hỏa nhập ma"),
        "illness" | "poison" => ("from affliction", "vì thương độc công tâm"),
        _ => ("from mortal wounds", "vì đạo thương bất trị"),
    }
}

fn tie_part_phrases(part: &str) -> (&'static str, &'static str) {
    match part.trim().to_ascii_lowercase().as_str() {
        "dao_lu" => ("Dao Companion bond", "duyên đạo lữ"),
        "su_do" => ("master-disciple bond", "duyên sư đồ"),
        "ket_nghia" => ("sworn-kin oath", "nghĩa kết kim lan"),
        "kin" => ("kinship bond", "tình thân huyết thống"),
        "companion" => ("companionship", "tình đồng hành"),
        "debt" => ("debt of gratitude", "ân tình sâu nặng"),
        _ => ("bond", "duyên phận"),
    }
}

fn tie_reason_phrases(reason: &str) -> (&'static str, &'static str) {
    match reason.trim().to_ascii_lowercase().as_str() {
        "betrayed" => ("in betrayal", "vì sự phản bội"),
        "partner_died" | "target_died" | "holder_died" => ("in bereavement", "vì sinh ly tử biệt"),
        "avenged" => ("in vengeance", "sau khi báo thù"),
        "slain" => ("by violent death", "vì họa sát thân"),
        "divorced" | "parted" => ("as their paths parted", "khi đôi bên phân đạo"),
        "repaid" => ("once the debt was settled", "khi ân tình đã trọn"),
        "evicted" | "faded" => ("as years drifted by", "theo năm tháng phai nhòa"),
        _ => ("with the turning of seasons", "theo dòng thế sự"),
    }
}

fn variant_pick(tag: &str, id_a: u32, id_b: u32, year: i64, season: i64, n: usize) -> usize {
    let h = fnv1a_32_str(&format!("{tag}:{id_a}:{id_b}:{year}:{season}"));
    (h as usize) % n.max(1)
}

fn is_person_notable_for_news(db: &WorldDb, pid: PersonId) -> bool {
    db.people.get(pid).is_some_and(|p| {
        p.is_player
            || p.cast_key.as_deref().is_some_and(|k| !k.is_empty())
            || p.met_player == Some(true)
            || p.attitude
                .as_ref()
                .and_then(Value::as_f64)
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

/// Logs a canonical `"tick_death"` world event (`IC-W15-M2-05`, `IC-W16-M2-06`).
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
        || log.realm_index >= 3
        || is_person_notable_for_news(db, log.pid)
        || log
            .killer
            .is_some_and(|k| is_person_notable_for_news(db, k));
    let name_en = person_display_name(db, log.pid, false);
    let name_vi = person_display_name(db, log.pid, true);
    let (c_en, c_vi) = cause_phrases(log.cause_key);
    let pl_name = place_display_name(db, log.place);
    let pick = variant_pick(
        "tdth",
        log.pid.as_u32(),
        log.killer.map_or(0, PersonId::as_u32),
        i64::from(log.year),
        i64::from(log.season),
        4,
    );
    let (en, vi) = if !pl_name.is_empty() {
        match pick {
            0 => (
                format!("{name_en} passed away {c_en} at {pl_name}."),
                format!("{name_vi} đã vẫn lạc {c_vi} tại {pl_name}."),
            ),
            1 => (
                format!("At {pl_name}, {name_en} reached the end of the Dao {c_en}."),
                format!("Tại {pl_name}, {name_vi} chấm dứt đạo đồ {c_vi}."),
            ),
            2 => (
                format!("Word from {pl_name} told that {name_en} fell {c_en}."),
                format!("Tin từ {pl_name} truyền về, {name_vi} đã ngã xuống {c_vi}."),
            ),
            _ => (
                format!("{name_en}'s lamp went out {c_en} in {pl_name}."),
                format!("Hồn đăng của {name_vi} tắt lịm {c_vi} nơi {pl_name}."),
            ),
        }
    } else {
        match pick {
            0 => (
                format!("{name_en} passed away {c_en}."),
                format!("{name_vi} đã vẫn lạc {c_vi}."),
            ),
            1 => (
                format!("{name_en} reached the end of the Dao {c_en}."),
                format!("{name_vi} chấm dứt đạo đồ {c_vi}."),
            ),
            2 => (
                format!("Tidings spread that {name_en} perished {c_en}."),
                format!("Tin truyền khắp nơi rằng {name_vi} đã quy thiên {c_vi}."),
            ),
            _ => (
                format!("{name_en}'s spirit lamp dimmed {c_en}."),
                format!("Hồn đăng của {name_vi} lụi tàn {c_vi}."),
            ),
        }
    };
    let data = json!({
        "dead": pid_s,
        "victim_id": pid_s,
        "cause": log.cause_key,
        "killer": killer_s,
        "realm_index": log.realm_index,
        "text_key": "history.tick_death",
        "prose": { "comp_id": format!("tick_death_v{pick}") },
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
            en,
            vi,
            people,
            places,
            data,
            news,
        },
    );
}

/// Parameters for logging a canonical `"tick_duel"` world event (`RC16-3B-P1-09`, `RC16-3B-P2-02`).
pub(crate) struct TickDuelLog<'a> {
    pub winner: PersonId,
    pub loser: PersonId,
    pub year: i32,
    pub season: u32,
    pub place: &'a str,
    pub upset: bool,
    pub lethal: bool,
}

/// Logs a canonical `"tick_duel"` world event (`RC16-3B-P1-09`, `RC16-3B-P2-02`) before lethality
/// and returns its allocated [`EventId`] for `cause_ref` linkage.
pub(crate) fn log_tick_duel(db: &mut WorldDb, log: &TickDuelLog<'_>) -> Option<EventId> {
    let (winner, loser, year, season, place, upset, lethal) = (
        log.winner, log.loser, log.year, log.season, log.place, log.upset, log.lethal,
    );
    let winner_s = winner.to_string();
    let loser_s = loser.to_string();
    let w_en = person_display_name(db, winner, false);
    let l_en = person_display_name(db, loser, false);
    let w_vi = person_display_name(db, winner, true);
    let l_vi = person_display_name(db, loser, true);
    let pick = variant_pick(
        "tduel",
        winner.as_u32(),
        loser.as_u32(),
        i64::from(year),
        i64::from(season),
        4,
    );
    let (en, vi) = if upset {
        match pick {
            0 => (
                format!("{w_en} overcame the stronger {l_en} in a stunning duel."),
                format!("{w_vi} vượt cấp đánh bại {l_vi} trong trận tỉ thí."),
            ),
            1 => (
                format!("{w_en} defied the odds and bested {l_en}."),
                format!("{w_vi} lấy yếu thắng mạnh, hạ gục {l_vi}."),
            ),
            2 => (
                format!("Against all expectations, {w_en} defeated {l_en}."),
                format!("Ngoài dự liệu mọi người, {w_vi} khuất phục {l_vi}."),
            ),
            _ => (
                format!("{w_en} turned the tables on {l_en} in single combat."),
                format!("{w_vi} lật ngược thế cờ, đánh thắng {l_vi}."),
            ),
        }
    } else {
        match pick {
            0 => (
                format!("{w_en} prevailed over {l_en} in a duel."),
                format!("{w_vi} thắng thế trước {l_vi} trong một trận giao đấu."),
            ),
            1 => (
                format!("{w_en} bested {l_en} after an exchange of arts."),
                format!("{w_vi} chiêu thức hơn bậc, đánh bại {l_vi}."),
            ),
            2 => (
                format!("{w_en} forced {l_en} to yield in combat."),
                format!("{w_vi} buộc {l_vi} nhận thua sau hồi giao phong."),
            ),
            _ => (
                format!("{w_en} carried the day against {l_en}."),
                format!("{w_vi} giành phần thắng khi tỷ thí cùng {l_vi}."),
            ),
        }
    };
    let places = if place.is_empty() {
        Vec::new()
    } else {
        vec![place.to_owned()]
    };
    let data = json!({
        "winner": winner_s,
        "loser": loser_s,
        "upset": upset,
        "lethal": lethal,
        "text_key": "history.tick_duel",
        "prose": { "comp_id": format!("tick_duel_v{pick}") },
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(year),
            season: i64::from(season),
            event_type: "tick_duel".to_owned(),
            en,
            vi,
            people: vec![winner_s, loser_s],
            places,
            data,
            news: false,
        },
    )
}

/// Logs a canonical `"tick_duel_kill"` world event (`IC-W15-M2-05`, `IC-W16-M2-06`).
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
    let news = loser_realm >= 3
        || is_person_notable_for_news(db, winner)
        || is_person_notable_for_news(db, loser);
    let w_en = person_display_name(db, winner, false);
    let l_en = person_display_name(db, loser, false);
    let w_vi = person_display_name(db, winner, true);
    let l_vi = person_display_name(db, loser, true);
    let pl_name = place_display_name(db, place);
    let pick = variant_pick(
        "tduelk",
        winner.as_u32(),
        loser.as_u32(),
        i64::from(year),
        i64::from(season),
        4,
    );
    let (en, vi) = if !pl_name.is_empty() {
        match pick {
            0 => (
                format!("{w_en} slew {l_en} in a mortal duel at {pl_name}."),
                format!("{w_vi} giao đấu chém giết {l_vi} tại {pl_name}."),
            ),
            1 => (
                format!("At {pl_name}, {w_en} struck down {l_en} in a duel to the death."),
                format!("Tại {pl_name}, {w_vi} kết liễu {l_vi} trong trận sinh tử."),
            ),
            2 => (
                format!("{l_en} fell beneath {w_en}'s hand during a clash at {pl_name}."),
                format!("{l_vi} bỏ mạng dưới tay {w_vi} khi giao tranh ở {pl_name}."),
            ),
            _ => (
                format!("A bitter duel at {pl_name} ended with {w_en} cutting down {l_en}."),
                format!("Trận huyết chiến ở {pl_name} khép lại khi {w_vi} trảm sát {l_vi}."),
            ),
        }
    } else {
        match pick {
            0 => (
                format!("{w_en} slew {l_en} in a mortal duel."),
                format!("{w_vi} giao đấu chém giết {l_vi}."),
            ),
            1 => (
                format!("{w_en} struck down {l_en} in a duel to the death."),
                format!("{w_vi} kết liễu {l_vi} trong trận sinh tử."),
            ),
            2 => (
                format!("{l_en} perished beneath {w_en}'s hand in combat."),
                format!("{l_vi} bỏ mạng dưới tay {w_vi} giữa trận giao phong."),
            ),
            _ => (
                format!("A fierce duel ended with {w_en} cutting down {l_en}."),
                format!("Trận tỉ thí khốc liệt khép lại khi {w_vi} trảm sát {l_vi}."),
            ),
        }
    };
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
        "text_key": "history.tick_duel_kill",
        "prose": { "comp_id": format!("tick_duel_kill_v{pick}") },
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
            en,
            vi,
            people: vec![winner_s, loser_s],
            places,
            data,
            news,
        },
    );
}

/// Logs a canonical `"tick_breakthrough"` world event (`IC-W15-M2-05`, `IC-W16-M2-06`) for `final_r >= 2`.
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
    let name_en = person_display_name(db, pid, false);
    let name_vi = person_display_name(db, pid, true);
    let r_en = realm_label_en(realm_index);
    let r_vi = realm_label_vi(realm_index);
    let pick = variant_pick(
        "tbt",
        pid.as_u32(),
        final_r as u32,
        i64::from(year),
        i64::from(season),
        4,
    );
    let (en, vi) = match pick {
        0 => (
            format!("{name_en} broke through to {r_en}."),
            format!("{name_vi} đột phá cảnh giới {r_vi}."),
        ),
        1 => (
            format!("{name_en} ascended into the {r_en} realm."),
            format!("{name_vi} bước chân vào hàng {r_vi}."),
        ),
        2 => (
            format!("Qi stirred across the region as {name_en} attained {r_en}."),
            format!("Linh khí hội tụ khi {name_vi} chứng đắc {r_vi}."),
        ),
        _ => (
            format!("{name_en} crossed the bottleneck and entered {r_en}."),
            format!("{name_vi} vượt qua bình cảnh, tấn thăng {r_vi}."),
        ),
    };
    let places = if place.is_empty() {
        Vec::new()
    } else {
        vec![place.to_owned()]
    };
    let data = json!({
        "person_id": pid_s,
        "realm_index": realm_index,
        "text_key": "history.tick_breakthrough",
        "prose": { "comp_id": format!("tick_bt_v{pick}") },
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
            en,
            vi,
            people: vec![pid_s],
            places,
            data,
            news,
        },
    );
}

/// Parameters for logging a localized `"tie_end"` event for pinned bonds (`RC16-3B-P1-09`).
pub(crate) struct TieEndLog<'a> {
    pub a: PersonId,
    pub b: PersonId,
    pub part: &'a str,
    pub reason: &'a str,
    pub year: i32,
    pub season: u32,
    pub news_tok: &'a str,
}

/// Logs a localized `"tie_end"` event for pinned bonds (`RC16-3B-P1-09`, `IC-W16-M2-06`).
pub(crate) fn log_pinned_tie_end(db: &mut WorldDb, log: &TieEndLog<'_>) {
    let (a, b, part, reason, year, season, news_tok) = (
        log.a,
        log.b,
        log.part,
        log.reason,
        log.year,
        log.season,
        log.news_tok,
    );
    let a_s = a.to_string();
    let b_s = b.to_string();
    let a_en = person_display_name(db, a, false);
    let b_en = person_display_name(db, b, false);
    let a_vi = person_display_name(db, a, true);
    let b_vi = person_display_name(db, b, true);
    let (p_en, p_vi) = tie_part_phrases(part);
    let (r_en, r_vi) = tie_reason_phrases(reason);
    let pick = variant_pick(
        "tend",
        a.as_u32(),
        b.as_u32(),
        i64::from(year),
        i64::from(season),
        4,
    );
    let (en, vi) = match pick {
        0 => (
            format!("The {p_en} between {a_en} and {b_en} ended {r_en}."),
            format!("{p_vi} giữa {a_vi} và {b_vi} khép lại {r_vi}."),
        ),
        1 => (
            format!("{a_en} and {b_en} saw their {p_en} severed {r_en}."),
            format!("{a_vi} cùng {b_vi} dứt đoạn {p_vi} {r_vi}."),
        ),
        2 => (
            format!("{a_en} and {b_en} parted from their {p_en} {r_en}."),
            format!("{a_vi} và {b_vi} chấm dứt {p_vi} {r_vi}."),
        ),
        _ => (
            format!("The {p_en} binding {a_en} and {b_en} came to an end {r_en}."),
            format!("Mối {p_vi} gắn kết {a_vi} với {b_vi} đã đoạn tuyệt {r_vi}."),
        ),
    };
    let mut data = json!({
        "has_pin": true,
        "tie_kind": part,
        "part": part,
        "reason": reason,
        "text_key": "history.tie_end",
        "prose": { "comp_id": format!("tie_end_v{pick}") },
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    if !news_tok.is_empty() {
        data.insert("news".to_owned(), Value::String(news_tok.to_owned()));
    }
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(year),
            season: i64::from(season),
            event_type: "tie_end".to_owned(),
            en,
            vi,
            people: vec![a_s, b_s],
            data,
            news: !news_tok.is_empty(),
            ..BilingualEvent::default()
        },
    );
}

/// Logs a localized `"tie_end"` event for debt repayment (`RC16-3B-P1-09`, `IC-W16-M2-06`).
pub(crate) fn log_debt_repaid(db: &mut WorldDb, debtor: PersonId, creditor: PersonId, season: i64) {
    let year = season / 4;
    let s = season.rem_euclid(4);
    let d_en = person_display_name(db, debtor, false);
    let c_en = person_display_name(db, creditor, false);
    let d_vi = person_display_name(db, debtor, true);
    let c_vi = person_display_name(db, creditor, true);
    let pick = variant_pick("trepay", debtor.as_u32(), creditor.as_u32(), year, s, 3);
    let (en, vi) = match pick {
        0 => (
            format!("{d_en} repaid a debt of gratitude to {c_en}."),
            format!("{d_vi} đã trả xong ân tình cho {c_vi}."),
        ),
        1 => (
            format!("{d_en} settled an old favor owed to {c_en}."),
            format!("{d_vi} hoàn trả ân nghĩa xưa cho {c_vi}."),
        ),
        _ => (
            format!("{d_en} fulfilled the obligation owed to {c_en}."),
            format!("{d_vi} đã báo đáp trọn vẹn ân tình với {c_vi}."),
        ),
    };
    let data = json!({
        "part": "debt",
        "reason": "repaid",
        "news": "debt_repaid",
        "text_key": "history.debt_repaid",
        "prose": { "comp_id": format!("debt_repaid_v{pick}") },
    })
    .as_object()
    .cloned()
    .unwrap_or_default();
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year,
            season: s,
            event_type: "tie_end".to_owned(),
            en,
            vi,
            people: vec![debtor.to_string(), creditor.to_string()],
            data,
            news: false,
            ..BilingualEvent::default()
        },
    );
}

/// Increments the killer's persistent `extras["kill_count"]` SSOT when a living non-beast person
/// slays another non-beast person (`T-006` / `RC-W2B-02`).
pub(super) fn record_killer_kill(
    db: &mut WorldDb,
    killer: Option<PersonId>,
    victim: PersonId,
    is_beast: bool,
) {
    if is_beast {
        return;
    }
    let Some(k) = killer.filter(|&k| k != victim) else {
        return;
    };
    if let Some(kp) = db.people.get_mut(k).filter(|p| p.alive && !p.is_beast) {
        let mem_kills = kp
            .memories
            .iter()
            .filter(|m| {
                let kind = m.get("kind").and_then(serde_json::Value::as_str);
                kind == Some("mercy_execute")
                    || (kind == Some("duel_win")
                        && m.get("lethal").and_then(serde_json::Value::as_bool) == Some(true))
            })
            .count() as f64;
        let cur = kp
            .extras
            .get("kill_count")
            .and_then(serde_json::Value::as_f64)
            .filter(|v| v.is_finite() && *v >= 0.0)
            .unwrap_or(0.0)
            .max(mem_kills);
        kp.extras.insert("kill_count".to_owned(), json!(cur + 1.0));
    }
}
