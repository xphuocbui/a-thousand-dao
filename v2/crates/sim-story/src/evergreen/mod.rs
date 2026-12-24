//! Evergreen continental cycles and world tournaments (`S8_evergreen`).
//!
//! Runs four repeatable deterministic cycles forever with zero perturbation to `session.rng`:
//! 1. `secret_realm` (60-100y, start 1250)
//! 2. `beast_tide` (40-60y, start 1250)
//! 3. `grand_gathering` (25-40y, start 1250 — alternates Grand Auction & Great Sect Tournament)
//! 4. `prodigy_wave` (15-25y, start 1295 — promotes up to 2 young living cultivators `age <= 35`)

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};

/// Canonical `ActorClaims` owner tag matching `EvergreenWorldCycles.CLAIM_OWNER`.
pub const CLAIM_OWNER: &str = "evergreen";
/// World table extras key persisting evergreen cycle schedules and history.
pub const WORLD_STATE_KEY: &str = "w_evergreen_cycles";

/// Secret Realm cycle slug.
pub const CYCLE_SECRET_REALM: &str = "secret_realm";
/// Beast Tide / Demonic Incursion cycle slug.
pub const CYCLE_BEAST_TIDE: &str = "beast_tide";
/// Grand Gathering (Grand Auction / Great Sect Tournament) cycle slug.
pub const CYCLE_GRAND_GATHERING: &str = "grand_gathering";
/// Generational Prodigy Wave cycle slug.
pub const CYCLE_PRODIGY_WAVE: &str = "prodigy_wave";

/// Canonical maximum age for generational prodigy promotion.
pub const PRODIGY_MAX_AGE: f64 = 35.0;
/// Canonical maximum prodigies selected per wave.
pub const PRODIGY_MAX_COUNT: usize = 2;

/// Cycle schedule definition mirroring `EvergreenWorldCycles.CYCLE_SCHEDULE`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CycleSchedule {
    /// Cycle slug.
    pub id: &'static str,
    /// First year eligible.
    pub start_year: i32,
    /// Minimum initial offset in years.
    pub initial_min: i32,
    /// Maximum initial offset in years.
    pub initial_max: i32,
    /// Minimum gap between occurrences in years.
    pub min_gap: i32,
    /// Maximum gap between occurrences in years.
    pub max_gap: i32,
}

/// Canonical 4 evergreen cycle schedules.
pub const CYCLE_SCHEDULES: [CycleSchedule; 4] = [
    CycleSchedule {
        id: CYCLE_SECRET_REALM,
        start_year: 1250,
        initial_min: 10,
        initial_max: 50,
        min_gap: 60,
        max_gap: 100,
    },
    CycleSchedule {
        id: CYCLE_BEAST_TIDE,
        start_year: 1250,
        initial_min: 5,
        initial_max: 25,
        min_gap: 40,
        max_gap: 60,
    },
    CycleSchedule {
        id: CYCLE_GRAND_GATHERING,
        start_year: 1250,
        initial_min: 5,
        initial_max: 20,
        min_gap: 25,
        max_gap: 40,
    },
    CycleSchedule {
        id: CYCLE_PRODIGY_WAVE,
        start_year: 1295,
        initial_min: 1,
        initial_max: 11,
        min_gap: 15,
        max_gap: 25,
    },
];

/// Persistent summary state for evergreen cycles stored inside `w_evergreen_cycles`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct EvergreenState {
    /// Next scheduled trigger year per cycle ID.
    pub next_years: OrdMap<String, i32>,
    /// Occurrence count per cycle ID.
    pub counts: OrdMap<String, u32>,
    /// Last tournament champion person ID, if any.
    pub last_champion_id: String,
    /// Most recent prodigy wave IDs.
    pub active_prodigy_ids: Vec<String>,
    /// Expiration season for the active prodigy wave.
    pub prodigy_expires_season: i64,
}

/// Result summary for `S8_evergreen`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8EvergreenResult {
    /// Event IDs logged to `db.events`.
    pub event_ids: Vec<EventId>,
    /// Cycle IDs triggered on this tick.
    pub cycles_triggered: Vec<String>,
    /// Prodigy person IDs promoted during a `prodigy_wave`.
    pub promoted_prodigies: Vec<PersonId>,
}

