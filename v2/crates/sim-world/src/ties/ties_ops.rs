//! Core relationship tie operations, Formula A/B strengths, and 6/16 caps.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, TieId};
use sim_data::TieRecord;
use sim_state::WorldDb;

#[path = "ties_cfg.rs"]
mod ties_cfg;
#[path = "ties_ops_debt_feud.rs"]
mod ties_ops_debt_feud;

pub use ties_cfg::TiesConfig;
pub use ties_ops_debt_feud::{
    DebtWriteReq, ensure_tie_record, set_feud, set_feud_at, try_ensure_tie_record, write_debt,
    write_debt_opts,
};

/// Input for [`write_soft`].
#[derive(Debug, Clone)]
pub struct SoftWrite {
    pub holder: PersonId,
    pub other: PersonId,
    pub kind: String,
    pub delta_units: i64,
    pub season: i64,
    pub outside_cap: bool,
    pub deed: bool,
    pub floor: bool,
    pub cause: Value,
}

/// Orders `(a, b)` numerically (`p2 < p10`) matching `WorldDb::tie_by_pair`.
#[must_use]
pub fn ordered_pair(a: PersonId, b: PersonId) -> (PersonId, PersonId) {
    if a.cmp_numeric(b) != std::cmp::Ordering::Greater {
        (a, b)
    } else {
        (b, a)
    }
}

/// Returns the opposite endpoint of `rec` relative to `pid`.
#[must_use]
pub fn other_endpoint(rec: &TieRecord, pid: PersonId) -> Option<PersonId> {
    let pa = rec.a.parse::<PersonId>().ok()?;
    let pb = rec.b.parse::<PersonId>().ok()?;
    if pa == pid {
        Some(pb)
    } else if pb == pid {
        Some(pa)
    } else {
        None
    }
}

/// Formula B current strength in hundredths (`0..=10_000`) at `season`.
#[must_use]
pub fn s_now(cfg: &TiesConfig, rate_key: &str, part: &Map<String, Value>, season: i64) -> i64 {
    let s = part.get("s").and_then(Value::as_i64).unwrap_or(0);
    if s <= 0 {
        return 0;
    }
    let set = part.get("set").and_then(Value::as_i64).unwrap_or(season);
    if season <= set {
        return s;
    }
    let rate = cfg.fade_rate(rate_key).max(1);
    (s - rate * (season - set)).max(0)
}

/// Current soft strength (hundredths) held by `holder` on `rec`.
#[must_use]
pub fn soft_s(cfg: &TiesConfig, rec: &TieRecord, holder: PersonId, season: i64) -> i64 {
    let Some(Value::Object(soft)) = rec.soft.as_ref() else {
        return 0;
    };
    let kind = soft.get("kind").and_then(Value::as_str).unwrap_or("");
    if kind == "enmity" {
        let holder_s = holder.to_string();
        let Some(Value::Object(dir)) = soft.get("dir") else {
            return 0;
        };
        let Some(Value::Object(entry)) = dir.get(&holder_s) else {
            return 0;
        };
        return s_now(cfg, "enmity", entry, season);
    }
    if kind == "friend" || kind == "rival" {
        return s_now(cfg, kind, soft, season);
    }
    0
}

/// Record-level soft strength (larger direction in hundredths).
#[must_use]
pub fn soft_level(cfg: &TiesConfig, rec: &TieRecord, season: i64) -> i64 {
    let Some(Value::Object(soft)) = rec.soft.as_ref() else {
        return 0;
    };
    let kind = soft.get("kind").and_then(Value::as_str).unwrap_or("");
    if kind == "enmity" {
        let Some(Value::Object(dir)) = soft.get("dir") else {
            return 0;
        };
        let mut best = 0i64;
        for v in dir.values() {
            if let Value::Object(entry) = v {
                best = best.max(s_now(cfg, "enmity", entry, season));
            }
        }
        return best;
    }
    if kind == "friend" || kind == "rival" {
        return s_now(cfg, kind, soft, season);
    }
    0
}

/// Current debt strength (hundredths) at `season`.
#[must_use]
pub fn debt_s(cfg: &TiesConfig, rec: &TieRecord, season: i64) -> i64 {
    let Some(Value::Object(debt)) = rec.debt.as_ref() else {
        return 0;
    };
    s_now(cfg, "debt", debt, season)
}

