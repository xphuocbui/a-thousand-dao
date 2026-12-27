//! Secondary-index, ledger, escrow-payer, and player-identity audits for [`WorldDb`].

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PersonId, SectId, SimError, SimResult};

use super::{WorldDb, parse_prefixed_id};

/// Zero-allocation canonical match check equivalent to `rec_id == id.to_string()`.
#[inline]
pub(super) fn id_matches<Id: IdKey>(id: Id, rec_id: &str) -> bool {
    let Some(digits) = rec_id.strip_prefix(Id::PREFIX) else {
        return false;
    };
    let bytes = digits.as_bytes();
    if bytes.is_empty() || bytes.len() > 10 || bytes[0] == b'0' {
        return false;
    }
    let mut acc: u64 = 0;
    for &b in bytes {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return false;
        }
        acc = acc * 10 + u64::from(d);
    }
    acc == u64::from(id.get())
}

impl WorldDb {
    /// Verifies that every non-`Table` keyed map record carries `record.id == map_key` and
    /// that any embedded `"id"` field inside untyped maps (`markets`, `event_meta`, `quests`,
    /// `quest_meta`, `world`) is a string matching its map key.
    pub fn verify_non_table_map_ids(&self) -> SimResult<()> {
        fn check_map<T>(
            label: &str,
            map: &OrdMap<String, T>,
            id_of: impl Fn(&T) -> &str,
        ) -> SimResult<()> {
            for (k, rec) in map.iter() {
                if k.is_empty() {
                    return Err(SimError::SaveCorrupt {
                        reason: format!("{label} contains empty map key"),
                    });
                }
                let actual = id_of(rec);
                if actual != k.as_str() {
                    return Err(SimError::SaveCorrupt {
                        reason: format!("{label}[{k}].id '{actual}' does not match key '{k}'"),
                    });
                }
            }
            Ok(())
        }
        fn check_embedded_id(
            label: &str,
            key: &str,
            fields: &OrdMap<String, Value>,
        ) -> SimResult<()> {
            let Some(val) = fields.get("id") else {
                return Ok(());
            };
            match val.as_str() {
                Some(s) if s == key => Ok(()),
                Some(s) => Err(SimError::SaveCorrupt {
                    reason: format!("{label}[{key}].id '{s}' does not match key '{key}'"),
                }),
                None => Err(SimError::SaveCorrupt {
                    reason: format!(
                        "{label}[{key}].id must be a string matching key '{key}', got {val}"
                    ),
                }),
            }
        }
        check_map("ratings", &self.ratings, |r| r.id.as_str())?;
        check_map("standing", &self.standing, |r| r.id.as_str())?;
        check_map("markets", &self.markets, |r| r.id.as_str())?;
        for (k, rec) in self.markets.iter() {
            if k == "mk:" {
                return Err(SimError::SaveCorrupt {
                    reason: "markets key 'mk:' has empty market key".to_owned(),
                });
            }
            check_embedded_id("markets", k, &rec.fields)?;
        }
        check_map("great_projects", &self.great_projects, |r| r.id.as_str())?;
        check_map("event_flags", &self.event_store.flags, |r| r.id.as_str())?;
        check_map("event_followups", &self.event_store.followups, |r| {
            r.id.as_str()
        })?;
        check_map("event_stories", &self.event_store.stories, |r| {
            r.id.as_str()
        })?;
        check_map("event_meta", &self.event_store.meta, |r| r.id.as_str())?;
        for (k, rec) in self.event_store.meta.iter() {
            check_embedded_id("event_meta", k, &rec.fields)?;
        }
        check_map("quests", &self.quests, |r| r.id.as_str())?;
        for (k, rec) in self.quests.iter() {
            check_embedded_id("quests", k, &rec.fields)?;
        }
        check_map("quest_boards", &self.quest_boards, |r| r.id.as_str())?;
        check_map("quest_meta", &self.quest_meta, |r| r.id.as_str())?;
        for (k, rec) in self.quest_meta.iter() {
            check_embedded_id("quest_meta", k, &rec.fields)?;
        }
        for (key, slot) in [
            ("w_clock", &self.world.w_clock),
            ("w_meta", &self.world.w_meta),
            ("w_wars", &self.world.w_wars),
            ("w_npc_arcs", &self.world.w_npc_arcs),
            ("w_tie_queue", &self.world.w_tie_queue),
            ("w_tie_rows", &self.world.w_tie_rows),
            ("w_cast_life", &self.world.w_cast_life),
            ("w_abode_npcs", &self.world.w_abode_npcs),
            ("w_observer_state", &self.world.w_observer_state),
            ("w_storyteller_rules", &self.world.w_storyteller_rules),
            ("w_talent", &self.world.w_talent),
            ("w_world_ledgers", &self.world.w_world_ledgers),
            ("w_scripted_events", &self.world.w_scripted_events),
        ] {
            if let Some(fields) = slot {
                check_embedded_id("world", key, fields)?;
            }
        }
        for (key, fields) in self.world.extras.iter() {
            if key.is_empty() {
                return Err(SimError::SaveCorrupt {
                    reason: "world.extras contains empty map key".to_owned(),
                });
            }
            if key == "pending_event" {
                // `sim_story::events::pulse::store_pending_event` mirrors a serialized
                // `LiveEvent` under `world.extras["pending_event"]` whose `"id"` holds
                // the event `template_id` rather than `"pending_event"`.
                if let Some(val) = fields.get("id")
                    && !val.is_string()
                {
                    return Err(SimError::SaveCorrupt {
                        reason: format!("world[pending_event].id must be a string, got {val}"),
                    });
                }
                continue;
            }
            check_embedded_id("world", key, fields)?;
        }
        Ok(())
    }

