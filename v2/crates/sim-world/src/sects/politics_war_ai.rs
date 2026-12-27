//! Truce expiry ticking and AI war declaration helpers for `sects::politics`.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, OrdMap, PlaceId, SectId};
use sim_data::SectRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::politics_relations::GreatBorders;
use crate::demographics::s2_people::{fast_parse_province_id, fast_parse_region_id};

const COMPACT_INTERVENE_ODDS: f64 = 1.15;
const COMPACT_INTERVENE_BREACH: f64 = 2.0;
const COMPACT_INTERVENE_ACTIVE_WS: f64 = 15.0;
const COMPACT_ENFORCE_THRESHOLD: i64 = 36;
const BREACH_ON_DECLARE_WEAKER: f64 = 1.0;
const CAPITAL_SEAT_STRENGTH_RATIO: f64 = 0.65;

type WarCandidate = (SectId, SectId, String, i64, Option<String>);

fn has_active_war_pair(db: &WorldDb, a_s: &str, b_s: &str) -> bool {
    db.world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                (wa == a_s && wd == b_s) || (wa == b_s && wd == a_s)
            })
        })
}

fn sect_region_id<'a>(db: &'a WorldDb, sect: &'a SectRecord) -> Option<&'a str> {
    sect.region_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            sect.hq_place_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .and_then(|h| parse_prefixed_id::<PlaceId>("l", h))
                .and_then(|pl| db.places.get(pl))
                .and_then(|p| p.region_id.as_deref())
                .filter(|s| !s.is_empty())
        })
}

fn prior_war_count(db: &WorldDb, sa: &SectRecord, sb: &SectRecord, a_s: &str, bs: &str) -> i64 {
    let mut cnt = 0_i64;
    if let Some(wc) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("war_count"))
        .and_then(Value::as_object)
    {
        let (lo, hi) = if a_s <= bs { (a_s, bs) } else { (bs, a_s) };
        for key in [
            format!("{lo}:{hi}"),
            format!("{a_s}:{bs}"),
            format!("{bs}:{a_s}"),
        ] {
            if let Some(v) = wc.get(&key).and_then(Value::as_i64) {
                cnt = cnt.max(v);
            }
        }
    }
    if let Some(arr) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        let hist = arr
            .iter()
            .filter(|w| {
                let wa = w.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = w.get("d").and_then(Value::as_str).unwrap_or("");
                (wa == a_s && wd == bs) || (wa == bs && wd == a_s)
            })
            .count() as i64;
        cnt = cnt.max(hist);
    }
    if cnt == 0
        && (sa.extras.contains_key(&format!("last_war_year:{bs}"))
            || sb.extras.contains_key(&format!("last_war_year:{a_s}")))
    {
        cnt = 1;
    }
    cnt
}

fn build_region_adjacency(db: &WorldDb) -> OrdMap<String, Vec<String>> {
    let mut adj: OrdMap<String, Vec<String>> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        let Some(rid_a) = fast_parse_region_id(&prov.region_id) else {
            continue;
        };
        let ra_s = rid_a.to_string();
        for nb in &prov.neighbours {
            let Some(np_id) = fast_parse_province_id(&nb.province) else {
                continue;
            };
            let Some(nprov) = db.provinces.get(np_id) else {
                continue;
            };
            let Some(rid_b) = fast_parse_region_id(&nprov.region_id) else {
                continue;
            };
            if rid_a == rid_b {
                continue;
            }
            let rb_s = rid_b.to_string();
            for (from, to) in [(&ra_s, &rb_s), (&rb_s, &ra_s)] {
                if let Some(list) = adj.get_mut(from) {
                    if !list.contains(to) {
                        list.push(to.clone());
                    }
                } else {
                    adj.insert(from.clone(), vec![to.clone()]);
                }
            }
        }
    }
    for (_, list) in adj.iter_mut() {
        list.sort();
    }
    adj
}

fn minor_inside_or_bordering(
    db: &WorldDb,
    sa: &SectRecord,
    sb: &SectRecord,
    held_a: &[String],
    region_adj: &OrdMap<String, Vec<String>>,
) -> bool {
    let Some(minor_rid) = sect_region_id(db, sb) else {
        return false;
    };
    let in_a = |rid: &str| held_a.iter().any(|r| r == rid) || sa.regions.iter().any(|r| r == rid);
    if in_a(minor_rid) {
        return true;
    }
    region_adj
        .get(minor_rid)
        .is_some_and(|nbs| nbs.iter().any(|nb| in_a(nb)))
}

