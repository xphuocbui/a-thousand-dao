//! Deterministic 64-bit simulation state hashing (ADR-0007: excludes `FrontendBlock`).
//!
//! `RC15-5A-08`: every typed world record is hashed through its full serde representation
//! ([`host_hash_records::hash_serde`]) so no mutable gameplay field can drop out of `sim_hash`.

use std::sync::atomic::Ordering;

use serde_json::Value;
use sim_core::OrdMap;
use sim_core::rng::FNV1A_64_OFFSET_BASIS;
use sim_state::Holder;

use crate::host::SimHost;

#[path = "host_hash_records.rs"]
mod host_hash_records;
use host_hash_records::hash_serde;

const FNV_PRIME: u64 = 0x0000_0100_0000_01b3;

#[inline]
fn mix_u64(h: u64, v: u64) -> u64 {
    (h ^ v).wrapping_mul(FNV_PRIME)
}

#[inline]
fn mix_f64(h: u64, v: f64) -> u64 {
    mix_u64(h, sim_core::gmath::norm_zero(v).to_bits())
}

#[inline]
fn mix_bytes(mut h: u64, bytes: &[u8]) -> u64 {
    let (chunks, rem) = bytes.as_chunks::<8>();
    for c in chunks {
        h = mix_u64(h, u64::from_le_bytes(*c));
    }
    if !rem.is_empty() {
        let mut tail = [0_u8; 8];
        tail[..rem.len()].copy_from_slice(rem);
        h = mix_u64(h, u64::from_le_bytes(tail));
    }
    h
}

#[inline]
pub(crate) fn hash_len_tag(h: u64, tag: u8, len: usize) -> u64 {
    mix_u64(mix_u64(h, u64::from(tag)), len as u64)
}

#[inline]
pub(crate) fn hash_opt_str(h: u64, s: Option<&str>) -> u64 {
    match s {
        Some(v) => mix_bytes(hash_len_tag(h, 1, v.len()), v.as_bytes()),
        None => mix_u64(h, 0),
    }
}

/// Hashes JSON values with exact distinct encoding for `i64`, `u64`, and `f64` numbers.
pub(crate) fn hash_json_value(mut h: u64, v: &Value) -> u64 {
    match v {
        Value::Null => mix_u64(h, 0x100),
        Value::Bool(b) => mix_u64(h, 0x101 + u64::from(*b)),
        Value::Number(n) => {
            if let Some(i) = n.as_i64() {
                mix_u64(mix_u64(h, 0x201), i as u64)
            } else if let Some(u) = n.as_u64() {
                mix_u64(mix_u64(h, 0x202), u)
            } else {
                mix_f64(mix_u64(h, 0x203), n.as_f64().unwrap_or(0.0))
            }
        }
        Value::String(s) => hash_opt_str(mix_u64(h, 0x300), Some(s)),
        Value::Array(a) => {
            h = hash_len_tag(h, 4, a.len());
            for el in a {
                h = hash_json_value(h, el);
            }
            h
        }
        Value::Object(m) => {
            h = hash_len_tag(h, 5, m.len());
            for (k, val) in m {
                h = hash_json_value(hash_opt_str(h, Some(k)), val);
            }
            h
        }
    }
}

/// Hashes an `OrdMap<String, Value>` skipping exact `skip` keys and `skip_prefix` keys
/// (`IC-09` `__divine_*` tokens; non-persisted `state_revision` cache key per board #420).
fn hash_ord_json_skipping(
    mut h: u64,
    map: &OrdMap<String, Value>,
    skip: &[&str],
    skip_prefix: &str,
) -> u64 {
    let keep =
        |k: &str| !skip.contains(&k) && (skip_prefix.is_empty() || !k.starts_with(skip_prefix));
    h = hash_len_tag(h, 6, map.keys().filter(|k| keep(k)).count());
    for (k, v) in map.iter() {
        if keep(k) {
            h = hash_json_value(hash_opt_str(h, Some(k)), v);
        }
    }
    h
}

fn hash_ord_json(h: u64, map: &OrdMap<String, Value>) -> u64 {
    hash_ord_json_skipping(h, map, &[], "")
}

fn hash_opt_ord_json(h: u64, map: Option<&OrdMap<String, Value>>) -> u64 {
    match map {
        Some(m) => hash_ord_json(mix_u64(h, 1), m),
        None => mix_u64(h, 0),
    }
}

impl SimHost {
    /// Marks the cached `sim_hash` dirty so the next [`Self::sim_hash`] read lazily recomputes it.
    #[inline]
    pub(crate) fn mark_sim_hash_dirty(&self) {
        self.sim_hash_dirty.store(true, Ordering::Relaxed);
    }

