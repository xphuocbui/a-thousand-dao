//! Exhaustive `ReadKeyId` evaluator (all 56 readable expressions).

use sim_core::gmath;

use super::{count_batches, count_buffs, prune_live_times, read_event_field};
use crate::engine::Fight;
use crate::types::{Context, CtxKind, FiredWithinWhat, ModKeyId, ReadDef, ReadKeyId, TAG_NONE};

/// Evaluates a compiled [`ReadDef`] against the live fight state.
///
/// Exact port of `EffectRunner::read` (`effect_runner.hpp:1322-1628`).
pub fn read(f: &mut Fight, side_idx: usize, r: &ReadDef, ev: Option<&Context>) -> f64 {
    if r.side == 2 {
        return match r.key {
            ReadKeyId::Time => f.t as f64 / 1000.0,
            ReadKeyId::Tag => {
                if f.tags.contains(&r.tag_id) {
                    return 1.0;
                }
                let s = f.side(side_idx);
                if s.ground_tags
                    .iter()
                    .any(|gt| gt.tag_id == r.tag_id && (gt.until_ms < 0 || gt.until_ms > f.t))
                {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::Cycle => {
                let pulse_ms = f.k.pulse_ms.max(1);
                let w = r.window_ms.max(1);
                ((f.t / pulse_ms) % w) as f64
            }
            ReadKeyId::Event => read_event_field(ev, r.event_field),
            _ => 0.0,
        };
    }

    let x_idx = if r.side == 0 { side_idx } else { 1 - side_idx };
    match r.key {
        ReadKeyId::HpShare => {
            let hp_max = f.side(x_idx).hp_max;
            let hp_sh = if hp_max > 0.0 {
                f.side(x_idx).hp.max(0.0) / hp_max
            } else {
                0.0
            };
            let s = f.side(side_idx);
            if r.side == 1 && (s.dealt_soul || s.profile.has_soul_art) {
                let x = f.side(x_idx);
                let soul_sh = x.soul_bar_share.min((1.0 - x.ts_spent).max(0.0));
                hp_sh.min(soul_sh)
            } else {
                hp_sh
            }
        }
        ReadKeyId::HpMissingShare => {
            let hp_max = f.side(x_idx).hp_max;
            let hp_sh = if hp_max > 0.0 {
                f.side(x_idx).hp.max(0.0) / hp_max
            } else {
                0.0
            };
            let s = f.side(side_idx);
            if r.side == 1 && (s.dealt_soul || s.profile.has_soul_art) {
                let x = f.side(x_idx);
                let soul_sh = x.soul_bar_share.min((1.0 - x.ts_spent).max(0.0));
                1.0 - hp_sh.min(soul_sh)
            } else {
                1.0 - hp_sh
            }
        }
        ReadKeyId::QiShare => {
            let qm = f.qi_max(x_idx);
            if qm > 0.0 { f.side(x_idx).qi / qm } else { 0.0 }
        }
        ReadKeyId::QiMissingShare => {
            let qm = f.qi_max(x_idx);
            if qm > 0.0 {
                1.0 - f.side(x_idx).qi / qm
            } else {
                1.0
            }
        }
        ReadKeyId::Buff => read_buff(f, x_idx, r.el),
        ReadKeyId::Debuff => count_batches(&f.side(x_idx).debuffs, r.el),
        ReadKeyId::Status => f.side(x_idx).st(r.sid),
        ReadKeyId::Counter => read_counter(f, x_idx, r),
        ReadKeyId::LostLast => f.lost_last(x_idx, r.lost_last_hp, r.window_ms),
        ReadKeyId::Composed
        | ReadKeyId::ComposedTime
        | ReadKeyId::Pressing
        | ReadKeyId::FoePressed
        | ReadKeyId::SinceAct
        | ReadKeyId::FieldUp
        | ReadKeyId::Broken
        | ReadKeyId::Wounded => f.reading(x_idx, r.key),
        ReadKeyId::CounterHours | ReadKeyId::CounterThisHour => {
            let ci = if r.side == 0 { r.own_counter_idx } else { -1 };
            f.charge_hours(x_idx, ci, r.str_hash, r.key == ReadKeyId::CounterThisHour)
        }
        ReadKeyId::DistinctStatuses => {
            let mut n = 0usize;
            {
                let x = f.side(x_idx);
                for &sid in &x.order[..x.n_order] {
                    if sid >= 0 {
                        let stt = &x.sts[sid as usize];
                        if stt.present && stt.stacks > 0.0 {
                            n += 1;
                        }
                    }
                }
            }
            let mut el_bits = 0_u32;
            let mut n_els = 0usize;
            for d in &f.side(x_idx).debuffs {
                let bit = 1_u32 << (d.el as u32);
                if (el_bits & bit) == 0 {
                    el_bits |= bit;
                    n_els += 1;
                }
            }
            (n + n_els) as f64 + f64::from(f.counted_curses(side_idx, x_idx))
        }
        ReadKeyId::Fired => {
            let tot: i32 = f.side(x_idx).fired.iter().sum();
            f64::from(tot)
        }
        ReadKeyId::Curses => {
            let mut c = 0i32;
            {
                let x = f.side(x_idx);
                for &sid in &x.order[..x.n_order] {
                    if sid >= 0 {
                        let stt = &x.sts[sid as usize];
                        if stt.present && stt.stacks > 0.0 && f.k.status[sid as usize].is_curse {
                            c += 1;
                        }
                    }
                }
            }
            f64::from(c + f.counted_curses(side_idx, x_idx))
        }
        ReadKeyId::Cleansable => f64::from(f.cleansable_count(x_idx)),
        ReadKeyId::TechLayer => f
            .side(x_idx)
            .profile
            .tech_layers
            .iter()
            .find(|tl| tl.id_hash == r.str_hash)
            .map_or(0.0, |tl| tl.layer),
        ReadKeyId::WardPaid => {
            let wp = f.side(x_idx).ward_paid;
            let qm = f.qi_max(x_idx);
            if qm > 0.0 { wp / qm } else { 0.0 }
        }
        ReadKeyId::BodyShieldShare => {
            let x = f.side(x_idx);
            if x.hp_max > 0.0 {
                x.body_bar / x.hp_max
            } else {
                0.0
            }
        }
        ReadKeyId::WardShare => {
            let x = f.side(x_idx);
            if x.hp_max > 0.0 {
                x.sward / x.hp_max
            } else {
                0.0
            }
        }
        ReadKeyId::WardPeak => {
            let x = f.side(x_idx);
            if x.hp_max > 0.0 {
                x.sward_peak / x.hp_max
            } else {
                0.0
            }
        }
        ReadKeyId::WardOfPeak => {
            let x = f.side(x_idx);
            if x.sward_peak > 0.0 {
                x.sward / x.sward_peak
            } else {
                0.0
            }
        }
        ReadKeyId::Boss => {
            if f.side(x_idx).profile.boss {
                1.0
            } else {
                0.0
            }
        }
        ReadKeyId::TamMa => f.side(x_idx).tam_ma,
        ReadKeyId::Evade => {
            if f.m(x_idx, ModKeyId::NoEvade, None) > 0.0 {
                0.0
            } else {
                f.side(x_idx).profile.evade * 100.0 + f.m(x_idx, ModKeyId::Evade, None)
            }
        }
        ReadKeyId::SinceHit => (f.t - f.side(x_idx).last_hit_t) as f64 / 1000.0,
        ReadKeyId::HpMaxLead => {
            let own_m = f.side(x_idx).hp_max;
            let foe_m = f.side(1 - x_idx).hp_max;
            if foe_m > 0.0 {
                (own_m / foe_m - 1.0).max(0.0)
            } else {
                0.0
            }
        }
        ReadKeyId::StateAny => {
            if f.side(x_idx).n_active_states > 0 {
                1.0
            } else {
                0.0
            }
        }
        ReadKeyId::State => {
            if f.side(x_idx).has_active_state_hash(r.str_hash) {
                1.0
            } else {
                0.0
            }
        }
        ReadKeyId::BuffElements => {
            let mut seen = 0_u32;
            let mut cnt = 0usize;
            for d in &f.side(x_idx).buffs {
                if d.n > 0.0 {
                    let bit = 1_u32 << (d.el as u32);
                    if (seen & bit) == 0 {
                        seen |= bit;
                        cnt += 1;
                    }
                }
            }
            cnt as f64
        }
        ReadKeyId::FiredWithin => read_fired_within(f, x_idx, r),
        ReadKeyId::Since => {
            let mut last = -1_i64;
            for row in &f.side(x_idx).fire_log {
                if row.art_id_hash == r.str_hash {
                    last = row.t;
                }
            }
            if last >= 0 {
                (f.t - last) as f64 / 1000.0
            } else {
                1e9
            }
        }
        ReadKeyId::Step => {
            let x = f.side(x_idx);
            let mut out = 0.0;
            for (i, a) in x.arts().iter().enumerate() {
                if a.base.id_hash == r.str_hash {
                    out = f64::from(x.step.get(i).copied().unwrap_or(0));
                    break;
                }
            }
            out
        }
        ReadKeyId::Layer => f.read_layer(x_idx, r.layer_idx, ev),
        ReadKeyId::HasTag => {
            if r.tag_id == TAG_NONE {
                0.0
            } else if f.side(x_idx).profile.tags.contains(&r.tag_id) {
                1.0
            } else {
                0.0
            }
        }
        ReadKeyId::Life => f
            .side(x_idx)
            .profile
            .life
            .iter()
            .find(|(k_hash, _)| *k_hash == r.life_key)
            .map_or(0.0, |(_, v)| *v),
        ReadKeyId::DivineSenseLead => {
            let own = f.side(x_idx);
            let foe = f.side(1 - x_idx);
            let own_ds = own.profile.divine_sense * (1.0 - own.ts_spent);
            let foe_ds = foe.profile.divine_sense * (1.0 - foe.ts_spent);
            if foe_ds > 0.0 {
                own_ds / foe_ds - 1.0
            } else if own_ds > 0.0 {
                1e9
            } else {
                0.0
            }
        }
        ReadKeyId::WeaponCount => f64::from(f.side(x_idx).profile.weapon_count),
        ReadKeyId::SwordCount => f64::from(f.side(x_idx).profile.sword_count),
        ReadKeyId::ActiveArtCount => {
            let x = f.side(x_idx);
            let mut cnt = 0usize;
            for (i, a) in x.arts().iter().enumerate() {
                if x.art_removed.get(i).copied().unwrap_or(0) != 0 {
                    continue;
                }
                if !a.base.is_common_rolled {
                    cnt += 1;
                }
            }
            cnt as f64
        }
        ReadKeyId::ArtSpeedDeficit => {
            if f.side(x_idx).in_art_speed_deficit_read {
                return 0.0;
            }
            f.side_mut(x_idx).in_art_speed_deficit_read = true;
            let base_pct = f.side(x_idx).profile.art_speed_pct;
            let mod_pct = if f.has_mods(x_idx) {
                f.m(x_idx, ModKeyId::ArtSpeed, None)
            } else {
                0.0
            };
            let spd_pct = base_pct + mod_pct + f.speed_buff_pct(x_idx)
                - f.status_art_speed_down(x_idx) * 100.0;
            f.side_mut(x_idx).in_art_speed_deficit_read = false;
            (-spd_pct / 100.0).clamp(0.0, 0.40)
        }
        ReadKeyId::OvercapRes => {
            if f.side(x_idx).in_overcap_res_read {
                return 0.0;
            }
            f.side_mut(x_idx).in_overcap_res_read = true;
            let ov_r = f.overcap_res(x_idx, r.dt);
            f.side_mut(x_idx).in_overcap_res_read = false;
            ov_r
        }
        ReadKeyId::QiMaxBonusPct => {
            let base = f.side(x_idx).profile.qi_max_bonus_pct;
            (base + f.qi_max_buff_share(x_idx)).clamp(0.0, 1.50)
        }
        ReadKeyId::IncompleteSets => f64::from(f.side(x_idx).profile.incomplete_sets.clamp(0, 3)),
        ReadKeyId::UntaughtVariant => {
            if f.side(x_idx).profile.untaught_variant_elem >= 0 {
                1.0
            } else {
                0.0
            }
        }
        ReadKeyId::Time | ReadKeyId::Tag | ReadKeyId::Event | ReadKeyId::Cycle => 0.0,
    }
}

fn read_buff(f: &mut Fight, x_idx: usize, el: i32) -> f64 {
    let mut tot = count_buffs(f.side(x_idx), el);
    if !f.side(x_idx).in_foe_debuff_read
        && f.has_mods(x_idx)
        && f.may_mod(x_idx, ModKeyId::FoeDebuffAsOwnBuff)
    {
        f.side_mut(x_idx).in_foe_debuff_read = true;
        let bctx = Context {
            element: el,
            has_element: true,
            kind: CtxKind::Buff,
            ..Context::default()
        };
        let share = f
            .m(x_idx, ModKeyId::FoeDebuffAsOwnBuff, Some(&bctx))
            .max(0.0);
        if share > 0.0 {
            let foe_idx = 1 - x_idx;
            let mut foe_deb = count_batches(&f.side(foe_idx).debuffs, el);
            if f.side(x_idx).profile.has_alias && el >= 0 {
                let el_u = el as usize;
                let nel = f.k.nel;
                for src_el in 0..nel {
                    if src_el == el_u {
                        continue;
                    }
                    if f.side(x_idx).profile.alias[src_el].contains(&el_u) {
                        foe_deb += count_batches(&f.side(foe_idx).debuffs, src_el as i32);
                    }
                }
            }
            if foe_deb > 0.0 {
                tot += gmath::floor(share * foe_deb + 1e-9);
            }
        }
        f.side_mut(x_idx).in_foe_debuff_read = false;
    }
    tot
}

fn read_counter(f: &mut Fight, x_idx: usize, r: &ReadDef) -> f64 {
    let ci = if r.side == 0 && r.own_counter_idx >= 0 {
        Some(r.own_counter_idx as usize)
    } else {
        f.side(x_idx)
            .profile
            .counter_defs
            .iter()
            .position(|cd| cd.id_hash == r.str_hash)
    };
    if let Some(i) = ci {
        let now_t = f.t;
        let has_each = f.side(x_idx).profile.counter_defs[i].each_for != 0.0;
        if has_each {
            let times = &mut f.side_mut(x_idx).counter_times[i];
            prune_live_times(times, now_t);
            return times.len() as f64;
        }
        return f.side(x_idx).counters.get(i).copied().unwrap_or(0.0);
    }
    f.side(x_idx)
        .extra_counters
        .iter()
        .find(|ec| ec.id_hash == r.str_hash)
        .map_or(0.0, |ec| ec.val)
}

fn read_fired_within(f: &Fight, x_idx: usize, r: &ReadDef) -> f64 {
    let mut seen_inline = [0_u64; 32];
    let mut n_seen = 0usize;
    let mut seen_extra: Vec<u64> = Vec::new();
    for row in &f.side(x_idx).fire_log {
        if f.t - row.t > r.window_ms {
            continue;
        }
        let ok = match r.what {
            FiredWithinWhat::All => true,
            FiredWithinWhat::Tag => row.has_tag(r.tag_id),
            FiredWithinWhat::Group => row.group_hash == r.str_hash,
            FiredWithinWhat::Art => row.art_id_hash == r.str_hash,
        };
        if !ok {
            continue;
        }
        let dup = seen_inline[..n_seen].contains(&row.art_id_hash)
            || seen_extra.contains(&row.art_id_hash);
        if !dup {
            if n_seen < seen_inline.len() {
                seen_inline[n_seen] = row.art_id_hash;
                n_seen += 1;
            } else {
                seen_extra.push(row.art_id_hash);
            }
        }
    }
    (n_seen + seen_extra.len()) as f64
}