/// 3-tier Great-Sect war goal selector mirroring oracle `sect_politics_fast.gd:607-666`:
/// Tier 1 `"region"` (68, with `seat_rid` capital protection unless `sb_str < 0.65 * s0`),
/// Tier 2 `"vassal"` (44, active border vassal of defender),
/// Tier 3 `"site"` (36, highest-value border resource site held by defender),
/// falling back to `"border_clash"` (36).
fn select_great_war_goal(
    db: &WorldDb,
    sb: &SectRecord,
    bs: &str,
    sb_str: f64,
    exp_d: f64,
    prior_wars: i64,
    border_regs: &[String],
) -> (String, i64, Option<String>) {
    if (exp_d >= 3.0 || (prior_wars >= 1 && exp_d >= 2.0)) && !border_regs.is_empty() {
        let seat_rid = sect_region_id(db, sb).unwrap_or("");
        let sb_s0 = sb.s0.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
        let seat_vulnerable = sb_str < CAPITAL_SEAT_STRENGTH_RATIO * sb_s0;
        for rid in border_regs {
            if rid != seat_rid || seat_vulnerable {
                return ("region".to_owned(), 68, Some(rid.clone()));
            }
        }
    }
    if (exp_d >= 2.0 || prior_wars >= 1) && !border_regs.is_empty() {
        for (vsid, v) in db.sects.iter() {
            if v.status.as_deref() == Some("active")
                && v.kind.as_deref() != Some("great")
                && v.lord_id.as_deref() == Some(bs)
                && sect_region_id(db, v).is_some_and(|vr| border_regs.iter().any(|br| br == vr))
            {
                return ("vassal".to_owned(), 44, Some(vsid.to_string()));
            }
        }
    }
    if !border_regs.is_empty() {
        let cat = crate::economy::goods::goods_catalogue();
        let mut best_pid: Option<String> = None;
        let mut best_v = -1.0_f64;
        for (_, pl) in db.places.iter() {
            if !pl
                .region_id
                .as_deref()
                .is_some_and(|pr| border_regs.iter().any(|br| br == pr))
            {
                continue;
            }
            let pl_holder = pl
                .holder
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    pl.territory
                        .as_ref()
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                });
            if pl_holder != Some(bs) {
                continue;
            }
            let Some(psite) = pl.site.as_ref().and_then(Value::as_object) else {
                continue;
            };
            let last_out = psite
                .get("last_output")
                .and_then(Value::as_f64)
                .or_else(|| psite.get("base_output").and_then(Value::as_f64))
                .unwrap_or(0.0);
            let res_id = psite.get("resource").and_then(Value::as_str).unwrap_or("");
            let unit_val = cat
                .and_then(|c| c.good(res_id))
                .map_or(1.0, |g| g.unit_value);
            let val = last_out * unit_val;
            if val > best_v {
                best_v = val;
                best_pid = Some(pl.id.clone());
            }
        }
        if let Some(pid) = best_pid {
            return ("site".to_owned(), 36, Some(pid));
        }
    }
    ("border_clash".to_owned(), 36, border_regs.first().cloned())
}

fn sect_has_active_war(db: &WorldDb, sid: SectId, sid_s: &str) -> bool {
    let in_world_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                v.get("status").and_then(Value::as_str) != Some("ended")
                    && (v.get("a").and_then(Value::as_str) == Some(sid_s)
                        || v.get("d").and_then(Value::as_str) == Some(sid_s))
            })
        });
    if in_world_wars {
        return true;
    }
    db.sects
        .get(sid)
        .and_then(|s| s.wars.as_ref())
        .is_some_and(|w| match w {
            Value::Array(arr) => !arr.is_empty(),
            Value::Object(map) => !map.is_empty(),
            _ => false,
        })
}

