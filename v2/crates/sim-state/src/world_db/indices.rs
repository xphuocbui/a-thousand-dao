//! Secondary index cache, rebuild, audit, and incremental attach/detach helpers for [`WorldDb`].

use rustc_hash::{FxBuildHasher, FxHashMap};
use sim_core::{IdKey, ItemId, PersonId, PlaceId, ProvinceId, SectId, Table, TieId};

use super::{WorldDb, parse_prefixed_id};

/// Highest [`PersonId`] indexed directly in the dense `items_by_person` vector;
/// sparse person IDs above this ceiling fall back to `items_by_owner` without OOM.
pub(crate) const DENSE_PERSON_ITEMS_CAP: u32 = 262_144;

/// Parses a canonical `"p<n>"` owner key within [`DENSE_PERSON_ITEMS_CAP`] without allocating.
#[inline]
pub(crate) fn dense_person_owner(owner_key: &str) -> Option<PersonId> {
    let pid = PersonId::parse_str(owner_key)?;
    (pid.get() <= DENSE_PERSON_ITEMS_CAP).then_some(pid)
}

#[derive(Default)]
pub(super) struct BuiltIndices {
    pub(super) living: Vec<PersonId>,
    pub(super) by_sect: FxHashMap<SectId, Vec<PersonId>>,
    pub(super) by_province: FxHashMap<ProvinceId, Vec<PersonId>>,
    pub(super) by_place: FxHashMap<PlaceId, Vec<PersonId>>,
    pub(super) by_clan: FxHashMap<String, Vec<PersonId>>,
    pub(super) items_by_person: Vec<Vec<ItemId>>,
    pub(super) items_by_owner: FxHashMap<String, Vec<ItemId>>,
    pub(super) items_by_named: Vec<ItemId>,
    pub(super) ties_by_person: FxHashMap<PersonId, Vec<TieId>>,
    pub(super) ties_pair: FxHashMap<(u32, u32), TieId>,
}

impl WorldDb {
    /// Returns all item IDs stored in claim boxes belonging to `player_id` (`claim:{pid}` or
    /// `claim:*:{pid}`) sorted deterministically by numeric `ItemId` (`RC-W5AR6-04`).
    #[must_use]
    pub fn claim_box_items_for(&self, player_id: &str) -> Vec<ItemId> {
        let pid = player_id.trim();
        if pid.is_empty() {
            return Vec::new();
        }
        let (exact, suffix) = (format!("claim:{pid}"), format!(":{pid}"));
        let mut out: Vec<ItemId> = self
            .items_by_owner
            .iter()
            .filter(|(owner, _)| {
                *owner == &exact || (owner.starts_with("claim:") && owner.ends_with(&suffix))
            })
            .flat_map(|(_, ids)| ids.iter().copied())
            .collect();
        out.sort_by_key(|id| id.get());
        out.dedup();
        out
    }

    /// Rebuilds all private secondary indices deterministically from authoritative tables.
    pub fn rebuild_indices(&mut self) {
        let built = self.compute_indices();
        self.living = built.living;
        self.by_sect = built.by_sect;
        self.by_province = built.by_province;
        self.by_place = built.by_place;
        self.by_clan = built.by_clan;
        self.items_by_person = built.items_by_person;
        self.items_by_owner = built.items_by_owner;
        self.items_by_named = built.items_by_named;
        self.ties_by_person = built.ties_by_person;
        self.ties_pair = built.ties_pair;
        self.places_tile_epoch = self.places_tile_epoch.wrapping_add(1);
    }

    pub(crate) fn province_of_place(&self, place_id: PlaceId) -> Option<ProvinceId> {
        let place = self.places.get(place_id)?;
        let prov_str = place.province_id.as_deref()?;
        parse_prefixed_id("v", prov_str)
    }

