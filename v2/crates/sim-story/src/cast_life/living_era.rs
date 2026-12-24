//! Living-era chronicle beats (`S8_living_era`): Dao Congress, Apex Cultivator,
//! Spirit Vein Surge, and Frontier Omen.

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId, SectId, fnv1a_32_str};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::{NewsEntry, TickCtx};

/// First calendar year eligible for living-era chronicle entries.
pub const LIVING_ERA_START_YEAR: i32 = 1205;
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

/// Deterministic living-era index for `year` (`-1` when not an era beat year).
#[must_use]
pub fn living_era_index_for_year(seed: u64, year: i32) -> i32 {
    if year < LIVING_ERA_START_YEAR {
        return -1;
    }
    let span = 5 + (fnv1a_32_str(&format!("{seed}:era_span")) % 2) as i32;
    let delta = year - LIVING_ERA_START_YEAR;
    if delta % span == 0 { delta / span } else { -1 }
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
            text_markup: payload.text,
            entity_ids: payload.people,
        });
    }

    fired.insert(yr_key, payload.ev_type.to_owned());
    write_fired(db, &fired);
    res
}

struct EraPayload {
    ev_type: &'static str,
    text_key: &'static str,
    text: String,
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
    let text = match (fnv1a_32_str(&format!("dc:{year}:{sname}")) as usize) % 5 {
        0 => format!("{sname} convened envoys across the realm for the {year} Dao Congress."),
        1 => format!("{year} saw elders gather at {sname} to debate ancient scripture."),
        2 => format!("Under {sname}'s banner, a grand convocation opened in {year}."),
        3 => format!("Pilgrims converged on {sname} for the Dao assembly ({year})."),
        _ => format!("At {sname}, lanterns lined the peaks for the {year} Congress."),
    };
    Some(EraPayload {
        ev_type: "era_dao_congress",
        text_key: "history.era_dao_congress",
        text,
        people: vec![sid.to_string()],
        places: if hq.is_empty() { Vec::new() } else { vec![hq] },
    })
}

fn build_apex_cultivator(db: &WorldDb, year: i32) -> Option<EraPayload> {
    let mut best: Option<(i64, f64, PersonId, String)> = None;
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if p.is_beast || p.is_player {
            continue;
        }
        let power = p.power.unwrap_or(0.0);
        let replace = match &best {
            None => true,
            Some(b) => {
                p.realm_index > b.0
                    || (p.realm_index == b.0 && power > b.1)
                    || (p.realm_index == b.0
                        && (power - b.1).abs() <= 1e-9
                        && pid.cmp_numeric(b.2).is_lt())
            }
        };
        if replace {
            best = Some((p.realm_index, power, pid, p.name.clone()));
        }
    }
    let (_, _, pid, pname) = best?;
    let text = match (fnv1a_32_str(&format!("ap:{year}:{pname}")) as usize) % 5 {
        0 => format!("{pname} was hailed foremost among cultivators in {year}."),
        1 => format!("{year} chroniclers named {pname} peerless beneath heaven."),
        2 => format!("Across {year}, disciples recounted {pname}'s soaring renown."),
        3 => format!("Near and far, sects weighed {pname}'s rising strength ({year})."),
        _ => format!("Songs honoring {pname}'s unmatched Dao echoed through {year}."),
    };
    Some(EraPayload {
        ev_type: "era_apex_cultivator",
        text_key: "history.era_apex_cultivator",
        text,
        people: vec![pid.to_string()],
        places: Vec::new(),
    })
}

fn build_spirit_vein_surge(db: &WorldDb, year: i32, seed: u64, era_idx: i32) -> Option<EraPayload> {
    let places: Vec<_> = db.places.iter().collect();
    if places.is_empty() {
        return None;
    }
    let idx = (fnv1a_32_str(&format!("{seed}:vein_surge:{era_idx}")) as usize) % places.len();
    let (_, pl) = places[idx];
    let text = match (fnv1a_32_str(&format!("vs:{year}:{}", pl.name)) as usize) % 5 {
        0 => format!(
            "{} felt spiritual veins surge beneath its peaks in {year}.",
            pl.name
        ),
        1 => format!(
            "{} glowed with mist as fresh qi welled up ({year}).",
            pl.name
        ),
        2 => format!(
            "{} drew wandering alchemists after a vein surge ({year}).",
            pl.name
        ),
        3 => format!(
            "{} awakened deep meridians, calling seekers in {year}.",
            pl.name
        ),
        _ => format!("{year} brought swelling crystal springs near {}.", pl.name),
    };
    Some(EraPayload {
        ev_type: "era_spirit_vein_surge",
        text_key: "history.era_spirit_vein_surge",
        text,
        people: Vec::new(),
        places: vec![pl.id.clone()],
    })
}

fn build_frontier_omen(db: &WorldDb, year: i32, seed: u64, era_idx: i32) -> Option<EraPayload> {
    let regions: Vec<_> = db.regions.iter().collect();
    if regions.is_empty() {
        return None;
    }
    let idx = (fnv1a_32_str(&format!("{seed}:frontier_omen:{era_idx}")) as usize) % regions.len();
    let (_, reg) = regions[idx];
    let text = match (fnv1a_32_str(&format!("fo:{year}:{}", reg.name)) as usize) % 5 {
        0 => format!(
            "{} frontier skies burned with crimson clouds in {year}.",
            reg.name
        ),
        1 => format!(
            "{} star-readers traced strange omens overhead ({year}).",
            reg.name
        ),
        2 => format!(
            "{} border patrols reported eerie qi tides in {year}.",
            reg.name
        ),
        3 => format!(
            "{} ancient bells rang unbidden along the marches ({year}).",
            reg.name
        ),
        _ => format!(
            "{year} opened with shifting fortunes foretold for {}.",
            reg.name
        ),
    };
    Some(EraPayload {
        ev_type: "era_frontier_omen",
        text_key: "history.era_frontier_omen",
        text,
        people: Vec::new(),
        places: vec![reg.id.clone()],
    })
}

fn read_fired(db: &WorldDb) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    let Some(map) = db.world.extras.get(&LIVING_ERA_STATE_KEY.to_owned()) else {
        return out;
    };
    let Some(obj) = map.get(&"fired".to_owned()).and_then(Value::as_object) else {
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
