//! Event flag, follow-up, story instance, and event metadata storage.

use serde::{Deserialize, Serialize};
use sim_core::OrdMap;
use sim_data::{EventFlagRecord, EventFollowupRecord, EventMetaRecord, EventStoryRecord};

/// Authoritative container for the 4 event-lifecycle WorldDB tables.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct EventStore {
    /// Flags and story variables (`event_flags`).
    pub flags: OrdMap<String, EventFlagRecord>,
    /// Scheduled event follow-ups (`event_followups`).
    pub followups: OrdMap<String, EventFollowupRecord>,
    /// Active and completed story arcs (`event_stories`).
    pub stories: OrdMap<String, EventStoryRecord>,
    /// Event engine queue, pacing, and budget records (`event_meta`).
    pub meta: OrdMap<String, EventMetaRecord>,
}

impl EventStore {
    /// Creates an empty [`EventStore`].
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Reads an event flag or variable by composite key (for example `"flag:p1|foo"`).
    #[must_use]
    pub fn get_flag(&self, key: &str) -> Option<&EventFlagRecord> {
        self.flags.get(key)
    }

    /// Inserts or replaces an event flag record.
    pub fn set_flag(&mut self, record: EventFlagRecord) {
        self.flags.insert(record.id.clone(), record);
    }

    /// Removes an event flag record preserving insertion order.
    pub fn remove_flag(&mut self, key: &str) -> Option<EventFlagRecord> {
        self.flags.shift_remove(key)
    }

    /// Inserts or replaces a scheduled follow-up record.
    pub fn set_followup(&mut self, record: EventFollowupRecord) {
        self.followups.insert(record.id.clone(), record);
    }

    /// Removes a scheduled follow-up record preserving insertion order.
    pub fn remove_followup(&mut self, key: &str) -> Option<EventFollowupRecord> {
        self.followups.shift_remove(key)
    }

    /// Removes expired event flags (`kind == "flag"` or legacy empty kind with
    /// `0 <= expires_season <= current_season`), returning count removed.
    pub fn expire_flags(&mut self, current_season: i64) -> usize {
        let expired: Vec<String> = self
            .flags
            .iter()
            .filter_map(|(k, rec)| {
                if rec.kind != "flag" && !rec.kind.is_empty() {
                    return None;
                }
                rec.expires_season
                    .filter(|&exp| exp >= 0 && exp <= current_season)
                    .map(|_| k.clone())
            })
            .collect();
        for key in &expired {
            self.flags.shift_remove(key);
        }
        expired.len()
    }

    /// Returns clones of all scheduled follow-ups due on or before `current_season`.
    #[must_use]
    pub fn due_followups(&self, current_season: i64) -> Vec<EventFollowupRecord> {
        self.followups
            .values()
            .filter(|rec| rec.due_season <= current_season)
            .cloned()
            .collect()
    }

    /// Returns references to all active story arc instances.
    #[must_use]
    pub fn active_stories(&self) -> Vec<&EventStoryRecord> {
        self.stories
            .values()
            .filter(|rec| {
                rec.status == "active" || (rec.status.is_empty() && rec.ended_season.is_none())
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn expire_flags_skips_var_records() {
        let mut store = EventStore::new();
        store.set_flag(EventFlagRecord {
            id: "var:world|counter".to_owned(),
            kind: "var".to_owned(),
            expires_season: Some(0),
            ..EventFlagRecord::default()
        });
        store.set_flag(EventFlagRecord {
            id: "flag:world|expired".to_owned(),
            kind: "flag".to_owned(),
            expires_season: Some(0),
            ..EventFlagRecord::default()
        });
        store.set_flag(EventFlagRecord {
            id: "flag:world|legacy".to_owned(),
            kind: String::new(),
            expires_season: Some(2),
            ..EventFlagRecord::default()
        });
        assert_eq!(store.expire_flags(3), 2);
        assert!(store.get_flag("var:world|counter").is_some());
        assert!(store.get_flag("flag:world|expired").is_none());
        assert!(store.get_flag("flag:world|legacy").is_none());
    }
}