    pub(super) fn compute_indices(&self) -> BuiltIndices {
        let mut out = BuiltIndices {
            living: Vec::with_capacity(self.people.len()),
            by_sect: FxHashMap::with_capacity_and_hasher(self.sects.len(), FxBuildHasher),
            by_province: FxHashMap::with_capacity_and_hasher(self.provinces.len(), FxBuildHasher),
            by_place: FxHashMap::with_capacity_and_hasher(self.places.len(), FxBuildHasher),
            by_clan: FxHashMap::with_capacity_and_hasher(self.people.len() / 8, FxBuildHasher),
            items_by_person: Vec::new(),
            items_by_owner: FxHashMap::with_capacity_and_hasher(
                (self.items.len() / 4).min(4_096),
                FxBuildHasher,
            ),
            items_by_named: Vec::new(),
            ties_by_person: FxHashMap::with_capacity_and_hasher(
                self.people.len().min(self.ties.len().saturating_mul(2)),
                FxBuildHasher,
            ),
            ties_pair: FxHashMap::with_capacity_and_hasher(self.ties.len(), FxBuildHasher),
        };
        for (id, p) in self.people.iter() {
            if !p.alive {
                continue;
            }
            if !p.is_player && !p.is_beast {
                push_clan_key(&mut out.by_clan, p, id);
            }
            out.living.push(id);
            if let Some(sect) = p.sect_id.as_deref().and_then(|s| parse_prefixed_id("s", s)) {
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
                if let Some(pid) = dense_person_owner(owner) {
                    let idx = pid.get() as usize;
                    if out.items_by_person.len() <= idx {
                        out.items_by_person.resize_with(idx + 1, Vec::new);
                    }
                    out.items_by_person[idx].push(id);
                } else {
                    push_vec_str(&mut out.items_by_owner, owner, id);
                }
            }
            if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
                out.items_by_named.push(id);
            }
        }
        for (id, tie) in self.ties.iter() {
            let a = parse_prefixed_id::<PersonId>("p", &tie.a);
            let b = parse_prefixed_id::<PersonId>("p", &tie.b);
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
        if !p.alive {
            return;
        }
        let clan = normalized_clan_key(p);
        let sect = p.sect_id.as_deref().and_then(|s| parse_prefixed_id("s", s));
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if let Some(c) = clan {
            remove_vec_ordered(&mut self.by_clan, &c, id, &self.people);
        }
        remove_ordered(&mut self.living, id, &self.people);
        if let Some(s) = sect {
            remove_vec_ordered(&mut self.by_sect, &s, id, &self.people);
        }
        if let Some(pl) = place {
            remove_vec_ordered(&mut self.by_place, &pl, id, &self.people);
        }
        if let Some(pr) = prov {
            remove_vec_ordered(&mut self.by_province, &pr, id, &self.people);
        }
    }

    pub(crate) fn attach_person_indices(&mut self, id: PersonId, is_new_tail: bool) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let (alive, clan) = (p.alive, normalized_clan_key(p));
        let sect = p.sect_id.as_deref().and_then(|s| parse_prefixed_id("s", s));
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        let order = (!is_new_tail).then_some(&self.people);
        if let Some(c) = clan {
            put_vec(&mut self.by_clan, c, id, order);
        }
        if !alive {
            return;
        }
        put_item(&mut self.living, id, order);
        if let Some(s) = sect {
            put_vec(&mut self.by_sect, s, id, order);
        }
        if let Some(pl) = place {
            put_vec(&mut self.by_place, pl, id, order);
        }
        if let Some(pr) = prov {
            put_vec(&mut self.by_province, pr, id, order);
        }
    }

    pub(crate) fn detach_item_indices(&mut self, id: ItemId) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        if let Some(owner) = it.owner_id.clone() {
            detach_item_owner(
                &mut self.items_by_person,
                &mut self.items_by_owner,
                &owner,
                id,
                &self.items,
            );
        }
        if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            remove_ordered(&mut self.items_by_named, id, &self.items);
        }
    }

    pub(crate) fn attach_item_indices(&mut self, id: ItemId, is_new_tail: bool) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        let owner = it.owner_id.clone().filter(|s| !s.is_empty());
        let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
        let order = (!is_new_tail).then_some(&self.items);
        if let Some(o) = owner {
            attach_item_owner(
                &mut self.items_by_person,
                &mut self.items_by_owner,
                o,
                id,
                order,
            );
        }
        if is_named {
            put_item(&mut self.items_by_named, id, order);
        }
    }

    pub(crate) fn detach_tie_indices(&mut self, id: TieId) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            parse_prefixed_id::<PersonId>("p", &tie.a),
            parse_prefixed_id::<PersonId>("p", &tie.b),
        );
        if let Some(pa) = a {
            remove_vec_ordered(&mut self.ties_by_person, &pa, id, &self.ties);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            remove_vec_ordered(&mut self.ties_by_person, &pb, id, &self.ties);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            let pair = canonical_pair(pa, pb);
            if self.ties_pair.get(&pair) == Some(&id) {
                self.ties_pair.remove(&pair);
                if let Some(other) = self.last_tie_of_pair(pa, pair) {
                    self.ties_pair.insert(pair, other);
                }
            }
        }
    }

    pub(crate) fn attach_tie_indices(&mut self, id: TieId, is_new_tail: bool) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            parse_prefixed_id::<PersonId>("p", &tie.a),
            parse_prefixed_id::<PersonId>("p", &tie.b),
        );
        let order = (!is_new_tail).then_some(&self.ties);
        if let Some(pa) = a {
            put_vec(&mut self.ties_by_person, pa, id, order);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            put_vec(&mut self.ties_by_person, pb, id, order);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            let pair = canonical_pair(pa, pb);
            // Duplicate pairs resolve to the last tie in table order, as in `compute_indices`.
            let later_exists = self
                .ties_pair
                .get(&pair)
                .is_some_and(|&held| self.ties.order_slot(held) > self.ties.order_slot(id));
            if !later_exists {
                self.ties_pair.insert(pair, id);
            }
        }
    }

    /// Last tie in table order still indexed under `person` that links `pair`.
    pub(super) fn last_tie_of_pair(&self, person: PersonId, pair: (u32, u32)) -> Option<TieId> {
        self.ties_by_person(person)
            .iter()
            .rev()
            .copied()
            .find(|&tid| {
                self.ties.get(tid).is_some_and(|t| {
                    let ends = (
                        parse_prefixed_id::<PersonId>("p", &t.a),
                        parse_prefixed_id::<PersonId>("p", &t.b),
                    );
                    matches!(ends, (Some(a), Some(b)) if canonical_pair(a, b) == pair)
                })
            })
    }
}

