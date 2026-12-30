//! Compiled fighter [Profile], companion specs, and effect indexing.

use super::art::{ArtDef, FeedDef, MeterDef, PhuBaoDef, TechLayerDef};
use super::constants::{Constants, ShieldDef, WardDef};
use super::enums::{
    CtxKind, EV_COUNT, EventId, MAX_LAYERS, MAXDT, MAXEL, MK_COUNT, ModKeyId, VerbId,
};
use super::expr::{AlwaysModEntry, CounterDef, CullEntry, EffectDef, ModSplitMeta, StateDef};

/// Companion strike template.
#[derive(Debug, Default, Clone)]
pub struct CompanionDef {
    pub c: f64,
    pub dtype: i32,
    pub cd: f64,
    pub comp_id: String,
    pub tags: Vec<i32>,
}

/// Complete immutable compiled fighter profile matching `fc::Profile`.
#[derive(Debug, Clone)]
pub struct Profile {
    pub id: String,
    pub realm: usize,
    pub m: f64,
    pub n_body: f64,
    pub n_qi: f64,
    pub crit: f64,
    pub crit_mult: f64,
    pub evade: f64,
    pub acc: f64,
    pub body_shield: f64,
    pub shields: Vec<ShieldDef>,
    pub wards: Vec<WardDef>,
    pub ward_pts: f64,
    pub ward_layer: f64,
    pub drain: f64,
    pub block: f64,
    pub body_pts: f64,
    pub body_block: f64,
    pub bs_mult: f64,
    pub resist: [f64; MAXDT],
    pub regen_bonus: f64,
    pub hregen: f64,
    pub healing: f64,
    pub cost_red: f64,
    pub hp_pay: f64,
    pub gain_on_hit: f64,
    pub leech_qi: f64,
    pub leech_hp: f64,
    pub reserved: f64,
    pub stage_mult: f64,
    pub art_speed_pct: f64,
    pub basic_speed_pct: f64,
    pub opening_haste_pct: f64,
    pub ward_bill_pct: f64,
    pub stack_power: [[f64; MAXEL]; 2],
    pub stack_dur_has: bool,
    pub stack_dur_pct: [[f64; MAXEL]; 2],
    pub alias: [Vec<usize>; MAXEL],
    pub has_alias: bool,
    pub cleanse_pulse: i32,
    pub cleanse_cost: f64,
    pub cleanse_share: f64,
    pub divine_sense: f64,
    pub soul_res: f64,
    pub x_soul: f64,
    pub tam_ma: f64,
    pub timer_resist: f64,
    pub basic_coef_add: f64,
    pub arts: Vec<ArtDef>,
    pub alt_arts: Vec<ArtDef>,
    pub max_art_slots: i32,
    pub feeds: Vec<FeedDef>,
    pub companions: Vec<CompanionDef>,
    pub has_layers: bool,
    pub layers: [f64; MAX_LAYERS],
    pub boss: bool,
    pub diagram_always: bool,
    pub formation_standing: bool,
    pub base_lifespan: f64,
    pub has_art_guards: bool,
    pub has_art_steps_or_empower: bool,
    pub has_art_movements: bool,
    pub has_phu_bao_conds: bool,
    pub has_batch_ended_listener: bool,
    pub has_buff_batch_ended_listener: bool,
    pub has_pill: bool,
    pub no_healing: bool,
    pub no_pills: bool,
    pub no_talismans: bool,
    pub no_fire: bool,
    pub no_curses: bool,
    pub pill_smoke_el: i32,
    pub pill_grade: i32,
    pub pill_count: i32,
    pub pill_fail: f64,
    pub has_soul_art: bool,
    pub meters: Vec<MeterDef>,
    pub tech_layers: Vec<TechLayerDef>,
    pub phu_bao: PhuBaoDef,
    pub counter_defs: Vec<CounterDef>,
    pub states: Vec<StateDef>,
    pub state_start_idx: i32,
    pub state_start_indices: Vec<usize>,
    pub refusals: i32,
    pub effects: Vec<EffectDef>,
    pub culls: Vec<CullEntry>,
    pub tags: Vec<i32>,
    pub life: Vec<(i32, f64)>,
    pub weapon_count: i32,
    pub sword_count: i32,
    pub incomplete_sets: i32,
    pub qi_max_bonus_pct: f64,
    pub untaught_variant_elem: i32,
    pub has_full_set_bonus: bool,
    pub has_stack_more: bool,
    pub n_unique_eids: usize,
    pub always_by_key: [Vec<AlwaysModEntry>; MK_COUNT],
    pub always_splits: [ModSplitMeta; MK_COUNT],
    pub always_mask: [u64; 2],
    pub has_any_always: bool,
    pub listeners: [Vec<usize>; EV_COUNT],
    pub listener_mask: u64,
}

