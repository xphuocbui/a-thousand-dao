//! `S3_sects` seasonal politics: strengths, attitudes, loyalty, wars, and conquest loyalist drift.
//!
//! Mirrors `src/gameplay/sects/sect_politics.gd` including `tick_fallen_loyalist_drift`
//! (Mutation Bug #6, commit `64b8fa496`).

#[path = "politics_relations.rs"]
mod politics_relations;
#[path = "politics_war_ai.rs"]
mod politics_war_ai;

pub use self::politics_relations::init_leader_trait_pulls_from_gd;
use self::politics_relations::{compute_great_borders, tick_attitudes_and_relations};
use self::politics_war_ai::maybe_declare_ai_war;

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, SectId, SimResult, gmath};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::demographics::{AdmissionConfig, admits_outer, is_no_lean};
use crate::sects::economy::{SectEconomyConfig, sect_economy_config_current};
use crate::sects::members::sync_rank_transition;
use crate::sects::wars::sanitize_fallen_roster;

/// Default base probability that a fallen sect loyalist drifts per season (`RC03-P1-24`).
pub const FALLEN_DRIFT_BASE_CHANCE: f64 = 0.12;
/// Additional drift probability per elapsed season after conquest fall.
pub const FALLEN_DRIFT_PER_SEASON_STEP: f64 = 0.02;
/// Maximum seasonal drift probability (`RC03-P1-24`).
pub const FALLEN_DRIFT_MAX_CHANCE: f64 = 0.45;
/// Share of drifting loyalists transferring to a compatible active sect vs becoming loose.
pub const FALLEN_DRIFT_TRANSFER_SHARE: f64 = 0.55;
/// Drift probability multiplier for fallen sect leader (`RC03-P1-24`).
pub const FALLEN_DRIFT_LEADER_MULT: f64 = 0.65;
/// Drift probability multiplier for fallen sect elders (`RC03-P1-24`).
pub const FALLEN_DRIFT_ELDER_MULT: f64 = 0.80;

/// Configuration for [`tick_fallen_loyalist_drift`].
#[derive(Debug, Clone)]
pub struct FallenDriftConfig {
    pub base_chance: f64,
    pub per_season_step: f64,
    pub max_chance: f64,
    pub transfer_share: f64,
    pub leader_mult: f64,
    pub elder_mult: f64,
    pub join_rank: String,
    pub hostile_threshold: f64,
}

impl Default for FallenDriftConfig {
    fn default() -> Self {
        Self {
            base_chance: FALLEN_DRIFT_BASE_CHANCE,
            per_season_step: FALLEN_DRIFT_PER_SEASON_STEP,
            max_chance: FALLEN_DRIFT_MAX_CHANCE,
            transfer_share: FALLEN_DRIFT_TRANSFER_SHARE,
            leader_mult: FALLEN_DRIFT_LEADER_MULT,
            elder_mult: FALLEN_DRIFT_ELDER_MULT,
            join_rank: "ngoai_mon".to_owned(),
            hostile_threshold: -30.0,
        }
    }
}

/// Statistics returned by [`tick_fallen_loyalist_drift`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct FallenDriftStats {
    pub checked: usize,
    pub transferred: usize,
    pub became_loose: usize,
    pub stayed: usize,
}

/// Configuration for one `S3_sects` tick.
#[derive(Debug, Clone)]
pub struct S3Config {
    pub drift: FallenDriftConfig,
    pub admission: AdmissionConfig,
    pub attitude_speed: f64,
}

impl Default for S3Config {
    fn default() -> Self {
        Self {
            drift: FallenDriftConfig::default(),
            admission: AdmissionConfig::default(),
            attitude_speed: 0.15,
        }
    }
}

/// Outputs produced by [`run_s3_sects`].
#[derive(Debug, Default, Clone)]
pub struct S3Outputs {
    pub wars_concluded: usize,
    pub war_deaths: u64,
    pub drift: FallenDriftStats,
}

