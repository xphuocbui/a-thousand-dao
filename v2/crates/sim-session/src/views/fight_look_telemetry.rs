//! Per-side combat playback telemetry (`T-015`): unambiguous body-shield vs ward-shield soak,
//! starting body-shield capacity, per-side overtime fatigue attribution, `first_qi_dry_ms`, and
//! per-side `missed_casts_by_reason` aggregation.

use std::collections::BTreeMap;

use sim_combat::types::{LogKind, LogRow, ModKeyId, Profile, SideEnd};

pub(super) struct SideFightTelemetry {
    pub(super) body_shield_max: Option<f64>,
    pub(super) body_shield_soaked: f64,
    pub(super) ward_shield_soaked: f64,
    pub(super) fatigue_damage: f64,
    pub(super) first_fatigue_ms: Option<i32>,
    pub(super) fatigue_ticks: u32,
    pub(super) first_qi_dry_ms: Option<i32>,
    pub(super) missed_casts_by_reason: Option<BTreeMap<String, u32>>,
}

#[must_use]
pub(super) fn finite_nonneg(v: f64) -> f64 {
    if v.is_finite() && v > 0.0 { v } else { 0.0 }
}

fn unconditional_always_mod(prof: &Profile, key: ModKeyId, disable_full_set: bool) -> f64 {
    let mut sum = 0.0_f64;
    for entry in &prof.always_by_key[key as usize] {
        let Some(e) = prof.effects.get(entry.eff_idx) else {
            continue;
        };
        if disable_full_set && e.is_full_set_bonus {
            continue;
        }
        if !e.conds.is_empty() || e.has_scale {
            continue;
        }
        let Some(act) = e.actions.get(entry.act_idx) else {
            continue;
        };
        if act.mod_filt_is_empty() && entry.val.is_finite() {
            sum += entry.val;
        }
    }
    sum
}

