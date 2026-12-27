//! Sect attitude convergence, grudge fade, pact/feud transitions, and vassal rebellions.
//!
//! Extracted from `sects/politics.rs` to stay well under the 780-LOC cap (`RC03-P2-06`).

use serde_json::{Map, Value};
use sim_core::{IdKey, OrdMap, SectId, gmath};
use sim_state::WorldDb;

#[path = "politics_dials.rs"]
mod dials;
pub use self::dials::init_leader_trait_pulls_from_gd;
pub(super) use self::dials::leader_dial_pulls;

use super::{S3Config, attitude_step, attitude_target, loyalty_state};
use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::demographics::s2_people::{fast_parse_province_id, fast_parse_region_id};
use crate::sects::wars::{WarRecord, open_war_with_backer};

/// Precomputed great-sect border counts, adjacent target regions, and production friction sums.
pub(super) struct GreatBorders {
    pub(super) active_greats: OrdMap<SectId, ()>,
    pub(super) border_counts: OrdMap<(u32, u32), i64>,
    pub(super) border_val: OrdMap<(u32, u32), f64>,
    pub(super) border_regions: OrdMap<(u32, u32), Vec<String>>,
}

/// Computes deduplicated region-border counts, adjacent defender regions, and shared border
/// province production values between active great sects.
pub(super) fn compute_great_borders(
    db: &WorldDb,
    active_ids: &[(SectId, String, String, String)],
) -> GreatBorders {
    let mut active_greats: OrdMap<SectId, ()> = OrdMap::new();
    for (sid, _, _, _) in active_ids {
        if db
            .sects
            .get(*sid)
            .is_some_and(|s| s.kind.as_deref() == Some("great"))
        {
            active_greats.insert(*sid, ());
        }
    }
    let max_rid = db.regions.next_id() as usize + 1;
    let mut reg_great_holder: Vec<Option<SectId>> = vec![None; max_rid];
    for (rid, reg) in db.regions.iter() {
        let h_opt = reg
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .and_then(|h| h.parse::<SectId>().ok())
            .filter(|sid| active_greats.contains_key(sid));
        let idx = rid.get() as usize;
        if idx < reg_great_holder.len() {
            reg_great_holder[idx] = h_opt;
        }
    }
    let mut border_pairs_seen: OrdMap<(u32, u32), ()> = OrdMap::new();
    let mut border_counts: OrdMap<(u32, u32), i64> = OrdMap::new();
    let mut border_provs_seen: OrdMap<(u32, u32, u32), ()> = OrdMap::new();
    let mut border_val: OrdMap<(u32, u32), f64> = OrdMap::new();
    let mut border_regions: OrdMap<(u32, u32), Vec<String>> = OrdMap::new();
    for (pid, prov) in db.provinces.iter() {
        let Some(rid_a) = fast_parse_region_id(&prov.region_id) else {
            continue;
        };
        let Some(h_a) = reg_great_holder
            .get(rid_a.get() as usize)
            .copied()
            .flatten()
        else {
            continue;
        };
        let p_val = prov.production_total.unwrap_or(0.0).max(0.0);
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
            let Some(h_b) = reg_great_holder
                .get(rid_b.get() as usize)
                .copied()
                .flatten()
                .filter(|&hb| hb != h_a)
            else {
                continue;
            };
            let rpair = if rid_a.get() < rid_b.get() {
                (rid_a.get(), rid_b.get())
            } else {
                (rid_b.get(), rid_a.get())
            };
            let key_ab = (h_a.get(), h_b.get());
            let key_ba = (h_b.get(), h_a.get());
            let rb_s = rid_b.to_string();
            let ra_s = rid_a.to_string();
            if let Some(reg_ab) = border_regions.get_mut(&key_ab) {
                if !reg_ab.contains(&rb_s) {
                    reg_ab.push(rb_s);
                }
            } else {
                border_regions.insert(key_ab, vec![rb_s]);
            }
            if let Some(reg_ba) = border_regions.get_mut(&key_ba) {
                if !reg_ba.contains(&ra_s) {
                    reg_ba.push(ra_s);
                }
            } else {
                border_regions.insert(key_ba, vec![ra_s]);
            }
            if !border_pairs_seen.contains_key(&rpair) {
                border_pairs_seen.insert(rpair, ());
                let prev_ab = border_counts.get(&key_ab).copied().unwrap_or(0);
                border_counts.insert(key_ab, prev_ab + 1);
                let prev_ba = border_counts.get(&key_ba).copied().unwrap_or(0);
                border_counts.insert(key_ba, prev_ba + 1);
            }
            let (lo_h, hi_h) = if h_a.get() < h_b.get() {
                (h_a.get(), h_b.get())
            } else {
                (h_b.get(), h_a.get())
            };
            let pv_key = (lo_h, hi_h, pid.get());
            if !border_provs_seen.contains_key(&pv_key) {
                border_provs_seen.insert(pv_key, ());
                let prev_ab = border_val.get(&key_ab).copied().unwrap_or(0.0);
                border_val.insert(key_ab, prev_ab + p_val);
                let prev_ba = border_val.get(&key_ba).copied().unwrap_or(0.0);
                border_val.insert(key_ba, prev_ba + p_val);
            }
        }
    }
    for (_, regs) in border_regions.iter_mut() {
        regs.sort();
    }
    GreatBorders {
        active_greats,
        border_counts,
        border_val,
        border_regions,
    }
}

