//! Family linkage, sibling kin ties, eldest-first ordering, and widow transitions.

use serde_json::{Value, json};
use sim_core::{IdKey, PersonId};
use sim_state::WorldDb;

use crate::ties::ties_ops::{self, dao_lu_of};
use crate::ties::ties_pin;

const REALM_LIFESPANS: [f64; 5] = [120.0, 200.0, 500.0, 1000.0, 2000.0];
const PARENT_AGE_GAP: f64 = 18.0;

/// Computes canonical widow status (`"widowed_open"` vs `"vowed_widow"`) matching
/// `v1:relationships/families.gd:660-674` (`0.70 * realm_lifespan` and elderly visage/trait).
#[must_use]
pub fn widow_status_for(sp: &sim_data::PersonRecord) -> &'static str {
    if sp.is_player {
        return "widowed_open";
    }
    let vab = sp
        .visual_age_band
        .as_deref()
        .or_else(|| sp.extras.get("visual_age_band").and_then(Value::as_str))
        .unwrap_or("");
    let aged_flag = sp.aged_old
        || sp
            .extras
            .get("aged_old")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || vab.eq_ignore_ascii_case("elderly")
        || sp
            .traits
            .iter()
            .any(|t| matches!(t.as_str(), Some("elderly" | "aged_old")));
    if aged_flag {
        return "vowed_widow";
    }
    let idx = sp.realm_index.clamp(0, 4) as usize;
    let life = REALM_LIFESPANS[idx];
    if sp.age >= 0.70 * life {
        "vowed_widow"
    } else {
        "widowed_open"
    }
}

/// Pre-indexed parent/co-parent -> living children intrusive list avoiding repeated full-table scans.
pub(crate) struct ChildrenIndex {
    head: Vec<u32>,
    nodes: Vec<(PersonId, u32)>,
}

impl ChildrenIndex {
    /// Builds a children index across living records in `db.people` (skips dead siblings, `RC6-03-P1-25`).
    pub(crate) fn from_all_people(db: &WorldDb) -> Self {
        let max_pid = db.people.next_id() as usize + 1;
        let mut idx = Self {
            head: vec![u32::MAX; max_pid],
            nodes: Vec::with_capacity(db.living().len()),
        };
        for (pid, p) in db.people.iter() {
            if !p.alive {
                continue;
            }
            if let Some(par) = p
                .parent_id
                .as_deref()
                .and_then(crate::demographics::s2_people::fast_parse_person_id)
            {
                idx.push_child(par, pid);
            }
            if let Some(cp) = p
                .co_parent_id
                .as_deref()
                .and_then(crate::demographics::s2_people::fast_parse_person_id)
            {
                idx.push_child(cp, pid);
            }
        }
        idx
    }

    pub(crate) fn push_child(&mut self, parent: PersonId, child: PersonId) {
        let idx = parent.get() as usize;
        if idx >= self.head.len() {
            self.head.resize(idx + 1, u32::MAX);
        }
        let next = self.head[idx];
        let node = self.nodes.len() as u32;
        self.nodes.push((child, next));
        self.head[idx] = node;
    }

    fn extend_children(&self, parent: PersonId, out: &mut Vec<PersonId>) {
        let mut cur = self
            .head
            .get(parent.get() as usize)
            .copied()
            .unwrap_or(u32::MAX);
        while cur != u32::MAX {
            let (child, next) = self.nodes[cur as usize];
            if !out.contains(&child) {
                out.push(child);
            }
            cur = next;
        }
    }
}

/// Family kinship namespace mirroring `gameplay/relationships/families.gd`.
pub struct Families;

impl Families {
    /// Links `child` to `parent` (and optional living `dao_lu` co-parent), adding `kin` ties
    /// between parent, co-parent, child, and all existing siblings.
    pub fn link(db: &mut WorldDb, child: PersonId, parent: PersonId, season: i64) {
        Self::link_inner(db, child, parent, season, None);
    }

    /// Links `child` to `parent` using a pre-built [`ChildrenIndex`] to avoid O(P) scans per birth.
    pub(crate) fn link_with_index(
        db: &mut WorldDb,
        child: PersonId,
        parent: PersonId,
        season: i64,
        children_idx: &ChildrenIndex,
    ) {
        Self::link_inner(db, child, parent, season, Some(children_idx));
    }

