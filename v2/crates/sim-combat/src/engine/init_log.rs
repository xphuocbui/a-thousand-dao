//! Side initialization, `0.45x` opening cooldowns, logging, and talisman reason reporting.

use std::sync::Arc;

use sim_core::gmath;

use super::{FIRST_ART_OPENING_CD_MULT, Fight};
use crate::types::{
    ArtDef, EffectLimitState, LogKind, LogRow, ModKeyId, Profile, ShieldState, TAG_NONE, WardModel,
    WardState, fnv1a_64_nz,
};

impl Fight {
    /// Initializes runtime state for side `idx` from compiled profile `p`.
    pub fn init_side(&mut self, idx: usize, p: Profile, label: char) {
        self.init_side_arc(idx, Arc::new(p), label);
    }

    /// Initializes runtime state for side `idx` sharing an `Arc<Profile>` without cloning.
    pub fn init_side_arc(&mut self, idx: usize, p: Arc<Profile>, label: char) {
        let u = self.k.u.get(p.realm).copied().unwrap_or(1.0);
        let u_att = u * p.stage_mult;
        let g = self.k.realm_def.get(p.realm).copied().unwrap_or(1.0);
        let hp_max = self.k.health_units * u * p.n_body * self.k.health_mult * g;
        let qi_base = self.k.qi_units * u * p.n_qi;
        let reserve_keep = 1.0 - p.reserved.min(self.k.reserve_cap);
        let max_realm = self.k.max_realm();

        let s = &mut self.sides[idx & 1];
        s.profile = p;
        s.label = label;
        s.idx = idx;
        s.tam_ma = s.profile.tam_ma;
        s.u = u;
        s.u_att = u_att;
        s.g = g;
        s.hp_max = hp_max;
        s.qi_base = qi_base;
        s.reserve_keep = reserve_keep;
        s.hp = hp_max;
        s.qi = qi_base * reserve_keep;

        s.use_live_arts = false;
        s.live_arts.clear();
        s.using_alt_loadout = false;
        let n = s.profile.arts.len();
        s.max_art_slots = if s.profile.max_art_slots > 0 {
            s.profile.max_art_slots
        } else if (s.profile.realm as i32) <= max_realm {
            (n as i32).max(3 + s.profile.realm as i32)
        } else {
            n as i32
        };
        s.ready.clear();
        s.ready.resize(n, 0);
        s.art_soul_ready.clear();
        s.art_soul_ready.resize(n, 0);
        s.charges.clear();
        s.charges.resize(n, 0);
        s.fired.clear();
        s.fired.resize(n, 0);
        s.step.clear();
        s.step.resize(n, 0);
        s.art_stock.clear();
        s.art_stock.resize(n, -1);
        s.tal_extra_fired.clear();
        s.tal_extra_fired.resize(n, 0);
        s.art_removed.clear();
        s.art_removed.resize(n, 0);
        s.art_locked.clear();
        s.art_locked.resize(n, 0);
        s.art_copied.clear();
        s.art_copied.resize(n, 0);
        s.art_half_first_cd.clear();
        s.art_half_first_cd.resize(n, 0);
        s.has_talisman_cleanse = false;
        for i in 0..n {
            let art = &s.profile.arts[i];
            s.charges[i] = art.base.charges;
            s.art_stock[i] = art.base.talisman_stock;
            if art.base.talisman_cleanse_share > 0.0 {
                s.has_talisman_cleanse = true;
            }
        }
        if s.profile.phu_bao.present {
            s.pb_armed = s.profile.phu_bao.armed;
            s.pb_ready_cd_ms = s.profile.phu_bao.ready_cd_ms;
            s.pb_uses_left = if s.pb_armed {
                s.profile.phu_bao.uses_per_fight
            } else {
                0
            };
            s.pb_ready = if s.pb_armed && s.pb_uses_left > 0 {
                s.pb_ready_cd_ms
            } else {
                -1
            };
            if !s.pb_armed {
                let rsn = s.profile.phu_bao.unarmed_reason.clone();
                s.pb_non_fire_reasons.push(rsn.clone());
                s.talisman_non_fire_reasons.push(rsn);
            }
        }
        s.comp_ready.clear();
        s.comp_ready.resize(s.profile.companions.len(), 0);
        s.meters.clear();
        for md in &s.profile.meters {
            s.meters.push(gmath::ms(md.start));
        }
        s.body_bar = s.profile.body_shield * s.hp_max;
        s.has_body_shield = s.profile.body_shield > 0.0;
        s.layer_read_mask = 0;
        s.buffs.reserve(16);
        s.debuffs.reserve(16);
        s.wshields
            .reserve(s.profile.shields.len() + s.profile.wards.len() + 4);
        for sd in &s.profile.shields {
            let left = sd.size * s.qi_base * if sd.pieces != 0 { 1.0 } else { 0.0 };
            let bar_id = s.next_bar_id;
            s.next_bar_id += 1;
            s.wshields.push(ShieldState {
                def: sd.clone(),
                left,
                quiet_since: 0,
                pieces_left: sd.pieces,
                bar_id,
            });
        }
        s.xwards.reserve(s.profile.wards.len());
        for (wi, wd) in s.profile.wards.iter().enumerate() {
            let up = wd.model != WardModel::Cast;
            if wd.shield != 0.0 && wd.model != WardModel::Cast {
                let mut bar = ShieldState::default();
                bar.def.size = wd.shield;
                bar.left = wd.shield * s.qi_base;
                bar.bar_id = s.next_bar_id;
                s.next_bar_id += 1;
                s.wshields.push(bar);
            }
            s.xwards.push(WardState {
                def_idx: wi,
                up,
                until: 0,
                ready: 0,
                bar_id: -1,
                paid_hit: -1,
            });
        }

        if s.profile.n_unique_eids > 0 {
            s.eff_state.clear();
            s.eff_state
                .resize(s.profile.n_unique_eids, EffectLimitState::default());
            s.eff_pulse_n.clear();
            s.eff_pulse_n.resize(s.profile.n_unique_eids, 0.0);
        }
        if !s.profile.counter_defs.is_empty() {
            let nc = s.profile.counter_defs.len();
            s.counters.clear();
            s.counters.resize(nc, 0.0);
            s.counter_times.clear();
            s.counter_times.resize_with(nc, Vec::new);
        }
        s.mods_ver = 0;
        s.live_mask_ver = -1;
        s.has_cur_ev = false;
        s.last_art = -1;
        s.clear_active_states(0);
        if !s.profile.state_start_indices.is_empty() {
            let profile = Arc::clone(&s.profile);
            for &sidx in &profile.state_start_indices {
                s.enter_state(sidx as i32, false, 0, 2);
            }
        } else if s.profile.state_start_idx >= 0 {
            let sidx = s.profile.state_start_idx;
            s.enter_state(sidx, false, 0, 2);
        }
        s.state_since = 0;
        s.stagger_pool = 0.0;
        s.stagger_buckets = [0.0; 4];
        s.in_foe_debuff_read = false;
        s.in_art_speed_deficit_read = false;
        s.in_overcap_res_read = false;
        s.refusals_left = s.profile.refusals;
        s.reflected = false;
        s.crit_meter = 0;
        s.in_more = false;
        s.next_summon_id = 1;
        s.pills_left = if s.profile.has_pill {
            s.profile.pill_count.max(1)
        } else {
            0
        };
        s.belt_pill_used = false;
        s.soul_bar_share = 1.0;
        s.dealt_soul = false;
        s.held_rest_charge = 0.0;
        s.held_rest_active_bonus = 0.0;
        let held_rest_hash = fnv1a_64_nz("held_rest");
        s.held_rest_counter_idx = s
            .profile
            .counter_defs
            .iter()
            .position(|cd| cd.id_hash == held_rest_hash)
            .map_or(-1, |i| i as i32);
        self.refresh_non_rolled_payoff(idx);
    }

