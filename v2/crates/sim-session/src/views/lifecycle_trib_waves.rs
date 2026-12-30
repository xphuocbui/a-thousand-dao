//! Parses persisted `last_tribulation_result["result_waves"]` into typed
//! [`TribulationWaveResultDto`] rows (`T-024`) split from `lifecycle_extra.rs` (`<= 780` LOC).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_lifecycle::TribulationWaveResultDto;
use sim_combat::tribulation_rules::{TribulationStepConfig, step_by_id, step_for_realm};
use sim_data::{GameData, PersonRecord};
use sim_state::SessionState;

use super::super::json_str;

/// Resolved step, realm, and persisted result context for [`super::build_tribulation_detail_for_host`]
/// (`RC-W4R5-01`). Ensures post-survival `pending_tribulation_reward` binds the completed step
/// rather than the newly entered next realm.
pub(super) struct ResolvedTribStepContext<'a> {
    pub(super) step_opt: Option<TribulationStepConfig>,
    pub(super) effective_from_realm: i64,
    pub(super) target_realm: i64,
    pub(super) is_peak_realm: bool,
    pub(super) pending: bool,
    pub(super) last_result: Option<&'a Value>,
    pub(super) resolved_trib: bool,
}

#[must_use]
pub(super) fn resolve_trib_step_context<'a>(
    session: &SessionState,
    person: Option<&'a PersonRecord>,
    gd: Option<&GameData>,
) -> ResolvedTribStepContext<'a> {
    let max_realm = gd.map_or(4, |d| d.realms.len().saturating_sub(1) as i64);
    let cur_realm = person.map_or(0, |p| p.realm_index);
    let cur_step_opt = gd.and_then(|d| {
        step_for_realm(d, cur_realm).or_else(|| {
            (cur_realm >= max_realm)
                .then(|| step_by_id(d, "hoa_than_to_ascension"))
                .flatten()
        })
    });
    let pending =
        !sim_story::events::pulse::is_empty_pending_event(&session.pending_tribulation_reward);
    let pending_step_id = pending
        .then(|| json_str(Some(&session.pending_tribulation_reward), "step_id"))
        .flatten();

    let raw_last_result = person
        .and_then(|p| p.extras.get("last_tribulation_result"))
        .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()));
    let last_result = raw_last_result.filter(|r| {
        let r_step = r
            .get("step_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        if pending
            && let (Some(ps), Some(rs)) = (pending_step_id.as_deref(), r_step)
            && ps == rs
        {
            return true;
        }
        if let Some(from_r) = r
            .get("from_realm")
            .or_else(|| r.get("realm_index"))
            .and_then(Value::as_i64)
            && from_r != cur_realm
        {
            return false;
        }
        match (cur_step_opt.as_ref(), r_step) {
            (Some(step), Some(sid)) => sid == step.id,
            (None, Some(_)) => false,
            (None, None) => pending,
            (Some(_), None) => true,
        }
    });

    let completed_step = if pending {
        let sid = pending_step_id.as_deref().or_else(|| {
            last_result
                .and_then(|r| r.get("step_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        });
        gd.and_then(|d| sid.and_then(|id| step_by_id(d, id)))
    } else {
        None
    };

    let (step_opt, effective_from_realm, target_realm, is_peak_realm) =
        if let Some(done_step) = completed_step {
            let peak = done_step.is_ascension || done_step.id == "hoa_than_to_ascension";
            let from_r = done_step.from_realm_index;
            let to_r = if peak {
                max_realm
            } else {
                done_step.to_realm_index.clamp(1, max_realm)
            };
            (Some(done_step), from_r, to_r, peak)
        } else {
            let peak = cur_realm >= max_realm;
            let to_r = if peak {
                max_realm
            } else {
                (cur_realm + 1).clamp(1, max_realm)
            };
            (cur_step_opt, cur_realm, to_r, peak)
        };
    let resolved_trib = pending || last_result.is_some();
    ResolvedTribStepContext {
        step_opt,
        effective_from_realm,
        target_realm,
        is_peak_realm,
        pending,
        last_result,
        resolved_trib,
    }
}

/// Applies persisted sanctuary outcomes on resolved tribulations so post-Ascension purse drain
/// or post-survival realm advances never fabricate misleading sanctuary bonuses (`RC-W4R5-01`).
pub(super) fn apply_resolved_trib_sanctuary_overrides(
    trib_ex: &mut super::lifecycle_extra::TribulationExtras,
    resolved_trib: bool,
    is_peak_realm: bool,
    last_result: Option<&Value>,
) {
    if !resolved_trib {
        return;
    }
    if !is_peak_realm {
        trib_ex.sanctuary_prep_mult = 1.0;
        trib_ex.sanctuary_fee_lt = 0.0;
        trib_ex.sanctuary_affordable = false;
        trib_ex.bonus_rest_pulses = 0;
        trib_ex.rest_pulses = trib_ex.base_rest_pulses;
        return;
    }
    if let Some(r) = last_result {
        if let Some(mult) = r
            .get("sanctuary_prep_mult")
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite())
        {
            trib_ex.sanctuary_prep_mult = mult.max(1.0);
        }
        if let Some(bonus) = r.get("bonus_rest_pulses").and_then(Value::as_u64) {
            trib_ex.bonus_rest_pulses = bonus as u32;
            trib_ex.rest_pulses = trib_ex
                .base_rest_pulses
                .saturating_add(trib_ex.bonus_rest_pulses);
        }
        if trib_ex.sanctuary_prep_mult > 1.0 + 1e-9 || trib_ex.bonus_rest_pulses > 0 {
            trib_ex.sanctuary_affordable = true;
        }
    }
}

/// Parses persisted `last_tribulation_result["result_waves"]` into typed [`TribulationWaveResultDto`]
/// entries with localized boss names and validated replay IDs (`T-024`).
#[must_use]
pub(super) fn parse_tribulation_result_waves(
    last_result: Option<&Value>,
    gd: Option<&GameData>,
    locale: &str,
    accept_replay: &dyn Fn(&str) -> bool,
) -> Option<Vec<TribulationWaveResultDto>> {
    let arr = last_result?.get("result_waves")?.as_array()?;
    if arr.is_empty() {
        return None;
    }
    let mut out = Vec::with_capacity(arr.len());
    for (idx, wv) in arr.iter().enumerate() {
        let Some(obj) = wv.as_object() else {
            continue;
        };
        let wave = obj
            .get("wave")
            .and_then(Value::as_u64)
            .map_or((idx + 1) as u32, |n| n as u32);
        let boss_id = obj
            .get("boss_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let boss_name = if !boss_id.is_empty()
            && let Some(data) = gd
            && let Some(loc_name) =
                super::lifecycle_modals::localized_boss_name(data, &boss_id, locale)
        {
            loc_name
        } else {
            obj.get("boss_name")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| boss_id.clone())
        };
        let phase = obj.get("phase").and_then(Value::as_u64).map(|n| n as u32);
        let cleared = obj.get("cleared").and_then(Value::as_bool).unwrap_or(false);
        let ending = obj
            .get("ending")
            .and_then(Value::as_str)
            .unwrap_or(if cleared { "victory" } else { "failed" })
            .to_owned();
        let seconds = obj.get("seconds").and_then(Value::as_f64).unwrap_or(0.0);
        let hp_end = obj.get("hp_end").and_then(Value::as_f64).unwrap_or(0.0);
        let hp_max = obj.get("hp_max").and_then(Value::as_f64).unwrap_or(0.0);
        let qi_end = obj.get("qi_end").and_then(Value::as_f64).unwrap_or(0.0);
        let qi_max = obj.get("qi_max").and_then(Value::as_f64).unwrap_or(0.0);
        let main_kind = obj
            .get("main_kind")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let m_eff = obj.get("m_eff").and_then(Value::as_f64);
        let m_capped = obj.get("m_capped").and_then(Value::as_bool);
        let run_pb_charges = obj
            .get("run_pb_charges")
            .and_then(Value::as_u64)
            .map(|n| n as u32);
        let max_pb_charges = obj
            .get("max_pb_charges")
            .and_then(Value::as_u64)
            .map(|n| n as u32);
        let run_remaining = obj
            .get("run_remaining")
            .and_then(Value::as_object)
            .map(|m| {
                let mut map = BTreeMap::new();
                for (k, v) in m {
                    if let Some(n) = v.as_u64() {
                        map.insert(k.clone(), n as u32);
                    }
                }
                map
            })
            .filter(|m| !m.is_empty());
        let is_climax = obj.get("is_climax").and_then(Value::as_bool);
        let replay_fight_id = obj
            .get("replay_fight_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty() && accept_replay(s))
            .map(str::to_owned);
        out.push(TribulationWaveResultDto {
            wave,
            boss_id,
            boss_name,
            phase,
            cleared,
            ending,
            seconds,
            hp_end,
            hp_max,
            qi_end,
            qi_max,
            main_kind,
            m_eff,
            m_capped,
            run_pb_charges,
            max_pb_charges,
            run_remaining,
            is_climax,
            replay_fight_id,
        });
    }
    (!out.is_empty()).then_some(out)
}
