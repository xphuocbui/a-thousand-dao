//! Effect expression, condition, filter, scaling, action, and state definitions.

use super::enums::{
    CondOp, CtxKind, EventFieldId, EventId, FireArtWhich, FiredWithinWhat, MAX_CTX_TAGS, ModKeyId,
    ReadKeyId, TAG_NONE, TimerWhich, VerbId,
};

/// Status application specification attached to arts or `V_STATUS` actions.
#[derive(Debug, Clone)]
pub struct StatusSpec {
    pub sid: i32,
    pub stacks: f64,
    pub chance: f64,
    pub dur_mode: u8,
    pub dur: f64,
    pub cap_mode: u8,
    pub cap: f64,
    pub has_layer: bool,
    pub layer: i32,
    pub has_tag: bool,
    pub tag: i32,
    pub has_crossing: bool,
    pub crossing: bool,
    pub has_no_lockout: bool,
    pub no_lockout: bool,
    pub has_every: bool,
    pub every: f64,
    pub has_cleanse_resist: bool,
    pub cleanse_resist: f64,
    pub has_dur_stack: bool,
    pub dur_stack: bool,
    pub dtype: i32,
}

impl Default for StatusSpec {
    fn default() -> Self {
        Self {
            sid: -1,
            stacks: 1.0,
            chance: 1.0,
            dur_mode: 0,
            dur: 0.0,
            cap_mode: 0,
            cap: 0.0,
            has_layer: false,
            layer: 0,
            has_tag: false,
            tag: TAG_NONE,
            has_crossing: false,
            crossing: false,
            has_no_lockout: false,
            no_lockout: false,
            has_every: false,
            every: 0.0,
            has_cleanse_resist: false,
            cleanse_resist: 0.0,
            has_dur_stack: false,
            dur_stack: false,
            dtype: -1,
        }
    }
}

/// Stack-allocated hot-loop event/filter context (zero heap allocations).
#[derive(Debug, Clone, Copy)]
pub struct Context {
    pub dtype: i32,
    pub element: i32,
    pub has_element: bool,
    pub extra_elements_mask: u32,
    pub kind: CtxKind,
    pub status_hash: u64,
    pub art_id_hash: u64,
    pub source_hash: u64,
    pub group_hash: u64,
    pub is_crit: bool,
    pub stopped: bool,
    pub emitted: bool,
    pub pass_shields: bool,
    pub strip: bool,
    pub is_common_rolled: bool,
    pub is_cheap_rolled: bool,
    pub is_heavy_slow: bool,
    pub tags: [i32; MAX_CTX_TAGS],
    pub n_tags: usize,
    pub amount: f64,
    pub share: f64,
    pub overflow: f64,
    pub cost: f64,
    pub hp_paid_share: f64,
    pub stacks: f64,
    pub qi: f64,
    pub rekindled: f64,
    pub stance_ward: f64,
    pub talisman_ward: f64,
    pub in_turn: f64,
    pub movement: f64,
    pub step: f64,
    pub grade: f64,
    pub failed: f64,
    pub reflected: f64,
    pub slot: i32,
}

impl Default for Context {
    fn default() -> Self {
        Self {
            dtype: -1,
            element: -1,
            has_element: false,
            extra_elements_mask: 0,
            kind: CtxKind::None,
            status_hash: 0,
            art_id_hash: 0,
            source_hash: 0,
            group_hash: 0,
            is_crit: false,
            stopped: false,
            emitted: false,
            pass_shields: false,
            strip: false,
            is_common_rolled: false,
            is_cheap_rolled: false,
            is_heavy_slow: false,
            tags: [TAG_NONE; MAX_CTX_TAGS],
            n_tags: 0,
            amount: 0.0,
            share: 0.0,
            overflow: 0.0,
            cost: 0.0,
            hp_paid_share: 0.0,
            stacks: 0.0,
            qi: 0.0,
            rekindled: 0.0,
            stance_ward: 0.0,
            talisman_ward: 0.0,
            in_turn: 0.0,
            movement: 0.0,
            step: 0.0,
            grade: 0.0,
            failed: 0.0,
            reflected: 0.0,
            slot: -1,
        }
    }
}