impl Profile {
    /// Releases spare capacity across all nested strings, vectors, arts, and effects.
    pub fn shrink_to_fit(&mut self) {
        self.id.shrink_to_fit();
        self.shields.shrink_to_fit();
        self.wards.shrink_to_fit();
        for v in &mut self.alias {
            v.shrink_to_fit();
        }
        for a in &mut self.arts {
            a.shrink_to_fit();
        }
        self.arts.shrink_to_fit();
        for a in &mut self.alt_arts {
            a.shrink_to_fit();
        }
        self.alt_arts.shrink_to_fit();
        self.feeds.shrink_to_fit();
        for c in &mut self.companions {
            c.comp_id.shrink_to_fit();
            c.tags.shrink_to_fit();
        }
        self.companions.shrink_to_fit();
        for m in &mut self.meters {
            m.id.shrink_to_fit();
        }
        self.meters.shrink_to_fit();
        self.tech_layers.shrink_to_fit();
        self.phu_bao.id.shrink_to_fit();
        self.phu_bao.unarmed_reason.shrink_to_fit();
        self.phu_bao.parts.shrink_to_fit();
        self.phu_bao.tags.shrink_to_fit();
        for c in &mut self.phu_bao.guards {
            c.shrink_to_fit();
        }
        self.phu_bao.guards.shrink_to_fit();
        for c in &mut self.phu_bao.gate_conds {
            c.shrink_to_fit();
        }
        self.phu_bao.gate_conds.shrink_to_fit();
        for cd in &mut self.counter_defs {
            cd.shrink_to_fit();
        }
        self.counter_defs.shrink_to_fit();
        for st in &mut self.states {
            st.shrink_to_fit();
        }
        self.states.shrink_to_fit();
        self.state_start_indices.shrink_to_fit();
        for ef in &mut self.effects {
            ef.shrink_to_fit();
        }
        self.effects.shrink_to_fit();
        self.culls.shrink_to_fit();
        self.tags.shrink_to_fit();
        self.life.shrink_to_fit();
        for list in &mut self.always_by_key {
            list.shrink_to_fit();
        }
        for list in &mut self.listeners {
            list.shrink_to_fit();
        }
    }
}

