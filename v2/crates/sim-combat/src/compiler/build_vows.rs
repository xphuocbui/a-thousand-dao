//! Pre-fight `thien_vows` enforcement (`T-003`) and Way capstone `closes` combat-rule
//! enforcement (`T-007`).

use serde_json::Value;

use super::build_compile::BuildState;
use super::index_of_name;
use super::library::LibraryData;
use crate::types::{
    ActionDef, ArtDef, Constants, OverrideFieldKind, PhuBaoDef, Profile, TAG_NONE, VerbId,
};

const CANONICAL_THIEN_VOWS: &[&str] = &[
    "no_fire",
    "no_healing",
    "max_two_arts",
    "no_escape",
    "no_talismans",
    "no_pills",
    "no_extra_artifacts",
    "no_curses",
];

/// Structured combat loadout constraints extracted from Way capstone `closes.combat_rules` (`T-007`).
///
/// Any other key in `combat_effects.json[*].closes.combat_rules` (for example `full_phase_dur_s`,
/// `disable_above_active_arts`, `seal_mark_idle_decay`, `lotus_seed_interval_s`) is already
/// implemented directly in `records[]` or serves as documented schema metadata.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct CloseCombatRules {
    pub max_arts: Option<usize>,
    pub max_damaging_arts: Option<usize>,
    pub max_sword_arts: Option<usize>,
    pub max_non_feint_arts: Option<usize>,
    pub no_soul_arts: bool,
    pub no_slow_arts: bool,
    pub no_quick_arts: bool,
    pub no_talismans: bool,
    pub no_escape: bool,
    pub max_wards: Option<usize>,
    pub no_companions: bool,
    pub forbid_elements: Vec<String>,
    pub forbid_dtypes: Vec<String>,
    pub only_talisman_ward_escape: bool,
    pub only_curse_silence: bool,
}

impl CloseCombatRules {
    /// Merges stricter constraints from `other` into `self`.
    pub fn merge(&mut self, other: &Self) {
        let min_opt = |dst: &mut Option<usize>, src: Option<usize>| {
            if let Some(v) = src {
                *dst = Some(dst.map_or(v, |c| c.min(v)));
            }
        };
        min_opt(&mut self.max_arts, other.max_arts);
        min_opt(&mut self.max_damaging_arts, other.max_damaging_arts);
        min_opt(&mut self.max_sword_arts, other.max_sword_arts);
        min_opt(&mut self.max_non_feint_arts, other.max_non_feint_arts);
        min_opt(&mut self.max_wards, other.max_wards);
        self.no_soul_arts |= other.no_soul_arts;
        self.no_slow_arts |= other.no_slow_arts;
        self.no_quick_arts |= other.no_quick_arts;
        self.no_talismans |= other.no_talismans;
        self.no_escape |= other.no_escape;
        self.no_companions |= other.no_companions;
        self.only_talisman_ward_escape |= other.only_talisman_ward_escape;
        self.only_curse_silence |= other.only_curse_silence;
        for el in &other.forbid_elements {
            if !self.forbid_elements.iter().any(|x| x == el) {
                self.forbid_elements.push(el.clone());
            }
        }
        for dt in &other.forbid_dtypes {
            if !self.forbid_dtypes.iter().any(|x| x == dt) {
                self.forbid_dtypes.push(dt.clone());
            }
        }
    }

    /// Returns `true` when at least one loadout rule is set.
    #[must_use]
    pub const fn any(&self) -> bool {
        self.max_arts.is_some()
            || self.max_damaging_arts.is_some()
            || self.max_sword_arts.is_some()
            || self.max_non_feint_arts.is_some()
            || self.max_wards.is_some()
            || self.no_soul_arts
            || self.no_slow_arts
            || self.no_quick_arts
            || self.no_talismans
            || self.no_escape
            || self.no_companions
            || !self.forbid_elements.is_empty()
            || !self.forbid_dtypes.is_empty()
            || self.only_talisman_ward_escape
            || self.only_curse_silence
    }
}

