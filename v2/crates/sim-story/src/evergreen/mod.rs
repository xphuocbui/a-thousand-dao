//! Evergreen continental cycles and world tournaments (`S8_evergreen`).
//!
//! Runs four repeatable deterministic cycles forever with zero perturbation to `session.rng`,
//! honors God Mode `w_world_ledgers["forced_cycles"]`, and applies real world mutations
//! (opening tournaments, beast tide danger modifiers, secret realm qi surges, auction boosts,
//! prodigy promotions, and genuine VI & EN prose via `ProseComposer`).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::{EventFlagRecord, EventRecord};
use sim_rules::text::ProseComposer;
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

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
    /// Currently active world cycle windows (`secret_realm`, `beast_tide`, `grand_auction`, `sect_tournament`).
    #[serde(default)]
    pub active_cycles: Vec<Value>,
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
/// (never mutating `session.rng`), honoring God Mode `forced_cycles` on any season.
pub fn tick_s8_evergreen(
    db: &mut WorldDb,
    _claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8EvergreenResult {
    let mut res = S8EvergreenResult::default();
    let mut st = load_state(db);
    let mut dirty = expire_active_cycles(db, &mut st, ctx.abs_season);

    // 1. Always drain God Mode `w_world_ledgers["forced_cycles"]` immediately on any season!
    let forced = drain_forced_cycles(db);
    for (cycle_id, region_hint) in forced {
        let count = st.counts.get(&cycle_id).copied().unwrap_or(0);
        st.counts.insert(cycle_id.clone(), count + 1);
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("evergreen_forced:{cycle_id}:{}:{count}", ctx.abs_season),
        );
        trigger_cycle_effects(
            db,
            CycleSpec {
                cycle_id: &cycle_id,
                count,
                region_hint: &region_hint,
            },
            &mut st,
            &mut lrng,
            ctx,
            &mut res,
        );
        dirty = true;
    }

    // 2. Scheduled continental cycles fire on Spring ticks.
    if ctx.season == 0 {
        for sched in CYCLE_SCHEDULES {
            if ctx.year < sched.start_year {
                continue;
            }
            let key = sched.id.to_owned();
            if !st.next_years.contains_key(&key) {
                let mut lrng = GodotPcg32::keyed(ctx.seed, &format!("evergreen_init:{}", sched.id));
                let next_y =
                    sched.start_year + lrng.randi_range(sched.initial_min, sched.initial_max);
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
            trigger_cycle_effects(
                db,
                CycleSpec {
                    cycle_id: sched.id,
                    count,
                    region_hint: "",
                },
                &mut st,
                &mut lrng,
                ctx,
                &mut res,
            );
            dirty = true;
        }
    }

    if dirty {
        save_state(db, &st);
    }
    res
}

fn expire_active_cycles(db: &mut WorldDb, st: &mut EvergreenState, abs_season: i64) -> bool {
    let before = st.active_cycles.len();
    let mut tournament_still_open = false;
    let mut expired_list = Vec::new();
    st.active_cycles.retain(|c| {
        let exp = c
            .get("expires_season")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        let alive = exp < 0 || abs_season < exp;
        if alive {
            if c.get("kind").and_then(Value::as_str) == Some("sect_tournament") {
                tournament_still_open = true;
            }
        } else {
            expired_list.push(c.clone());
        }
        alive
    });
    // Revert temporary secret_realm density & beast_tide danger/crisis_pressure cleanly on expiry!
    for c in expired_list {
        match c.get("kind").and_then(Value::as_str).unwrap_or("") {
            CYCLE_SECRET_REALM => {
                if let Some(pl_str) = c.get("place_id").and_then(Value::as_str)
                    && let Some(pl_id) = sim_state::parse_prefixed_id("l", pl_str)
                    && let Some(pl) = db.places.get_mut(pl_id)
                {
                    let added = c
                        .get("density_added")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    if added > 0.0 {
                        pl.density = Some((pl.density.unwrap_or(1.0) - added).clamp(0.1, 10.0));
                    }
                    pl.extras.shift_remove("secret_realm_open");
                }
            }
            CYCLE_BEAST_TIDE => {
                let reg_id = c.get("region_id").and_then(Value::as_str).unwrap_or("");
                let bonus = c.get("danger_bonus").and_then(Value::as_f64).unwrap_or(1.0);
                for (_, pl) in db.places.iter_mut() {
                    if reg_id.is_empty() || pl.region_id.as_deref() == Some(reg_id) {
                        pl.danger = Some((pl.danger.unwrap_or(0.0) - bonus).max(0.0));
                    }
                }
                if !reg_id.is_empty() {
                    for (_, r) in db.regions.iter_mut() {
                        if r.id == reg_id {
                            r.extras.shift_remove("crisis_pressure");
                        }
                    }
                }
            }
            _ => {}
        }
    }
    if !tournament_still_open
        && let Some(ledgers) = db.world.w_world_ledgers.as_mut()
        && ledgers
            .get("open_tournament_expires")
            .and_then(Value::as_i64)
            .is_some_and(|exp| abs_season >= exp)
    {
        ledgers.insert("open_tournament".to_owned(), Value::Bool(false));
    }
    before != st.active_cycles.len()
}

fn drain_forced_cycles(db: &mut WorldDb) -> Vec<(String, String)> {
    let Some(ledgers) = db.world.w_world_ledgers.as_mut() else {
        return Vec::new();
    };
    let Some(arr) = ledgers.shift_remove("forced_cycles").and_then(|v| match v {
        Value::Array(a) => Some(a),
        _ => None,
    }) else {
        return Vec::new();
    };
    arr.into_iter()
        .filter_map(|v| {
            let cid = v.get("cycle_id").and_then(Value::as_str)?.to_owned();
            let reg = v
                .get("region_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            Some((cid, reg))
        })
        .collect()
}

struct CycleSpec<'a> {
    cycle_id: &'a str,
    count: u32,
    region_hint: &'a str,
}

fn trigger_cycle_effects(
    db: &mut WorldDb,
    spec: CycleSpec<'_>,
    st: &mut EvergreenState,
    lrng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    res: &mut S8EvergreenResult,
) {
    let cycle_id = spec.cycle_id;
    let count = spec.count;
    let region_hint = spec.region_hint;
    let (ev_type, text_vi, text_en, people_ids, place_ids) = match cycle_id {
        CYCLE_SECRET_REALM => {
            const REALMS: [&str; 3] = ["Thiết Mã Cảnh", "Phù Tang Cảnh", "Đào Nguyên Cảnh"];
            let realm_name = REALMS[(count as usize) % REALMS.len()];
            let place_id = pick_place_id(db, lrng);
            let mut density_added = 0.0;
            if let Some(pid) = place_id
                && let Some(pl) = db.places.get_mut(pid)
            {
                let cur = pl.density.unwrap_or(1.0);
                let next = (cur * 1.25).clamp(0.1, 10.0);
                density_added = (next - cur).max(0.0);
                pl.density = Some(next);
                pl.extras
                    .insert("secret_realm_open".to_owned(), Value::Bool(true));
            }
            set_world_flag(db, "secret_realm_open", ctx.abs_season + 8);
            st.active_cycles.push(json!({
                "cycle_id": CYCLE_SECRET_REALM,
                "kind": CYCLE_SECRET_REALM,
                "name": realm_name,
                "place_id": place_id.map(|p| p.to_string()).unwrap_or_default(),
                "density_added": density_added,
                "expires_season": ctx.abs_season + 8,
            }));
            let (vi, en) = ProseComposer::compose_evergreen(
                &format!("sr:{count}"),
                CYCLE_SECRET_REALM,
                realm_name,
                ctx.year,
            );
            (
                "evergreen_secret_realm",
                vi,
                en,
                Vec::new(),
                place_id.map(|p| vec![p.to_string()]).unwrap_or_default(),
            )
        }
        CYCLE_BEAST_TIDE => {
            let reg_id = if !region_hint.is_empty() {
                region_hint.to_owned()
            } else {
                pick_region_id(db, lrng)
            };
            let mut touched_places = Vec::new();
            for (pl_id, pl) in db.places.iter_mut() {
                if reg_id.is_empty() || pl.region_id.as_deref() == Some(reg_id.as_str()) {
                    pl.danger = Some((pl.danger.unwrap_or(0.0) + 1.0).min(10.0));
                    if touched_places.len() < 4 {
                        touched_places.push(pl_id.to_string());
                    }
                }
            }
            let reg_name = db
                .regions
                .iter()
                .find(|(_, r)| r.id == reg_id)
                .map_or_else(|| reg_id.clone(), |(_, r)| r.name.clone());
            if !reg_id.is_empty() {
                for (_, r) in db.regions.iter_mut() {
                    if r.id == reg_id {
                        r.extras.insert("crisis_pressure".to_owned(), json!(1.5));
                    }
                }
            }
            set_world_flag(db, "beast_tide_active", ctx.abs_season + 6);
            st.active_cycles.push(json!({
                "cycle_id": CYCLE_BEAST_TIDE,
                "kind": CYCLE_BEAST_TIDE,
                "region_id": reg_id,
                "hazard_mult": 1.5,
                "danger_bonus": 1,
                "expires_season": ctx.abs_season + 6,
            }));
            let (vi, en) = ProseComposer::compose_evergreen(
                &format!("bt:{count}"),
                CYCLE_BEAST_TIDE,
                if reg_name.is_empty() {
                    "biên cương"
                } else {
                    &reg_name
                },
                ctx.year,
            );
            ("evergreen_beast_tide", vi, en, Vec::new(), touched_places)
        }
        CYCLE_GRAND_GATHERING | "sect_tournament" | "grand_auction" => {
            let run_tournament = cycle_id == "sect_tournament"
                || (cycle_id == CYCLE_GRAND_GATHERING && count.is_multiple_of(2));
            if run_tournament {
                let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
                ledgers.insert("open_tournament".to_owned(), Value::Bool(true));
                ledgers.insert(
                    "open_tournament_expires".to_owned(),
                    json!(ctx.abs_season + 4),
                );
                st.active_cycles.push(json!({
                    "cycle_id": CYCLE_GRAND_GATHERING,
                    "kind": "sect_tournament",
                    "expires_season": ctx.abs_season + 4,
                }));
                let champ = pick_tournament_champion(db, lrng);
                if let Some(pid) = champ {
                    st.last_champion_id = pid.to_string();
                    let cname = db
                        .people
                        .get(pid)
                        .map_or_else(|| pid.to_string(), |p| p.name.clone());
                    if let Some(p) = db.people.get_mut(pid) {
                        p.extras
                            .insert("evergreen_champion".to_owned(), Value::Bool(true));
                        p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
                    }
                    record_memory(
                        db,
                        pid,
                        json!({ "yr": ctx.year, "kind": "tournament_champion" }),
                    );
                    let (vi, en) = ProseComposer::compose_evergreen(
                        &format!("tour:{count}"),
                        "sect_tournament",
                        &cname,
                        ctx.year,
                    );
                    ("evergreen_sect_tournament", vi, en, vec![pid], Vec::new())
                } else {
                    let (vi, en) = ProseComposer::compose_evergreen(
                        &format!("auc:{count}"),
                        "grand_auction",
                        "Trung Châu",
                        ctx.year,
                    );
                    ("evergreen_grand_auction", vi, en, Vec::new(), Vec::new())
                }
            } else {
                let place_id = pick_place_id(db, lrng);
                let pname = place_id
                    .and_then(|id| db.places.get(id))
                    .map_or_else(|| "Trung Châu".to_owned(), |p| p.name.clone());
                let key = "w_market_shocks".to_owned();
                let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
                let mut list = entry
                    .get("items")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                list.push(json!({
                    "good_kind": "artifact",
                    "delta": 0.25,
                    "expires_season": ctx.abs_season + 4,
                    "source": "grand_auction",
                }));
                entry.insert("items".to_owned(), Value::Array(list));
                db.world.extras.insert(key, entry);
                st.active_cycles.push(json!({
                    "cycle_id": CYCLE_GRAND_GATHERING,
                    "kind": "grand_auction",
                    "place_id": place_id.map(|p| p.to_string()).unwrap_or_default(),
                    "expires_season": ctx.abs_season + 4,
                }));
                let (vi, en) = ProseComposer::compose_evergreen(
                    &format!("auc:{count}"),
                    "grand_auction",
                    &pname,
                    ctx.year,
                );
                (
                    "evergreen_grand_auction",
                    vi,
                    en,
                    Vec::new(),
                    place_id.map(|p| vec![p.to_string()]).unwrap_or_default(),
                )
            }
        }
        CYCLE_PRODIGY_WAVE => {
            let prodigies = pick_prodigies(db, lrng);
            for &pid in &prodigies {
                if let Some(p) = db.people.get_mut(pid) {
                    p.extras
                        .insert("evergreen_prodigy".to_owned(), Value::Bool(true));
                    p.tu_vi += 25.0 * (1.0 + p.realm_index.max(0) as f64);
                    p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
                }
                record_memory(
                    db,
                    pid,
                    json!({ "yr": ctx.year, "kind": "evergreen_prodigy" }),
                );
            }
            st.active_prodigy_ids = prodigies.iter().map(ToString::to_string).collect();
            st.prodigy_expires_season = ctx.abs_season + 40;
            res.promoted_prodigies.extend(&prodigies);
            let count_s = prodigies.len().to_string();
            let (vi, en) = ProseComposer::compose_evergreen(
                &format!("prod:{count}"),
                CYCLE_PRODIGY_WAVE,
                &count_s,
                ctx.year,
            );
            ("evergreen_prodigy_wave", vi, en, prodigies, Vec::new())
        }
        _ => return,
    };

    let raw_eid = db.alloc_id("events");
    if let Some(eid) = EventId::from_u32(raw_eid) {
        let ppl_vals: Vec<Value> = people_ids
            .iter()
            .map(|p| Value::String(p.to_string()))
            .collect();
        let entity_ids: Vec<String> = people_ids.iter().map(ToString::to_string).collect();
        let mut tp = OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(text_vi));
        tp.insert("en".to_owned(), Value::String(text_en.clone()));
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: Some(ev_type.to_owned()),
                kind: Some(cycle_id.to_owned()),
                text: text_en.clone(),
                text_params: Some(tp),
                news: Some(true),
                people: ppl_vals,
                places: place_ids.into_iter().map(Value::String).collect(),
                data: Some(json!({
                    "cycle_id": cycle_id,
                    "occurrence": count + 1,
                })),
                ..EventRecord::default()
            },
        );
        res.event_ids.push(eid);
        ctx.news.push(NewsEntry {
            category: "evergreen".to_owned(),
            text_markup: text_en,
            entity_ids,
        });
    }
    res.cycles_triggered.push(cycle_id.to_owned());
}

