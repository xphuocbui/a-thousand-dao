//! Exact 7-pass `S8b_ties` tick with numeric `_id_key` ordering and betrayal bond severing.
//!
//! Mirrors `src/gameplay/relationships/tie_tick.gd`. Zero randomness: deterministic
//! queue order followed by numeric `PersonId::cmp_numeric` / `TieId::cmp_numeric`.

#[path = "tie_parse.rs"]
mod tie_parse;
#[path = "tie_tick_ops.rs"]
mod tie_tick_ops;

use self::tie_parse::drain_queue;
use self::tie_tick_ops::{
    BetrayalReq, apply_betrayal, apply_repay, apply_soft_or_debt, op_names_dead, part_exists,
};

use serde_json::{Value, json};
use sim_core::{IdKey, OrdMap, PersonId, TieId};
use sim_state::WorldDb;

use crate::demographics::s2_people::{fast_parse_person_id, fast_parse_place_id};
use crate::ties::tie_inherit::inherit_on_death;
use crate::ties::ties_ops::{self, TiesConfig};
use crate::ties::ties_pin;

/// Parsed tie queue operation drained from `db.world.w_tie_queue`.
#[derive(Debug, Clone)]
pub enum TieOp {
    Death {
        dead: PersonId,
        killer: Option<PersonId>,
        known: bool,
        place: String,
        cause: String,
        event_id: String,
    },
    Betrayal {
        betrayed: PersonId,
        betrayer: PersonId,
        delta_enmity: Option<i64>,
        cause: Value,
    },
    End {
        a: PersonId,
        b: PersonId,
        reason: String,
    },
    Repay {
        debtor: PersonId,
        creditor: PersonId,
    },
    Notability {
        pid: PersonId,
    },
    Soft {
        holder: PersonId,
        other: PersonId,
        sk: String,
        delta: i64,
        deed: bool,
        floor: bool,
        outside_cap: bool,
        cause: Value,
    },
    Debt {
        debtor: PersonId,
        creditor: PersonId,
        delta: i64,
        cause: Value,
    },
    Pinned {
        a: PersonId,
        b: PersonId,
        pk: String,
        allow_taboo: bool,
        authored: bool,
        allow_vow_break: bool,
    },
}

/// Diagnostics returned by [`run_s8b_ties`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct TieTickResult {
    pub ops_processed: usize,
    pub deaths_processed: usize,
    pub betrayals_processed: usize,
    pub evictions: usize,
    pub feuds_hardened: usize,
    pub hooks_recomputed: usize,
}