fn build_has_effect_name(d: &Value, target: &str) -> bool {
    for field in ["tree_effects", "tech_effects"] {
        if let Some(arr) = d.get(field).and_then(Value::as_array)
            && arr.iter().any(|v| {
                v.as_str()
                    .map(|s| s.split(" — ").next().unwrap_or(s).trim())
                    == Some(target)
            })
        {
            return true;
        }
    }
    false
}

/// Collects deduplicated active `thien_vows` options from `d["prep_choices"]["thien_vows"]`,
/// honoring `allowed_situations` (default `["foreseen"]`), canonical option allowlist, and
/// `max_picks` (`3`, or `4` when `"The Mind Does Not Move"` is held).
pub(super) fn active_thien_vows(k: &Constants, lib: &LibraryData, d: &Value) -> Vec<String> {
    let Some(prep_obj) = d.get("prep_choices").and_then(Value::as_object) else {
        return Vec::new();
    };
    let Some(arr) = prep_obj.get("thien_vows").and_then(Value::as_array) else {
        return Vec::new();
    };
    let situation = prep_obj
        .get("_situation")
        .and_then(Value::as_str)
        .unwrap_or("foreseen");
    let spec = k
        .prep_choices
        .get("thien_vows")
        .or_else(|| lib.prep_choices.get("thien_vows"));
    let allowed = match spec {
        Some(sp) if !sp.allowed_situations.is_empty() => {
            sp.allowed_situations.iter().any(|s| s == situation)
        }
        _ => situation == "foreseen",
    };
    if !allowed {
        return Vec::new();
    }
    let cap = if build_has_effect_name(d, "The Mind Does Not Move") {
        4usize
    } else {
        3usize
    };
    let mut out = Vec::new();
    for v in arr {
        if let Some(s) = v.as_str()
            && CANONICAL_THIEN_VOWS.contains(&s)
            && !out.iter().any(|x| x == s)
        {
            out.push(s.to_owned());
            if out.len() >= cap {
                break;
            }
        }
    }
    out
}

/// Returns `true` when `no_extra_artifacts` is active under `prep_choices.thien_vows`.
pub(super) fn has_no_extra_artifacts_vow(k: &Constants, lib: &LibraryData, d: &Value) -> bool {
    active_thien_vows(k, lib, d)
        .iter()
        .any(|v| v == "no_extra_artifacts")
}

fn strip_actions_recursive(actions: &mut Vec<ActionDef>, drop: &impl Fn(&ActionDef) -> bool) {
    for act in actions.iter_mut() {
        strip_actions_recursive(&mut act.then_actions, drop);
        strip_actions_recursive(&mut act.otherwise_actions, drop);
    }
    actions.retain(|act| !drop(act));
}

fn strip_art_statuses_and_actions(
    art: &mut ArtDef,
    drop_status: &impl Fn(i32) -> bool,
    drop_act: &impl Fn(&ActionDef) -> bool,
) {
    art.base.statuses.retain(|sp| !drop_status(sp.sid));
    for step in &mut art.steps {
        strip_actions_recursive(&mut step.pay, drop_act);
        if let Some(sub) = step.art.as_deref_mut() {
            strip_art_statuses_and_actions(sub, drop_status, drop_act);
        }
    }
    for mv in &mut art.movements {
        strip_actions_recursive(&mut mv.actions, drop_act);
    }
    for emp in &mut art.empower {
        strip_actions_recursive(&mut emp.pay, drop_act);
        emp.ov.add_statuses.retain(|sp| !drop_status(sp.sid));
        for op in &mut emp.ov.ops {
            if op.kind == OverrideFieldKind::Statuses {
                op.statuses.retain(|sp| !drop_status(sp.sid));
            }
        }
    }
}

