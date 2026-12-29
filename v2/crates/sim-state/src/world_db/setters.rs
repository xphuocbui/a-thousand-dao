//! Additional eager-index setters on [`WorldDb`] keeping all 10 secondary indices in sync.

use sim_core::{
    IdKey, ItemId, MAX_TABLE_ID, PersonId, PlaceId, ProvinceId, SimError, SimResult, TieId,
};
use sim_data::{PersonRecord, PlaceRecord};

use super::{WorldDb, indices};
use crate::ledger::Holder;

impl WorldDb {
    /// Applies persisted `db.next_ids` monotonic floors to every typed [`sim_core::Table`].
    pub fn apply_next_id_floors(&mut self) {
        for (table, &floor) in self.next_ids.iter() {
            match table.as_str() {
                "people" => self.people.set_next_id_floor(floor),
                "items" => self.items.set_next_id_floor(floor),
                "sects" => self.sects.set_next_id_floor(floor),
                "places" => self.places.set_next_id_floor(floor),
                "regions" => self.regions.set_next_id_floor(floor),
                "provinces" => self.provinces.set_next_id_floor(floor),
                "events" => self.events.set_next_id_floor(floor),
                "ties" => self.ties.set_next_id_floor(floor),
                "auctions" => self.auctions.set_next_id_floor(floor),
                _ => {}
            }
        }
    }

    /// Allocates the next monotonic 1-based ID for `table`, returning `None` once exhausted.
    pub fn try_alloc_id(&mut self, table: &str) -> Option<u32> {
        let table_floor = match table {
            "people" => self.people.next_id(),
            "items" => self.items.next_id(),
            "sects" => self.sects.next_id(),
            "places" => self.places.next_id(),
            "regions" => self.regions.next_id(),
            "provinces" => self.provinces.next_id(),
            "events" => self.events.next_id(),
            "ties" => self.ties.next_id(),
            "auctions" => self.auctions.next_id(),
            _ => 1,
        };
        let persisted_floor = self.next_ids.get(table).copied().unwrap_or(1);
        let id = table_floor.max(persisted_floor).max(1);
        let set_floor = |db: &mut Self, table: &str, floor: u32| match table {
            "people" => db.people.set_next_id_floor(floor),
            "items" => db.items.set_next_id_floor(floor),
            "sects" => db.sects.set_next_id_floor(floor),
            "places" => db.places.set_next_id_floor(floor),
            "regions" => db.regions.set_next_id_floor(floor),
            "provinces" => db.provinces.set_next_id_floor(floor),
            "events" => db.events.set_next_id_floor(floor),
            "ties" => db.ties.set_next_id_floor(floor),
            "auctions" => db.auctions.set_next_id_floor(floor),
            _ => {}
        };
        if id > MAX_TABLE_ID {
            let cap = MAX_TABLE_ID + 1;
            if let Some(slot) = self.next_ids.get_mut(table) {
                *slot = cap;
            } else {
                self.next_ids.insert(table.to_owned(), cap);
            }
            set_floor(self, table, cap);
            return None;
        }
        let next = id.saturating_add(1);
        if let Some(slot) = self.next_ids.get_mut(table) {
            *slot = next;
        } else {
            self.next_ids.insert(table.to_owned(), next);
        }
        set_floor(self, table, next);
        Some(id)
    }

    /// Allocates the next monotonic 1-based ID for `table`, or `0` once exhausted (`> MAX_TABLE_ID`).
    pub fn alloc_id(&mut self, table: &str) -> u32 {
        self.try_alloc_id(table).unwrap_or(0)
    }

