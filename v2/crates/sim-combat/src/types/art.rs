//! Art definitions, override operations, movement/feed specs, and Phù Bảo specs.

use super::constants::Constants;
use super::enums::{CtxKind, EMPTY_STR_HASH, OverrideFieldKind, Pool, TAG_NONE};
use super::expr::{ActionDef, CondDef, Context, EffectDef, StatusSpec};

/// Single override op inside [`ArtOverrideDef`].
#[derive(Debug, Clone)]
pub struct OverrideOp {
    pub kind: OverrideFieldKind,
    pub num: f64,
    pub num2: f64,
    pub int_val: i32,
    pub split: Vec<f64>,
    pub statuses: Vec<StatusSpec>,
    pub tags: Vec<i32>,
}

impl Default for OverrideOp {
    fn default() -> Self {
        Self {
            kind: OverrideFieldKind::C,
            num: 0.0,
            num2: -1.0,
            int_val: 0,
            split: Vec::new(),
            statuses: Vec::new(),
            tags: Vec::new(),
        }
    }
}

/// Override patch applied to a firing copy of an [`ArtDef`].
#[derive(Debug, Clone)]
pub struct ArtOverrideDef {
    pub ops: Vec<OverrideOp>,
    pub has_c_mult: bool,
    pub c_mult: f64,
    pub add_statuses: Vec<StatusSpec>,
}

impl Default for ArtOverrideDef {
    fn default() -> Self {
        Self {
            ops: Vec::new(),
            has_c_mult: false,
            c_mult: 1.0,
            add_statuses: Vec::new(),
        }
    }
}

/// Step progression definition inside an [`ArtDef`].
#[derive(Debug, Default, Clone)]
pub struct ArtStepDef {
    pub conds: Vec<CondDef>,
    pub hp_cost: f64,
    pub pay: Vec<ActionDef>,
    pub pay_effect: EffectDef,
    pub art: Option<Box<ArtDef>>,
}

/// Empower override rule inside an [`ArtDef`].
#[derive(Debug, Default, Clone)]
pub struct ArtEmpowerDef {
    pub conds: Vec<CondDef>,
    pub pay: Vec<ActionDef>,
    pub pay_effect: EffectDef,
    pub ov: ArtOverrideDef,
}

/// Formation cooldown feed link.
#[derive(Debug, Default, Clone, Copy)]
pub struct FeedDef {
    pub from_slot: usize,
    pub to_slot: usize,
    pub ms: i64,
}

/// Piece movement triggered by firing an art.
#[derive(Debug, Default, Clone)]
pub struct ArtMovementDef {
    pub n: i32,
    pub actions: Vec<ActionDef>,
    pub pseudo_effect: EffectDef,
}

/// Persistent counted chance meter definition.
#[derive(Debug, Default, Clone)]
pub struct MeterDef {
    pub id: String,
    pub id_hash: u64,
    pub start: f64,
    pub p: f64,
}

/// Technique layer record for `own.tech_layer.<id>`.
#[derive(Debug, Default, Clone, Copy)]
pub struct TechLayerDef {
    pub id_hash: u64,
    pub layer: f64,
}

/// One element/dtype slice of a Phù Bảo strike.
#[derive(Debug, Default, Clone, Copy)]
pub struct PhuBaoPart {
    pub share: f64,
    pub dtype: i32,
    pub element: i32,
}

/// Independent Phù Bảo channel definition.
#[derive(Debug, Clone)]
pub struct PhuBaoDef {
    pub present: bool,
    pub id: String,
    pub id_hash: u64,
    pub tier: i32,
    pub c_pb: f64,
    pub m_pb: f64,
    pub neg_dmg_mult: f64,
    pub armed: bool,
    pub unarmed_reason: String,
    pub ready_cd_ms: i64,
    pub windup_ms: i64,
    pub qi_share: f64,
    pub blood_ratio: f64,
    pub uses_per_fight: i32,
    pub parts: Vec<PhuBaoPart>,
    pub tags: Vec<i32>,
    pub guards: Vec<CondDef>,
    pub gate_conds: Vec<CondDef>,
}

impl Default for PhuBaoDef {
    fn default() -> Self {
        Self {
            present: false,
            id: "phu_bao".to_owned(),
            id_hash: 0,
            tier: 2,
            c_pb: 3.0,
            m_pb: 45.0,
            neg_dmg_mult: 1.0,
            armed: false,
            unarmed_reason: "Safety Latch SAFE".to_owned(),
            ready_cd_ms: 2500,
            windup_ms: 0,
            qi_share: 0.0,
            blood_ratio: 0.5,
            uses_per_fight: 1,
            parts: Vec::new(),
            tags: Vec::new(),
            guards: Vec::new(),
            gate_conds: Vec::new(),
        }
    }
}