/// Computes strength scores for all active sects matching `sects_members.json:politics`
/// (`p_r: [1, 8, 60, 400, 3000]`, military bonus `m = 0.1`, vassal levies `lv = 0.25 * loy_f`).
#[must_use]
pub fn strengths(
    db: &WorldDb,
    sect_realm_counts: &OrdMap<SectId, [usize; 5]>,
) -> OrdMap<SectId, f64> {
    const WEIGHTS: [f64; 5] = [1.0, 8.0, 60.0, 400.0, 3000.0];
    const MIL_BONUS: f64 = 0.1;
    const VASSAL_LEVY: f64 = 0.25;
    let mut base: OrdMap<SectId, f64> = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let counts = sect_realm_counts.get(&sid).copied().unwrap_or([0; 5]);
        let mut total = 0.0;
        for (c, w) in counts.iter().zip(WEIGHTS.iter()) {
            total += (*c as f64) * *w;
        }
        let mil = s
            .levels
            .as_ref()
            .and_then(|l| l.get("military"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        base.insert(sid, total * (1.0 + MIL_BONUS * mil));
    }
    let mut out = base.clone();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let Some(lid) = s
            .lord_id
            .as_deref()
            .and_then(|l| parse_prefixed_id::<SectId>("s", l))
        else {
            continue;
        };
        let loy_f = match s.loyalty_state.as_ref().and_then(Value::as_str) {
            Some("loyal") => 1.0,
            Some("restless") => 0.5,
            _ => 0.0,
        };
        let levy = base.get(&sid).copied().unwrap_or(0.0) * VASSAL_LEVY * loy_f;
        if levy > 0.0
            && let Some(slot) = out.get_mut(&lid)
        {
            *slot += levy;
        }
    }
    out
}

/// Classifies vassal loyalty matching `sects_members.json:politics` (`loyal_line: 60`, `break_line: 30`).
#[must_use]
pub fn loyalty_state(loyalty: f64, has_lord: bool) -> &'static str {
    if !has_lord {
        return "independent";
    }
    if loyalty >= 60.0 {
        "loyal"
    } else if loyalty >= 30.0 {
        "restless"
    } else {
        "defiant"
    }
}

/// Baseline diplomatic attitude target between two sects.
#[must_use]
pub fn attitude_target(align_a: &str, align_b: &str, same_region: bool) -> f64 {
    let base = if align_a == align_b {
        20.0
    } else if (align_a == "chinh" && align_b == "ma") || (align_a == "ma" && align_b == "chinh") {
        -30.0
    } else {
        0.0
    };
    base - if same_region { 10.0 } else { 0.0 }
}

/// Moves `current` toward `target` by `speed`, matching v1 rounded `[1.0, 5.0]` steps (`k_a = 0.15`).
#[must_use]
pub fn attitude_step(current: f64, target: f64, speed: f64) -> f64 {
    let d = target - current;
    let ad = d.abs();
    if ad <= 1e-9 {
        return current.clamp(-100.0, 100.0);
    }
    let stp = 5.0_f64.min(ad.min(1.0_f64.max(gmath::round(speed.clamp(0.0, 1.0) * ad))));
    (current + if d > 0.0 { stp } else { -stp }).clamp(-100.0, 100.0)
}