    /// Read-only preflight verifying whether [`Self::try_switch_player`] to `to` would succeed.
    ///
    /// Rejects `Some(missing)`, out-of-range person IDs, and any ledger player-migration
    /// arithmetic/escrow violation without mutating `self`.
    pub fn can_switch_player(&self, to: Option<PersonId>) -> SimResult<()> {
        if let Some(id) = to {
            if id.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("cannot switch player to id '{id}' exceeding {MAX_TABLE_ID}"),
                });
            }
            if self.people.get(id).is_none() {
                return Err(SimError::NotFound {
                    kind: "person",
                    id: id.to_string(),
                });
            }
        }
        let old = self.ledger.player_id();
        if let Some(oid) = old
            && oid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("cannot switch player from id '{oid}' exceeding {MAX_TABLE_ID}"),
            });
        }
        let mut ledger_probe = self.ledger.clone();
        ledger_probe.try_migrate_player(old, to)
    }

    /// Fallible variant of [`Self::switch_player`]: rejects `Some(missing)` or out-of-range IDs
    /// without mutating state.
    ///
    /// Primitive-layer setter: permits switching onto `alive == false` records and does not cancel
    /// open auction lots or refund escrowed fees; domain callers must enforce those rules first.
    pub fn try_switch_player(&mut self, to: Option<PersonId>) -> SimResult<()> {
        if let Some(id) = to {
            if id.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("cannot switch player to id '{id}' exceeding {MAX_TABLE_ID}"),
                });
            }
            if self.people.get(id).is_none() {
                return Err(SimError::NotFound {
                    kind: "person",
                    id: id.to_string(),
                });
            }
        }
        let old = self.ledger.player_id();
        if let Some(oid) = old
            && oid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("cannot switch player from id '{oid}' exceeding {MAX_TABLE_ID}"),
            });
        }
        // Validate and migrate the ledger BEFORE mutating `is_player` flags or indices.
        self.ledger.try_migrate_player(old, to)?;
        let mut affected: Vec<PersonId> = self
            .people
            .iter()
            .filter_map(|(id, p)| p.is_player.then_some(id))
            .collect();
        if let Some(oid) = old
            && !affected.contains(&oid)
        {
            affected.push(oid);
        }
        if let Some(nid) = to
            && !affected.contains(&nid)
        {
            affected.push(nid);
        }
        for &pid in &affected {
            self.detach_person_indices(pid);
        }
        for (_, p) in self.people.iter_mut() {
            if p.is_player {
                p.is_player = false;
            }
        }
        if let Some(p) = to.and_then(|id| self.people.get_mut(id)) {
            p.is_player = true;
        }
        for &pid in &affected {
            self.attach_person_indices(pid, false);
        }
        Ok(())
    }

    /// Makes `to` the active player (or nobody), keeping the ledger, `is_player` flags,
    /// and `by_clan` index in step. Ignores `Some(missing)` to preserve parity.
    ///
    /// Cancel the old player's auction lots first if they should be returned; any listing
    /// fee still held stays with the person who paid it.
    pub fn switch_player(&mut self, to: Option<PersonId>) {
        let _ = self.try_switch_player(to);
    }

    /// Updates a person's `clan_id` and keeps `by_clan` in sync (living non-player non-beast only).
    pub fn set_person_clan(&mut self, id: PersonId, clan_id: Option<String>) -> SimResult<()> {
        let Some((old_raw, old_key)) = self
            .people
            .get(id)
            .map(|p| (p.clan_id.clone(), indices::normalized_clan_key(p)))
        else {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        };
        if old_raw == clan_id {
            return Ok(());
        }
        if let Some(old) = old_key {
            indices::remove_vec_ordered(&mut self.by_clan, &old, id, &self.people);
        }
        let new_key = if let Some(p) = self.people.get_mut(id) {
            p.clan_id = clan_id;
            indices::normalized_clan_key(p)
        } else {
            None
        };
        if let Some(nk) = new_key {
            indices::put_vec(&mut self.by_clan, nk, id, Some(&self.people));
        }
        Ok(())
    }

    /// Removes a person record and detaches indices, refusing if active player (by ledger ID or
    /// `is_player` flag), holding any non-zero or non-finite balance, or named as payer on an
    /// active escrow hold.
    ///
    /// Primitive-layer setter: does NOT cascade-delete or rewrite referencing `ties`,
    /// `items.owner_id`, or `sects.leader_id`; callers must clean up references first.
    pub fn remove_person(&mut self, id: PersonId) -> SimResult<Option<PersonRecord>> {
        if self.ledger.player_id() == Some(id) || self.people.get(id).is_some_and(|p| p.is_player) {
            return Err(SimError::Invariant {
                reason: format!("cannot remove active player '{id}'"),
            });
        }
        let bal = self.ledger.balance(&Holder::Npc(id));
        if !bal.is_finite() || bal != 0.0 {
            return Err(SimError::Invariant {
                reason: format!("cannot remove person '{id}' with non-zero balance {bal}"),
            });
        }
        if self.ledger.has_escrow_for_payer(&id.to_string()) {
            return Err(SimError::Invariant {
                reason: format!("cannot remove person '{id}' with active escrow hold"),
            });
        }
        self.detach_person_indices(id);
        self.hook_dirty_people.shift_remove(&id);
        Ok(self.people.remove(id))
    }

    /// Updates an item's `named` relic key and keeps `items_by_named` in table order.
    pub fn set_item_named(&mut self, id: ItemId, named: Option<String>) -> SimResult<()> {
        let Some(old_named) = self.items.get(id).map(|it| it.named.clone()) else {
            return Err(SimError::NotFound {
                kind: "item",
                id: id.to_string(),
            });
        };
        let was_named = old_named.as_deref().is_some_and(|s| !s.is_empty());
        let now_named = named.as_deref().is_some_and(|s| !s.is_empty());
        if let Some(it) = self.items.get_mut(id) {
            it.named = named;
        }
        if was_named && !now_named {
            indices::remove_ordered(&mut self.items_by_named, id, &self.items);
        } else if !was_named && now_named {
            indices::put_item(&mut self.items_by_named, id, Some(&self.items));
        }
        Ok(())
    }

    /// Inserts or replaces a place, moving its residents in `by_province` if its province changed,
    /// and advancing [`Self::places_tile_epoch`] on insert or `tile` change.
    pub fn upsert_place(&mut self, id: PlaceId, record: PlaceRecord) {
        let _ = self.try_upsert_place(id, record);
    }

    /// Updates a place's `province_id` and moves its living residents between `by_province` buckets.
    pub fn set_place_province(
        &mut self,
        id: PlaceId,
        province_id: Option<ProvinceId>,
    ) -> SimResult<()> {
        if self.places.get(id).is_none() {
            return Err(SimError::NotFound {
                kind: "place",
                id: id.to_string(),
            });
        }
        let old_prov = self.province_of_place(id);
        if let Some(pl) = self.places.get_mut(id) {
            pl.province_id = province_id.map(|pr| pr.to_string());
        }
        if old_prov == province_id {
            return Ok(());
        }
        for pid in self.by_place(id).to_vec() {
            if let Some(pr) = old_prov {
                indices::remove_vec_ordered(&mut self.by_province, &pr, pid, &self.people);
            }
            if let Some(pr) = province_id {
                indices::put_vec(&mut self.by_province, pr, pid, Some(&self.people));
            }
        }
        Ok(())
    }

    /// Marks `id` and any existing pinned `dao_lu`/`su_do` counterparts dirty for `S8b_ties`
    /// hook refresh whenever `id`'s location or realm changes (`npc-relationships-built.md`).
    pub fn mark_hook_dirty_with_pinned(&mut self, id: PersonId) {
        self.mark_hook_dirty(id);
        let mut partners: Vec<PersonId> = Vec::new();
        for &tid in self.ties_by_person(id) {
            let Some(tie) = self.ties.get(tid) else {
                continue;
            };
            let has_hook_pin = tie
                .pin
                .as_ref()
                .and_then(serde_json::Value::as_object)
                .is_some_and(|p| p.contains_key("dao_lu") || p.contains_key("su_do"));
            if !has_hook_pin {
                continue;
            }
            let other_s = if id.matches_str(&tie.a) {
                &tie.b
            } else {
                &tie.a
            };
            if let Ok(other_id) = other_s.parse::<PersonId>()
                && other_id != id
                && self.people.get(other_id).is_some()
                && !partners.contains(&other_id)
            {
                partners.push(other_id);
            }
        }
        for partner_id in partners {
            self.mark_hook_dirty(partner_id);
        }
    }

    /// Updates a tie's `(a, b)` endpoints and keeps `ties_by_person` and `ties_pair` in sync.
    pub fn set_tie_endpoints(&mut self, id: TieId, a: String, b: String) -> SimResult<()> {
        let Some((old_a, old_b)) = self.ties.get(id).map(|t| (t.a.clone(), t.b.clone())) else {
            return Err(SimError::NotFound {
                kind: "tie",
                id: id.to_string(),
            });
        };
        if old_a == a && old_b == b {
            return Ok(());
        }
        self.detach_tie_indices(id);
        if let Some(t) = self.ties.get_mut(id) {
            t.a = a;
            t.b = b;
        }
        self.attach_tie_indices(id, false);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use sim_data::{ItemRecord, PlaceRecord, TieRecord};

    use super::*;

    #[test]
    fn extra_setters_keep_every_index_in_sync() {
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let p3 = PersonId::from_u32(3).expect("p3");
        let l1 = PlaceId::from_u32(1).expect("l1");
        let v1 = ProvinceId::from_u32(1).expect("v1");
        let v2 = ProvinceId::from_u32(2).expect("v2");
        let i1 = ItemId::from_u32(1).expect("i1");
        let i2 = ItemId::from_u32(2).expect("i2");
        let t1 = TieId::from_u32(1).expect("t1");
        let t2 = TieId::from_u32(2).expect("t2");

        db.upsert_place(
            l1,
            PlaceRecord {
                id: "l1".to_owned(),
                province_id: Some("v1".to_owned()),
                ..PlaceRecord::default()
            },
        );
        for (id, alive, clan) in [
            (p1, true, Some("c1")),
            (p2, false, Some("c1")),
            (p3, true, None),
        ] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive,
                    clan_id: clan.map(str::to_owned),
                    location_id: Some("l1".to_owned()),
                    ..PersonRecord::default()
                },
            );
        }
        db.set_person_clan(p2, Some("c2".to_owned())).expect("clan");
        assert_eq!(db.by_clan("c1"), &[p1]);
        assert_eq!(db.by_clan("  C1 "), &[p1]);
        assert!(db.by_clan("c2").is_empty());
        db.set_person_clan(p3, Some("  C2 ".to_owned()))
            .expect("clan p3");
        assert_eq!(db.by_clan("c2"), &[p3]);
        db.try_switch_player(Some(p3)).expect("p3 player");
        assert!(db.by_clan("c2").is_empty());
        db.try_switch_player(None).expect("detach p3");
        assert_eq!(db.by_clan("c2"), &[p3]);
        db.set_place_province(l1, Some(v2)).expect("prov");
        assert!(db.by_province(v1).is_empty());
        assert_eq!(db.by_province(v2), &[p1, p3]);
        db.audit().expect("after clan and province");

        db.upsert_item(
            i2,
            ItemRecord {
                id: "i2".to_owned(),
                ..ItemRecord::default()
            },
        );
        db.upsert_item(
            i1,
            ItemRecord {
                id: "i1".to_owned(),
                named: Some("relic_a".to_owned()),
                ..ItemRecord::default()
            },
        );
        db.set_item_named(i2, Some("relic_b".to_owned()))
            .expect("named");
        assert_eq!(db.items_by_named(), &[i2, i1]);
        db.set_item_named(i1, None).expect("unname");
        assert_eq!(db.items_by_named(), &[i2]);
        db.audit().expect("after item named");

        db.upsert_tie(
            t1,
            TieRecord {
                id: "t1".to_owned(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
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
        db.set_tie_endpoints(t2, "p1".to_owned(), "p3".to_owned())
            .expect("repoint");
        assert_eq!(db.tie_by_pair(p1, p2), Some(t1));
        assert_eq!(db.tie_by_pair(p1, p3), Some(t2));
        db.audit().expect("after tie endpoints");

        assert!(db.remove_person(p1).expect("remove p1").is_some());
        assert!(db.by_clan("c1").is_empty());
        assert_eq!(db.living(), &[p3]);
        db.audit().expect("after remove person");
    }

    #[test]
    fn remove_person_refuses_active_player_balance_and_escrow() {
        let mut db = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let p3 = PersonId::from_u32(3).expect("p3");
        for id in [p1, p2, p3] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    ..PersonRecord::default()
                },
            );
        }
        db.try_switch_player(Some(p1)).expect("p1 player");
        assert!(db.remove_person(p1).is_err());

        db.ledger.seed_balance(&Holder::Npc(p2), 10.0);
        assert!(db.remove_person(p2).is_err());

        db.ledger.seed_balance(&Holder::Npc(p3), 5.0);
        db.ledger
            .hold_fee(
                crate::ledger::FeeLotKey("c1:1".to_owned()),
                &Holder::Npc(p3),
                5,
            )
            .expect("hold");
        assert_eq!(db.ledger.balance(&Holder::Npc(p3)), 0.0);
        assert!(db.remove_person(p3).is_err());

        let p4 = PersonId::from_u32(4).expect("p4");
        let p5 = PersonId::from_u32(5).expect("p5");
        let p6 = PersonId::from_u32(6).expect("p6");
        for (id, is_player) in [(p4, false), (p5, false), (p6, true)] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    is_player,
                    ..PersonRecord::default()
                },
            );
        }
        db.ledger.seed_balance(&Holder::Npc(p4), 5e-10);
        assert!(db.remove_person(p4).is_err());
        db.ledger.seed_balance(&Holder::Npc(p5), f64::NAN);
        assert!(db.remove_person(p5).is_err());
        assert!(db.remove_person(p6).is_err());
    }

    #[test]
    fn alloc_id_and_check_next_id_honor_exhausted_sentinel() {
        let mut db = WorldDb::new();
        db.next_ids.insert("people".to_owned(), MAX_TABLE_ID);
        assert_eq!(db.alloc_id("people"), MAX_TABLE_ID);
        assert_eq!(db.next_ids.get("people").copied(), Some(MAX_TABLE_ID + 1));
        assert_eq!(db.alloc_id("people"), 0);
        assert_eq!(db.try_alloc_id("people"), None);
        assert_eq!(db.next_ids.get("people").copied(), Some(MAX_TABLE_ID + 1));
        super::super::check_next_id(MAX_TABLE_ID + 1).expect("exhausted sentinel valid");
        assert!(super::super::check_next_id(MAX_TABLE_ID + 2).is_err());
    }
}
