//! `S3_sects` seasonal politics: strengths, attitudes, loyalty, wars, and conquest loyalist drift.
//!
//! Mirrors `src/gameplay/sects/sect_politics.gd` including `tick_fallen_loyalist_drift`
//! (Mutation Bug #6, commit `64b8fa496`).

use serde_json::{Map, Value};
use sim_core::{GodotPcg32, OrdMap, PersonId, SectId, SimResult};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::demographics::{AdmissionConfig, admits_outer, is_no_lean};
use crate::sects::members::sync_rank_transition;
use crate::sects::wars::{resolve_wars, sanitize_fallen_roster};

/// Default base probability that a fallen sect loyalist drifts per season.
pub const FALLEN_DRIFT_BASE_CHANCE: f64 = 0.08;
/// Additional drift probability per elapsed season after conquest fall.
pub const FALLEN_DRIFT_PER_SEASON_STEP: f64 = 0.02;
/// Maximum seasonal drift probability.
pub const FALLEN_DRIFT_MAX_CHANCE: f64 = 0.55;
/// Share of drifting loyalists transferring to a compatible active sect vs becoming loose.
pub const FALLEN_DRIFT_TRANSFER_SHARE: f64 = 0.55;
/// Drift probability multiplier for fallen sect leader.
pub const FALLEN_DRIFT_LEADER_MULT: f64 = 0.45;
/// Drift probability multiplier for fallen sect elders.
pub const FALLEN_DRIFT_ELDER_MULT: f64 = 0.70;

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
    pub drift: FallenDriftStats,
}

/// Computes strength scores for all active sects from realm-bucket headcounts.
#[must_use]
pub fn strengths(
    db: &WorldDb,
    sect_realm_counts: &OrdMap<SectId, [usize; 5]>,
) -> OrdMap<SectId, f64> {
    const WEIGHTS: [f64; 5] = [1.0, 4.0, 16.0, 64.0, 256.0];
    let mut out = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let counts = sect_realm_counts.get(&sid).copied().unwrap_or([0; 5]);
        let mut total = 1.0;
        for (c, w) in counts.iter().zip(WEIGHTS.iter()) {
            total += (*c as f64) * *w;
        }
        out.insert(sid, total);
    }
    out
}

/// Classifies vassal loyalty (`"loyal"`, `"wavering"`, `"restive"`, `"rebellious"`).
#[must_use]
pub fn loyalty_state(loyalty: f64, has_lord: bool) -> &'static str {
    if !has_lord {
        return "independent";
    }
    if loyalty >= 70.0 {
        "loyal"
    } else if loyalty >= 45.0 {
        "wavering"
    } else if loyalty >= 25.0 {
        "restive"
    } else {
        "rebellious"
    }
}

/// Baseline diplomatic attitude target between two sects.
#[must_use]
pub fn attitude_target(align_a: &str, align_b: &str, same_region: bool) -> f64 {
    let base = if align_a == align_b {
        20.0
    } else if (align_a == "chinh" && align_b == "ma") || (align_a == "ma" && align_b == "chinh") {
        -35.0
    } else {
        0.0
    };
    base - if same_region { 10.0 } else { 0.0 }
}

