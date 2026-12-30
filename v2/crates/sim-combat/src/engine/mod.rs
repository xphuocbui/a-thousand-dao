//! Deterministic combat fight engine ported from `native/fight_core/src/fight_engine.hpp`.

pub mod act;
pub mod act_fire;
pub mod act_pay;
pub mod clock_helpers;
pub mod clock_moves;
pub mod defeat;
pub mod hit;
pub mod hit_defend;
pub mod hit_dot_soul;
pub mod init_log;
pub mod pulse;
pub mod state_math;
pub mod state_ops;
pub mod statuses;
pub mod statuses_cleanse;
pub mod talismans_pb;

use std::sync::Arc;

use sim_core::{GodotPcg32, OrdMap};

use crate::types::{
    Constants, Context, EventId, FightOptions, FightResult, HitKind, MAX_LAYERS, ModKeyId, Profile,
    Side, SideEnd, StackBatch, TAG_NONE, WardModel,
};

/// Opening cooldown multiplier applied to each fighter's fastest active non-escape art.
pub const FIRST_ART_OPENING_CD_MULT: f64 = 0.45;

/// Per-art miss-row dedup tracker populated only when `log_enabled` is true.
#[derive(Debug, Default, Clone)]
pub struct ArtMissTrack {
    pub last_reason: String,
    pub emitted: i32,
}

/// Scratch entry for Option B DoT grouping inside [`Fight::pulse`].
#[derive(Debug, Default, Clone, Copy)]
pub struct DotGroupScratch {
    pub src_idx: usize,
    pub el: usize,
    pub c: f64,
    pub power: f64,
}

/// Scratch batch link for Option B DoT grouping.
#[derive(Debug, Default, Clone, Copy)]
pub struct DotBatchRef {
    pub id: u64,
    pub group_idx: usize,
}

/// Reusable pure-Rust fight workspace matching `fc::Fight`.
pub struct Fight {
    pub k: Arc<Constants>,
    pub sides: [Side; 2],
    pub t: i64,
    pub rng: GodotPcg32,
    pub rng_draws: u64,
    pub hit_id: i64,
    pub depth: i32,
    pub ev_count: i64,
    pub fx: bool,
    pub no_heal: bool,
    pub fixed_order: bool,
    pub log_enabled: bool,
    pub track_telemetry: bool,
    pub tags: Vec<i32>,
    pub last_dmg_layer: [i32; 2],
    pub loadout_gen: [u32; 2],
    pub art_miss_track: [OrdMap<String, ArtMissTrack>; 2],
    pub log: Vec<crate::types::LogRow>,
    pub dot_groups_scratch: Vec<DotGroupScratch>,
    pub dot_batch_refs_scratch: Vec<DotBatchRef>,
}

/// Convenience one-shot entrypoint running a single fight to completion.
#[must_use]
pub fn run_fight(
    pa: &Profile,
    pb: &Profile,
    k: &Constants,
    seed: u64,
    opt: &FightOptions,
) -> FightResult {
    run_fight_arc(pa, pb, &Arc::new(k.clone()), seed, opt)
}

/// Convenience one-shot entrypoint sharing an existing `Arc<Constants>` without cloning.
#[must_use]
pub fn run_fight_arc(
    pa: &Profile,
    pb: &Profile,
    k: &Arc<Constants>,
    seed: u64,
    opt: &FightOptions,
) -> FightResult {
    let mut f = Fight::new_arc(Arc::clone(k));
    f.init(pa, pb, seed, opt);
    f.run()
}

impl Fight {
    /// Creates a reusable fight workspace bound to immutable `k`.
    #[must_use]
    pub fn new(k: Constants) -> Self {
        Self::new_arc(Arc::new(k))
    }

    /// Creates a reusable fight workspace sharing an `Arc<Constants>`.
    #[must_use]
    pub fn new_arc(k: Arc<Constants>) -> Self {
        Self {
            k,
            sides: [Side::default(), Side::default()],
            t: 0,
            rng: GodotPcg32::from_seed(0),
            rng_draws: 0,
            hit_id: 0,
            depth: 0,
            ev_count: 0,
            fx: false,
            no_heal: false,
            fixed_order: false,
            log_enabled: false,
            track_telemetry: false,
            tags: Vec::new(),
            last_dmg_layer: [-1, -1],
            loadout_gen: [0, 0],
            art_miss_track: [OrdMap::new(), OrdMap::new()],
            log: Vec::new(),
            dot_groups_scratch: Vec::with_capacity(32),
            dot_batch_refs_scratch: Vec::with_capacity(32),
        }
    }

