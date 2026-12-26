//! Single-pass market-tax ownership shares (`v_own_shares_all`) extracted from
//! `world_money_late.rs` to keep modules comfortably under the 780-LOC budget.

use serde_json::Value;
use sim_core::SectId;
use sim_state::WorldDb;

use super::super::world_money::MoneyRegionIdx;

/// Computes regional market-tax ownership shares across ALL markets in a single O(P) pass.
/// Wild/unheld sites credit `fallback_sid` (the market host sect, `world_money_fast.gd:1182-1190`).
pub(super) fn v_own_shares_all(
    db: &WorldDb,
    market_sects: &[(String, String, Vec<String>)],
    money_idx: &MoneyRegionIdx<'_>,
) -> Vec<Vec<(SectId, f64)>> {
    let mp_cfg = crate::provinces::map_production::map_production_config();
    let n_ms = market_sects.len();
    let fallback_sids: Vec<Option<SectId>> = market_sects
        .iter()
        .map(|(_, msid, _)| msid.parse::<SectId>().ok())
        .collect();
    let mut totals: Vec<Vec<(SectId, f64)>> = vec![Vec::new(); n_ms];
    let mut grands: Vec<f64> = vec![0.0; n_ms];
    let mut fb_totals: Vec<Vec<(SectId, f64)>> = vec![Vec::new(); n_ms];
    let mut fb_grands: Vec<f64> = vec![0.0; n_ms];
    let add_w = |list: &mut Vec<(SectId, f64)>, sid: SectId, delta: f64| {
        if let Some((_, prev)) = list.iter_mut().find(|(s, _)| *s == sid) {
            *prev += delta;
        } else {
            list.push((sid, delta));
        }
    };
    for (pl_id, pl) in db.places.iter() {
        let r_idx = money_idx
            .place_to_reg_idx
            .get(pl_id.as_u32() as usize)
            .copied()
            .unwrap_or(u16::MAX);
        if r_idx == u16::MAX {
            continue;
        }
        let ms_idx = money_idx.reg_idx_to_ms_idx[r_idx as usize];
        if ms_idx == u16::MAX {
            continue;
        }
        let ms_u = ms_idx as usize;
        let active_holder = pl
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .and_then(|hs| hs.parse::<SectId>().ok())
            .filter(|&sid| {
                db.sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref() == Some("active"))
            });
        if let Some(hsid) = active_holder {
            add_w(&mut fb_totals[ms_u], hsid, 1.0);
            fb_grands[ms_u] += 1.0;
        }
        let Some(owner_sid) = active_holder.or(fallback_sids[ms_u]) else {
            continue;
        };
        let site_v = pl
            .site
            .as_ref()
            .and_then(Value::as_object)
            .map_or(0.0, |s| {
                let out = s.get("last_output").and_then(Value::as_f64).unwrap_or(0.0);
                let res = s
                    .get("resource")
                    .or_else(|| s.get("kind"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let uv = mp_cfg.unit_value.get(res).copied().unwrap_or(1.0);
                (out * uv).max(0.0)
            });
        let herb_v = pl
            .herb_site
            .as_ref()
            .map_or(0.0, |hs_rec| hs_rec.last_output.max(0.0));
        let w = site_v + herb_v;
        if w > 0.0 {
            add_w(&mut totals[ms_u], owner_sid, w);
            grands[ms_u] += w;
        }
    }
    let mut out = Vec::with_capacity(n_ms);
    for ms_u in 0..n_ms {
        let g = grands[ms_u];
        if g > 0.0 {
            out.push(totals[ms_u].iter().map(|&(sid, v)| (sid, v / g)).collect());
        } else if let Some(fb) = fallback_sids[ms_u] {
            out.push(vec![(fb, 1.0)]);
        } else if fb_grands[ms_u] > 0.0 {
            let fg = fb_grands[ms_u];
            out.push(
                fb_totals[ms_u]
                    .iter()
                    .map(|&(sid, v)| (sid, v / fg))
                    .collect(),
            );
        } else {
            out.push(Vec::new());
        }
    }
    out
}