/// Executes all 7 passes of `S8b_ties` in strict numeric `_id_key` order.
pub fn run_s8b_ties(db: &mut WorldDb, cfg: &TiesConfig, abs_season: i64) -> TieTickResult {
    let ops = drain_queue(db, cfg);
    let mut res = TieTickResult {
        ops_processed: ops.len(),
        ..TieTickResult::default()
    };
    if ops.is_empty() {
        res.hooks_recomputed = hook_pass(db, cfg, abs_season, false);
        return res;
    }

    let mut dead_map: OrdMap<PersonId, TieOp> = OrdMap::new();
    for op in &ops {
        if let TieOp::Death { dead, .. } = op {
            dead_map.insert(*dead, op.clone());
        }
    }
    let mut dead_ids: Vec<PersonId> = dead_map.keys().copied().collect();
    dead_ids.sort_by(|a, b| a.cmp_numeric(*b));
    let mut touched: OrdMap<PersonId, ()> = OrdMap::new();

    // Pass 1: Deaths and inheritance (numeric `_id_key` order).
    for did in &dead_ids {
        if let Some(death_op) = dead_map.get(did) {
            inherit_on_death(db, cfg, death_op, &dead_map, abs_season, &mut touched);
            res.deaths_processed += 1;
        }
    }

    let live: Vec<TieOp> = ops
        .into_iter()
        .filter(|op| !matches!(op, TieOp::Death { .. }) && !op_names_dead(op, &dead_map))
        .collect();

    // Pass 2: Ends (betrayals, end, repay) and fade sweep.
    for op in &live {
        match op {
            TieOp::Betrayal {
                betrayed,
                betrayer,
                delta_enmity,
                cause,
            } => {
                apply_betrayal(
                    db,
                    cfg,
                    BetrayalReq {
                        betrayed: *betrayed,
                        betrayer: *betrayer,
                        delta_enmity: *delta_enmity,
                        cause,
                        season: abs_season,
                    },
                    &mut touched,
                );
                res.betrayals_processed += 1;
            }
            TieOp::End { a, b, reason } => {
                if let Some(tid) = db.tie_by_pair(*a, *b) {
                    ties_pin::end_record(db, tid, reason, abs_season);
                }
                touched.insert(*a, ());
                touched.insert(*b, ());
            }
            TieOp::Repay { debtor, creditor } => {
                apply_repay(db, cfg, *debtor, *creditor, abs_season, &mut touched);
            }
            _ => {}
        }
    }
    let mut touched_sorted: Vec<PersonId> = touched.keys().copied().collect();
    touched_sorted.sort_by(|a, b| a.cmp_numeric(*b));
    for &pid in &touched_sorted {
        ties_ops::sweep_person(cfg, db, pid, abs_season);
    }

    // Pass 3: Evictions for lost notability.
    for op in &live {
        if let TieOp::Notability { pid } = op
            && !ties_ops::notable(db, *pid)
        {
            res.evictions += evict_to_limit(cfg, db, *pid, abs_season);
        }
    }

    // Pass 4: Strength changes on existing soft/debt parts.
    let mut deferred_new: Vec<&TieOp> = Vec::new();
    for op in &live {
        if matches!(op, TieOp::Soft { .. } | TieOp::Debt { .. }) {
            if part_exists(cfg, db, op, abs_season) {
                apply_soft_or_debt(cfg, db, op, abs_season, &mut touched);
            } else {
                deferred_new.push(op);
            }
        }
    }

    // Pass 5: New pinned parts, then deferred new soft/debt parts.
    // Do NOT evict after Pass 5: `write_soft`/`write_debt_opts` enforce per-owner caps on entry
    // while preserving Rule 7 pinned-overflow and `outside_cap` exemptions.
    for op in &live {
        if let TieOp::Pinned {
            a,
            b,
            pk,
            allow_taboo,
            authored,
            allow_vow_break,
        } = op
        {
            let ok = if pk == "dao_lu" {
                ties_pin::pin_dao_lu_full(
                    db,
                    *a,
                    *b,
                    abs_season,
                    *allow_taboo,
                    *authored,
                    *allow_vow_break,
                )
            } else {
                ties_pin::add_pinned_checked(db, *a, *b, pk, abs_season, *allow_taboo, *authored)
            };
            if ok {
                touched.insert(*a, ());
                touched.insert(*b, ());
            }
        }
    }
    for op in deferred_new {
        apply_soft_or_debt(cfg, db, op, abs_season, &mut touched);
    }

    // Pass 6: Hardening in numeric PersonId and TieId order.
    let mut harden_pids: Vec<PersonId> = touched.keys().copied().collect();
    harden_pids.sort_by(|a, b| a.cmp_numeric(*b));
    for pid in harden_pids {
        res.feuds_hardened += harden(cfg, db, pid, abs_season);
    }

    // Pass 7: Incremental hook pass.
    res.hooks_recomputed = hook_pass(db, cfg, abs_season, false);
    res
}

