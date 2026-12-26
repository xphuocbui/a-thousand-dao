//! Shared 32-hook season pipeline context, observer trait, news buffer, and actor claims.
//!
//! Frozen cross-crate seam between `sim-world`, `sim-story`, and `sim-session`.

use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_state::WorldDb;

/// Exact 32-hook season pipeline step order matching `step_replay_deltas.json`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum StepName {
    S0Auctions,
    S0PreTick,
    S1,
    S2Spring,
    S2People,
    S3Sects,
    S4Admission,
    S4bBeasts,
    S5Duels,
    S6MapProd,
    S6Provinces,
    S6Abode,
    S6Beasts,
    S6MapChange,
    S7Economy,
    S7aMoney,
    S7bAuctions,
    S8ClaimsPrepass,
    S8Interaction,
    S8EventEngine,
    S8Scripted,
    S8CastLife,
    S8LivingEra,
    S8Evergreen,
    S8Marriages,
    S83Agency,
    S8NatalSync,
    S8bTies,
    S9Traits,
    S10News,
    S10bDynamicAges,
    S11Prune,
}

impl StepName {
    /// Complete 32-hook execution sequence for one season.
    pub const ALL: [Self; 32] = [
        Self::S0Auctions,
        Self::S0PreTick,
        Self::S1,
        Self::S2Spring,
        Self::S2People,
        Self::S3Sects,
        Self::S4Admission,
        Self::S4bBeasts,
        Self::S5Duels,
        Self::S6MapProd,
        Self::S6Provinces,
        Self::S6Abode,
        Self::S6Beasts,
        Self::S6MapChange,
        Self::S7Economy,
        Self::S7aMoney,
        Self::S7bAuctions,
        Self::S8ClaimsPrepass,
        Self::S8Interaction,
        Self::S8EventEngine,
        Self::S8Scripted,
        Self::S8CastLife,
        Self::S8LivingEra,
        Self::S8Evergreen,
        Self::S8Marriages,
        Self::S83Agency,
        Self::S8NatalSync,
        Self::S8bTies,
        Self::S9Traits,
        Self::S10News,
        Self::S10bDynamicAges,
        Self::S11Prune,
    ];

    /// Canonical hook name string matching `step_replay_deltas.json`.
    #[must_use]
    pub const fn as_oracle_str(self) -> &'static str {
        match self {
            Self::S0Auctions => "S0_auctions",
            Self::S0PreTick => "S0_pre_tick",
            Self::S1 => "S1",
            Self::S2Spring => "S2_spring",
            Self::S2People => "S2_people",
            Self::S3Sects => "S3_sects",
            Self::S4Admission => "S4_admission",
            Self::S4bBeasts => "S4b_beasts",
            Self::S5Duels => "S5_duels",
            Self::S6MapProd => "S6_map_prod",
            Self::S6Provinces => "S6_provinces",
            Self::S6Abode => "S6_abode",
            Self::S6Beasts => "S6_beasts",
            Self::S6MapChange => "S6_map_change",
            Self::S7Economy => "S7_economy",
            Self::S7aMoney => "S7a_money",
            Self::S7bAuctions => "S7b_auctions",
            Self::S8ClaimsPrepass => "S8_claims_prepass",
            Self::S8Interaction => "S8_interaction",
            Self::S8EventEngine => "S8_event_engine",
            Self::S8Scripted => "S8_scripted",
            Self::S8CastLife => "S8_cast_life",
            Self::S8LivingEra => "S8_living_era",
            Self::S8Evergreen => "S8_evergreen",
            Self::S8Marriages => "S8_marriages",
            Self::S83Agency => "S8_3_agency",
            Self::S8NatalSync => "S8_natal_sync",
            Self::S8bTies => "S8b_ties",
            Self::S9Traits => "S9_traits",
            Self::S10News => "S10_news",
            Self::S10bDynamicAges => "S10b_dynamic_ages",
            Self::S11Prune => "S11_prune",
        }
    }
}

/// Structured news highlight produced during a season tick.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct NewsEntry {
    /// Event category slug (`"war"`, `"breakthrough"`, `"auction"`, `"world"`, ...).
    pub category: String,
    /// Rendered text or markup supporting `[[key|shown]]` cross-links.
    pub text_markup: String,
    /// Referenced canonical entity IDs.
    pub entity_ids: Vec<String>,
}

/// Explicit tick context passed through the 32-hook season pipeline.
#[derive(Debug, Clone)]
pub struct TickCtx {
    /// Calendar year.
    pub year: i32,
    /// Season index (`0..=3`).
    pub season: u32,
    /// Absolute season counter (`year * 4 + season`).
    pub abs_season: i64,
    /// World seed (`u64`).
    pub seed: u64,
    /// Active player person ID (`None` in observer mode).
    pub player_id: Option<PersonId>,
    /// True when executing `_pass_world_only_season`.
    pub observer_only: bool,
    /// Highlights emitted during this tick.
    pub news: Vec<NewsEntry>,
}

