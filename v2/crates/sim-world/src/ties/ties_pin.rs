//! Pinned bond lifecycle (`dao_lu`, `ket_nghia`, `su_do`, `kin`) and tie end cleanup.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, TieId};
use sim_state::WorldDb;

use crate::memories;
use crate::ties::ties_ops::{dao_lu_of, has_pin, master_of, try_ensure_tie_record};

const CELIBATE_ELDER_RANKS: &[&str] = &[
    "tong_chu",
    "truong_lao",
    "thai_thuong",
    "pho_tong",
    "pho_tong_chu",
    "retired_head",
    "khach_khanh",
];

fn is_pinned_part(kind: &str) -> bool {
    matches!(kind, "kin" | "su_do" | "ket_nghia" | "dao_lu" | "companion")
}

fn entry_matches_id(e: &Value, id_s: &str) -> bool {
    e.as_str() == Some(id_s)
        || e.get("id").and_then(Value::as_str) == Some(id_s)
        || e.get("master_id").and_then(Value::as_str) == Some(id_s)
        || e.get("other_id").and_then(Value::as_str) == Some(id_s)
}

fn has_past_spouse(p: &sim_data::PersonRecord, other_s: &str) -> bool {
    p.past_spouses.iter().any(|e| entry_matches_id(e, other_s))
}

fn has_past_su_do(p: &sim_data::PersonRecord, other_s: &str) -> bool {
    p.past_su_do.iter().any(|e| entry_matches_id(e, other_s))
}

fn has_past_ket_nghia(p: &sim_data::PersonRecord, other_s: &str) -> bool {
    p.extras
        .get("past_ket_nghia")
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|e| entry_matches_id(e, other_s)))
}

/// Parses an integer or finite JSON float season timestamp (`RC3B-P2-10`).
pub(crate) fn read_season_i64(v: &Value) -> Option<i64> {
    v.as_i64()
        .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
}

/// Stamps `mourning_until` preserving `existing.max(until)` (`RC3B-P2-10`).
pub(crate) fn stamp_mourning_until(p: &mut sim_data::PersonRecord, until: i64) {
    let prev = p
        .extras
        .get("mourning_until")
        .and_then(read_season_i64)
        .unwrap_or(i64::MIN);
    p.extras
        .insert("mourning_until".to_owned(), Value::from(prev.max(until)));
}

fn has_celibacy_or_widow_vow(db: &WorldDb, p: &sim_data::PersonRecord) -> bool {
    if matches!(
        p.marital_status.as_deref(),
        Some("vowed" | "vowed_widow" | "solitary")
    ) {
        return true;
    }
    // Honor `romance_open` exemption matching `v1:ties.gd:328-329`.
    if p.romance_open == Some(true) {
        return false;
    }
    if let Some(sid) = p.parsed_sect_id()
        && let Some(sect) = db.sects.get(sid)
    {
        let pol = sect
            .marriage_policy
            .as_ref()
            .and_then(Value::as_str)
            .unwrap_or("open");
        if pol.eq_ignore_ascii_case("celibate_strict") {
            return true;
        }
        if pol.eq_ignore_ascii_case("celibate_elders") {
            let is_elder = [p.authored_rank.as_deref(), p.sect_rank.as_deref()]
                .into_iter()
                .flatten()
                .any(|rk| CELIBATE_ELDER_RANKS.contains(&rk.to_ascii_lowercase().as_str()));
            if is_elder {
                return true;
            }
        }
    }
    p.traits.iter().any(|t| {
        matches!(
            t.as_str(),
            Some("vowed" | "vowed_widow" | "solitary" | "celibate_strict" | "celibate_elders")
        )
    })
}

fn is_parent_child_pair(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    let a_s = a.to_string();
    let b_s = b.to_string();
    if let Some(pa) = db.people.get(a)
        && (pa.parent_id.as_deref() == Some(b_s.as_str())
            || pa.co_parent_id.as_deref() == Some(b_s.as_str()))
    {
        return true;
    }
    if let Some(pb) = db.people.get(b)
        && (pb.parent_id.as_deref() == Some(a_s.as_str())
            || pb.co_parent_id.as_deref() == Some(a_s.as_str()))
    {
        return true;
    }
    false
}