/// Returns `true` when `rec` counts as pinned (pin kind, feud, or favour owed).
#[must_use]
pub fn is_pinned(rec: &TieRecord) -> bool {
    if let Some(Value::Object(pin)) = rec.pin.as_ref()
        && !pin.is_empty()
    {
        return true;
    }
    if let Some(Value::Object(feud)) = rec.feud.as_ref()
        && !feud.is_empty()
    {
        return true;
    }
    match rec.favour.as_ref() {
        Some(Value::String(s)) => !s.is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        _ => false,
    }
}

/// Rule 7 eviction strength (larger of soft level and debt).
#[must_use]
pub fn evict_s(cfg: &TiesConfig, rec: &TieRecord, season: i64) -> i64 {
    soft_level(cfg, rec, season).max(debt_s(cfg, rec, season))
}

/// Formula A tie opinion term (`a -> b`).
#[must_use]
pub fn tie_value(cfg: &TiesConfig, db: &WorldDb, a: PersonId, b: PersonId, season: i64) -> f64 {
    tie_parts(cfg, db, a, b, season).0
}

/// Feud plus soft-enmity opinion component (`a -> b`).
#[must_use]
pub fn enmity_value(cfg: &TiesConfig, db: &WorldDb, a: PersonId, b: PersonId, season: i64) -> f64 {
    tie_parts(cfg, db, a, b, season).1
}

fn tie_parts(cfg: &TiesConfig, db: &WorldDb, a: PersonId, b: PersonId, season: i64) -> (f64, f64) {
    let Some(tid) = db.tie_by_pair(a, b) else {
        return (0.0, 0.0);
    };
    let Some(rec) = db.ties.get(tid) else {
        return (0.0, 0.0);
    };
    let a_s = a.to_string();
    let mut best_pin = 0.0_f64;
    if let Some(Value::Object(pin)) = rec.pin.as_ref() {
        for k in pin.keys() {
            best_pin = best_pin.max(cfg.pin_weight(k));
        }
    }
    let feud = rec
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(&a_s))
        .map_or(0.0, |entry| {
            entry
                .get("intensity")
                .and_then(Value::as_f64)
                .filter(|&v| v.is_finite() && v > 0.0)
                .map_or(cfg.feud_weight, |v| {
                    -(v.clamp(cfg.feud_weight.abs(), 100.0))
                })
        });
    let mut soft_term = 0.0;
    let mut soft_kind = "";
    if let Some(Value::Object(soft)) = rec.soft.as_ref() {
        soft_kind = soft.get("kind").and_then(Value::as_str).unwrap_or("");
        soft_term = cfg.soft_weight(soft_kind) * (soft_s(cfg, rec, a, season) as f64) / 10_000.0;
    }
    let ds = debt_s(cfg, rec, season);
    let debt_term = if ds > 0 {
        let debtor = rec
            .debt
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|d| d.get("debtor"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let w = if debtor == a_s {
            cfg.debt_debtor
        } else {
            cfg.debt_creditor
        };
        w * (ds as f64) / 10_000.0
    } else {
        0.0
    };
    let enmity = feud
        + if soft_kind == "enmity" {
            soft_term
        } else {
            0.0
        };
    (best_pin + feud + soft_term + debt_term, enmity)
}

/// Returns `true` when `(a, b)` holds pinned kind `kind`.
#[must_use]
pub fn has_pin(db: &WorldDb, a: PersonId, b: PersonId, kind: &str) -> bool {
    db.tie_by_pair(a, b)
        .and_then(|tid| db.ties.get(tid))
        .and_then(|rec| rec.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key(kind))
}

/// Living `dao_lu` spouse of `pid`, if any.
#[must_use]
pub fn dao_lu_of(db: &WorldDb, pid: PersonId) -> Option<PersonId> {
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let has_dl = rec
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|pin| pin.contains_key("dao_lu"));
        if !has_dl {
            continue;
        }
        if let Some(other) = other_endpoint(rec, pid)
            && db.people.get(other).is_some_and(|p| p.alive)
        {
            return Some(other);
        }
    }
    None
}

/// Living master of `disciple_id`, if any.
#[must_use]
pub fn master_of(db: &WorldDb, disciple_id: PersonId) -> Option<PersonId> {
    let self_s = disciple_id.to_string();
    for &tid in db.ties_by_person(disciple_id) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let master_s = rec
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|pin| pin.get("su_do"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if !master_s.is_empty()
            && master_s != self_s
            && let Ok(mid) = master_s.parse::<PersonId>()
            && db.people.get(mid).is_some_and(|p| p.alive)
        {
            return Some(mid);
        }
    }
    None
}

