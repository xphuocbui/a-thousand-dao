//! War chronicle logging, market reattachment, and relation attitude helpers for `sects::wars`.

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, SectId, gmath};
use sim_data::EventRecord;
use sim_state::WorldDb;

use super::WarRecord;

fn sect_extras(sects: &[String]) -> OrdMap<String, Value> {
    let mut extras = OrdMap::new();
    extras.insert("sects".to_owned(), json!(sects));
    extras
}

pub(super) fn open_war_log(db: &mut WorldDb, war: &WarRecord, year: i32, season: u32) {
    let a_s = war.attacker.to_string();
    let d_s = war.defender.to_string();
    let a_name = db
        .sects
        .get(war.attacker)
        .map_or_else(|| a_s.clone(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(war.defender)
        .map_or_else(|| d_s.clone(), |s| s.name.clone());
    let goal = &war.goal;
    let pick = GodotPcg32::keyed_str(&format!("wdecl:{year}:{season}:{a_name}:{d_name}"))
        .rand_bounded(4) as usize;
    let (text, text_vi) = match pick {
        0 => (
            format!("{a_name} beat war drums against {d_name} ({goal})."),
            format!("{a_name} nổi trống khai chiến với {d_name} ({goal})."),
        ),
        1 => (
            format!("{a_name} crossed borders and declared war on {d_name}."),
            format!("{a_name} vượt biên giới, tuyên chiến cùng {d_name}."),
        ),
        2 => (
            format!("{a_name} recalled envoys and challenged {d_name} to open war."),
            format!("{a_name} triệu hồi sứ giả, phát động chiến tranh với {d_name}."),
        ),
        _ => (
            format!("{a_name} reopened old feuds and struck {d_name}."),
            format!("{a_name} khơi lại cựu oán, xuất binh đánh {d_name}."),
        ),
    };
    let sects = vec![a_s.clone(), d_s.clone()];
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_declared".to_owned()),
                kind: Some("war_declared".to_owned()),
                text_params: Some(crate::bilingual::text_params(&text, &text_vi)),
                text,
                news: Some(true),
                people: Vec::new(),
                data: Some(json!({
                    "category": "war_declared",
                    "attacker": a_s,
                    "defender": d_s,
                    "sects": sects,
                    "goal": goal,
                    "newsworthy": true,
                    "text_vi": text_vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

pub(super) fn log_war_ended(
    db: &mut WorldDb,
    victor: SectId,
    loser: SectId,
    year: i32,
    season: u32,
) {
    let v_s = victor.to_string();
    let l_s = loser.to_string();
    let v_name = db
        .sects
        .get(victor)
        .map_or_else(|| v_s.clone(), |s| s.name.clone());
    let l_name = db
        .sects
        .get(loser)
        .map_or_else(|| l_s.clone(), |s| s.name.clone());
    let pick = GodotPcg32::keyed_str(&format!("wend:{year}:{season}:{v_name}:{l_name}"))
        .rand_bounded(4) as usize;
    let (text, text_vi) = match pick {
        0 => (
            format!("{v_name} sealed peace in {year}; {l_name} ended the war."),
            format!("{v_name} ký hòa ước năm {year}; {l_name} đình chiến."),
        ),
        1 => (
            format!("{l_name} conceded peace terms to {v_name} as bells rang ({year})."),
            format!("{l_name} nhượng bộ điều khoản hòa bình với {v_name} năm {year}."),
        ),
        2 => (
            format!("{v_name} and {l_name} closed hostilities under a truce ({year})."),
            format!("{v_name} cùng {l_name} bãi binh lập minh ước đình chiến ({year})."),
        ),
        _ => (
            format!("{year} closed with {v_name} forcing peace upon {l_name}."),
            format!("Năm {year}, {v_name} buộc {l_name} chấp nhận nghị hòa."),
        ),
    };
    let sects = vec![v_s.clone(), l_s.clone()];
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_ended".to_owned()),
                kind: Some("war_ended".to_owned()),
                text_params: Some(crate::bilingual::text_params(&text, &text_vi)),
                text,
                news: Some(true),
                people: Vec::new(),
                data: Some(json!({
                    "category": "war_ended",
                    "victor": v_s,
                    "loser": l_s,
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": text_vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

/// Logs a neutral `"sect_truce"` event for weariness draw or brokered truces (`RC16-3B-P1-01`).
pub(super) fn log_war_truce(db: &mut WorldDb, a: SectId, b: SectId, year: i32, season: u32) {
    let a_s = a.to_string();
    let b_s = b.to_string();
    let a_name = db
        .sects
        .get(a)
        .map_or_else(|| a_s.clone(), |s| s.name.clone());
    let b_name = db
        .sects
        .get(b)
        .map_or_else(|| b_s.clone(), |s| s.name.clone());
    let pick = GodotPcg32::keyed_str(&format!("wtruce:{year}:{season}:{a_name}:{b_name}"))
        .rand_bounded(3) as usize;
    let (text, text_vi) = match pick {
        0 => (
            format!("{a_name} and {b_name} agreed to a mutual truce in {year}."),
            format!("{a_name} và {b_name} đồng ý đình chiến nghị hòa năm {year}."),
        ),
        1 => (
            format!("Exhausted by campaigning, {a_name} and {b_name} laid down arms ({year})."),
            format!("Mỏi mệt vì binh đao, {a_name} cùng {b_name} tạm thời bãi binh ({year})."),
        ),
        _ => (
            format!("Envoys of {a_name} and {b_name} sealed a white-peace truce ({year})."),
            format!("Sứ giả {a_name} và {b_name} ký kết minh ước đình chiến ({year})."),
        ),
    };
    let sects = vec![a_s.clone(), b_s.clone()];
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("sect_truce".to_owned()),
                kind: Some("sect_truce".to_owned()),
                text_params: Some(crate::bilingual::text_params(&text, &text_vi)),
                text,
                news: Some(true),
                people: Vec::new(),
                data: Some(json!({
                    "category": "sects",
                    "attacker": a_s,
                    "defender": b_s,
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": text_vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

pub(super) fn log_war_failed(
    db: &mut WorldDb,
    attacker: SectId,
    defender: SectId,
    rebellion_crushed: bool,
    year: i32,
    season: u32,
) {
    let a_s = attacker.to_string();
    let d_s = defender.to_string();
    let a_name = db
        .sects
        .get(attacker)
        .map_or_else(|| a_s.clone(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(defender)
        .map_or_else(|| d_s.clone(), |s| s.name.clone());
    let (ev_type, en, vi) = if rebellion_crushed {
        (
            "rebellion_crushed",
            format!("{d_name} crushed the rebellion of {a_name}."),
            format!("{d_name} dẹp yên cuộc nổi dậy của {a_name}."),
        )
    } else {
        (
            "sect_war_failed",
            format!("{a_name} failed in its campaign against {d_name}."),
            format!("{a_name} đánh {d_name} không thành."),
        )
    };
    let sects = vec![a_s.clone(), d_s.clone()];
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some(ev_type.to_owned()),
                kind: Some(ev_type.to_owned()),
                text_params: Some(crate::bilingual::text_params(&en, &vi)),
                text: en,
                news: Some(true),
                people: Vec::new(),
                data: Some(json!({
                    "category": "sects",
                    "attacker": a_s,
                    "defender": d_s,
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

/// Logs canonical `"sect_fallen"` carrying HQ ruin handoff metadata (`IC-W16-M2-05`, `IC-W16-M2-06`).
pub(super) fn log_sect_fallen(
    db: &mut WorldDb,
    defender: SectId,
    victor: SectId,
    def_name: &str,
    hq_place_id: &str,
    year: i32,
    season: u32,
) {
    let def_s = defender.to_string();
    let vic_s = victor.to_string();
    let sects = vec![def_s.clone(), vic_s.clone()];
    let en = format!("{def_name} has fallen.");
    let vi = format!("{def_name} diệt vong.");
    let places = if hq_place_id.is_empty() {
        Vec::new()
    } else {
        vec![Value::String(hq_place_id.to_owned())]
    };
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("sect_fallen".to_owned()),
                kind: Some("sect_fallen".to_owned()),
                text_params: Some(crate::bilingual::text_params(&en, &vi)),
                text: en,
                news: Some(true),
                people: Vec::new(),
                places,
                data: Some(json!({
                    "category": "sects",
                    "sect_id": def_s,
                    "conqueror_id": vic_s,
                    "conquered_by": vic_s,
                    "hq_place_id": hq_place_id,
                    "ruin_origin": "sect_fall",
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

/// Logs canonical `"war_mega_battle"` when seasonal war casualties cross the ruin-forming threshold
/// (`IC-W16-M2-05`, `IC-W16-M2-06`, `sect_politics.gd:2975`).
pub(super) fn log_war_mega_battle(
    db: &mut WorldDb,
    attacker: SectId,
    defender: SectId,
    place_id: &str,
    casualties: u64,
    year: i32,
    season: u32,
) {
    let a_s = attacker.to_string();
    let d_s = defender.to_string();
    let a_name = db
        .sects
        .get(attacker)
        .map_or_else(|| a_s.clone(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(defender)
        .map_or_else(|| d_s.clone(), |s| s.name.clone());
    let pl_name = crate::demographics::s2_people::fast_parse_place_id(place_id)
        .and_then(|pl| db.places.get(pl))
        .map(|pl| pl.name.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or("the borderlands")
        .to_owned();
    let en = format!(
        "A devastating battle between {a_name} and {d_name} scarred {pl_name} ({casualties} fallen)."
    );
    let vi = format!(
        "Đại chiến thảm khốc giữa {a_name} và {d_name} tàn phá {pl_name} ({casualties} tu sĩ vẫn lạc)."
    );
    let sects = vec![a_s.clone(), d_s.clone()];
    let places = if place_id.is_empty() {
        Vec::new()
    } else {
        vec![Value::String(place_id.to_owned())]
    };
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_mega_battle".to_owned()),
                kind: Some("war_mega_battle".to_owned()),
                text_params: Some(crate::bilingual::text_params(&en, &vi)),
                text: en,
                news: Some(true),
                people: Vec::new(),
                places,
                data: Some(json!({
                    "category": "sects",
                    "attacker": a_s,
                    "defender": d_s,
                    "place_id": place_id,
                    "casualties": casualties,
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

/// Logs canonical `"territory_change"` on war conquest (`RC16-3B-P1-01`, `R9X-03-13`,
/// matching `provinces/map_change.rs::transfer` & `IC-W16-M2-06`).
pub(super) fn log_territory_conquest(
    db: &mut WorldDb,
    target_name: &str,
    from_sid: &str,
    to_sid: &str,
    places: &[String],
    year: i32,
    season: u32,
) {
    let to_name = to_sid
        .parse::<SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .map_or_else(|| to_sid.to_owned(), |s| s.name.clone());
    let en = format!("{target_name} passed to {to_name} (conquest).");
    let vi = format!("{target_name} thuộc về {to_name} (chiến thắng).");
    let mut sects = vec![to_sid.to_owned()];
    if !from_sid.is_empty() {
        sects.push(from_sid.to_owned());
    }
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("territory_change".to_owned()),
                kind: Some("territory_change".to_owned()),
                text_params: Some(crate::bilingual::text_params(&en, &vi)),
                text: en,
                news: Some(true),
                people: Vec::new(),
                places: places.iter().cloned().map(Value::String).collect(),
                data: Some(json!({
                    "from": from_sid,
                    "to": to_sid,
                    "cause": crate::provinces::map_change::CAUSE_CONQUEST,
                    "text_key": "history.territory_change_conquest",
                    "sects": sects,
                    "newsworthy": true,
                    "text_vi": vi,
                })),
                extras: sect_extras(&sects),
                ..EventRecord::default()
            },
        );
    }
}

pub(super) fn reattach_single_region_market(
    db: &mut WorldDb,
    old_sid: &str,
    new_sid: &str,
    rid_s: &str,
) {
    let old_mk = format!("mk:{old_sid}");
    let Some(tmk) = pick_active_market_for(db, new_sid, old_sid) else {
        return;
    };
    if tmk == old_mk {
        return;
    }
    let removed = db
        .markets
        .get_mut(&old_mk)
        .is_some_and(|m| remove_region_from_market(m, rid_s));
    if removed && let Some(tm) = db.markets.get_mut(&tmk) {
        add_region_to_market(tm, rid_s);
    }
}

pub(crate) fn reattach_fallen_sect_markets(db: &mut WorldDb, fallen_sid: &str, victor_sid: &str) {
    let old_mk = format!("mk:{fallen_sid}");
    let Some(target_mk) = pick_active_market_for(db, victor_sid, fallen_sid) else {
        return;
    };
    if target_mk == old_mk {
        return;
    }
    let orphaned_regs: Vec<String> = if let Some(m) = db.markets.get_mut(&old_mk) {
        m.fields.insert("detached".to_owned(), Value::Bool(true));
        match m.fields.get_mut("regions") {
            Some(Value::Object(obj)) => {
                let keys: Vec<String> = obj.keys().cloned().collect();
                obj.clear();
                keys
            }
            Some(Value::Array(arr)) => {
                let keys: Vec<String> = arr
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect();
                arr.clear();
                keys
            }
            _ => Vec::new(),
        }
    } else {
        Vec::new()
    };
    if !orphaned_regs.is_empty()
        && let Some(tm) = db.markets.get_mut(&target_mk)
    {
        for rid in orphaned_regs {
            add_region_to_market(tm, &rid);
        }
    }
}

fn pick_active_market_for(db: &WorldDb, preferred_sid: &str, exclude_sid: &str) -> Option<String> {
    let pref_mk = format!("mk:{preferred_sid}");
    if preferred_sid != exclude_sid
        && db.markets.contains_key(&pref_mk)
        && preferred_sid
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        return Some(pref_mk);
    }
    for (mk, m) in db.markets.iter() {
        if !mk.starts_with("mk:") {
            continue;
        }
        let msid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        if msid.is_empty() || msid == exclude_sid {
            continue;
        }
        if msid
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"))
        {
            return Some(mk.clone());
        }
    }
    None
}

fn remove_region_from_market(m: &mut sim_data::MarketRecord, rid_s: &str) -> bool {
    match m.fields.get_mut("regions") {
        Some(Value::Object(obj)) => obj.remove(rid_s).is_some(),
        Some(Value::Array(arr)) => {
            let before = arr.len();
            arr.retain(|v| v.as_str() != Some(rid_s));
            arr.len() < before
        }
        _ => false,
    }
}

fn add_region_to_market(m: &mut sim_data::MarketRecord, rid_s: &str) {
    match m.fields.get_mut("regions") {
        Some(Value::Object(obj)) => {
            obj.entry(rid_s.to_owned()).or_insert_with(|| json!({}));
        }
        Some(Value::Array(arr)) => {
            if !arr.iter().any(|v| v.as_str() == Some(rid_s)) {
                arr.push(Value::String(rid_s.to_owned()));
            }
        }
        _ => {
            let mut obj = Map::new();
            obj.insert(rid_s.to_owned(), json!({}));
            m.fields.insert("regions".to_owned(), Value::Object(obj));
        }
    }
}

pub(super) fn shift_attitude(db: &mut WorldDb, a: SectId, b: SectId, delta: f64) {
    let bs = b.to_string();
    if let Some(sa) = db.sects.get_mut(a) {
        let mut att = match sa.attitude.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let cur = att.get(&bs).and_then(Value::as_f64).unwrap_or(0.0);
        let next = (cur + delta).clamp(-100.0, 100.0);
        att.insert(bs, Value::from(gmath::round(next)));
        sa.attitude = Some(Value::Object(att));
    }
}