#[inline]
pub(crate) fn is_ascii_no_upper(s: &str) -> bool {
    s.bytes().all(|b| b.is_ascii() && !b.is_ascii_uppercase())
}

fn push_clan_key(
    map: &mut FxHashMap<String, Vec<PersonId>>,
    p: &sim_data::PersonRecord,
    id: PersonId,
) {
    let Some(raw) = p
        .clan_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    else {
        return;
    };
    if is_ascii_no_upper(raw) {
        push_vec_str(map, raw, id);
    } else {
        let key = raw.to_lowercase();
        push_vec(map, key, id);
    }
}

pub(crate) fn normalized_clan_key(p: &sim_data::PersonRecord) -> Option<String> {
    if !p.alive || p.is_player || p.is_beast {
        return None;
    }
    let raw = p.clan_id.as_deref()?.trim();
    if raw.is_empty() {
        return None;
    }
    Some(raw.to_lowercase())
}

pub(crate) fn canonical_pair(a: PersonId, b: PersonId) -> (u32, u32) {
    let x = a.get();
    let y = b.get();
    if x <= y { (x, y) } else { (y, x) }
}

/// Adds `id` to an index list kept in `order`'s insertion order (`None` = known newest row).
pub(crate) fn put_item<Id: IdKey, T>(vec: &mut Vec<Id>, id: Id, order: Option<&Table<Id, T>>) {
    let Some(table) = order else {
        vec.push(id);
        return;
    };
    let slot = |x: Id| table.order_slot(x).unwrap_or(u32::MAX);
    let target = slot(id);
    if vec.last().is_none_or(|&last| slot(last) < target) {
        vec.push(id);
        return;
    }
    if let Err(pos) = vec.binary_search_by_key(&target, |&x| slot(x)) {
        vec.insert(pos, id);
    }
}

pub(crate) fn put_vec<K: Eq + std::hash::Hash, Id: IdKey, T>(
    map: &mut FxHashMap<K, Vec<Id>>,
    key: K,
    id: Id,
    order: Option<&Table<Id, T>>,
) {
    if let Some(vec) = map.get_mut(&key) {
        put_item(vec, id, order);
    } else {
        map.insert(key, vec![id]);
    }
}