/// Pins a `dao_lu` bond enforcing mutual exclusion, age/alive/vow/bigamy/kin/past-tie guards.
pub fn pin_dao_lu(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    season: i64,
    allow_taboo: bool,
) -> bool {
    pin_dao_lu_checked(db, a, b, season, allow_taboo, true)
}

/// Pins a `dao_lu` bond with optional `authored` flag (non-authored calls also enforce `notable`).
pub fn pin_dao_lu_checked(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    season: i64,
    allow_taboo: bool,
    authored: bool,
) -> bool {
    pin_dao_lu_full(db, a, b, season, allow_taboo, authored, false)
}

/// Options for [`pin_dao_lu_ex`] separating `allow_taboo` from `rekindled` (`RC15-3B-P2-03`).
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct DaoLuOpts {
    pub allow_taboo: bool,
    pub authored: bool,
    pub allow_vow_break: bool,
    pub rekindled: bool,
}

/// Pins a `dao_lu` bond with explicit `allow_taboo`, `authored`, and `allow_vow_break` controls
/// (`IC-M2-02` / `CS-3B-01`).
pub fn pin_dao_lu_full(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    season: i64,
    allow_taboo: bool,
    authored: bool,
    allow_vow_break: bool,
) -> bool {
    pin_dao_lu_ex(
        db,
        a,
        b,
        season,
        DaoLuOpts {
            allow_taboo,
            authored,
            allow_vow_break,
            rekindled: false,
        },
    )
}

/// Pins a `dao_lu` bond with distinct `allow_taboo` and `rekindled` controls (`RC15-3B-P2-03`).
pub fn pin_dao_lu_ex(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    season: i64,
    opts: DaoLuOpts,
) -> bool {
    let DaoLuOpts {
        allow_taboo,
        authored,
        allow_vow_break,
        rekindled,
    } = opts;
    if a == b {
        return false;
    }
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return false;
    };
    if !pa.alive || !pb.alive || pa.is_beast || pb.is_beast {
        return false;
    }
    // Idempotent when already dao_lu with each other (`ties.gd:565-577`, `RC15-3B-P2-03`).
    if has_pin(db, a, b, "dao_lu") {
        sync_spouse_pair(db, a, b);
        return true;
    }
    if pa.age < 18.0 || pb.age < 18.0 {
        return false;
    }
    if !authored && !crate::ties::ties_ops::notable(db, a) && !crate::ties::ties_ops::notable(db, b)
    {
        return false;
    }
    if !allow_vow_break && (has_celibacy_or_widow_vow(db, pa) || has_celibacy_or_widow_vow(db, pb))
    {
        return false;
    }
    let a_s = a.to_string();
    let b_s = b.to_string();
    // Enforce mourning cooldown taking `max(mourning_until, mourning_cd_until)` (`IC-M2-02` / `RC3B-P2-10`).
    for who in [pa, pb] {
        let m1 = who
            .extras
            .get("mourning_until")
            .and_then(read_season_i64)
            .unwrap_or(-1);
        let m2 = who
            .extras
            .get("mourning_cd_until")
            .and_then(read_season_i64)
            .unwrap_or(-1);
        if m1.max(m2) > season {
            return false;
        }
    }
    // `ket_nghia <-> dao_lu` (current or past) is unconditionally mutually exclusive (`ties.gd:546-564`, `RC3B-P1-01`).
    if has_pin(db, a, b, "ket_nghia")
        || has_past_ket_nghia(pa, &b_s)
        || has_past_ket_nghia(pb, &a_s)
    {
        return false;
    }
    if !allow_taboo {
        // Direct O(1) parent/co_parent lookup avoids dual full `db.people` scans (`RC03-P3-06`).
        if has_pin(db, a, b, "kin") || is_parent_child_pair(db, a, b) || has_pin(db, a, b, "su_do")
        {
            return false;
        }
    }
    // Reject remarrying a past spouse unless `rekindled` (`ties.gd:571`, `RC15-3B-P2-03`),
    // and reject past `su_do` unless `allow_taboo`.
    if !rekindled && (has_past_spouse(pa, &b_s) || has_past_spouse(pb, &a_s)) {
        return false;
    }
    if !allow_taboo && (has_past_su_do(pa, &b_s) || has_past_su_do(pb, &a_s)) {
        return false;
    }
    // Reject unclosed marriage partner / unpaired `"married"` status / bigamy.
    for (who, other_s) in [(a, b_s.as_str()), (b, a_s.as_str())] {
        let Some(pw) = db.people.get(who) else {
            return false;
        };
        if let Some(sp_s) = pw.spouse_id.as_deref()
            && !sp_s.is_empty()
            && sp_s != other_s
            && sp_s
                .parse::<PersonId>()
                .ok()
                .and_then(|sp| db.people.get(sp))
                .is_some_and(|p| p.alive)
        {
            return false;
        }
        if !authored
            && !allow_vow_break
            && pw.marital_status.as_deref() == Some("married")
            && pw.spouse_id.as_deref() != Some(other_s)
        {
            return false;
        }
        if dao_lu_of(db, who).is_some_and(|d| d.to_string() != other_s) {
            return false;
        }
    }
    let Some(tid) = try_ensure_tie_record(db, a, b) else {
        return false;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return false;
    };
    let mut pin = match rec.pin.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    pin.insert("dao_lu".to_owned(), Value::Bool(true));
    rec.pin = Some(Value::Object(pin));
    rec.outside_cap = None;
    db.upsert_tie(tid, rec);
    sync_spouse_pair(db, a, b);
    let year = (season / 4) as i32;
    let s = (season.rem_euclid(4)) as u32;
    memories::record_structured_memory(
        db,
        a,
        memories::MemoryInput {
            kind: "dao_lu_bond",
            event_id: "",
            text_key: "mem.dao_lu_bond",
            counterpart: Some(b),
            year,
            season: s,
        },
    );
    memories::record_structured_memory(
        db,
        b,
        memories::MemoryInput {
            kind: "dao_lu_bond",
            event_id: "",
            text_key: "mem.dao_lu_bond",
            counterpart: Some(a),
            year,
            season: s,
        },
    );
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
    true
}

