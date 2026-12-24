//! Secondary index cache, rebuild, audit, and incremental attach/detach helpers for [`WorldDb`].

use sim_core::{
    IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, SectId, SimError, SimResult, Table, TieId,
};

use super::{WorldDb, parse_prefixed_id};

/// Maps entity raw ID -> monotonic insertion-order slot for O(log N) ordered index inserts.
#[derive(Debug, Default, Clone)]
pub(crate) struct SlotOrderCache {
    valid: bool,
    tracked_next_id: u32,
    tracked_live: usize,
    next_slot: u32,
    slot_of: Vec<u32>,
}

impl SlotOrderCache {
    const EMPTY: u32 = u32::MAX;

    fn is_synced<Id: IdKey, T>(&self, t: &Table<Id, T>) -> bool {
        self.valid && self.tracked_next_id == t.next_id() && self.tracked_live == t.len()
    }

    fn rebuild<Id: IdKey, T>(&mut self, table: &Table<Id, T>) {
        self.slot_of.clear();
        self.next_slot = 0;
        let max_raw = table.keys().map(|id| id.get() as usize).max().unwrap_or(0);
        if max_raw > 0 {
            self.slot_of.resize(max_raw + 1, Self::EMPTY);
        }
        for id in table.keys() {
            self.slot_of[id.get() as usize] = self.next_slot;
            self.next_slot = self.next_slot.saturating_add(1);
        }
        self.tracked_next_id = table.next_id();
        self.tracked_live = table.len();
        self.valid = true;
    }

    fn record_append(&mut self, raw_id: u32, new_next_id: u32) {
        let idx = raw_id as usize;
        if self.slot_of.len() <= idx {
            self.slot_of.resize(idx + 1, Self::EMPTY);
        }
        self.slot_of[idx] = self.next_slot;
        self.next_slot = self.next_slot.saturating_add(1);
        self.tracked_next_id = new_next_id;
        self.tracked_live = self.tracked_live.saturating_add(1);
    }

    fn slot(&self, raw_id: u32) -> u32 {
        self.slot_of
            .get(raw_id as usize)
            .copied()
            .unwrap_or(Self::EMPTY)
    }
}

#[derive(Default)]
struct BuiltIndices {
    living: Vec<PersonId>,
    by_sect: OrdMap<SectId, Vec<PersonId>>,
    by_province: OrdMap<ProvinceId, Vec<PersonId>>,
    by_place: OrdMap<PlaceId, Vec<PersonId>>,
    by_clan: OrdMap<String, Vec<PersonId>>,
    items_by_owner: OrdMap<String, Vec<ItemId>>,
    items_by_named: Vec<ItemId>,
    ties_by_person: OrdMap<PersonId, Vec<TieId>>,
    ties_pair: OrdMap<(u32, u32), TieId>,
}

impl WorldDb {
    /// Rebuilds all 9 private secondary indices deterministically from authoritative tables.
    pub fn rebuild_indices(&mut self) {
        let built = self.compute_indices();
        self.living = built.living;
        self.by_sect = built.by_sect;
        self.by_province = built.by_province;
        self.by_place = built.by_place;
        self.by_clan = built.by_clan;
        self.items_by_owner = built.items_by_owner;
        self.items_by_named = built.items_by_named;
        self.ties_by_person = built.ties_by_person;
        self.ties_pair = built.ties_pair;
        self.people_slots.rebuild(&self.people);
        self.items_slots.rebuild(&self.items);
        self.ties_slots.rebuild(&self.ties);
    }