    fn link_inner(
        db: &mut WorldDb,
        child: PersonId,
        parent: PersonId,
        season: i64,
        children_idx: Option<&ChildrenIndex>,
    ) {
        if child == parent {
            return;
        }
        let child_age = db.people.get(child).map_or(0.0, |c| c.age);
        let co_ok = |cp: PersonId| {
            cp != child
                && cp != parent
                && db.people.get(cp).is_some_and(|p| {
                    p.alive
                        && !p.is_beast
                        && (p.age <= 0.0 || child_age <= 0.0 || p.age >= child_age + PARENT_AGE_GAP)
                })
        };
        let co_parent = dao_lu_of(db, parent)
            .filter(|&cp| co_ok(cp))
            .or_else(|| {
                db.people
                    .get(parent)
                    .and_then(|p| p.spouse_id.as_deref())
                    .and_then(crate::demographics::s2_people::fast_parse_person_id)
                    .filter(|&cp| co_ok(cp))
            })
            .or_else(|| {
                db.people
                    .get(child)
                    .and_then(|c| c.co_parent_id.as_deref())
                    .and_then(|s| s.parse::<PersonId>().ok())
                    .filter(|&cp| co_ok(cp))
            });
        let parent_family = db
            .people
            .get(parent)
            .and_then(|p| p.family_id.clone())
            .unwrap_or_else(|| format!("fam_{parent}"));
        if let Some(par) = db.people.get_mut(parent)
            && par.family_id.is_none()
        {
            par.family_id = Some(parent_family.clone());
        }
        let mut siblings = if let Some(idx) = children_idx {
            let mut s = Vec::with_capacity(4);
            idx.extend_children(parent, &mut s);
            if let Some(cp) = co_parent {
                idx.extend_children(cp, &mut s);
            }
            s.sort_by(|a, b| a.cmp_numeric(*b));
            s
        } else {
            let mut s = children_of(db, parent);
            if let Some(cp) = co_parent {
                for hs in children_of(db, cp) {
                    if !s.contains(&hs) {
                        s.push(hs);
                    }
                }
                s.sort_by(|a, b| a.cmp_numeric(*b));
            }
            s
        };
        if let Some(ch) = db.people.get_mut(child) {
            ch.parent_id = Some(parent.to_string());
            ch.co_parent_id = co_parent.map(|cp| cp.to_string());
            if ch.family_id.is_none() {
                ch.family_id = Some(parent_family);
            }
        }
        let _ = ties_pin::add_pinned(db, parent, child, "kin", season);
        if let Some(cp) = co_parent {
            let _ = ties_pin::add_pinned(db, cp, child, "kin", season);
        }
        for sib in siblings.drain(..) {
            if sib != child && db.people.get(sib).is_some_and(|p| p.alive) {
                let _ = ties_pin::add_pinned(db, sib, child, "kin", season);
            }
        }
    }

    /// Returns all children of `parent` ordered eldest-first `(born_year, numeric id)`.
    #[must_use]
    pub fn children_eldest_first(db: &WorldDb, parent: PersonId) -> Vec<PersonId> {
        let mut kids = children_of(db, parent);
        sort_eldest_first(db, &mut kids);
        kids
    }
}

/// Collects living direct children referencing `parent` via `parent_id` or `co_parent_id`
/// (`world_db.gd:5062-5072`, `RC16-3B-P1-03`).
#[must_use]
pub fn children_of(db: &WorldDb, parent: PersonId) -> Vec<PersonId> {
    let parent_s = parent.to_string();
    let mut kids = Vec::new();
    for (pid, p) in db.people.iter() {
        if p.alive
            && (p.parent_id.as_deref() == Some(parent_s.as_str())
                || p.co_parent_id.as_deref() == Some(parent_s.as_str()))
        {
            kids.push(pid);
        }
    }
    kids.sort_by(|a, b| a.cmp_numeric(*b));
    kids
}

/// Collects all direct children (living or deceased) referencing `parent`.
#[must_use]
pub fn all_children_of(db: &WorldDb, parent: PersonId) -> Vec<PersonId> {
    let parent_s = parent.to_string();
    let mut kids = Vec::new();
    for (pid, p) in db.people.iter() {
        if p.parent_id.as_deref() == Some(parent_s.as_str())
            || p.co_parent_id.as_deref() == Some(parent_s.as_str())
        {
            kids.push(pid);
        }
    }
    kids.sort_by(|a, b| a.cmp_numeric(*b));
    kids
}

