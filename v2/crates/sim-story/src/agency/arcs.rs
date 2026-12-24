//! Emergent multi-stage NPC arcs (`npc_arc_engine.gd` parity).
//!
//! **CRITICAL (Mutation Bug #8, `1fc51d585`):** Sworn siblings (`ket_nghia` active pin without
//! feud, OR pending `ket_nghia` in `w_tie_queue`) must NEVER kill each other in arc duels!
//! They are also excluded from hostile/spouse/same-sect rival partner pickers.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::{
    demographics::{DeathRequest, npc_death},
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

use crate::agency::tier_cadence::{is_upset_promotion, promote_agent};

/// Canonical `ActorClaims` owner tag matching `NpcArcEngine`.
pub const CLAIM_OWNER: &str = "arc";

/// Canonical 8 emergent arc families matching `NpcArcEngine.FAMILIES`.
pub const ARC_FAMILIES: [&str; 8] = [
    "blood_vendetta",
    "forbidden_bond",
    "relic_scramble",
    "mentor_betrayal",
    "prodigy_rivalry",
    "sect_schism",
    "fallen_sect_revival",
    "hermit_inheritance",
];

/// Active multi-stage NPC arc record stored inside `w_npc_arcs["arcs"]`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ArcRecord {
    /// Arc ID (`"arc_<n>"`).
    pub id: String,
    /// Arc family slug from [`ARC_FAMILIES`].
    pub family: String,
    /// State (`"SEEDED"`, `"STAGE_ACTIVE"`, `"RESOLVED"`, `"FALLBACK_RESOLVED"`, `"ABORTED"`).
    pub state: String,
    /// Primary actor ID string.
    pub lead_a: String,
    /// Secondary actor ID string.
    pub lead_b: String,
    /// Current stage (`1..=4`).
    pub stage: u32,
    /// Season when the arc entered its current stage.
    pub stage_started_season: i64,
}

/// Request payload for [`resolve_arc_duel`].
#[derive(Debug, Clone)]
pub struct ArcDuelRequest {
    /// First combatant.
    pub lead_a: PersonId,
    /// Second combatant.
    pub lead_b: PersonId,
    /// True when the duel is explicitly non-lethal.
    pub is_nonlethal_spar: bool,
    /// Base fatality probability before protections (`0.0..=1.0`).
    pub base_fatal_prob: f64,
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Current absolute season.
    pub abs_season: i64,
    /// World seed for local FNV-1a RNG stream.
    pub seed: u64,
    /// Arc identifier for stream keying.
    pub arc_id: String,
    /// Pre-duel upset threshold (`0.35`).
    pub upset_threshold: f64,
}

/// Outcome returned by [`resolve_arc_duel`].
#[derive(Debug, Clone, PartialEq)]
pub struct ArcDuelOutcome {
    /// Winning combatant.
    pub winner: PersonId,
    /// Losing combatant.
    pub loser: PersonId,
    /// True when the duel killed `loser` (ALWAYS `false` for sworn siblings / player / spar).
    pub lethal: bool,
    /// True when sworn-sibling protection explicitly suppressed fatality (`1fc51d585`).
    pub blocked_by_sworn_bond: bool,
    /// True when winner beat `< upset_threshold` pre-duel odds.
    pub upset: bool,
}

/// Summary returned by [`NpcArcEngine::tick_season`].
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ArcTickResult {
    /// Number of active arcs stepped.
    pub stepped: usize,
    /// Number of duels resolved.
    pub duels: usize,
    /// Number of lethal arc kills.
    pub deaths: usize,
    /// Number of newly seeded arcs.
    pub seeded: usize,
    /// Event IDs logged during arc processing.
    pub event_ids: Vec<EventId>,
}

/// Emergent multi-stage NPC arc engine (zero `session.rng` draws).
#[derive(Debug, Clone)]
pub struct NpcArcEngine {
    /// Hard cap on concurrent active arcs (`80`).
    pub arc_hard_max: usize,
    /// Pre-duel win probability ceiling for upset promotion (`0.35`).
    pub upset_threshold: f64,
}

