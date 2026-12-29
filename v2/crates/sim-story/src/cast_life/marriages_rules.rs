//! Marriage eligibility rules, celibacy/rank guards, past-tie/kin/su_do checks, and
//! active-war pair checks extracted from `cast_life::marriages` (`<= 780` LOC).

use serde_json::Value;
use sim_core::PersonId;
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation};
use sim_state::WorldDb;

use crate::cast_life::arrivals::is_player_courting;

const CELIBATE_ELDER_RANKS: [&str; 8] = [
    "tong_chu",
    "truong_lao",
    "thai_thuong",
    "retired_head",
    "pho_tong",
    "pho_tong_chu",
    "khach_khanh",
    "sect_head",
];
const CLOSED_HIGH_RANKS: [&str; 3] = ["thai_thuong", "retired_head", "tong_chu"];

fn authored_rank_lower(p: &sim_data::PersonRecord) -> String {
    p.authored_rank
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| p.extras.get("authored_rank").and_then(Value::as_str))
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase()
}

/// Returns `true` if `p.spouse_id` references a living non-beast person (`RC-004`).
#[must_use]
pub fn has_living_spouse_id(db: &WorldDb, p: &sim_data::PersonRecord) -> bool {
    p.spouse_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<PersonId>().ok())
        .and_then(|sp| db.people.get(sp))
        .is_some_and(|sp| sp.alive && !sp.is_beast)
}

/// Returns `true` if `pid` holds any living `dao_lu` pin in `db.ties_by_person`.
#[must_use]
pub fn has_living_dao_lu_tie(db: &WorldDb, pid: PersonId) -> bool {
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let is_dl = rec
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|p| {
                p.get("dao_lu")
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            });
        if !is_dl {
            continue;
        }
        let other = sim_world::ties::ties_ops::other_endpoint(rec, pid);
        if other.is_some_and(|oid| db.people.get(oid).is_some_and(|p| p.alive)) {
            return true;
        }
    }
    false
}

/// Resolves `pid`'s master ID slice without allocating.
#[must_use]
pub(crate) fn master_id_str(db: &WorldDb, pid: PersonId) -> Option<&str> {
    if let Some(m) = db
        .people
        .get(pid)
        .and_then(|p| p.master_id.as_deref())
        .filter(|s| !s.is_empty())
    {
        return Some(m);
    }
    let mut pid_buf = [0_u8; 16];
    let pid_s = crate::story_facts::fmt_pid_stack(pid, &mut pid_buf);
    for &tid in db.ties_by_person(pid) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        if let Some(master_s) = rec
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|p| p.get("su_do"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty() && *s != pid_s)
        {
            return Some(master_s);
        }
    }
    None
}

/// Resolves `pid`'s master ID string from `PersonRecord::master_id` or a `su_do` pin.
#[must_use]
pub fn master_id_of(db: &WorldDb, pid: PersonId) -> Option<String> {
    master_id_str(db, pid).map(str::to_owned)
}

/// Returns `true` if `p` is blocked by sect celibacy or `CLOSED_HIGH_RANKS` without an explicit
/// `romance_open == Some(true)` opt-in override (v1 `world_builder.gd:1708` sets `false` on normal NPCs).
#[must_use]
pub fn is_high_rank_or_celibate_blocked(db: &WorldDb, p: &sim_data::PersonRecord) -> bool {
    if p.romance_open == Some(true) {
        return false;
    }
    if is_celibate_blocked(db, p) {
        return true;
    }
    let rk = p
        .sect_rank
        .as_deref()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let auth_rk = authored_rank_lower(p);
    CLOSED_HIGH_RANKS.contains(&rk.as_str()) || CLOSED_HIGH_RANKS.contains(&auth_rk.as_str())
}