/// Evicts weakest soft-only ties on `pid` until within `soft_limit`.
pub fn evict_to_limit(cfg: &TiesConfig, db: &mut WorldDb, pid: PersonId, season: i64) -> usize {
    let mine = ties_ops::soft_only(db, pid);
    let limit = ties_ops::soft_limit(cfg, db, pid);
    let extra = mine.len().saturating_sub(limit);
    if extra == 0 {
        return 0;
    }
    let mut cands: Vec<(i64, i64, u32, TieId)> = Vec::with_capacity(mine.len());
    for tid in mine {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let str_v = ties_ops::evict_s(cfg, rec, season);
        let set_v = rec
            .soft
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|s| {
                s.get("set").and_then(Value::as_i64).or_else(|| {
                    s.get("dir").and_then(Value::as_object).and_then(|d| {
                        d.values()
                            .filter_map(|e| e.get("set").and_then(Value::as_i64))
                            .max()
                    })
                })
            })
            .or_else(|| {
                rec.debt
                    .as_ref()
                    .and_then(|d| d.get("set"))
                    .and_then(Value::as_i64)
            })
            .unwrap_or(0);
        let other_num = ties_ops::other_endpoint(rec, pid).map_or(0, IdKey::get);
        cands.push((str_v, set_v, other_num, tid));
    }
    cands.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.cmp(&b.1)).then(a.2.cmp(&b.2)));
    let mut evicted = 0usize;
    for (_, _, _, tid) in cands.into_iter().take(extra) {
        ties_pin::end_record(db, tid, "evicted", season);
        evicted += 1;
    }
    evicted
}

/// Rule 11: escalates enmity `>= 100 * feud_threshold` into a directed blood feud.
pub fn harden(cfg: &TiesConfig, db: &mut WorldDb, pid: PersonId, season: i64) -> usize {
    let thresh = 100 * cfg.feud_threshold;
    let mut hits: Vec<TieId> = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let Some(Value::Object(soft)) = rec.soft.as_ref() else {
            continue;
        };
        if soft.get("kind").and_then(Value::as_str) != Some("enmity") {
            continue;
        }
        let Some(Value::Object(dir)) = soft.get("dir") else {
            continue;
        };
        let over = dir.iter().any(|(hk, _)| {
            hk.parse::<PersonId>()
                .is_ok_and(|h| ties_ops::soft_s(cfg, rec, h, season) >= thresh)
        });
        if over {
            hits.push(tid);
        }
    }
    hits.sort_by(|a, b| a.cmp_numeric(*b));
    let mut count = 0usize;
    for tid in hits {
        let Some(rec) = db.ties.get(tid).cloned() else {
            continue;
        };
        let Some(Value::Object(dir)) = rec.soft.as_ref().and_then(|s| s.get("dir")) else {
            continue;
        };
        let mut holders: Vec<(PersonId, Value)> = dir
            .iter()
            .filter_map(|(hk, hv)| {
                let h = hk.parse::<PersonId>().ok()?;
                if ties_ops::soft_s(cfg, &rec, h, season) >= thresh {
                    let cause = hv.get("cause").cloned().unwrap_or_else(|| json!({}));
                    Some((h, cause))
                } else {
                    None
                }
            })
            .collect();
        holders.sort_by(|a, b| a.0.cmp_numeric(b.0));
        for (h, cause) in holders {
            let h_s = h.to_string();
            let already_feud = rec
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|f| f.contains_key(&h_s));
            if already_feud {
                continue;
            }
            if let Some(target) = ties_ops::other_endpoint(&rec, h) {
                ties_ops::set_feud_at(db, h, target, false, 0, cause, season);
                count += 1;
            }
        }
    }
    count
}

