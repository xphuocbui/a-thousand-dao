//! Bounded deterministic co-location encounter resolver (`npc_colocation_resolver.gd` parity).
//!
//! Zero `session.rng` draws — uses FNV-1a keyed local RNG streams over canonically sorted IDs,
//! enforces sworn-sibling lethal exclusion (`1fc51d585`), excludes non-arc claimed actors
//! (`RC4B-P3-11`), applies shortlist/hook weights + Elo/power/escape mitigation (`RC4B-P2-23`),
//! and triggers upset promotion strictly on `winner_pre_chance < upset_threshold`.

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::{
    demographics::{DeathRequest, npc_death_deferred},
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

use crate::agency::arcs::{is_protected_close_bond_pair, preview_arc_loser_fatal_prob};
use crate::agency::tier_cadence::{DEFAULT_UPSET_THRESHOLD, is_upset_promotion, promote_agent};
use crate::data_cache::enqueue_story_tie_op;

/// Default shortlist ceiling matching `npc_agency.json` (`max_coloc_shortlist`).
pub const DEFAULT_MAX_SHORTLIST: usize = 16;

/// Summary metrics for co-location encounter resolution.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ColocationResult {
    /// Total encounters resolved.
    pub encounters: usize,
    /// Total duels resolved.
    pub duels: usize,
    /// Total lethal deaths committed.
    pub deaths: usize,
    /// Logged event IDs.
    pub event_ids: Vec<EventId>,
}

/// Configuration bundle for [`resolve_colocations_with_claims`] (`RC4B-P2-23`, `RC4B-P3-11`).
#[derive(Debug, Clone)]
pub struct ColocationConfig<'a> {
    /// Maximum encounters resolved globally per season.
    pub max_encounters: usize,
    /// Maximum disjoint actor pairs resolved per place per season.
    pub per_place_cap: usize,
    /// Maximum candidate pairs kept in each place's priority shortlist (`16`).
    pub max_shortlist: usize,
    /// Fallback base encounter probability when no hook table entry matches.
    pub encounter_chance: f64,
    /// Winner pre-duel win probability ceiling for upset promotion (`0.35`).
    pub upset_threshold: f64,
    /// Per-hook base trigger probabilities (`coloc_base_hook_prob`).
    pub base_hook_prob: &'a OrdMap<String, f64>,
    /// Default outcome weights (`lethal`, `spar`, `bond`, `trade`).
    pub outcome_weights: &'a OrdMap<String, f64>,
    /// Hook-specific outcome weights (`coloc_outcome_weights_by_hook`).
    pub outcome_weights_by_hook: &'a OrdMap<String, OrdMap<String, f64>>,
    /// Per-cause base fatality rates (`duel`, `vendetta_ambush`, `war_front`, ...).
    pub base_fatal_by_kind: &'a OrdMap<String, f64>,
    /// Realm-indexed escape mitigation bonuses `[r0..=r4]`.
    pub realm_escape: [f64; 5],
}

/// Resolves up to `max_encounters` co-located pairs across places in deterministic order.
pub fn resolve_colocations(
    db: &mut WorldDb,
    max_encounters: usize,
    ctx: &mut TickCtx,
) -> ColocationResult {
    resolve_colocations_with_cap(db, max_encounters, max_encounters.max(1), ctx)
}

/// Variant enforcing both a global seasonal budget and a per-place encounter cap.
pub fn resolve_colocations_with_cap(
    db: &mut WorldDb,
    max_encounters: usize,
    per_place_cap: usize,
    ctx: &mut TickCtx,
) -> ColocationResult {
    let weights = OrdMap::new();
    resolve_colocations_with_cfg(db, max_encounters, per_place_cap, 0.40, &weights, ctx)
}

