//! Family linkage, sibling kin ties, eldest-first ordering, and widow transitions.

use serde_json::json;
use sim_core::PersonId;
use sim_state::WorldDb;

use crate::ties::ties_ops::{self, dao_lu_of};
use crate::ties::ties_pin;

/// Family kinship namespace mirroring `gameplay/relationships/families.gd`.
pub struct Families;

impl Families {
    /// Links `child` to `parent` (and optional living `dao_lu` co-parent), adding `kin` ties
    /// between parent, co-parent, child, and all existing siblings.
    pub fn link(db: &mut WorldDb, child: PersonId, parent: PersonId, season: i64) {
        if child == parent {
            return;
        }
        let co_parent = dao_lu_of(db, parent).filter(|&cp| cp != child && cp != parent);
        let parent_family = db
            .people
            .get(parent)
            .and_then(|p| p.family_id.clone())
            .unwrap_or_else(|| format!("fam_{parent}"));
        let siblings = children_of(db, parent);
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
        for sib in siblings {
            if sib != child {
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

/// Collects direct children referencing `parent` via `parent_id` or `co_parent_id`.
#[must_use]
pub fn children_of(db: &WorldDb, parent: PersonId) -> Vec<PersonId> {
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
/// recording `late_spouse` and `late_dao_lu` and clearing `spouse_id`.
pub fn apply_widow_transition(db: &mut WorldDb, dead_id: PersonId, year: i32) -> Vec<PersonId> {
    let Some(dead) = db.people.get(dead_id) else {
        return Vec::new();
    };
    let dead_s = dead_id.to_string();
    let dead_name = dead.name.clone();
    let dead_realm = dead.realm_index;
    let dead_born = dead.born_year;
    let mut spouses = Vec::new();
    for &tid in db.ties_by_person(dead_id) {
        let Some(rec) = db.ties.get(tid) else {
            continue;
        };
        let is_dl = rec
            .pin
            .as_ref()
            .and_then(serde_json::Value::as_object)
            .is_some_and(|p| p.contains_key("dao_lu"));
        if is_dl
            && let Some(other) = ties_ops::other_endpoint(rec, dead_id)
            && db.people.get(other).is_some_and(|p| p.alive)
            && !spouses.contains(&other)
        {
            spouses.push(other);
        }
    }
    spouses.sort_by(|a, b| a.cmp_numeric(*b));
    let mut updated = Vec::new();
    for sp_id in spouses {
        if let Some(sp) = db.people.get_mut(sp_id) {
            if sp.spouse_id.as_deref() == Some(dead_s.as_str()) {
                sp.spouse_id = None;
            }
            let status = if sp.is_player || sp.age < 60.0 {
                "widowed_open"
            } else {
                "vowed_widow"
            };
            sp.marital_status = Some(status.to_owned());
            let late_rec = json!({
                "id": dead_s,
                "name": dead_name,
                "realm_index": dead_realm,
                "born_year": dead_born,
                "death_year": year,
            });
            sp.late_spouse = Some(late_rec.clone());
            sp.late_dao_lu = Some(late_rec);
            sp.past_spouses.push(json!({
                "id": dead_s,
                "reason": "partner_died",
                "year": year,
            }));
            updated.push(sp_id);
        }
        db.mark_hook_dirty(sp_id);
    }
    updated
}
