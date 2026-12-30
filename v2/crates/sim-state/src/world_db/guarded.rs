//! Checked fallible upserts, guarded in-place mutators, `remove_sect`, and debug index guards
//! for [`WorldDb`].
//!
//! All `try_upsert_*` methods reject IDs exceeding [`MAX_TABLE_ID`] explicitly instead of
//! silently dropping rows, and all `mutate_*` closures snapshot indexed keys so mutations cannot
//! leave any of the 10 private secondary indices or [`WorldDb::places_tile_epoch`] out of sync.

#[cfg(debug_assertions)]
use sim_core::Table;
use sim_core::{
    AuctionId, EventId, IdKey, ItemId, MAX_TABLE_ID, PersonId, PlaceId, ProvinceId, RegionId,
    SectId, SimError, SimResult, TieId,
};
use sim_data::{
    AuctionRecord, EventRecord, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord, TieRecord,
};

use super::{WorldDb, indices, parse_prefixed_id};

fn check_table_id<Id: IdKey>(table: &'static str, id: Id) -> SimResult<()> {
    if id.get() > MAX_TABLE_ID {
        return Err(SimError::Invariant {
            reason: format!("{table} id '{id}' exceeds {MAX_TABLE_ID}"),
        });
    }
    Ok(())
}

#[cfg(debug_assertions)]
fn contains_ordered<Id: IdKey, T>(vec: &[Id], id: Id, table: &Table<Id, T>) -> bool {
    if let Some(target) = table.order_slot(id)
        && let Ok(pos) =
            vec.binary_search_by_key(&target, |&x| table.order_slot(x).unwrap_or(u32::MAX))
        && vec.get(pos) == Some(&id)
    {
        return true;
    }
    vec.contains(&id)
}

impl WorldDb {
    // --- Fallible upserts rejecting `id > MAX_TABLE_ID` cleanly ---

    /// Inserts or replaces a person, returning `Err` if `id > MAX_TABLE_ID` without mutating state.
    pub fn try_upsert_person(&mut self, id: PersonId, record: PersonRecord) -> SimResult<()> {
        check_table_id("people", id)?;
        let existed = self.people.get(id).is_some();
        if existed {
            self.detach_person_indices(id);
        }
        if self.people.try_insert_with_id(id, record).is_err() {
            return Err(SimError::Invariant {
                reason: format!("people table rejected id '{id}'"),
            });
        }
        self.attach_person_indices(id, !existed);
        self.debug_assert_person_indexed(id);
        Ok(())
    }

    /// Inserts or replaces an item, returning `Err` if `id > MAX_TABLE_ID` without mutating state.
    pub fn try_upsert_item(&mut self, id: ItemId, record: ItemRecord) -> SimResult<()> {
        check_table_id("items", id)?;
        let existed = self.items.get(id).is_some();
        if existed {
            self.detach_item_indices(id);
        }
        if self.items.try_insert_with_id(id, record).is_err() {
            return Err(SimError::Invariant {
                reason: format!("items table rejected id '{id}'"),
            });
        }
        self.attach_item_indices(id, !existed);
        self.debug_assert_item_indexed(id);
        Ok(())
    }