/// Core art payload copied cleanly when shaping multi-step or empowered firings.
#[derive(Debug, Clone)]
pub struct ArtBase {
    pub id: String,
    pub id_hash: u64,
    pub group: String,
    pub group_hash: u64,
    pub c: f64,
    pub cost: f64,
    pub cd: f64,
    pub element: i32,
    pub extra_elements_mask: u32,
    pub dtype: i32,
    pub m_mult: f64,
    pub split: Vec<f64>,
    pub charges: i32,
    pub heal: f64,
    pub qi_restore: f64,
    pub hp_cost: f64,
    pub bypass: f64,
    pub convert_to: i32,
    pub convert_share: f64,
    pub buff_n: f64,
    pub buff_dur: f64,
    pub debuff_n: f64,
    pub debuff_dur: f64,
    pub cleanse: i32,
    pub statuses: Vec<StatusSpec>,
    pub soul_pct: f64,
    pub soul_part: f64,
    pub escape: f64,
    pub pool: Pool,
    pub node_speed_pct: f64,
    pub node_cost_pct: f64,
    pub tags: Vec<i32>,
    pub has_talisman_tag: bool,
    pub is_movement: bool,
    pub is_talisman: bool,
    pub talisman_tier: i32,
    pub talisman_stock: i32,
    pub talisman_ward_s: f64,
    pub talisman_ward_dur: f64,
    pub talisman_cleanse_share: f64,
    pub talisman_cleanse_curses: i32,
    pub talisman_template: String,
    pub talisman_free_slot: bool,
    pub talisman_cost_cd_mult: f64,
    pub free_slot_kind: String,
    pub is_common_rolled: bool,
    pub has_user_guard: bool,
    pub movement_counter: String,
    pub movement_counter_hash: u64,
    pub movement_counter_idx: i32,
    pub ctx: Context,
}

impl Default for ArtBase {
    fn default() -> Self {
        Self {
            id: String::new(),
            id_hash: 0,
            group: String::new(),
            group_hash: EMPTY_STR_HASH,
            c: 0.0,
            cost: 0.0,
            cd: 3.0,
            element: 0,
            extra_elements_mask: 0,
            dtype: 0,
            m_mult: 1.0,
            split: Vec::new(),
            charges: 1,
            heal: 0.0,
            qi_restore: 0.0,
            hp_cost: 0.0,
            bypass: 0.0,
            convert_to: -1,
            convert_share: 0.0,
            buff_n: 0.0,
            buff_dur: -1.0,
            debuff_n: 0.0,
            debuff_dur: -1.0,
            cleanse: 0,
            statuses: Vec::new(),
            soul_pct: 0.0,
            soul_part: 0.0,
            escape: 0.0,
            pool: Pool::Qi,
            node_speed_pct: 0.0,
            node_cost_pct: 0.0,
            tags: Vec::new(),
            has_talisman_tag: false,
            is_movement: false,
            is_talisman: false,
            talisman_tier: -1,
            talisman_stock: -1,
            talisman_ward_s: 0.0,
            talisman_ward_dur: 0.0,
            talisman_cleanse_share: 0.0,
            talisman_cleanse_curses: 0,
            talisman_template: String::new(),
            talisman_free_slot: false,
            talisman_cost_cd_mult: 1.0,
            free_slot_kind: String::new(),
            is_common_rolled: false,
            has_user_guard: false,
            movement_counter: String::new(),
            movement_counter_hash: 0,
            movement_counter_idx: -1,
            ctx: Context::default(),
        }
    }
}

/// Complete compiled art including guards, steps, empower rules, and movements.
#[derive(Debug, Default, Clone)]
pub struct ArtDef {
    pub base: ArtBase,
    pub guards: Vec<CondDef>,
    pub steps: Vec<ArtStepDef>,
    pub empower: Vec<ArtEmpowerDef>,
    pub movements: Vec<ArtMovementDef>,
}

impl ArtDef {
    /// Releases spare capacity on nested strings, vectors, conditions, and actions.
    pub fn shrink_to_fit(&mut self) {
        self.base.id.shrink_to_fit();
        self.base.group.shrink_to_fit();
        self.base.split.shrink_to_fit();
        self.base.statuses.shrink_to_fit();
        self.base.tags.shrink_to_fit();
        self.base.talisman_template.shrink_to_fit();
        self.base.free_slot_kind.shrink_to_fit();
        self.base.movement_counter.shrink_to_fit();
        for c in &mut self.guards {
            c.shrink_to_fit();
        }
        self.guards.shrink_to_fit();
        for s in &mut self.steps {
            for c in &mut s.conds {
                c.shrink_to_fit();
            }
            s.conds.shrink_to_fit();
            for a in &mut s.pay {
                a.shrink_to_fit();
            }
            s.pay.shrink_to_fit();
            s.pay_effect.shrink_to_fit();
            if let Some(sub) = s.art.as_deref_mut() {
                sub.shrink_to_fit();
            }
        }
        self.steps.shrink_to_fit();
        for em in &mut self.empower {
            for c in &mut em.conds {
                c.shrink_to_fit();
            }
            em.conds.shrink_to_fit();
            for a in &mut em.pay {
                a.shrink_to_fit();
            }
            em.pay.shrink_to_fit();
            em.pay_effect.shrink_to_fit();
            for op in &mut em.ov.ops {
                op.split.shrink_to_fit();
                op.statuses.shrink_to_fit();
                op.tags.shrink_to_fit();
            }
            em.ov.ops.shrink_to_fit();
            em.ov.add_statuses.shrink_to_fit();
        }
        self.empower.shrink_to_fit();
        for mv in &mut self.movements {
            for a in &mut mv.actions {
                a.shrink_to_fit();
            }
            mv.actions.shrink_to_fit();
            mv.pseudo_effect.shrink_to_fit();
        }
        self.movements.shrink_to_fit();
    }

