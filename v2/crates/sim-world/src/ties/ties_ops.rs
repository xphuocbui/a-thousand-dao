//! Core relationship tie operations, Formula A/B strengths, and 6/16 caps.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, TieId};
use sim_data::TieRecord;
use sim_state::WorldDb;

/// Configuration matching `assets/data/npc_relationships.json`.
#[derive(Debug, Clone)]
pub struct TiesConfig {
    pub pin_kin: f64,
    pub pin_su_do: f64,
    pub pin_ket_nghia: f64,
    pub pin_dao_lu: f64,
    pub pin_companion: f64,
    pub feud_weight: f64,
    pub soft_friend: f64,
    pub soft_rival: f64,
    pub soft_enmity: f64,
    pub debt_debtor: f64,
    pub debt_creditor: f64,
    pub rate_friend: i64,
    pub rate_rival: i64,
    pub rate_enmity: i64,
    pub rate_debt: i64,
    pub cap_ordinary: usize,
    pub cap_notable: usize,
    pub soft_reserve_ordinary: usize,
    pub soft_reserve_notable: usize,
    pub met_notable_max: usize,
    pub feud_threshold: i64,
    pub inherit_feud_max: usize,
    pub inherit_enmity: i64,
    pub inherit_debt: f64,
    pub mourner_max: usize,
    pub master_cult_pct: f64,
    pub daolu_cult_pct: f64,
    pub hook_slice_k: usize,
    pub rival_gap: f64,
    pub rival_power_ratio: f64,
    pub delta_betrayal_enmity: i64,
    pub delta_repay_friend: i64,
    pub delta_close_fight_rival: i64,
}

impl Default for TiesConfig {
    fn default() -> Self {
        Self {
            pin_kin: 30.0,
            pin_su_do: 30.0,
            pin_ket_nghia: 40.0,
            pin_dao_lu: 50.0,
            pin_companion: 20.0,
            feud_weight: -60.0,
            soft_friend: 25.0,
            soft_rival: -10.0,
            soft_enmity: -50.0,
            debt_debtor: 30.0,
            debt_creditor: 10.0,
            rate_friend: 100,
            rate_rival: 100,
            rate_enmity: 50,
            rate_debt: 25,
            cap_ordinary: 6,
            cap_notable: 16,
            soft_reserve_ordinary: 2,
            soft_reserve_notable: 4,
            met_notable_max: 500,
            feud_threshold: 90,
            inherit_feud_max: 3,
            inherit_enmity: 50,
            inherit_debt: 0.5,
            mourner_max: 5,
            master_cult_pct: 5.0,
            daolu_cult_pct: 8.0,
            hook_slice_k: 32,
            rival_gap: 100.0,
            rival_power_ratio: 0.85,
            delta_betrayal_enmity: 70,
            delta_repay_friend: 30,
            delta_close_fight_rival: 30,
        }
    }
}

impl TiesConfig {
    /// Returns the fade rate (in hundredths per season) for `rate_key`.
    #[must_use]
    pub fn fade_rate(&self, rate_key: &str) -> i64 {
        match rate_key {
            "friend" => self.rate_friend,
            "rival" => self.rate_rival,
            "enmity" => self.rate_enmity,
            "debt" => self.rate_debt,
            _ => 100,
        }
    }

    fn pin_weight(&self, kind: &str) -> f64 {
        match kind {
            "kin" => self.pin_kin,
            "su_do" => self.pin_su_do,
            "ket_nghia" => self.pin_ket_nghia,
            "dao_lu" => self.pin_dao_lu,
            "companion" => self.pin_companion,
            _ => 0.0,
        }
    }

    fn soft_weight(&self, kind: &str) -> f64 {
        match kind {
            "friend" => self.soft_friend,
            "rival" => self.soft_rival,
            "enmity" => self.soft_enmity,
            _ => 0.0,
        }
    }
}

/// Input for [`write_soft`].
#[derive(Debug, Clone)]
pub struct SoftWrite {
    pub holder: PersonId,
    pub other: PersonId,
    pub kind: String,
    pub delta_units: i64,
    pub season: i64,
    pub outside_cap: bool,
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
    let has_feud = rec
        .feud
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| m.contains_key(&a_s));
    let feud = if has_feud { cfg.feud_weight } else { 0.0 };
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
    if p.is_player
        || p.realm_index >= 3
        || p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
        || matches!(
            p.sect_rank.as_deref(),
            Some("truong_lao" | "tong_chu" | "thai_thuong" | "retired_head" | "khach_khanh")
        )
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
        let outside = rec
            .outside_cap
            .as_ref()
            .and_then(Value::as_str)
            .is_some_and(|s| s == pid_s);
        if !outside {
            out.push(tid);
        }
    }
    out.sort_by(|a, b| a.cmp_numeric(*b));
    out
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