    /// Inserts or replaces a place, keeping `by_province` and [`Self::places_tile_epoch`] synced,
    /// and returning `Err` if `id > MAX_TABLE_ID` without mutating state.
    pub fn try_upsert_place(&mut self, id: PlaceId, record: PlaceRecord) -> SimResult<()> {
        check_table_id("places", id)?;
        let (existed, old_prov, tile_changed) = match self.places.get(id) {
            Some(existing) => (
                true,
                existing
                    .province_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id("v", s)),
                existing.tile != record.tile,
            ),
            None => (false, None, true),
        };
        if self.places.try_insert_with_id(id, record).is_err() {
            return Err(SimError::Invariant {
                reason: format!("places table rejected id '{id}'"),
            });
        }
        if !existed || tile_changed {
            self.places_tile_epoch = self.places_tile_epoch.wrapping_add(1);
        }
        let new_prov = self.province_of_place(id);
        if old_prov != new_prov {
            for pid in self.by_place(id).to_vec() {
                if let Some(pr) = old_prov {
                    indices::remove_vec_ordered(&mut self.by_province, &pr, pid, &self.people);
                }
                if let Some(pr) = new_prov {
                    indices::put_vec(&mut self.by_province, pr, pid, Some(&self.people));
                }
            }
        }
        self.debug_assert_place_indexed(id);
        Ok(())
    }

    /// Inserts or replaces a tie, returning `Err` if `id > MAX_TABLE_ID` without mutating state.
    pub fn try_upsert_tie(&mut self, id: TieId, record: TieRecord) -> SimResult<()> {
        check_table_id("ties", id)?;
        let existed = self.ties.get(id).is_some();
        if existed {
            self.detach_tie_indices(id);
        }
        if self.ties.try_insert_with_id(id, record).is_err() {
            return Err(SimError::Invariant {
                reason: format!("ties table rejected id '{id}'"),
            });
        }
        self.attach_tie_indices(id, !existed);
        self.debug_assert_tie_indexed(id);
        Ok(())
    }

    /// Inserts or replaces a sect, returning `Err` if `id > MAX_TABLE_ID`.
    pub fn try_upsert_sect(&mut self, id: SectId, record: SectRecord) -> SimResult<()> {
        check_table_id("sects", id)?;
        self.sects
            .try_insert_with_id(id, record)
            .map(|_| ())
            .map_err(|_| SimError::Invariant {
                reason: format!("sects table rejected id '{id}'"),
            })
    }

    /// Inserts or replaces a region, returning `Err` if `id > MAX_TABLE_ID`.
    pub fn try_upsert_region(&mut self, id: RegionId, record: RegionRecord) -> SimResult<()> {
        check_table_id("regions", id)?;
        self.regions
            .try_insert_with_id(id, record)
            .map(|_| ())
            .map_err(|_| SimError::Invariant {
                reason: format!("regions table rejected id '{id}'"),
            })
    }

    /// Inserts or replaces a province, returning `Err` if `id > MAX_TABLE_ID`.
    pub fn try_upsert_province(&mut self, id: ProvinceId, record: ProvinceRecord) -> SimResult<()> {
        check_table_id("provinces", id)?;
        self.provinces
            .try_insert_with_id(id, record)
            .map(|_| ())
            .map_err(|_| SimError::Invariant {
                reason: format!("provinces table rejected id '{id}'"),
            })
    }

    /// Inserts or replaces an event, returning `Err` if `id > MAX_TABLE_ID`.
    pub fn try_upsert_event(&mut self, id: EventId, record: EventRecord) -> SimResult<()> {
        check_table_id("events", id)?;
        self.events
            .try_insert_with_id(id, record)
            .map(|_| ())
            .map_err(|_| SimError::Invariant {
                reason: format!("events table rejected id '{id}'"),
            })
    }

    /// Inserts or replaces an auction, returning `Err` if `id > MAX_TABLE_ID`.
    pub fn try_upsert_auction(&mut self, id: AuctionId, record: AuctionRecord) -> SimResult<()> {
        check_table_id("auctions", id)?;
        self.auctions
            .try_insert_with_id(id, record)
            .map(|_| ())
            .map_err(|_| SimError::Invariant {
                reason: format!("auctions table rejected id '{id}'"),
            })
    }

    /// Removes a sect record, refusing if it holds any non-zero/non-finite treasury balance
    /// or is named as payer on an active escrow hold.
    pub fn remove_sect(&mut self, id: SectId) -> SimResult<Option<SectRecord>> {
        let bal = self.ledger.sect_treasury(id);
        if !bal.is_finite() || bal != 0.0 {
            return Err(SimError::Invariant {
                reason: format!("cannot remove sect '{id}' with non-zero treasury {bal}"),
            });
        }
        if self.ledger.has_escrow_for_payer(&id.to_string()) {
            return Err(SimError::Invariant {
                reason: format!("cannot remove sect '{id}' with active escrow hold"),
            });
        }
        Ok(self.sects.remove(id))
    }

    /// Removes a place record, refusing if any living resident sits at `id` or any item is
    /// owned directly by `id`, and advancing [`Self::places_tile_epoch`] on removal so cached
    /// travel matrices invalidate cleanly.
    pub fn remove_place(&mut self, id: PlaceId) -> SimResult<Option<PlaceRecord>> {
        if !self.by_place(id).is_empty() {
            return Err(SimError::Invariant {
                reason: format!("cannot remove occupied place '{id}'"),
            });
        }
        if !self.items_by_owner(&id.to_string()).is_empty() {
            return Err(SimError::Invariant {
                reason: format!("cannot remove place '{id}' holding items"),
            });
        }
        let removed = self.places.remove(id);
        if removed.is_some() {
            self.places_tile_epoch = self.places_tile_epoch.wrapping_add(1);
        }
        Ok(removed)
    }

    // --- Guarded in-place record mutators keeping secondary indices automatically synced ---

    /// Mutates `people[id]` in place while automatically resyncing all person secondary indices
    /// (`living`, `by_sect`, `by_place`, `by_province`, `by_clan`) if any indexed field changes.
    pub fn mutate_person<R>(
        &mut self,
        id: PersonId,
        f: impl FnOnce(&mut PersonRecord) -> R,
    ) -> Option<R> {
        let (old_alive, old_is_player, old_clan, old_sect, old_place, old_prov) = {
            let p = self.people.get(id)?;
            let place = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
            (
                p.alive,
                p.is_player,
                indices::normalized_clan_key(p),
                p.sect_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<SectId>("s", s)),
                place,
                place.and_then(|pl| self.province_of_place(pl)),
            )
        };
        let out = f(self.people.get_mut(id)?);
        let (new_alive, new_is_player, new_clan, new_sect, new_place, new_prov) = {
            let p = self.people.get(id)?;
            let place = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
            (
                p.alive,
                p.is_player,
                indices::normalized_clan_key(p),
                p.sect_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<SectId>("s", s)),
                place,
                place.and_then(|pl| self.province_of_place(pl)),
            )
        };
        debug_assert_eq!(
            old_is_player, new_is_player,
            "WorldDb::mutate_person must not toggle is_player directly; use try_switch_player"
        );
        if (old_alive, &old_clan, old_sect, old_place, old_prov)
            != (new_alive, &new_clan, new_sect, new_place, new_prov)
        {
            if old_alive {
                if let Some(c) = old_clan {
                    indices::remove_vec_ordered(&mut self.by_clan, &c, id, &self.people);
                }
                indices::remove_ordered(&mut self.living, id, &self.people);
                if let Some(s) = old_sect {
                    indices::remove_vec_ordered(&mut self.by_sect, &s, id, &self.people);
                }
                if let Some(pl) = old_place {
                    indices::remove_vec_ordered(&mut self.by_place, &pl, id, &self.people);
                }
                if let Some(pr) = old_prov {
                    indices::remove_vec_ordered(&mut self.by_province, &pr, id, &self.people);
                }
            }
            self.attach_person_indices(id, false);
        }
        self.debug_assert_person_indexed(id);
        Some(out)
    }

    /// Mutates `items[id]` in place while automatically resyncing `items_by_owner` and
    /// `items_by_named` if `owner_id` or `named` changes.
    pub fn mutate_item<R>(
        &mut self,
        id: ItemId,
        f: impl FnOnce(&mut ItemRecord) -> R,
    ) -> Option<R> {
        let (old_owner, old_named) = {
            let it = self.items.get(id)?;
            (
                it.owner_id.clone(),
                it.named.as_deref().is_some_and(|s| !s.is_empty()),
            )
        };
        let out = f(self.items.get_mut(id)?);
        let (new_owner, new_named) = {
            let it = self.items.get(id)?;
            (
                it.owner_id.clone(),
                it.named.as_deref().is_some_and(|s| !s.is_empty()),
            )
        };
        if old_owner != new_owner {
            if let Some(owner) = old_owner {
                indices::detach_item_owner(
                    &mut self.items_by_person,
                    &mut self.items_by_owner,
                    &owner,
                    id,
                    &self.items,
                );
            }
            if let Some(owner) = new_owner
                && !owner.is_empty()
            {
                indices::attach_item_owner(
                    &mut self.items_by_person,
                    &mut self.items_by_owner,
                    owner,
                    id,
                    Some(&self.items),
                );
            }
        }
        if old_named && !new_named {
            indices::remove_ordered(&mut self.items_by_named, id, &self.items);
        } else if !old_named && new_named {
            indices::put_item(&mut self.items_by_named, id, Some(&self.items));
        }
        self.debug_assert_item_indexed(id);
        Some(out)
    }

    /// Mutates `places[id]` in place while automatically moving residents across `by_province`
    /// if `province_id` changes and advancing [`Self::places_tile_epoch`] if `tile` changes.
    pub fn mutate_place<R>(
        &mut self,
        id: PlaceId,
        f: impl FnOnce(&mut PlaceRecord) -> R,
    ) -> Option<R> {
        let (old_prov, old_tile) = {
            let pl = self.places.get(id)?;
            (
                pl.province_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s)),
                pl.tile.clone(),
            )
        };
        let out = f(self.places.get_mut(id)?);
        let (new_prov, tile_changed) = {
            let pl = self.places.get(id)?;
            (
                pl.province_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<ProvinceId>("v", s)),
                pl.tile != old_tile,
            )
        };
        if tile_changed {
            self.places_tile_epoch = self.places_tile_epoch.wrapping_add(1);
        }
        if old_prov != new_prov {
            for pid in self.by_place(id).to_vec() {
                if let Some(pr) = old_prov {
                    indices::remove_vec_ordered(&mut self.by_province, &pr, pid, &self.people);
                }
                if let Some(pr) = new_prov {
                    indices::put_vec(&mut self.by_province, pr, pid, Some(&self.people));
                }
            }
        }
        self.debug_assert_place_indexed(id);
        Some(out)
    }

    /// Mutates `ties[id]` in place while automatically resyncing `ties_by_person` and `ties_pair`
    /// if either endpoint `(a, b)` changes.
    pub fn mutate_tie<R>(&mut self, id: TieId, f: impl FnOnce(&mut TieRecord) -> R) -> Option<R> {
        let (old_a, old_b) = {
            let t = self.ties.get(id)?;
            (
                parse_prefixed_id::<PersonId>("p", &t.a),
                parse_prefixed_id::<PersonId>("p", &t.b),
            )
        };
        let out = f(self.ties.get_mut(id)?);
        let (new_a, new_b) = {
            let t = self.ties.get(id)?;
            (
                parse_prefixed_id::<PersonId>("p", &t.a),
                parse_prefixed_id::<PersonId>("p", &t.b),
            )
        };
        if (old_a, old_b) != (new_a, new_b) {
            if let Some(pa) = old_a {
                indices::remove_vec_ordered(&mut self.ties_by_person, &pa, id, &self.ties);
            }
            if let Some(pb) = old_b
                && Some(pb) != old_a
            {
                indices::remove_vec_ordered(&mut self.ties_by_person, &pb, id, &self.ties);
            }
            if let (Some(pa), Some(pb)) = (old_a, old_b) {
                let pair = indices::canonical_pair(pa, pb);
                if self.ties_pair.get(&pair) == Some(&id) {
                    self.ties_pair.remove(&pair);
                    if let Some(other) = self.last_tie_of_pair(pa, pair) {
                        self.ties_pair.insert(pair, other);
                    }
                }
            }
            self.attach_tie_indices(id, false);
        }
        self.debug_assert_tie_indexed(id);
        Some(out)
    }

    // --- Fast O(log N) per-entity and full-table debug-build index consistency assertions ---

    /// Full-table secondary-index consistency assertion active only in debug builds.
    pub fn debug_assert_indices_synced(&self) {
        #[cfg(debug_assertions)]
        {
            let expected = self.compute_indices();
            debug_assert_eq!(self.living, expected.living, "living index out of sync");
            debug_assert_eq!(self.by_sect, expected.by_sect, "by_sect index out of sync");
            debug_assert_eq!(
                self.by_province, expected.by_province,
                "by_province index out of sync"
            );
            debug_assert_eq!(
                self.by_place, expected.by_place,
                "by_place index out of sync"
            );
            debug_assert_eq!(self.by_clan, expected.by_clan, "by_clan index out of sync");
            debug_assert_eq!(
                self.items_by_person, expected.items_by_person,
                "items_by_person index out of sync"
            );
            debug_assert_eq!(
                self.items_by_owner, expected.items_by_owner,
                "items_by_owner index out of sync"
            );
            debug_assert_eq!(
                self.items_by_named, expected.items_by_named,
                "items_by_named index out of sync"
            );
            debug_assert_eq!(
                self.ties_by_person, expected.ties_by_person,
                "ties_by_person index out of sync"
            );
            debug_assert_eq!(
                self.ties_pair, expected.ties_pair,
                "ties_pair index out of sync"
            );
        }
    }

    pub(super) fn debug_assert_person_indexed(&self, id: PersonId) {
        #[cfg(debug_assertions)]
        if let Some(p) = self.people.get(id) {
            let in_living = contains_ordered(&self.living, id, &self.people);
            debug_assert_eq!(
                in_living, p.alive,
                "person '{id}' alive={} disagrees with living index",
                p.alive
            );
            if p.alive {
                if let Some(s) = p
                    .sect_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<SectId>("s", s))
                {
                    debug_assert!(
                        contains_ordered(self.by_sect(s), id, &self.people),
                        "living person '{id}' missing from by_sect[{s}]"
                    );
                }
                if let Some(pl) = p
                    .location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                {
                    debug_assert!(
                        contains_ordered(self.by_place(pl), id, &self.people),
                        "living person '{id}' missing from by_place[{pl}]"
                    );
                    if let Some(pr) = self.province_of_place(pl) {
                        debug_assert!(
                            contains_ordered(self.by_province(pr), id, &self.people),
                            "living person '{id}' missing from by_province[{pr}]"
                        );
                    }
                }
                if let Some(clan) = indices::normalized_clan_key(p) {
                    debug_assert!(
                        contains_ordered(self.by_clan(&clan), id, &self.people),
                        "living person '{id}' missing from by_clan['{clan}']"
                    );
                }
            }
        }
        #[cfg(not(debug_assertions))]
        let _ = id;
    }

    pub(super) fn debug_assert_item_indexed(&self, id: ItemId) {
        #[cfg(debug_assertions)]
        if let Some(it) = self.items.get(id) {
            if let Some(owner) = it.owner_id.as_deref().filter(|s| !s.is_empty()) {
                debug_assert!(
                    contains_ordered(self.items_by_owner(owner), id, &self.items),
                    "item '{id}' missing from items_by_owner['{owner}']"
                );
            }
            let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
            debug_assert_eq!(
                contains_ordered(&self.items_by_named, id, &self.items),
                is_named,
                "item '{id}' named={is_named} disagrees with items_by_named"
            );
        }
        #[cfg(not(debug_assertions))]
        let _ = id;
    }

    pub(super) fn debug_assert_place_indexed(&self, id: PlaceId) {
        #[cfg(debug_assertions)]
        if let Some(pr) = self.province_of_place(id) {
            for &pid in self.by_place(id) {
                debug_assert!(
                    contains_ordered(self.by_province(pr), pid, &self.people),
                    "resident '{pid}' at place '{id}' missing from by_province[{pr}]"
                );
            }
        }
        #[cfg(not(debug_assertions))]
        let _ = id;
    }

    pub(super) fn debug_assert_tie_indexed(&self, id: TieId) {
        #[cfg(debug_assertions)]
        if let Some(t) = self.ties.get(id) {
            let a = parse_prefixed_id::<PersonId>("p", &t.a);
            let b = parse_prefixed_id::<PersonId>("p", &t.b);
            if let Some(pa) = a {
                debug_assert!(
                    contains_ordered(self.ties_by_person(pa), id, &self.ties),
                    "tie '{id}' missing from ties_by_person[{pa}]"
                );
            }
            if let Some(pb) = b {
                debug_assert!(
                    contains_ordered(self.ties_by_person(pb), id, &self.ties),
                    "tie '{id}' missing from ties_by_person[{pb}]"
                );
            }
            if let (Some(pa), Some(pb)) = (a, b) {
                debug_assert!(
                    self.tie_by_pair(pa, pb).is_some(),
                    "tie '{id}' pair ({pa}, {pb}) missing from ties_pair"
                );
            }
        }
        #[cfg(not(debug_assertions))]
        let _ = id;
    }
}