/// Pins a tie kind (`kin`, `ket_nghia`, `companion`, `dao_lu`, or `su_do` where `a` is master)
/// with authored/divine authority (`authored = true`).
pub fn add_pinned(db: &mut WorldDb, a: PersonId, b: PersonId, kind: &str, season: i64) -> bool {
    add_pinned_checked(db, a, b, kind, season, false, true)
}

/// Pins a tie kind with explicit `allow_taboo` guard and non-authored Rule 6 checks (`RC6-03-P1-27`).
pub fn add_pinned_opts(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    kind: &str,
    season: i64,
    allow_taboo: bool,
) -> bool {
    add_pinned_checked(db, a, b, kind, season, allow_taboo, false)
}

/// Pins a tie kind with explicit `allow_taboo` and `authored` flags, enforcing Rule 6 `notable`
/// gating on non-authored `"dao_lu"` and `"ket_nghia"` and forwarding `"dao_lu"` through
/// [`pin_dao_lu_checked`] (`RC6-03-P1-27`).
pub fn add_pinned_checked(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    kind: &str,
    season: i64,
    allow_taboo: bool,
    authored: bool,
) -> bool {
    if a == b || !is_pinned_part(kind) {
        return false;
    }
    if kind == "dao_lu" {
        return pin_dao_lu_checked(db, a, b, season, allow_taboo, authored);
    }
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return false;
    };
    if matches!(kind, "su_do" | "ket_nghia")
        && (!pa.alive || !pb.alive || pa.is_beast || pb.is_beast)
    {
        return false;
    }
    if kind == "kin" && !authored && (!pa.alive || !pb.alive) {
        return false;
    }
    let a_s = a.to_string();
    let b_s = b.to_string();
    if kind == "ket_nghia"
        && !authored
        && !crate::ties::ties_ops::notable(db, a)
        && !crate::ties::ties_ops::notable(db, b)
    {
        return false;
    }
    if kind == "companion" {
        let involves_player = pa.is_player || pb.is_player;
        if !involves_player {
            return false;
        }
    }
    if kind == "ket_nghia" {
        // Match `ties.gd:756-770`: `ket_nghia` unconditionally forbids `dao_lu`, spouses/past
        // spouses, and `su_do`/past `su_do`; past `ket_nghia` respects `allow_taboo` (`RC3B-P2-10`).
        if has_pin(db, a, b, "dao_lu")
            || has_pin(db, a, b, "su_do")
            || pa.spouse_id.as_deref() == Some(b_s.as_str())
            || pb.spouse_id.as_deref() == Some(a_s.as_str())
            || has_past_spouse(pa, &b_s)
            || has_past_spouse(pb, &a_s)
            || has_past_su_do(pa, &b_s)
            || has_past_su_do(pb, &a_s)
        {
            return false;
        }
        if !allow_taboo && (has_past_ket_nghia(pa, &b_s) || has_past_ket_nghia(pb, &a_s)) {
            return false;
        }
    }
    if kind == "su_do" {
        // Match `ties.gd:771-778`: `ket_nghia`/past `ket_nghia` and reverse master are unconditional;
        // `dao_lu`/spouse/past spouse/past `su_do` check respects `allow_taboo` (`RC3B-P2-10`).
        if has_pin(db, a, b, "ket_nghia")
            || has_past_ket_nghia(pa, &b_s)
            || has_past_ket_nghia(pb, &a_s)
            || pa.master_id.as_deref() == Some(b_s.as_str())
        {
            return false;
        }
        if !allow_taboo
            && (has_pin(db, a, b, "dao_lu")
                || pa.spouse_id.as_deref() == Some(b_s.as_str())
                || pb.spouse_id.as_deref() == Some(a_s.as_str())
                || has_past_spouse(pa, &b_s)
                || has_past_spouse(pb, &a_s)
                || has_past_su_do(pa, &b_s)
                || has_past_su_do(pb, &a_s))
        {
            return false;
        }
        if master_of(db, b).is_some_and(|m| m != a) {
            return false;
        }
        let reversed = db
            .tie_by_pair(a, b)
            .and_then(|tid| db.ties.get(tid))
            .and_then(|rec| rec.pin.as_ref())
            .and_then(Value::as_object)
            .and_then(|pin| pin.get("su_do"))
            .and_then(Value::as_str)
            == Some(b_s.as_str());
        if reversed {
            return false;
        }
    }
    let Some(tid) = try_ensure_tie_record(db, a, b) else {
        return false;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return false;
    };
    let mut pin = match rec.pin.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let val = if kind == "su_do" {
        Value::String(a.to_string())
    } else {
        Value::Bool(true)
    };
    pin.insert(kind.to_owned(), val);
    rec.pin = Some(Value::Object(pin));
    rec.outside_cap = None;
    db.upsert_tie(tid, rec);
    if kind == "su_do"
        && let Some(disciple) = db.people.get_mut(b)
    {
        disciple.master_id = Some(a.to_string());
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
    true
}