/// Rule 15a incremental hook pass recomputing `tie_rows` (master `+5%`, co-located `dao_lu` `+8%`).
pub fn hook_pass(db: &mut WorldDb, cfg: &TiesConfig, season: i64, full: bool) -> usize {
    let mut pids: Vec<PersonId> = db.take_hook_dirty();
    if full {
        for &pid in db.living() {
            let has_stale = db.people.get(pid).is_some_and(|p| {
                !p.tie_rows.is_empty()
                    || p.extras
                        .get("hook")
                        .and_then(Value::as_f64)
                        .is_some_and(|h| h.abs() > 1e-9)
            });
            if !db.ties_by_person(pid).is_empty() || has_stale {
                pids.push(pid);
            }
        }
    } else {
        let k = cfg.hook_slice_k.max(1) as u32;
        let bucket = (season.rem_euclid(i64::from(k))) as u32;
        let limit = db.ties.next_id();
        let mut raw = if bucket == 0 { k } else { bucket };
        while raw < limit {
            if let Some(tid) = TieId::from_u32(raw)
                && let Some(rec) = db.ties.get(tid)
            {
                let has_hook = rec
                    .pin
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|p| p.contains_key("su_do") || p.contains_key("dao_lu"));
                if has_hook {
                    if let Some(a) = fast_parse_person_id(&rec.a) {
                        pids.push(a);
                    }
                    if let Some(b) = fast_parse_person_id(&rec.b) {
                        pids.push(b);
                    }
                }
            }
            match raw.checked_add(k) {
                Some(next) => raw = next,
                None => break,
            }
        }
    }
    pids.sort_by(|a, b| a.cmp_numeric(*b));
    pids.dedup();
    let mut dl_partners: Vec<PersonId> = Vec::with_capacity(8);
    let mut masters: Vec<PersonId> = Vec::with_capacity(4);
    let mut extra_partners: Vec<PersonId> = Vec::new();
    for &pid in &pids {
        if let Some(partner_id) =
            recompute_person_hook(db, cfg, pid, &mut dl_partners, &mut masters)
            && pids
                .binary_search_by(|x| x.cmp_numeric(partner_id))
                .is_err()
            && !extra_partners.contains(&partner_id)
        {
            extra_partners.push(partner_id);
        }
    }
    extra_partners.sort_by(|a, b| a.cmp_numeric(*b));
    for &partner_id in &extra_partners {
        let _ = recompute_person_hook(db, cfg, partner_id, &mut dl_partners, &mut masters);
    }
    pids.len() + extra_partners.len()
}