    /// Invalidates the host beast owner cache and marks `sim_hash` dirty (`T-147` lazy hashing).
    ///
    /// Full-table FNV-1a hashing is deferred until [`Self::sim_hash`] is observed, avoiding
    /// redundant full-DB passes inside multi-season loops while keeping bit-exact hash parity.
    pub(crate) fn recompute_sim_hash(&mut self) {
        self.beasts_cache.invalidate();
        self.mark_sim_hash_dirty();
    }

    /// Computes the exact deterministic 64-bit simulation hash directly from live host state.
    pub(crate) fn compute_sim_hash_now(&self) -> u64 {
        let mut h = FNV1A_64_OFFSET_BASIS;
        let s = &self.session;
        for b in [
            self.seed,
            self.year as u64,
            u64::from(self.season),
            self.rng.state(),
            self.rng.inc(),
            s.karma as u64,
            s.k_new_this_life as u64,
            s.recognition_used as u64,
            s.fated_continue_generation as u64,
            s.continue_generation as u64,
            s.start_realm_this_life as u64,
        ] {
            h = mix_u64(h, b);
        }
        h = mix_f64(h, s.season_time_used);
        // RC19-5A-04: exclude view-only living-player Observer Peek from `sim_hash` so toggling
        // Peek is hash-pure and Save/Load round-trip preserves `sim_hash` bit-for-bit.
        let canonical_obs = self.observer_mode
            && (s.player_id.is_empty()
                || s.playthrough_status == "observer"
                || s.playthrough_status == "ended"
                || s.playthrough_mode == "observer");
        h = mix_u64(
            h,
            u64::from(s.cheated)
                | (u64::from(s.life_over) << 1)
                | (u64::from(canonical_obs) << 2)
                | (u64::from(s.edge) << 3)
                | (u64::from(s.is_heir_life) << 4)
                | (u64::from(s.death_reloaded) << 5)
                | (u64::from(s.tribulation_enabled) << 6),
        );
        for st in [
            s.player_id.as_str(),
            s.playthrough_mode.as_str(),
            s.playthrough_status.as_str(),
            s.pending_perk_context.as_str(),
            s.epitaph.as_str(),
            self.storyteller_preset.as_str(),
            self.active_diagram_preset.as_str(),
        ] {
            h = hash_opt_str(h, Some(st));
        }
        h = hash_serde(h, &s.rating_pending);
        h = hash_serde(h, &s.rating_current);
        h = hash_len_tag(h, 7, self.storyteller_overrides.len());
        for (k, v) in &self.storyteller_overrides {
            h = hash_opt_str(hash_opt_str(h, Some(k)), Some(v));
        }
        // RC16-5A-15 (`IC-W16-M2-04`): observer watch targets & pinned replays are strictly
        // excluded from `sim_hash` so Read-Only Observer inspection never alters simulation state.
        for pv in [
            &s.pending_event,
            &s.pending_meta,
            &s.pending_mercy,
            &s.pending_way_glimpse,
            &s.pending_tribulation_reward,
        ] {
            h = hash_json_value(h, pv);
        }
        // RC15-5A-08: perk offer CONTENTS (not just the count) are gameplay state.
        h = hash_len_tag(h, 20, s.pending_perk_offer.len());
        for po in &s.pending_perk_offer {
            h = hash_json_value(h, po);
        }
        h = hash_len_tag(h, 9, s.past_ties.len());
        for pt in &s.past_ties {
            h = hash_json_value(h, pt);
        }
        // IC-09 (`RC5A-P0-12`): Exclude process-local `__divine_*` checkpoint tokens from sim_hash.
        h = hash_ord_json_skipping(h, &s.heir_baselines, &[], "__divine_");
        h = hash_ord_json(h, &s.knowledge);
        h = hash_ord_json(h, &s.co_duyen_used);
        h = hash_ord_json(h, &s.last_death);
        h = hash_len_tag(h, 10, s.retreat_wake_prefs.len());
        for (k, &v) in s.retreat_wake_prefs.iter() {
            h = mix_u64(hash_opt_str(h, Some(k)), u64::from(v));
        }
        h = self.hash_world_blocks(h);
        h = self.hash_ledger(h);
        h = self.hash_world_tables(h);
        // ADR-0007 invariant: `self.frontend` and `self.session.frontend` are NEVER mixed in.
        h
    }

