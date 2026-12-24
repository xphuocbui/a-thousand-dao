//! Four-season staggered `S11_prune` world garbage collection (Lane 3A-1).
//!
//! Staggered strictly by `season % 4` matching `world_ticker.gd:1699-1775`:
//! - Spring (`0`): dead-stranger stubbing (`compacted = true`), event pruning, watch-retained snapshot.
//! - Summer (`1`): dead/unowned mundane item GC & `prune_expired_event_state`.
//! - Autumn (`2`): living-NPC item clutter 4-bucket shard (`posmod(year, 4)`).
//! - Winter (`3`): dead-cast compaction (**defers non-cast strangers to Spring!**) & old auction pruning.

pub mod dead_strangers;
pub mod events_auctions;
pub mod items_clutter;

use sim_core::{OrdMap, PersonId, gmath};
use sim_state::WorldDb;

pub use dead_strangers::{
    DEAD_CAST_RETAIN_YEARS, S11_SHARD_BUCKETS, S11_SHARD_MIN_SIZE, compact_dead_cast_records,
    compact_dead_strangers, pid_shard_bucket,
};
pub use events_auctions::{
    prune_expired_event_state, prune_old_auctions, prune_old_events, record_s11_watch_retained,
};
pub use items_clutter::{
    LIVING_CAST_UNEQUIPPED_CAP, LIVING_NPC_UNEQUIPPED_CAP, compact_living_npc_item_clutter,
    gc_mundane_dead_and_unowned_items,
};

/// Tuning parameters for `S11_prune`.
#[derive(Debug, Clone, Copy)]
pub struct PruneConfig {
    pub retain_full_years: i64,
    pub news_keep_years: i64,
    pub npc_agency_keep_years: i64,
    pub lost_decay_years: i64,
    pub settled_auction_retention_seasons: i64,
}

impl Default for PruneConfig {
    fn default() -> Self {
        Self {
            retain_full_years: 10,
            news_keep_years: 50,
            npc_agency_keep_years: 10,
            lost_decay_years: 30,
            settled_auction_retention_seasons: 8,
        }
    }
}

/// Counts emitted by one seasonal `S11_prune` pass.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct PruneReport {
    pub season_bucket: u32,
    pub compacted_strangers: usize,
    pub compacted_cast: usize,
    pub pruned_events: usize,
    pub pruned_event_state: usize,
    pub gc_items: usize,
    pub clutter_removed: usize,
    pub pruned_auctions: usize,
    pub watch_retained_recorded: bool,
}

/// Executes the staggered `S11_prune` pass for `season % 4`.
pub fn s11_prune(
    db: &mut WorldDb,
    year: i32,
    season: u32,
    abs_season: i64,
    player_id: Option<PersonId>,
    cfg: &PruneConfig,
) -> PruneReport {
    let bucket = season % 4;
    let mut report = PruneReport {
        season_bucket: bucket,
        ..PruneReport::default()
    };
    let mut protected: OrdMap<PersonId, ()> = OrdMap::new();
    if bucket == 0 {
        // Protect active auction consignors and Claim Box owners from dead-stranger compaction.
        for (_, auc) in db.auctions.iter() {
            if auc.status != "announced" && auc.status != "open" {
                continue;
            }
            for lot in &auc.lots {
                if lot
                    .get("status")
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or("pending")
                    == "pending"
                    && let Some(pid) = lot
                        .get("consignor_id")
                        .and_then(serde_json::Value::as_str)
                        .and_then(|s| s.parse::<PersonId>().ok())
                {
                    protected.insert(pid, ());
                }
            }
        }
        for (_, it) in db.items.iter() {
            if let Some(rest) = it
                .owner_id
                .as_deref()
                .and_then(|o| o.strip_prefix(crate::auctions::CLAIM_OWNER_PREFIX))
                && let Some(colon) = rest.rfind(':')
                && let Ok(pid) = rest[colon + 1..].parse::<PersonId>()
            {
                protected.insert(pid, ());
            }
        }
    }

    match bucket {
        0 => {
            // Spring (0): dead-stranger stubbing, event pruning, watch-retained snapshot.
            report.compacted_strangers =
                compact_dead_strangers(db, year, player_id, cfg.retain_full_years, &protected);
            report.pruned_events = prune_old_events(
                db,
                year,
                player_id,
                cfg.news_keep_years,
                cfg.npc_agency_keep_years,
            );
            record_s11_watch_retained(
                db,
                year,
                player_id,
                cfg.news_keep_years,
                cfg.npc_agency_keep_years,
                cfg.retain_full_years,
            );
            report.watch_retained_recorded = true;
        }
        1 => {
            // Summer (1): dead/unowned mundane item GC & expired event-state cleanup.
            report.gc_items = gc_mundane_dead_and_unowned_items(db, year, cfg.lost_decay_years);
            report.pruned_event_state = prune_expired_event_state(db, abs_season, player_id);
        }
        2 => {
            // Autumn (2): living-NPC item clutter 4-bucket shard (`posmod(year, 4)`).
            let clutter_shard = gmath::posmod(i64::from(year), S11_SHARD_BUCKETS as i64) as usize;
            report.clutter_removed = compact_living_npc_item_clutter(
                db,
                player_id,
                LIVING_NPC_UNEQUIPPED_CAP,
                LIVING_CAST_UNEQUIPPED_CAP,
                Some(clutter_shard),
                S11_SHARD_BUCKETS,
            );
        }
        _ => {
            // Winter (3): dead-cast compaction (defers unblocked non-cast strangers to Spring!) & old auction pruning.
            let use_cast_shard = db
                .people
                .iter()
                .filter(|(_, p)| {
                    !p.alive && p.compacted != Some(true) && p.cast_compacted != Some(true)
                })
                .nth(S11_SHARD_MIN_SIZE - 1)
                .is_some();
            let cast_shard = if use_cast_shard {
                Some(gmath::posmod(i64::from(year), S11_SHARD_BUCKETS as i64) as usize)
            } else {
                None
            };
            let retain_cast = cfg.retain_full_years.max(DEAD_CAST_RETAIN_YEARS);
            report.compacted_cast = compact_dead_cast_records(
                db,
                year,
                player_id,
                retain_cast,
                cast_shard,
                if cast_shard.is_some() {
                    S11_SHARD_BUCKETS
                } else {
                    1
                },
            );
            report.pruned_auctions =
                prune_old_auctions(db, abs_season, cfg.settled_auction_retention_seasons);
        }
    }

    report
}
