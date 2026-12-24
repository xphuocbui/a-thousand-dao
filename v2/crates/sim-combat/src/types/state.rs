//! Per-fighter mutable runtime state ([Side]).

use sim_core::OrdMap;

use super::art::ArtDef;
use super::enums::{EMPTY_STR_HASH, MAXEL, MAXST, NBK, NDK};
use super::expr::{Context, LastActWindowSpec, NextCostEntry, ProtectRule};
use super::profile::Profile;
use super::state_sub::{
    ArtMissEntry, Banked, EffectLimitState, ExtraCounter, FireLogEntry, LossLogEntry, ShieldState,
    StackBatch, StatusState, SummonState, TalShieldState, TalismanUsageRecord, TempMod, TimedTag,
    WardState,
};

/// Maximum simultaneously active stances on one side.
pub const MAX_ACTIVE_STATES: usize = 4;

/// Mutable per-fighter runtime state inside a [`crate::engine::Fight`].
#[derive(Debug, Clone)]
pub struct Side {
    pub profile: Profile,
    pub label: char,
    pub idx: usize,
    pub u: f64,
    pub u_att: f64,
    pub g: f64,
    pub hp_max: f64,
    pub qi_base: f64,
    pub hp: f64,
    pub qi: f64,
    pub reserve_keep: f64,
    pub ready: Vec<i64>,
    pub charges: Vec<i32>,
    pub fired: Vec<i32>,
    pub step: Vec<i32>,
    pub use_live_arts: bool,
    pub live_arts: Vec<ArtDef>,
    pub art_removed: Vec<u8>,
    pub art_locked: Vec<u8>,
    pub art_copied: Vec<u8>,
    pub art_half_first_cd: Vec<u8>,
    pub using_alt_loadout: bool,
    pub max_art_slots: i32,
    pub last_seen_foe_art_id: String,
    pub ground_tags: Vec<TimedTag>,
    pub deferred_hp_cost: f64,
    pub deferred_hp_blood: bool,
    pub art_stock: Vec<i32>,
    pub tal_extra_fired: Vec<i32>,
    pub pre_swap_talisman_usages: Vec<TalismanUsageRecord>,
    pub tal_shields: Vec<TalShieldState>,
    pub next_tal_shield_uid: u64,
    pub has_talisman_cleanse: bool,
    pub status_seq: i64,
    pub next_status_uid: u64,
    pub next_status_timer_id: u64,
    pub pb_armed: bool,
    pub pb_ready_cd_ms: i64,
    pub pb_uses_left: i32,
    pub pb_ready: i64,
    pub pb_windup_until: i64,
    pub pb_charges_used: i32,
    pub pb_blood_hp_paid: f64,
    pub pb_non_fire_reasons: Vec<String>,
    pub talisman_non_fire_reasons: Vec<String>,
    pub basic_ready: i64,
    pub comp_ready: Vec<i64>,
    pub down: bool,
    pub fled: bool,
    pub crossed: bool,
    pub body_bar: f64,
    pub sward: f64,
    pub sward_peak: f64,
    pub wshields: Vec<ShieldState>,
    pub xwards: Vec<WardState>,
    pub next_bar_id: i32,
    pub next_batch_id: u64,
    pub buffs: Vec<StackBatch>,
    pub debuffs: Vec<StackBatch>,
    pub sts: Vec<StatusState>,
    pub order: [i32; MAXST],
    pub n_order: usize,
    pub lockouts: [i64; MAXST],
    pub lockout_mask: u64,
    pub tam_ma: f64,
    pub ts_spent: f64,
    pub soul_ready: i64,
    pub dealt: f64,
    pub direct_dmg: f64,
    pub trig_dmg: f64,
    pub trig_count: i32,
    pub decoys: i32,
    pub avoided: i32,
    pub spent: f64,
    pub qi_spent_pulse: f64,
    pub hesitate_count: i32,
    pub fat: f64,
    pub healed: f64,
    pub ward_paid: f64,
    pub last_cost: f64,
    pub hp_paid: f64,
    pub dry_at_ms: i64,
    pub channel_until: i64,
    pub channel_e: f64,
    pub t_act: i64,
    pub t_move: i64,
    pub last_hit_t: i64,
    pub last_rhythm_state: i8,
    pub art_misses: OrdMap<String, ArtMissEntry>,
    pub pill_used: bool,
    pub pills_left: i32,
    pub pill_doubled: bool,
    pub belt_pill_used: bool,
    pub soul_bar_share: f64,
    pub dealt_soul: bool,
    pub has_non_rolled_payoff: bool,
    pub held_rest_counter_idx: i32,
    pub held_rest_charge: f64,
    pub held_rest_active_bonus: f64,
    pub life_cost_years: f64,
    pub meters: Vec<i64>,
    pub window_on: bool,
    pub window_until: i64,
    pub window_next: i64,
    pub window_every: i64,
    pub window_spec: LastActWindowSpec,
    pub window_used: bool,
    pub loss_log: Vec<LossLogEntry>,
    pub loss_prev_hp: f64,
    pub loss_prev_qi: f64,
    pub has_loss_prev: bool,
    pub next_cost: Vec<NextCostEntry>,
    pub nc_idx: i32,
    pub soul_charges: Vec<i64>,
    pub curse_charges: Vec<i64>,
    pub protect: [ProtectRule; MAXEL],
    pub bc: [f64; NBK],
    pub bc_ok: bool,
    pub dc: [f64; NDK],
    pub dc_ok: bool,
    pub eff_state: Vec<EffectLimitState>,
    pub eff_pulse_n: Vec<f64>,
    pub temp_mods: Vec<TempMod>,
    pub banked: Vec<Banked>,
    pub counters: Vec<f64>,
    pub counter_times: Vec<Vec<i64>>,
    pub extra_counters: Vec<ExtraCounter>,
    pub fire_log: Vec<FireLogEntry>,
    pub has_cur_ev: bool,
    pub cur_ev: Context,
    pub last_art: i32,
    pub state_idx: i32,
    pub state_hash: u64,
    pub state_since: i64,
    pub active_states: [i32; MAX_ACTIVE_STATES],
    pub n_active_states: usize,
    pub active_states_mask: u64,
    pub stagger_pool: f64,
    pub stagger_buckets: [f64; 4],
    pub in_foe_debuff_read: bool,
    pub in_art_speed_deficit_read: bool,
    pub in_overcap_res_read: bool,
    pub delays: Vec<i64>,
    pub summons: Vec<SummonState>,
    pub next_summon_id: u64,
    pub refusals_left: i32,
    pub reflected: bool,
    pub crit_meter: i64,
    pub in_more: bool,
    pub has_body_shield: bool,
    pub layer_read_mask: u8,
    pub art_soul_ready: Vec<i64>,
    pub mods_ver: i64,
    pub live_mask_ver: i64,
    pub live_mask: [u64; 2],
    pub clipped: OrdMap<String, i32>,
    pub engine_counts: OrdMap<String, i32>,
    pub effect_counts: OrdMap<String, i32>,
}

