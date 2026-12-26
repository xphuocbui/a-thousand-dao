//! War chronicle logging, market reattachment, and relation attitude helpers for `sects::wars`.

use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, SectId, gmath};
use sim_data::EventRecord;
use sim_state::WorldDb;

use super::WarRecord;

pub(super) fn open_war_log(db: &mut WorldDb, war: &WarRecord, year: i32, season: u32) {
    let a_name = db
        .sects
        .get(war.attacker)
        .map_or_else(|| war.attacker.to_string(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(war.defender)
        .map_or_else(|| war.defender.to_string(), |s| s.name.clone());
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
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_declared".to_owned()),
                kind: Some("war_declared".to_owned()),
                text,
                news: Some(true),
                people: vec![
                    json!(war.attacker.to_string()),
                    json!(war.defender.to_string()),
                ],
                data: Some(json!({
                    "category": "war_declared",
                    "attacker": war.attacker.to_string(),
                    "defender": war.defender.to_string(),
                    "goal": goal,
                    "newsworthy": true,
                    "text_vi": text_vi,
                })),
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
    let v_name = db
        .sects
        .get(victor)
        .map_or_else(|| victor.to_string(), |s| s.name.clone());
    let l_name = db
        .sects
        .get(loser)
        .map_or_else(|| loser.to_string(), |s| s.name.clone());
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
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("war_ended".to_owned()),
                kind: Some("war_ended".to_owned()),
                text,
                news: Some(true),
                people: vec![json!(victor.to_string()), json!(loser.to_string())],
                data: Some(json!({
                    "category": "war_ended",
                    "victor": victor.to_string(),
                    "loser": loser.to_string(),
                    "newsworthy": true,
                    "text_vi": text_vi,
                })),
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
    let a_name = db
        .sects
        .get(attacker)
        .map_or_else(|| attacker.to_string(), |s| s.name.clone());
    let d_name = db
        .sects
        .get(defender)
        .map_or_else(|| defender.to_string(), |s| s.name.clone());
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
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some(ev_type.to_owned()),
                kind: Some(ev_type.to_owned()),
                text: en,
                news: Some(true),
                people: vec![json!(attacker.to_string()), json!(defender.to_string())],
                data: Some(json!({
                    "category": "sects",
                    "attacker": attacker.to_string(),
                    "defender": defender.to_string(),
                    "newsworthy": true,
                    "text_vi": vi,
                })),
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