impl Default for Profile {
    fn default() -> Self {
        Self {
            id: String::new(),
            realm: 0,
            m: 3.273,
            n_body: 1.0,
            n_qi: 1.0,
            crit: 0.0,
            crit_mult: 1.7,
            evade: 0.0,
            acc: 0.0,
            body_shield: 0.0,
            shields: Vec::new(),
            wards: Vec::new(),
            ward_pts: 0.0,
            ward_layer: 1.0,
            drain: 0.0,
            block: 0.0,
            body_pts: 0.0,
            body_block: 0.0,
            bs_mult: 1.0,
            resist: [0.0; MAXDT],
            regen_bonus: 0.0,
            hregen: 0.0,
            healing: 0.0,
            cost_red: 0.0,
            hp_pay: 0.0,
            gain_on_hit: 0.0,
            leech_qi: 0.0,
            leech_hp: 0.0,
            reserved: 0.0,
            stage_mult: 1.0,
            art_speed_pct: 0.0,
            basic_speed_pct: 0.0,
            opening_haste_pct: 0.0,
            ward_bill_pct: 0.0,
            stack_power: [[1.0; MAXEL]; 2],
            stack_dur_has: false,
            stack_dur_pct: [[0.0; MAXEL]; 2],
            alias: std::array::from_fn(|_| Vec::new()),
            has_alias: false,
            cleanse_pulse: 0,
            cleanse_cost: 0.0,
            cleanse_share: 0.0,
            divine_sense: 1.0,
            soul_res: 0.0,
            x_soul: 0.0,
            tam_ma: 0.0,
            timer_resist: 0.0,
            basic_coef_add: 0.0,
            arts: Vec::new(),
            alt_arts: Vec::new(),
            max_art_slots: 0,
            feeds: Vec::new(),
            companions: Vec::new(),
            has_layers: false,
            layers: [0.0; MAX_LAYERS],
            boss: false,
            diagram_always: false,
            formation_standing: false,
            base_lifespan: 0.0,
            has_art_guards: false,
            has_art_steps_or_empower: false,
            has_art_movements: false,
            has_phu_bao_conds: false,
            has_batch_ended_listener: false,
            has_buff_batch_ended_listener: false,
            has_pill: false,
            no_healing: false,
            no_pills: false,
            no_talismans: false,
            no_fire: false,
            no_curses: false,
            pill_smoke_el: -1,
            pill_grade: 1,
            pill_count: -1,
            pill_fail: 0.0,
            has_soul_art: false,
            meters: Vec::new(),
            tech_layers: Vec::new(),
            phu_bao: PhuBaoDef::default(),
            counter_defs: Vec::new(),
            states: Vec::new(),
            state_start_idx: -1,
            state_start_indices: Vec::new(),
            refusals: 1,
            effects: Vec::new(),
            culls: Vec::new(),
            tags: Vec::new(),
            life: Vec::new(),
            weapon_count: 0,
            sword_count: 0,
            incomplete_sets: 0,
            qi_max_bonus_pct: 0.0,
            untaught_variant_elem: -1,
            has_full_set_bonus: false,
            has_stack_more: false,
            n_unique_eids: 0,
            always_by_key: std::array::from_fn(|_| Vec::new()),
            always_splits: [ModSplitMeta::default(); MK_COUNT],
            always_mask: [0, 0],
            has_any_always: false,
            listeners: std::array::from_fn(|_| Vec::new()),
            listener_mask: 0,
        }
    }
}