    /// Borrows fighter side `idx` (`0 = A`, `1 = B`).
    #[inline]
    #[must_use]
    pub fn side(&self, idx: usize) -> &Side {
        &self.sides[idx & 1]
    }

    /// Mutably borrows fighter side `idx` (`0 = A`, `1 = B`).
    #[inline]
    pub fn side_mut(&mut self, idx: usize) -> &mut Side {
        &mut self.sides[idx & 1]
    }

    /// Initializes the workspace for a new fight between `pa` and `pb`.
    pub fn init(&mut self, pa: &Profile, pb: &Profile, seed: u64, opt: &FightOptions) {
        self.init_arc(Arc::new(pa.clone()), Arc::new(pb.clone()), seed, opt);
    }

    /// Initializes the workspace sharing `Arc<Profile>` handles without deep-cloning profiles.
    pub fn init_arc(&mut self, pa: Arc<Profile>, pb: Arc<Profile>, seed: u64, opt: &FightOptions) {
        self.sides[0].reset();
        self.sides[1].reset();
        self.t = 0;
        self.hit_id = 0;
        self.depth = 0;
        self.ev_count = 0;
        self.last_dmg_layer = [-1, -1];
        self.loadout_gen = [0, 0];
        self.art_miss_track[0].clear();
        self.art_miss_track[1].clear();
        self.log.clear();

        self.rng = GodotPcg32::from_seed(seed);
        self.rng_draws = 0;
        self.fixed_order = opt.fixed_order;
        self.log_enabled = opt.log_enabled;
        self.track_telemetry = opt.track_telemetry;
        self.no_heal = opt.setup.no_heal;
        self.tags.clone_from(&opt.setup.tags);

        self.fx = !pa.effects.is_empty()
            || !pb.effects.is_empty()
            || pa.has_art_guards
            || pb.has_art_guards
            || pa.has_art_steps_or_empower
            || pb.has_art_steps_or_empower
            || pa.has_art_movements
            || pb.has_art_movements
            || pa.has_phu_bao_conds
            || pb.has_phu_bao_conds;

        self.init_side_arc(0, pa, 'A');
        self.init_side_arc(1, pb, 'B');
        self.open(0);
        self.open(1);

        let h_share = if opt.setup.start_health_share.is_finite() {
            opt.setup.start_health_share.clamp(0.0, 1.0)
        } else {
            1.0
        };
        let q_share = if opt.setup.start_qi_share.is_finite() {
            opt.setup.start_qi_share.clamp(0.0, 1.0)
        } else {
            1.0
        };
        if h_share != 1.0 || q_share != 1.0 {
            let hp_max = self.sides[0].hp_max;
            let q_use = self.qi_use(0);
            self.sides[0].hp = hp_max * h_share;
            self.sides[0].qi = q_use * q_share;
        }
    }