    /// Computes opening ready timers including `0.45x` on the fastest non-escape art.
    pub fn open(&mut self, idx: usize) {
        let n_arts = self.side(idx).arts().len();
        let mut min_first = 1e30_f64;
        let mut fastest_idx = n_arts;
        let art_speed_pct = self.side(idx).profile.art_speed_pct;
        let opening_haste_pct = self.side(idx).profile.opening_haste_pct;

        for i in 0..n_arts {
            let art = self.side(idx).arts()[i].clone();
            let locked = self.m(idx, ModKeyId::SpeedLocked, None) > 0.0;
            let hz = if locked {
                1.0
            } else {
                (1.0 + (art_speed_pct
                    + self.m(idx, ModKeyId::ArtSpeed, Some(&art.base.ctx))
                    + art.base.node_speed_pct)
                    / 100.0)
                    .max(0.01)
            };
            let mut cd = (art.base.cd / hz).max(self.k.cooldown_min);
            if art.base.is_talisman && art.base.talisman_cost_cd_mult != 1.0 {
                cd *= art.base.talisman_cost_cd_mult;
            }
            cd = self.maybe_snap_cd(idx, &art, cd);
            let haste = opening_haste_pct + self.m(idx, ModKeyId::OpeningHaste, None);
            let first = (cd / (1.0 + haste / 100.0).max(0.01)).max(self.k.cooldown_min);
            self.sides[idx & 1].ready[i] = gmath::ms(first);
            if art.base.escape <= 0.0 && first < min_first {
                min_first = first;
                fastest_idx = i;
            }
        }
        if fastest_idx < n_arts {
            let open_cd = (min_first * FIRST_ART_OPENING_CD_MULT).max(self.k.cooldown_min);
            self.sides[idx & 1].ready[fastest_idx] = gmath::ms(open_cd);
        }
        let bcd = self.basic_cd(idx);
        self.sides[idx & 1].basic_ready = gmath::ms(bcd);
        let cs_open = (1.0 + self.m(idx, ModKeyId::CompanionSpeed, None) / 100.0).max(0.01);
        let n_comp = self.side(idx).profile.companions.len();
        for j in 0..n_comp {
            let cd = self.side(idx).profile.companions[j].cd;
            self.sides[idx & 1].comp_ready[j] = gmath::ms((cd / cs_open).max(self.k.cooldown_min));
        }
        let hold = self.shield_hold(idx);
        self.sides[idx & 1].body_bar *= hold;
    }