/// Updates sect attitudes (with great-sect deduplicated region borders, symmetric site friction,
/// balance-of-power, truce convergence to `0`, pact/grudge pulls), peace `compact_breach` decay,
/// vassal loyalty (`k_prot`), Spring grudge fade (AFTER attitude convergence, `sect_politics.gd:1357`),
/// truce expiry + `peace <-> pact <-> feud` transitions, defections, and vassal rebellions.
pub(super) fn tick_attitudes_and_relations(
    db: &mut WorldDb,
    cfg: &S3Config,
    active_ids: &[(SectId, String, String, String)],
    strength_map: &OrdMap<SectId, f64>,
    borders: &GreatBorders,
    year: i32,
    season: u32,
) {
    const BREACH_DECAY_PEACE: f64 = 0.1;
    let mut lord_tax: OrdMap<String, f64> = OrdMap::new();
    let mut sect_loy_pull: OrdMap<String, f64> = OrdMap::new();
    let mut at_war_set: OrdMap<String, bool> = OrdMap::new();
    let active_greats = &borders.active_greats;
    let border_counts = &borders.border_counts;
    let border_val = &borders.border_val;
    let mut top1_sid: Option<SectId> = None;
    let mut top1_id = String::new();
    let mut top1_s = f64::NEG_INFINITY;
    let mut top2_s = f64::NEG_INFINITY;
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() == Some("active") {
            let sid_s = sid.to_string();
            let t = s
                .dials
                .as_ref()
                .and_then(|d| d.get("tax"))
                .and_then(Value::as_f64)
                .unwrap_or(2.0);
            lord_tax.insert(sid_s.clone(), t);
            sect_loy_pull.insert(sid_s.clone(), dials::leader_loyalty_pull(db, s));
            let warring = s
                .wars
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|w| !w.is_empty());
            at_war_set.insert(sid_s.clone(), warring);
            if active_greats.contains_key(&sid) {
                let gs = strength_map.get(&sid).copied().unwrap_or(0.0);
                if gs > top1_s {
                    top2_s = top1_s;
                    top1_s = gs;
                    top1_sid = Some(sid);
                    top1_id = sid_s;
                } else if gs > top2_s {
                    top2_s = gs;
                }
            }
        }
    }
    let bp_top1 = if active_greats.len() >= 2 && top2_s > 0.0 {
        gmath::floor((top1_s / top2_s - 1.0) / 0.10).max(0.0)
    } else {
        0.0
    };
    let ln2 = gmath::ln(2.0).max(1e-9);
    let mut defiant_vassals: Vec<(SectId, SectId)> = Vec::new();
    for (aid, a_s, a_align, _a_reg) in active_ids {
        let Some(sa) = db.sects.get_mut(*aid) else {
            continue;
        };
        // Decay `compact_breach` in peace (`RC6-03-P2-21`, `sects_members.json:breach_decay_peace = 0.1`).
        let a_at_war = at_war_set.get(a_s).copied().unwrap_or(false);
        if !a_at_war
            && let Some(br) = sa.compact_breach
            && br > 0.0
        {
            sa.compact_breach = Some((br - BREACH_DECAY_PEACE).max(0.0));
        }
        let is_ck = sa.doctrine.as_ref().and_then(Value::as_str) == Some("compact_keeper");
        let a_is_great = sa.kind.as_deref() == Some("great");
        let att_val = sa.attitude.get_or_insert_with(|| Value::Object(Map::new()));
        if !att_val.is_object() {
            *att_val = Value::Object(Map::new());
        }
        if let Some(att) = att_val.as_object_mut() {
            for (bid, bs, b_align, _b_reg) in active_ids {
                if aid == bid {
                    continue;
                }
                let cur = att.get(bs).and_then(Value::as_f64).unwrap_or(0.0);
                let rel_b = sa
                    .relation
                    .as_ref()
                    .and_then(|r| r.get(bs))
                    .and_then(Value::as_str)
                    .unwrap_or("peace");
                let has_truce = rel_b == "truce"
                    || sa
                        .truce
                        .as_ref()
                        .and_then(|t| t.get(bs))
                        .and_then(Value::as_i64)
                        .is_some_and(|v| v > 0);
                let tgt = if has_truce {
                    0.0
                } else {
                    let b_is_great = active_greats.contains_key(bid);
                    let (bord, fric) = if a_is_great && b_is_great {
                        let key_ab = (aid.get(), bid.get());
                        let bord = border_counts.get(&key_ab).copied().unwrap_or(0);
                        let v_sum = border_val.get(&key_ab).copied().unwrap_or(0.0);
                        let fric = if v_sum > 0.0 {
                            gmath::round(30.0 * (1.0 - gmath::pow(2.0, -v_sum / 45_000.0)))
                        } else {
                            0.0
                        };
                        (bord, fric)
                    } else {
                        (0, 0.0)
                    };
                    let bp = if top1_sid == Some(*bid) { bp_top1 } else { 0.0 };
                    let is_pact = rel_b == "pact";
                    let grudge = sa
                        .grudge
                        .as_ref()
                        .and_then(|g| g.get(bs))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    let base = attitude_target(a_align, b_align, false);
                    base + (-5.0) * (bord as f64) + if is_pact { 15.0 } else { 0.0 } + grudge
                        - bp
                        - fric
                };
                let spd = if tgt < cur && is_ck {
                    cfg.attitude_speed * 0.5
                } else {
                    cfg.attitude_speed
                };
                let next = attitude_step(cur, tgt, spd);
                if let Some(slot) = att.get_mut(bs) {
                    *slot = Value::from(next);
                } else {
                    att.insert(bs.clone(), Value::from(next));
                }
            }
        }
        let lord_opt = sa
            .lord_id
            .as_deref()
            .filter(|l| !l.is_empty())
            .map(str::to_owned);
        let mut loy = sa.loyalty.unwrap_or(60.0);
        if let Some(lid) = lord_opt {
            // `sect_politics.gd:3972-3978` (`RC3B-P2-03`): skip vassals whose lord is missing/inactive.
            if !lord_tax.contains_key(&lid) {
                continue;
            }
            let tax_dial = lord_tax.get(&lid).copied().unwrap_or(2.0);
            let tax_delta = (2.0 - tax_dial) * 2.0;
            let rest_pull = (60.0 - loy) * 0.05;
            let lord_war = at_war_set.get(&lid).copied().unwrap_or(false);
            let lord_sid_opt = lid.parse::<SectId>().ok();
            let s_lord = lord_sid_opt
                .and_then(|lsid| strength_map.get(&lsid).copied())
                .unwrap_or(0.0);
            let threat = if lid == top1_id { top2_s } else { top1_s };
            let prot = if threat.is_finite() && threat > 0.0 {
                gmath::clamp_f64(
                    gmath::ln(s_lord.max(1e-9) / threat.max(1e-9)) / ln2,
                    -1.0,
                    1.0,
                )
            } else {
                0.0
            };
            let refuse = if lord_war
                && sa.loyalty_state.as_ref().and_then(Value::as_str) == Some("defiant")
            {
                -10.0
            } else {
                0.0
            };
            let trait_loy_pull = sect_loy_pull.get(a_s).copied().unwrap_or(0.0)
                + sect_loy_pull.get(&lid).copied().unwrap_or(0.0);
            loy = (loy + tax_delta + rest_pull + 2.0 * prot + refuse + trait_loy_pull)
                .clamp(0.0, 100.0);
            sa.loyalty = Some(loy);
            let st_str = loyalty_state(loy, true);
            sa.loyalty_state = Some(Value::String(st_str.to_owned()));
            let warring_lord = sa
                .wars
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|w| w.iter().any(|x| x.as_str() == Some(lid.as_str())));
            if st_str == "defiant"
                && !warring_lord
                && let Some(lord_sid) = lord_sid_opt
            {
                defiant_vassals.push((*aid, lord_sid));
            }
        } else {
            sa.loyalty_state = Some(Value::String(loyalty_state(loy, false).to_owned()));
        }
    }
    // Spring grudge fade runs AFTER attitude convergence (`sect_politics.gd:1357-1363`, `RC6-03-P2-22`).
    if season == 0 {
        for (aid, _, _, _) in active_ids {
            if let Some(sa) = db.sects.get_mut(*aid)
                && let Some(Value::Object(gr)) = sa.grudge.as_mut()
            {
                let keys: Vec<String> = gr.keys().cloned().collect();
                for k in keys {
                    if let Some(cur) = gr.get(&k).and_then(Value::as_f64) {
                        gr.insert(k, Value::from(0.0_f64.min(cur + 1.0)));
                    }
                }
            }
        }
    }
    evaluate_pair_relations(db, active_ids, year, season);
    check_defections_and_rebellions(db, &defiant_vassals, strength_map, year, season);
}

