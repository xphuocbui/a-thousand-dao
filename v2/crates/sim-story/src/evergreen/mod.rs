//! Evergreen continental cycles and world tournaments (`S8_evergreen`).
//!
//! Runs four repeatable deterministic cycles forever with zero perturbation to `session.rng`,
//! honors God Mode `w_world_ledgers["forced_cycles"]`, and applies real world mutations
//! (opening tournaments with host/incumbent metadata & player challenge settlement,
//! beast tide / demonic incursion province hazards & per-occurrence defense bounties,
//! secret realm qi surges, real grand auction lot injection, talent-scored prodigy promotions,
//! and genuine VI & EN prose via `ProseComposer`).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{EventFlagRecord, EventRecord, GameData};
use sim_rules::text::ProseComposer;
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

mod auction;
mod crisis;
mod select;
mod state;
mod tournament;

pub use crisis::record_defense_bounty_completed;
pub use state::{EvergreenState, load_state};
pub use tournament::{
    OPEN_TOURNAMENT_META_KEY, TournamentChallengeOutcome, resolve_player_tournament_challenge,
    resolve_player_tournament_challenge_with_claims,
};

use auction::trigger_grand_auction;
use crisis::trigger_crisis_cycle;
use select::{
    claim_evergreen_actor, drain_forced_cycles, pick_prodigies, pick_secret_realm_place_id,
    set_world_flag,
};
use state::{clear_active_prodigies, expire_active_cycles, save_state};
use tournament::{TournamentOpenReq, open_sect_tournament};

/// Canonical `ActorClaims` owner tag matching `EvergreenWorldCycles.CLAIM_OWNER`.
pub const CLAIM_OWNER: &str = "evergreen";
/// World table extras key persisting evergreen cycle schedules and history.
pub const WORLD_STATE_KEY: &str = "w_evergreen_cycles";
/// Shared `w_world_ledgers` key tracking when the currently open sect tournament expires (`RC04-P2-15`).
pub const OPEN_TOURNAMENT_UNTIL_KEY: &str = "open_tournament_until";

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
/// Prodigy wave flag & claim duration in seasons (`evergreen_world_cycles.gd:3190`, `RC4B-P2-19`).
const PRODIGY_WAVE_DURATION_SEASONS: i64 = 8;
/// Prodigy wave reputation bonus (`evergreen_world_cycles.gd:3059`, `RC4B-P2-19`).
const PRODIGY_REPUTATION_BONUS: f64 = 25.0;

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

fn storyteller_mult(db: &WorldDb, key: &str) -> f64 {
    db.world
        .w_storyteller_rules
        .as_ref()
        .and_then(|m| m.get(key))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(1.0)
}

fn load_dynamic_ages_cfg() -> crate::agency::DynamicAgesConfig {
    crate::data_cache::get_cached_story_data()
        .map_or_else(crate::agency::DynamicAgesConfig::default, |c| {
            crate::agency::config_loader::dynamic_ages_config_from_def(&c.dynamic_ages)
        })
}