    /// Executes the main fight loop until flight, down, or `time_limit_ms`.
    pub fn run(&mut self) -> FightResult {
        let pulse_step = self.k.pulse_ms.max(1);
        let mut next_pulse = pulse_step;
        let limit = self.k.time_limit_ms;
        if self.fx {
            let start_ev = Context::default();
            self.fire_event(0, EventId::FightStart, start_ev);
            self.fire_event(1, EventId::FightStart, start_ev);
        }
        if self.log_enabled {
            self.maybe_log_rhythm(0);
            self.maybe_log_rhythm(1);
        }
        loop {
            let mut tn = next_pulse;
            tn = self.earliest(0, tn);
            tn = self.earliest(1, tn);
            if tn > limit {
                break;
            }
            self.t = tn;
            if self.t >= next_pulse {
                if self.a_first() {
                    self.pulse(0);
                    self.pulse(1);
                } else {
                    self.pulse(1);
                    self.pulse(0);
                }
                if self.log_enabled {
                    self.maybe_log_rhythm(0);
                    self.maybe_log_rhythm(1);
                }
                next_pulse = next_pulse.saturating_add(pulse_step);
            }
            if self.a_first() {
                self.act(0);
                self.act(1);
            } else {
                self.act(1);
                self.act(0);
            }
            if self.log_enabled {
                self.maybe_log_rhythm(0);
                self.maybe_log_rhythm(1);
            }
            self.escape_rolls();
            for idx in 0..2 {
                if self.sides[idx].dry_at_ms < 0 {
                    let qm = self.qi_max(idx);
                    if self.sides[idx].qi < 0.05 * qm {
                        self.sides[idx].dry_at_ms = self.t;
                    }
                }
            }
            if self.sides[0].fled {
                self.check_pb_interrupt(0);
            }
            if self.sides[1].fled {
                self.check_pb_interrupt(1);
            }
            if self.sides[0].fled || self.sides[1].fled {
                break;
            }
            self.defeat_check();
            if self.sides[0].down {
                self.check_pb_interrupt(0);
            }
            if self.sides[1].down {
                self.check_pb_interrupt(1);
            }
            if self.sides[0].down || self.sides[1].down {
                break;
            }
        }
        self.finalize_talisman_reasons(0);
        self.finalize_talisman_reasons(1);
        self.result()
    }

    /// Returns `true` when `side_idx` has any always-on or live modifiers.
    #[must_use]
    pub fn has_mods(&self, side_idx: usize) -> bool {
        let s = self.side(side_idx);
        s.profile.has_any_always
            || !s.temp_mods.is_empty()
            || !s.banked.is_empty()
            || s.state_idx >= 0
    }

    /// Fast bitmask check indicating whether `key` may contribute a non-zero modifier.
    #[must_use]
    pub fn may_mod(&mut self, side_idx: usize, key: ModKeyId) -> bool {
        let ki = key as usize;
        let w = ki >> 6;
        let bit = 1_u64 << (ki & 63);
        let s = self.side_mut(side_idx);
        if (s.profile.always_mask[w] & bit) != 0 {
            return true;
        }
        if s.temp_mods.is_empty() && s.banked.is_empty() && s.state_idx < 0 {
            return false;
        }
        s.refresh_live_mask();
        (s.live_mask[w] & bit) != 0
    }

    /// Reads the folded modifier value for `key` on `side_idx`.
    pub fn m(&mut self, side_idx: usize, key: ModKeyId, ctx: Option<&Context>) -> f64 {
        let ki = key as usize;
        let w = ki >> 6;
        let bit = 1_u64 << (ki & 63);
        let (
            has_always,
            has_live,
            has_full_set_bonus,
            all_unfilt_fixed,
            unfilt_sum,
            all_fixed,
            null_sum,
        ) = {
            let s = self.side_mut(side_idx);
            let ha = (s.profile.always_mask[w] & bit) != 0;
            let hl = if !s.temp_mods.is_empty() || !s.banked.is_empty() || s.state_idx >= 0 {
                s.refresh_live_mask();
                (s.live_mask[w] & bit) != 0
            } else {
                false
            };
            let sp = s.profile.always_splits[ki];
            (
                ha,
                hl,
                s.profile.has_full_set_bonus,
                sp.all_unfiltered_fixed,
                sp.unfiltered_sum,
                sp.all_fixed,
                sp.null_ctx_sum,
            )
        };
        if !has_always {
            return if has_live {
                crate::effects::mod_value(self, side_idx, key, ctx)
            } else {
                0.0
            };
        }
        if !has_live
            && (key == ModKeyId::DisableFullSet
                || !has_full_set_bonus
                || !self.may_mod(side_idx, ModKeyId::DisableFullSet))
        {
            if all_unfilt_fixed {
                return unfilt_sum;
            }
            if ctx.is_none() && all_fixed {
                return null_sum;
            }
        }
        crate::effects::mod_value(self, side_idx, key, ctx)
    }

    /// Returns `true` when `side_idx` registers at least one listener for `ev_id`.
    #[must_use]
    pub fn listens(&self, side_idx: usize, ev_id: EventId) -> bool {
        (self.side(side_idx).profile.listener_mask & (1_u64 << (ev_id as u32))) != 0
    }