    /// Verifies that every private index equals a clean rebuild AND checks escrow consistency.
    pub fn audit(&self) -> SimResult<()> {
        let expected = self.compute_indices();
        if self.living != expected.living {
            return Err(SimError::Invariant {
                reason: format!(
                    "living index mismatch: actual={}, expected={}",
                    self.living.len(),
                    expected.living.len()
                ),
            });
        }
        if self.by_sect != expected.by_sect {
            return Err(SimError::Invariant {
                reason: "by_sect index mismatch".to_owned(),
            });
        }
        if self.by_province != expected.by_province {
            return Err(SimError::Invariant {
                reason: "by_province index mismatch".to_owned(),
            });
        }
        if self.by_place != expected.by_place {
            return Err(SimError::Invariant {
                reason: "by_place index mismatch".to_owned(),
            });
        }
        if self.by_clan != expected.by_clan {
            return Err(SimError::Invariant {
                reason: "by_clan index mismatch".to_owned(),
            });
        }
        if self.items_by_owner != expected.items_by_owner {
            return Err(SimError::Invariant {
                reason: "items_by_owner index mismatch".to_owned(),
            });
        }
        if self.items_by_named != expected.items_by_named {
            return Err(SimError::Invariant {
                reason: "items_by_named index mismatch".to_owned(),
            });
        }
        if self.ties_by_person != expected.ties_by_person {
            return Err(SimError::Invariant {
                reason: "ties_by_person index mismatch".to_owned(),
            });
        }
        if self.ties_pair != expected.ties_pair {
            return Err(SimError::Invariant {
                reason: "ties_pair index mismatch".to_owned(),
            });
        }
        self.ledger.check_escrow_invariant()?;
        Ok(())
    }

    pub(crate) fn province_of_place(&self, place_id: PlaceId) -> Option<ProvinceId> {
        let place = self.places.get(place_id)?;
        let prov_str = place.province_id.as_deref()?;
        parse_prefixed_id("v", prov_str)
    }