impl Default for Side {
    fn default() -> Self {
        Self {
            profile: Profile::default(),
            label: 'A',
            idx: 0,
            u: 0.0,
            u_att: 0.0,
            g: 0.0,
            hp_max: 0.0,
            qi_base: 0.0,
            hp: 0.0,
            qi: 0.0,
            reserve_keep: 1.0,
            ready: Vec::new(),
            charges: Vec::new(),
            fired: Vec::new(),
            step: Vec::new(),
            use_live_arts: false,
            live_arts: Vec::new(),
            art_removed: Vec::new(),
            art_locked: Vec::new(),
            art_copied: Vec::new(),
            art_half_first_cd: Vec::new(),
            using_alt_loadout: false,
            max_art_slots: 0,
            last_seen_foe_art_id: String::new(),
            ground_tags: Vec::new(),
            deferred_hp_cost: 0.0,
            deferred_hp_blood: false,
            art_stock: Vec::new(),
            tal_extra_fired: Vec::new(),
            pre_swap_talisman_usages: Vec::new(),
            tal_shields: Vec::new(),
            next_tal_shield_uid: 1,
            has_talisman_cleanse: false,
            status_seq: 0,
            next_status_uid: 1,
            next_status_timer_id: 1,
            pb_armed: false,
            pb_ready_cd_ms: 0,
            pb_uses_left: 0,
            pb_ready: -1,
            pb_windup_until: -1,
            pb_charges_used: 0,
            pb_blood_hp_paid: 0.0,
            pb_non_fire_reasons: Vec::new(),
            talisman_non_fire_reasons: Vec::new(),
            basic_ready: 0,
            comp_ready: Vec::new(),
            down: false,
            fled: false,
            crossed: false,
            body_bar: 0.0,
            sward: 0.0,
            sward_peak: 0.0,
            wshields: Vec::new(),
            xwards: Vec::new(),
            next_bar_id: 1,
            next_batch_id: 1,
            buffs: Vec::new(),
            debuffs: Vec::new(),
            sts: vec![StatusState::default(); MAXST],
            order: [-1; MAXST],
            n_order: 0,
            lockouts: [-1; MAXST],
            lockout_mask: 0,
            tam_ma: 0.0,
            ts_spent: 0.0,
            soul_ready: 0,
            dealt: 0.0,
            direct_dmg: 0.0,
            trig_dmg: 0.0,
            trig_count: 0,
            decoys: 0,
            avoided: 0,
            spent: 0.0,
            qi_spent_pulse: 0.0,
            hesitate_count: 0,
            fat: 0.0,
            healed: 0.0,
            ward_paid: 0.0,
            last_cost: 0.0,
            hp_paid: 0.0,
            dry_at_ms: -1,
            channel_until: -1,
            channel_e: 0.0,
            t_act: -1,
            t_move: -1,
            last_hit_t: 0,
            last_rhythm_state: -1,
            art_misses: OrdMap::new(),
            pill_used: false,
            pills_left: 0,
            pill_doubled: false,
            belt_pill_used: false,
            soul_bar_share: 1.0,
            dealt_soul: false,
            has_non_rolled_payoff: false,
            held_rest_counter_idx: -1,
            held_rest_charge: 0.0,
            held_rest_active_bonus: 0.0,
            life_cost_years: 0.0,
            meters: Vec::new(),
            window_on: false,
            window_until: 0,
            window_next: 0,
            window_every: 0,
            window_spec: LastActWindowSpec::default(),
            window_used: false,
            loss_log: Vec::new(),
            loss_prev_hp: 0.0,
            loss_prev_qi: 0.0,
            has_loss_prev: false,
            next_cost: Vec::new(),
            nc_idx: -1,
            soul_charges: Vec::new(),
            curse_charges: Vec::new(),
            protect: [ProtectRule::default(); MAXEL],
            bc: [0.0; NBK],
            bc_ok: false,
            dc: [0.0; NDK],
            dc_ok: false,
            eff_state: Vec::new(),
            eff_pulse_n: Vec::new(),
            temp_mods: Vec::new(),
            banked: Vec::new(),
            counters: Vec::new(),
            counter_times: Vec::new(),
            extra_counters: Vec::new(),
            fire_log: Vec::new(),
            has_cur_ev: false,
            cur_ev: Context::default(),
            last_art: -1,
            state_idx: -1,
            state_hash: EMPTY_STR_HASH,
            state_since: 0,
            active_states: [-1; MAX_ACTIVE_STATES],
            n_active_states: 0,
            active_states_mask: 0,
            stagger_pool: 0.0,
            stagger_buckets: [0.0; 4],
            in_foe_debuff_read: false,
            in_art_speed_deficit_read: false,
            in_overcap_res_read: false,
            delays: Vec::new(),
            summons: Vec::new(),
            next_summon_id: 1,
            refusals_left: 1,
            reflected: false,
            crit_meter: 0,
            in_more: false,
            has_body_shield: false,
            layer_read_mask: 0,
            art_soul_ready: Vec::new(),
            mods_ver: 0,
            live_mask_ver: -1,
            live_mask: [0, 0],
            clipped: OrdMap::new(),
            engine_counts: OrdMap::new(),
            effect_counts: OrdMap::new(),
        }
    }
}