/// Deterministic seasonal drift for surviving loyalist NPCs attached to conquered/fallen sects
/// (`status == "fallen"`, 0 held regions). Mirrors `sect_politics.gd:tick_fallen_loyalist_drift`
/// (Mutation Bug #6, commit `64b8fa496`).
pub fn tick_fallen_loyalist_drift(
    db: &mut WorldDb,
    cfg: &FallenDriftConfig,
    adm_cfg: &AdmissionConfig,
    year: i32,
    season: u32,
    game_seed: u64,
) -> FallenDriftStats {
    let mut stats = FallenDriftStats::default();
    let cur_abs_s = i64::from(year) * 4 + i64::from(season);
    let mut fallen_ids: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("fallen"))
        .map(|(sid, _)| sid)
        .collect();
    if fallen_ids.is_empty() {
        return stats;
    }
    fallen_ids.sort_by(|a, b| a.cmp_numeric(*b));

    let mut held_regions: OrdMap<String, ()> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if let Some(h) = r
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|h| !h.is_empty())
        {
            held_regions.insert(h.to_owned(), ());
        }
    }

    let mut eligible: Vec<(SectId, i64)> = Vec::new();
    for fsid in fallen_ids {
        sanitize_fallen_roster(db, fsid);
        if held_regions.contains_key(&fsid.to_string()) {
            continue;
        }
        let fell_abs = db
            .sects
            .get(fsid)
            .and_then(|s| s.extras.get("fell_abs_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        if fell_abs >= 0 && cur_abs_s <= fell_abs {
            continue;
        }
        eligible.push((fsid, fell_abs));
    }
    if eligible.is_empty() {
        return stats;
    }

    let active_sects: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, _)| sid)
        .collect();
    let mut drift_rng = GodotPcg32::keyed_str(&format!("{game_seed}:fallen_drift:{cur_abs_s}"));

    for (fsid, fell_abs) in eligible {
        let mut loyalists: Vec<PersonId> = db
            .by_sect(fsid)
            .iter()
            .copied()
            .filter(|&pid| {
                db.people.get(pid).is_some_and(|p| {
                    p.alive
                        && !p.is_player
                        && !p.is_beast
                        && p.cast_key.as_deref().unwrap_or("").is_empty()
                })
            })
            .collect();
        if loyalists.is_empty() {
            continue;
        }
        loyalists.sort_by(|a, b| a.cmp_numeric(*b));
        let elapsed = if fell_abs >= 0 {
            (cur_abs_s - fell_abs).max(1)
        } else {
            1
        };
        let season_p =
            (cfg.base_chance + cfg.per_season_step * ((elapsed - 1) as f64)).min(cfg.max_chance);
        let leader_pid = db
            .sects
            .get(fsid)
            .and_then(|s| s.leader_id.as_deref())
            .and_then(crate::demographics::s2_people::fast_parse_person_id);
        let fsid_s = fsid.to_string();

        for pid in loyalists {
            stats.checked += 1;
            let (rank, loc_str) = db
                .people
                .get(pid)
                .map_or((String::new(), String::new()), |p| {
                    (
                        p.sect_rank.clone().unwrap_or_default(),
                        p.location_id.clone().unwrap_or_default(),
                    )
                });
            let mult = if leader_pid == Some(pid) || rank == "tong_chu" {
                cfg.leader_mult
            } else if matches!(
                rank.as_str(),
                "truong_lao" | "thai_thuong" | "retired_head" | "khach_khanh"
            ) {
                cfg.elder_mult
            } else {
                1.0
            };
            let drift_p = (season_p * mult).clamp(0.0, 1.0);
            if f64::from(drift_rng.randf()) >= drift_p {
                stats.stayed += 1;
                continue;
            }

            let dest_opt =
                if !active_sects.is_empty() && f64::from(drift_rng.randf()) < cfg.transfer_share {
                    pick_destination_sect(
                        db,
                        &DestPickCtx {
                            cfg,
                            adm_cfg,
                            pid,
                            fallen_id: fsid,
                            active_sects: &active_sects,
                            loc_str: &loc_str,
                        },
                        &mut drift_rng,
                    )
                } else {
                    None
                };

            let pid_s = pid.to_string();
            if let Some(fs) = db.sects.get_mut(fsid) {
                fs.members.retain(|m| m != &pid_s);
                if fs.leader_id.as_deref() == Some(pid_s.as_str()) {
                    fs.leader_id = None;
                }
            }
            if let Some(p) = db.people.get_mut(pid) {
                p.former_sect_id = Some(fsid_s.clone());
                p.extras.insert(
                    "_sect_transfer_reason".to_owned(),
                    Value::String("sect_fallen".to_owned()),
                );
            }

            if let Some(dest_id) = dest_opt {
                let _ = sync_rank_transition(db, pid, Some(dest_id), Some(&cfg.join_rank));
                let dest_hq = db.sects.get(dest_id).and_then(|s| s.hq_place_id.clone());
                if let Some(p) = db.people.get_mut(pid)
                    && let Some(hq) = dest_hq
                {
                    p.home_id = Some(hq);
                }
                if let Some(dest) = db.sects.get_mut(dest_id)
                    && !dest.members.contains(&pid_s)
                {
                    dest.members.push(pid_s);
                }
                db.mark_hook_dirty(pid);
                stats.transferred += 1;
            } else {
                let _ = sync_rank_transition(db, pid, None, None);
                db.mark_hook_dirty(pid);
                stats.became_loose += 1;
            }
        }
        sanitize_fallen_roster(db, fsid);
    }
    stats
}

