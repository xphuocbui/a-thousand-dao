//! Conserved NPC spirit-beast and insect-colony seasonal feed upkeep helpers (`RC3B-P2-07`).
//!
//! Mirrors `src/gameplay/creatures/beast_keeper.gd:1794-1906`: NPC beast and non-dormant
//! colony feed burns strictly via `MoneyCause::CraftFuel` from purse surplus above
//! `economy::reserve_by_realm`.

use sim_core::{PersonId, gmath};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};

/// Cached seasonal feed tables resolved from `creatures_linh_thu` and `creatures_linh_trung`.
pub(super) struct NpcBeastFeedTables {
    pub beast_feed_by_realm: [f64; 5],
    pub beast_cross_mult: f64,
    pub colony_feed_per_ref: [f64; 5],
    pub colony_n_ref: [f64; 5],
    pub colony_cross_mult: f64,
    pub colony_maintain_frac: f64,
}

impl NpcBeastFeedTables {
    pub(super) fn from_game_data(gd: &GameData) -> Self {
        Self {
            beast_feed_by_realm: parse_f64_table(
                gd.creatures_linh_thu.config.get("feed_lt_by_season"),
                &[2.0, 10.0, 75.0, 500.0, 3750.0],
            ),
            beast_cross_mult: gd
                .creatures_linh_thu
                .config
                .get("cross_realm_feed_mult")
                .and_then(DataVal::as_f64)
                .unwrap_or(2.0)
                .max(1.0),
            colony_feed_per_ref: parse_f64_table(
                gd.creatures_linh_trung.config.get("feed_per_ref"),
                &[3.0, 15.0, 110.0, 750.0, 5500.0],
            ),
            colony_n_ref: parse_f64_table(
                gd.creatures_linh_trung.config.get("n_ref"),
                &[50.0, 120.0, 300.0, 750.0, 1800.0],
            ),
            colony_cross_mult: gd
                .creatures_linh_trung
                .config
                .get("cross_realm_feed_mult")
                .and_then(DataVal::as_f64)
                .unwrap_or(2.0)
                .max(1.0),
            colony_maintain_frac: gd
                .creatures_linh_trung
                .config
                .get("maintain_feed_frac")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.35)
                .clamp(0.0, 1.0),
        }
    }

    pub(super) fn beast_feed_cost(&self, beast_realm: i64, owner_realm: i64) -> f64 {
        let r_b = beast_realm.clamp(0, 4) as usize;
        let mult = if beast_realm > owner_realm {
            self.beast_cross_mult
        } else {
            1.0
        };
        (self.beast_feed_by_realm[r_b] * mult).max(0.0)
    }

    pub(super) fn colony_feed_cost(
        &self,
        colony_realm: i64,
        owner_realm: i64,
        population: u32,
        mode: &str,
    ) -> f64 {
        if population == 0 {
            return 0.0;
        }
        let tier_idx = colony_realm.clamp(0, 4) as usize;
        let cross = if colony_realm > owner_realm {
            self.colony_cross_mult
        } else {
            1.0
        };
        let raw_feed = self.colony_feed_per_ref[tier_idx]
            * (f64::from(population) / self.colony_n_ref[tier_idx].max(1.0))
            * cross;
        if raw_feed <= 0.0 {
            return 0.0;
        }
        // Exact two-step oracle ceiling (`beast_keeper.gd:1794-1906`, `RC15-3B-P1-02`).
        let full = gmath::ceili(raw_feed - 1e-9).max(1) as f64;
        if mode == "maintain" {
            gmath::ceili(full * self.colony_maintain_frac - 1e-9).max(1) as f64
        } else {
            full
        }
    }
}

fn parse_f64_table(val: Option<&DataVal>, defaults: &[f64; 5]) -> [f64; 5] {
    let mut out = *defaults;
    if let Some(DataVal::List(list)) = val {
        for (i, slot) in out.iter_mut().enumerate() {
            if let Some(v) = list.get(i).and_then(DataVal::as_f64) {
                *slot = v;
            }
        }
    }
    out
}

/// Burns NPC beast/colony seasonal feed via `MoneyCause::CraftFuel`, strictly preserving
/// `economy::reserve_by_realm[owner_realm]`, and returns the actual amount burned.
pub(super) fn burn_npc_feed_above_reserve(
    db: &mut WorldDb,
    owner_id: PersonId,
    owner_realm: i64,
    reserves: &[f64],
    cost: f64,
) -> f64 {
    if cost <= 0.0 {
        return 0.0;
    }
    let idx = (owner_realm.max(0) as usize).min(reserves.len().saturating_sub(1));
    let reserve = reserves.get(idx).copied().unwrap_or(0.0);
    let bal = db.ledger.person_balance(owner_id);
    let avail = gmath::floori((bal - reserve).max(0.0)).max(0) as f64;
    let paid = cost.min(avail);
    if paid > 0.0 {
        db.ledger
            .burn(&Holder::Npc(owner_id), paid, &MoneyCause::CraftFuel)
            .unwrap_or(0.0)
    } else {
        0.0
    }
}