/// Ensures a canonical tie record exists between `(a, b)` ordered numerically.
pub fn ensure_tie_record(db: &mut WorldDb, a: PersonId, b: PersonId) -> TieId {
    if let Some(tid) = db.tie_by_pair(a, b) {
        return tid;
    }
    let (lo, hi) = ordered_pair(a, b);
    let raw = db.alloc_id("ties");
    let tid = TieId::from_u32(raw).unwrap_or(TieId::new(std::num::NonZeroU32::MIN));
    let rec = TieRecord {
        id: tid.to_string(),
        a: lo.to_string(),
        b: hi.to_string(),
        ..TieRecord::default()
    };
    db.upsert_tie(tid, rec);
    tid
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

/// Writes or increments a soft relation (`friend`, `rival`, `enmity`) on `(holder, other)`.
pub fn write_soft(cfg: &TiesConfig, db: &mut WorldDb, req: &SoftWrite) {
    let holder = req.holder;
    let other = req.other;
    if holder == other || req.delta_units <= 0 {
        return;
    }
    let norm_kind = match req.kind.as_str() {
        "grudge" => "enmity",
        "acquaintance" | "bond" => "friend",
        other_k => other_k,
    };
    let tid = ensure_tie_record(db, holder, other);
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let delta_h = req.delta_units.saturating_mul(100);
    if norm_kind == "enmity" {
        let holder_s = holder.to_string();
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
        let next_s = (prev + delta_h).min(10_000);
        dir.insert(
            holder_s.clone(),
            json!({"s": next_s, "set": req.season, "cause": req.cause}),
        );
        soft.insert("dir".to_owned(), Value::Object(dir));
        rec.soft = Some(Value::Object(soft));
        if req.outside_cap {
            rec.outside_cap = Some(Value::String(holder_s));
        }
    } else {
        // Never wipe active directional `enmity` with a lower-priority `friend`/`rival` write.
        let has_active_enmity = rec
            .soft
            .as_ref()
            .and_then(Value::as_object)
            .filter(|m| m.get("kind").and_then(Value::as_str) == Some("enmity"))
            .and_then(|m| m.get("dir"))
            .and_then(Value::as_object)
            .is_some_and(|dir| {
                dir.values().any(|entry| {
                    entry
                        .as_object()
                        .is_some_and(|em| s_now(cfg, "enmity", em, req.season) > 0)
                })
            });
        if has_active_enmity {
            return;
        }
        let prev = rec
            .soft
            .as_ref()
            .and_then(Value::as_object)
            .filter(|m| m.get("kind").and_then(Value::as_str) == Some(norm_kind))
            .map_or(0, |m| s_now(cfg, norm_kind, m, req.season));
        let next_s = (prev + delta_h).min(10_000);
        rec.soft = Some(json!({
            "kind": norm_kind,
            "s": next_s,
            "set": req.season,
            "cause": req.cause,
        }));
    }
    db.upsert_tie(tid, rec);
    db.mark_hook_dirty(holder);
    db.mark_hook_dirty(other);
}

/// Writes or increments a debt (`debtor` owes `creditor`).
pub fn write_debt(
    cfg: &TiesConfig,
    db: &mut WorldDb,
    debtor: PersonId,
    creditor: PersonId,
    delta_units: i64,
    season: i64,
    cause: Value,
) {
    if debtor == creditor || delta_units <= 0 {
        return;
    }
    let tid = ensure_tie_record(db, debtor, creditor);
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let prev = debt_s(cfg, &rec, season);
    let next_s = (prev + delta_units.saturating_mul(100)).min(10_000);
    rec.debt = Some(json!({
        "debtor": debtor.to_string(),
        "s": next_s,
        "set": season,
        "cause": cause,
    }));
    db.upsert_tie(tid, rec);
}

/// Marks a directed blood feud (`holder -> target`).
pub fn set_feud(
    db: &mut WorldDb,
    holder: PersonId,
    target: PersonId,
    inherited: bool,
    generation: i64,
    cause: Value,
) {
    if holder == target {
        return;
    }
    let tid = ensure_tie_record(db, holder, target);
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let mut feud = match rec.feud.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    feud.insert(
        holder.to_string(),
        json!({"inherited": inherited, "generation": generation, "cause": cause}),
    );
    rec.feud = Some(Value::Object(feud));
    db.upsert_tie(tid, rec);
    db.mark_hook_dirty(holder);
    db.mark_hook_dirty(target);
}

fn is_empty_record(rec: &TieRecord) -> bool {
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
    let no_soft = rec.soft.is_none();
    let no_debt = rec.debt.is_none();
    let no_fav = match rec.favour.as_ref() {
        Some(Value::String(s)) => s.is_empty(),
        Some(Value::Object(m)) => m.is_empty(),
        _ => true,
    };
    no_pin && no_feud && no_soft && no_debt && no_fav
}