/// Builds `always_by_key`, `always_splits`, `listeners`, `culls`, and pill auto-preload on `p`.
///
/// Exact port of `fc::pack::index_effects` (`pack_common.hpp:661-780`).
pub fn index_effects(k: &Constants, p: &mut Profile) {
    p.always_mask = [0, 0];
    p.has_any_always = false;
    p.has_stack_more = false;
    p.has_buff_batch_ended_listener = false;
    p.has_full_set_bonus = false;
    p.culls.clear();
    p.listener_mask = 0;
    for list in &mut p.always_by_key {
        list.clear();
    }
    p.always_splits = [ModSplitMeta::default(); MK_COUNT];
    for list in &mut p.listeners {
        list.clear();
    }

    for (ei, e) in p.effects.iter_mut().enumerate() {
        e.bank_mod_mask = [0, 0];
        e.is_down_special = false;
        e.is_full_set_bonus = e.id.len() > 9 && e.id.starts_with("set:") && e.id.ends_with(":full");
        if e.is_full_set_bonus {
            p.has_full_set_bonus = true;
        }
        for (ai, a) in e.actions.iter().enumerate() {
            match a.verb {
                VerbId::Mod => {
                    for kv in &a.mod_entries {
                        let ki = kv.key as usize;
                        e.bank_mod_mask[ki >> 6] |= 1_u64 << (ki & 63);
                        if e.on == EventId::Always {
                            p.always_by_key[ki].push(AlwaysModEntry {
                                eff_idx: ei,
                                act_idx: ai,
                                val: kv.val,
                            });
                            p.always_mask[ki >> 6] |= 1_u64 << (ki & 63);
                            p.has_any_always = true;
                        }
                    }
                }
                VerbId::Cull => {
                    p.culls.push(CullEntry {
                        eff_idx: ei,
                        threshold: a.share,
                    });
                }
                VerbId::RefuseDown | VerbId::LastAct | VerbId::LastActWindow => {
                    e.is_down_special = true;
                }
                _ => {}
            }
        }
        if e.on != EventId::Always {
            let evi = e.on as usize;
            p.listeners[evi].push(ei);
            p.listener_mask |= 1_u64 << evi;
            if e.on == EventId::BatchEnded {
                p.has_batch_ended_listener = true;
                if e.filter
                    .as_deref()
                    .is_some_and(|fl| fl.has_kind && fl.kind == CtxKind::Buff)
                {
                    p.has_buff_batch_ended_listener = true;
                }
            }
        }
    }
    p.has_stack_more = !p.always_by_key[ModKeyId::StackMore as usize].is_empty();

    for ki in 0..MK_COUNT {
        if p.always_by_key[ki].is_empty() {
            continue;
        }
        // Stable-partition fixed (unconditional, unscaled) entries before conditional/scaled
        // entries so `0..n_fixed` captures every fixed modifier even under `suppress_cond_l5`.
        let mut fixed = Vec::with_capacity(p.always_by_key[ki].len());
        let mut dynamic = Vec::new();
        for entry in p.always_by_key[ki].drain(..) {
            let e = &p.effects[entry.eff_idx];
            if e.conds.is_empty() && !e.has_scale {
                fixed.push(entry);
            } else {
                dynamic.push(entry);
            }
        }
        let n_fixed = fixed.len();
        let all_fixed = dynamic.is_empty();
        fixed.extend(dynamic);
        p.always_by_key[ki] = fixed;

        let mut all_unfilt = all_fixed;
        let mut unfilt_sum = 0.0_f64;
        let mut null_sum = 0.0_f64;
        for entry in &p.always_by_key[ki][..n_fixed] {
            let e = &p.effects[entry.eff_idx];
            let a = &e.actions[entry.act_idx];
            if !a.mod_filt_is_empty() {
                all_unfilt = false;
            } else {
                unfilt_sum += entry.val;
            }
            if a.matches_mod_filt(k, None) {
                null_sum += entry.val;
            }
        }
        let all_unfiltered_fixed = all_fixed && all_unfilt;
        p.always_splits[ki] = ModSplitMeta {
            n_fixed,
            all_fixed,
            all_unfiltered_fixed,
            unfiltered_sum: if all_unfiltered_fixed {
                unfilt_sum
            } else {
                0.0
            },
            null_ctx_sum: if all_fixed { null_sum } else { 0.0 },
        };
    }

    if !p.has_pill && !p.no_pills && p.pill_count != 0 {
        let needs_pill = p.effects.iter().any(|e| {
            e.actions.iter().any(|a| {
                a.verb == VerbId::BurnPill
                    || (a.verb == VerbId::Mod
                        && a.mod_entries
                            .iter()
                            .any(|kv| kv.key == ModKeyId::PillDouble))
            })
        });
        if needs_pill {
            p.has_pill = true;
            p.pill_smoke_el = if k.el_wood >= 0 { k.el_wood } else { 0 };
            p.pill_grade = (p.realm as i32 + 1).clamp(1, 5);
            p.pill_count = 2;
            p.pill_fail = 0.0;
        }
    }
}