/// Config-aware co-location resolver honoring `per_place_cap`, `encounter_chance`,
/// and `outcome_weights`.
pub fn resolve_colocations_with_cfg(
    db: &mut WorldDb,
    max_encounters: usize,
    per_place_cap: usize,
    encounter_chance: f64,
    outcome_weights: &OrdMap<String, f64>,
    ctx: &mut TickCtx,
) -> ColocationResult {
    let empty_hooks = OrdMap::new();
    let empty_by_hook = OrdMap::new();
    let empty_fatal = OrdMap::new();
    let cfg = ColocationConfig {
        max_encounters,
        per_place_cap,
        max_shortlist: DEFAULT_MAX_SHORTLIST,
        encounter_chance,
        upset_threshold: DEFAULT_UPSET_THRESHOLD,
        base_hook_prob: &empty_hooks,
        outcome_weights,
        outcome_weights_by_hook: &empty_by_hook,
        base_fatal_by_kind: &empty_fatal,
        realm_escape: [0.0, 0.10, 0.22, 0.35, 0.45],
    };
    resolve_colocations_with_claims(db, &cfg, None, ctx)
}

/// Full oracle-aligned co-location resolver enforcing `ActorClaims` non-arc exclusion (`RC4B-P3-11`),
/// shortlist/hook priority & per-hook outcome weights, Elo/power win odds, loser escape/talisman
/// mitigation, and `winner_pre_chance < upset_threshold` upset promotion (`RC4B-P2-23`).
pub fn resolve_colocations_with_claims(
    db: &mut WorldDb,
    cfg: &ColocationConfig<'_>,
    claims: Option<&ActorClaims>,
    ctx: &mut TickCtx,
) -> ColocationResult {
    let mut res = ColocationResult::default();
    if cfg.max_encounters == 0 || cfg.per_place_cap == 0 {
        return res;
    }

    let persisted_non_arc_claims = collect_persisted_non_arc_claims(db, ctx.abs_season);
    let active_arc_ids = collect_active_arc_ids(db);
    let war_pairs = collect_war_sect_pairs(db);

    let mut place_ids: Vec<sim_core::PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    if !place_ids.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        place_ids.sort_by(|a, b| a.cmp_numeric(*b));
    }
    if place_ids.len() > 1 {
        let mut rh = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        rh = sim_core::rng::fnv1a_32_continue(rh, b"coloc_rot:");
        rh = crate::agency::ambition::hash_u64_dec(rh, ctx.seed);
        rh = sim_core::rng::fnv1a_32_continue(rh, b":");
        rh = crate::agency::ambition::hash_i64_dec(rh, ctx.abs_season);
        let rot = (rh as usize) % place_ids.len();
        place_ids.rotate_left(rot);
    }

    let mut occupants: Vec<PersonId> = Vec::with_capacity(32);
    for pl_id in place_ids {
        if res.encounters >= cfg.max_encounters {
            break;
        }
        let raw_occ = db.by_place(pl_id);
        if raw_occ.len() < 2 {
            continue;
        }
        occupants.clear();
        for &pid in raw_occ {
            if is_non_arc_claimed(
                claims,
                &persisted_non_arc_claims,
                &active_arc_ids,
                pid,
                ctx.abs_season,
            ) {
                continue;
            }
            if db.people.get(pid).is_some_and(|p| {
                let in_transit = p
                    .agent
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|ag| ag.contains_key("travel"));
                p.alive && !p.is_beast && !p.is_player && !in_transit
            }) {
                occupants.push(pid);
            }
        }
        if occupants.len() < 2 {
            continue;
        }
        if !occupants.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
            occupants.sort_by(|a, b| a.cmp_numeric(*b));
        }

        let pl_is_market = db.places.get(pl_id).is_some_and(|p| p.market == Some(true));
        let pl_is_sr = db
            .places
            .get(pl_id)
            .is_some_and(|p| p.kind.as_deref() == Some("secret_realm"));
        let shortlist = build_place_shortlist(
            db,
            &occupants,
            &war_pairs,
            pl_is_market,
            pl_is_sr,
            cfg.max_shortlist.max(1),
        );
        if shortlist.is_empty() {
            continue;
        }

        let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_32_continue(h, b"coloc:");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(pl_id.as_u32()));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_i64_dec(h, i64::from(ctx.year));
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        h = crate::agency::ambition::hash_u64_dec(h, u64::from(ctx.season));
        let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));
        if cfg.encounter_chance <= 0.0 {
            continue;
        }

        let crowd_damp = (6.0 / (occupants.len().max(6) as f64)).clamp(0.35, 1.0);
        let mut used: Vec<PersonId> = Vec::with_capacity(cfg.per_place_cap * 2);
        let mut resolved_here = 0usize;

        for cand in shortlist {
            if res.encounters >= cfg.max_encounters || resolved_here >= cfg.per_place_cap {
                break;
            }
            if used.contains(&cand.a) || used.contains(&cand.b) {
                continue;
            }
            let trig_p = if cfg.encounter_chance >= 1.0 {
                1.0
            } else {
                let hook_p = cfg
                    .base_hook_prob
                    .get(cand.hook)
                    .copied()
                    .unwrap_or(cfg.encounter_chance);
                (hook_p * crowd_damp).clamp(0.05, 0.85)
            };
            if f64::from(lrng.randf()) >= trig_p {
                continue;
            }
            used.push(cand.a);
            used.push(cand.b);
            resolved_here += 1;

            let weights_map = cfg
                .outcome_weights_by_hook
                .get(cand.hook)
                .filter(|m| !m.is_empty())
                .unwrap_or(cfg.outcome_weights);
            let outcome = pick_outcome(db, cand.a, cand.b, weights_map, &mut lrng);

            res.encounters += 1;
            commit_encounter(
                db,
                &EncounterCommit {
                    pl_id,
                    a: cand.a,
                    b: cand.b,
                    hook: cand.hook,
                    outcome,
                    cfg,
                },
                &mut lrng,
                ctx,
                &mut res,
            );
        }
    }

    res
}