/// Observer callback invoked after each pipeline step for replay verification and tracing.
pub trait StepObserver {
    /// Called immediately after `step` completes.
    fn on_step(&mut self, step: StepName, db: &WorldDb, rng: &GodotPcg32, ctx: &TickCtx);
}

/// Claim reservation entry preventing concurrent story/event collisions on one actor.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ActorClaim {
    /// Owning story/event/arc key.
    pub owner: String,
    /// Inclusive expiration season (`abs_season`).
    pub expires_season: i64,
}

/// Deterministic actor claim table keyed by [`PersonId`].
#[derive(Debug, Default, Clone)]
pub struct ActorClaims {
    claims: OrdMap<PersonId, ActorClaim>,
}

impl ActorClaims {
    /// Creates an empty claim table.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Removes claims that have expired strictly before `current_season` (inclusive `expires_season`,
    /// matching `events/validator.rs` and `w_npc_arcs["actor_claims"]` under `IC-W14-M1-03`).
    pub fn cleanup_stale(&mut self, current_season: i64) -> usize {
        let stale: Vec<PersonId> = self
            .claims
            .iter()
            .filter_map(|(&pid, claim)| (claim.expires_season < current_season).then_some(pid))
            .collect();
        for pid in &stale {
            self.claims.shift_remove(pid);
        }
        stale.len()
    }

    /// Unconditionally inserts or refreshes a claim hydrated from persisted `WorldDb` state
    /// (`w_npc_arcs["actor_claims"]`, active arcs, or milestones; `IC-W14-M1-03`).
    pub fn upsert_from_db(&mut self, person_id: PersonId, owner: &str, expires_season: i64) {
        self.claims.insert(
            person_id,
            ActorClaim {
                owner: owner.to_owned(),
                expires_season,
            },
        );
    }

    /// Clears all in-memory claims (used before re-hydrating from persisted `WorldDb`).
    pub fn clear(&mut self) {
        self.claims.clear();
    }

    /// Returns the number of active claims currently tracked in memory.
    #[must_use]
    pub fn len(&self) -> usize {
        self.claims.len()
    }

    /// Returns `true` when no in-memory claims are currently tracked.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.claims.is_empty()
    }

    /// Returns `true` when `person_id` holds an active claim not owned by `ignore_owner`.
    #[must_use]
    pub fn is_claimed(&self, person_id: PersonId, ignore_owner: Option<&str>) -> bool {
        match self.claims.get(&person_id) {
            Some(claim) => ignore_owner.is_none_or(|o| claim.owner != o),
            None => false,
        }
    }

    /// Returns `true` when `person_id` holds an unexpired claim (`expires_season >= abs_season`)
    /// not owned by `ignore_owner` (`IC-W15-M2-06`).
    #[must_use]
    pub fn is_claimed_at(
        &self,
        person_id: PersonId,
        ignore_owner: Option<&str>,
        abs_season: i64,
    ) -> bool {
        match self.claims.get(&person_id) {
            Some(claim) if claim.expires_season >= abs_season => {
                ignore_owner.is_none_or(|o| claim.owner != o)
            }
            _ => false,
        }
    }

    /// Returns the active claim owner for `person_id` at `abs_season`, or `None` if unclaimed
    /// or expired (`IC-W15-M2-06`).
    #[must_use]
    pub fn owner_of_at(&self, person_id: PersonId, abs_season: i64) -> Option<&str> {
        self.claims
            .get(&person_id)
            .filter(|claim| claim.expires_season >= abs_season)
            .map(|claim| claim.owner.as_str())
    }

    /// Attempts to claim `person_id` for `owner` until `expires_season`.
    pub fn try_claim(&mut self, person_id: PersonId, owner: &str, expires_season: i64) -> bool {
        if let Some(existing) = self.claims.get(&person_id)
            && existing.owner != owner
        {
            return false;
        }
        self.claims.insert(
            person_id,
            ActorClaim {
                owner: owner.to_owned(),
                expires_season,
            },
        );
        true
    }

    /// Attempts to claim `person_id` for `owner` until `expires_season`, evicting any expired
    /// existing claim (`expires_season < abs_season`) inline (`IC-W15-M2-06`).
    pub fn try_claim_at(
        &mut self,
        person_id: PersonId,
        owner: &str,
        expires_season: i64,
        abs_season: i64,
    ) -> bool {
        if let Some(existing) = self.claims.get(&person_id) {
            if existing.expires_season < abs_season {
                self.claims.shift_remove(&person_id);
            } else if existing.owner != owner {
                return false;
            }
        }
        self.claims.insert(
            person_id,
            ActorClaim {
                owner: owner.to_owned(),
                expires_season,
            },
        );
        true
    }

    /// Releases a claim on `person_id` if held by `owner` (or unconditionally when `owner` is `None`).
    pub fn release(&mut self, person_id: PersonId, owner: Option<&str>) -> bool {
        let should_remove = match self.claims.get(&person_id) {
            Some(existing) => owner.is_none_or(|o| existing.owner == o),
            None => false,
        };
        if should_remove {
            self.claims.shift_remove(&person_id);
        }
        should_remove
    }
}