impl NpcArcEngine {
    /// Creates an [`NpcArcEngine`].
    #[must_use]
    pub const fn new(arc_hard_max: usize, upset_threshold: f64) -> Self {
        Self {
            arc_hard_max,
            upset_threshold,
        }
    }

    /// Runs one season of emergent arc invalidation, stage advancement, duels, and seeding.
    pub fn tick_season(
        &mut self,
        db: &mut WorldDb,
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let living: Vec<PersonId> = db.living().to_vec();
        self.tick_season_for(db, &living, claims, ctx)
    }

    /// Variant of [`Self::tick_season`] reusing a caller-provided `living` slice.
    pub fn tick_season_for(
        &mut self,
        db: &mut WorldDb,
        living: &[PersonId],
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let mut forced_requests: Vec<(PersonId, String)> = Vec::new();
        let mut eligible_pool: Vec<PersonId> = Vec::with_capacity(256);
        for &pid in living {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if !p.alive || p.is_beast || p.is_player {
                continue;
            }
            if !p.extras.is_empty()
                && let Some(fam) = p
                    .extras
                    .get("forced_arc_family")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            {
                forced_requests.push((pid, fam.to_owned()));
            }
            if !claims.is_claimed(pid, None) {
                eligible_pool.push(pid);
            }
        }
        self.tick_season_precollected(db, forced_requests, &mut eligible_pool, claims, ctx)
    }

    pub(crate) fn tick_season_precollected(
        &mut self,
        db: &mut WorldDb,
        forced_requests: Vec<(PersonId, String)>,
        eligible_pool: &mut [PersonId],
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let mut res = ArcTickResult::default();
        // Only parse active arcs (`SEEDED` / `STAGE_ACTIVE`); leave resolved archive rows untouched.
        let mut active_arcs: Vec<(usize, ArcRecord)> = load_active_arcs(db);
        let initial_active_len = active_arcs.len();
        active_arcs.sort_by(|a, b| a.1.id.cmp(&b.1.id));
        let mut dirty_updates: Vec<(usize, ArcRecord)> = Vec::new();
        let mut new_arcs: Vec<ArcRecord> = Vec::new();

        for (raw_idx, mut arc) in active_arcs {
            let (Ok(pa), Ok(pb)) = (
                arc.lead_a.parse::<PersonId>(),
                arc.lead_b.parse::<PersonId>(),
            ) else {
                arc.state = "FALLBACK_RESOLVED".to_owned();
                dirty_updates.push((raw_idx, arc));
                continue;
            };
            let both_alive = db.people.get(pa).is_some_and(|p| p.alive && !p.is_player)
                && db.people.get(pb).is_some_and(|p| p.alive && !p.is_player);
            if !both_alive {
                arc.state = "FALLBACK_RESOLVED".to_owned();
                claims.release(pa, Some(&arc.id));
                claims.release(pb, Some(&arc.id));
                dirty_updates.push((raw_idx, arc));
                continue;
            }
            if (ctx.abs_season - arc.stage_started_season) >= 16 {
                arc.state = "FALLBACK_RESOLVED".to_owned();
                claims.release(pa, Some(&arc.id));
                claims.release(pb, Some(&arc.id));
                dirty_updates.push((raw_idx, arc));
                continue;
            }

            let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
            h = sim_core::rng::fnv1a_32_continue(h, b"arc_step:");
            h = sim_core::rng::fnv1a_32_continue(h, arc.id.as_bytes());
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_i64_dec(h, i64::from(ctx.year));
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_u64_dec(h, u64::from(ctx.season));
            let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));
            if lrng.randf() >= 0.30 {
                continue;
            }

            res.stepped += 1;
            arc.state = "STAGE_ACTIVE".to_owned();
            arc.stage += 1;
            arc.stage_started_season = ctx.abs_season;

