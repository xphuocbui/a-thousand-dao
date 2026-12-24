//! Exact 7-pass `S8b_ties` tick with numeric `_id_key` ordering and betrayal bond severing.
//!
//! Mirrors `src/gameplay/relationships/tie_tick.gd`. Zero randomness: deterministic
//! queue order followed by numeric `PersonId::cmp_numeric` / `TieId::cmp_numeric`.

use serde_json::{Map, Value, json};
use sim_core::{IdKey, OrdMap, PersonId, TieId};
use sim_state::WorldDb;

use crate::ties::tie_inherit::inherit_on_death;
use crate::ties::ties_ops::{self, SoftWrite, TiesConfig};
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
    let ops = drain_queue(db);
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
    for op in &live {
        if let TieOp::Pinned {
            a,
            b,
            pk,
            allow_taboo,
        } = op
        {
            let ok = if pk == "dao_lu" {
                ties_pin::pin_dao_lu(db, *a, *b, abs_season, *allow_taboo)
            } else {
                ties_pin::add_pinned(db, *a, *b, pk, abs_season)
            };
            if ok {
                touched.insert(*a, ());
                touched.insert(*b, ());
            }
        }
    }
    for op in deferred_new {
        apply_soft_or_debt(cfg, db, op, abs_season, &mut touched);
        match op {
            TieOp::Soft { holder, other, .. } => {
                res.evictions += evict_to_limit(cfg, db, *holder, abs_season);
                res.evictions += evict_to_limit(cfg, db, *other, abs_season);
            }
            TieOp::Debt {
                debtor, creditor, ..
            } => {
                res.evictions += evict_to_limit(cfg, db, *debtor, abs_season);
                res.evictions += evict_to_limit(cfg, db, *creditor, abs_season);
            }
            _ => {}
        }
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
            .and_then(|s| s.get("set"))
            .and_then(Value::as_i64)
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
            if let Some(target) = ties_ops::other_endpoint(&rec, h) {
                ties_ops::set_feud(db, h, target, false, 0, cause);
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
            if !db.ties_by_person(pid).is_empty() {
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
                    if let Ok(a) = rec.a.parse::<PersonId>() {
                        pids.push(a);
                    }
                    if let Ok(b) = rec.b.parse::<PersonId>() {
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
    for &pid in &pids {
        recompute_person_hook(db, cfg, pid, &mut dl_partners, &mut masters);
    }
    pids.len()
}

fn recompute_person_hook(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    pid: PersonId,
    dl_partners: &mut Vec<PersonId>,
    masters: &mut Vec<PersonId>,
) {
    let Some(p) = db.people.get(pid) else {
        return;
    };
    if !p.alive {
        if let Some(pm) = db.people.get_mut(pid) {
            pm.tie_rows.clear();
        }
        return;
    }
    let p_realm = p.realm_index;
    let p_loc = p.location_id.as_deref().unwrap_or("");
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
        let Some(other) = ties_ops::other_endpoint(rec, pid) else {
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
}

struct BetrayalReq<'a> {
    betrayed: PersonId,
    betrayer: PersonId,
    delta_enmity: Option<i64>,
    cause: &'a Value,
    season: i64,
}

fn apply_betrayal(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    req: BetrayalReq<'_>,
    touched: &mut OrdMap<PersonId, ()>,
) {
    let (betrayed, betrayer, season) = (req.betrayed, req.betrayer, req.season);
    touched.insert(betrayed, ());
    touched.insert(betrayer, ());
    // CRITICAL (Mutation Bug #9, commit 5e225e476):
    // Betrayal MUST sever active `ket_nghia`, `dao_lu`, and `su_do` bonds on BOTH endpoints.
    if let Some(tid) = db.tie_by_pair(betrayed, betrayer)
        && let Some(mut rec) = db.ties.get(tid).cloned()
    {
        if let Some(Value::Object(mut pin)) = rec.pin.take() {
            for k in ["ket_nghia", "dao_lu", "su_do"] {
                if pin.remove(k).is_some() {
                    ties_pin::end_part(db, betrayed, betrayer, k, "betrayed", season);
                }
            }
            if !pin.is_empty() {
                rec.pin = Some(Value::Object(pin));
            }
        }
        rec.favour = Some(Value::String(String::new()));
        db.upsert_tie(tid, rec);
    }
    let betrayed_s = betrayed.to_string();
    let betrayer_s = betrayer.to_string();
    if let Some(p) = db.people.get_mut(betrayed)
        && p.spouse_id.as_deref() == Some(betrayer_s.as_str())
    {
        p.spouse_id = None;
        p.marital_status = Some("divorced".to_owned());
    }
    if let Some(p) = db.people.get_mut(betrayer)
        && p.spouse_id.as_deref() == Some(betrayed_s.as_str())
    {
        p.spouse_id = None;
        p.marital_status = Some("divorced".to_owned());
    }
    let delta = req.delta_enmity.unwrap_or(cfg.delta_betrayal_enmity);
    ties_ops::write_soft(
        cfg,
        db,
        &SoftWrite {
            holder: betrayed,
            other: betrayer,
            kind: "enmity".to_owned(),
            delta_units: delta,
            season,
            outside_cap: false,
            cause: req.cause.clone(),
        },
    );
}

fn apply_repay(
    db: &mut WorldDb,
    cfg: &TiesConfig,
    debtor: PersonId,
    creditor: PersonId,
    season: i64,
    touched: &mut OrdMap<PersonId, ()>,
) {
    let Some(tid) = db.tie_by_pair(debtor, creditor) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    if rec.debt.is_none() {
        return;
    }
    rec.debt = None;
    let is_friend_or_empty = rec
        .soft
        .as_ref()
        .and_then(Value::as_object)
        .is_none_or(|s| s.get("kind").and_then(Value::as_str) == Some("friend"));
    if is_friend_or_empty {
        let cur = ties_ops::soft_s(cfg, &rec, debtor, season);
        let next_s = cur.max(100 * cfg.delta_repay_friend);
        rec.soft = Some(json!({
            "kind": "friend", "s": next_s, "set": season, "cause": {"kind": "repaid"},
        }));
    }
    db.upsert_tie(tid, rec);
    touched.insert(debtor, ());
    touched.insert(creditor, ());
}

fn op_names_dead(op: &TieOp, dead: &OrdMap<PersonId, TieOp>) -> bool {
    match op {
        TieOp::Death { dead: d, .. } => dead.contains_key(d),
        TieOp::Betrayal {
            betrayed, betrayer, ..
        } => dead.contains_key(betrayed) || dead.contains_key(betrayer),
        TieOp::End { a, b, .. } | TieOp::Pinned { a, b, .. } => {
            dead.contains_key(a) || dead.contains_key(b)
        }
        TieOp::Repay { debtor, creditor }
        | TieOp::Debt {
            debtor, creditor, ..
        } => dead.contains_key(debtor) || dead.contains_key(creditor),
        TieOp::Notability { pid } => dead.contains_key(pid),
        TieOp::Soft { holder, other, .. } => dead.contains_key(holder) || dead.contains_key(other),
    }
}

fn part_exists(cfg: &TiesConfig, db: &WorldDb, op: &TieOp, season: i64) -> bool {
    match op {
        TieOp::Debt {
            debtor, creditor, ..
        } => db
            .tie_by_pair(*debtor, *creditor)
            .and_then(|tid| db.ties.get(tid))
            .is_some_and(|r| ties_ops::debt_s(cfg, r, season) > 0),
        TieOp::Soft {
            holder, other, sk, ..
        } => db
            .tie_by_pair(*holder, *other)
            .and_then(|tid| db.ties.get(tid))
            .is_some_and(|r| {
                r.soft
                    .as_ref()
                    .and_then(Value::as_object)
                    .and_then(|s| s.get("kind"))
                    .and_then(Value::as_str)
                    == Some(sk.as_str())
                    && ties_ops::soft_s(cfg, r, *holder, season) > 0
            }),
        _ => false,
    }
}

fn apply_soft_or_debt(
    cfg: &TiesConfig,
    db: &mut WorldDb,
    op: &TieOp,
    season: i64,
    touched: &mut OrdMap<PersonId, ()>,
) {
    match op {
        TieOp::Soft {
            holder,
            other,
            sk,
            delta,
            cause,
        } => {
            ties_ops::write_soft(
                cfg,
                db,
                &SoftWrite {
                    holder: *holder,
                    other: *other,
                    kind: sk.clone(),
                    delta_units: *delta,
                    season,
                    outside_cap: false,
                    cause: cause.clone(),
                },
            );
            touched.insert(*holder, ());
            touched.insert(*other, ());
        }
        TieOp::Debt {
            debtor,
            creditor,
            delta,
            cause,
        } => {
            ties_ops::write_debt(cfg, db, *debtor, *creditor, *delta, season, cause.clone());
            touched.insert(*debtor, ());
            touched.insert(*creditor, ());
        }
        _ => {}
    }
}

fn drain_queue(db: &mut WorldDb) -> Vec<TieOp> {
    let Some(queue_map) = db.world.w_tie_queue.as_mut() else {
        return Vec::new();
    };
    let mut raw_entries = Vec::new();
    for key in ["items", "queue"] {
        if let Some(Value::Array(arr)) = queue_map.get_mut(&key.to_owned()) {
            raw_entries.append(arr);
        }
    }
    raw_entries.iter().filter_map(parse_tie_op).collect()
}

fn parse_tie_op(val: &Value) -> Option<TieOp> {
    let obj = val.as_object()?;
    let raw_kind = obj
        .get("kind")
        .or_else(|| obj.get("op"))
        .and_then(Value::as_str)?;
    let payload = obj.get("payload").and_then(Value::as_object).unwrap_or(obj);
    let parse_pid = |m: &Map<String, Value>, k: &str| -> Option<PersonId> {
        m.get(k)
            .or_else(|| obj.get(k))
            .and_then(Value::as_str)
            .and_then(|s| s.parse().ok())
    };
    let str_or = |k: &str, d: &str| -> String {
        payload
            .get(k)
            .or_else(|| obj.get(k))
            .and_then(Value::as_str)
            .unwrap_or(d)
            .to_owned()
    };
    let delta_opt = || -> Option<i64> {
        payload
            .get("delta")
            .or_else(|| payload.get("s"))
            .or_else(|| obj.get("delta"))
            .or_else(|| obj.get("s"))
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64)))
    };
    let (kind, kind_suffix) = if let Some(pk) = raw_kind.strip_prefix("pin_") {
        ("pinned", Some(pk))
    } else if let Some(sk) = raw_kind.strip_prefix("soft_") {
        ("soft", Some(sk))
    } else {
        (raw_kind, None)
    };
    match kind {
        "death" => Some(TieOp::Death {
            dead: parse_pid(payload, "dead").or_else(|| parse_pid(obj, "a"))?,
            killer: parse_pid(payload, "killer").or_else(|| parse_pid(obj, "b")),
            known: payload
                .get("known")
                .and_then(Value::as_bool)
                .unwrap_or(true),
            place: str_or("place", ""),
            cause: str_or("cause", ""),
            event_id: str_or("event", ""),
        }),
        "betrayal" => Some(TieOp::Betrayal {
            betrayed: parse_pid(payload, "betrayed").or_else(|| parse_pid(obj, "a"))?,
            betrayer: parse_pid(payload, "betrayer").or_else(|| parse_pid(obj, "b"))?,
            delta_enmity: delta_opt(),
            cause: payload
                .get("cause")
                .cloned()
                .unwrap_or_else(|| json!({"kind": "betrayal"})),
        }),
        "end" => Some(TieOp::End {
            a: parse_pid(payload, "a").or_else(|| parse_pid(obj, "a"))?,
            b: parse_pid(payload, "b").or_else(|| parse_pid(obj, "b"))?,
            reason: str_or("reason", "parted"),
        }),
        "repay" => Some(TieOp::Repay {
            debtor: parse_pid(payload, "debtor").or_else(|| parse_pid(obj, "a"))?,
            creditor: parse_pid(payload, "creditor").or_else(|| parse_pid(obj, "b"))?,
        }),
        "notability" => Some(TieOp::Notability {
            pid: parse_pid(payload, "pid").or_else(|| parse_pid(obj, "a"))?,
        }),
        "soft" => {
            let raw_sk = kind_suffix
                .map(str::to_owned)
                .unwrap_or_else(|| str_or("sk", "friend"));
            let sk = match raw_sk.as_str() {
                "grudge" => "enmity".to_owned(),
                "acquaintance" | "bond" => "friend".to_owned(),
                _ => raw_sk,
            };
            let delta = delta_opt().unwrap_or_else(|| i64::from(kind_suffix.is_some()));
            Some(TieOp::Soft {
                holder: parse_pid(payload, "holder").or_else(|| parse_pid(obj, "a"))?,
                other: parse_pid(payload, "other").or_else(|| parse_pid(obj, "b"))?,
                sk,
                delta,
                cause: payload.get("cause").cloned().unwrap_or_else(|| json!({})),
            })
        }
        "debt" => Some(TieOp::Debt {
            debtor: parse_pid(payload, "debtor").or_else(|| parse_pid(obj, "a"))?,
            creditor: parse_pid(payload, "creditor").or_else(|| parse_pid(obj, "b"))?,
            delta: delta_opt().unwrap_or(0),
            cause: payload.get("cause").cloned().unwrap_or_else(|| json!({})),
        }),
        "pinned" => {
            let pk = kind_suffix
                .map(str::to_owned)
                .unwrap_or_else(|| str_or("pk", "friend"));
            Some(TieOp::Pinned {
                a: parse_pid(payload, "a").or_else(|| parse_pid(obj, "a"))?,
                b: parse_pid(payload, "b").or_else(|| parse_pid(obj, "b"))?,
                pk,
                allow_taboo: payload
                    .get("allow_taboo")
                    .or_else(|| obj.get("allow_taboo"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
            })
        }
        _ => None,
    }
}