    /// Dispatches `ev_id` on `side_idx` if any listener exists.
    pub fn fire_event(&mut self, side_idx: usize, ev_id: EventId, ev: Context) {
        if self.listens(side_idx, ev_id) {
            crate::effects::fire(self, side_idx, ev_id, &ev);
        }
    }

    /// Draws one Godot-exact `randf()` sample and increments [`Self::rng_draws`].
    #[inline]
    pub fn roll_randf(&mut self) -> f64 {
        self.rng_draws = self.rng_draws.saturating_add(1);
        f64::from(self.rng.randf())
    }

    /// Determines turn/pulse side ordering (`randf() < 0.5` when `!fixed_order`).
    pub fn a_first(&mut self) -> bool {
        if self.fixed_order {
            return true;
        }
        self.roll_randf() < 0.5
    }

    /// Computes the combined offence multiplier from a 5-layer array.
    #[must_use]
    pub fn m_of(&self, x: &[f64; MAX_LAYERS], seal: i32) -> f64 {
        let mut prod = 1.0;
        for (i, &val) in x.iter().enumerate() {
            let mut xi = val;
            if i == 0 && xi > self.k.l1_soft[0] {
                xi = self.k.l1_soft[0] + self.k.l1_soft[1] * (xi - self.k.l1_soft[0]);
            }
            if seal >= 0 && i >= 1 && i as i32 == seal {
                xi = 0.0;
            }
            prod *= 1.0 + xi.min(self.k.layer_caps[i]) / 100.0;
        }
        prod
    }

    /// Returns `true` if a talisman-marked debuff batch is locked by `MK_TALISMAN_FAST`.
    pub fn held_fast(&mut self, x: &StackBatch) -> bool {
        if x.mark != self.k.tag_talisman {
            return false;
        }
        self.has_mods(x.src_idx) && self.m(x.src_idx, ModKeyId::TalismanFast, None) > 0.0
    }

    /// Maps a damage type index to its deciding layer code (`0` phys, `1` elem, `2` soul).
    #[must_use]
    pub const fn layer_of(k: &Constants, dtype: i32) -> i32 {
        if dtype == k.dt_phys {
            0
        } else if dtype == k.dt_soul {
            2
        } else {
            1
        }
    }

    /// Records the last damaging layer received by `target_idx`.
    pub fn note_dmg(&mut self, target_idx: usize, layer: i32) {
        self.last_dmg_layer[target_idx & 1] = layer;
    }

    /// Fires `EV_WOUNDED`/`EV_BROKEN` the first time a side crosses `broken_threshold`.
    pub fn check_cross(&mut self, side_idx: usize, ev: &Context) {
        let s = self.side(side_idx);
        if s.crossed || s.hp > self.k.broken_threshold * s.hp_max {
            return;
        }
        self.sides[side_idx & 1].crossed = true;
        if self.fx {
            self.fire_event(side_idx, EventId::Wounded, *ev);
            self.fire_event(1 - side_idx, EventId::Broken, *ev);
        }
    }

    /// Returns the tag ID associated with `hk`.
    #[must_use]
    pub fn hit_kind_tag(&self, hk: HitKind) -> i32 {
        match hk {
            HitKind::Art => self.k.tag_art,
            HitKind::Basic => self.k.tag_basic,
            HitKind::Companion => self.k.tag_companion,
            HitKind::Trigger => self.k.tag_trigger,
            HitKind::PhuBao => TAG_NONE,
        }
    }