            if arc.stage >= 4 {
                res.duels += 1;
                let duel = resolve_arc_duel(
                    db,
                    &ArcDuelRequest {
                        lead_a: pa,
                        lead_b: pb,
                        is_nonlethal_spar: arc.family == "forbidden_bond",
                        base_fatal_prob: 0.25,
                        year: ctx.year,
                        season: ctx.season,
                        abs_season: ctx.abs_season,
                        seed: ctx.seed,
                        arc_id: arc.id.clone(),
                        upset_threshold: self.upset_threshold,
                    },
                );
                if duel.lethal {
                    res.deaths += 1;
                }
                let raw_eid = db.alloc_id("events");
                if let Some(eid) = EventId::from_u32(raw_eid) {
                    let w_name = db
                        .people
                        .get(duel.winner)
                        .map_or_else(|| duel.winner.to_string(), |p| p.name.clone());
                    let l_name = db
                        .people
                        .get(duel.loser)
                        .map_or_else(|| duel.loser.to_string(), |p| p.name.clone());
                    let (text_vi, text) = sim_rules::text::ProseComposer::compose_arc_beat(
                        &arc.id,
                        &arc.family,
                        &w_name,
                        &l_name,
                        duel.lethal,
                    );
                    let mut tp = OrdMap::new();
                    tp.insert("vi".to_owned(), Value::String(text_vi));
                    tp.insert("en".to_owned(), Value::String(text.clone()));
                    db.upsert_event(
                        eid,
                        EventRecord {
                            id: eid.to_string(),
                            year: i64::from(ctx.year),
                            season: i64::from(ctx.season),
                            event_type: Some("arc_climax".to_owned()),
                            kind: Some(arc.family.clone()),
                            text: text.clone(),
                            text_params: Some(tp),
                            news: Some(true),
                            people: vec![
                                Value::String(pa.to_string()),
                                Value::String(pb.to_string()),
                            ],
                            data: Some(json!({
                                "arc_id": arc.id,
                                "winner": duel.winner.to_string(),
                                "loser": duel.loser.to_string(),
                                "lethal": duel.lethal,
                                "blocked_by_sworn_bond": duel.blocked_by_sworn_bond,
                            })),
                            ..EventRecord::default()
                        },
                    );
                    res.event_ids.push(eid);
                    ctx.news.push(NewsEntry {
                        category: "arc".to_owned(),
                        text_markup: text,
                        entity_ids: vec![pa.to_string(), pb.to_string()],
                    });
                }
                arc.state = "RESOLVED".to_owned();
                claims.release(pa, Some(&arc.id));
                claims.release(pb, Some(&arc.id));
            }
            dirty_updates.push((raw_idx, arc));
        }

        for (pa, fam) in forced_requests {
            if let Some(p) = db.people.get_mut(pa) {
                p.extras.shift_remove("forced_arc_family");
            }
            let partner = eligible_pool
                .iter()
                .copied()
                .find(|&pid| pid != pa && !is_protected_sworn_sibling_pair(db, pa, pid));
            if let Some(pb) = partner {
                let arc_id = format!("arc_forced_{}_{}", ctx.abs_season, pa.as_u32());
                let _ = claims.try_claim(pa, &arc_id, ctx.abs_season + 16);
                let _ = claims.try_claim(pb, &arc_id, ctx.abs_season + 16);
                new_arcs.push(ArcRecord {
                    id: arc_id,
                    family: fam,
                    state: "SEEDED".to_owned(),
                    lead_a: pa.to_string(),
                    lead_b: pb.to_string(),
                    stage: 1,
                    stage_started_season: ctx.abs_season,
                });
                res.seeded += 1;
            }
        }

        // Seed at most 1 new arc per season if under `arc_hard_max`.
        let closed_this_season = dirty_updates
            .iter()
            .filter(|(_, a)| a.state != "SEEDED" && a.state != "STAGE_ACTIVE")
            .count();
        let active_total = initial_active_len.saturating_sub(closed_this_season) + new_arcs.len();
        if active_total < self.arc_hard_max
            && let Some((pa, pb, fam)) = pick_new_arc_pair_from_pool(db, eligible_pool, ctx)
        {
            let arc_id = format!("arc_{}_{}", ctx.abs_season, pa.as_u32());
            let _ = claims.try_claim(pa, &arc_id, ctx.abs_season + 16);
            let _ = claims.try_claim(pb, &arc_id, ctx.abs_season + 16);
            new_arcs.push(ArcRecord {
                id: arc_id,
                family: fam.to_owned(),
                state: "SEEDED".to_owned(),
                lead_a: pa.to_string(),
                lead_b: pb.to_string(),
                stage: 1,
                stage_started_season: ctx.abs_season,
            });
            res.seeded += 1;
        }

        if !dirty_updates.is_empty() || !new_arcs.is_empty() {
            apply_arc_updates(db, dirty_updates, new_arcs);
        }
        res
    }
}