pub(crate) fn attach_item_owner<T>(
    items_by_person: &mut Vec<Vec<ItemId>>,
    items_by_owner: &mut FxHashMap<String, Vec<ItemId>>,
    owner: String,
    id: ItemId,
    order: Option<&Table<ItemId, T>>,
) {
    if let Some(pid) = dense_person_owner(&owner) {
        let idx = pid.get() as usize;
        if items_by_person.len() <= idx {
            items_by_person.resize_with(idx + 1, Vec::new);
        }
        put_item(&mut items_by_person[idx], id, order);
    } else {
        put_vec(items_by_owner, owner, id, order);
    }
}

pub(crate) fn detach_item_owner<T>(
    items_by_person: &mut Vec<Vec<ItemId>>,
    items_by_owner: &mut FxHashMap<String, Vec<ItemId>>,
    owner: &str,
    id: ItemId,
    table: &Table<ItemId, T>,
) {
    if let Some(pid) = dense_person_owner(owner) {
        let idx = pid.get() as usize;
        if let Some(vec) = items_by_person.get_mut(idx) {
            remove_ordered(vec, id, table);
            if vec.is_empty() && idx + 1 == items_by_person.len() {
                while items_by_person.last().is_some_and(Vec::is_empty) {
                    items_by_person.pop();
                }
            }
        }
    } else {
        remove_vec_ordered_str(items_by_owner, owner, id, table);
    }
}

fn push_vec<K: Eq + std::hash::Hash, V>(map: &mut FxHashMap<K, Vec<V>>, key: K, val: V) {
    if let Some(vec) = map.get_mut(&key) {
        vec.push(val);
    } else {
        map.insert(key, vec![val]);
    }
}

fn push_vec_str<V>(map: &mut FxHashMap<String, Vec<V>>, key: &str, val: V) {
    if let Some(vec) = map.get_mut(key) {
        vec.push(val);
    } else {
        map.insert(key.to_owned(), vec![val]);
    }
}

/// Removes `id` from an index list sorted by `table.order_slot`, with linear fallback.
pub(crate) fn remove_ordered<Id: IdKey, T>(vec: &mut Vec<Id>, id: Id, table: &Table<Id, T>) {
    if let Some(target) = table.order_slot(id)
        && let Ok(pos) =
            vec.binary_search_by_key(&target, |&x| table.order_slot(x).unwrap_or(u32::MAX))
        && vec.get(pos) == Some(&id)
    {
        vec.remove(pos);
        return;
    }
    retain_remove(vec, id);
}

pub(crate) fn remove_vec_ordered<K: Eq + std::hash::Hash, Id: IdKey, T>(
    map: &mut FxHashMap<K, Vec<Id>>,
    key: &K,
    id: Id,
    table: &Table<Id, T>,
) {
    let remove_entry = if let Some(vec) = map.get_mut(key) {
        remove_ordered(vec, id, table);
        vec.is_empty()
    } else {
        false
    };
    if remove_entry {
        map.remove(key);
    }
}

fn remove_vec_ordered_str<Id: IdKey, T>(
    map: &mut FxHashMap<String, Vec<Id>>,
    key: &str,
    id: Id,
    table: &Table<Id, T>,
) {
    let remove_entry = if let Some(vec) = map.get_mut(key) {
        remove_ordered(vec, id, table);
        vec.is_empty()
    } else {
        false
    };
    if remove_entry {
        map.remove(key);
    }
}