/// Cleans up side effects when one pinned or debt part ends (`dao_lu`, `ket_nghia`, `su_do`).
pub fn end_part(db: &mut WorldDb, a: PersonId, b: PersonId, part: &str, reason: &str, season: i64) {
    end_part_inner(db, a, b, part, reason, season, None);
}

pub(crate) fn end_part_with_betrayer(
    db: &mut WorldDb,
    betrayed: PersonId,
    betrayer: PersonId,
    part: &str,
    season: i64,
) {
    end_part_inner(
        db,
        betrayed,
        betrayer,
        part,
        "betrayed",
        season,
        Some(betrayer),
    );
}

fn end_reason_news_token(reason: &str) -> &'static str {
    // Match v1 `ties.gd:34-47` NEWS reason table (`RC3B-P3-09`).
    match reason {
        "avenged" => "ties.news.avenged",
        "slain" => "ties.news.slain",
        "target_died" => "ties.news.target_died",
        "holder_died" => "ties.news.holder_died",
        "betrayed" => "ties.news.betrayed",
        "repaid" => "ties.news.repaid",
        "parted" => "ties.news.parted",
        _ => "",
    }
}

fn record_betrayal_for_victim(
    db: &mut WorldDb,
    victim: PersonId,
    other: PersonId,
    other_s: &str,
    year: i32,
    season: u32,
) {
    memories::record_structured_memory(
        db,
        victim,
        memories::MemoryInput {
            kind: "betrayal",
            event_id: "",
            text_key: "mem.betrayal",
            counterpart: Some(other),
            year,
            season,
        },
    );
    memories::append_life_ledger(
        db,
        victim,
        &memories::LedgerEntryInput {
            kind: "betrayal",
            importance: 8,
            event_id: "",
            text_key: "ledger.betrayal",
            year,
            season,
            other_id: other_s,
        },
    );
}