    fn compute_indices(&self) -> BuiltIndices {
        let mut out = BuiltIndices {
            living: Vec::with_capacity(self.people.len()),
            ..BuiltIndices::default()
        };
        for (id, p) in self.people.iter() {
            if let Some(clan) = p.clan_id.as_deref()
                && !clan.is_empty()
            {
                push_vec(&mut out.by_clan, clan.to_owned(), id);
            }
            if !p.alive {
                continue;
            }
            out.living.push(id);
            if let Some(sect) = p.sect_id.as_deref().and_then(|s| s.parse().ok()) {
                push_vec(&mut out.by_sect, sect, id);
            }
            if let Some(place) = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id("l", s))
            {
                push_vec(&mut out.by_place, place, id);
                if let Some(prov) = self.province_of_place(place) {
                    push_vec(&mut out.by_province, prov, id);
                }
            }
        }
        for (id, it) in self.items.iter() {
            if let Some(owner) = it.owner_id.as_deref()
                && !owner.is_empty()
            {
                push_vec(&mut out.items_by_owner, owner.to_owned(), id);
            }
            if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
                out.items_by_named.push(id);
            }
        }
        for (id, tie) in self.ties.iter() {
            let a = tie.a.parse::<PersonId>().ok();
            let b = tie.b.parse::<PersonId>().ok();
            if let Some(pa) = a {
                push_vec(&mut out.ties_by_person, pa, id);
            }
            if let Some(pb) = b
                && Some(pb) != a
            {
                push_vec(&mut out.ties_by_person, pb, id);
            }
            if let (Some(pa), Some(pb)) = (a, b) {
                out.ties_pair.insert(canonical_pair(pa, pb), id);
            }
        }
        out
    }

    pub(crate) fn detach_person_indices(&mut self, id: PersonId) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let clan = p.clan_id.clone();
        let sect = p.sect_id.as_deref().and_then(|s| s.parse().ok());
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if let Some(c) = clan {
            remove_vec(&mut self.by_clan, &c, id);
        }
        retain_remove(&mut self.living, id);
        if let Some(s) = sect {
            remove_vec(&mut self.by_sect, &s, id);
        }
        if let Some(pl) = place {
            remove_vec(&mut self.by_place, &pl, id);
        }
        if let Some(pr) = prov {
            remove_vec(&mut self.by_province, &pr, id);
        }
    }

    pub(crate) fn ensure_people_slots(&mut self) {
        if !self.people_slots.is_synced(&self.people) {
            self.people_slots.rebuild(&self.people);
        }
    }

    pub(crate) fn ensure_items_slots(&mut self) {
        if !self.items_slots.is_synced(&self.items) {
            self.items_slots.rebuild(&self.items);
        }
    }

    pub(crate) fn ensure_ties_slots(&mut self) {
        if !self.ties_slots.is_synced(&self.ties) {
            self.ties_slots.rebuild(&self.ties);
        }
    }

    pub(crate) fn record_appended_person_slot(&mut self, id: PersonId) {
        if self.people_slots.valid {
            self.people_slots
                .record_append(id.get(), self.people.next_id());
        }
    }

    pub(crate) fn record_appended_item_slot(&mut self, id: ItemId) {
        if self.items_slots.valid {
            self.items_slots
                .record_append(id.get(), self.items.next_id());
        }
    }

    pub(crate) fn record_appended_tie_slot(&mut self, id: TieId) {
        if self.ties_slots.valid {
            self.ties_slots.record_append(id.get(), self.ties.next_id());
        }
    }

    pub(crate) fn attach_person_indices(&mut self, id: PersonId, is_new_tail: bool) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let (alive, clan) = (p.alive, p.clan_id.clone());
        let sect = p.sect_id.as_deref().and_then(|s| s.parse().ok());
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if !is_new_tail {
            self.ensure_people_slots();
        }
        let slots = (!is_new_tail).then_some(&self.people_slots);
        if let Some(c) = clan
            && !c.is_empty()
        {
            put_vec(&mut self.by_clan, c, id, slots);
        }
        if !alive {
            return;
        }
        put_item(&mut self.living, id, slots);
        if let Some(s) = sect {
            put_vec(&mut self.by_sect, s, id, slots);
        }
        if let Some(pl) = place {
            put_vec(&mut self.by_place, pl, id, slots);
        }
        if let Some(pr) = prov {
            put_vec(&mut self.by_province, pr, id, slots);
        }
    }

    pub(crate) fn detach_item_indices(&mut self, id: ItemId) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        if let Some(owner) = it.owner_id.clone() {
            remove_vec(&mut self.items_by_owner, &owner, id);
        }
        if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            retain_remove(&mut self.items_by_named, id);
        }
    }

    pub(crate) fn attach_item_indices(&mut self, id: ItemId, is_new_tail: bool) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        let owner = it.owner_id.clone().filter(|s| !s.is_empty());
        let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
        if !is_new_tail {
            self.ensure_items_slots();
        }
        let slots = (!is_new_tail).then_some(&self.items_slots);
        if let Some(o) = owner {
            put_vec(&mut self.items_by_owner, o, id, slots);
        }
        if is_named {
            put_item(&mut self.items_by_named, id, slots);
        }
    }

    pub(crate) fn detach_tie_indices(&mut self, id: TieId) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            tie.a.parse::<PersonId>().ok(),
            tie.b.parse::<PersonId>().ok(),
        );
        if let Some(pa) = a {
            remove_vec(&mut self.ties_by_person, &pa, id);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            remove_vec(&mut self.ties_by_person, &pb, id);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            self.ties_pair.shift_remove(&canonical_pair(pa, pb));
        }
    }

    pub(crate) fn attach_tie_indices(&mut self, id: TieId, is_new_tail: bool) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            tie.a.parse::<PersonId>().ok(),
            tie.b.parse::<PersonId>().ok(),
        );
        if !is_new_tail {
            self.ensure_ties_slots();
        }
        let slots = (!is_new_tail).then_some(&self.ties_slots);
        if let Some(pa) = a {
            put_vec(&mut self.ties_by_person, pa, id, slots);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            put_vec(&mut self.ties_by_person, pb, id, slots);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            self.ties_pair.insert(canonical_pair(pa, pb), id);
        }
    }
}

pub(crate) fn canonical_pair(a: PersonId, b: PersonId) -> (u32, u32) {
    let x = a.get();
    let y = b.get();
    if x <= y { (x, y) } else { (y, x) }
}

pub(crate) fn put_item<Id: IdKey>(vec: &mut Vec<Id>, id: Id, slots: Option<&SlotOrderCache>) {
    let Some(s) = slots else {
        vec.push(id);
        return;
    };
    let target = s.slot(id.get());
    if vec.last().is_some_and(|&last| s.slot(last.get()) < target) {
        vec.push(id);
        return;
    }
    if let Err(pos) = vec.binary_search_by_key(&target, |x| s.slot(x.get())) {
        vec.insert(pos, id);
    }
}

pub(crate) fn put_vec<K: Eq + std::hash::Hash, Id: IdKey>(
    map: &mut OrdMap<K, Vec<Id>>,
    key: K,
    id: Id,
    slots: Option<&SlotOrderCache>,
) {
    if let Some(vec) = map.get_mut(&key) {
        put_item(vec, id, slots);
    } else {
        map.insert(key, vec![id]);
    }
}