/// Executes `S8_evergreen` using deterministic FNV-1a keyed local RNG streams
/// (never mutating `session.rng`), honoring God Mode `forced_cycles` on any season.
pub fn tick_s8_evergreen(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8EvergreenResult {
    let mut res = S8EvergreenResult::default();
    let mut st = load_state(db);
    let mut dirty = expire_active_cycles(db, claims, &mut st, ctx, &mut res.event_ids);

    // 1. Always drain God Mode `w_world_ledgers["forced_cycles"]` immediately on any season.
    // Track forced counts separately from natural `st.counts` (`RC504-P2-26`).
    let forced = drain_forced_cycles(db);
    for (cycle_id, region_hint) in forced {
        let count = st.forced_counts.get(&cycle_id).copied().unwrap_or(0);
        st.forced_counts.insert(cycle_id.clone(), count + 1);
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("evergreen_forced:{cycle_id}:{}:{count}", ctx.abs_season),
        );
        trigger_cycle_effects(
            db,
            claims,
            CycleSpec {
                cycle_id: &cycle_id,
                count,
                region_hint: &region_hint,
                forced: true,
            },
            &mut st,
            &mut lrng,
            ctx,
            &mut res,
        );
        dirty = true;
    }

    // 2. Scheduled continental cycles fire on Spring ticks, scaled by era & Storyteller multipliers.
    if ctx.season == 0 {
        let da_cfg = load_dynamic_ages_cfg();
        let base_crisis_mult = storyteller_mult(db, "crisis_freq_mult");
        let crisis_mult = gmath::clamp_f64(
            crate::agency::active_era_modifier(db, "crisis_mult", &da_cfg) * base_crisis_mult,
            0.5,
            2.5,
        );
        let sr_mult = gmath::clamp_f64(
            crate::agency::active_era_modifier(db, "secret_realm_mult", &da_cfg)
                * base_crisis_mult
                * storyteller_mult(db, "secret_realm_mult"),
            0.5,
            2.5,
        );
        for sched in CYCLE_SCHEDULES {
            if ctx.year < sched.start_year {
                continue;
            }
            let key = sched.id.to_owned();
            let sched_mult = if sched.id == CYCLE_SECRET_REALM {
                sr_mult
            } else {
                crisis_mult
            };
            let has_last = st.last_years.contains_key(&key);
            let anchor = st.last_years.get(&key).copied().unwrap_or(sched.start_year);
            let min_floor = if has_last { 2 } else { 1 };
            let base_gap = if let Some(&g) = st.base_gaps.get(&key) {
                g.max(min_floor)
            } else if let Some(&ny) = st.next_years.get(&key) {
                let derived = (ny - anchor).max(min_floor);
                st.base_gaps.insert(key.clone(), derived);
                dirty = true;
                derived
            } else {
                let mut lrng = GodotPcg32::keyed(ctx.seed, &format!("evergreen_init:{}", sched.id));
                let g = lrng.randi_range(sched.initial_min, sched.initial_max);
                st.base_gaps.insert(key.clone(), g);
                dirty = true;
                g
            };
            let eff_gap = scale_single_gap(base_gap, sched_mult, min_floor);
            let due_year = anchor + eff_gap;
            if st.next_years.get(&key).copied() != Some(due_year) {
                st.next_years.insert(key.clone(), due_year);
                dirty = true;
            }
            if ctx.year < due_year {
                continue;
            }

            let count = st.counts.get(&key).copied().unwrap_or(0);
            let mut lrng = GodotPcg32::keyed(
                ctx.seed,
                &format!("evergreen:{}:{}:{}", sched.id, ctx.year, count),
            );
            let next_base_gap = lrng.randi_range(sched.min_gap, sched.max_gap);
            let next_eff_gap = scale_single_gap(next_base_gap, sched_mult, 2);
            st.base_gaps.insert(key.clone(), next_base_gap);
            st.next_years.insert(key.clone(), ctx.year + next_eff_gap);
            st.counts.insert(key.clone(), count + 1);
            st.last_years.insert(key.clone(), ctx.year);
            trigger_cycle_effects(
                db,
                claims,
                CycleSpec {
                    cycle_id: sched.id,
                    count,
                    region_hint: "",
                    forced: false,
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

fn scale_single_gap(base_gap: i32, eff_m: f64, floor: i32) -> i32 {
    if (eff_m - 1.0).abs() <= f64::EPSILON {
        return base_gap.max(floor);
    }
    (gmath::roundf(f64::from(base_gap) / eff_m) as i32).max(floor)
}

struct CycleSpec<'a> {
    cycle_id: &'a str,
    count: u32,
    region_hint: &'a str,
    forced: bool,
}

fn promote_prodigy_actor(db: &mut WorldDb, pid: PersonId, year: i32) -> bool {
    let default_gd = GameData::default();
    let cached = crate::data_cache::get_cached_story_data();
    let gd_ref = cached.as_ref().map_or(&default_gd, |c| &c.facts.rules);
    let mut did_bt = false;
    if let Some(p) = db.people.get_mut(pid) {
        let mut rl = p.realm_index.clamp(0, 4);
        let mut st_i = p.stage.clamp(0, 3);
        if st_i < 3 {
            st_i += 1;
            p.stage = st_i;
            p.level = sim_rules::cultivation::ladder::stage_first_level(gd_ref, rl, st_i);
        } else if rl < 2 {
            rl += 1;
            p.realm_index = rl;
            p.stage = 0;
            p.level = sim_rules::cultivation::ladder::stage_first_level(gd_ref, rl, 0);
            p.bt_fate = None;
            p.extras.shift_remove("bt_fate");
            did_bt = true;
        }
        p.level_peak = p.level_peak.max(p.level);
        p.extras
            .insert("evergreen_prodigy".to_owned(), Value::Bool(true));
        p.extras.insert("prodigy_wave_year".to_owned(), json!(year));
        let cur_rep = p
            .extras
            .get("reputation")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        p.extras.insert(
            "reputation".to_owned(),
            json!(cur_rep + PRODIGY_REPUTATION_BONUS),
        );
    }
    if did_bt {
        db.mark_hook_dirty(pid);
    }
    did_bt
}

fn trigger_cycle_effects(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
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
            let place_id = pick_secret_realm_place_id(db, lrng);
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
            let expires = ctx.abs_season + 8;
            // Write canonical v1 `evergreen_secret_realm_active` + keep `secret_realm_open` alias (`RC4B-P2-20`).
            let ex_sr = db
                .event_store
                .get_flag("flag:world|evergreen_secret_realm_active")
                .and_then(|f| f.expires_season)
                .unwrap_or(-1);
            set_world_flag(db, "evergreen_secret_realm_active", ex_sr.max(expires));
            let ex_alias = db
                .event_store
                .get_flag("flag:world|secret_realm_open")
                .and_then(|f| f.expires_season)
                .unwrap_or(-1);
            set_world_flag(db, "secret_realm_open", ex_alias.max(expires));
            let place_key = place_id
                .map(|p| format!("l{}", p.as_u32()))
                .unwrap_or_default();
            st.active_cycles.push(json!({
                "cycle_id": CYCLE_SECRET_REALM,
                "kind": CYCLE_SECRET_REALM,
                "name": realm_name,
                "place_id": place_key,
                "density_added": density_added,
                "expires_season": expires,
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
                (!place_key.is_empty())
                    .then_some(vec![place_key])
                    .unwrap_or_default(),
            )
        }
        CYCLE_BEAST_TIDE | "demonic_incursion" => {
            let out = trigger_crisis_cycle(db, st, cycle_id, count, region_hint, spec.forced, ctx);
            (
                out.ev_type,
                out.text_vi,
                out.text_en,
                Vec::new(),
                out.touched_places,
            )
        }
        CYCLE_GRAND_GATHERING | "sect_tournament" | "grand_auction" => {
            let has_contenders = db
                .living()
                .iter()
                .any(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast));
            // v1 `evergreen_world_cycles.gd:1668`: even count -> Grand Auction, odd count -> Great Sect Tournament.
            let run_tournament = has_contenders
                && (cycle_id == "sect_tournament"
                    || (cycle_id == CYCLE_GRAND_GATHERING && !count.is_multiple_of(2)));
            if run_tournament {
                let (vi, en, ppl, places) = open_sect_tournament(
                    db,
                    claims,
                    st,
                    &TournamentOpenReq {
                        count,
                        region_hint,
                        forced: spec.forced,
                    },
                    lrng,
                    ctx,
                );
                ("evergreen_sect_tournament", vi, en, ppl, places)
            } else {
                let (vi, en, places) = trigger_grand_auction(db, st, count, lrng, ctx);
                ("evergreen_grand_auction", vi, en, Vec::new(), places)
            }
        }
        CYCLE_PRODIGY_WAVE => {
            // Release previous wave flags & claims in BOTH `ActorClaims` and `w_npc_arcs` (`RC4B-P2-19`).
            clear_active_prodigies(db, claims, st);
            let occ_idx = (st.counts.get(CYCLE_PRODIGY_WAVE).copied().unwrap_or(0)
                + st.forced_counts
                    .get(CYCLE_PRODIGY_WAVE)
                    .copied()
                    .unwrap_or(0))
            .max(1);
            let prodigies =
                pick_prodigies(db, claims, ctx.seed, occ_idx, ctx.abs_season, region_hint);
            let expires = ctx.abs_season + PRODIGY_WAVE_DURATION_SEASONS;
            for &pid in &prodigies {
                let _ = claim_evergreen_actor(db, claims, pid, expires);
                let _ = promote_prodigy_actor(db, pid, ctx.year);
                record_memory(
                    db,
                    pid,
                    json!({ "yr": ctx.year, "kind": "evergreen_prodigy" }),
                );
            }
            st.active_prodigy_ids = prodigies.iter().map(ToString::to_string).collect();
            st.prodigy_expires_season = expires;
            db.event_store.set_flag(EventFlagRecord {
                id: "flag:world|evergreen_prodigy_wave_active".to_owned(),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: "evergreen_prodigy_wave_active".to_owned(),
                value: json!(st.active_prodigy_ids),
                expires_season: Some(expires),
                ..EventFlagRecord::default()
            });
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