/// Runs `compact_keeper` enforcement independently of the organic AI war cap, 10-year global
/// cooldown, 0.30 RNG gate, 60-year pair cooldown, and candidate pool (`sect_politics.gd:2636-2745`,
/// `RC19-3A-03`). Never stamps `last_ai_war_year`.
fn maybe_compact_enforce(
    db: &mut WorldDb,
    active_ids: &[(SectId, String, String, String)],
    strength_map: &OrdMap<SectId, f64>,
    borders: &GreatBorders,
    year: i32,
    season: u32,
) {
    use crate::sects::wars::{WarRecord, goal_kind_of, open_war_with_backer, war_defense_mult_for};

    let mut active_conquerors: BTreeSet<u32> = BTreeSet::new();
    if let Some(arr) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        for w in arr {
            if w.get("_forced_truce")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || w.get("status").and_then(Value::as_str) == Some("ended")
            {
                continue;
            }
            if !matches!(goal_kind_of(w), "site" | "vassal" | "region") {
                continue;
            }
            let ws = w
                .get("warscore")
                .or_else(|| w.get("ws"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if ws < COMPACT_INTERVENE_ACTIVE_WS {
                continue;
            }
            let (Some(wa), Some(wd)) = (
                w.get("a")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<SectId>().ok()),
                w.get("d")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<SectId>().ok()),
            ) else {
                continue;
            };
            let both_great = db.sects.get(wa).is_some_and(|s| {
                s.status.as_deref() == Some("active") && s.kind.as_deref() == Some("great")
            }) && db.sects.get(wd).is_some_and(|s| {
                s.status.as_deref() == Some("active") && s.kind.as_deref() == Some("great")
            });
            if !both_great {
                continue;
            }
            let wa_str = strength_map.get(&wa).copied().unwrap_or(0.0);
            let wd_str = strength_map.get(&wd).copied().unwrap_or(0.0);
            if wd_str < wa_str {
                active_conquerors.insert(wa.get());
            }
        }
    }

    for (aid, a_s, _, _) in active_ids {
        let Some(sa) = db.sects.get(*aid) else {
            continue;
        };
        if sa.kind.as_deref() != Some("great")
            || sa.doctrine.as_ref().and_then(Value::as_str) != Some("compact_keeper")
            || sa.lord_id.as_deref().is_some_and(|l| !l.is_empty())
            || !matches!(
                sa.state.as_deref().unwrap_or("steady"),
                "thriving" | "steady"
            )
            || sect_has_active_war(db, *aid, a_s)
        {
            continue;
        }
        let sk = strength_map.get(aid).copied().unwrap_or(0.0);
        if sk <= 0.0 {
            continue;
        }
        let mut best: Option<(SectId, String, f64, bool, f64)> = None;
        for (bid, bs, _, _) in active_ids {
            if aid == bid {
                continue;
            }
            let Some(sb) = db.sects.get(*bid) else {
                continue;
            };
            if sb.kind.as_deref() != Some("great")
                || sb.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper")
            {
                continue;
            }
            let rel_ab = sa
                .relation
                .as_ref()
                .and_then(|r| r.get(bs))
                .and_then(Value::as_str)
                .unwrap_or("peace");
            let rel_ba = sb
                .relation
                .as_ref()
                .and_then(|r| r.get(a_s))
                .and_then(Value::as_str)
                .unwrap_or("peace");
            if matches!(rel_ab, "war" | "truce")
                || matches!(rel_ba, "war" | "truce")
                || has_active_war_pair(db, a_s, bs)
            {
                continue;
            }
            let br = sb.compact_breach.unwrap_or(0.0);
            let is_act = active_conquerors.contains(&bid.get());
            if br < COMPACT_INTERVENE_BREACH && !is_act {
                continue;
            }
            let sb_str = strength_map.get(bid).copied().unwrap_or(0.0);
            let eff_def = sb_str * war_defense_mult_for(db, *bid, None, "compact_enforce");
            if sb_str > 0.0 && sk < eff_def * COMPACT_INTERVENE_ODDS {
                continue;
            }
            let better = match &best {
                None => true,
                Some((_, best_bs, best_br, best_act, best_so)) => {
                    br > *best_br + 1e-9
                        || ((br - *best_br).abs() <= 1e-9
                            && ((is_act && !*best_act)
                                || (is_act == *best_act
                                    && (eff_def < *best_so - 1e-9
                                        || ((eff_def - *best_so).abs() <= 1e-9
                                            && bs.as_str() < best_bs.as_str())))))
                }
            };
            if better {
                best = Some((*bid, bs.clone(), br, is_act, eff_def));
            }
        }
        if let Some((target_id, target_s, _, _, _)) = best {
            let tgt = borders
                .border_regions
                .get(&(aid.get(), target_id.get()))
                .and_then(|v| v.first().cloned())
                .or(Some(target_s));
            let _ = open_war_with_backer(
                db,
                &WarRecord {
                    attacker: *aid,
                    defender: target_id,
                    goal: "compact_enforce".to_owned(),
                    target_region: tgt,
                    warscore: 0,
                    goal_threshold: COMPACT_ENFORCE_THRESHOLD,
                    started_year: year,
                    started_season: season,
                },
                None,
            );
        }
    }
}