fn push_vec<K: Eq + std::hash::Hash, V>(map: &mut OrdMap<K, Vec<V>>, key: K, val: V) {
    if let Some(vec) = map.get_mut(&key) {
        vec.push(val);
    } else {
        map.insert(key, vec![val]);
    }
}

pub(crate) fn remove_vec<K: Eq + std::hash::Hash, V: PartialEq>(
    map: &mut OrdMap<K, Vec<V>>,
    key: &K,
    val: V,
) {
    let remove_entry = if let Some(vec) = map.get_mut(key) {
        retain_remove(vec, val);
        vec.is_empty()
    } else {
        false
    };
    if remove_entry {
        map.shift_remove(key);
    }
}

fn retain_remove<V: PartialEq>(vec: &mut Vec<V>, val: V) {
    if let Some(pos) = vec.iter().position(|x| *x == val) {
        vec.remove(pos);
    }
}

#[cfg(test)]
mod tests {
    use sim_data::{ItemRecord, PersonRecord, TieRecord};

    use super::*;

    #[test]
    fn audit_detects_living_index_corruption() {
        let mut db = WorldDb::new();
        let bogus = PersonId::from_u32(99).expect("bogus id");
        db.corrupt_living_for_test(bogus);
        assert!(db.audit().is_err());
    }

    #[test]
    fn incremental_setters_preserve_table_insertion_order() {
        let mut db = WorldDb::new();
        let s1 = SectId::from_u32(1).expect("s1");
        let s2 = SectId::from_u32(2).expect("s2");
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let p3 = PersonId::from_u32(3).expect("p3");

        for (id, sect) in [(p3, Some("s1")), (p1, Some("s1")), (p2, Some("s2"))] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    sect_id: sect.map(str::to_owned),
                    ..PersonRecord::default()
                },
            );
        }
        db.audit().expect("initial audit");
        assert_eq!(db.living(), &[p3, p1, p2]);

        db.set_person_alive(p3, false).expect("kill p3");
        db.audit().expect("after kill p3");
        db.set_person_alive(p3, true).expect("revive p3");
        db.audit().expect("after revive p3");
        assert_eq!(db.living(), &[p3, p1, p2]);

        db.set_person_sect(p3, Some(s2)).expect("move p3->s2");
        db.audit().expect("after move p3->s2");
        assert_eq!(db.by_sect(s2), &[p3, p2]);
        db.set_person_sect(p3, Some(s1)).expect("move p3->s1");
        db.audit().expect("after move p3->s1");
        assert_eq!(db.by_sect(s1), &[p3, p1]);

        let i1 = ItemId::from_u32(1).expect("i1");
        let i2 = ItemId::from_u32(2).expect("i2");
        db.upsert_item(
            i2,
            ItemRecord {
                id: "i2".to_owned(),
                owner_id: Some("p1".to_owned()),
                ..ItemRecord::default()
            },
        );
        db.upsert_item(
            i1,
            ItemRecord {
                id: "i1".to_owned(),
                owner_id: Some("p2".to_owned()),
                ..ItemRecord::default()
            },
        );
        db.set_item_owner(i2, Some("p2".to_owned()))
            .expect("i2->p2");
        db.audit().expect("after i2->p2");
        assert_eq!(db.items_by_owner("p2"), &[i2, i1]);

        let t1 = TieId::from_u32(1).expect("t1");
        let t2 = TieId::from_u32(2).expect("t2");
        db.upsert_tie(
            t2,
            TieRecord {
                id: "t2".to_owned(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
                ..TieRecord::default()
            },
        );
        db.upsert_tie(
            t1,
            TieRecord {
                id: "t1".to_owned(),
                a: "p1".to_owned(),
                b: "p3".to_owned(),
                ..TieRecord::default()
            },
        );
        db.upsert_tie(
            t2,
            TieRecord {
                id: "t2".to_owned(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
                ..TieRecord::default()
            },
        );
        db.audit().expect("after tie re-upsert");
        assert_eq!(db.ties_by_person(p1), &[t2, t1]);
    }
}