fn set_world_flag(db: &mut WorldDb, flag: &str, expires: i64) {
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:world|{flag}"),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: flag.to_owned(),
        value: Value::Bool(true),
        expires_season: Some(expires),
        ..EventFlagRecord::default()
    });
}

fn pick_place_id(db: &WorldDb, lrng: &mut GodotPcg32) -> Option<sim_core::PlaceId> {
    let mut ids: Vec<_> = db.places.iter().map(|(id, _)| id).collect();
    if ids.is_empty() {
        return None;
    }
    ids.sort_by(|a, b| a.cmp_numeric(*b));
    let idx = lrng.rand_bounded(ids.len() as u32) as usize;
    Some(ids[idx])
}

fn pick_region_id(db: &WorldDb, lrng: &mut GodotPcg32) -> String {
    let mut ids: Vec<String> = db.regions.iter().map(|(_, r)| r.id.clone()).collect();
    if ids.is_empty() {
        return String::new();
    }
    ids.sort();
    let idx = lrng.rand_bounded(ids.len() as u32) as usize;
    ids[idx].clone()
}

/// Reads the persisted [`EvergreenState`] from `db.world.extras`.
#[must_use]
pub fn load_state(db: &WorldDb) -> EvergreenState {
    let Some(map) = db.world.extras.get(&WORLD_STATE_KEY.to_owned()) else {
        return EvergreenState::default();
    };
    let Some(val) = map.get("state") else {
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
    let mut contenders: Vec<(f64, PersonId)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            if !p.alive || p.is_beast {
                return None;
            }
            let gear_bonus = db.items_by_owner(&p.id).len() as f64 * 0.15;
            let rating = (p.realm_index as f64) * 10.0
                + (p.stage as f64) * 2.5
                + (p.level as f64) * 0.5
                + gear_bonus;
            Some((rating, pid))
        })
        .collect();
    if contenders.is_empty() {
        return None;
    }
    contenders.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    let top_n = contenders.len().min(8);
    // Weighted top-8 draw favoring higher combat rating rather than uniform random.
    let weights: Vec<f64> = contenders
        .iter()
        .take(top_n)
        .map(|(r, _)| (r + 1.0).max(1.0))
        .collect();
    let total: f64 = weights.iter().sum();
    let roll = f64::from(lrng.randf()) * total;
    let mut acc = 0.0;
    for (i, &w) in weights.iter().enumerate() {
        acc += w;
        if roll <= acc {
            return Some(contenders[i].1);
        }
    }
    Some(contenders[0].1)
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