impl Context {
    /// Appends a unique tag ID into the fixed inline tag array.
    pub fn add_tag(&mut self, tid: i32) {
        if tid == TAG_NONE {
            return;
        }
        if self.has_tag(tid) {
            return;
        }
        if self.n_tags < MAX_CTX_TAGS {
            self.tags[self.n_tags] = tid;
            self.n_tags += 1;
        }
    }

    /// Returns `true` when `tid` is present in `tags[..n_tags]`.
    #[must_use]
    pub fn has_tag(&self, tid: i32) -> bool {
        self.tags[..self.n_tags].contains(&tid)
    }
}

/// Compiled event/modifier filter.
#[derive(Debug, Default, Clone)]
pub struct FilterDef {
    pub has_any: bool,
    pub has_tags: bool,
    pub has_not_tags: bool,
    pub has_not_art_id: bool,
    pub has_is_crit: bool,
    pub has_dtype: bool,
    pub has_element: bool,
    pub has_kind: bool,
    pub has_status: bool,
    pub has_art_id: bool,
    pub has_source: bool,
    pub has_group: bool,
    pub is_crit: bool,
    pub dtype: i32,
    pub element: i32,
    pub kind: CtxKind,
    pub status_hash: u64,
    pub status_hashes: Vec<u64>,
    pub art_id_hash: u64,
    pub source_hash: u64,
    pub group_hash: u64,
    pub tags: Vec<i32>,
    pub not_tags: Vec<i32>,
    pub not_art_ids: Vec<u64>,
}

impl FilterDef {
    /// Returns `true` when no filter clause is active.
    #[must_use]
    pub const fn is_empty(&self) -> bool {
        !self.has_any
    }
}

/// Compiled readable expression.
#[derive(Debug, Clone)]
pub struct ReadDef {
    pub side: u8,
    pub key: ReadKeyId,
    pub event_field: EventFieldId,
    pub el: i32,
    pub sid: i32,
    pub tag_id: i32,
    pub str_hash: u64,
    pub own_counter_idx: i32,
    pub window_ms: i64,
    pub what: FiredWithinWhat,
    pub lost_last_hp: bool,
    pub layer_idx: i32,
    pub life_key: i32,
    pub dt: i32,
}

impl Default for ReadDef {
    fn default() -> Self {
        Self {
            side: 0,
            key: ReadKeyId::Time,
            event_field: EventFieldId::None,
            el: -1,
            sid: -1,
            tag_id: TAG_NONE,
            str_hash: 0,
            own_counter_idx: -1,
            window_ms: 0,
            what: FiredWithinWhat::All,
            lost_last_hp: true,
            layer_idx: -1,
            life_key: 0,
            dt: -1,
        }
    }
}

/// Compiled trigger/guard condition node.
#[derive(Debug, Default, Clone)]
pub struct CondDef {
    pub is_any: bool,
    pub any: Vec<CondDef>,
    pub read: ReadDef,
    pub op: CondOp,
    pub value: f64,
}

/// Compiled effect scaling definition.
#[derive(Debug, Clone)]
pub struct ScaleDef {
    pub read: ReadDef,
    pub per: f64,
    pub do_floor: bool,
    pub has_cap: bool,
    pub cap: f64,
}

impl Default for ScaleDef {
    fn default() -> Self {
        Self {
            read: ReadDef::default(),
            per: 1.0,
            do_floor: true,
            has_cap: false,
            cap: 0.0,
        }
    }
}

/// Single `(ModKeyId, value)` modifier pair.
#[derive(Debug, Default, Clone, Copy)]
pub struct ModKV {
    pub key: ModKeyId,
    pub val: f64,
}

/// Single periodic hit inside a [`LastActWindowSpec`].
#[derive(Debug, Default, Clone, Copy)]
pub struct WindowHit {
    pub c: f64,
    pub dtype: i32,
}

/// Parameters for `V_LAST_ACT_WINDOW`.
#[derive(Debug, Clone)]
pub struct LastActWindowSpec {
    pub seconds: f64,
    pub every: f64,
    pub spend_hash: u64,
    pub spend_counter_idx: i32,
    pub hits: Vec<WindowHit>,
}