/// Sorts `ids` eldest-first by `(born_year, PersonId::cmp_numeric)`.
pub fn sort_eldest_first(db: &WorldDb, ids: &mut [PersonId]) {
    ids.sort_by(|&a, &b| {
        let by_a = db.people.get(a).and_then(|p| p.born_year).unwrap_or(0);
        let by_b = db.people.get(b).and_then(|p| p.born_year).unwrap_or(0);
        by_a.cmp(&by_b).then_with(|| a.cmp_numeric(b))
    });
}

/// Transitions living `dao_lu` spouses of `dead_id` to `"vowed_widow"` or `"widowed_open"`,
/// recording `late_spouse` and `late_dao_lu` (including `killer_id` when recorded on
/// `dead.extras["last_death_killer"]` / `extras["killer_id"]`) and emitting `slain_kin` /
/// `slain_mentor` memories on living kin and disciples when a killer is known.
pub fn apply_widow_transition(db: &mut WorldDb, dead_id: PersonId, year: i32) -> Vec<PersonId> {
    apply_widow_transition_with_killer(db, dead_id, year, None)
}

/// Variant of [`apply_widow_transition`] accepting an explicit `killer` ID (`T-071`),
/// recording `killer_id` on `late_dao_lu` and emitting `slain_kin` / `slain_mentor` memories
/// on living spouses, blood/sworn kin, and disciples.
pub fn apply_widow_transition_with_killer(
    db: &mut WorldDb,
    dead_id: PersonId,
    year: i32,
    killer: Option<PersonId>,
) -> Vec<PersonId> {
    let Some(dead) = db.people.get(dead_id) else {
        return Vec::new();
    };
    let dead_s = dead_id.to_string();
    let dead_name = dead.name.clone();
    let dead_realm = dead.realm_index;
    let dead_born = dead.born_year;
    let eff_killer = killer
        .or_else(|| {
            dead.extras
                .get("last_death_killer")
                .or_else(|| dead.extras.get("killer_id"))
                .and_then(Value::as_str)
                .and_then(crate::demographics::s2_people::fast_parse_person_id)
        })
        .filter(|&k| k != dead_id);
    let dead_spouse_id = dead
        .spouse_id
        .as_deref()
        .and_then(crate::demographics::s2_people::fast_parse_person_id);
    let dead_parent_id = dead
        .parent_id
        .as_deref()
        .and_then(crate::demographics::s2_people::fast_parse_person_id);
    let dead_co_parent_id = dead
        .co_parent_id
        .as_deref()
        .and_then(crate::demographics::s2_people::fast_parse_person_id);
    let mut spouses = Vec::new();
    let mut kin_survivors = Vec::new();
    let mut disciple_survivors = Vec::new();
    for &tid in db.ties_by_person(dead_id) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let Some(pin) = rec.pin.as_ref().and_then(Value::as_object) else {
            continue;
        };
        let Some(other) = ties_ops::other_endpoint(rec, dead_id) else {
            continue;
        };
        let Some(other_p) = db.people.get(other) else {
            continue;
        };
        if !other_p.alive {
            continue;
        }
        if pin.contains_key("dao_lu") && !spouses.contains(&other) {
            spouses.push(other);
        }
        if !other_p.is_beast
            && (pin.contains_key("kin") || pin.contains_key("ket_nghia"))
            && !kin_survivors.contains(&other)
        {
            kin_survivors.push(other);
        }
        if !other_p.is_beast
            && pin.get("su_do").and_then(Value::as_str) == Some(dead_s.as_str())
            && !disciple_survivors.contains(&other)
        {
            disciple_survivors.push(other);
        }
    }
    // Same-season marriages set `spouse_id` synchronously before `S8b_ties` drains `w_tie_queue` (`RC-004`).
    if let Some(sp_id) = dead_spouse_id
        && sp_id != dead_id
        && db.people.get(sp_id).is_some_and(|p| p.alive && !p.is_beast)
        && !spouses.contains(&sp_id)
    {
        spouses.push(sp_id);
    }
    spouses.sort_by(|a, b| a.cmp_numeric(*b));
    if eff_killer.is_some() {
        for &sp_id in &spouses {
            if !kin_survivors.contains(&sp_id) {
                kin_survivors.push(sp_id);
            }
        }
        for par in [dead_parent_id, dead_co_parent_id].into_iter().flatten() {
            if par != dead_id
                && db.people.get(par).is_some_and(|p| p.alive && !p.is_beast)
                && !kin_survivors.contains(&par)
            {
                kin_survivors.push(par);
            }
        }
        for ch in children_of(db, dead_id) {
            if ch != dead_id
                && db.people.get(ch).is_some_and(|p| p.alive && !p.is_beast)
                && !kin_survivors.contains(&ch)
            {
                kin_survivors.push(ch);
            }
        }
        for &pid in db.living() {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if pid != dead_id
                && p.alive
                && !p.is_beast
                && p.master_id.as_deref() == Some(dead_s.as_str())
                && !disciple_survivors.contains(&pid)
            {
                disciple_survivors.push(pid);
            }
        }
        kin_survivors.sort_by(|a, b| a.cmp_numeric(*b));
        disciple_survivors.sort_by(|a, b| a.cmp_numeric(*b));
    }
    let dead_season_i = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| {
            c.get("season_i").and_then(Value::as_u64).or_else(|| {
                c.get("season")
                    .and_then(Value::as_i64)
                    .map(|s| s.rem_euclid(4) as u64)
            })
        })
        .unwrap_or(0) as u32;
    let abs_season = i64::from(year) * 4 + i64::from(dead_season_i);
    if let Some(dead_mut) = db.people.get_mut(dead_id) {
        dead_mut.spouse_id = None;
        dead_mut.extras.shift_remove("co_residing_with");
        dead_mut.extras.shift_remove("co_residing");
        if let Some(k) = eff_killer
            && !dead_mut.extras.contains_key("last_death_killer")
        {
            dead_mut
                .extras
                .insert("last_death_killer".to_owned(), Value::String(k.to_string()));
        }
    }
    let mut updated = Vec::new();
    for sp_id in spouses {
        if let Some(sp) = db.people.get_mut(sp_id) {
            if sp.spouse_id.as_deref() == Some(dead_s.as_str()) {
                sp.spouse_id = None;
            }
            sp.extras.shift_remove("co_residing_with");
            sp.extras.shift_remove("co_residing");
            let status = widow_status_for(sp);
            sp.marital_status = Some(status.to_owned());
            let mut late_rec = json!({
                "id": dead_s,
                "name": dead_name,
                "realm_index": dead_realm,
                "born_year": dead_born,
                "death_year": year,
            });
            if let Some(k) = eff_killer
                && let Some(obj) = late_rec.as_object_mut()
            {
                obj.insert("killer_id".to_owned(), Value::String(k.to_string()));
            }
            // Match v1 `families.gd:675`: `late_spouse` is the dead partner's name string;
            // structured metadata lives in `late_dao_lu`.
            sp.late_spouse = Some(Value::String(dead_name.clone()));
            sp.late_dao_lu = Some(late_rec);
            crate::ties::ties_pin::stamp_mourning_until(sp, abs_season + 1);
            let already_past = sp.past_spouses.iter().any(|e| {
                e.as_str() == Some(dead_s.as_str())
                    || e.get("id").and_then(Value::as_str) == Some(dead_s.as_str())
            });
            if !already_past {
                sp.past_spouses.push(json!({
                    "id": dead_s,
                    "reason": "partner_died",
                    "year": year,
                }));
            }
            updated.push(sp_id);
        }
        crate::memories::record_structured_memory(
            db,
            sp_id,
            crate::memories::MemoryInput {
                kind: "widowed",
                event_id: "",
                text_key: "mem.widowed",
                counterpart: Some(dead_id),
                year,
                season: dead_season_i,
            },
        );
        crate::memories::append_life_ledger(
            db,
            sp_id,
            &crate::memories::LedgerEntryInput {
                kind: "widowed",
                importance: 7,
                event_id: "",
                text_key: "ledger.widowed",
                year,
                season: dead_season_i,
                other_id: &dead_s,
            },
        );
        db.mark_hook_dirty(sp_id);
    }
    if let Some(k) = eff_killer {
        for kin_id in kin_survivors {
            if kin_id != k
                && crate::memories::record_slain_memory(
                    db,
                    kin_id,
                    crate::memories::SlainMemoryInput {
                        kind: "slain_kin",
                        victim: dead_id,
                        killer: k,
                        event_id: "",
                        year,
                        season: dead_season_i,
                    },
                )
            {
                db.mark_hook_dirty(kin_id);
            }
        }
        for disc_id in disciple_survivors {
            if disc_id != k
                && crate::memories::record_slain_memory(
                    db,
                    disc_id,
                    crate::memories::SlainMemoryInput {
                        kind: "slain_mentor",
                        victim: dead_id,
                        killer: k,
                        event_id: "",
                        year,
                        season: dead_season_i,
                    },
                )
            {
                db.mark_hook_dirty(disc_id);
            }
        }
    }
    updated
}
