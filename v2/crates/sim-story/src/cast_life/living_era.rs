//! Living-era chronicle beats (`S8_living_era`): Dao Congress, Apex Cultivator,
//! Spirit Vein Surge, and Frontier Omen (mirrors `world_ticker.gd:1816-2020`).

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId, SectId, fnv1a_32_str};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::{NewsEntry, TickCtx};

/// First calendar year eligible for living-era chronicle entries (v1 `world_ticker.gd:19`).
pub const LIVING_ERA_START_YEAR: i32 = 1350;
/// Minimum years between living-era chronicle beats (v1 `world_ticker.gd:20`).
pub const LIVING_ERA_MIN_GAP: i32 = 25;
/// Maximum years between living-era chronicle beats (v1 `world_ticker.gd:21`).
pub const LIVING_ERA_MAX_GAP: i32 = 35;
/// World extras key persisting already-fired living-era years.
pub const LIVING_ERA_STATE_KEY: &str = "w_living_eras";

/// Result summary for `S8_living_era`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct LivingEraResult {
    /// Emitted chronicle event ID, if one fired this Spring.
    pub event_id: Option<EventId>,
    /// Event kind slug (`era_dao_congress`, `era_apex_cultivator`, `era_spirit_vein_surge`, `era_frontier_omen`).
    pub kind: Option<String>,
}

/// Deterministic post-1349 living-era index for `year` (first in 1355..=1365, then every 25..=35y).
#[must_use]
pub fn living_era_index_for_year(seed: u64, year: i32) -> i32 {
    if year < LIVING_ERA_START_YEAR {
        return -1;
    }
    let span = (LIVING_ERA_MAX_GAP - LIVING_ERA_MIN_GAP + 1) as u32;
    let mut cur_y =
        LIVING_ERA_START_YEAR + 5 + (fnv1a_32_str(&format!("{seed}:era_gap:0")) % span) as i32;
    let mut idx = 0i32;
    while cur_y < year {
        idx += 1;
        cur_y +=
            LIVING_ERA_MIN_GAP + (fnv1a_32_str(&format!("{seed}:era_gap:{idx}")) % span) as i32;
    }
    if cur_y == year { idx } else { -1 }
}

/// Executes `S8_living_era` on Spring ticks (`season == 0`), cycling cleanly through:
/// 0. Dao Congress (`era_dao_congress`)
/// 1. Apex Cultivator (`era_apex_cultivator`)
/// 2. Spirit Vein Surge (`era_spirit_vein_surge`)
/// 3. Frontier Omen (`era_frontier_omen`)
pub fn tick_s8_living_era(db: &mut WorldDb, ctx: &mut TickCtx) -> LivingEraResult {
    let mut res = LivingEraResult::default();
    if ctx.season != 0 || ctx.year < LIVING_ERA_START_YEAR {
        return res;
    }
    let era_idx = living_era_index_for_year(ctx.seed, ctx.year);
    if era_idx < 0 {
        return res;
    }

    let mut fired = read_fired(db);
    let yr_key = ctx.year.to_string();
    if fired.contains_key(&yr_key) {
        return res;
    }

    let offset = fnv1a_32_str(&format!("{}:era_offset", ctx.seed)) % 4;
    let start_kind = (offset as i32 + era_idx).rem_euclid(4);
    let mut chosen: Option<EraPayload> = None;
    for attempt in 0..4 {
        let kind_i = (start_kind + attempt) % 4;
        chosen = match kind_i {
            0 => build_dao_congress(db, ctx.year),
            1 => build_apex_cultivator(db, ctx.year),
            2 => build_spirit_vein_surge(db, ctx.year, ctx.seed, era_idx),
            _ => build_frontier_omen(db, ctx.year, ctx.seed, era_idx),
        };
        if chosen.is_some() {
            break;
        }
    }
    let Some(payload) = chosen else {
        return res;
    };

    let raw_eid = db.alloc_id("events");
    if let Some(eid) = EventId::from_u32(raw_eid) {
        let mut text_params = OrdMap::new();
        text_params.insert("vi".to_owned(), Value::String(payload.text_vi.clone()));
        text_params.insert("en".to_owned(), Value::String(payload.text.clone()));
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: Some(payload.ev_type.to_owned()),
                kind: Some(payload.ev_type.to_owned()),
                text: payload.text.clone(),
                text_key: Some(payload.text_key.to_owned()),
                text_params: Some(text_params),
                news: Some(true),
                people: payload
                    .people
                    .iter()
                    .map(|s| Value::String(s.clone()))
                    .collect(),
                places: payload
                    .places
                    .iter()
                    .map(|s| Value::String(s.clone()))
                    .collect(),
                data: Some(json!({
                    "news": true,
                    "newsworthy": true,
                    "era_index": era_idx,
                    "text_key": payload.text_key,
                })),
                ..EventRecord::default()
            },
        );
        res.event_id = Some(eid);
        res.kind = Some(payload.ev_type.to_owned());
        if let Some(first_ent) = payload.people.first()
            && let Ok(pid) = first_ent.parse::<PersonId>()
            && let Some(p) = db.people.get_mut(pid)
            && p.memories.len() < 18
        {
            p.memories.push(json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": payload.ev_type,
            }));
        }
        ctx.news.push(NewsEntry {
            category: "era".to_owned(),
            text_markup: payload.text.clone(),
            entity_ids: payload.people.clone(),
        });
    }

    fired.insert(yr_key, payload.ev_type.to_owned());
    write_fired(db, &fired);
    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    let mut hist = ledgers
        .get("eras")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let source_id = res.event_id.map_or_else(String::new, |eid| eid.to_string());
    let unique_era_id = format!("{}:{}:{era_idx}", payload.ev_type, ctx.year);
    hist.push(json!({
        "source_id": source_id,
        "event_id": source_id,
        "era_id": unique_era_id,
        "kind": payload.ev_type,
        "tier": "major",
        "title": payload.text,
        "text": payload.text,
        "text_vi": payload.text_vi,
        "year": ctx.year,
        "start_year": ctx.year,
        "end_year": ctx.year,
        "era_index": era_idx,
        "people": payload.people,
        "places": payload.places,
    }));
    ledgers.insert("eras".to_owned(), Value::Array(hist));
    res
}