impl Default for LastActWindowSpec {
    fn default() -> Self {
        Self {
            seconds: 0.0,
            every: 1.0,
            spend_hash: 0,
            spend_counter_idx: -1,
            hits: Vec::new(),
        }
    }
}

/// Queued `next_art_cost` multiplier entry.
#[derive(Debug, Default, Clone)]
pub struct NextCostEntry {
    pub mult: f64,
    pub filt: FilterDef,
}

/// Compiled action inside an [`EffectDef`].
#[derive(Debug, Clone)]
pub struct ActionDef {
    pub verb: VerbId,
    pub mod_entries: Vec<ModKV>,
    pub mod_filt: Option<Box<FilterDef>>,
    pub temp_mod_filt: Option<Box<FilterDef>>,
    pub next_cost_filt: Option<Box<FilterDef>>,
    pub mod_dur: f64,
    pub mod_stack: bool,
    pub has_next_art_cost: bool,
    pub next_art_cost: f64,
    pub has_soul_reflect: bool,
    pub soul_reflect: f64,
    pub has_curse_reflect: bool,
    pub curse_reflect: f64,
    pub of_amount: bool,
    pub share: f64,
    pub body_shield: bool,
    pub ignore_taken: bool,
    pub to_self: f64,
    pub c: f64,
    pub dtype: i32,
    pub dtype_same: bool,
    pub pass_shields: bool,
    pub outside_budget: bool,
    pub el: i32,
    pub n: f64,
    pub has_dur: bool,
    pub dur: f64,
    pub side_foe: bool,
    pub has_kind: bool,
    pub kind_is_buff: bool,
    pub mark_tag: i32,
    pub is_companion: bool,
    pub status_spec: Option<Box<StatusSpec>>,
    pub cleanse_sid: i32,
    pub cleanse_curses: f64,
    pub has_refill: bool,
    pub refill: f64,
    pub body: f64,
    pub ward_of_hp: bool,
    pub past_peak: bool,
    pub more_per_stack: f64,
    pub emit_event: EventId,
    pub cid_hash: u64,
    pub own_counter_idx: i32,
    pub meter_idx: i32,
    pub add_val: f64,
    pub has_set: bool,
    pub set_val: f64,
    pub by_growing: bool,
    pub by: f64,
    pub timer_which: TimerWhich,
    pub state_idx: i32,
    pub state_toggle: bool,
    pub has_c: bool,
    pub has_cd: bool,
    pub cd: f64,
    pub fire_art_which: FireArtWhich,
    pub per: f64,
    pub then_actions: Vec<ActionDef>,
    pub otherwise_actions: Vec<ActionDef>,
    pub steal: bool,
    pub as_status: bool,
    pub hold: bool,
    pub has_at_least: bool,
    pub at_least: f64,
    pub has_for_first: bool,
    pub for_first: f64,
    pub swap_buff: bool,
    pub has_every: bool,
    pub every: f64,
    pub window_spec: Option<Box<LastActWindowSpec>>,
    pub belt_pill_mode: u8,
    pub belt_pill_val: f64,
    pub ground_tag_id: i32,
    pub cost_qi_share: f64,
    pub min_cd: f64,
    pub slot: i32,
    pub refund_qi_share: f64,
    pub dmg_mult: f64,
    pub half_first_cd: bool,
    pub free_cost_cap: f64,
    pub lock_one: bool,
}

impl ActionDef {
    /// Returns a mutable reference to `mod_filt`, allocating on first use.
    pub fn mod_filt_mut(&mut self) -> &mut FilterDef {
        self.mod_filt.get_or_insert_with(Box::default)
    }

    /// Returns a mutable reference to `temp_mod_filt`, allocating on first use.
    pub fn temp_mod_filt_mut(&mut self) -> &mut FilterDef {
        self.temp_mod_filt.get_or_insert_with(Box::default)
    }

    /// Returns a mutable reference to `next_cost_filt`, allocating on first use.
    pub fn next_cost_filt_mut(&mut self) -> &mut FilterDef {
        self.next_cost_filt.get_or_insert_with(Box::default)
    }