/// Computes deterministic per-side (`"A"` or `"B"`) defense, fatigue, Qi-dry, and missed-cast
/// attribution strictly scoped to `side`.
#[must_use]
pub(super) fn compute_side_telemetry(
    side: &str,
    end: &SideEnd,
    log: &[LogRow],
    prof: Option<&Profile>,
    fallback_body_shield_share: Option<f64>,
) -> SideFightTelemetry {
    let side_char = if side.trim().eq_ignore_ascii_case("B") {
        'B'
    } else {
        'A'
    };
    let mut ward_shield_soaked = 0.0_f64;
    let mut body_shield_soaked = 0.0_f64;
    let mut fatigue_from_log = 0.0_f64;
    let mut first_fatigue_ms: Option<i32> = None;
    let mut fatigue_ticks = 0_u32;

    for row in log {
        match row.kind {
            LogKind::Hit => {
                let defender = row.other.unwrap_or(if row.side == 'A' { 'B' } else { 'A' });
                if defender == side_char {
                    if row.nv > 7 {
                        ward_shield_soaked += finite_nonneg(row.v[7]);
                    }
                    if row.nv > 8 {
                        body_shield_soaked += finite_nonneg(row.v[8]);
                    }
                }
            }
            LogKind::Fatigue if row.side == side_char => {
                fatigue_ticks = fatigue_ticks.saturating_add(1);
                if first_fatigue_ms.is_none() {
                    first_fatigue_ms = Some(row.t as i32);
                }
                if row.nv > 0 {
                    fatigue_from_log += finite_nonneg(row.v[0]);
                }
            }
            _ => {}
        }
    }

    let mut missed_by_reason: BTreeMap<String, u32> = BTreeMap::new();
    for entry in end.art_misses.values() {
        let mut added_any = false;
        for (reason, &cnt) in entry.by_reason.iter() {
            if cnt > 0 {
                let key = reason.trim();
                if !key.is_empty() {
                    *missed_by_reason.entry(key.to_owned()).or_insert(0) += cnt as u32;
                    added_any = true;
                }
            }
        }
        if !added_any {
            let fallback = entry.first_reason.trim();
            if !fallback.is_empty() {
                *missed_by_reason.entry(fallback.to_owned()).or_insert(0) += 1;
            }
        }
    }

    let body_shield_max = prof
        .map(|pr| {
            let disable_full = unconditional_always_mod(pr, ModKeyId::DisableFullSet, false) > 0.0;
            if unconditional_always_mod(pr, ModKeyId::NoBodyShield, disable_full) > 0.0 {
                0.0
            } else {
                let hold = (1.0 + unconditional_always_mod(pr, ModKeyId::ShieldHold, disable_full))
                    .max(0.0);
                finite_nonneg(pr.body_shield * end.hp_max * hold)
            }
        })
        .or_else(|| fallback_body_shield_share.map(|sh| finite_nonneg(sh * end.hp_max)));
    let fatigue_damage = if end.fat.is_finite() && end.fat > 0.0 {
        end.fat
    } else {
        fatigue_from_log
    };
    let first_qi_dry_ms = (end.dry_at_ms >= 0).then_some(end.dry_at_ms as i32);

    SideFightTelemetry {
        body_shield_max,
        body_shield_soaked,
        ward_shield_soaked,
        fatigue_damage,
        first_fatigue_ms,
        fatigue_ticks,
        first_qi_dry_ms,
        missed_casts_by_reason: (!missed_by_reason.is_empty()).then_some(missed_by_reason),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_combat::types::ArtMissEntry;

    #[test]
    fn side_telemetry_strictly_isolates_player_vs_foe_fatigue_soak_and_missed_casts() {
        let pa = Profile {
            body_shield: 0.25,
            ..Profile::default()
        };
        let pb = Profile::default();

        let mut a_end = SideEnd {
            hp: 400.0,
            hp_max: 1000.0,
            qi: 0.0,
            qi_max: 500.0,
            dry_at_ms: 8400,
            ward_paid: 120.0,
            ..SideEnd::default()
        };
        let mut miss_a = ArtMissEntry {
            art_id: "ash-rebirth".to_owned(),
            first_reason: "no_qi".to_owned(),
            first_t_ms: 8500,
            by_reason: sim_core::OrdMap::new(),
        };
        miss_a.by_reason.insert("no_qi".to_owned(), 3);
        miss_a.by_reason.insert("sealed".to_owned(), 2);
        a_end.art_misses.insert("ash-rebirth".to_owned(), miss_a);

        let b_end = SideEnd {
            hp: 0.0,
            hp_max: 1000.0,
            qi: 200.0,
            qi_max: 500.0,
            dry_at_ms: -1,
            fat: 95.0,
            down: true,
            ..SideEnd::default()
        };

        let mut hit_on_a = LogRow {
            kind: LogKind::Hit,
            t: 2500,
            side: 'B',
            other: Some('A'),
            hit_kind: "normal".to_owned(),
            name: "slash".to_owned(),
            nv: 10,
            ..LogRow::default()
        };
        hit_on_a.v = [
            200.0, 110.0, 890.0, 488.0, 1000.0, 500.0, 0.0, 55.0, 35.0, 12.0,
        ];

        let mut fat_b1 = LogRow {
            kind: LogKind::Fatigue,
            t: 30_000,
            side: 'B',
            nv: 3,
            ..LogRow::default()
        };
        fat_b1.v[0] = 40.0;
        let mut fat_b2 = LogRow {
            kind: LogKind::Fatigue,
            t: 31_000,
            side: 'B',
            nv: 3,
            ..LogRow::default()
        };
        fat_b2.v[0] = 55.0;

        let log = [hit_on_a, fat_b1, fat_b2];
        let ta = compute_side_telemetry("A", &a_end, &log, Some(&pa), None);
        let tb = compute_side_telemetry("B", &b_end, &log, Some(&pb), None);

        assert_eq!(ta.body_shield_max, Some(250.0));
        assert_eq!(ta.body_shield_soaked, 35.0);
        assert_eq!(ta.ward_shield_soaked, 55.0);
        assert_eq!(ta.fatigue_damage, 0.0);
        assert_eq!(ta.first_fatigue_ms, None);
        assert_eq!(ta.fatigue_ticks, 0);
        assert_eq!(ta.first_qi_dry_ms, Some(8400));
        let mut want_a = BTreeMap::new();
        want_a.insert("no_qi".to_owned(), 3);
        want_a.insert("sealed".to_owned(), 2);
        assert_eq!(ta.missed_casts_by_reason, Some(want_a));

        assert_eq!(tb.body_shield_max, Some(0.0));
        assert_eq!(tb.body_shield_soaked, 0.0);
        assert_eq!(tb.ward_shield_soaked, 0.0);
        assert_eq!(tb.fatigue_damage, 95.0);
        assert_eq!(tb.first_fatigue_ms, Some(30_000));
        assert_eq!(tb.fatigue_ticks, 2);
        assert_eq!(tb.first_qi_dry_ms, None);
        assert_eq!(tb.missed_casts_by_reason, None);
    }

    #[test]
    fn body_shield_max_applies_unconditional_shield_hold_and_no_body_shield() {
        use sim_combat::types::{ActionDef, AlwaysModEntry, CondDef, EffectDef};

        let end = SideEnd {
            hp: 1000.0,
            hp_max: 1000.0,
            ..SideEnd::default()
        };

        // (a) Unconditional ShieldHold = -0.5 -> 0.25 * 1000 * 0.5 = 125.0.
        let mut p_neg = Profile {
            body_shield: 0.25,
            ..Profile::default()
        };
        p_neg.effects.push(EffectDef {
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_neg.always_by_key[ModKeyId::ShieldHold as usize].push(AlwaysModEntry {
            eff_idx: 0,
            act_idx: 0,
            val: -0.5,
        });
        assert_eq!(
            compute_side_telemetry("A", &end, &[], Some(&p_neg), None).body_shield_max,
            Some(125.0)
        );

        // (b) Conditional ShieldHold (+0.20) listed BEFORE unconditional ShieldHold (+0.25)
        // must NOT mask the unconditional bonus (immune to `always_splits.null_ctx_sum == 0.0`).
        let mut p_mix = Profile {
            body_shield: 0.25,
            ..Profile::default()
        };
        p_mix.effects.push(EffectDef {
            conds: vec![CondDef::default()],
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_mix.effects.push(EffectDef {
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_mix.always_by_key[ModKeyId::ShieldHold as usize].push(AlwaysModEntry {
            eff_idx: 0,
            act_idx: 0,
            val: 0.20,
        });
        p_mix.always_by_key[ModKeyId::ShieldHold as usize].push(AlwaysModEntry {
            eff_idx: 1,
            act_idx: 0,
            val: 0.25,
        });
        assert_eq!(
            compute_side_telemetry("A", &end, &[], Some(&p_mix), None).body_shield_max,
            Some(312.5)
        );

        // (c) Unconditional NoBodyShield = 1.0 -> 0.0.
        let mut p_zero = Profile {
            body_shield: 0.25,
            ..Profile::default()
        };
        p_zero.effects.push(EffectDef {
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_zero.always_by_key[ModKeyId::NoBodyShield as usize].push(AlwaysModEntry {
            eff_idx: 0,
            act_idx: 0,
            val: 1.0,
        });
        assert_eq!(
            compute_side_telemetry("A", &end, &[], Some(&p_zero), None).body_shield_max,
            Some(0.0)
        );

        // (d) Full-set ShieldHold (+0.25) suppressed by unconditional DisableFullSet = 1.0 -> 250.0.
        let mut p_full = Profile {
            body_shield: 0.25,
            ..Profile::default()
        };
        p_full.effects.push(EffectDef {
            is_full_set_bonus: true,
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_full.effects.push(EffectDef {
            actions: vec![ActionDef::default()],
            ..EffectDef::default()
        });
        p_full.always_by_key[ModKeyId::ShieldHold as usize].push(AlwaysModEntry {
            eff_idx: 0,
            act_idx: 0,
            val: 0.25,
        });
        p_full.always_by_key[ModKeyId::DisableFullSet as usize].push(AlwaysModEntry {
            eff_idx: 1,
            act_idx: 0,
            val: 1.0,
        });
        assert_eq!(
            compute_side_telemetry("A", &end, &[], Some(&p_full), None).body_shield_max,
            Some(250.0)
        );
    }
}