/// Rule 6 notability check (cast, elder/head rank, realm >= 3, player, or on player's met list).
#[must_use]
pub fn notable(db: &WorldDb, pid: PersonId) -> bool {
    let Some(p) = db.people.get(pid) else {
        return false;
    };
    let is_notable_rank = |rk: Option<&str>| {
        matches!(
            rk,
            Some("truong_lao" | "tong_chu" | "thai_thuong" | "retired_head" | "khach_khanh")
        )
    };
    if p.is_player
        || p.realm_index >= 3
        || p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
        || is_notable_rank(p.authored_rank.as_deref())
        || is_notable_rank(p.sect_rank.as_deref())
    {
        return true;
    }
    if let Some(player_id) = db.ledger.player_id()
        && let Some(pl) = db.people.get(player_id)
    {
        let pid_s = pid.to_string();
        return pl
            .met_list
            .iter()
            .any(|v| v.as_str() == Some(pid_s.as_str()));
    }
    false
}

/// Rule 5 tie cap (`6` ordinary / `16` notable).
#[must_use]
pub fn cap(cfg: &TiesConfig, db: &WorldDb, pid: PersonId) -> usize {
    if notable(db, pid) {
        cfg.cap_notable
    } else {
        cfg.cap_ordinary
    }
}

/// Returns soft-only ties counting against `pid`'s soft cap (excluding `outside_cap`).
#[must_use]
pub fn soft_only(db: &WorldDb, pid: PersonId) -> Vec<TieId> {
    let pid_s = pid.to_string();
    let mut out = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        if is_pinned(rec) {
            continue;
        }
        let outside = is_outside_cap(rec.outside_cap.as_ref(), &pid_s);
        if !outside {
            out.push(tid);
        }
    }
    out.sort_by(|a, b| a.cmp_numeric(*b));
    out
}

fn is_outside_cap(val: Option<&Value>, pid_s: &str) -> bool {
    match val {
        Some(Value::String(s)) => s == pid_s,
        Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(pid_s)),
        _ => false,
    }
}

fn add_outside_cap(field: &mut Option<Value>, pid_s: String) {
    match field.take() {
        Some(Value::String(existing)) if !existing.is_empty() && existing != pid_s => {
            *field = Some(Value::Array(vec![
                Value::String(existing),
                Value::String(pid_s),
            ]));
        }
        Some(Value::String(existing)) if existing == pid_s => {
            *field = Some(Value::String(existing));
        }
        Some(Value::Array(mut arr)) => {
            if !arr.iter().any(|v| v.as_str() == Some(pid_s.as_str())) {
                arr.push(Value::String(pid_s));
            }
            *field = Some(Value::Array(arr));
        }
        _ => {
            *field = Some(Value::String(pid_s));
        }
    }
}

/// Rule 5 soft-only cap: `max(soft_reserve, cap - pinned_count)`.
#[must_use]
pub fn soft_limit(cfg: &TiesConfig, db: &WorldDb, pid: PersonId) -> usize {
    let is_not = notable(db, pid);
    let c = if is_not {
        cfg.cap_notable
    } else {
        cfg.cap_ordinary
    };
    let reserve = if is_not {
        cfg.soft_reserve_notable
    } else {
        cfg.soft_reserve_ordinary
    };
    let pinned_cnt = db
        .ties_by_person(pid)
        .iter()
        .filter(|&&tid| db.ties.get(tid).is_some_and(is_pinned))
        .count();
    reserve.max(c.saturating_sub(pinned_cnt))
}

/// Sweeps faded soft and debt parts on `pid`'s ties, deleting empty records.
pub fn sweep_person(cfg: &TiesConfig, db: &mut WorldDb, pid: PersonId, season: i64) {
    let tids: Vec<TieId> = db.ties_by_person(pid).to_vec();
    for tid in tids {
        sweep_tie_id(cfg, db, tid, season);
    }
}