impl Side {
    /// Returns the active art slice (copy-on-write `live_arts` or immutable `profile.arts`).
    #[must_use]
    pub fn arts(&self) -> &[ArtDef] {
        if self.use_live_arts {
            &self.live_arts
        } else {
            &self.profile.arts
        }
    }

    /// Ensures mutable access to `live_arts` (cloning from `profile.arts` on first mutation).
    pub fn ensure_mutable_arts(&mut self) -> &mut Vec<ArtDef> {
        if !self.use_live_arts {
            let cap = (self.max_art_slots.max(0) as usize + 2).max(self.profile.arts.len() + 4);
            self.live_arts.clear();
            self.live_arts.reserve(cap);
            self.live_arts.extend(self.profile.arts.iter().cloned());
            self.use_live_arts = true;
        }
        &mut self.live_arts
    }

    /// Returns the stack count of status `sid` (`0.0` if absent or `< 0`).
    #[must_use]
    pub fn st(&self, sid: i32) -> f64 {
        if sid < 0 {
            return 0.0;
        }
        self.sts
            .get(sid as usize)
            .filter(|x| x.present)
            .map_or(0.0, |x| x.stacks)
    }

    /// Returns `true` when no status is active on this side.
    #[must_use]
    pub const fn statuses_empty(&self) -> bool {
        self.n_order == 0
    }