pub(super) fn maybe_declare_ai_war(
    db: &mut WorldDb,
    active_ids: &[(SectId, String, String, String)],
    strength_map: &OrdMap<SectId, f64>,
    borders: &GreatBorders,
    year: i32,
    season: u32,
    game_seed: u64,
) {
    use crate::sects::wars::{
        WarRecord, effective_war_odds, open_war_with_backer, war_defense_mult_for,
    };
    maybe_compact_enforce(db, active_ids, strength_map, borders, year, season);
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
    let war_mult = db
        .world
        .w_storyteller_rules
        .as_ref()
        .and_then(|m| m.get("war_mult"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0);
    // Space organic AI wars (~1 every 10–12y = ~4–5 wars per 50y window) so every 50y window
    // stays centered inside the 12..=28 auto-pause band while keeping late decades active.
    if i64::from(year) - last_global < 10 {
        return;
    }
    let mut lrng = GodotPcg32::keyed(game_seed, &format!("s3_ai_war:{year}:{season}"));
    if f64::from(lrng.randf()) >= (0.30 * war_mult.max(0.0)).clamp(0.0, 1.0) {
        return;
    }
    // Count real held regions from `db.regions` (source of truth for `check_fall`).
    let mut held_reg_counts: OrdMap<String, usize> = OrdMap::new();
    let mut held_regs_by_sect: OrdMap<String, Vec<String>> = OrdMap::new();
    for (rid, reg) in db.regions.iter() {
        if let Some(h) = reg.holder.as_ref().and_then(Value::as_str)
            && !h.is_empty()
        {
            let prev = held_reg_counts.get(h).copied().unwrap_or(0);
            held_reg_counts.insert(h.to_owned(), prev + 1);
            let rid_s = rid.to_string();
            if let Some(list) = held_regs_by_sect.get_mut(h) {
                list.push(rid_s);
            } else {
                held_regs_by_sect.insert(h.to_owned(), vec![rid_s]);
            }
        }
    }
    for (_, list) in held_regs_by_sect.iter_mut() {
        list.sort();
    }
    let region_adj = build_region_adjacency(db);
    let mut pairs: Vec<WarCandidate> = Vec::new();
    let mut fallback_pairs: Vec<WarCandidate> = Vec::new();
    for (aid, a_s, _, _a_reg) in active_ids {
        let Some(sa) = db.sects.get(*aid) else {
            continue;
        };
        // `sect_politics.gd:2790` (`RC15-3B-P2-05`): only great sects declare AI wars.
        if sa.kind.as_deref() != Some("great") {
            continue;
        }
        if matches!(sa.state.as_deref(), Some("strained" | "collapsing")) {
            continue;
        }
        if held_reg_counts.get(a_s.as_str()).copied().unwrap_or(0) == 0 {
            continue;
        }
        // Vassals may not launch non-rebellion AI wars (`RC03-P1-22`).
        if sa.lord_id.as_deref().is_some_and(|l| !l.is_empty()) {
            continue;
        }
        // Compact keepers do not declare organic conquest/clash wars (`sect_politics.gd:2796`).
        if sa.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper") {
            continue;
        }
        let held_a = held_regs_by_sect
            .get(a_s.as_str())
            .map_or(&[][..], Vec::as_slice);
        let war_ready = sa
            .dials
            .as_ref()
            .and_then(|d| d.get("war_readiness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        let Some(att) = sa.attitude.as_ref().and_then(Value::as_object) else {
            continue;
        };
        for (bid, bs, _, _b_reg) in active_ids {
            if aid == bid {
                continue;
            }
            let Some(sb) = db.sects.get(*bid) else {
                continue;
            };
            // Prevent lord-vassal self-wars (`RC03-P1-22`).
            if sa.lord_id.as_deref() == Some(bs.as_str())
                || sb.lord_id.as_deref() == Some(a_s.as_str())
            {
                continue;
            }
            let b_is_great = sb.kind.as_deref() == Some("great");
            let b_has_lord = sb.lord_id.as_deref().is_some_and(|l| !l.is_empty());
            let b_regs = held_reg_counts.get(bs.as_str()).copied().unwrap_or(0);
            // Allow `b_regs == 0` active independent minor sects for `"vassal"` wars (`RC17-3B-02`).
            if b_regs == 0 && (b_is_great || b_has_lord) {
                continue;
            }
            let rel = sa
                .relation
                .as_ref()
                .and_then(|r| r.get(bs))
                .and_then(Value::as_str)
                .unwrap_or("");
            if rel == "war" || rel == "truce" || rel == "pact" || has_active_war_pair(db, a_s, bs) {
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
            let sa_str = strength_map.get(aid).copied().unwrap_or(0.0);
            let sb_str = strength_map.get(bid).copied().unwrap_or(0.0);
            if sa_str <= 0.0 {
                continue;
            }
            let score = att.get(bs).and_then(Value::as_f64).unwrap_or(0.0);
            let min_att = if war_ready >= 3 { -15.0 } else { -28.0 };
            // Enforce shared border for non-compact conquest/clash wars (`sect_politics.gd:2798`, `RC15-3B-P2-05`).
            let has_shared_border = if b_is_great {
                borders
                    .border_counts
                    .get(&(aid.get(), bid.get()))
                    .copied()
                    .unwrap_or(0)
                    > 0
            } else {
                minor_inside_or_bordering(db, sa, sb, held_a, &region_adj)
                    || borders
                        .border_counts
                        .get(&(aid.get(), bid.get()))
                        .copied()
                        .unwrap_or(0)
                        > 0
            };
            if !has_shared_border {
                continue;
            }
            if score > min_att {
                continue;
            }
            let exp_d = sa
                .dials
                .as_ref()
                .and_then(|d| d.get("expansion"))
                .and_then(Value::as_f64)
                .unwrap_or(2.0);
            let (goal, thresh, target_opt) = if !b_is_great {
                if b_regs <= 1 {
                    if b_has_lord {
                        (
                            "border_clash".to_owned(),
                            36,
                            sect_region_id(db, sb).map(str::to_owned),
                        )
                    } else {
                        ("vassal".to_owned(), 44, Some(bs.clone()))
                    }
                } else {
                    (
                        "region".to_owned(),
                        68,
                        held_regs_by_sect
                            .get(bs.as_str())
                            .and_then(|v| v.first().cloned()),
                    )
                }
            } else {
                let border_regs = borders
                    .border_regions
                    .get(&(aid.get(), bid.get()))
                    .map_or(&[][..], Vec::as_slice);
                let prior_wars = prior_war_count(db, sa, sb, a_s, bs);
                select_great_war_goal(db, sb, bs, sb_str, exp_d, prior_wars, border_regs)
            };
            let pair_odds = (1.15 - 0.1 * (exp_d - 2.0)).max(0.9);
            let req_odds = effective_war_odds(pair_odds, war_mult);
            let odds_ok = sb_str <= 0.0
                || sa_str
                    >= sb_str
                        * war_defense_mult_for(db, *bid, target_opt.as_deref(), &goal)
                        * req_odds;
            if odds_ok {
                pairs.push((*aid, *bid, goal, thresh, target_opt));
            } else if b_is_great
                && sa_str >= sb_str * war_defense_mult_for(db, *bid, None, "border_clash") * 0.9
            {
                // Decoupled border-clash fallback (`RC6-03-P2-23`): reachable when conquest odds fail.
                let bc_tgt = borders
                    .border_regions
                    .get(&(aid.get(), bid.get()))
                    .and_then(|v| v.first().cloned());
                fallback_pairs.push((*aid, *bid, "border_clash".to_owned(), 36, bc_tgt));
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
    let fresh_hostile: Vec<WarCandidate> = pairs
        .iter()
        .filter(|(a, b, _, _, _)| is_unfought(*a, *b))
        .cloned()
        .collect();
    let fresh_rival: Vec<WarCandidate> = if fresh_hostile.is_empty() {
        fallback_pairs
            .iter()
            .filter(|(a, b, _, _, _)| is_unfought(*a, *b))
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
    let (attacker, defender, goal, goal_threshold, selected_target) =
        pool[lrng.rand_bounded(pool.len() as u32) as usize].clone();
    let def_s = defender.to_string();
    let target_region = selected_target.or_else(|| {
        if goal == "vassal" {
            Some(def_s.clone())
        } else {
            db.regions
                .iter()
                .find(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(def_s.as_str()))
                .map(|(rid, _)| rid.to_string())
                .or_else(|| {
                    db.sects
                        .get(defender)
                        .and_then(|s| s.regions.first().cloned())
                })
        }
    });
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
    let is_conquest_great_war = matches!(goal.as_str(), "site" | "vassal" | "region")
        && db
            .sects
            .get(attacker)
            .is_some_and(|s| s.kind.as_deref() == Some("great"))
        && db
            .sects
            .get(defender)
            .is_some_and(|s| s.kind.as_deref() == Some("great"));
    let opened = open_war_with_backer(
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
        None,
    );
    if opened && is_conquest_great_war {
        let atk_str = strength_map.get(&attacker).copied().unwrap_or(0.0);
        let def_str = strength_map.get(&defender).copied().unwrap_or(0.0);
        if def_str < atk_str
            && let Some(sa) = db.sects.get_mut(attacker)
        {
            sa.compact_breach = Some(sa.compact_breach.unwrap_or(0.0) + BREACH_ON_DECLARE_WEAKER);
        }
    }
}