struct PairCandidate {
    priority: (u8, u8, u8, u32, u32),
    a: PersonId,
    b: PersonId,
    hook: &'static str,
}

fn build_place_shortlist(
    db: &WorldDb,
    occupants: &[PersonId],
    war_pairs: &OrdMap<(String, String), ()>,
    pl_is_market: bool,
    pl_is_sr: bool,
    max_shortlist: usize,
) -> Vec<PairCandidate> {
    let cap_occ = occupants.len().min(24);
    let mut ranked_occ: Vec<(u8, u8, PersonId)> = occupants
        .iter()
        .map(|&pid| {
            let p = db.people.get(pid);
            let has_arc = p
                .and_then(|pr| pr.agent.as_ref())
                .and_then(|ag| ag.get("arc_id"))
                .and_then(Value::as_str)
                .is_some_and(|s| !s.is_empty());
            let is_t0 = p
                .and_then(|pr| pr.agent.as_ref())
                .and_then(|ag| ag.get("tier").or_else(|| ag.get("sticky_tier")))
                .and_then(Value::as_i64)
                .is_some_and(|t| t == 0)
                || p.is_some_and(crate::agency::ambition_pull::is_sculpted_chosen_one);
            (u8::from(!has_arc), u8::from(!is_t0), pid)
        })
        .collect();
    ranked_occ.sort_by(|x, y| {
        x.0.cmp(&y.0)
            .then_with(|| x.1.cmp(&y.1))
            .then_with(|| x.2.cmp_numeric(y.2))
    });
    ranked_occ.truncate(cap_occ);

    let mut cands: Vec<PairCandidate> = Vec::new();
    for i in 0..ranked_occ.len() {
        for j in (i + 1)..ranked_occ.len() {
            let (arc_i, t0_i, p1) = ranked_occ[i];
            let (arc_j, t0_j, p2) = ranked_occ[j];
            let (a, b) = if p1.cmp_numeric(p2).is_lt() {
                (p1, p2)
            } else {
                (p2, p1)
            };
            let hook = classify_pair_hook(db, a, b, war_pairs, pl_is_market, pl_is_sr);
            let any_arc = u8::from(arc_i != 0 && arc_j != 0);
            let any_t0 = u8::from(t0_i != 0 && t0_j != 0);
            let hostile = u8::from(!matches!(hook, "blood_feud" | "war_enemy"));
            cands.push(PairCandidate {
                priority: (any_arc, any_t0, hostile, a.as_u32(), b.as_u32()),
                a,
                b,
                hook,
            });
        }
    }
    cands.sort_by_key(|x| x.priority);
    cands.truncate(max_shortlist);
    cands
}