    /// World singleton blocks + per-world extras.
    fn hash_world_blocks(&self, mut h: u64) -> u64 {
        let w = &self.db.world;
        h = hash_opt_ord_json(h, w.w_clock.as_ref());
        // RC-W5AR6-03: exclude UI news read cursor from `sim_hash` (ADR-0007).
        h = match w.w_meta.as_ref() {
            Some(m) => hash_ord_json_skipping(mix_u64(h, 1), m, &["last_seen_news_id"], ""),
            None => mix_u64(h, 0),
        };
        for blk in [
            w.w_wars.as_ref(),
            w.w_npc_arcs.as_ref(),
            w.w_tie_queue.as_ref(),
            w.w_tie_rows.as_ref(),
            w.w_cast_life.as_ref(),
            w.w_abode_npcs.as_ref(),
        ] {
            h = hash_opt_ord_json(h, blk);
        }
        // Board #420 & RC16-5A-15/35 (`IC-W16-M2-04`): exclude cache & observer-only keys so
        // Read-Only Observer watches, stars, milestones, replays, and archives are hash-pure.
        const OBSERVER_EXCLUDED_KEYS: &[&str] = &[
            "id",
            "state_revision",
            "watched_targets",
            "watchlist_npcs",
            "watchlist_sects",
            "watchlist_arcs",
            "watchlist_stars",
            "pinned_replays",
            "replay_descriptors",
            "pinned_replay_descriptors",
            "archived_events",
            "memorials",
            "milestones",
            "milestone_records",
            "observer_milestones",
            "run_until",
            "watchlist_refill_notices",
            "dismissed_refills",
            "last_post_death_seed",
            "auto_refill_disabled",
            "last_auto_pause_season",
            "last_auto_pause_entity_id",
            "last_auto_pause_arc_id",
            "last_run_speed",
            "auto_pause_active",
            "last_seen_news_id",
        ];
        let kept_obs_count = w.w_observer_state.as_ref().map_or(0, |m| {
            m.keys()
                .filter(|k| !OBSERVER_EXCLUDED_KEYS.contains(&k.as_str()))
                .count()
        });
        h = match w.w_observer_state.as_ref() {
            Some(m) if kept_obs_count > 0 => {
                hash_ord_json_skipping(mix_u64(h, 1), m, OBSERVER_EXCLUDED_KEYS, "")
            }
            _ => mix_u64(h, 0),
        };
        for blk in [
            w.w_storyteller_rules.as_ref(),
            w.w_talent.as_ref(),
            w.w_world_ledgers.as_ref(),
            w.w_scripted_events.as_ref(),
        ] {
            h = hash_opt_ord_json(h, blk);
        }
        h = hash_len_tag(h, 38, w.extras.len());
        for (wk, wv) in w.extras.iter() {
            h = hash_ord_json(hash_opt_str(h, Some(wk)), wv);
        }
        h
    }

    /// Ledger balances, pools, stashes, stipends, and per-holder purses.
    fn hash_ledger(&self, mut h: u64) -> u64 {
        let lg = &self.db.ledger;
        let total_m = lg.total_m_iter(
            self.db.people.iter().map(|(id, _)| id),
            self.db.sects.iter().map(|(id, _)| id),
        );
        h = mix_f64(h, lg.balance(&Holder::Player));
        h = mix_f64(h, lg.season_start_m());
        h = mix_f64(h, lg.player_net());
        h = mix_f64(h, total_m);
        h = mix_f64(h, lg.ledger_gap_from_total_m(total_m));
        for pk in lg.pool_keys() {
            h = mix_f64(hash_opt_str(h, Some(&pk.0)), lg.balance(&Holder::Pool(pk)));
        }
        for sk in lg.stash_keys() {
            h = mix_f64(hash_opt_str(h, Some(&sk.0)), lg.balance(&Holder::Stash(sk)));
        }
        for (k, &v) in lg.stipends_by_sect().iter() {
            h = mix_f64(hash_opt_str(h, Some(k)), v);
        }
        for (pid, _) in self.db.people.iter() {
            h = mix_f64(hash_serde(h, &pid), lg.person_balance(pid));
        }
        for (sid, _) in self.db.sects.iter() {
            h = mix_f64(hash_serde(h, &sid), lg.sect_treasury(sid));
        }
        h
    }

    /// Every typed world table hashed through its full serde record (`RC15-5A-08`).
    fn hash_world_tables(&self, mut h: u64) -> u64 {
        let db = &self.db;
        macro_rules! table {
            ($tag:expr, $tbl:expr) => {{
                h = hash_len_tag(h, $tag, $tbl.len());
                for (k, rec) in $tbl.iter() {
                    h = hash_serde(hash_serde(h, &k), rec);
                }
            }};
        }
        table!(50, db.people);
        table!(51, db.items);
        table!(52, db.places);
        table!(53, db.provinces);
        table!(54, db.regions);
        table!(55, db.sects);
        table!(56, db.ties);
        table!(57, db.events);
        table!(58, db.quests);
        table!(59, db.quest_meta);
        table!(60, db.great_projects);
        table!(61, db.auctions);
        table!(62, db.standing);
        table!(63, db.ratings);
        table!(64, db.markets);
        table!(65, db.quest_boards);
        table!(66, db.event_store.flags);
        table!(67, db.event_store.stories);
        table!(68, db.event_store.followups);
        table!(69, db.event_store.meta);
        h
    }
}