    /// Returns `true` if stance index `idx` is currently active.
    #[must_use]
    pub fn has_active_state(&self, idx: i32) -> bool {
        if idx < 0 {
            return false;
        }
        if idx < 64 {
            return (self.active_states_mask & (1_u64 << (idx as u32))) != 0;
        }
        self.active_states[..self.n_active_states].contains(&idx)
    }

    /// Returns `true` if a stance matching `id_hash` is currently active.
    #[must_use]
    pub fn has_active_state_hash(&self, h: u64) -> bool {
        for &idx in &self.active_states[..self.n_active_states] {
            if idx >= 0
                && self
                    .profile
                    .states
                    .get(idx as usize)
                    .is_some_and(|sd| sd.id_hash == h)
            {
                return true;
            }
        }
        false
    }

    /// Recomputes `active_states_mask`, `state_idx`, and `state_hash`.
    pub fn rebuild_active_state_mask_and_primary(&mut self) {
        let mut mask = 0_u64;
        for &idx in &self.active_states[..self.n_active_states] {
            if (0..64).contains(&idx) {
                mask |= 1_u64 << (idx as u32);
            }
        }
        self.active_states_mask = mask;
        if self.n_active_states > 0 {
            let primary = self.active_states[self.n_active_states - 1];
            self.state_idx = primary;
            self.state_hash = if primary >= 0 {
                self.profile
                    .states
                    .get(primary as usize)
                    .map_or(EMPTY_STR_HASH, |sd| sd.id_hash)
            } else {
                EMPTY_STR_HASH
            };
        } else {
            self.state_idx = -1;
            self.state_hash = EMPTY_STR_HASH;
        }
    }

    /// Clears all active stances.
    pub fn clear_active_states(&mut self, now_t: i64) {
        if self.n_active_states > 0 {
            self.state_since = now_t;
        }
        self.active_states = [-1; MAX_ACTIVE_STATES];
        self.n_active_states = 0;
        self.active_states_mask = 0;
        self.state_idx = -1;
        self.state_hash = EMPTY_STR_HASH;
        self.mods_ver += 1;
    }

    /// Enters or toggles stance `idx` honoring coexistence rules and `max_slots`.
    pub fn enter_state(&mut self, idx: i32, toggle: bool, now_t: i64, max_slots: usize) {
        if idx < 0 || (idx as usize) >= self.profile.states.len() {
            self.clear_active_states(now_t);
            return;
        }
        let max_s = max_slots.clamp(1, MAX_ACTIVE_STATES);
        if let Some(pos) = self.active_states[..self.n_active_states]
            .iter()
            .position(|&s| s == idx)
        {
            if toggle {
                for j in pos..self.n_active_states.saturating_sub(1) {
                    self.active_states[j] = self.active_states[j + 1];
                }
                self.n_active_states -= 1;
                self.active_states[self.n_active_states] = -1;
                self.state_since = now_t;
                self.rebuild_active_state_mask_and_primary();
                self.mods_ver += 1;
            } else {
                self.mods_ver += 1;
            }
            return;
        }

        let entering = &self.profile.states[idx as usize];
        let mut dst = 0usize;
        for i in 0..self.n_active_states {
            let old_idx = self.active_states[i];
            if old_idx >= 0
                && self
                    .profile
                    .states
                    .get(old_idx as usize)
                    .is_some_and(|old_sd| entering.can_coexist_with(old_sd))
            {
                self.active_states[dst] = old_idx;
                dst += 1;
            }
        }
        self.n_active_states = dst;
        while self.n_active_states >= max_s {
            for j in 0..self.n_active_states.saturating_sub(1) {
                self.active_states[j] = self.active_states[j + 1];
            }
            self.n_active_states -= 1;
        }
        self.active_states[self.n_active_states] = idx;
        self.n_active_states += 1;
        for slot in &mut self.active_states[self.n_active_states..] {
            *slot = -1;
        }
        self.state_since = now_t;
        self.rebuild_active_state_mask_and_primary();
        self.mods_ver += 1;
    }