/// Mutation Bug #8 (`1fc51d585`): returns `true` when `(pid_a, pid_b)` are active or pending
/// sworn siblings (`ket_nghia`) with no active `feud` record.
#[must_use]
pub fn is_protected_sworn_sibling_pair(db: &WorldDb, pid_a: PersonId, pid_b: PersonId) -> bool {
    if pid_a == pid_b {
        return false;
    }
    if has_pending_ket_nghia_tie(db, pid_a, pid_b) {
        return true;
    }
    let Some(tid) = db.tie_by_pair(pid_a, pid_b) else {
        return false;
    };
    let Some(tie) = db.ties.get(tid) else {
        return false;
    };
    let has_ket_nghia = tie
        .pin
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key("ket_nghia"));
    if !has_ket_nghia {
        return false;
    }
    let has_feud = tie
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|f| !f.is_empty());
    !has_feud
}

/// Resolves an emergent arc duel with strict Mutation Bug #8 protection:
/// sworn siblings (`ket_nghia` without active feud) can **NEVER** kill each other.
pub fn resolve_arc_duel(db: &mut WorldDb, req: &ArcDuelRequest) -> ArcDuelOutcome {
    let realm_a = db.people.get(req.lead_a).map_or(0, |p| p.realm_index);
    let realm_b = db.people.get(req.lead_b).map_or(0, |p| p.realm_index);
    let diff = (realm_a - realm_b) as f64;
    let chance_a = sim_core::gmath::clamp_f64(0.5 + 0.15 * diff, 0.10, 0.90);

    let mut lrng = GodotPcg32::keyed(
        req.seed,
        &format!("arc_duel:{}:{}:{}", req.arc_id, req.year, req.season),
    );
    let a_won = f64::from(lrng.randf()) < chance_a;
    let (winner, loser, winner_pre_chance) = if a_won {
        (req.lead_a, req.lead_b, chance_a)
    } else {
        (req.lead_b, req.lead_a, 1.0 - chance_a)
    };
    let upset = is_upset_promotion(winner_pre_chance, req.upset_threshold);
    if upset {
        promote_agent(db, winner, 1, req.abs_season, true);
    }

    let loser_is_player = db.people.get(loser).is_some_and(|p| p.is_player);
    let sworn_protected = is_protected_sworn_sibling_pair(db, req.lead_a, req.lead_b);
    let lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {
        false
    } else {
        f64::from(lrng.randf()) < req.base_fatal_prob.clamp(0.0, 1.0)
    };

    if lethal {
        let _ = npc_death(
            db,
            &DeathRequest {
                person_id: loser,
                year: req.year,
                season: req.season,
                cause: "arc_duel",
                cause_key: "arc_duel",
                killer: Some(winner),
                heir: None,
                next_player_id: None,
            },
        );
    }
    record_memory(
        db,
        winner,
        json!({
            "yr": req.year,
            "kind": "duel_win",
            "other_id": loser.to_string(),
            "lethal": lethal,
        }),
    );
    record_memory(
        db,
        loser,
        json!({
            "yr": req.year,
            "kind": "duel_defeat",
            "other_id": winner.to_string(),
            "lethal": lethal,
        }),
    );

    ArcDuelOutcome {
        winner,
        loser,
        lethal,
        blocked_by_sworn_bond: sworn_protected && !req.is_nonlethal_spar && !loser_is_player,
        upset,
    }
}