/// Enforces all `thien_vows` restrictions (`no_fire`, `no_healing`, `max_two_arts`, `no_escape`,
/// `no_talismans`, `no_pills`, `no_curses`; `no_extra_artifacts` is enforced during item loading).
pub(super) fn enforce_thien_vows_on_state(
    k: &Constants,
    lib: &LibraryData,
    d: &Value,
    st: &mut BuildState,
) {
    let vows = active_thien_vows(k, lib, d);
    if vows.is_empty() {
        return;
    }
    let has = |name: &str| vows.iter().any(|v| v == name);

    if has("no_fire") {
        st.no_fire = true;
        let el_fire = index_of_name(&k.el_names, "fire");
        if el_fire >= 0 {
            let bit = if el_fire < 32 {
                1_u32 << (el_fire as u32)
            } else {
                0_u32
            };
            let is_fire = |a: &ArtDef| {
                a.base.element == el_fire || (bit != 0 && (a.base.extra_elements_mask & bit) != 0)
            };
            st.arts.retain(|a| !is_fire(a));
            st.alt_arts.retain(|a| !is_fire(a));
        }
    }

    if has("no_healing") {
        st.no_healing = true;
        let is_heal = |act: &ActionDef| act.verb == VerbId::Heal && !act.body_shield;
        for vec in [&mut st.arts, &mut st.alt_arts] {
            for a in vec.iter_mut() {
                a.base.heal = 0.0;
                for step in &mut a.steps {
                    if let Some(sub) = step.art.as_deref_mut() {
                        sub.base.heal = 0.0;
                    }
                }
                strip_art_statuses_and_actions(a, &|_| false, &is_heal);
            }
        }
        for ef in &mut st.effects {
            strip_actions_recursive(&mut ef.actions, &is_heal);
        }
    }

    if has("max_two_arts") {
        cap_ordinary_arts(&mut st.arts, 2);
        cap_ordinary_arts(&mut st.alt_arts, 2);
        st.max_arts_override = Some(st.max_arts_override.map_or(2, |m| m.min(2)));
    }

    if has("no_escape") {
        st.arts.retain(|a| a.base.escape <= 0.0);
        st.alt_arts.retain(|a| a.base.escape <= 0.0);
    }

    if has("no_talismans") {
        st.no_talismans = true;
        let is_tal = |a: &ArtDef| a.base.is_talisman || a.base.has_talisman_tag;
        st.arts.retain(|a| !is_tal(a));
        st.alt_arts.retain(|a| !is_tal(a));
    }

    if has("no_pills") {
        st.no_pills = true;
        st.effects.retain(|ef| !ef.id.starts_with("combat_belt:"));
        let is_burn_pill = |act: &ActionDef| act.verb == VerbId::BurnPill;
        for ef in &mut st.effects {
            strip_actions_recursive(&mut ef.actions, &is_burn_pill);
        }
    }

    if has("no_curses") {
        st.no_curses = true;
        let is_curse_sid =
            |sid: i32| sid >= 0 && k.status.get(sid as usize).is_some_and(|sd| sd.is_curse);
        let is_curse_act = |act: &ActionDef| {
            act.verb == VerbId::Status
                && act
                    .status_spec
                    .as_deref()
                    .is_some_and(|sp| is_curse_sid(sp.sid))
        };
        for vec in [&mut st.arts, &mut st.alt_arts] {
            for a in vec.iter_mut() {
                strip_art_statuses_and_actions(a, &is_curse_sid, &is_curse_act);
            }
        }
        for ef in &mut st.effects {
            strip_actions_recursive(&mut ef.actions, &is_curse_act);
        }
    }
}