    /// Returns `true` when `mod_filt` is absent or empty.
    #[must_use]
    pub fn mod_filt_is_empty(&self) -> bool {
        self.mod_filt.as_deref().is_none_or(FilterDef::is_empty)
    }

    /// Evaluates `mod_filt` against `ctx` (returns `true` when no filter is attached).
    #[must_use]
    pub fn matches_mod_filt(&self, k: &super::constants::Constants, ctx: Option<&Context>) -> bool {
        self.mod_filt
            .as_deref()
            .is_none_or(|fl| crate::effects::matches(k, fl, ctx))
    }
}

impl Default for ActionDef {
    fn default() -> Self {
        Self {
            verb: VerbId::Bank,
            mod_entries: Vec::new(),
            mod_filt: None,
            temp_mod_filt: None,
            next_cost_filt: None,
            mod_dur: 0.0,
            mod_stack: false,
            has_next_art_cost: false,
            next_art_cost: 0.0,
            has_soul_reflect: false,
            soul_reflect: 0.0,
            has_curse_reflect: false,
            curse_reflect: 0.0,
            of_amount: false,
            share: 0.0,
            body_shield: false,
            ignore_taken: false,
            to_self: 0.0,
            c: 0.0,
            dtype: -1,
            dtype_same: false,
            pass_shields: false,
            outside_budget: false,
            el: -1,
            n: 1.0,
            has_dur: false,
            dur: -1.0,
            side_foe: true,
            has_kind: false,
            kind_is_buff: false,
            mark_tag: TAG_NONE,
            is_companion: false,
            status_spec: None,
            cleanse_sid: -1,
            cleanse_curses: 0.0,
            has_refill: false,
            refill: 0.0,
            body: 0.0,
            ward_of_hp: true,
            past_peak: false,
            more_per_stack: 0.0,
            emit_event: EventId::Always,
            cid_hash: 0,
            own_counter_idx: -1,
            meter_idx: -1,
            add_val: 1.0,
            has_set: false,
            set_val: 0.0,
            by_growing: false,
            by: 0.0,
            timer_which: TimerWhich::All,
            state_idx: -1,
            state_toggle: false,
            has_c: false,
            has_cd: false,
            cd: 1.0,
            fire_art_which: FireArtWhich::Last,
            per: 1.0,
            then_actions: Vec::new(),
            otherwise_actions: Vec::new(),
            steal: false,
            as_status: false,
            hold: false,
            has_at_least: false,
            at_least: 0.0,
            has_for_first: false,
            for_first: 0.0,
            swap_buff: false,
            has_every: false,
            every: 0.0,
            window_spec: None,
            belt_pill_mode: 0,
            belt_pill_val: 0.0,
            ground_tag_id: TAG_NONE,
            cost_qi_share: 0.0,
            min_cd: 6.0,
            slot: -1,
            refund_qi_share: 0.30,
            dmg_mult: 0.7,
            half_first_cd: false,
            free_cost_cap: 0.0,
            lock_one: false,
        }
    }
}

/// Compiled combat effect attached to a [`Profile`].
#[derive(Debug, Clone)]
pub struct EffectDef {
    pub id: String,
    pub id_hash: u64,
    pub eff_state_idx: usize,
    pub on: EventId,
    pub filter: Option<Box<FilterDef>>,
    pub conds: Vec<CondDef>,
    pub has_scale: bool,
    pub scale: Option<Box<ScaleDef>>,
    pub per_fight: i32,
    pub per_pulse: i32,
    pub cooldown: f64,
    pub per_firing: i32,
    pub scale_per_pulse: f64,
    pub chance: f64,
    pub held: bool,
    pub held_until: EventId,
    pub held_cap: f64,
    pub is_down_special: bool,
    pub is_full_set_bonus: bool,
    pub actions: Vec<ActionDef>,
    pub bank_mod_mask: [u64; 2],
}