struct DestPickCtx<'a> {
    cfg: &'a FallenDriftConfig,
    adm_cfg: &'a AdmissionConfig,
    pid: PersonId,
    fallen_id: SectId,
    active_sects: &'a [SectId],
    loc_str: &'a str,
}

fn pick_destination_sect(
    db: &WorldDb,
    ctx: &DestPickCtx<'_>,
    rng: &mut GodotPcg32,
) -> Option<SectId> {
    let cfg = ctx.cfg;
    let adm_cfg = ctx.adm_cfg;
    let pid = ctx.pid;
    let fallen_id = ctx.fallen_id;
    let active_sects = ctx.active_sects;
    let loc_str = ctx.loc_str;
    let person = db.people.get(pid)?;
    let fallen = db.sects.get(fallen_id)?;
    let fallen_align = fallen.alignment.as_deref().unwrap_or("trung");
    let conquered_by = fallen
        .extras
        .get("conquered_by")
        .and_then(Value::as_str)
        .unwrap_or("");
    let p_rid = parse_prefixed_id("l", loc_str)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.region_id.clone())
        .or_else(|| fallen.region_id.clone())
        .unwrap_or_default();

    let mut cands: Vec<(SectId, f64)> = Vec::new();
    let mut total_w = 0.0;
    for &cid in active_sects {
        if cid == fallen_id {
            continue;
        }
        let Some(cand) = db.sects.get(cid) else {
            continue;
        };
        let skey = format!("{cid}:{pid}");
        if let Some(st) = db.standing.get(&skey)
            && (st.standing <= cfg.hostile_threshold
                || st
                    .extras
                    .get("expelled_from_sect")
                    .and_then(Value::as_bool)
                    .unwrap_or(false))
        {
            continue;
        }
        if !is_no_lean(cand) && !admits_outer(adm_cfg, cand, person) {
            continue;
        }
        let calign = cand.alignment.as_deref().unwrap_or("trung");
        let opp = (fallen_align == "chinh" && calign == "ma")
            || (fallen_align == "ma" && calign == "chinh");
        let mut w = if calign == fallen_align {
            3.0
        } else if opp {
            0.3
        } else {
            1.5
        };
        if !p_rid.is_empty() && cand.region_id.as_deref() == Some(p_rid.as_str()) {
            w += 2.0;
        }
        if !conquered_by.is_empty() && cid.to_string() != conquered_by {
            w += 1.0;
        }
        cands.push((cid, w));
        total_w += w;
    }
    if cands.is_empty() || total_w <= 0.0 {
        return None;
    }
    let roll = f64::from(rng.randf()) * total_w;
    let mut acc = 0.0;
    for &(cid, w) in &cands {
        acc += w;
        if roll <= acc {
            return Some(cid);
        }
    }
    cands.last().map(|c| c.0)
}