    /// Appends a formatted log row at explicit timestamp `at_t`.
    pub fn log_row_at(
        &mut self,
        at_t: i64,
        kind: LogKind,
        side_idx: usize,
        labels: (&str, &str, Option<char>),
        vals: &[f64],
    ) {
        let (hit_kind, name, other) = labels;
        let mut r = LogRow {
            kind,
            t: at_t,
            side: self.side(side_idx).label,
            other,
            hit_kind: hit_kind.to_owned(),
            name: name.to_owned(),
            v: [0.0; 10],
            nv: 0,
        };
        for &val in vals.iter().take(10) {
            r.v[r.nv] = val;
            r.nv += 1;
        }
        self.log.push(r);
    }

    /// Appends a log row at `self.t`.
    pub fn log_row(
        &mut self,
        kind: LogKind,
        side_idx: usize,
        hit_kind: &str,
        name: &str,
        vals: &[f64],
        other: Option<char>,
    ) {
        let now_t = self.t;
        self.log_row_at(now_t, kind, side_idx, (hit_kind, name, other), vals);
    }

    /// Logs an effect row if logging is enabled.
    pub fn log_effect(&mut self, kind: LogKind, side_idx: usize, eid: &str, vals: &[f64]) {
        if self.log_enabled {
            self.log_row(kind, side_idx, "", eid, vals, None);
        }
    }

    /// Computes rhythm state (`0` neutral, `1` pressing, `2` composed).
    #[must_use]
    pub fn rhythm_state_of(&self, side_idx: usize) -> i8 {
        if self.is_composed(side_idx) {
            return 2;
        }
        let s = self.side(side_idx);
        let moved = s.t_move >= 0 && (self.t - s.t_move < self.k.pressing_after_ms);
        if self.stance_is_pressing(side_idx) || moved {
            1
        } else {
            0
        }
    }

    /// Emits a rhythm transition log row (strictly log-only).
    pub fn maybe_log_rhythm(&mut self, side_idx: usize) {
        if !self.log_enabled {
            return;
        }
        let cur = self.rhythm_state_of(side_idx);
        let prev = self.side(side_idx).last_rhythm_state;
        if cur == prev {
            return;
        }
        self.sides[side_idx & 1].last_rhythm_state = cur;
        if prev < 0 && cur == 0 {
            return;
        }
        let mut log_t = self.t;
        let s = self.side(side_idx);
        if cur == 2 && !self.stance_is_composed(side_idx) {
            let thresh = s.t_act.max(0) + self.k.composed_after_ms;
            if thresh < log_t {
                log_t = thresh;
            }
        } else if prev == 1 && cur == 0 && s.t_move >= 0 {
            let thresh = s.t_move + self.k.pressing_after_ms;
            if thresh < log_t && thresh >= s.state_since {
                log_t = thresh;
            }
        }
        let state_name = match cur {
            2 => "composed",
            1 => "pressing",
            _ => "neutral",
        };
        let prev_v = if prev < 0 { 0.0 } else { f64::from(prev) };
        self.log_row_at(
            log_t,
            LogKind::Rhythm,
            side_idx,
            ("", state_name, None),
            &[f64::from(cur), prev_v],
        );
    }