    /// Verifies that every private index equals a clean rebuild AND checks ledger/escrow parity.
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
        self.audit_ledger_parity()?;
        for &pid in self.hook_dirty_people.keys() {
            if self.people.get(pid).is_none() {
                return Err(SimError::Invariant {
                    reason: format!("hook_dirty_people references missing person '{pid}'"),
                });
            }
        }
        Ok(())
    }

    /// Verifies escrow invariants, escrow payer existence, absence of ghost balances in dense
    /// ledger slots, and strict parity between `ledger.player_id()` and `people[*].is_player`.
    pub fn audit_ledger_parity(&self) -> SimResult<()> {
        self.ledger.check_escrow_invariant()?;
        for (i, &bal) in self.ledger.npc_balances().iter().enumerate() {
            if bal == 0.0 {
                continue;
            }
            let live = u32::try_from(i)
                .ok()
                .and_then(PersonId::from_u32)
                .is_some_and(|pid| self.people.get(pid).is_some());
            if !live {
                return Err(SimError::Invariant {
                    reason: format!("ghost balance in npc_balances[{i}]: {bal}"),
                });
            }
        }
        for (i, &bal) in self.ledger.sect_balances().iter().enumerate() {
            if bal == 0.0 {
                continue;
            }
            let live = u32::try_from(i)
                .ok()
                .and_then(SectId::from_u32)
                .is_some_and(|sid| self.sects.get(sid).is_some());
            if !live {
                return Err(SimError::Invariant {
                    reason: format!("ghost balance in sect_balances[{i}]: {bal}"),
                });
            }
        }
        let ledger_pid = self.ledger.player_id();
        for payer in self.ledger.escrow_payers() {
            if payer == "player" || payer.starts_with("pool:") || payer.starts_with("stash:") {
                continue;
            }
            if payer.starts_with('p') {
                let pid: PersonId =
                    parse_prefixed_id("p", payer).ok_or_else(|| SimError::InvalidId {
                        expected_prefix: "p",
                        raw: payer.to_owned(),
                    })?;
                let Some(person) = self.people.get(pid) else {
                    return Err(SimError::Invariant {
                        reason: format!("escrow hold references missing person '{payer}'"),
                    });
                };
                if ledger_pid == Some(pid) {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "active player '{pid}' has non-canonical escrow hold under '{payer}'"
                        ),
                    });
                }
                if !person.alive {
                    return Err(SimError::Invariant {
                        reason: format!("escrow hold references dead non-player person '{payer}'"),
                    });
                }
            } else if payer.starts_with('s') {
                let sid: SectId =
                    parse_prefixed_id("s", payer).ok_or_else(|| SimError::InvalidId {
                        expected_prefix: "s",
                        raw: payer.to_owned(),
                    })?;
                if self.sects.get(sid).is_none() {
                    return Err(SimError::Invariant {
                        reason: format!("escrow hold references missing sect '{payer}'"),
                    });
                }
            }
        }
        for (pid, p) in self.people.iter() {
            if p.is_player && ledger_pid != Some(pid) {
                return Err(SimError::Invariant {
                    reason: format!(
                        "player parity mismatch: person '{pid}' has is_player=true but ledger.player_id={ledger_pid:?}"
                    ),
                });
            }
        }
        if let Some(pid) = ledger_pid {
            if !self.people.get(pid).is_some_and(|p| p.is_player) {
                return Err(SimError::Invariant {
                    reason: format!(
                        "player parity mismatch: ledger.player_id='{pid}' missing or is_player=false"
                    ),
                });
            }
        } else {
            let orphan = self.ledger.player_balance_raw();
            if orphan != 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("detached ledger has non-zero player_balance: {orphan}"),
                });
            }
            if self.ledger.has_escrow_for_payer("player") {
                return Err(SimError::Invariant {
                    reason: "detached ledger has escrow held under 'player'".to_owned(),
                });
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use sim_data::PersonRecord;

    use super::*;
    use crate::ledger::{EscrowHold, FeeLotKey, Holder};

    #[test]
    fn audit_ledger_parity_catches_ghost_balances_and_detached_player() {
        let mut db = WorldDb::new();
        let ghost = PersonId::from_u32(5).expect("p5");
        db.ledger.seed_balance(&Holder::Npc(ghost), 100.0);
        assert!(db.audit_ledger_parity().is_err());

        let mut db2 = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db2.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                alive: true,
                ..PersonRecord::default()
            },
        );
        db2.ledger.seed_balance(&Holder::Player, 42.0);
        assert!(db2.audit_ledger_parity().is_err());
    }

    #[test]
    fn audit_ledger_parity_catches_missing_escrow_payer_and_active_player_alias() {
        let mut db = WorldDb::new();
        db.ledger.insert_raw_escrow_for_test(
            FeeLotKey("c1:ghost_p".to_owned()),
            EscrowHold {
                payer: "p99999".to_owned(),
                whole_stones: 10,
            },
        );
        let err = db.audit_ledger_parity().expect_err("ghost person escrow");
        assert!(err.to_string().contains("p99999"), "{err}");

        let mut db_sect = WorldDb::new();
        db_sect.ledger.insert_raw_escrow_for_test(
            FeeLotKey("c1:ghost_s".to_owned()),
            EscrowHold {
                payer: "s99".to_owned(),
                whole_stones: 10,
            },
        );
        let err_s = db_sect
            .audit_ledger_parity()
            .expect_err("ghost sect escrow");
        assert!(err_s.to_string().contains("s99"), "{err_s}");

        let mut db_alias = WorldDb::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        db_alias.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                alive: true,
                is_player: true,
                ..PersonRecord::default()
            },
        );
        db_alias.ledger.set_player_id_raw(Some(p1));
        db_alias.ledger.insert_raw_escrow_for_test(
            FeeLotKey("c1:alias".to_owned()),
            EscrowHold {
                payer: "p1".to_owned(),
                whole_stones: 5,
            },
        );
        let err_a = db_alias
            .audit_ledger_parity()
            .expect_err("non-canonical active player escrow");
        assert!(err_a.to_string().contains("non-canonical"), "{err_a}");
    }
}