/// Runs the `S3_sects` season hook (strengths, attitudes, loyalty, wars, conquest loyalist drift).
pub fn run_s3_sects(
    db: &mut WorldDb,
    cfg: &S3Config,
    sect_realm_counts: &OrdMap<SectId, [usize; 5]>,
    year: i32,
    season: u32,
    game_seed: u64,
    rng: &mut GodotPcg32,
) -> SimResult<S3Outputs> {
    let strength_map = strengths(db, sect_realm_counts);
    // Smooth attitude convergence across active sect pairs.
    let active_ids: Vec<(SectId, String, String, String)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, s)| {
            (
                sid,
                sid.to_string(),
                s.alignment.clone().unwrap_or_else(|| "trung".to_owned()),
                s.region_id.clone().unwrap_or_default(),
            )
        })
        .collect();
    let eco = sect_economy_config_current();
    let borders = compute_great_borders(db, &active_ids);
    update_sect_states_and_dials(
        db,
        &eco,
        &active_ids,
        &strength_map,
        &borders.border_counts,
        DialTickTime {
            year,
            season,
            game_seed,
        },
    );
    tick_attitudes_and_relations(db, cfg, &active_ids, &strength_map, &borders, year, season);
    // Repair any active sect whose head died or became vacant outside `npc_death`.
    let vacant_heads: Vec<SectId> = active_ids
        .iter()
        .filter_map(|(sid, sid_s, _, _)| {
            let leader_ok = db
                .sects
                .get(*sid)
                .and_then(|s| s.leader_id.as_deref())
                .and_then(crate::demographics::s2_people::fast_parse_person_id)
                .is_some_and(|pid| {
                    db.people.get(pid).is_some_and(|p| {
                        p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str())
                    })
                });
            (!leader_ok).then_some(*sid)
        })
        .collect();
    for sid in vacant_heads {
        let _ = crate::sects::succession::force_succession(
            db,
            sid,
            None,
            "leader_vacant_repair",
            year,
            season,
        );
    }
    let (wars_concluded, war_deaths) = crate::sects::wars::resolve_wars_with_stats_cfg_seeded(
        db,
        &eco,
        &strength_map,
        year,
        season,
        game_seed,
        rng,
    )?;
    // Deterministic AI sect war declaration honoring great status, shared borders, dials,
    // attitude, and cooldowns (0 session.rng draws, `RC15-3B-P2-05`).
    maybe_declare_ai_war(
        db,
        &active_ids,
        &strength_map,
        &borders,
        year,
        season,
        game_seed,
    );
    let drift = tick_fallen_loyalist_drift(db, &cfg.drift, &cfg.admission, year, season, game_seed);
    Ok(S3Outputs {
        wars_concluded,
        war_deaths,
        drift,
    })
}

#[derive(Clone, Copy)]
struct DialTickTime {
    year: i32,
    season: u32,
    game_seed: u64,
}

