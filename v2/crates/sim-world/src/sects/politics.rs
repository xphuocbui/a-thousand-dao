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

/// Classifies vassal loyalty matching `sects_members.json:politics` (`loyal_line: 60`, `break_line: 30`).
#[must_use]
pub fn loyalty_state(loyalty: f64, has_lord: bool) -> &'static str {
    if !has_lord {
        return "independent";
    }
    if loyalty >= 60.0 {
        "loyal"
    } else if loyalty >= 45.0 {
        "restless"
    } else if loyalty >= 30.0 {
        "defiant"
    } else {
        "rebelling"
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
    let mut lord_tax: OrdMap<String, f64> = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() == Some("active") {
            let t = s
                .dials
                .as_ref()
                .and_then(|d| d.get("tax"))
                .and_then(Value::as_f64)
                .unwrap_or(2.0);
            lord_tax.insert(sid.to_string(), t);
        }
    }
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
        let lord_opt = sa.lord_id.as_deref().filter(|l| !l.is_empty());
        let has_lord = lord_opt.is_some();
        let mut loy = sa.loyalty.unwrap_or(50.0);
        if let Some(lid) = lord_opt {
            let tax_dial = lord_tax.get(&lid.to_owned()).copied().unwrap_or(2.0);
            let tax_delta = (2.0 - tax_dial) * 2.0;
            let rest_pull = (50.0 - loy) * 0.05;
            loy = (loy + tax_delta + rest_pull).clamp(0.0, 100.0);
            sa.loyalty = Some(loy);
        }
        sa.loyalty_state = Some(Value::String(loyalty_state(loy, has_lord).to_owned()));
    }
    // Repair any active sect whose head died or became vacant outside `npc_death`.
    let vacant_heads: Vec<SectId> = active_ids
        .iter()
        .filter_map(|(sid, _, _, _)| {
            let leader_alive = db
                .sects
                .get(*sid)
                .and_then(|s| s.leader_id.as_deref())
                .and_then(|l| l.parse::<PersonId>().ok())
                .is_some_and(|pid| db.people.get(pid).is_some_and(|p| p.alive));
            (!leader_alive).then_some(*sid)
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
    let wars_concluded = resolve_wars(db, &strength_map, year, season, rng)?;
    tick_expired_truces(db, &active_ids);
    // Deterministic AI sect war declaration honoring dials, attitude, and cooldowns (0 session.rng draws).
    if active_ids.len() >= 10 {
        maybe_declare_ai_war(db, &active_ids, year, season, game_seed);
    }
    let drift = tick_fallen_loyalist_drift(db, &cfg.drift, &cfg.admission, year, season, game_seed);
    Ok(S3Outputs {
        wars_concluded,
        drift,
    })
}

/// Decrements active `"truce"` timers each season and restores `"peace"` on expiry
/// (matching v1 `sect_politics.gd:1367`).
fn tick_expired_truces(db: &mut WorldDb, active_ids: &[(SectId, String, String, String)]) {
    let mut expired_pairs: Vec<(SectId, SectId, String, String)> = Vec::new();
    for i in 0..active_ids.len() {
        let (aid, ref a_s, _, _) = active_ids[i];
        let Some(sa) = db.sects.get(aid) else {
            continue;
        };
        let Some(rel_obj) = sa.relation.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (bid, b_s, _, _) in active_ids.iter().skip(i + 1) {
            if rel_obj.get(b_s).and_then(Value::as_str) != Some("truce") {
                continue;
            }
            expired_pairs.push((aid, *bid, a_s.clone(), b_s.clone()));
        }
    }
    for (aid, bid, a_s, b_s) in expired_pairs {
        let left = db
            .sects
            .get(aid)
            .and_then(|s| s.truce.as_ref())
            .and_then(Value::as_object)
            .and_then(|t| t.get(&b_s))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            - 1;
        if left <= 0 {
            if let Some(sa) = db.sects.get_mut(aid) {
                if let Some(Value::Object(rel)) = sa.relation.as_mut() {
                    rel.insert(b_s.clone(), Value::String("peace".to_owned()));
                }
                if let Some(Value::Object(tr)) = sa.truce.as_mut() {
                    tr.remove(&b_s);
                }
            }
            if let Some(sb) = db.sects.get_mut(bid) {
                if let Some(Value::Object(rel)) = sb.relation.as_mut() {
                    rel.insert(a_s.clone(), Value::String("peace".to_owned()));
                }
                if let Some(Value::Object(tr)) = sb.truce.as_mut() {
                    tr.remove(&a_s);
                }
            }
        } else {
            if let Some(sa) = db.sects.get_mut(aid) {
                let mut tr = match sa.truce.take() {
                    Some(Value::Object(tm)) => tm,
                    _ => Map::new(),
                };
                tr.insert(b_s, Value::from(left));
                sa.truce = Some(Value::Object(tr));
            }
            if let Some(sb) = db.sects.get_mut(bid) {
                let mut tr = match sb.truce.take() {
                    Some(Value::Object(tm)) => tm,
                    _ => Map::new(),
                };
                tr.insert(a_s, Value::from(left));
                sb.truce = Some(Value::Object(tr));
            }
        }
    }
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
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    if active_wars >= 3 {
        return;
    }
    let last_global = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("last_ai_war_year"))
        .and_then(Value::as_i64)
        .unwrap_or(-9999);
    // Space organic AI wars (~1 every 10–12y = ~4–5 wars per 50y window) so every 50y window
    // stays centered inside the 12..=28 auto-pause band while keeping late decades active.
    if i64::from(year) - last_global < 10 {
        return;
    }
    let mut lrng = GodotPcg32::keyed(game_seed, &format!("s3_ai_war:{year}:{season}"));
    if f64::from(lrng.randf()) >= 0.30 {
        return;
    }
    // Count real held regions from `db.regions` (source of truth for `check_fall`).
    let mut held_reg_counts: OrdMap<String, usize> = OrdMap::new();
    for (_, reg) in db.regions.iter() {
        if let Some(h) = reg.holder.as_ref().and_then(Value::as_str)
            && !h.is_empty()
        {
            let prev = held_reg_counts.get(h).copied().unwrap_or(0);
            held_reg_counts.insert(h.to_owned(), prev + 1);
        }
    }
    let mut pairs: Vec<(SectId, SectId, String, i64)> = Vec::new();
    let mut fallback_pairs: Vec<(SectId, SectId, String, i64)> = Vec::new();
    for (aid, a_s, _, a_reg) in active_ids {
        let Some(sa) = db.sects.get(*aid) else {
            continue;
        };
        if held_reg_counts.get(a_s.as_str()).copied().unwrap_or(0) == 0 {
            continue;
        }
        // Respect compact_keeper no_conquest_wars doctrine and war_readiness dial.
        if sa.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper") {
            continue;
        }
        let war_ready = sa
            .dials
            .as_ref()
            .and_then(|d| d.get("war_readiness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        let Some(att) = sa.attitude.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (bid, bs, _, b_reg) in active_ids {
            if aid == bid {
                continue;
            }
            let Some(sb) = db.sects.get(*bid) else {
                continue;
            };
            let b_regs = held_reg_counts.get(bs.as_str()).copied().unwrap_or(0);
            if b_regs == 0 {
                continue;
            }
            let rel = sa
                .relation
                .as_ref()
                .and_then(|r| r.get(bs))
                .and_then(Value::as_str)
                .unwrap_or("");
            if rel == "war" || rel == "truce" || rel == "pact" {
                continue;
            }
            let cooldown_key_a = format!("last_war_year:{bs}");
            let cooldown_key_b = format!("last_war_year:{a_s}");
            let last_y = sa
                .extras
                .get(&cooldown_key_a)
                .and_then(Value::as_i64)
                .unwrap_or(-9999)
                .max(
                    sb.extras
                        .get(&cooldown_key_b)
                        .and_then(Value::as_i64)
                        .unwrap_or(-9999),
                );
            // Enforce symmetric 60-year pair cooldown so rivalries spread across all active sects
            // instead of re-declaring the same pair repeatedly.
            if i64::from(year) - last_y < 60 {
                continue;
            }
            let score = att.get(bs).and_then(Value::as_f64).unwrap_or(0.0);
            let min_att = if war_ready >= 3 { -15.0 } else { -28.0 };
            let (goal, thresh) = if b_regs <= 1 && sb.kind.as_deref() != Some("great") {
                if sb.lord_id.as_deref().is_some_and(|l| !l.is_empty()) {
                    ("compact_enforce".to_owned(), 40)
                } else {
                    ("vassal".to_owned(), 44)
                }
            } else {
                ("region".to_owned(), 68)
            };
            if score <= min_att {
                pairs.push((*aid, *bid, goal, thresh));
            } else if (!a_reg.is_empty() && a_reg == b_reg && score <= 10.0) || score <= 0.0 {
                // Regional border/hegemony rivalry keeps later eras alive once initial
                // aligned rivalries settle into vassals or truces.
                fallback_pairs.push((*aid, *bid, "compact_enforce".to_owned(), 45));
            }
        }
    }
    let is_unfought = |a: SectId, b: SectId| {
        let ka = format!("last_war_year:{b}");
        let kb = format!("last_war_year:{a}");
        !db.sects.get(a).is_some_and(|s| s.extras.contains_key(&ka))
            && !db.sects.get(b).is_some_and(|s| s.extras.contains_key(&kb))
    };
    // Prefer fresh (never-fought) pairs across hostile rivalries first, then regional rivalries,
    // before ever re-declaring an old pair after the 60-year symmetric cooldown.
    let fresh_hostile: Vec<(SectId, SectId, String, i64)> = pairs
        .iter()
        .filter(|(a, b, _, _)| is_unfought(*a, *b))
        .cloned()
        .collect();
    let fresh_rival: Vec<(SectId, SectId, String, i64)> = if fresh_hostile.is_empty() {
        fallback_pairs
            .iter()
            .filter(|(a, b, _, _)| is_unfought(*a, *b))
            .cloned()
            .collect()
    } else {
        Vec::new()
    };
    let pool = if !fresh_hostile.is_empty() {
        fresh_hostile.as_slice()
    } else if !fresh_rival.is_empty() {
        fresh_rival.as_slice()
    } else if !pairs.is_empty() {
        pairs.as_slice()
    } else {
        fallback_pairs.as_slice()
    };
    if pool.is_empty() {
        return;
    }
    let (attacker, defender, goal, goal_threshold) =
        pool[lrng.rand_bounded(pool.len() as u32) as usize].clone();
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
    if let Some(sb) = db.sects.get_mut(defender) {
        sb.extras.insert(
            format!("last_war_year:{attacker}"),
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
            goal,
            target_region,
            warscore: 0,
            goal_threshold,
            started_year: year,
            started_season: season,
        },
    );
}
