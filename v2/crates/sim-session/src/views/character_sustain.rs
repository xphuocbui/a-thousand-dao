//! Compiled-profile combat sustain, cap, `L1..L5` telemetry, and dynamic `combat_talisman_cap`
//! (`T-011`), split from `character_combat_extra.rs` to keep every file `<= 780` LOC.

use sim_api::{CombatDamageLayerDto, CombatSustainDto};
use sim_combat::types::{
    ArtDef, CondDef, CondOp, Constants, ModKeyId, Pool, Profile, ReadDef, ReadKeyId, ScaleDef,
    TAG_NONE, WardDef, WardModel,
};
use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::StatSheet;
use sim_state::WorldDb;

use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env_arc,
};

/// Computes the dynamic combat talisman pouch slot cap (`fight_stock_cap + World in a Sleeve`),
/// matching `actions/economy_talisman.rs:206-226` (`T-011`).
#[must_use]
pub(crate) fn compute_combat_talisman_cap(sheet: &StatSheet, gd: &GameData) -> u32 {
    let extra_sleeve = u32::from(
        sheet
            .held_effects()
            .iter()
            .any(|ef| sim_rules::dao::base_effect_name(ef) == "World in a Sleeve"),
    );
    let base = sim_rules::crafting::talismans::fight_stock_cap(Some(sheet), gd).max(1) as u32;
    base.saturating_add(extra_sleeve)
}

fn round_prec(val: f64, scale: f64) -> f64 {
    if !val.is_finite() {
        return 0.0;
    }
    let r = (val * scale).round() / scale;
    if r == 0.0 { 0.0 } else { r }
}

fn has_starting_field_state(prof: &Profile) -> bool {
    if prof.state_start_idx >= 0
        && prof
            .states
            .get(prof.state_start_idx as usize)
            .is_some_and(|st| st.is_field)
    {
        return true;
    }
    prof.state_start_indices
        .iter()
        .any(|&si| prof.states.get(si).is_some_and(|st| st.is_field))
}

/// Evaluates opening-state (`t = 0`, opponent-free) `ReadDef` values matching v1
/// `GameQuery._sustain_opening_read` (`game_query.gd:10186-10261`, `RC-W4R5-04`).
/// Returns `None` for mid-fight, opponent (`foe.*`), or oscillating (`cycle.*`) reads.
fn eval_opening_read(prof: &Profile, r: &ReadDef) -> Option<f64> {
    match r.side {
        1 => None,
        2 => (r.key == ReadKeyId::Time).then_some(0.0),
        0 => match r.key {
            ReadKeyId::HpShare | ReadKeyId::QiShare | ReadKeyId::Composed => Some(1.0),
            ReadKeyId::HpMissingShare
            | ReadKeyId::QiMissingShare
            | ReadKeyId::Pressing
            | ReadKeyId::Curses
            | ReadKeyId::DistinctStatuses
            | ReadKeyId::Wounded
            | ReadKeyId::Broken
            | ReadKeyId::Fired
            | ReadKeyId::Cleansable
            | ReadKeyId::WardPaid => Some(0.0),
            ReadKeyId::WeaponCount => Some(f64::from(prof.weapon_count)),
            ReadKeyId::SwordCount => Some(f64::from(prof.sword_count)),
            ReadKeyId::ActiveArtCount => Some(
                prof.arts
                    .iter()
                    .filter(|a| !a.base.is_talisman && !a.base.is_common_rolled)
                    .count() as f64,
            ),
            ReadKeyId::IncompleteSets => Some(f64::from(prof.incomplete_sets.clamp(0, 3))),
            ReadKeyId::QiMaxBonusPct => Some(prof.qi_max_bonus_pct.clamp(0.0, 1.50)),
            ReadKeyId::UntaughtVariant => Some(if prof.untaught_variant_elem >= 0 {
                1.0
            } else {
                0.0
            }),
            // `combat_effects.json` compares/scales `own.evade` in percentage points (`0..100`).
            ReadKeyId::Evade => Some(prof.evade * 100.0),
            ReadKeyId::TamMa => Some(prof.tam_ma),
            ReadKeyId::Boss => Some(if prof.boss { 1.0 } else { 0.0 }),
            ReadKeyId::FieldUp => Some(
                if prof.formation_standing || has_starting_field_state(prof) {
                    1.0
                } else {
                    0.0
                },
            ),
            ReadKeyId::BodyShieldShare => Some(if prof.body_shield > 0.0 { 1.0 } else { 0.0 }),
            ReadKeyId::Life => Some(
                prof.life
                    .iter()
                    .find(|(kh, _)| *kh == r.life_key)
                    .map_or(0.0, |(_, v)| *v),
            ),
            ReadKeyId::TechLayer => Some(
                prof.tech_layers
                    .iter()
                    .find(|tl| tl.id_hash == r.str_hash)
                    .map_or(0.0, |tl| tl.layer),
            ),
            ReadKeyId::HasTag => Some(if r.tag_id != TAG_NONE && prof.tags.contains(&r.tag_id) {
                1.0
            } else {
                0.0
            }),
            _ => None,
        },
        _ => None,
    }
}