fn update_sect_states_and_dials(
    db: &mut WorldDb,
    eco: &SectEconomyConfig,
    active_ids: &[(SectId, String, String, String)],
    strength_map: &OrdMap<SectId, f64>,
    border_counts: &OrdMap<(u32, u32), i64>,
    time: DialTickTime,
) {
    let DialTickTime {
        year,
        season,
        game_seed,
    } = time;
    use serde_json::Map;
    const RESERVE_MULT: f64 = 2.0;
    const DIAL_KEYS: [&str; 5] = [
        "tax",
        "expansion",
        "openness",
        "war_readiness",
        "recruitment",
    ];
    let abs_season = i64::from(year) * 4 + i64::from(season);
    let collapse_s = eco.collapse_seasons.max(1);
    let stipends = db.ledger.stipends_by_sect().clone();
    let great_ids: Vec<(SectId, String)> = active_ids
        .iter()
        .filter(|(sid, _, _, _)| {
            db.sects
                .get(*sid)
                .is_some_and(|s| s.kind.as_deref() == Some("great"))
        })
        .map(|(sid, s, _, _)| (*sid, s.clone()))
        .collect();
    for (sid, sid_s, _, _) in active_ids {
        let tr = db.ledger.balance(&sim_state::Holder::Sect(*sid)).max(0.0);
        let st_v = stipends.get(sid_s).copied().unwrap_or(0.0);
        let Some((next_state, leader_pulls, max_step, needs_halved)) =
            db.sects.get(*sid).map(|s| {
                let fell = s
                    .track_trouble
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|tt| tt.values().any(|v| v.as_i64().unwrap_or(0) > 0));
                let cash_costs = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
                let sf_prev = s.strained_for.as_ref().and_then(Value::as_i64).unwrap_or(0);
                let ns = if tr < st_v {
                    if sf_prev + 1 >= collapse_s {
                        "collapsing"
                    } else {
                        "strained"
                    }
                } else if tr >= RESERVE_MULT * (st_v + cash_costs) && !fell {
                    "thriving"
                } else {
                    "steady"
                };
                let (lp, ms, nh) =
                    politics_relations::leader_dial_pulls(db, s, ns, abs_season, game_seed);
                (ns, lp, ms, nh)
            })
        else {
            continue;
        };
        let Some(s) = db.sects.get_mut(*sid) else {
            continue;
        };
        if tr < st_v {
            let sf = s.strained_for.as_ref().and_then(Value::as_i64).unwrap_or(0) + 1;
            s.strained_for = Some(Value::from(sf));
        } else {
            s.strained_for = Some(Value::from(0_i64));
        }
        s.state = Some(next_state.to_owned());

        let is_ck = s.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper");
        let at_war = s
            .wars
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|w| !w.is_empty());
        let feuds = s
            .relation
            .as_ref()
            .and_then(Value::as_object)
            .map_or(0_i64, |r| {
                r.values().filter(|v| v.as_str() == Some("feud")).count() as i64
            });
        let mut needs = [0_i64, 0, 0, feuds, 0];
        if matches!(next_state, "strained" | "collapsing") {
            needs[0] += 2;
            needs[2] -= 1;
        } else if next_state == "thriving" {
            needs[0] -= 1;
        }
        if at_war {
            needs[2] -= 1;
            needs[3] += 2;
            needs[1] -= 2;
        }
        // Match `sect_politics.gd:992-998` (`RC6-03-P2-22`): expansion gain requires a shared border.
        if next_state == "thriving" && s.kind.as_deref() == Some("great") && !is_ck {
            let my_s = strength_map.get(sid).copied().unwrap_or(0.0);
            if great_ids.iter().any(|(oid, _)| {
                oid != sid
                    && strength_map.get(oid).copied().unwrap_or(0.0) * 1.5 < my_s
                    && border_counts
                        .get(&(sid.get(), oid.get()))
                        .copied()
                        .unwrap_or(0)
                        > 0
            }) {
                needs[1] += 1;
            }
        }
        let mut dials = match s.dials.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let mut expired_bias: Vec<String> = Vec::new();
        for (di, dk) in DIAL_KEYS.iter().enumerate() {
            let mut nd = needs[di].clamp(-2, 2);
            if needs_halved {
                nd /= 2;
            }
            let mut bias_pull = 0.0_f64;
            if let Some(Value::Object(db_map)) = s.extras.get("dial_bias")
                && let Some(Value::Object(b_entry)) = db_map.get(*dk)
            {
                let exp_s = b_entry
                    .get("expires_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-1);
                if exp_s < 0 || abs_season < exp_s {
                    bias_pull = b_entry.get("dir").and_then(Value::as_f64).unwrap_or(0.0);
                } else {
                    expired_bias.push((*dk).to_owned());
                }
            }
            let pull = leader_pulls[di] + bias_pull;
            let cap_hi = if is_ck && di == 1 { 1 } else { 4 };
            // Match `sect_politics.gd:1040-1046` (`RC6-03-P0-05`): converge toward `2 + nd + round(pull)`.
            let tgt = (2 + nd + gmath::round(pull) as i64).clamp(0, cap_hi);
            let cur = dials.get(*dk).and_then(Value::as_i64).unwrap_or(2);
            let diff = tgt - cur;
            let mut next = cur + diff.signum() * diff.abs().min(max_step);
            if is_ck && di == 1 {
                next = next.min(1);
            }
            dials.insert((*dk).to_owned(), Value::from(next));
        }
        if !expired_bias.is_empty() {
            let empty_after = if let Some(Value::Object(db_map)) = s.extras.get_mut("dial_bias") {
                for ek in expired_bias {
                    db_map.remove(&ek);
                }
                db_map.is_empty()
            } else {
                false
            };
            if empty_after {
                s.extras.shift_remove("dial_bias");
            }
        }
        s.dials = Some(Value::Object(dials));
    }
}
