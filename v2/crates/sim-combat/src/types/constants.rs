//! Combat constants, status catalog definitions, and shield/ward templates.

use sim_core::OrdMap;

use super::enums::{MAX_LAYERS, MAXDT, MAXEL, NBK, NDK, TAG_NONE, WardModel, fnv1a_neg_tag};
use super::expr::ModKV;

/// Status catalogue entry inside [`Constants`].
#[derive(Debug, Default, Clone)]
pub struct StatusDef {
    pub name: String,
    pub name_hash: u64,
    pub tag_id: i32,
    pub is_tick: bool,
    pub is_curse: bool,
    pub is_buff: bool,
    pub extra_tags: Vec<i32>,
    pub dtype: i32,
    pub c_tick: f64,
    pub has_dur: bool,
    pub dur: f64,
    pub has_cap: bool,
    pub cap: f64,
    pub on_qi: bool,
    pub qi_pct: f64,
    pub has_standing: bool,
    pub standing: f64,
    pub stacking_none: bool,
    pub has_lockout: bool,
    pub lockout: f64,
    pub stack_timers: bool,
    pub clock_stop: bool,
    pub falloff: bool,
    pub timer_resisted: bool,
    pub holds_caster: bool,
    pub off_guard: bool,
    pub no_flee: bool,
    pub ignore_block: bool,
    pub ends_on_own_hit: bool,
    pub res_pts: f64,
    pub res_all: f64,
    pub slow_per_stack: f64,
    pub art_speed_down: f64,
    pub acc_down: f64,
    pub foe_acc_down: f64,
    pub evade_down: f64,
    pub crit_down: f64,
    pub ward_shield_stop_down: f64,
    pub qi_spend_cap_pulse: f64,
    pub hesitate_every: i32,
    pub hesitate_delay: f64,
    pub self_echo_share: f64,
    pub water_taken_at: f64,
    pub water_taken: f64,
    pub wake_cut: f64,
}

/// Pre-fight preparation choice rule.
#[derive(Debug, Default, Clone)]
pub struct PrepChoiceSpec {
    pub allowed_situations: Vec<String>,
    pub life_val_key: String,
    pub option_life_vals: OrdMap<String, f64>,
    pub option_mods: OrdMap<String, Vec<ModKV>>,
    pub per_pick_mods: Vec<ModKV>,
    pub max_bonus_picks: i32,
    pub easy_trial_effect: String,
    pub easy_trial_max_picks: i32,
    pub min_val: i32,
    pub max_val: i32,
    pub has_min: bool,
    pub has_max: bool,
    pub clamp_int_range: bool,
    pub sets_life_value: String,
}