fn eval_opening_cond(prof: &Profile, c: &CondDef) -> bool {
    if c.is_any {
        return c.any.iter().any(|sub| eval_opening_cond(prof, sub));
    }
    let Some(v) = eval_opening_read(prof, &c.read) else {
        return false;
    };
    match c.op {
        CondOp::Le => v <= c.value,
        CondOp::Ge => v >= c.value,
        CondOp::Lt => v < c.value,
        CondOp::Gt => v > c.value,
        CondOp::Ne => v != c.value,
        CondOp::Eq => v == c.value,
    }
}

fn eval_opening_scale(prof: &Profile, sc: &ScaleDef) -> Option<f64> {
    let raw = eval_opening_read(prof, &sc.read)?;
    let per = if sc.per > 0.0 { sc.per } else { 1.0 };
    let mut n = raw / per;
    if sc.do_floor {
        n = gmath::floor(n + 1e-9);
    }
    if sc.has_cap {
        n = n.min(sc.cap);
    }
    Some(n.max(0.0))
}

fn for_each_matching_always_mod(
    prof: &Profile,
    k: &Constants,
    key: ModKeyId,
    art: Option<&ArtDef>,
    skip_full_set: bool,
    suppress_cond_l5: bool,
    mut visit: impl FnMut(f64),
) {
    let ctx = art.map(|a| &a.base.ctx);
    for entry in &prof.always_by_key[key as usize] {
        let Some(e) = prof.effects.get(entry.eff_idx) else {
            continue;
        };
        if skip_full_set && e.is_full_set_bonus {
            continue;
        }
        if suppress_cond_l5 && key == ModKeyId::L5 && (!e.conds.is_empty() || e.has_scale) {
            continue;
        }
        if let Some(ref fl) = e.filter
            && !sim_combat::effects::matches(k, fl, ctx)
        {
            continue;
        }
        if !e.conds.iter().all(|c| eval_opening_cond(prof, c)) {
            continue;
        }
        let mult = if e.has_scale {
            let Some(sc) = e.scale.as_deref() else {
                continue;
            };
            let Some(m) = eval_opening_scale(prof, sc) else {
                continue;
            };
            m
        } else {
            1.0
        };
        let Some(a) = e.actions.get(entry.act_idx) else {
            continue;
        };
        if !a.matches_mod_filt(k, ctx) {
            continue;
        }
        let eff = entry.val * mult;
        if eff.is_finite() {
            visit(eff);
        }
    }
}

fn profile_always_mod_sum(
    prof: &Profile,
    k: &Constants,
    key: ModKeyId,
    art: Option<&ArtDef>,
    skip_full_set: bool,
) -> f64 {
    profile_always_mod_sum_ex(prof, k, key, art, skip_full_set, false)
}