/// Executes `S8_evergreen` using deterministic FNV-1a keyed local RNG streams
/// (never mutating `session.rng`).
pub fn tick_s8_evergreen(
    db: &mut WorldDb,
    _claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8EvergreenResult {
    let mut res = S8EvergreenResult::default();
    if ctx.season != 0 {
        return res;
    }

    let mut st = load_state(db);
    let mut dirty = false;

    for sched in CYCLE_SCHEDULES {
        if ctx.year < sched.start_year {
            continue;
        }
        let key = sched.id.to_owned();
        if !st.next_years.contains_key(&key) {
            let mut lrng = GodotPcg32::keyed(ctx.seed, &format!("evergreen_init:{}", sched.id));
            let next_y = sched.start_year + lrng.randi_range(sched.initial_min, sched.initial_max);
            st.next_years.insert(key.clone(), next_y);
            dirty = true;
        }
        let due_year = st.next_years.get(&key).copied().unwrap_or(i32::MAX);
        if ctx.year < due_year {
            continue;
        }

        let count = st.counts.get(&key).copied().unwrap_or(0);
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("evergreen:{}:{}:{}", sched.id, ctx.year, count),
        );
        let next_gap = lrng.randi_range(sched.min_gap, sched.max_gap);
        st.next_years.insert(key.clone(), ctx.year + next_gap);
        st.counts.insert(key.clone(), count + 1);
        dirty = true;

        let (ev_type, text, people_ids, place_ids) = match sched.id {
            CYCLE_SECRET_REALM => {
                const REALMS: [&str; 3] = ["Thiết Mã Cảnh", "Phù Tang Cảnh", "Đào Nguyên Cảnh"];
                let realm_name = REALMS[(count as usize) % REALMS.len()];
                (
                    "evergreen_secret_realm",
                    format!("secret_realm:{realm_name}:{}", ctx.year),
                    Vec::new(),
                    Vec::new(),
                )
            }
            CYCLE_BEAST_TIDE => (
                "evergreen_beast_tide",
                format!("beast_tide:{}", ctx.year),
                Vec::new(),
                Vec::new(),
            ),
            CYCLE_GRAND_GATHERING => {
                if count.is_multiple_of(2) {
                    let champ = pick_tournament_champion(db, &mut lrng);
                    if let Some(pid) = champ {
                        st.last_champion_id = pid.to_string();
                        (
                            "evergreen_sect_tournament",
                            format!("tournament_champion:{pid}:{}", ctx.year),
                            vec![pid],
                            Vec::new(),
                        )
                    } else {
                        (
                            "evergreen_grand_auction",
                            format!("grand_auction:{}", ctx.year),
                            Vec::new(),
                            Vec::new(),
                        )
                    }
                } else {
                    (
                        "evergreen_grand_auction",
                        format!("grand_auction:{}", ctx.year),
                        Vec::new(),
                        Vec::new(),
                    )
                }
            }
            CYCLE_PRODIGY_WAVE => {
                let prodigies = pick_prodigies(db, &mut lrng);
                st.active_prodigy_ids = prodigies.iter().map(ToString::to_string).collect();
                st.prodigy_expires_season = ctx.abs_season + 40;
                res.promoted_prodigies.extend(&prodigies);
                (
                    "evergreen_prodigy_wave",
                    format!("prodigy_wave:{}:{}", ctx.year, prodigies.len()),
                    prodigies,
                    Vec::new(),
                )
            }
            _ => continue,
        };

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let ppl_vals: Vec<Value> = people_ids
                .iter()
                .map(|p| Value::String(p.to_string()))
                .collect();
            let entity_ids: Vec<String> = people_ids.iter().map(ToString::to_string).collect();
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some(ev_type.to_owned()),
                    kind: Some(sched.id.to_owned()),
                    text: text.clone(),
                    news: Some(true),
                    people: ppl_vals,
                    places: place_ids,
                    data: Some(json!({
                        "cycle_id": sched.id,
                        "occurrence": count + 1,
                    })),
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "evergreen".to_owned(),
                text_markup: text,
                entity_ids,
            });
        }
        res.cycles_triggered.push(sched.id.to_owned());
    }

    if dirty {
        save_state(db, &st);
    }
    res
}

/// Reads the persisted [`EvergreenState`] from `db.world.extras`.
#[must_use]
pub fn load_state(db: &WorldDb) -> EvergreenState {
    let Some(map) = db.world.extras.get(&WORLD_STATE_KEY.to_owned()) else {
        return EvergreenState::default();
    };
    let Some(val) = map.get(&"state".to_owned()) else {
        return EvergreenState::default();
    };
    serde_json::from_value(val.clone()).unwrap_or_default()
}

fn save_state(db: &mut WorldDb, st: &EvergreenState) {
    let mut rec = OrdMap::new();
    rec.insert("id".to_owned(), Value::String(WORLD_STATE_KEY.to_owned()));
    if let Ok(val) = serde_json::to_value(st) {
        rec.insert("state".to_owned(), val);
    }
    db.world.extras.insert(WORLD_STATE_KEY.to_owned(), rec);
}

fn pick_tournament_champion(db: &WorldDb, lrng: &mut GodotPcg32) -> Option<PersonId> {
    let mut contenders: Vec<(i64, PersonId)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            (p.alive && !p.is_beast && !p.is_player).then_some((p.realm_index, pid))
        })
        .collect();
    if contenders.is_empty() {
        return None;
    }
    contenders.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    let top_n = contenders.len().min(8);
    let idx = lrng.rand_bounded(top_n as u32) as usize;
    Some(contenders[idx].1)
}

fn pick_prodigies(db: &WorldDb, lrng: &mut GodotPcg32) -> Vec<PersonId> {
    let mut pool: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_beast && !p.is_player && p.age <= PRODIGY_MAX_AGE)
        })
        .collect();
    pool.sort_by(|a, b| a.cmp_numeric(*b));
    let mut out = Vec::new();
    while !pool.is_empty() && out.len() < PRODIGY_MAX_COUNT {
        let idx = lrng.rand_bounded(pool.len() as u32) as usize;
        out.push(pool.remove(idx));
    }
    out
}