fn classify_pair_hook(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    war_pairs: &OrdMap<(String, String), ()>,
    pl_is_market: bool,
    pl_is_sr: bool,
) -> &'static str {
    if let Some(tid) = db.tie_by_pair(a, b)
        && let Some(tie) = db.ties.get(tid)
    {
        if tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
        {
            return "blood_feud";
        }
        if let Some(soft) = tie.soft.as_ref()
            && let Some(sk) = soft.get("kind").and_then(Value::as_str)
            && matches!(sk, "rival" | "enmity")
            && soft
                .get("s")
                .or_else(|| soft.get("strength"))
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                > 0.0
        {
            return "rival";
        }
    }
    let sa = db
        .people
        .get(a)
        .and_then(|p| p.sect_id.as_deref())
        .unwrap_or("");
    let sb = db
        .people
        .get(b)
        .and_then(|p| p.sect_id.as_deref())
        .unwrap_or("");
    if !sa.is_empty() && !sb.is_empty() && sa != sb {
        let key = if sa < sb {
            (sa.to_owned(), sb.to_owned())
        } else {
            (sb.to_owned(), sa.to_owned())
        };
        if war_pairs.contains_key(&key) {
            return "war_enemy";
        }
    }
    if pl_is_sr {
        return "relic_contest";
    }
    if !sa.is_empty() && sa == sb {
        return "sect_duty";
    }
    if pl_is_market {
        return "trade";
    }
    "fate"
}

fn pick_outcome(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    weights: &OrdMap<String, f64>,
    lrng: &mut GodotPcg32,
) -> &'static str {
    let (w_lethal, w_spar, w_bond, w_trade) = if weights.is_empty() {
        (0.12_f64, 0.34_f64, 0.28_f64, 0.26_f64)
    } else {
        (
            weights.get("lethal").copied().unwrap_or(0.0).max(0.0),
            weights.get("spar").copied().unwrap_or(0.0).max(0.0),
            weights.get("bond").copied().unwrap_or(0.0).max(0.0),
            weights.get("trade").copied().unwrap_or(0.0).max(0.0),
        )
    };
    let w_total = (w_lethal + w_spar + w_bond + w_trade).max(1e-6);
    let protected_bond = is_protected_close_bond_pair(db, a, b);
    let roll = f64::from(lrng.randf()) * w_total;
    if roll < w_lethal && !protected_bond {
        "lethal"
    } else if roll < w_lethal + w_spar {
        "spar"
    } else if roll < w_lethal + w_spar + w_bond {
        "bond"
    } else {
        "trade"
    }
}

fn compute_coloc_win_chance_a(db: &WorldDb, a: PersonId, b: PersonId) -> f64 {
    let elo_a = db
        .ratings
        .get(&a.to_string())
        .and_then(|r| r.base.map(|base| base + r.offset.unwrap_or(0.0)));
    let elo_b = db
        .ratings
        .get(&b.to_string())
        .and_then(|r| r.base.map(|base| base + r.offset.unwrap_or(0.0)));
    if let (Some(ea), Some(eb)) = (elo_a, elo_b)
        && ea.is_finite()
        && eb.is_finite()
    {
        let p = 1.0 / (1.0 + gmath::pow(10.0, (eb - ea) / 400.0));
        return gmath::clamp_f64(p, 0.05, 0.95);
    }
    let pa = db.people.get(a);
    let pb = db.people.get(b);
    let pow_a = pa
        .and_then(|p| p.power)
        .filter(|v| v.is_finite() && *v > 0.0);
    let pow_b = pb
        .and_then(|p| p.power)
        .filter(|v| v.is_finite() && *v > 0.0);
    if let (Some(wa), Some(wb)) = (pow_a, pow_b) {
        return gmath::clamp_f64(wa / (wa + wb), 0.05, 0.95);
    }
    let ra = pa.map_or(0, |p| p.realm_index);
    let rb = pb.map_or(0, |p| p.realm_index);
    gmath::clamp_f64(0.5 + 0.18 * (ra - rb) as f64, 0.10, 0.90)
}

struct EncounterCommit<'a> {
    pl_id: sim_core::PlaceId,
    a: PersonId,
    b: PersonId,
    hook: &'a str,
    outcome: &'a str,
    cfg: &'a ColocationConfig<'a>,
}