    /// Records a log-only art miss/refusal summary entry.
    pub fn record_art_miss(&mut self, side_idx: usize, art: &ArtDef, reason: &str) {
        if !self.log_enabled {
            return;
        }
        let now_t = self.t;
        let art_id = art.base.id.clone();
        let reason_s = reason.to_owned();
        let s = &mut self.sides[side_idx & 1];
        let entry = match s.art_misses.get_mut(&art_id) {
            Some(e) => e,
            None => {
                s.art_misses.insert(
                    art_id.clone(),
                    crate::types::ArtMissEntry {
                        art_id: art_id.clone(),
                        ..crate::types::ArtMissEntry::default()
                    },
                );
                match s.art_misses.get_mut(&art_id) {
                    Some(e) => e,
                    None => return,
                }
            }
        };
        let cnt = entry.by_reason.get(&reason_s).copied().unwrap_or(0) + 1;
        entry.by_reason.insert(reason_s.clone(), cnt);
        if entry.first_t_ms < 0 {
            entry.first_t_ms = now_t;
            entry.first_reason = reason_s.clone();
        }
        let tr = match self.art_miss_track[side_idx & 1].get_mut(&art_id) {
            Some(t) => t,
            None => {
                self.art_miss_track[side_idx & 1]
                    .insert(art_id.clone(), super::ArtMissTrack::default());
                match self.art_miss_track[side_idx & 1].get_mut(&art_id) {
                    Some(t) => t,
                    None => return,
                }
            }
        };
        const MAX_MISS_ROWS_PER_ART: i32 = 6;
        let reason_changed = tr.last_reason != reason_s;
        if cnt == 1 || (reason_changed && tr.emitted < MAX_MISS_ROWS_PER_ART) {
            tr.last_reason = reason_s.clone();
            tr.emitted += 1;
            self.log_row(
                LogKind::Miss,
                side_idx,
                reason,
                &art_id,
                &[f64::from(cnt)],
                None,
            );
        }
    }

    /// Populates post-fight reasons for unused Phù Bảo and slotted talismans.
    pub fn finalize_talisman_reasons(&mut self, side_idx: usize) {
        let pb_reason = {
            let s = self.side(side_idx);
            if s.profile.phu_bao.present && s.pb_charges_used == 0 {
                if !s.pb_armed {
                    Some(s.profile.phu_bao.unarmed_reason.clone())
                } else if s.pb_non_fire_reasons.is_empty() {
                    if s.pb_ready >= 0 && self.t < s.pb_ready {
                        Some("Readiness timer not elapsed".to_owned())
                    } else {
                        Some("Guard not met".to_owned())
                    }
                } else {
                    None
                }
            } else {
                None
            }
        };
        if let Some(rsn) = pb_reason {
            self.record_pb_reason(side_idx, &rsn);
        }

        let mut reasons: Vec<String> = Vec::new();
        {
            let s = self.side(side_idx);
            for (i, art) in s.arts().iter().enumerate() {
                if !art.base.is_talisman {
                    continue;
                }
                let stock_left = s.art_stock.get(i).copied().unwrap_or(-1);
                let fired = s.fired.get(i).copied().unwrap_or(0)
                    + s.tal_extra_fired.get(i).copied().unwrap_or(0);
                if art.base.talisman_stock == 0 || stock_left == 0 {
                    reasons.push("Stock exhausted".to_owned());
                } else if fired == 0 {
                    let rsn = if self.t < s.ready.get(i).copied().unwrap_or(0) {
                        "Readiness timer not elapsed"
                    } else {
                        let mut curse_blk = (self.k.sid_sleep >= 0 && s.st(self.k.sid_sleep) > 0.0)
                            || (self.k.sid_charmed >= 0 && s.st(self.k.sid_charmed) > 0.0);
                        if !curse_blk
                            && !art.base.tags.is_empty()
                            && self.k.sid_silence >= 0
                            && s.st(self.k.sid_silence) > 0.0
                        {
                            let sil = &s.sts[self.k.sid_silence as usize];
                            if !sil.has_tag
                                || sil.tag == TAG_NONE
                                || art.base.tags.contains(&sil.tag)
                            {
                                curse_blk = true;
                            }
                        }
                        if curse_blk {
                            "Blocked by Curse (Silence / Charmed / Sleep)"
                        } else {
                            "Guard not met"
                        }
                    };
                    reasons.push(rsn.to_owned());
                }
            }
        }
        for rsn in reasons {
            Self::add_unique_reason(
                &mut self.sides[side_idx & 1].talisman_non_fire_reasons,
                &rsn,
            );
        }
    }
}