fn evaluate_pair_relations(
    db: &mut WorldDb,
    active_ids: &[(SectId, String, String, String)],
    year: i32,
    season: u32,
) {
    for i in 0..active_ids.len() {
        let (aid, ref a_s, _, _) = active_ids[i];
        for (bid, b_s, _, _) in active_ids.iter().skip(i + 1) {
            let (Some(sa), Some(sb)) = (db.sects.get(aid), db.sects.get(*bid)) else {
                continue;
            };
            let rel = sa
                .relation
                .as_ref()
                .and_then(|r| r.get(b_s))
                .and_then(Value::as_str)
                .unwrap_or("peace");
            if rel == "truce" {
                let ta = sa
                    .truce
                    .as_ref()
                    .and_then(Value::as_object)
                    .and_then(|t| t.get(b_s))
                    .and_then(Value::as_i64);
                let tb = sb
                    .truce
                    .as_ref()
                    .and_then(Value::as_object)
                    .and_then(|t| t.get(a_s))
                    .and_then(Value::as_i64);
                let left = ta.into_iter().chain(tb).max().unwrap_or(0) - 1;
                for (sid, other) in [(aid, b_s.as_str()), (*bid, a_s.as_str())] {
                    if let Some(s) = db.sects.get_mut(sid) {
                        if left <= 0 {
                            if let Some(Value::Object(rel_m)) = s.relation.as_mut() {
                                rel_m.insert(other.to_owned(), Value::String("peace".to_owned()));
                            }
                            if let Some(Value::Object(tr)) = s.truce.as_mut() {
                                tr.remove(other);
                            }
                        } else {
                            let mut tr = match s.truce.take() {
                                Some(Value::Object(tm)) => tm,
                                _ => Map::new(),
                            };
                            tr.insert(other.to_owned(), Value::from(left));
                            s.truce = Some(Value::Object(tr));
                        }
                    }
                }
                continue;
            }
            if rel == "war" {
                continue;
            }
            let ab = sa
                .attitude
                .as_ref()
                .and_then(|m| m.get(b_s))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let ba = sb
                .attitude
                .as_ref()
                .and_then(|m| m.get(a_s))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            // Match `sect_politics.gd:1425-1429` (`RC6-03-P2-22`): `pact` ALWAYS steps to `peace` first.
            let new_rel = match rel {
                "peace" if ab >= 40.0 && ba >= 40.0 => Some("pact"),
                "peace" if ab <= -40.0 || ba <= -40.0 => Some("feud"),
                "pact" if ab < 30.0 || ba < 30.0 => Some("peace"),
                "feud" if ab >= -20.0 && ba >= -20.0 => Some("peace"),
                _ => None,
            };
            if let Some(nr) = new_rel {
                let (aname, bname) = (sa.name.clone(), sb.name.clone());
                for (sid, other) in [(aid, b_s.as_str()), (*bid, a_s.as_str())] {
                    if let Some(s) = db.sects.get_mut(sid) {
                        let mut m = match s.relation.take() {
                            Some(Value::Object(m)) => m,
                            _ => Map::new(),
                        };
                        m.insert(other.to_owned(), Value::String(nr.to_owned()));
                        s.relation = Some(Value::Object(m));
                        // Defensively clear stale `truce` entry whenever leaving `"truce"` (`RC3B-P1-07`).
                        if nr != "truce"
                            && let Some(Value::Object(tr)) = s.truce.as_mut()
                        {
                            tr.remove(other);
                        }
                    }
                }
                let (ev_type, en, vi) = if nr == "pact" {
                    (
                        "sect_pact",
                        format!("{aname} and {bname} sealed a pact."),
                        format!("{aname} và {bname} kết minh ước."),
                    )
                } else if nr == "feud" {
                    (
                        "sect_feud",
                        format!("{aname} and {bname} fell into a feud."),
                        format!("{aname} và {bname} trở mặt thành thù."),
                    )
                } else {
                    continue;
                };
                let _ = log_bilingual(
                    db,
                    BilingualEvent {
                        year: i64::from(year),
                        season: i64::from(season),
                        event_type: ev_type.to_owned(),
                        en,
                        vi,
                        people: vec![a_s.clone(), b_s.clone()],
                        news: true,
                        ..BilingualEvent::default()
                    },
                );
            }
        }
    }
}