fn commit_encounter(
    db: &mut WorldDb,
    ec: &EncounterCommit<'_>,
    lrng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    res: &mut ColocationResult,
) {
    let EncounterCommit {
        pl_id,
        a,
        b,
        hook,
        outcome,
        cfg,
    } = *ec;
    let a_str = a.to_string();
    let b_str = b.to_string();
    let mut duel_winner_loser: Option<(PersonId, PersonId, bool)> = None;
    let mut duel_killed = false;
    match outcome {
        "lethal" => {
            res.duels += 1;
            let chance_a = compute_coloc_win_chance_a(db, a, b);
            let (winner, loser, winner_pre_chance) = if f64::from(lrng.randf()) < chance_a {
                (a, b, chance_a)
            } else {
                (b, a, 1.0 - chance_a)
            };
            let upset = is_upset_promotion(winner_pre_chance, cfg.upset_threshold);
            duel_winner_loser = Some((winner, loser, upset));
            let lethal_cause = match hook {
                "blood_feud" => "vendetta_ambush",
                "war_enemy" => "war_front",
                "relic_contest" => "secret_realm_trap",
                _ => "duel",
            };
            let base_default = match lethal_cause {
                "vendetta_ambush" => 0.28,
                "war_front" => 0.15,
                "secret_realm_trap" => 0.18,
                _ => 0.12,
            };
            let eff_fatal = preview_arc_loser_fatal_prob(
                db,
                loser,
                lethal_cause,
                ctx.year,
                base_default,
                cfg.base_fatal_by_kind,
                cfg.realm_escape,
            );
            let roll_lethal = f64::from(lrng.randf()) < eff_fatal;
            if roll_lethal
                && npc_death_deferred(
                    db,
                    &DeathRequest {
                        person_id: loser,
                        year: ctx.year,
                        season: ctx.season,
                        cause: "coloc_duel",
                        cause_key: "coloc_duel",
                        killer: Some(winner),
                        heir: None,
                        next_player_id: None,
                    },
                )
                .is_ok()
            {
                duel_killed = true;
                res.deaths += 1;
            }
            record_memory(
                db,
                winner,
                json!({ "yr": ctx.year, "kind": "duel_win", "other_id": loser.to_string(), "lethal": duel_killed }),
            );
            if !duel_killed {
                record_memory(
                    db,
                    loser,
                    json!({ "yr": ctx.year, "kind": "duel_defeat", "other_id": winner.to_string(), "lethal": false }),
                );
                let _ =
                    sim_world::demographics::inflict_dao_injury(db, loser, 0.25, 8, "coloc_defeat");
            }
            if hook == "relic_contest" || upset {
                let _ = sim_world::demographics::grant_breakthrough_catalyst(
                    db,
                    winner,
                    0.06,
                    8.0,
                    8,
                    "coloc_victory",
                );
            }
            if upset {
                promote_agent(db, winner, 1, ctx.abs_season, true);
            }
        }
        "spar" => {
            res.duels += 1;
            record_memory(
                db,
                a,
                json!({ "yr": ctx.year, "kind": "friendly_spar", "other_id": b_str }),
            );
            record_memory(
                db,
                b,
                json!({ "yr": ctx.year, "kind": "friendly_spar", "other_id": a_str }),
            );
        }
        "bond" => {
            enqueue_story_tie_op(
                db,
                "soft_friend",
                a,
                b,
                10,
                ctx.abs_season,
                "colocation_bond",
            );
        }
        _ => {
            record_memory(
                db,
                a,
                json!({ "yr": ctx.year, "kind": "coloc_trade", "other_id": b_str }),
            );
            record_memory(
                db,
                b,
                json!({ "yr": ctx.year, "kind": "coloc_trade", "other_id": a_str }),
            );
        }
    }

    let raw_eid = db.alloc_id("events");
    if let Some(eid) = EventId::from_u32(raw_eid) {
        let a_name = db
            .people
            .get(a)
            .map_or_else(|| a_str.clone(), |p| p.name.clone());
        let b_name = db
            .people
            .get(b)
            .map_or_else(|| b_str.clone(), |p| p.name.clone());
        let place_name = db.places.get(pl_id).map_or("", |p| p.name.as_str());
        let (text_vi, text_en) = sim_rules::text::ProseComposer::compose_colocation(
            outcome, &a_name, &b_name, place_name, ctx.year,
        );
        let mut tp = OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(text_vi));
        tp.insert("en".to_owned(), Value::String(text_en.clone()));
        let mut ev_data = serde_json::Map::new();
        ev_data.insert("a".to_owned(), Value::String(a_str.clone()));
        ev_data.insert("b".to_owned(), Value::String(b_str.clone()));
        ev_data.insert("hook".to_owned(), Value::String(hook.to_owned()));
        ev_data.insert("lethal".to_owned(), Value::Bool(duel_killed));
        ev_data.insert("outcome".to_owned(), Value::String(outcome.to_owned()));
        if let Some((w, l, upset)) = duel_winner_loser {
            ev_data.insert("winner".to_owned(), Value::String(w.to_string()));
            ev_data.insert("loser".to_owned(), Value::String(l.to_string()));
            ev_data.insert("upset".to_owned(), Value::Bool(upset));
        }
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: Some(if outcome == "lethal" || outcome == "spar" {
                    "coloc_duel".to_owned()
                } else {
                    "npc_agency".to_owned()
                }),
                kind: Some(outcome.to_owned()),
                text: text_en.clone(),
                text_params: Some(tp),
                news: Some(duel_killed),
                people: vec![Value::String(a_str.clone()), Value::String(b_str.clone())],
                data: Some(Value::Object(ev_data)),
                ..EventRecord::default()
            },
        );
        res.event_ids.push(eid);
        if duel_killed {
            ctx.news.push(NewsEntry {
                category: "duel".to_owned(),
                text_markup: text_en,
                entity_ids: vec![a_str, b_str],
            });
        }
    }
}

