//! Lossless persistence bridge between [`RatingBgService`] pending batches and
//! [`sim_state::RatingBatchState`] (`IC-W14-M1-03`, zero TTD2 schema bump).

use sim_combat::ranking::{PanelJobOut, PanelProbeOut};
use sim_core::OrdMap;
use sim_state::{RatingBatchState, RatingPanelRecord, RatingPanelResult};

use super::season_batch::{SeasonBatchResult, hash_batch_result};

/// Exports pending `T-1` batch state into [`RatingBatchState`] for `.ttd2` save serialization.
pub(super) fn export_batch_state(
    pending_season: Option<i64>,
    pending_result: Option<&SeasonBatchResult>,
) -> RatingBatchState {
    let Some(res) = pending_result else {
        return RatingBatchState::default();
    };
    let season = pending_season.unwrap_or(res.season);
    let mut panels = Vec::with_capacity(res.panel_outputs.len());
    let mut panel_fights = 0_i64;
    for (idx, po) in res.panel_outputs.iter().enumerate() {
        let mut counts = OrdMap::new();
        for &(k, cnt) in &po.counts {
            counts.insert(k.to_string(), i64::from(cnt));
        }
        panel_fights = panel_fights.saturating_add(i64::from(po.fights.max(0)));
        let probes = po
            .probes
            .iter()
            .map(|pr| (i64::from(pr.k), i64::from(pr.fights), pr.score))
            .collect();
        panels.push(RatingPanelRecord {
            id: res.panel_ids.get(idx).cloned().unwrap_or_default(),
            realm: res.panel_realms.get(idx).copied().unwrap_or(0),
            coarse: res.panel_coarse.get(idx).copied().unwrap_or(false),
            warm: false,
            start_k: 0,
            sig: res.panel_sigs.get(idx).cloned().unwrap_or_default(),
            panels_before: res.panel_panels_before.get(idx).copied().unwrap_or(-1),
            counts,
            result: RatingPanelResult {
                base: po.completed.then_some(po.base),
                probes,
                fights: Some(i64::from(po.fights)),
            },
            max_fights: res.panel_max_fights.get(idx).copied().unwrap_or(0) as i64,
        });
    }
    let pairs: Vec<(String, String, i64, String, f64, String)> = res
        .pair_ids
        .iter()
        .zip(res.pair_scores.iter())
        .map(|((lo, hi), &sc)| {
            (
                lo.clone(),
                hi.clone(),
                0_i64,
                String::new(),
                sc,
                String::new(),
            )
        })
        .collect();
    let pair_fights = pairs.len() as i64;
    RatingBatchState {
        season,
        panel_fights,
        pair_fights,
        panels,
        pairs,
        ..RatingBatchState::default()
    }
}

/// Restores a pending `T-1` [`SeasonBatchResult`] from persisted [`RatingBatchState`],
/// preserving valid empty batches when `batch.season > 0` (`IC-W15-M2-04`) and falling back to
/// legacy `start_k` when `max_fights == 0` (`IC-W15-M2-02`).
pub(super) fn restore_batch_state(batch: &RatingBatchState) -> Option<(i64, SeasonBatchResult)> {
    if batch.season <= 0 && batch.panels.is_empty() && batch.pairs.is_empty() {
        return None;
    }
    let mut panel_ids = Vec::with_capacity(batch.panels.len());
    let mut panel_coarse = Vec::with_capacity(batch.panels.len());
    let mut panel_realms = Vec::with_capacity(batch.panels.len());
    let mut panel_sigs = Vec::with_capacity(batch.panels.len());
    let mut panel_panels_before = Vec::with_capacity(batch.panels.len());
    let mut panel_max_fights = Vec::with_capacity(batch.panels.len());
    let mut panel_outputs = Vec::with_capacity(batch.panels.len());
    for rec in &batch.panels {
        let mut counts: Vec<(i32, i32)> = rec
            .counts
            .iter()
            .filter_map(|(k, &v)| Some((k.parse::<i32>().ok()?, v as i32)))
            .collect();
        counts.sort_by_key(|&(k, _)| k);
        let probes: Vec<PanelProbeOut> = rec
            .result
            .probes
            .iter()
            .map(|&(k, f, sc)| PanelProbeOut {
                k: k as i32,
                fights: f as i32,
                score: sc,
            })
            .collect();
        panel_ids.push(rec.id.clone());
        panel_coarse.push(rec.coarse);
        panel_realms.push(rec.realm);
        panel_sigs.push(rec.sig.clone());
        panel_panels_before.push(rec.panels_before);
        let eff_max_fights = if rec.max_fights > 0 {
            rec.max_fights
        } else {
            rec.start_k
        };
        panel_max_fights.push(eff_max_fights.max(0) as usize);
        panel_outputs.push(PanelJobOut {
            completed: rec.result.base.is_some(),
            base: rec.result.base.unwrap_or(0.0),
            fights: rec.result.fights.unwrap_or(0) as i32,
            probes,
            counts,
        });
    }
    let mut pair_ids = Vec::with_capacity(batch.pairs.len());
    let mut pair_scores = Vec::with_capacity(batch.pairs.len());
    let mut pair_score_fold = 0.0_f64;
    for (lo, hi, _, _, sc, _) in &batch.pairs {
        pair_ids.push((lo.clone(), hi.clone()));
        pair_scores.push(*sc);
        pair_score_fold += *sc;
    }
    let mut out = SeasonBatchResult {
        season: batch.season,
        pair_scores,
        pair_ids,
        pair_score_fold,
        panel_outputs,
        panel_ids,
        panel_coarse,
        panel_realms,
        panel_sigs,
        panel_panels_before,
        panel_max_fights,
        digest_hex: String::new(),
    };
    out.digest_hex = hash_batch_result(&out);
    Some((batch.season, out))
}