fn check_defections_and_rebellions(
    db: &mut WorldDb,
    defiant_vassals: &[(SectId, SectId)],
    strength_map: &OrdMap<SectId, f64>,
    year: i32,
    season: u32,
) {
    const SEEK_ATT: f64 = 20.0;
    const SEEK_LORD_ATT: f64 = 20.0;
    const NEW_LORD_LOY: f64 = 50.0;
    const REBEL_ODDS: f64 = 1.0;

    for &(vid, lid) in defiant_vassals {
        let vs_s = vid.to_string();
        let ls_s = lid.to_string();
        let new_lord_opt = db
            .sects
            .iter()
            .find(|(sid, s)| {
                *sid != lid
                    && *sid != vid
                    && s.status.as_deref() == Some("active")
                    && s.kind.as_deref() == Some("great")
                    && s.attitude
                        .as_ref()
                        .and_then(|m| m.get(&vs_s))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        >= SEEK_ATT
                    && s.attitude
                        .as_ref()
                        .and_then(|m| m.get(&ls_s))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        <= 0.0
            })
            .map(|(sid, s)| (sid, s.name.clone()));
        if let Some((b_sid, b_name)) = new_lord_opt {
            let b_s = b_sid.to_string();
            let v_name = db
                .sects
                .get(vid)
                .map_or_else(|| vs_s.clone(), |s| s.name.clone());
            let l_name = db
                .sects
                .get(lid)
                .map_or_else(|| ls_s.clone(), |s| s.name.clone());
            if let Some(vs) = db.sects.get_mut(vid) {
                vs.lord_id = Some(b_s.clone());
                vs.loyalty = Some(NEW_LORD_LOY);
                vs.loyalty_state =
                    Some(Value::String(loyalty_state(NEW_LORD_LOY, true).to_owned()));
            }
            if let Some(ls) = db.sects.get_mut(lid) {
                let mut att = match ls.attitude.take() {
                    Some(Value::Object(m)) => m,
                    _ => Map::new(),
                };
                let cur = att.get(&b_s).and_then(Value::as_f64).unwrap_or(0.0);
                att.insert(b_s.clone(), Value::from(cur - SEEK_LORD_ATT));
                ls.attitude = Some(Value::Object(att));
            }
            let _ = log_bilingual(
                db,
                BilingualEvent {
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: "vassal_new_lord".to_owned(),
                    en: format!("{v_name} left {l_name} and swore fealty to {b_name}."),
                    vi: format!("{v_name} bỏ {l_name}, quy phục {b_name}."),
                    people: vec![vs_s, ls_s, b_s],
                    news: true,
                    ..BilingualEvent::default()
                },
            );
            continue;
        }
        let v_str = strength_map.get(&vid).copied().unwrap_or(0.0);
        let l_str = strength_map.get(&lid).copied().unwrap_or(0.0);
        let lord_wars = db
            .sects
            .get(lid)
            .and_then(|s| s.wars.as_ref()?.as_array())
            .map_or(0_usize, Vec::len);
        let (best_backer_id, best_backer_str) = db
            .sects
            .iter()
            .filter(|(sid, s)| {
                *sid != lid
                    && *sid != vid
                    && s.status.as_deref() == Some("active")
                    && s.kind.as_deref() == Some("great")
                    && s.attitude
                        .as_ref()
                        .and_then(|m| m.get(&vs_s))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        >= 40.0
                    && s.attitude
                        .as_ref()
                        .and_then(|m| m.get(&ls_s))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        <= -40.0
            })
            .fold((None, 0.0_f64), |(best_id, best_s), (sid, _)| {
                let bs = strength_map.get(&sid).copied().unwrap_or(0.0);
                if bs > best_s {
                    (Some(sid), bs)
                } else {
                    (best_id, best_s)
                }
            });
        let spare = l_str / ((lord_wars + 1) as f64);
        let eff_rebel_odds = db.sects.get(vid).map_or(REBEL_ODDS, |vs| {
            dials::leader_rebel_odds(db, vs, REBEL_ODDS)
        });
        if (v_str + best_backer_str) / spare.max(1e-9) >= eff_rebel_odds {
            // Match `sect_politics.gd:6155` + `sects_members.json:goal_thresholds.vassal = 44` (`RC6-03-P2-20`).
            // Stamp `"rebelling"` ONLY when a rebellion war actually opened (`RC3B-P2-03`).
            let opened = open_war_with_backer(
                db,
                &WarRecord {
                    attacker: vid,
                    defender: lid,
                    goal: "rebellion".to_owned(),
                    target_region: None,
                    warscore: 0,
                    goal_threshold: 44,
                    started_year: year,
                    started_season: season,
                },
                best_backer_id,
            );
            if opened {
                if let Some(vs) = db.sects.get_mut(vid) {
                    vs.loyalty = Some(0.0);
                    vs.loyalty_state = Some(Value::String("rebelling".to_owned()));
                }
                // Grant `"embittered"` to the lord's living leader on rebellion (`sect_politics.gd:6162`, `RC16-3B-P2-04`).
                let lord_leader = db
                    .sects
                    .get(lid)
                    .and_then(|ls| ls.leader_id.as_deref())
                    .and_then(crate::demographics::s2_people::fast_parse_person_id);
                if let Some(lpid) = lord_leader
                    && let Some(lp) = db.people.get_mut(lpid)
                    && lp.alive
                {
                    let abs_s = i64::from(year) * 4 + i64::from(season);
                    let _ = crate::demographics::traits_grant::grant_gained_trait(
                        lp,
                        "embittered",
                        "",
                        abs_s,
                        crate::demographics::traits_grant::DEFAULT_GAINED_FADE_SEASONS,
                    );
                }
            }
        }
    }
}