fn collect_persisted_non_arc_claims(db: &WorldDb, abs_season: i64) -> OrdMap<PersonId, ()> {
    let mut out = OrdMap::new();
    let Some(ac) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
    else {
        return out;
    };
    for (pid_s, entry) in ac {
        let Some(obj) = entry.as_object() else {
            continue;
        };
        let until_s = obj
            .get("until_season")
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            .unwrap_or(-1);
        let owner = obj.get("owner").and_then(Value::as_str).unwrap_or("");
        if until_s >= abs_season
            && owner != crate::agency::arcs::CLAIM_OWNER
            && !owner.is_empty()
            && let Ok(pid) = pid_s.parse::<PersonId>()
        {
            out.insert(pid, ());
        }
    }
    out
}

fn collect_active_arc_ids(db: &WorldDb) -> OrdMap<String, ()> {
    let mut out = OrdMap::new();
    let Some(map) = db.world.w_npc_arcs.as_ref() else {
        return out;
    };
    for key in ["active", "arcs"] {
        let Some(arr) = map.get(key).and_then(Value::as_array) else {
            continue;
        };
        for v in arr {
            let st = v.get("state").and_then(Value::as_str).unwrap_or("");
            if !matches!(st, "SEEDED" | "STAGE_ACTIVE") {
                continue;
            }
            if let Some(id) = v
                .get("arc_id")
                .or_else(|| v.get("id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.insert(id.to_owned(), ());
            }
        }
    }
    out
}

fn is_non_arc_claimed(
    claims: Option<&ActorClaims>,
    persisted_non_arc: &OrdMap<PersonId, ()>,
    active_arc_ids: &OrdMap<String, ()>,
    pid: PersonId,
    abs_season: i64,
) -> bool {
    if persisted_non_arc.contains_key(&pid) {
        return true;
    }
    if let Some(c) = claims
        && let Some(owner) = c.owner_of_at(pid, abs_season)
    {
        // Active arc leads may appear in co-location; inspect actual `ActorClaims` owner rather
        // than `agent["arc_id"]` so non-arc claims are never bypassed (`RC15-4B-P2-18`, `IC-W15-M2-06`).
        if !active_arc_ids.contains_key(owner) {
            return true;
        }
    }
    false
}

fn collect_war_sect_pairs(db: &WorldDb) -> OrdMap<(String, String), ()> {
    let mut out = OrdMap::new();
    for (_, s) in db.sects.iter() {
        let Some(rel) = s.relation.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (other, v) in rel {
            if v.as_str() == Some("war") && s.id.as_str() != other.as_str() {
                let key = if s.id.as_str() < other.as_str() {
                    (s.id.clone(), other.clone())
                } else {
                    (other.clone(), s.id.clone())
                };
                out.insert(key, ());
            }
        }
    }
    out
}
