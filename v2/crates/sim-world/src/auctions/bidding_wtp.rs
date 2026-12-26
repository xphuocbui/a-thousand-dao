//! NPC auction willingness-to-pay (`compute_wtp`) and finalist selection.
//!
//! Extracted from `auctions/bidding.rs` (`Wave 13` LOC split + `RC6-03-P0-02` + `RC3A-P1-06`,
//! routing through shared Formula F7 `economy::compute_npc_wtp`).

use serde_json::Value;
use sim_core::{ItemId, OrdMap, PersonId, SectId, gmath};
use sim_state::{Holder, WorldDb};

use crate::economy::{compute_npc_wtp, economy_config, is_permanent_max_uses_pill};

use super::bidding::Finalist;

/// Selects up to `K_bidders` deterministic finalists from `sorted_pool`, enforcing:
/// - Shared Formula F7 `compute_npc_wtp` (`(1 + eval_half) * g / (g + eval_half)`, typed
///   `npc_traits` collector/refiner & living `su_do` disciple bonus, Phù Bảo `charges >= 1`
///   and `pb_th - 2 <= realm <= pb_th`, `RC3A-P1-06`)
/// - `provenance_resale_cap` (`0.55`) on `shelf_origin` or `market_bought` `cong_phap`
/// - `max_uses_upgrade_cap` (`0.79`) on consigned permanent `max_uses` pills
/// - `g_eval > 0 && fit_raw >= 0` gating on `sect_support`
/// - `sect.status == "active" && sect.state != "strained"|"collapsing"` gating on `sect_support`
/// - house-lot anti-self-subsidy (`!(consignor_id.is_none() && market_sect_id.is_empty() && sect_id == holder_sect_id)`)
/// - `wtp_eff >= reserve` pre-filter before returning finalists.
pub(crate) fn select_lot_finalists_from_pool(
    db: &WorldDb,
    lot: &Value,
    sorted_pool: &[(PersonId, i64)],
    sect_budgets_rem: &OrdMap<String, i64>,
    auc_market_sect_id: &str,
    auc_holder_sect_id: &str,
) -> Vec<Finalist> {
    let cfg = economy_config();
    let app = &cfg.appraisal;
    let k_max = cfg.auction.k_bidders.max(1);
    let consignor_id = lot
        .get("consignor_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<PersonId>().ok());
    let consignor_sect_id = lot
        .get("consignor_sect_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let v_app = lot
        .get("v_appraised")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let reserve = lot
        .get("reserve")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let item_opt = lot
        .get("item_id")
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<ItemId>().ok())
        .and_then(|iid| db.items.get(iid));

    let kind = item_opt.and_then(|it| it.kind.as_deref()).unwrap_or("");
    let is_prov_clamped = item_opt.is_some_and(|it| {
        it.extras
            .get("shelf_origin")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || (kind == "cong_phap" && it.market_bought == Some(true))
    });
    let is_max_uses = item_opt.is_some_and(is_permanent_max_uses_pill);
    let prov_cap = app.provenance_resale_cap;
    let is_house_lot = consignor_id.is_none();
    let upgrade_cap = if is_max_uses && !is_house_lot {
        app.max_uses_upgrade_cap
    } else {
        app.auction_bid_cap
    };
    let max_cap_mult = if is_prov_clamped {
        prov_cap
    } else {
        upgrade_cap
    };
    let max_possible_v_npc = gmath::floori((v_app as f64) * max_cap_mult).max(1);
    if max_possible_v_npc < reserve {
        return Vec::new();
    }

    let fodder_base = app.fodder_mult_base;
    let eval_half = app.eval_half.max(1e-6);

    let mut finalists = Vec::new();
    for &(pid, cash_max) in sorted_pool {
        if Some(pid) == consignor_id {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive {
            continue;
        }

        let (is_upgrade, v_npc) = if let Some(it) = item_opt {
            let wtp = compute_npc_wtp(db, p, it, 0, true, is_house_lot, Some(v_app));
            (wtp.is_upgrade, wtp.v_npc)
        } else {
            let is_up = !is_prov_clamped;
            let mult = if is_up {
                let u = ((1.0 + eval_half) * 0.35 / (0.35 + eval_half)).clamp(0.0, 1.0);
                (fodder_base + (upgrade_cap - fodder_base).max(0.0) * u).min(upgrade_cap)
            } else {
                prov_cap
            };
            (is_up, gmath::floori((v_app as f64) * mult).max(1))
        };
        if v_npc < reserve {
            continue;
        }

        let sect_id = p.sect_id.as_deref().unwrap_or("");
        let is_elder = matches!(p.sect_rank.as_deref(), Some("truong_lao" | "tong_chu"));
        let house_self_subsidy = is_house_lot
            && !sect_id.is_empty()
            && (sect_id == auc_holder_sect_id
                || (!auc_market_sect_id.is_empty() && sect_id == auc_market_sect_id));
        let sect_support = if !is_upgrade
            || !is_elder
            || sect_id.is_empty()
            || sect_id == consignor_sect_id
            || house_self_subsidy
        {
            0
        } else {
            let rem = sect_budgets_rem
                .get(&sect_id.to_owned())
                .copied()
                .unwrap_or(0);
            let live = sect_id.parse::<SectId>().ok().map_or(0, |sid| {
                let sect_ok = db.sects.get(sid).is_some_and(|s| {
                    s.status.as_deref() == Some("active")
                        && !matches!(s.state.as_deref(), Some("strained" | "collapsing"))
                });
                if sect_ok {
                    gmath::floori(db.ledger.balance(&Holder::Sect(sid)).max(0.0))
                } else {
                    0
                }
            });
            let s_est = rem.min(live).max(0);
            s_est.min((v_npc - cash_max).max(0))
        };

        let wtp_eff = v_npc.min(cash_max.saturating_add(sect_support));
        if wtp_eff >= reserve {
            finalists.push(Finalist {
                npc_id: pid.to_string(),
                sect_id: if sect_support > 0 {
                    sect_id.to_owned()
                } else {
                    String::new()
                },
                cash_max,
                wtp_eff,
                passed: false,
            });
        }
    }

    finalists.sort_by(|a, b| {
        b.wtp_eff
            .cmp(&a.wtp_eff)
            .then_with(|| a.npc_id.cmp(&b.npc_id))
    });
    finalists.truncate(k_max);
    finalists
}