fn recompute_person_hook(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    pid: PersonId,
    dl_partners: &mut Vec<PersonId>,
    masters: &mut Vec<PersonId>,
) -> Option<PersonId> {
    let p = db.people.get(pid)?;
    if !p.alive {
        if let Some(pm) = db.people.get_mut(pid) {
            pm.tie_rows.clear();
        }
        return None;
    }
    let p_realm = p.realm_index;
    let p_cur_loc = p.location_id.clone();
    let has_raw_co_key = p.extras.contains_key("co_residing_with");
    let co_with = p
        .extras
        .get("co_residing_with")
        .and_then(Value::as_str)
        .and_then(fast_parse_person_id);
    let mut relocated_loc: Option<String> = None;
    let mut relocated_partner: Option<PersonId> = None;
    // Sync `dao_lu` co-residence relocation via `db.set_person_location` + O(1) `PlaceId` lookup,
    // clearing stale co-residence when the `dao_lu` bond or partner is gone and cancelling active
    // travel upon relocation (`tie_tick.gd:851`, `RC3B-P3-05`).
    if let Some(partner_id) = co_with {
        let still_valid = ties_ops::has_pin(db, pid, partner_id, "dao_lu")
            && db
                .people
                .get(partner_id)
                .is_some_and(|partner| partner.alive);
        if !still_valid {
            if let Some(pm) = db.people.get_mut(pid) {
                pm.extras.shift_remove("co_residing_with");
                pm.extras.shift_remove("co_residing");
            }
        } else if {
            let mutual_co = db
                .people
                .get(partner_id)
                .and_then(|partner| partner.extras.get("co_residing_with"))
                .and_then(Value::as_str)
                .and_then(fast_parse_person_id)
                == Some(pid);
            // Break mutual `co_residing_with` ping-pong deterministically: lower-ID partner stays host (`RC15-3B-P3-03`).
            !(mutual_co && pid.cmp_numeric(partner_id).is_lt())
        } && let Some(partner_home) = db
            .people
            .get(partner_id)
            .and_then(|partner| partner.home_id.as_deref())
            .filter(|h| !h.is_empty())
            && p_cur_loc.as_deref() != Some(partner_home)
            && let Some(new_pl) =
                fast_parse_place_id(partner_home).filter(|&pl| db.places.get(pl).is_some())
        {
            let home_owned = partner_home.to_owned();
            let _ = db.set_person_location(pid, Some(new_pl));
            if let Some(pm) = db.people.get_mut(pid) {
                pm.home_id = Some(home_owned.clone());
                if let Some(Value::Object(agent)) = pm.agent.as_mut() {
                    agent.remove("travel");
                }
            }
            db.mark_hook_dirty(partner_id);
            relocated_partner = Some(partner_id);
            relocated_loc = Some(home_owned);
        }
    } else if has_raw_co_key && let Some(pm) = db.people.get_mut(pid) {
        pm.extras.shift_remove("co_residing_with");
        pm.extras.shift_remove("co_residing");
    }
    let Some(p) = db.people.get(pid) else {
        return relocated_partner;
    };
    let p_loc = relocated_loc
        .as_deref()
        .or(p.location_id.as_deref())
        .unwrap_or("");
    let pid_s = p.id.as_str();
    dl_partners.clear();
    masters.clear();
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let Some(Value::Object(pin)) = rec.pin.as_ref() else {
            continue;
        };
        let other_opt = match fast_parse_person_id(&rec.a) {
            Some(pa) if pa == pid => fast_parse_person_id(&rec.b),
            Some(pa) if fast_parse_person_id(&rec.b) == Some(pid) => Some(pa),
            _ => None,
        };
        let Some(other) = other_opt else {
            continue;
        };
        let Some(o) = db.people.get(other) else {
            continue;
        };
        if !o.alive {
            continue;
        }
        if pin
            .get("su_do")
            .and_then(Value::as_str)
            .is_some_and(|m| m != pid_s)
            && o.realm_index > p_realm
            && !masters.contains(&other)
        {
            masters.push(other);
        }
        if pin.contains_key("dao_lu")
            && !p_loc.is_empty()
            && o.location_id.as_deref() == Some(p_loc)
            && !dl_partners.contains(&other)
        {
            dl_partners.push(other);
        }
    }
    dl_partners.sort_by(|a, b| a.cmp_numeric(*b));
    masters.sort_by(|a, b| a.cmp_numeric(*b));
    let same_rows = p.tie_rows.len() == dl_partners.len() + masters.len()
        && dl_partners.iter().enumerate().all(|(i, &d)| {
            let r = &p.tie_rows[i];
            r.source == "dao_lu"
                && r.stat == "cultivation_speed_pct"
                && r.value.to_bits() == cfg.daolu_cult_pct.to_bits()
                && fast_parse_person_id(&r.with) == Some(d)
        })
        && masters.iter().enumerate().all(|(i, &m)| {
            let r = &p.tie_rows[dl_partners.len() + i];
            r.source == "master"
                && r.stat == "cultivation_speed_pct"
                && r.value.to_bits() == cfg.master_cult_pct.to_bits()
                && fast_parse_person_id(&r.with) == Some(m)
        });
    if same_rows {
        return relocated_partner;
    }
    let mut rows = Vec::with_capacity(dl_partners.len() + masters.len());
    for &d in dl_partners.iter() {
        rows.push(sim_data::records_entities::TieRowRecord {
            stat: "cultivation_speed_pct".to_owned(),
            value: cfg.daolu_cult_pct,
            source: "dao_lu".to_owned(),
            with: d.to_string(),
        });
    }
    for &m in masters.iter() {
        rows.push(sim_data::records_entities::TieRowRecord {
            stat: "cultivation_speed_pct".to_owned(),
            value: cfg.master_cult_pct,
            source: "master".to_owned(),
            with: m.to_string(),
        });
    }
    if let Some(pm) = db.people.get_mut(pid) {
        pm.tie_rows = rows;
    }
    relocated_partner
}