struct EraPayload {
    ev_type: &'static str,
    text_key: &'static str,
    text: String,
    text_vi: String,
    people: Vec<String>,
    places: Vec<String>,
}

fn build_dao_congress(db: &WorldDb, year: i32) -> Option<EraPayload> {
    let mut scores = OrdMap::<SectId, i64>::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        let Some(sid) = p.parsed_sect_id() else {
            continue;
        };
        let bonus = if p.realm_index >= 3 {
            40
        } else if p.realm_index >= 2 {
            15
        } else {
            0
        };
        let prev = scores.get(&sid).copied().unwrap_or(0);
        scores.insert(sid, prev + 10 + bonus);
    }

    let mut best_great: Option<(i64, SectId, String, String)> = None;
    let mut best_any: Option<(i64, SectId, String, String)> = None;
    let mut sects: Vec<(SectId, &sim_data::SectRecord)> = db.sects.iter().collect();
    sects.sort_by(|a, b| a.0.cmp_lex(b.0));

    for (sid, s) in sects {
        if s.status.as_deref().unwrap_or("active") != "active" {
            continue;
        }
        let sc = scores.get(&sid).copied().unwrap_or(0);
        let hq = s.hq_place_id.clone().unwrap_or_default();
        if s.kind.as_deref() == Some("great") && best_great.as_ref().is_none_or(|b| sc > b.0) {
            best_great = Some((sc, sid, s.name.clone(), hq.clone()));
        }
        if best_any.as_ref().is_none_or(|b| sc > b.0) {
            best_any = Some((sc, sid, s.name.clone(), hq));
        }
    }
    let (_, sid, sname, hq) = best_great.or(best_any)?;
    let (text_vi, text) = sim_rules::text::ProseComposer::compose_living_era(
        &format!("dc:{sid}"),
        "era_dao_congress",
        &sname,
        year,
    );
    Some(EraPayload {
        ev_type: "era_dao_congress",
        text_key: "history.era_dao_congress",
        text,
        text_vi,
        people: Vec::new(),
        places: if hq.is_empty() { Vec::new() } else { vec![hq] },
    })
}