    /// Recomputes `live_mask` whenever `mods_ver` changes.
    pub fn refresh_live_mask(&mut self) {
        if self.live_mask_ver == self.mods_ver {
            return;
        }
        self.live_mask_ver = self.mods_ver;
        let mut mask = [0_u64; 2];
        for tm in &self.temp_mods {
            let ki = tm.key as usize;
            mask[ki >> 6] |= 1_u64 << (ki & 63);
        }
        for &idx in &self.active_states[..self.n_active_states] {
            if let Some(st) = (idx >= 0)
                .then(|| self.profile.states.get(idx as usize))
                .flatten()
            {
                mask[0] |= st.mod_mask[0];
                mask[1] |= st.mod_mask[1];
            }
        }
        for b in &self.banked {
            if let Some(e) = self.profile.effects.get(b.eff_idx) {
                mask[0] |= e.bank_mod_mask[0];
                mask[1] |= e.bank_mod_mask[1];
            }
        }
        self.live_mask = mask;
    }

    /// Resets every field to default while preserving heap capacities.
    pub fn reset(&mut self) {
        let mut sts = std::mem::take(&mut self.sts);
        for &sid in &self.order[..self.n_order] {
            if sid >= 0
                && let Some(st) = sts.get_mut(sid as usize)
            {
                let mut by_dtype = std::mem::take(&mut st.by_dtype);
                let mut each = std::mem::take(&mut st.each);
                let mut clock = std::mem::take(&mut st.clock);
                by_dtype.clear();
                each.clear();
                clock.clear();
                *st = StatusState::default();
                st.by_dtype = by_dtype;
                st.each = each;
                st.clock = clock;
            }
        }
        if sts.len() != MAXST {
            sts.resize_with(MAXST, StatusState::default);
        }
        *self = Self {
            sts,
            ..Self::default()
        };
    }

    /// Collects combined slotted combat talisman usages across loadout swaps.
    #[must_use]
    pub fn collect_talisman_usages(&self) -> Vec<TalismanUsageRecord> {
        let mut out = Vec::new();
        for (i, art) in self.arts().iter().enumerate() {
            if !art.base.is_talisman {
                continue;
            }
            let fired = self.fired.get(i).copied().unwrap_or(0)
                + self.tal_extra_fired.get(i).copied().unwrap_or(0);
            let tpl = if art.base.talisman_template.is_empty() {
                art.base.id.clone()
            } else {
                art.base.talisman_template.clone()
            };
            out.push(TalismanUsageRecord {
                slot: i as i32,
                art_id: art.base.id.clone(),
                art_id_hash: art.base.id_hash,
                tpl,
                tier: art.base.talisman_tier,
                free_slot: art.base.talisman_free_slot,
                fired,
                stock_start: art.base.talisman_stock,
                stock_left: self
                    .art_stock
                    .get(i)
                    .copied()
                    .unwrap_or(art.base.talisman_stock),
            });
        }
        for pre in &self.pre_swap_talisman_usages {
            if let Some(cur) = out.iter_mut().find(|cur| {
                cur.slot == pre.slot
                    && cur.art_id_hash == pre.art_id_hash
                    && cur.tier == pre.tier
                    && cur.free_slot == pre.free_slot
            }) {
                cur.fired += pre.fired;
                if cur.stock_start >= 0 {
                    cur.stock_left = (cur.stock_start - cur.fired).max(0);
                }
            } else {
                out.push(pre.clone());
            }
        }
        out
    }
}