fn profile_always_mod_sum_ex(
    prof: &Profile,
    k: &Constants,
    key: ModKeyId,
    art: Option<&ArtDef>,
    skip_full_set: bool,
    suppress_cond_l5: bool,
) -> f64 {
    let mut total = 0.0;
    for_each_matching_always_mod(prof, k, key, art, skip_full_set, suppress_cond_l5, |v| {
        total += v;
    });
    total
}

fn profile_always_mod_min(
    prof: &Profile,
    k: &Constants,
    key: ModKeyId,
    art: Option<&ArtDef>,
    skip_full_set: bool,
) -> Option<f64> {
    let mut best: Option<f64> = None;
    for_each_matching_always_mod(prof, k, key, art, skip_full_set, false, |v| {
        best = Some(best.map_or(v, |cur| cur.min(v)));
    });
    best
}

fn art_guard_duty_factor(a: &ArtDef) -> f64 {
    let has_guard = !a.guards.is_empty() || a.base.has_user_guard;
    if a.base.escape > 0.0 {
        return if has_guard { 0.25 } else { 0.35 };
    }
    if !has_guard {
        return 1.0;
    }
    if a.base.heal > 0.0 || a.base.cleanse > 0 {
        return 0.35;
    }
    0.50
}

fn ward_avg_payload_pts(w: &WardDef, ndt: usize) -> f64 {
    if w.payload_all > 0.0 {
        return w.payload_all;
    }
    let lim = ndt.min(w.payload.len());
    let (mut sum, mut cnt) = (0.0, 0_u32);
    for &p in &w.payload[..lim] {
        if p > 0.0 {
            sum += p;
            cnt += 1;
        }
    }
    if cnt > 0 { sum / f64::from(cnt) } else { 0.0 }
}

/// Computes authoritative compiled-profile combat sustain, cap, and `L1..L5` telemetry
/// matching v1 `GameQuery.combat_sustain_telemetry` (`game_query.gd:10417-10681`, `T-011`).
#[must_use]
pub(crate) fn compute_combat_sustain_and_escape(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    sheet: &StatSheet,
    graphs: CompileGraphs<'_>,
) -> Option<(CombatSustainDto, bool)> {
    if gd.combat_arts.is_empty() && gd.combat_engine.u.is_empty() {
        return None;
    }
    let (k, lib) = get_or_compile_combat_env_arc(gd).ok()?;
    let prof = compile_person_profile_with_env(person, db, gd, &k, &lib, graphs).ok()?;
    let has_escape_art = prof.arts.iter().any(|a| a.base.escape > 0.0);
    Some((
        compute_combat_sustain_from_profile(&prof, &k, gd, sheet),
        has_escape_art,
    ))
}