/// Immutable combat constants loaded from `combat_engine.json` or JSON fixtures.
#[derive(Debug, Clone)]
pub struct Constants {
    pub fatigue_start: f64,
    pub fatigue_units: f64,
    pub fatigue_pow: f64,
    pub time_limit: f64,
    pub fatigue_by_realm: bool,
    pub health_mult: f64,
    pub regen_base: f64,
    pub regen_k: f64,
    pub cost_scale: f64,
    pub drain_scale: f64,
    pub cooldown_min: f64,
    pub basic_cooldown: f64,
    pub pulse: f64,
    pub bypass_cap: f64,
    pub pierce_cap: f64,
    pub health_units: f64,
    pub qi_units: f64,
    pub cost_red_cap: f64,
    pub reserve_cap: f64,
    pub pay_keep_health: f64,
    pub min_hit: f64,
    pub crit_cap: f64,
    pub evade_cap: f64,
    pub recharge_delay: f64,
    pub shield_recharge: f64,
    pub min_batch: f64,
    pub curse_duration_max: f64,
    pub slowed_time_pct: f64,
    pub status_chance_min: f64,
    pub status_chance_max: f64,
    pub cleanse_min_stacks: f64,
    pub soul_beta: f64,
    pub rho_min: f64,
    pub soul_cap: f64,
    pub curse_heal_taken_max: f64,
    pub curse_cost_raise_max: f64,
    pub curse_drain_raise_max: f64,
    pub broken_threshold: f64,
    pub escape_realm_step: f64,
    pub escape_lock_penalty: f64,
    pub escape_min: f64,
    pub escape_max: f64,
    pub stops_cap_chaos: f64,
    pub stops_cap_soul: f64,
    pub sundered_res_pts: f64,
    pub exposed_res_all: f64,
    pub leaking_bill_up: f64,
    pub heavy_cost_up: f64,
    pub stagnation_dampen: f64,
    pub withering_heal_taken: f64,
    pub slackened_soul_res: f64,
    pub curse_slots: i32,
    pub slowed_cap: i32,
    pub trig_cap: i32,
    pub trig_depth: i32,
    pub avoid_budget: i32,
    pub trig_budget: f64,
    pub trig_floor_u: f64,
    pub fire_log_ms: i64,
    pub pulse_ms: i64,
    pub time_limit_ms: i64,
    pub fatigue_start_ms: i64,
    pub cooldown_min_ms: i64,
    pub recharge_delay_ms: i64,
    pub soul_lockout_ms: i64,
    pub escape_channel_ms: i64,
    pub delay_window_ms: i64,
    pub fight_hour_ms: i64,
    pub lost_last_keep_ms: i64,
    pub composed_after_ms: i64,
    pub pressing_after_ms: i64,
    pub act_window_ms: i64,
    pub delay_falloff: f64,
    pub summon_c: f64,
    pub summon_for: f64,
    pub injury_every: f64,
    pub refuse_down_health: f64,
    pub purity_stack_power: f64,
    pub water_ice_share: f64,
    pub c_comp_cap: f64,
    pub realm_def: Vec<f64>,
    pub u: Vec<f64>,
    pub supp: Vec<f64>,
    pub block_unit: Vec<f64>,
    pub realm_lifespan: Vec<f64>,
    pub layer_caps: [f64; MAX_LAYERS],
    pub l1_soft: [f64; 2],
    pub body_as_l3_pts: Vec<f64>,
    pub carried_ground_shares: [f64; 3],
    pub prep_choices: OrdMap<String, PrepChoiceSpec>,
    pub ndt: usize,
    pub nel: usize,
    pub dt_phys: i32,
    pub dt_elem: i32,
    pub dt_fire: i32,
    pub dt_cold: i32,
    pub dt_lightning: i32,
    pub dt_force: i32,
    pub dt_chaos: i32,
    pub dt_soul: i32,
    pub dt_light: i32,
    pub el_fire: i32,
    pub el_water: i32,
    pub el_earth: i32,
    pub el_metal: i32,
    pub el_wood: i32,
    pub el_ice: i32,
    pub el_thunder: i32,
    pub el_wind: i32,
    pub el_light: i32,
    pub el_dark: i32,
    pub dt_names: Vec<String>,
    pub el_names: Vec<String>,
    pub tag_names: Vec<String>,
    pub tag_index: OrdMap<String, i32>,
    pub tag_talisman: i32,
    pub tag_rekindled: i32,
    pub tag_movement: i32,
    pub tag_art: i32,
    pub tag_basic: i32,
    pub tag_companion: i32,
    pub tag_trigger: i32,
    pub tag_curse: i32,
    pub tag_tick: i32,
    pub tag_buff: i32,
    pub tag_composed: i32,
    pub tag_pressing: i32,
    pub tag_field: i32,
    pub tag_ward: i32,
    pub tag_sword: i32,
    pub tag_saber: i32,
    pub tag_sabre: i32,
    pub tag_heavy: i32,
    pub tag_slow: i32,
    pub tag_song: i32,
    pub tag_fire: i32,
    pub tag_water: i32,
    pub tag_lightning: i32,
    pub tag_wind: i32,
    pub tag_wood: i32,
    pub tag_light: i32,
    pub buff_tab: [[f64; NBK]; MAXEL],
    pub debuff_tab: [[f64; NDK]; MAXEL],
    pub tick_c: [f64; MAXEL],
    pub tick_dt: [i32; MAXEL],
    pub elem_dt: [i32; MAXEL],
    pub status: Vec<StatusDef>,
    pub sid_sundered: i32,
    pub sid_exposed: i32,
    pub sid_leaking: i32,
    pub sid_heavy: i32,
    pub sid_stagnation: i32,
    pub sid_withering: i32,
    pub sid_slackened: i32,
    pub sid_slowed: i32,
    pub sid_silence: i32,
    pub sid_sealed: i32,
    pub sid_off_guard: i32,
    pub sid_bound: i32,
    pub sid_sleep: i32,
    pub sid_charmed: i32,
    pub sid_drunk: i32,
    pub sid_internal_injury: i32,
}