/// Enforces structured Way capstone `closes.combat_rules` (`T-007`) on `st`.
pub(super) fn enforce_close_combat_rules(k: &Constants, st: &mut BuildState) {
    let cr = st.close_rules.clone();
    if !cr.any() {
        return;
    }
    if cr.no_soul_arts {
        let is_soul = |a: &ArtDef| {
            a.base.soul_pct > 0.0 || a.base.soul_part > 0.0 || a.base.dtype == k.dt_soul
        };
        st.arts.retain(|a| !is_soul(a));
        st.alt_arts.retain(|a| !is_soul(a));
    }
    if cr.no_slow_arts {
        let is_slow = |a: &ArtDef| art_has_tag_name(k, a, "slow") || a.base.cd >= 6.0;
        st.arts.retain(|a| !is_slow(a));
        st.alt_arts.retain(|a| !is_slow(a));
    }
    if cr.no_quick_arts {
        let is_quick = |a: &ArtDef| art_has_tag_name(k, a, "quick") || a.base.cd <= 2.5 + 1e-9;
        st.arts.retain(|a| !is_quick(a));
        st.alt_arts.retain(|a| !is_quick(a));
    }
    if cr.no_escape {
        st.arts.retain(|a| a.base.escape <= 0.0);
        st.alt_arts.retain(|a| a.base.escape <= 0.0);
    }
    if cr.no_talismans {
        st.no_talismans = true;
        let is_tal = |a: &ArtDef| a.base.is_talisman || a.base.has_talisman_tag;
        st.arts.retain(|a| !is_tal(a));
        st.alt_arts.retain(|a| !is_tal(a));
    }
    if !cr.forbid_elements.is_empty() {
        let forbid_els: Vec<i32> = cr
            .forbid_elements
            .iter()
            .map(|n| index_of_name(&k.el_names, n))
            .filter(|&ei| ei >= 0)
            .collect();
        let mut mask = 0_u32;
        for &ei in &forbid_els {
            if ei < 32 {
                mask |= 1_u32 << (ei as u32);
            }
        }
        let is_forb_el = |a: &ArtDef| {
            forbid_els.contains(&a.base.element)
                || (mask != 0 && (a.base.extra_elements_mask & mask) != 0)
        };
        st.arts.retain(|a| !is_forb_el(a));
        st.alt_arts.retain(|a| !is_forb_el(a));
        if cr
            .forbid_elements
            .iter()
            .any(|e| e == "ice" || e == "water")
        {
            let dt_cold = index_of_name(&k.dt_names, "cold");
            if dt_cold >= 0 {
                st.extra_wards
                    .retain(|w| w.payload.get(dt_cold as usize).copied().unwrap_or(0.0) <= 0.0);
            }
        }
    }
    if !cr.forbid_dtypes.is_empty() {
        let forbid_dts: Vec<i32> = cr
            .forbid_dtypes
            .iter()
            .map(|n| index_of_name(&k.dt_names, n))
            .filter(|&di| di >= 0)
            .collect();
        st.arts.retain(|a| !forbid_dts.contains(&a.base.dtype));
        st.alt_arts.retain(|a| !forbid_dts.contains(&a.base.dtype));
    }
    if cr.only_talisman_ward_escape {
        let allowed = |a: &ArtDef| {
            a.base.is_talisman
                || a.base.has_talisman_tag
                || a.base.escape > 0.0
                || (k.tag_ward != TAG_NONE && a.base.tags.contains(&k.tag_ward))
        };
        st.arts.retain(allowed);
        st.alt_arts.retain(allowed);
    }
    if cr.only_curse_silence {
        let sil_sid = k
            .status
            .iter()
            .position(|sd| sd.name == "silence")
            .map_or(-1, |i| i as i32);
        let is_non_sil_curse = |sid: i32| {
            sid >= 0 && sid != sil_sid && k.status.get(sid as usize).is_some_and(|sd| sd.is_curse)
        };
        let is_non_sil_act = |act: &ActionDef| {
            act.verb == VerbId::Status
                && act
                    .status_spec
                    .as_deref()
                    .is_some_and(|sp| is_non_sil_curse(sp.sid))
        };
        for vec in [&mut st.arts, &mut st.alt_arts] {
            for a in vec.iter_mut() {
                strip_art_statuses_and_actions(a, &is_non_sil_curse, &is_non_sil_act);
            }
        }
        for ef in &mut st.effects {
            strip_actions_recursive(&mut ef.actions, &is_non_sil_act);
        }
    }
    if let Some(cap) = cr.max_damaging_arts {
        let is_dmg = |a: &ArtDef| a.base.c > 0.0 || a.base.soul_pct > 0.0;
        cap_matching_arts(&mut st.arts, cap, is_dmg);
        cap_matching_arts(&mut st.alt_arts, cap, is_dmg);
    }
    if let Some(cap) = cr.max_sword_arts {
        cap_matching_arts(&mut st.arts, cap, |a| art_has_tag_name(k, a, "sword"));
        cap_matching_arts(&mut st.alt_arts, cap, |a| art_has_tag_name(k, a, "sword"));
    }
    if let Some(cap) = cr.max_non_feint_arts {
        cap_matching_arts(&mut st.arts, cap, |a| !art_has_tag_name(k, a, "feint"));
        cap_matching_arts(&mut st.alt_arts, cap, |a| !art_has_tag_name(k, a, "feint"));
    }
    if let Some(cap) = cr.max_arts {
        cap_ordinary_arts(&mut st.arts, cap);
        cap_ordinary_arts(&mut st.alt_arts, cap);
        st.max_arts_override = Some(
            st.max_arts_override
                .map_or(cap as i32, |m| m.min(cap as i32)),
        );
    }
    if let Some(cap) = cr.max_wards {
        if cap == 0 {
            st.no_ward = true;
            st.extra_wards.clear();
        } else {
            st.extra_wards.truncate(cap.saturating_sub(1));
        }
    }
}