    /// Finds the earliest scheduled timestamp on `side_idx` strictly up to `tn`.
    #[must_use]
    pub fn earliest(&self, side_idx: usize, mut tn: i64) -> i64 {
        let s = self.side(side_idx);
        if s.channel_until >= self.t && s.channel_until < tn {
            tn = s.channel_until;
        }
        if s.window_on {
            if s.window_next >= self.t && s.window_next < tn {
                tn = s.window_next;
            }
            return tn;
        }
        for (i, &r) in s.ready.iter().enumerate() {
            if s.art_removed.get(i).copied().unwrap_or(0) != 0
                || s.art_stock.get(i).copied().unwrap_or(-1) == 0
            {
                continue;
            }
            if r > self.t && r < tn {
                tn = r;
            }
        }
        if s.basic_ready >= self.t && s.basic_ready < tn {
            tn = s.basic_ready;
        }
        for &c in &s.comp_ready {
            if c > self.t && c < tn {
                tn = c;
            }
        }
        for sm in &s.summons {
            if sm.next_ms > self.t && sm.next_ms < sm.until_ms && sm.next_ms < tn {
                tn = sm.next_ms;
            }
        }
        for xw in &s.xwards {
            if let Some(w) = s.profile.wards.get(xw.def_idx)
                && w.model == WardModel::Cast
            {
                if xw.up {
                    if xw.until > self.t && xw.until < tn {
                        tn = xw.until;
                    }
                } else if xw.ready > self.t && xw.ready < tn {
                    tn = xw.ready;
                }
            }
        }
        if s.pb_windup_until >= self.t && s.pb_windup_until < tn {
            tn = s.pb_windup_until;
        } else if s.pb_windup_until < 0
            && s.pb_ready > self.t
            && s.pb_uses_left > 0
            && s.pb_ready < tn
        {
            tn = s.pb_ready;
        }
        tn
    }

    /// Builds the final [`FightResult`] (exact port of `fc::Fight::result`).
    #[must_use]
    pub fn result(&mut self) -> FightResult {
        let a_fled = self.sides[0].fled;
        let b_fled = self.sides[1].fled;
        let a_down = self.sides[0].down;
        let b_down = self.sides[1].down;
        let a_hp = self.sides[0].hp;
        let b_hp = self.sides[1].hp;

        let mut timed_out = false;
        let (winner, ending) = if a_fled || b_fled {
            if a_fled && !b_fled && b_hp <= 0.0 {
                (0, 0)
            } else if b_fled && !a_fled && a_hp <= 0.0 {
                (1, 0)
            } else {
                (2, 2)
            }
        } else if a_down && b_down {
            (2, 1)
        } else if b_down {
            (0, 0)
        } else if a_down {
            (1, 0)
        } else {
            timed_out = true;
            (2, 1)
        };
        let fled_side = if a_fled && b_fled {
            3
        } else if a_fled {
            1
        } else if b_fled {
            2
        } else {
            0
        };
        let deciding_layer = if ending == 0 {
            if winner == 0 {
                self.last_dmg_layer[1]
            } else {
                self.last_dmg_layer[0]
            }
        } else {
            -1
        };
        let a_end = self.build_side_end(0);
        let b_end = self.build_side_end(1);
        FightResult {
            winner,
            ending,
            timed_out,
            fled_side,
            t_ms: self.t,
            deciding_layer,
            log: if self.log_enabled {
                self.log.clone()
            } else {
                Vec::new()
            },
            a_end,
            b_end,
            rng_state_end: self.rng.state(),
            rng_draws: self.rng_draws,
        }
    }

    fn build_side_end(&mut self, idx: usize) -> SideEnd {
        let q_max = self.qi_max(idx);
        let s = self.side(idx);
        let mut meters = OrdMap::new();
        for (i, md) in s.profile.meters.iter().enumerate() {
            if let Some(&mv) = s.meters.get(i) {
                meters.insert(md.id.clone(), mv as f64 / 1000.0);
            }
        }
        SideEnd {
            hp: s.hp,
            hp_max: s.hp_max,
            qi: s.qi,
            qi_max: q_max,
            qi_base: s.qi_base,
            dealt: s.dealt,
            spent: s.spent,
            fat: s.fat,
            healed: s.healed,
            ward_paid: s.ward_paid,
            dry_at_ms: s.dry_at_ms,
            fired: s.fired.clone(),
            down: s.down,
            fled: s.fled,
            crossed: s.crossed,
            pb_charges_used: s.pb_charges_used,
            pb_blood_hp_paid: s.pb_blood_hp_paid,
            meters,
            talisman_usages: s.collect_talisman_usages(),
            talisman_non_fire_reasons: s.talisman_non_fire_reasons.clone(),
            life_cost_years: s.life_cost_years,
            last_seen_foe_art_id: s.last_seen_foe_art_id.clone(),
            art_misses: if self.log_enabled {
                s.art_misses.clone()
            } else {
                OrdMap::new()
            },
        }
    }
}