impl Default for Constants {
    fn default() -> Self {
        Self {
            fatigue_start: 0.0,
            fatigue_units: 0.0,
            fatigue_pow: 0.0,
            time_limit: 0.0,
            fatigue_by_realm: false,
            health_mult: 0.0,
            regen_base: 0.0,
            regen_k: 0.0,
            cost_scale: 0.0,
            drain_scale: 0.0,
            cooldown_min: 0.0,
            basic_cooldown: 0.0,
            pulse: 0.0,
            bypass_cap: 0.0,
            pierce_cap: 0.0,
            health_units: 0.0,
            qi_units: 0.0,
            cost_red_cap: 0.0,
            reserve_cap: 0.0,
            pay_keep_health: 0.0,
            min_hit: 0.0,
            crit_cap: 0.0,
            evade_cap: 0.0,
            recharge_delay: 0.0,
            shield_recharge: 0.0,
            min_batch: 0.0,
            curse_duration_max: 0.0,
            slowed_time_pct: 0.0,
            status_chance_min: 0.0,
            status_chance_max: 0.0,
            cleanse_min_stacks: 0.0,
            soul_beta: 0.0,
            rho_min: 0.0,
            soul_cap: 0.0,
            curse_heal_taken_max: 0.0,
            curse_cost_raise_max: 0.5,
            curse_drain_raise_max: 0.5,
            broken_threshold: 0.25,
            escape_realm_step: 0.0,
            escape_lock_penalty: 0.0,
            escape_min: 0.0,
            escape_max: 1.0,
            stops_cap_chaos: 0.5,
            stops_cap_soul: 0.3,
            sundered_res_pts: 0.0,
            exposed_res_all: 0.0,
            leaking_bill_up: 0.0,
            heavy_cost_up: 0.0,
            stagnation_dampen: 0.0,
            withering_heal_taken: 0.0,
            slackened_soul_res: 0.0,
            curse_slots: 3,
            slowed_cap: 5,
            trig_cap: 6,
            trig_depth: 2,
            avoid_budget: 2,
            trig_budget: 0.5,
            trig_floor_u: 0.5,
            fire_log_ms: 30_000,
            pulse_ms: 1_000,
            time_limit_ms: 0,
            fatigue_start_ms: 0,
            cooldown_min_ms: 500,
            recharge_delay_ms: 0,
            soul_lockout_ms: 0,
            escape_channel_ms: 0,
            delay_window_ms: 3_000,
            fight_hour_ms: 5_000,
            lost_last_keep_ms: 30_000,
            composed_after_ms: 2_000,
            pressing_after_ms: 1_000,
            act_window_ms: 1_000,
            delay_falloff: 0.5,
            summon_c: 0.5,
            summon_for: 10.0,
            injury_every: 3.0,
            refuse_down_health: 1.0,
            purity_stack_power: 0.0,
            water_ice_share: 0.0,
            c_comp_cap: 1.0,
            realm_def: Vec::new(),
            u: Vec::new(),
            supp: Vec::new(),
            block_unit: Vec::new(),
            realm_lifespan: Vec::new(),
            layer_caps: [0.0; MAX_LAYERS],
            l1_soft: [0.0; 2],
            body_as_l3_pts: vec![35.0, 50.0, 70.0, 95.0, 125.0],
            carried_ground_shares: [1.0, 0.7, 0.5],
            prep_choices: OrdMap::new(),
            ndt: 0,
            nel: 0,
            dt_phys: -1,
            dt_elem: -1,
            dt_fire: -1,
            dt_cold: -1,
            dt_lightning: -1,
            dt_force: -1,
            dt_chaos: -1,
            dt_soul: -1,
            dt_light: -1,
            el_fire: -1,
            el_water: -1,
            el_earth: -1,
            el_metal: -1,
            el_wood: -1,
            el_ice: -1,
            el_thunder: -1,
            el_wind: -1,
            el_light: -1,
            el_dark: -1,
            dt_names: Vec::new(),
            el_names: Vec::new(),
            tag_names: Vec::new(),
            tag_index: OrdMap::new(),
            tag_talisman: TAG_NONE,
            tag_rekindled: TAG_NONE,
            tag_movement: TAG_NONE,
            tag_art: TAG_NONE,
            tag_basic: TAG_NONE,
            tag_companion: TAG_NONE,
            tag_trigger: TAG_NONE,
            tag_curse: TAG_NONE,
            tag_tick: TAG_NONE,
            tag_buff: TAG_NONE,
            tag_composed: TAG_NONE,
            tag_pressing: TAG_NONE,
            tag_field: TAG_NONE,
            tag_ward: TAG_NONE,
            tag_sword: TAG_NONE,
            tag_saber: TAG_NONE,
            tag_sabre: TAG_NONE,
            tag_heavy: TAG_NONE,
            tag_slow: TAG_NONE,
            tag_song: TAG_NONE,
            tag_fire: TAG_NONE,
            tag_water: TAG_NONE,
            tag_lightning: TAG_NONE,
            tag_wind: TAG_NONE,
            tag_wood: TAG_NONE,
            tag_light: TAG_NONE,
            buff_tab: [[0.0; NBK]; MAXEL],
            debuff_tab: [[0.0; NDK]; MAXEL],
            tick_c: [0.0; MAXEL],
            tick_dt: [-1; MAXEL],
            elem_dt: [-1; MAXEL],
            status: Vec::new(),
            sid_sundered: -1,
            sid_exposed: -1,
            sid_leaking: -1,
            sid_heavy: -1,
            sid_stagnation: -1,
            sid_withering: -1,
            sid_slackened: -1,
            sid_slowed: -1,
            sid_silence: -1,
            sid_sealed: -1,
            sid_off_guard: -1,
            sid_bound: -1,
            sid_sleep: -1,
            sid_charmed: -1,
            sid_drunk: -1,
            sid_internal_injury: -1,
        }
    }
}