/// Applies vow/close profile flags (`no_healing`, `no_pills`, `no_talismans`, `no_fire`) onto `p`.
pub(super) fn enforce_vow_flags_on_profile(k: &Constants, p: &mut Profile) {
    if p.no_healing {
        p.hregen = 0.0;
        p.leech_hp = 0.0;
    }
    if p.no_pills {
        p.has_pill = false;
        p.pill_count = 0;
    }
    if p.no_talismans {
        p.phu_bao = PhuBaoDef::default();
    }
    if p.no_fire
        && p.phu_bao.present
        && p.phu_bao
            .parts
            .iter()
            .any(|pt| pt.element == k.el_fire || pt.dtype == k.dt_fire)
    {
        p.phu_bao = PhuBaoDef::default();
    }
}

/// Caps ordinary (non-free-slot) arts in `arts` to at most `cap` entries, preserving order.
pub(super) fn cap_ordinary_arts(arts: &mut Vec<ArtDef>, cap: usize) {
    let mut kept_ord = 0usize;
    arts.retain(|a| {
        if a.base.talisman_free_slot || !a.base.free_slot_kind.is_empty() {
            return true;
        }
        if kept_ord < cap {
            kept_ord += 1;
            true
        } else {
            false
        }
    });
}

/// Retains at most `cap` arts matching `pred` in `arts`, preserving order.
pub(super) fn cap_matching_arts(
    arts: &mut Vec<ArtDef>,
    cap: usize,
    pred: impl Fn(&ArtDef) -> bool,
) {
    let mut kept = 0usize;
    arts.retain(|a| {
        if !pred(a) {
            return true;
        }
        if kept < cap {
            kept += 1;
            true
        } else {
            false
        }
    });
}

/// Checks if an art carries the given tag name via `Constants::intern_tag`.
pub(super) fn art_has_tag_name(k: &Constants, art: &ArtDef, tag: &str) -> bool {
    let tid = k.intern_tag(tag);
    tid != TAG_NONE && art.base.tags.contains(&tid)
}