/// Returns `true` if `w_tie_queue` already contains a pending `dao_lu` or `ket_nghia` pin touching `(a, b)`.
#[must_use]
pub fn has_pending_dao_lu_or_ket_nghia(db: &WorldDb, a: PersonId, b: PersonId) -> bool {
    let Some(qmap) = db.world.w_tie_queue.as_ref() else {
        return false;
    };
    let mut a_buf = [0_u8; 16];
    let mut b_buf = [0_u8; 16];
    let a_s = crate::story_facts::fmt_pid_stack(a, &mut a_buf);
    let b_s = crate::story_facts::fmt_pid_stack(b, &mut b_buf);
    for key in ["queue", "items", "ops"] {
        let Some(Value::Array(arr)) = qmap.get(key) else {
            continue;
        };
        for item in arr {
            let raw_kind = item
                .get("kind")
                .or_else(|| item.get("op"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let payload = item.get("payload").unwrap_or(item);
            let pk = match raw_kind {
                "pinned" => payload
                    .get("pk")
                    .or_else(|| item.get("pk"))
                    .and_then(Value::as_str)
                    .unwrap_or(""),
                "pin_dao_lu" => "dao_lu",
                "pin_ket_nghia" => "ket_nghia",
                _ => "",
            };
            if pk != "dao_lu" && pk != "ket_nghia" {
                continue;
            }
            let qa = payload
                .get("a")
                .or_else(|| item.get("a"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let qb = payload
                .get("b")
                .or_else(|| item.get("b"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if pk == "dao_lu" && (qa == a_s || qb == a_s || qa == b_s || qb == b_s) {
                return true;
            }
            if pk == "ket_nghia" && ((qa == a_s && qb == b_s) || (qa == b_s && qb == a_s)) {
                return true;
            }
        }
    }
    false
}

/// Returns `true` if sect marriage policy forbids `pid` from marrying.
#[must_use]
pub fn is_celibate_blocked(db: &WorldDb, p: &sim_data::PersonRecord) -> bool {
    let Some(sid) = p.parsed_sect_id() else {
        return false;
    };
    let Some(sect) = db.sects.get(sid) else {
        return false;
    };
    let policy = sect
        .marriage_policy
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or("open")
        .trim()
        .to_ascii_lowercase();
    if policy == "celibate_strict" {
        return true;
    }
    if policy == "celibate_elders" {
        let rk = p
            .sect_rank
            .as_deref()
            .unwrap_or("")
            .trim()
            .to_ascii_lowercase();
        let auth_rk = authored_rank_lower(p);
        return CELIBATE_ELDER_RANKS.contains(&rk.as_str())
            || CELIBATE_ELDER_RANKS.contains(&auth_rk.as_str());
    }
    false
}

/// Collects direct children of `pid` from `parent_id`/`co_parent_id` and `extras["children"]` (`RC4A-P1-10`).
#[must_use]
pub(crate) fn children_of(db: &WorldDb, pid: PersonId) -> Vec<String> {
    let mut out: Vec<String> = sim_world::ties::families::children_of(db, pid)
        .into_iter()
        .map(|c| c.to_string())
        .collect();
    if let Some(p) = db.people.get(pid) {
        for key in ["children", "kids"] {
            if let Some(arr) = p.extras.get(key).and_then(Value::as_array) {
                for v in arr {
                    let cid = v
                        .as_str()
                        .or_else(|| v.get("id").and_then(Value::as_str))
                        .unwrap_or("")
                        .trim();
                    if !cid.is_empty() && !out.iter().any(|x| x == cid) {
                        out.push(cid.to_owned());
                    }
                }
            }
        }
    }
    out
}

/// Canonical marriage eligibility guard (`can_pair_marry`) for procedural marriages.
/// Blocks self, beasts, dead, vowed/married, celibate sects, warring sects, kin,
/// master-disciple (`su_do`), sworn siblings (`ket_nghia`), past ties, active feuds/enmity,
/// living `dao_lu` pins, and player-courted NPCs.
#[must_use]
pub fn can_pair_marry(db: &WorldDb, a: PersonId, b: PersonId, player_id: Option<PersonId>) -> bool {
    can_pair_marry_with_war_policy(db, a, b, player_id, false, true)
}

/// Extended [`can_pair_marry`] with explicit `allow_vow_break` (mirrors v1 `CastLifeEngine.can_pair_marry`,
/// permitting war-ending authored royal marriages and war-crossed courtships).
#[must_use]
pub fn can_pair_marry_ex(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    player_id: Option<PersonId>,
    allow_vow_break: bool,
) -> bool {
    can_pair_marry_with_war_policy(db, a, b, player_id, allow_vow_break, false)
}

pub(crate) fn can_pair_marry_with_war_policy(
    db: &WorldDb,
    a: PersonId,
    b: PersonId,
    player_id: Option<PersonId>,
    allow_vow_break: bool,
    reject_warring_sects: bool,
) -> bool {
    if a == b {
        return false;
    }
    let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
        return false;
    };
    if !pa.alive || !pb.alive || pa.is_beast || pb.is_beast {
        return false;
    }
    if reject_warring_sects {
        let sa = pa.sect_id.as_deref().unwrap_or("");
        let sb = pb.sect_id.as_deref().unwrap_or("");
        if are_sects_at_war(db, sa, sb) {
            return false;
        }
    }
    let (a_str, b_str) = (a.to_string(), b.to_string());
    let abs_now = crate::story_facts::abs_season_of_db(db);
    let cached = crate::data_cache::story_data();
    for (pid, p, other_s) in [(a, pa, b_str.as_str()), (b, pb, a_str.as_str())] {
        if p.age < 18.0
            || has_living_spouse_id(db, p)
            || has_living_dao_lu_tie(db, pid)
            || crate::story_facts::is_elderly_visage(&cached.facts, p)
            || crate::story_facts::is_in_mourning(p, abs_now)
        {
            return false;
        }
        if crate::data_cache::has_past_tie_with(p, other_s) {
            return false;
        }
        let ms = p
            .marital_status
            .as_deref()
            .unwrap_or("single")
            .trim()
            .to_ascii_lowercase();
        if ms == "married" {
            return false;
        }
        if !allow_vow_break {
            if matches!(ms.as_str(), "vowed_widow" | "vowed" | "solitary") {
                return false;
            }
            if crate::story_facts::person_has_any_trait(
                p,
                &[
                    "vowed",
                    "vowed_widow",
                    "solitary",
                    "celibate_strict",
                    "celibate_elders",
                ],
            ) {
                return false;
            }
            // Match v1 `cast_life_engine.gd:2220-2240`: NPC-to-NPC checks enforce sect celibacy,
            // never player-proposal `CLOSED_HIGH_RANKS`.
            if is_celibate_blocked(db, p) {
                return false;
            }
        }
    }
    if has_pending_dao_lu_or_ket_nghia(db, a, b) {
        return false;
    }
    if is_player_courting(db, a, player_id) || is_player_courting(db, b, player_id) {
        return false;
    }
    let tie = db.tie_by_pair(a, b).and_then(|tid| db.ties.get(tid));
    let pin_has = |k: &str| {
        tie.and_then(|t| t.pin.as_ref())
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                pin.get(k)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            })
    };
    let a_kids = children_of(db, a);
    let b_kids = children_of(db, b);
    if shares_kin_relation(&a_str, pa, &b_str, pb, pin_has("kin"), &a_kids, &b_kids) {
        return false;
    }
    let share_parent = [pa.parent_id.as_deref(), pa.co_parent_id.as_deref()]
        .into_iter()
        .flatten()
        .any(|ap| {
            !ap.is_empty()
                && [pb.parent_id.as_deref(), pb.co_parent_id.as_deref()]
                    .into_iter()
                    .flatten()
                    .any(|bp| !bp.is_empty() && ap == bp)
        });
    if share_parent {
        return false;
    }
    let a_master = master_id_str(db, a);
    let b_master = master_id_str(db, b);
    if shares_su_do_relation(&a_str, pa, &b_str, pb, pin_has("su_do"), a_master, b_master) {
        return false;
    }
    if pin_has("ket_nghia") || pin_has("dao_lu") {
        return false;
    }
    if let Some(t) = tie {
        if t.feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|f| !f.is_empty())
        {
            return false;
        }
        let ties_cfg = sim_world::ties::ties_ops::TiesConfig::default();
        if t.soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("enmity")
            && sim_world::ties::ties_ops::soft_level(&ties_cfg, t, abs_now) > 0
        {
            return false;
        }
    }
    true
}

/// Returns `true` when `sa` and `sb` share an active war record or sect `war` relation/list entry
/// across `"a"/"d"`, `"a"/"b"`, `"attacker"/"defender"`, and Array/Object `s.wars` shapes (`RC4A-P3-10`).
pub(crate) fn are_sects_at_war(db: &WorldDb, sa: &str, sb: &str) -> bool {
    if sa.is_empty() || sb.is_empty() || sa == sb {
        return false;
    }
    if let Some(wars) = db.world.w_wars.as_ref().and_then(|m| m.get("wars")) {
        let entries: Vec<&Value> = match wars {
            Value::Array(a) => a.iter().collect(),
            Value::Object(m) => m.values().collect(),
            _ => Vec::new(),
        };
        for w in entries {
            if w.get("status").and_then(Value::as_str).unwrap_or("active") != "active" {
                continue;
            }
            let a = w
                .get("a")
                .or_else(|| w.get("attacker"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let d = w
                .get("d")
                .or_else(|| w.get("defender"))
                .or_else(|| w.get("b"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if (a == sa && d == sb) || (a == sb && d == sa) {
                return true;
            }
        }
    }
    for (src_s, dst_s) in [(sa, sb), (sb, sa)] {
        if let Ok(sid) = src_s.parse::<sim_core::SectId>()
            && let Some(s) = db.sects.get(sid)
        {
            if s.relation
                .as_ref()
                .and_then(|r| r.get(dst_s))
                .and_then(Value::as_str)
                == Some("war")
            {
                return true;
            }
            match s.wars.as_ref() {
                Some(Value::Array(arr)) if arr.iter().any(|v| v.as_str() == Some(dst_s)) => {
                    return true;
                }
                Some(Value::Object(map)) if map.contains_key(dst_s) => {
                    return true;
                }
                _ => {}
            }
        }
    }
    false
}