impl Constants {
    /// Number of realms configured in `u`.
    #[must_use]
    pub fn n_realms(&self) -> usize {
        self.u.len()
    }

    /// Maximum zero-based realm index, or `-1` when empty.
    #[must_use]
    pub fn max_realm(&self) -> i32 {
        if self.u.is_empty() {
            -1
        } else {
            (self.u.len() - 1) as i32
        }
    }

    /// Maximum realm-suppression gap index.
    #[must_use]
    pub fn max_supp_gap(&self) -> usize {
        self.supp.len().saturating_sub(1)
    }

    /// Safe realm-suppression lookup returning `0.0` when `supp` is empty or `gap` is out of range.
    #[must_use]
    pub fn supp_at(&self, gap: usize) -> f64 {
        self.supp.get(gap).copied().unwrap_or(0.0)
    }

    /// Immutable tag interning matching `fc::Constants::intern_tag`.
    #[must_use]
    pub fn intern_tag(&self, s: &str) -> i32 {
        if s.is_empty() {
            return TAG_NONE;
        }
        if let Some(id) = self.tag_index.get(s) {
            *id
        } else {
            fnv1a_neg_tag(s)
        }
    }

    /// Resolves a dense tag ID back to its name, or `""` for `TAG_NONE` / negative IDs.
    #[must_use]
    pub fn tag_name(&self, id: i32) -> &str {
        if id >= 0 {
            self.tag_names.get(id as usize).map_or("", String::as_str)
        } else {
            ""
        }
    }