/// Sweeps faded parts on one tie record, dropping the record if completely empty.
pub fn sweep_tie_id(cfg: &TiesConfig, db: &mut WorldDb, tid: TieId, season: i64) {
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let mut changed = false;
    if let Some(Value::Object(mut soft)) = rec.soft.take() {
        let kind = soft
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if kind == "enmity" {
            if let Some(Value::Object(mut dir)) = soft.remove("dir") {
                dir.retain(|_, v| {
                    v.as_object()
                        .is_some_and(|m| s_now(cfg, "enmity", m, season) > 0)
                });
                if !dir.is_empty() {
                    soft.insert("dir".to_owned(), Value::Object(dir));
                    rec.soft = Some(Value::Object(soft));
                } else {
                    changed = true;
                }
            } else {
                changed = true;
            }
        } else if s_now(cfg, &kind, &soft, season) > 0 {
            rec.soft = Some(Value::Object(soft));
        } else {
            changed = true;
        }
    }
    if let Some(Value::Object(debt)) = rec.debt.take() {
        if s_now(cfg, "debt", &debt, season) > 0 {
            rec.debt = Some(Value::Object(debt));
        } else {
            changed = true;
        }
    }
    if is_empty_record(&rec) {
        let pa = rec.a.parse::<PersonId>().ok();
        let pb = rec.b.parse::<PersonId>().ok();
        let _ = db.remove_tie(tid);
        if let Some(x) = pa {
            db.mark_hook_dirty(x);
        }
        if let Some(y) = pb {
            db.mark_hook_dirty(y);
        }
    } else if changed {
        db.upsert_tie(tid, rec);
    }
}

pub(super) fn tie_set_season(rec: &TieRecord) -> i64 {
    rec.soft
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
        .unwrap_or(0)
}

pub(super) fn collect_evict_candidates(
    cfg: &TiesConfig,
    db: &WorldDb,
    who: PersonId,
    entry_s: i64,
    season: i64,
) -> Option<Vec<TieId>> {
    let mine = soft_only(db, who);
    let limit = soft_limit(cfg, db, who);
    if mine.len() < limit {
        return Some(Vec::new());
    }
    let need = if limit == 0 {
        return None;
    } else {
        (mine.len() + 1).saturating_sub(limit)
    };
    let mut ranked: Vec<(i64, i64, u32, TieId)> = mine
        .into_iter()
        .filter_map(|t| {
            let r = db.ties.get(t)?;
            let ev_s = evict_s(cfg, r, season);
            let set_s = tie_set_season(r);
            let other_id = other_endpoint(r, who).map_or(0, sim_core::IdKey::get);
            Some((ev_s, set_s, other_id, t))
        })
        .collect();
    ranked.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.cmp(&b.1)).then(a.2.cmp(&b.2)));
    if ranked.len() < need {
        return None;
    }
    let max_evicted_s = ranked[need - 1].0;
    if entry_s <= max_evicted_s {
        return None;
    }
    Some(ranked.into_iter().take(need).map(|x| x.3).collect())
}