impl Default for EffectDef {
    fn default() -> Self {
        Self {
            id: String::new(),
            id_hash: 0,
            eff_state_idx: 0,
            on: EventId::Always,
            filter: None,
            conds: Vec::new(),
            has_scale: false,
            scale: None,
            per_fight: -1,
            per_pulse: -1,
            cooldown: -1.0,
            per_firing: -1,
            scale_per_pulse: -1.0,
            chance: 1.0,
            held: false,
            held_until: EventId::Always,
            held_cap: -1.0,
            is_down_special: false,
            is_full_set_bonus: false,
            actions: Vec::new(),
            bank_mod_mask: [0, 0],
        }
    }
}

/// Compiled stance/state definition.
#[derive(Debug, Clone)]
pub struct StateDef {
    pub id: String,
    pub id_hash: u64,
    pub mods: Vec<ModKV>,
    pub mod_mask: [u64; 2],
    pub suppress_art_hashes: Vec<u64>,
    pub tags: Vec<i32>,
    pub is_composed: bool,
    pub is_pressing: bool,
    pub is_field: bool,
    pub override_element: i32,
    pub coexists_with_hashes: Vec<u64>,
    pub coexists_any: bool,
    pub stance_group_hash: u64,
}

impl Default for StateDef {
    fn default() -> Self {
        Self {
            id: String::new(),
            id_hash: 0,
            mods: Vec::new(),
            mod_mask: [0, 0],
            suppress_art_hashes: Vec::new(),
            tags: Vec::new(),
            is_composed: false,
            is_pressing: false,
            is_field: false,
            override_element: -1,
            coexists_with_hashes: Vec::new(),
            coexists_any: false,
            stance_group_hash: 0,
        }
    }
}

impl StateDef {
    /// Returns `true` when `self` and `other` can remain active simultaneously.
    #[must_use]
    pub fn can_coexist_with(&self, other: &Self) -> bool {
        if self.stance_group_hash != 0
            && other.stance_group_hash != 0
            && self.stance_group_hash == other.stance_group_hash
        {
            return false;
        }
        if self.coexists_any || other.coexists_any {
            return true;
        }
        if self.coexists_with_hashes.contains(&other.id_hash)
            || other.coexists_with_hashes.contains(&self.id_hash)
        {
            return true;
        }
        self.stance_group_hash != 0
            && other.stance_group_hash != 0
            && self.stance_group_hash != other.stance_group_hash
    }
}

/// Pre-indexed cull threshold entry.
#[derive(Debug, Default, Clone, Copy)]
pub struct CullEntry {
    pub eff_idx: usize,
    pub threshold: f64,
}

/// Cleanse protection rule for an element.
#[derive(Debug, Default, Clone, Copy)]
pub struct ProtectRule {
    pub active: bool,
    pub has_for_first: bool,
    pub for_first: f64,
    pub swap_buff: bool,
}

/// Compiled self-counter definition.
#[derive(Debug, Clone)]
pub struct CounterDef {
    pub id: String,
    pub id_hash: u64,
    pub has_cap: bool,
    pub cap: f64,
    pub cap_int: i32,
    pub decay_per_pulse: f64,
    pub decay_share: f64,
    pub each_for: f64,
    pub has_upkeep: bool,
    pub upkeep_is_qi: bool,
    pub upkeep_per_stack: f64,
    pub growing: bool,
}

impl Default for CounterDef {
    fn default() -> Self {
        Self {
            id: String::new(),
            id_hash: 0,
            has_cap: false,
            cap: 0.0,
            cap_int: 0,
            decay_per_pulse: 0.0,
            decay_share: 0.0,
            each_for: 0.0,
            has_upkeep: false,
            upkeep_is_qi: true,
            upkeep_per_stack: 0.0,
            growing: false,
        }
    }
}

/// Indexed always-on modifier entry.
#[derive(Debug, Default, Clone, Copy)]
pub struct AlwaysModEntry {
    pub eff_idx: usize,
    pub act_idx: usize,
    pub val: f64,
}

/// Precomputed fast-fold metadata for one [`ModKeyId`].
#[derive(Debug, Default, Clone, Copy)]
pub struct ModSplitMeta {
    pub n_fixed: usize,
    pub all_fixed: bool,
    pub all_unfiltered_fixed: bool,
    pub unfiltered_sum: f64,
    pub null_ctx_sum: f64,
}