#[must_use]
fn compute_combat_sustain_from_profile(
    prof: &Profile,
    k: &Constants,
    gd: &GameData,
    sheet: &StatSheet,
) -> CombatSustainDto {
    const FALLBACK_U: [f64; 5] = [6.31, 15.85, 39.81, 100.0, 1758.33];
    let u_r = if !k.u.is_empty() {
        k.u[prof.realm.min(k.u.len() - 1)]
    } else {
        FALLBACK_U[prof.realm.min(4)]
    };
    let d_r = if !k.realm_def.is_empty() {
        k.realm_def[prof.realm.min(k.realm_def.len() - 1)]
    } else {
        1.0
    };
    let qi_base = k.qi_units * u_r * prof.n_qi;
    let qi_max = qi_base * (1.0 + prof.qi_max_bonus_pct / 100.0).max(0.1);
    let res_share = prof.reserved.clamp(0.0, k.reserve_cap);
    let qi_usable = qi_max * (1.0 - res_share).max(0.0);

    let disable_full = prof.has_full_set_bonus
        && profile_always_mod_sum(prof, k, ModKeyId::DisableFullSet, None, false) > 0.0;
    let no_regen = profile_always_mod_sum(prof, k, ModKeyId::NoRegen, None, disable_full) > 0.0;
    let pulse_s = k.pulse.max(0.1);
    let regen_bonus_eff = (prof.regen_bonus
        + profile_always_mod_sum(prof, k, ModKeyId::Regen, None, disable_full))
    .max(0.0);
    let regen_per_pulse = if no_regen {
        0.0
    } else {
        qi_max * (k.regen_base + k.regen_k * gmath::ln(1.0 + regen_bonus_eff / k.regen_k.max(1e-9)))
    };
    let passive_qi_regen_s = regen_per_pulse / pulse_s;

    let speed_locked =
        profile_always_mod_sum(prof, k, ModKeyId::SpeedLocked, None, disable_full) > 0.0;
    let global_cost_red_eff = (prof.cost_red
        + profile_always_mod_sum(prof, k, ModKeyId::CostRed, None, disable_full))
    .min(k.cost_red_cap);

    let mut base_slot_cds = vec![None; prof.arts.len()];
    let mut active_indices: Vec<usize> = Vec::new();
    let mut art_speed_mod_sum = 0.0;
    for (slot_i, a) in prof.arts.iter().enumerate() {
        if a.base.is_talisman {
            continue;
        }
        let art_spd_m = profile_always_mod_sum(prof, k, ModKeyId::ArtSpeed, Some(a), disable_full);
        art_speed_mod_sum += art_spd_m;
        let speed_mult = if speed_locked {
            1.0
        } else {
            (1.0 + (prof.art_speed_pct + art_spd_m + a.base.node_speed_pct) / 100.0).max(0.1)
        };
        base_slot_cds[slot_i] = Some((a.base.cd / speed_mult).max(k.cooldown_min));
        active_indices.push(slot_i);
    }

    let mut feed_haste = vec![0.0_f64; prof.arts.len()];
    for fd in &prof.feeds {
        if fd.ms > 0
            && let (Some(Some(src_cd_raw)), Some(Some(_))) = (
                base_slot_cds.get(fd.from_slot),
                base_slot_cds.get(fd.to_slot),
            )
        {
            let src_cd = src_cd_raw.max(k.cooldown_min);
            let src_duty = art_guard_duty_factor(&prof.arts[fd.from_slot]);
            feed_haste[fd.to_slot] += ((fd.ms as f64) / 1000.0) * src_duty / src_cd;
        }
    }

    let (mut art_qi_burn_s, mut art_qi_restore_s, mut cost_red_sum) = (0.0, 0.0, 0.0);
    for &slot_i in &active_indices {
        let a = &prof.arts[slot_i];
        let base_cd = base_slot_cds[slot_i].unwrap_or_else(|| a.base.cd.max(k.cooldown_min));
        let eff_cd = (base_cd / (1.0 + feed_haste[slot_i].max(0.0))).max(k.cooldown_min);
        let duty = art_guard_duty_factor(a);
        let art_cr_eff = (prof.cost_red
            + profile_always_mod_sum(prof, k, ModKeyId::CostRed, Some(a), disable_full))
        .min(k.cost_red_cap);
        cost_red_sum += art_cr_eff;
        if a.base.pool == Pool::Qi {
            let a_cost = a.base.cost
                * k.cost_scale
                * (1.0 - art_cr_eff).max(0.0)
                * qi_base
                * (1.0 + a.base.node_cost_pct / 100.0).max(0.0);
            art_qi_burn_s += (a_cost.max(0.0) / eff_cd) * duty;
        }
        if a.base.qi_restore > 0.0 {
            art_qi_restore_s += ((a.base.qi_restore * qi_base) / eff_cd) * duty;
        }
    }
    let active_n = active_indices.len();
    let cost_red_eff = if active_n > 0 {
        cost_red_sum / (active_n as f64)
    } else {
        global_cost_red_eff
    };
    let avg_art_speed_mod_pct = if active_n > 0 {
        art_speed_mod_sum / (active_n as f64)
    } else {
        profile_always_mod_sum(prof, k, ModKeyId::ArtSpeed, None, disable_full)
    };

    let mut ward_qi_burn_s = 0.0;
    let bill_up = (1.0
        + (prof.ward_bill_pct
            + profile_always_mod_sum(prof, k, ModKeyId::WardBill, None, disable_full))
            / 100.0)
        .max(0.0);
    let extra_drain_pts_sum: f64 = prof
        .wards
        .iter()
        .filter(|w| w.model == WardModel::Drain && w.drain > 0.0)
        .map(|w| ward_avg_payload_pts(w, k.ndt))
        .sum();
    let r_raw_est = prof.ward_pts.max(0.0) + extra_drain_pts_sum;
    let basic_cd_s = k.basic_cooldown.max(0.2);
    let basic_c_val = gd
        .combat_engine
        .k
        .get("basic_coef")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.55)
        .max(0.1);
    let ref_in_dps = u_r * (basic_c_val / basic_cd_s).max(0.5);
    let ward_layer_eff = prof.ward_layer.max(0.1);
    let g_eff = d_r.max(0.1);
    for w in &prof.wards {
        if w.model == WardModel::Drain && w.drain > 0.0 {
            let w_pts = ward_avg_payload_pts(w, k.ndt);
            let share_dps = if r_raw_est > 0.0 && w_pts > 0.0 {
                (ref_in_dps * (r_raw_est / (100.0 + r_raw_est))) * (w_pts / r_raw_est)
            } else {
                ref_in_dps * 0.20
            };
            let d_bill_s = share_dps * w.drain * k.drain_scale / ward_layer_eff / g_eff * bill_up;
            ward_qi_burn_s += d_bill_s.max(0.0);
        } else if w.model == WardModel::PerHit && w.cost > 0.0 {
            ward_qi_burn_s += (w.cost * qi_max) / pulse_s.max(basic_cd_s);
        } else if w.cost > 0.0 && w.cooldown > 0.0 {
            ward_qi_burn_s += (w.cost * qi_base) / pulse_s.max(w.cooldown);
        }
    }

    let qi_regen_per_s = passive_qi_regen_s + art_qi_restore_s;
    let qi_burn_per_s = art_qi_burn_s + ward_qi_burn_s;
    let net_qi_per_s = qi_regen_per_s - qi_burn_per_s;
    let dry_at_s = if net_qi_per_s < -1e-6 && qi_usable > 0.0 {
        Some(round_prec(qi_usable / (-net_qi_per_s), 10.0))
    } else {
        None
    };

    const LAYER_KEYS: [(ModKeyId, &str, f64); 5] = [
        (ModKeyId::L1, "L1", 400.0),
        (ModKeyId::L2, "L2", 300.0),
        (ModKeyId::L3, "L3", 250.0),
        (ModKeyId::L4, "L4", 150.0),
        (ModKeyId::L5, "L5", 100.0),
    ];
    let l1_soft_pt = if k.l1_soft[0] > 0.0 {
        k.l1_soft[0]
    } else {
        200.0
    };
    let suppress_cond_l5 =
        profile_always_mod_sum(prof, k, ModKeyId::NoConditionalL5, None, disable_full) > 0.0;
    let mut layers = Vec::with_capacity(5);
    for (li, (mk, label, fallback_cap)) in LAYER_KEYS.iter().enumerate() {
        let l_mod = if active_n > 0 {
            let sum: f64 = active_indices
                .iter()
                .map(|&si| {
                    profile_always_mod_sum_ex(
                        prof,
                        k,
                        *mk,
                        Some(&prof.arts[si]),
                        disable_full,
                        suppress_cond_l5,
                    )
                })
                .sum();
            sum / (active_n as f64)
        } else {
            profile_always_mod_sum_ex(prof, k, *mk, None, disable_full, suppress_cond_l5)
        };
        let lval = prof.layers[li] + l_mod;
        let lcap = if k.layer_caps[li] > 0.0 {
            k.layer_caps[li]
        } else {
            *fallback_cap
        };
        let soft_cap = (li == 0).then_some(l1_soft_pt);
        let capped = lval >= lcap - 1e-6;
        let past_soft_cap = soft_cap.is_some_and(|sc| lval > sc + 1e-6 && !capped);
        layers.push(CombatDamageLayerDto {
            layer: (*label).to_owned(),
            value: round_prec(lval, 10.0),
            soft_cap,
            cap: lcap,
            past_soft_cap,
            capped,
        });
    }

    let pierce_val = (sheet.total("pierce_pct") / 100.0
        + profile_always_mod_sum(prof, k, ModKeyId::Pierce, None, disable_full) / 100.0)
        .max(0.0);
    let no_evade = profile_always_mod_sum(prof, k, ModKeyId::NoEvade, None, disable_full) > 0.0;
    let evade_val = if no_evade {
        0.0
    } else {
        (prof.evade + profile_always_mod_sum(prof, k, ModKeyId::Evade, None, disable_full) / 100.0)
            .max(0.0)
    };
    let crit_mod_avg = if active_n > 0 {
        let sum: f64 = active_indices
            .iter()
            .map(|&si| {
                profile_always_mod_sum(prof, k, ModKeyId::Crit, Some(&prof.arts[si]), disable_full)
            })
            .sum();
        sum / (active_n as f64)
    } else {
        profile_always_mod_sum(prof, k, ModKeyId::Crit, None, disable_full)
    };
    let crit_val = (prof.crit + crit_mod_avg / 100.0).max(0.0);
    let crit_cap_to = profile_always_mod_min(prof, k, ModKeyId::CritCapTo, None, disable_full);
    let crit_cap_base = if k.crit_cap > 0.0 { k.crit_cap } else { 1.0 };
    let crit_cap_eff = crit_cap_to.map_or(crit_cap_base, |c| crit_cap_base.min(c.clamp(0.0, 1.0)));
    let cost_red_cap = if k.cost_red_cap > 0.0 {
        k.cost_red_cap
    } else {
        0.95
    };
    let evade_cap = if k.evade_cap > 0.0 { k.evade_cap } else { 0.40 };
    let pierce_cap = if k.pierce_cap > 0.0 {
        k.pierce_cap
    } else {
        0.75
    };
    let reserve_cap = if k.reserve_cap > 0.0 {
        k.reserve_cap
    } else {
        0.90
    };

    CombatSustainDto {
        passive_qi_regen_per_s: round_prec(passive_qi_regen_s, 100.0),
        art_qi_restore_per_s: round_prec(art_qi_restore_s, 100.0),
        qi_regen_per_s: round_prec(qi_regen_per_s, 100.0),
        art_qi_burn_per_s: round_prec(art_qi_burn_s, 100.0),
        ward_qi_burn_per_s: round_prec(ward_qi_burn_s, 100.0),
        qi_burn_per_s: round_prec(qi_burn_per_s, 100.0),
        net_qi_per_s: round_prec(net_qi_per_s, 100.0),
        dry_at_s,
        sustainable: dry_at_s.is_none(),
        art_speed_eff_pct: round_prec(prof.art_speed_pct + avg_art_speed_mod_pct, 10.0),
        cost_red_pct: round_prec(cost_red_eff * 100.0, 10.0),
        cost_red_cap_pct: round_prec(cost_red_cap * 100.0, 10.0),
        evade_pct: round_prec(evade_val * 100.0, 10.0),
        evade_cap_pct: round_prec(evade_cap * 100.0, 10.0),
        crit_pct: round_prec(crit_val * 100.0, 10.0),
        crit_cap_pct: round_prec(crit_cap_eff * 100.0, 10.0),
        pierce_pct: round_prec(pierce_val * 100.0, 10.0),
        pierce_cap_pct: round_prec(pierce_cap * 100.0, 10.0),
        reserved_pct: round_prec(prof.reserved * 100.0, 10.0),
        reserve_cap_pct: round_prec(reserve_cap * 100.0, 10.0),
        layers,
    }
}