/// Writes or increments (or weakens when `delta_units < 0`) a soft relation (`friend`, `rival`,
/// `enmity`) on `(holder, other)`.
pub fn write_soft(cfg: &TiesConfig, db: &mut WorldDb, req: &SoftWrite) {
    let holder = req.holder;
    let other = req.other;
    if holder == other || req.delta_units == 0 {
        return;
    }
    let norm_kind = match req.kind.as_str() {
        "grudge" => "enmity",
        "acquaintance" | "bond" => "friend",
        other_k => other_k,
    };
    let delta_h = req.delta_units.saturating_mul(100);
    let entry_s = delta_h.clamp(0, 10_000);
    let existing_tid = db.tie_by_pair(holder, other);
    let is_new = existing_tid.is_none();
    let holder_s = holder.to_string();
    let other_s = other.to_string();

    if existing_tid.is_none() {
        if req.delta_units < 0 {
            return;
        }
        // `outside_cap` exempts only `other`; `holder`'s cap is always enforced (`ties_fast.gd:643-648`).
        let mut to_evict: Vec<TieId> = Vec::new();
        let owners: &[PersonId] = if req.outside_cap {
            &[holder]
        } else {
            &[holder, other]
        };
        for &who in owners {
            let Some(picked) = collect_evict_candidates(cfg, db, who, entry_s, req.season) else {
                return;
            };
            for etid in picked {
                if !to_evict.contains(&etid) {
                    to_evict.push(etid);
                }
            }
        }
        for etid in to_evict {
            crate::ties::ties_pin::end_record(db, etid, "evicted", req.season);
        }
    }
    let Some(tid) = existing_tid.or_else(|| try_ensure_tie_record(db, holder, other)) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    // Match v1 `ties.gd:931-934`: check active feud BEFORE calling `end_part("replaced")`.
    if norm_kind == "enmity"
        && rec
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|f| f.contains_key(&holder_s))
    {
        return;
    }
    let cur_kind = rec
        .soft
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get("kind"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if req.delta_units < 0 && cur_kind != norm_kind {
        return;
    }
    // Match v1 `ties.gd:955-961`: symmetric replacement check bypassed when `req.deed == true`.
    if !cur_kind.is_empty() && cur_kind != norm_kind {
        let cur_lv = soft_level(cfg, &rec, req.season);
        if cur_lv > 0 && !req.deed && delta_h <= cur_lv {
            return;
        }
        if cur_lv > 0 {
            crate::ties::ties_pin::end_part(db, holder, other, &cur_kind, "replaced", req.season);
        }
    }
    if norm_kind == "enmity" {
        let mut soft = match rec.soft.take() {
            Some(Value::Object(m)) if m.get("kind").and_then(Value::as_str) == Some("enmity") => m,
            _ => {
                let mut m = Map::new();
                m.insert("kind".to_owned(), Value::String("enmity".to_owned()));
                m
            }
        };
        let mut dir = match soft.remove("dir") {
            Some(Value::Object(d)) => d,
            _ => Map::new(),
        };
        let prev = dir
            .get(&holder_s)
            .and_then(Value::as_object)
            .map_or(0, |m| s_now(cfg, "enmity", m, req.season));
        if req.delta_units < 0 && prev <= 0 {
            return;
        }
        let next_s = if req.delta_units < 0 {
            (prev + delta_h).max(0)
        } else if req.floor {
            prev.max(delta_h)
        } else {
            prev + delta_h
        }
        .min(10_000);
        if next_s <= 0 {
            dir.remove(&holder_s);
            if !dir.is_empty() {
                soft.insert("dir".to_owned(), Value::Object(dir));
                rec.soft = Some(Value::Object(soft));
            } else {
                rec.soft = None;
            }
        } else {
            dir.insert(
                holder_s,
                json!({"s": next_s, "set": req.season, "cause": req.cause}),
            );
            soft.insert("dir".to_owned(), Value::Object(dir));
            rec.soft = Some(Value::Object(soft));
        }
        // Store `other` (killer) in `outside_cap` only on newly created tie records (`ties.gd:992-996`),
        // never retrofitting onto pre-existing ties (`RC3B-P3-04`). Non-`outside_cap` writes clear
        // `outside_cap` (`RC6-03-P2-28`).
        if is_new && req.outside_cap && next_s > 0 {
            add_outside_cap(&mut rec.outside_cap, other_s);
        } else if !req.outside_cap {
            rec.outside_cap = None;
        }
    } else {
        let prev = rec
            .soft
            .as_ref()
            .and_then(Value::as_object)
            .filter(|m| m.get("kind").and_then(Value::as_str) == Some(norm_kind))
            .map_or(0, |m| s_now(cfg, norm_kind, m, req.season));
        if req.delta_units < 0 && prev <= 0 {
            return;
        }
        let next_s = if req.delta_units < 0 {
            (prev + delta_h).max(0)
        } else if req.floor {
            prev.max(delta_h)
        } else {
            prev + delta_h
        }
        .min(10_000);
        if next_s <= 0 {
            rec.soft = None;
        } else {
            rec.soft = Some(json!({
                "kind": norm_kind,
                "s": next_s,
                "set": req.season,
                "cause": req.cause,
            }));
        }
        if !req.outside_cap {
            rec.outside_cap = None;
        }
    }
    if is_empty_record(&rec) {
        let _ = db.remove_tie(tid);
    } else {
        db.upsert_tie(tid, rec);
    }
    db.mark_hook_dirty(holder);
    db.mark_hook_dirty(other);
}

pub(super) fn is_empty_record(rec: &TieRecord) -> bool {
    let no_pin = !rec
        .pin
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| !m.is_empty());
    let no_feud = !rec
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| !m.is_empty());
    let no_soft = !rec
        .soft
        .as_ref()
        .is_some_and(|v| !matches!(v, Value::Null) && v.as_object().is_none_or(|m| !m.is_empty()));
    let no_debt = !rec
        .debt
        .as_ref()
        .is_some_and(|v| !matches!(v, Value::Null) && v.as_object().is_none_or(|m| !m.is_empty()));
    let no_fav = match rec.favour.as_ref() {
        Some(Value::String(s)) => s.is_empty(),
        Some(Value::Object(m)) => m.is_empty(),
        _ => true,
    };
    no_pin && no_feud && no_soft && no_debt && no_fav
}