/// Moves `current` toward `target` by `speed`.
#[must_use]
pub fn attitude_step(current: f64, target: f64, speed: f64) -> f64 {
    (current + (target - current) * speed.clamp(0.0, 1.0)).clamp(-100.0, 100.0)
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
            .and_then(|s| s.extras.get(&"fell_abs_season".to_owned()))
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
        let leader_id = db.sects.get(fsid).and_then(|s| s.leader_id.clone());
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
            let mult =
                if leader_id.as_deref() == Some(pid.to_string().as_str()) || rank == "tong_chu" {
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
                p.extras
                    .insert("former_sect_id".to_owned(), Value::String(fsid_s.clone()));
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
        .get(&"conquered_by".to_owned())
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
                    .get(&"expelled_from_sect".to_owned())
                    .and_then(Value::as_bool)
                    .unwrap_or(false))
        {
            continue;
        }
        if person.linh_can.is_some() && !is_no_lean(cand) && !admits_outer(adm_cfg, cand, person) {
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
    for (aid, _, a_align, a_reg) in &active_ids {
        let Some(sa) = db.sects.get_mut(*aid) else {
            continue;
        };
        let att_val = sa.attitude.get_or_insert_with(|| Value::Object(Map::new()));
        if !att_val.is_object() {
            *att_val = Value::Object(Map::new());
        }
        if let Some(att) = att_val.as_object_mut() {
            for (bid, bs, b_align, b_reg) in &active_ids {
                if aid == bid {
                    continue;
                }
                let cur = att.get(bs).and_then(Value::as_f64).unwrap_or(0.0);
                let tgt = attitude_target(a_align, b_align, !a_reg.is_empty() && a_reg == b_reg);
                let next = attitude_step(cur, tgt, cfg.attitude_speed);
                if let Some(slot) = att.get_mut(bs) {
                    *slot = Value::from(next);
                } else {
                    att.insert(bs.clone(), Value::from(next));
                }
            }
        }
        let has_lord = sa.lord_id.as_deref().is_some_and(|l| !l.is_empty());
        let loy = sa.loyalty.unwrap_or(50.0);
        sa.loyalty_state = Some(Value::String(loyalty_state(loy, has_lord).to_owned()));
    }
    let wars_concluded = resolve_wars(db, &strength_map, year, season, rng)?;
    // Deterministic AI sect war declaration after the scripted opening era (zero `session.rng` draws).
    if active_ids.len() >= 10 && year >= 1250 {
        maybe_declare_ai_war(db, &active_ids, year, season, game_seed);
    }
    let drift = tick_fallen_loyalist_drift(db, &cfg.drift, &cfg.admission, year, season, game_seed);
    Ok(S3Outputs {
        wars_concluded,
        drift,
    })
}

fn maybe_declare_ai_war(
    db: &mut WorldDb,
    active_ids: &[(SectId, String, String, String)],
    year: i32,
    season: u32,
    game_seed: u64,
) {
    use crate::sects::wars::{WarRecord, open_war};
    let active_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get(&"wars".to_owned()))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    if active_wars >= 1 {
        return;
    }
    let last_global = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get(&"last_ai_war_year".to_owned()))
        .and_then(Value::as_i64)
        .unwrap_or(-9999);
    if i64::from(year) - last_global < 9 {
        return;
    }
    let mut lrng = GodotPcg32::keyed(game_seed, &format!("s3_ai_war:{year}:{season}"));
    if f64::from(lrng.randf()) >= 0.08 {
        return;
    }
    let mut pairs: Vec<(SectId, SectId)> = Vec::new();
    for (aid, _, _, _) in active_ids {
        let Some(sa) = db.sects.get(*aid) else {
            continue;
        };
        if sa.regions.is_empty() {
            continue;
        }
        let Some(att) = sa.attitude.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (bid, bs, _, _) in active_ids {
            if aid == bid {
                continue;
            }
            if db.sects.get(*bid).is_none_or(|sb| sb.regions.is_empty()) {
                continue;
            }
            let score = att.get(bs).and_then(Value::as_f64).unwrap_or(0.0);
            if score > -18.0 {
                continue;
            }
            let cooldown_key = format!("last_war_year:{bs}");
            let last_y = sa
                .extras
                .get(&cooldown_key)
                .and_then(Value::as_i64)
                .unwrap_or(-9999);
            if i64::from(year) - last_y < 35 {
                continue;
            }
            pairs.push((*aid, *bid));
        }
    }
    if pairs.is_empty() {
        return;
    }
    let (attacker, defender) = pairs[lrng.rand_bounded(pairs.len() as u32) as usize];
    let target_region = db
        .sects
        .get(defender)
        .and_then(|s| s.regions.first().cloned());
    if let Some(sa) = db.sects.get_mut(attacker) {
        sa.extras.insert(
            format!("last_war_year:{defender}"),
            Value::from(i64::from(year)),
        );
    }
    db.world
        .w_wars
        .get_or_insert_with(Default::default)
        .insert("last_ai_war_year".to_owned(), Value::from(i64::from(year)));
    open_war(
        db,
        &WarRecord {
            attacker,
            defender,
            goal: "territory".to_owned(),
            target_region,
            warscore: 0,
            goal_threshold: 60,
            started_year: year,
            started_season: season,
        },
    );
}