fn has_pending_ket_nghia_tie(db: &WorldDb, pid_a: PersonId, pid_b: PersonId) -> bool {
    let Some(queue_rec) = db.world.w_tie_queue.as_ref() else {
        return false;
    };
    let a_str = pid_a.to_string();
    let b_str = pid_b.to_string();
    for key in ["queue", "items"] {
        let Some(arr) = queue_rec.get(&key.to_owned()).and_then(Value::as_array) else {
            continue;
        };
        for entry in arr {
            let Some(obj) = entry.as_object() else {
                continue;
            };
            let qa = obj.get("a").and_then(Value::as_str).unwrap_or("");
            let qb = obj.get("b").and_then(Value::as_str).unwrap_or("");
            let matches_pair = (qa == a_str && qb == b_str) || (qa == b_str && qb == a_str);
            if !matches_pair {
                continue;
            }
            // Handle both Godot `{kind:"pinned", pk:"ket_nghia"}` and Rust `{op:"pin_ket_nghia", payload:{pk:"ket_nghia"}}`.
            let pk = obj
                .get("pk")
                .and_then(Value::as_str)
                .or_else(|| {
                    obj.get("payload")
                        .and_then(|p| p.get("pk"))
                        .and_then(Value::as_str)
                })
                .unwrap_or("");
            let op = obj.get("op").and_then(Value::as_str).unwrap_or("");
            if pk == "ket_nghia" || op == "pin_ket_nghia" {
                return true;
            }
        }
    }
    false
}

fn pick_new_arc_pair_from_pool(
    db: &WorldDb,
    pool: &mut [PersonId],
    ctx: &TickCtx,
) -> Option<(PersonId, PersonId, &'static str)> {
    if pool.len() < 2 {
        return None;
    }
    if !pool.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        pool.sort_by(|a, b| a.cmp_numeric(*b));
    }
    let mut lrng = GodotPcg32::keyed(ctx.seed, &format!("arc_seed:{}:{}", ctx.year, ctx.season));
    let fam = ARC_FAMILIES[lrng.rand_bounded(ARC_FAMILIES.len() as u32) as usize];
    for _ in 0..8 {
        let i = lrng.rand_bounded(pool.len() as u32) as usize;
        let j = lrng.rand_bounded(pool.len() as u32) as usize;
        if i == j {
            continue;
        }
        let (a, b) = (pool[i], pool[j]);
        // Exclude sworn siblings (`ket_nghia`) consistently across all arc families (`1fc51d585`).
        if is_protected_sworn_sibling_pair(db, a, b) {
            continue;
        }
        return Some((a, b, fam));
    }
    None
}

fn load_active_arcs(db: &WorldDb) -> Vec<(usize, ArcRecord)> {
    let Some(map) = db.world.w_npc_arcs.as_ref() else {
        return Vec::new();
    };
    let Some(arr) = map.get("arcs").and_then(Value::as_array) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for (idx, val) in arr.iter().enumerate() {
        let Some(obj) = val.as_object() else {
            continue;
        };
        let state = obj.get("state").and_then(Value::as_str).unwrap_or("");
        if state != "SEEDED" && state != "STAGE_ACTIVE" {
            continue;
        }
        let s = |k: &str| obj.get(k).and_then(Value::as_str).unwrap_or("").to_owned();
        out.push((
            idx,
            ArcRecord {
                id: s("id"),
                family: s("family"),
                state: state.to_owned(),
                lead_a: s("lead_a"),
                lead_b: s("lead_b"),
                stage: obj.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32,
                stage_started_season: obj
                    .get("stage_started_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(0),
            },
        ));
    }
    out
}

fn apply_arc_updates(
    db: &mut WorldDb,
    dirty_updates: Vec<(usize, ArcRecord)>,
    new_arcs: Vec<ArcRecord>,
) {
    let map = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    if !map.get("arcs").is_some_and(Value::is_array) {
        map.insert("arcs".to_owned(), Value::Array(Vec::new()));
    }
    if let Some(Value::Array(arr)) = map.get_mut("arcs") {
        for (idx, arc) in dirty_updates {
            if let Ok(val) = serde_json::to_value(&arc)
                && idx < arr.len()
            {
                arr[idx] = val;
            }
        }
        for arc in new_arcs {
            if let Ok(val) = serde_json::to_value(&arc) {
                arr.push(val);
            }
        }
    }
}