    /// Returns a shallow firing copy with guards/steps/empower/movements cleared.
    #[must_use]
    pub fn copy_for_firing(&self) -> Self {
        Self {
            base: self.base.clone(),
            guards: Vec::new(),
            steps: Vec::new(),
            empower: Vec::new(),
            movements: Vec::new(),
        }
    }
}

/// Rebuilds `art.base.ctx` including `extra_elements_mask` conversion propagation (`>= 0.15 - 1e-9`).
///
/// Exact port of `fc::rebuild_art_ctx` (`types.hpp:475-524`).
pub fn rebuild_art_ctx(art: &mut ArtDef, k: &Constants) {
    let b = &mut art.base;
    let mut ctx = Context {
        dtype: b.dtype,
        element: b.element,
        has_element: true,
        extra_elements_mask: b.extra_elements_mask,
        kind: CtxKind::Art,
        art_id_hash: b.id_hash,
        group_hash: b.group_hash,
        is_common_rolled: b.is_common_rolled,
        is_cheap_rolled: b.is_common_rolled && b.cd <= 2.5 + 1e-9,
        is_heavy_slow: b.cd >= 5.0 - 1e-9,
        ..Context::default()
    };
    for &tid in &b.tags {
        ctx.add_tag(tid);
    }
    if b.dtype == k.dt_phys && b.convert_share >= 0.15 - 1e-9 && b.convert_to >= 0 {
        let mut conv_el: i32 = -1;
        let mut conv_tag: i32 = TAG_NONE;
        if b.convert_to == k.dt_fire {
            conv_el = k.el_fire;
            conv_tag = k.tag_fire;
        } else if b.convert_to == k.dt_cold {
            conv_el = k.el_water;
            conv_tag = k.tag_water;
            if (0..32).contains(&k.el_ice) {
                ctx.extra_elements_mask |= 1_u32 << (k.el_ice as u32);
            }
        } else if b.convert_to == k.dt_lightning {
            conv_el = k.el_thunder;
            conv_tag = k.tag_lightning;
        } else if b.convert_to == k.dt_force {
            conv_el = k.el_wind;
            conv_tag = k.tag_wind;
        } else if b.convert_to == k.dt_chaos {
            conv_el = k.el_wood;
            conv_tag = k.tag_wood;
        } else if b.convert_to == k.dt_light {
            conv_el = k.el_light;
            conv_tag = k.tag_light;
        }
        if (0..32).contains(&conv_el) {
            ctx.extra_elements_mask |= 1_u32 << (conv_el as u32);
        }
        if conv_tag != TAG_NONE {
            ctx.add_tag(conv_tag);
        }
    }
    b.ctx = ctx;
}

/// Applies an [`ArtOverrideDef`] onto a firing copy in exact spec order.
pub fn apply_override(art: &mut ArtDef, ov: &ArtOverrideDef, k: &Constants) {
    art.steps.clear();
    art.empower.clear();
    for op in &ov.ops {
        match op.kind {
            OverrideFieldKind::C => art.base.c = op.num,
            OverrideFieldKind::Statuses => art.base.statuses = op.statuses.clone(),
            OverrideFieldKind::Buff => {
                art.base.buff_n = op.num;
                art.base.buff_dur = op.num2;
            }
            OverrideFieldKind::Debuff => {
                art.base.debuff_n = op.num;
                art.base.debuff_dur = op.num2;
            }
            OverrideFieldKind::Split => art.base.split = op.split.clone(),
            OverrideFieldKind::Convert => {
                art.base.convert_share = op.num;
                art.base.convert_to = if op.num != 0.0 { op.int_val } else { -1 };
            }
            OverrideFieldKind::Bypass => art.base.bypass = op.num,
            OverrideFieldKind::Heal => art.base.heal = op.num,
            OverrideFieldKind::QiRestore => art.base.qi_restore = op.num,
            OverrideFieldKind::Cleanse => art.base.cleanse = op.int_val,
            OverrideFieldKind::SoulPart => art.base.soul_part = op.num,
            OverrideFieldKind::Dtype => art.base.dtype = op.int_val,
            OverrideFieldKind::Tags => {
                art.base.tags = op.tags.clone();
                art.base.has_talisman_tag = op.tags.contains(&k.tag_talisman);
                art.base.is_movement = op.tags.contains(&k.tag_movement);
            }
        }
    }
    if ov.has_c_mult {
        art.base.c *= ov.c_mult;
    }
    if !ov.add_statuses.is_empty() {
        art.base.statuses.extend(ov.add_statuses.iter().cloned());
    }
    rebuild_art_ctx(art, k);
}