fn build_apex_cultivator(db: &WorldDb, year: i32) -> Option<EraPayload> {
    let mut best: Option<(i64, f64, PersonId, String, String)> = None;
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        let rank = p.realm_index * 100 + p.stage;
        let power = p.power.unwrap_or(0.0);
        let replace = match &best {
            None => true,
            Some(b) => {
                rank > b.0
                    || (rank == b.0 && power > b.1)
                    || (rank == b.0 && (power - b.1).abs() <= 1e-9 && pid.cmp_lex(b.2).is_lt())
            }
        };
        if replace {
            best = Some((
                rank,
                power,
                pid,
                p.name.clone(),
                p.location_id.clone().unwrap_or_default(),
            ));
        }
    }
    let (_, _, pid, pname, loc_id) = best?;
    let (text_vi, text) = sim_rules::text::ProseComposer::compose_living_era(
        &format!("ap:{pid}"),
        "era_apex_cultivator",
        &pname,
        year,
    );
    Some(EraPayload {
        ev_type: "era_apex_cultivator",
        text_key: "history.era_apex_cultivator",
        text,
        text_vi,
        people: vec![pid.to_string()],
        places: if loc_id.is_empty() {
            Vec::new()
        } else {
            vec![loc_id]
        },
    })
}

fn build_spirit_vein_surge(db: &WorldDb, year: i32, seed: u64, era_idx: i32) -> Option<EraPayload> {
    let mut places: Vec<_> = db
        .places
        .iter()
        .filter(|(_, pl)| !pl.hidden.unwrap_or(false))
        .collect();
    if places.is_empty() {
        return None;
    }
    places.sort_by(|a, b| a.1.id.cmp(&b.1.id));
    let idx = (fnv1a_32_str(&format!("{seed}:era_vein:{era_idx}")) as usize) % places.len();
    let (_, pl) = places[idx];
    let (text_vi, text) = sim_rules::text::ProseComposer::compose_living_era(
        &format!("vs:{}", pl.id),
        "era_spirit_vein_surge",
        &pl.name,
        year,
    );
    Some(EraPayload {
        ev_type: "era_spirit_vein_surge",
        text_key: "history.era_spirit_vein_surge",
        text,
        text_vi,
        people: Vec::new(),
        places: vec![pl.id.clone()],
    })
}

fn build_frontier_omen(db: &WorldDb, year: i32, seed: u64, era_idx: i32) -> Option<EraPayload> {
    let mut regions: Vec<_> = db.regions.iter().collect();
    if regions.is_empty() {
        return None;
    }
    regions.sort_by(|a, b| a.1.id.cmp(&b.1.id));
    let idx = (fnv1a_32_str(&format!("{seed}:era_omen:{era_idx}")) as usize) % regions.len();
    let (_, reg) = regions[idx];
    let mut reg_places: Vec<&str> = db
        .places
        .iter()
        .filter(|(_, pl)| {
            !pl.hidden.unwrap_or(false) && pl.region_id.as_deref() == Some(reg.id.as_str())
        })
        .map(|(_, pl)| pl.id.as_str())
        .collect();
    reg_places.sort();
    let chosen_place = if !reg_places.is_empty() {
        let p_idx =
            (fnv1a_32_str(&format!("{seed}:era_omen_pl:{era_idx}")) as usize) % reg_places.len();
        vec![reg_places[p_idx].to_owned()]
    } else {
        Vec::new()
    };
    let (text_vi, text) = sim_rules::text::ProseComposer::compose_living_era(
        &format!("fo:{}", reg.id),
        "era_frontier_omen",
        &reg.name,
        year,
    );
    Some(EraPayload {
        ev_type: "era_frontier_omen",
        text_key: "history.era_frontier_omen",
        text,
        text_vi,
        people: Vec::new(),
        places: chosen_place,
    })
}

fn read_fired(db: &WorldDb) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    let Some(map) = db.world.extras.get(&LIVING_ERA_STATE_KEY.to_owned()) else {
        return out;
    };
    let Some(obj) = map.get("fired").and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in obj {
        if let Some(s) = v.as_str() {
            out.insert(k.clone(), s.to_owned());
        }
    }
    out
}

fn write_fired(db: &mut WorldDb, fired: &OrdMap<String, String>) {
    let mut obj = serde_json::Map::new();
    for (k, v) in fired.iter() {
        obj.insert(k.clone(), Value::String(v.clone()));
    }
    let mut rec = OrdMap::new();
    rec.insert(
        "id".to_owned(),
        Value::String(LIVING_ERA_STATE_KEY.to_owned()),
    );
    rec.insert("fired".to_owned(), Value::Object(obj));
    db.world.extras.insert(LIVING_ERA_STATE_KEY.to_owned(), rec);
}
