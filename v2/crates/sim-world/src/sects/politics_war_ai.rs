//! Truce expiry ticking and AI war declaration helpers for `sects::politics`.

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, OrdMap, SectId};
use sim_state::WorldDb;

use super::politics_relations::GreatBorders;

const COMPACT_INTERVENE_ODDS: f64 = 1.15;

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

pub(super) fn maybe_declare_ai_war(
    db: &mut WorldDb,
    active_ids: &[(SectId, String, String, String)],
    strength_map: &OrdMap<SectId, f64>,
    borders: &GreatBorders,
    year: i32,
    season: u32,
    game_seed: u64,
) {
    use crate::sects::wars::{WarRecord, effective_war_odds, open_war, war_defense_mult_for};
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
        let is_ck = sa.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper");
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
            if is_ck {
                // Only `compact_keeper` may declare `compact_enforce` wars, enforcing
                // `compact_intervene_odds` (`1.15`, `RC6-03-P2-21`).
                let ck_odds_ok = sb_str <= 0.0
                    || sa_str
                        >= sb_str
                            * war_defense_mult_for(db, *bid, None, "compact_enforce")
                            * COMPACT_INTERVENE_ODDS;
                if sb.compact_breach.unwrap_or(0.0) >= 2.0 && ck_odds_ok {
                    pairs.push((*aid, *bid, "compact_enforce".to_owned(), 36));
                }
                continue;
            }
            // Enforce shared border for non-compact conquest/clash wars (`sect_politics.gd:2798`, `RC15-3B-P2-05`).
            let has_shared_border = if sb.kind.as_deref() == Some("great") {
                borders
                    .border_counts
                    .get(&(aid.get(), bid.get()))
                    .copied()
                    .unwrap_or(0)
                    > 0
            } else {
                sb.region_id
                    .as_deref()
                    .is_some_and(|r| sa.regions.iter().any(|ar| ar == r))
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
            let (goal, thresh) = if b_regs <= 1 && sb.kind.as_deref() != Some("great") {
                if sb.lord_id.as_deref().is_some_and(|l| !l.is_empty()) {
                    ("border_clash".to_owned(), 36)
                } else {
                    ("vassal".to_owned(), 44)
                }
            } else {
                ("region".to_owned(), 68)
            };
            let exp_d = sa
                .dials
                .as_ref()
                .and_then(|d| d.get("expansion"))
                .and_then(Value::as_f64)
                .unwrap_or(2.0);
            let pair_odds = (1.15 - 0.1 * (exp_d - 2.0)).max(0.9);
            let req_odds = effective_war_odds(pair_odds, war_mult);
            let odds_ok = sb_str <= 0.0
                || sa_str >= sb_str * war_defense_mult_for(db, *bid, None, &goal) * req_odds;
            if odds_ok {
                pairs.push((*aid, *bid, goal, thresh));
            } else if sb.kind.as_deref() == Some("great")
                && sa_str >= sb_str * war_defense_mult_for(db, *bid, None, "border_clash") * 0.9
            {
                // Decoupled border-clash fallback (`RC6-03-P2-23`): reachable when conquest odds fail.
                fallback_pairs.push((*aid, *bid, "border_clash".to_owned(), 36));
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
    let def_s = defender.to_string();
    let target_region = if goal == "vassal" {
        Some(def_s)
    } else if let Some(adj_regs) = borders
        .border_regions
        .get(&(attacker.get(), defender.get()))
        .filter(|v| !v.is_empty())
    {
        Some(adj_regs[lrng.rand_bounded(adj_regs.len() as u32) as usize].clone())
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
    };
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