fn end_part_inner(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    part: &str,
    reason: &str,
    season: i64,
    betrayer_opt: Option<PersonId>,
) {
    let year = (season / 4) as i32;
    let s = (season.rem_euclid(4)) as u32;
    let a_s = a.to_string();
    let b_s = b.to_string();
    match part {
        "dao_lu" => {
            clear_spouse_field(db, a, &b_s, reason, year, s);
            clear_spouse_field(db, b, &a_s, reason, year, s);
        }
        "su_do" => {
            let cleared_a = clear_master_field(db, a, &b_s, reason);
            let cleared_b = clear_master_field(db, b, &a_s, reason);
            // Record deduped `past_su_do` even when imported `su_do` ties lacked a mirrored `master_id` (`RC15-3B-P3-03`).
            if !cleared_a && !cleared_b {
                record_past_su_do_dedup(db, a, &b_s, reason);
                record_past_su_do_dedup(db, b, &a_s, reason);
            }
        }
        "ket_nghia" => {
            record_past_ket_nghia(db, a, &b_s);
            record_past_ket_nghia(db, b, &a_s);
        }
        _ => {}
    }
    if reason == "betrayed" && matches!(part, "dao_lu" | "ket_nghia" | "su_do") {
        if betrayer_opt != Some(a) {
            record_betrayal_for_victim(db, a, b, &b_s, year, s);
        }
        if betrayer_opt != Some(b) {
            record_betrayal_for_victim(db, b, a, &a_s, year, s);
        }
    }
    if is_pinned_part(part) {
        let news_tok = end_reason_news_token(reason);
        let mut data = json!({
            "has_pin": true,
            "tie_kind": part,
            "part": part,
            "reason": reason,
        })
        .as_object()
        .cloned()
        .unwrap_or_default();
        if !news_tok.is_empty() {
            data.insert("news".to_owned(), Value::String(news_tok.to_owned()));
        }
        let _ = crate::bilingual::log_bilingual(
            db,
            crate::bilingual::BilingualEvent {
                year: i64::from(year),
                season: i64::from(s),
                event_type: "tie_end".to_owned(),
                en: format!("Bond ({part}) between {a_s} and {b_s} ended ({reason})."),
                vi: format!("Duyên ({part}) giữa {a_s} và {b_s} kết thúc ({reason})."),
                people: vec![a_s, b_s],
                data,
                news: !news_tok.is_empty(),
                ..crate::bilingual::BilingualEvent::default()
            },
        );
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

fn record_past_ket_nghia(db: &mut WorldDb, pid: PersonId, other_s: &str) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    if p.is_beast {
        return;
    }
    let mut arr = match p.extras.get("past_ket_nghia") {
        Some(Value::Array(a)) => a.clone(),
        _ => Vec::new(),
    };
    // Match v1 `npc_agency_guards.gd:441-445`: store plain person ID strings in `past_ket_nghia`.
    if !arr.iter().any(|e| entry_matches_id(e, other_s)) {
        arr.push(Value::String(other_s.to_owned()));
        p.extras
            .insert("past_ket_nghia".to_owned(), Value::Array(arr));
    }
}

/// Ends and removes an entire tie record, firing cleanup for every active pin part.
pub fn end_record(db: &mut WorldDb, tid: TieId, reason: &str, season: i64) {
    let Some(rec) = db.remove_tie(tid) else {
        return;
    };
    let (Ok(a), Ok(b)) = (rec.a.parse::<PersonId>(), rec.b.parse::<PersonId>()) else {
        return;
    };
    if let Some(Value::Object(pin)) = rec.pin.as_ref() {
        for k in ["dao_lu", "su_do", "ket_nghia", "kin", "companion"] {
            if pin.contains_key(k) {
                end_part(db, a, b, k, reason, season);
            }
        }
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

fn sync_spouse_pair(db: &mut WorldDb, a: PersonId, b: PersonId) {
    if let Some(pa) = db.people.get_mut(a) {
        pa.spouse_id = Some(b.to_string());
        pa.marital_status = Some("married".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.spouse_id = Some(a.to_string());
        pb.marital_status = Some("married".to_owned());
    }
}

fn is_death_end_reason(reason: &str) -> bool {
    matches!(
        reason.trim().to_ascii_lowercase().as_str(),
        "partner_died"
            | "target_died"
            | "holder_died"
            | "slain"
            | "avenged"
            | "died"
            | "natural_death"
    )
}

fn clear_spouse_field(
    db: &mut WorldDb,
    pid: PersonId,
    other_s: &str,
    reason: &str,
    year: i32,
    season: u32,
) {
    let other_info = other_s
        .parse::<PersonId>()
        .ok()
        .and_then(|oid| db.people.get(oid))
        .map(|o| {
            (
                o.alive,
                o.name.clone(),
                o.realm_index,
                o.born_year,
                o.death_year.unwrap_or(i64::from(year)),
            )
        });
    let other_dead = other_info.as_ref().is_some_and(|(alive, ..)| !*alive);
    let ended_by_death = is_death_end_reason(reason) || other_dead;
    if let Some(p) = db.people.get_mut(pid) {
        if p.spouse_id.as_deref() == Some(other_s) {
            p.spouse_id = None;
        }
        p.extras.shift_remove("co_residing_with");
        p.extras.shift_remove("co_residing");
        if !p.alive && ended_by_death {
            return;
        }
        let already = p.past_spouses.iter().any(|e| entry_matches_id(e, other_s));
        if !already {
            p.past_spouses.push(json!({
                "id": other_s,
                "reason": reason,
                "year": year,
                "season": season,
            }));
        }
        if ended_by_death {
            if !matches!(
                p.marital_status.as_deref(),
                Some("widowed" | "widowed_open" | "vowed_widow")
            ) {
                p.marital_status = Some(crate::ties::families::widow_status_for(p).to_owned());
            }
            let (other_name, other_realm, other_born, other_dy) = match other_info {
                Some((_, nm, rl, by, dy)) => (nm, rl, by, dy),
                None => (other_s.to_owned(), 0, None, i64::from(year)),
            };
            if p.late_spouse.is_none() {
                p.late_spouse = Some(Value::String(other_name.clone()));
            }
            if p.late_dao_lu.is_none() {
                p.late_dao_lu = Some(json!({
                    "id": other_s,
                    "name": other_name,
                    "realm_index": other_realm,
                    "born_year": other_born,
                    "death_year": other_dy,
                }));
            }
            stamp_mourning_until(p, i64::from(year) * 4 + i64::from(season) + 1);
        } else if reason == "divorced" {
            p.marital_status = Some("divorced".to_owned());
            stamp_mourning_until(p, i64::from(year) * 4 + i64::from(season) + 1);
        } else if reason == "betrayed" || reason == "parted" {
            p.marital_status = Some("single".to_owned());
        }
    }
}

fn record_past_su_do_dedup(db: &mut WorldDb, pid: PersonId, other_s: &str, reason: &str) {
    if let Some(p) = db.people.get_mut(pid)
        && !p.is_beast
        && !has_past_su_do(p, other_s)
    {
        p.past_su_do
            .push(json!({"master_id": other_s, "reason": reason}));
    }
}

fn clear_master_field(db: &mut WorldDb, pid: PersonId, other_s: &str, reason: &str) -> bool {
    if let Some(p) = db.people.get_mut(pid)
        && p.master_id.as_deref() == Some(other_s)
    {
        if !has_past_su_do(p, other_s) {
            p.past_su_do
                .push(json!({"master_id": other_s, "reason": reason}));
        }
        p.master_id = None;
        return true;
    }
    false
}