pub(crate) fn retain_remove<V: PartialEq>(vec: &mut Vec<V>, val: V) {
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

    fn tie(id: u32, a: &str, b: &str) -> (TieId, TieRecord) {
        let tid = TieId::from_u32(id).expect("tie id");
        let rec = TieRecord {
            id: tid.to_string(),
            a: a.to_owned(),
            b: b.to_owned(),
            ..TieRecord::default()
        };
        (tid, rec)
    }

    #[test]
    fn duplicate_tie_pairs_keep_the_surviving_tie_indexed() {
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let build = || {
            let mut db = WorldDb::new();
            for (id, rec) in [tie(1, "p1", "p2"), tie(2, "p2", "p1"), tie(3, "p1", "p3")] {
                db.upsert_tie(id, rec);
            }
            db.audit().expect("duplicates inserted");
            db
        };
        let (t1, rec1) = tie(1, "p1", "p2");
        let (t2, _) = tie(2, "p2", "p1");

        let mut db = build();
        db.upsert_tie(t1, rec1);
        assert_eq!(db.tie_by_pair(p1, p2), Some(t2));
        db.audit().expect("updating the earlier duplicate");

        db.remove_tie(t2);
        assert_eq!(db.tie_by_pair(p1, p2), Some(t1));
        db.audit().expect("removing the later duplicate");
        db.remove_tie(t1);
        assert_eq!(db.tie_by_pair(p1, p2), None);
        db.audit().expect("removing both");

        let mut db = build();
        db.remove_tie(t1);
        assert_eq!(db.tie_by_pair(p1, p2), Some(t2));
        db.audit().expect("removing the earlier duplicate");
    }

    #[test]
    fn index_order_holds_through_removals_and_compaction() {
        let mut db = WorldDb::new();
        let item = |raw: u32, owner: &str| {
            (
                ItemId::from_u32(raw).expect("item id"),
                ItemRecord {
                    id: format!("i{raw}"),
                    owner_id: Some(owner.to_owned()),
                    ..ItemRecord::default()
                },
            )
        };
        for raw in 1..=4_000 {
            let (id, rec) = item(raw, if raw % 2 == 0 { "p1" } else { "p2" });
            db.upsert_item(id, rec);
        }
        for raw in 1..=3_900 {
            db.remove_item(ItemId::from_u32(raw).expect("item id"));
        }
        // Appending, then re-homing an old row, must still sort by table order.
        for raw in 4_001..=4_010 {
            let (id, rec) = item(raw, "p1");
            db.upsert_item(id, rec);
        }
        for raw in [3_999, 3_901, 3_950] {
            let id = ItemId::from_u32(raw).expect("item id");
            db.set_item_owner(id, Some("p1".to_owned())).expect("own");
        }
        db.audit().expect("after removals and compaction");
    }

    #[test]
    fn upsert_place_moves_residents_between_provinces() {
        let mut db = WorldDb::new();
        let l1 = PlaceId::from_u32(1).expect("l1");
        let place = |prov: &str| sim_data::PlaceRecord {
            id: "l1".to_owned(),
            province_id: Some(prov.to_owned()),
            ..sim_data::PlaceRecord::default()
        };
        db.upsert_place(l1, place("v1"));
        for raw in 1..=2 {
            db.upsert_person(
                PersonId::from_u32(raw).expect("person"),
                PersonRecord {
                    id: format!("p{raw}"),
                    alive: true,
                    location_id: Some(l1.to_string()),
                    ..PersonRecord::default()
                },
            );
        }
        db.upsert_place(l1, place("v2"));
        assert!(
            db.by_province(ProvinceId::from_u32(1).expect("v1"))
                .is_empty()
        );
        assert_eq!(
            db.by_province(ProvinceId::from_u32(2).expect("v2")).len(),
            2
        );
        db.audit().expect("after province move");
    }

    #[test]
    fn switch_player_updates_flags_and_ledger_together() {
        let mut db = WorldDb::new();
        let ids: Vec<PersonId> = (1..=2).filter_map(PersonId::from_u32).collect();
        for &id in &ids {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    ..PersonRecord::default()
                },
            );
        }
        let flags =
            |db: &WorldDb| -> Vec<bool> { db.people.values().map(|p| p.is_player).collect() };
        for (to, want) in [
            (Some(ids[0]), [true, false]),
            (Some(ids[1]), [false, true]),
            (None, [false, false]),
        ] {
            db.try_switch_player(to).expect("switch player");
            assert_eq!(db.ledger.player_id(), to);
            assert_eq!(flags(&db), want);
            db.audit_ledger_parity().expect("parity clean");
        }
        let missing = PersonId::from_u32(999).expect("p999");
        assert!(db.try_switch_player(Some(missing)).is_err());
        assert_eq!(db.ledger.player_id(), None);
        db.switch_player(Some(missing));
        assert_eq!(db.ledger.player_id(), None);
    }

    #[test]
    fn by_clan_folds_unicode_case_like_v1_to_lower() {
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        for (id, clan) in [(p1, "Đỗ"), (p2, "đỗ")] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    clan_id: Some(clan.to_owned()),
                    ..PersonRecord::default()
                },
            );
        }
        assert_eq!(db.by_clan("Đỗ"), &[p1, p2]);
        assert_eq!(db.by_clan("đỗ"), &[p1, p2]);
        assert_eq!(db.by_clan("  ĐỖ "), &[p1, p2]);
        db.audit().expect("unicode clan audit clean");
    }
}