    /// Releases spare capacity across all vectors, strings, and ordered maps.
    pub fn shrink_to_fit(&mut self) {
        self.realm_def.shrink_to_fit();
        self.u.shrink_to_fit();
        self.supp.shrink_to_fit();
        self.block_unit.shrink_to_fit();
        self.realm_lifespan.shrink_to_fit();
        self.body_as_l3_pts.shrink_to_fit();
        for (_, ps) in self.prep_choices.iter_mut() {
            for s in &mut ps.allowed_situations {
                s.shrink_to_fit();
            }
            ps.allowed_situations.shrink_to_fit();
            ps.life_val_key.shrink_to_fit();
            ps.option_life_vals.shrink_to_fit();
            for (_, v) in ps.option_mods.iter_mut() {
                v.shrink_to_fit();
            }
            ps.option_mods.shrink_to_fit();
            ps.per_pick_mods.shrink_to_fit();
            ps.easy_trial_effect.shrink_to_fit();
            ps.sets_life_value.shrink_to_fit();
        }
        self.prep_choices.shrink_to_fit();
        for s in &mut self.dt_names {
            s.shrink_to_fit();
        }
        self.dt_names.shrink_to_fit();
        for s in &mut self.el_names {
            s.shrink_to_fit();
        }
        self.el_names.shrink_to_fit();
        for s in &mut self.tag_names {
            s.shrink_to_fit();
        }
        self.tag_names.shrink_to_fit();
        self.tag_index.shrink_to_fit();
        for st in &mut self.status {
            st.name.shrink_to_fit();
            st.extra_tags.shrink_to_fit();
        }
        self.status.shrink_to_fit();
    }

    /// Populates all cached `tag_*` IDs from the current `tag_index`.
    pub fn refresh_cached_tags(&mut self) {
        self.tag_talisman = self.intern_tag("talisman");
        self.tag_rekindled = self.intern_tag("rekindled");
        self.tag_movement = self.intern_tag("movement");
        self.tag_art = self.intern_tag("art");
        self.tag_basic = self.intern_tag("basic");
        self.tag_companion = self.intern_tag("companion");
        self.tag_trigger = self.intern_tag("trigger");
        self.tag_curse = self.intern_tag("curse");
        self.tag_tick = self.intern_tag("tick");
        self.tag_buff = self.intern_tag("buff");
        self.tag_composed = self.intern_tag("composed");
        self.tag_pressing = self.intern_tag("pressing");
        self.tag_field = self.intern_tag("field");
        self.tag_ward = self.intern_tag("ward");
        self.tag_sword = self.intern_tag("sword");
        self.tag_saber = self.intern_tag("saber");
        self.tag_sabre = self.intern_tag("sabre");
        self.tag_heavy = self.intern_tag("heavy");
        self.tag_slow = self.intern_tag("slow");
        self.tag_song = self.intern_tag("song");
        self.tag_fire = self.intern_tag("fire");
        self.tag_water = self.intern_tag("water");
        self.tag_lightning = self.intern_tag("lightning");
        self.tag_wind = self.intern_tag("wind");
        self.tag_wood = self.intern_tag("wood");
        self.tag_light = self.intern_tag("light");
    }
}

/// Static ward shield definition.
#[derive(Debug, Clone)]
pub struct ShieldDef {
    pub size: f64,
    pub standing: bool,
    pub stops: [f64; MAXDT],
    pub has_stop: [bool; MAXDT],
    pub has_ticks: bool,
    pub ticks: f64,
    pub pieces: i32,
    pub floor_share: f64,
}

impl Default for ShieldDef {
    fn default() -> Self {
        Self {
            size: 0.0,
            standing: true,
            stops: [0.0; MAXDT],
            has_stop: [false; MAXDT],
            has_ticks: false,
            ticks: 0.0,
            pieces: 1,
            floor_share: 0.0,
        }
    }
}

/// Extra ward definition.
#[derive(Debug, Clone)]
pub struct WardDef {
    pub model: WardModel,
    pub payload: [f64; MAXDT],
    pub payload_all: f64,
    pub block: f64,
    pub shield: f64,
    pub cost: f64,
    pub drain: f64,
    pub cooldown: f64,
    pub up: f64,
    pub evade: f64,
}

impl Default for WardDef {
    fn default() -> Self {
        Self {
            model: WardModel::Drain,
            payload: [0.0; MAXDT],
            payload_all: 0.0,
            block: 0.0,
            shield: 0.0,
            cost: 0.0,
            drain: 0.0,
            cooldown: 5.0,
            up: 3.0,
            evade: 0.0,
        }
    }
}
