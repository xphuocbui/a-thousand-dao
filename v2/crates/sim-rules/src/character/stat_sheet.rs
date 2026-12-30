//! Pure 8-phase `StatSheet` calculation with integer-grid quantization,
//! `Breakdown` explainability, `Sun That Never Sets` stealth override,
//! `breakthrough_chance` split, `bonus_curves`, and order-independent sums.

use std::sync::Arc;

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{GameData, ItemRecord, PersonRecord};

use super::beasts::BeastRecordView;
use super::rules::base_thien_phu;
pub use super::stat_sheet_meta::clear_stat_sheet_meta_cache;
use super::stat_sheet_meta::{StatSheetMeta, cmp_scope_key, has_base_effect, merge_tagged_held};
use super::stat_sheet_phases::{apply_phase7_items, apply_phase8_post_item_sheet_from};
pub use super::stat_sheet_phases::{
    build, build_combat_pre_item, build_numeric, build_numeric_with_meta, build_with_context,
    build_with_context_and_meta,
};
pub use super::stat_sheet_phases::{chunk_combat_kv, stat_precision};
use super::traits::TraitEffects;
use crate::cultivation::cong_phap::CongPhapConfig;
use crate::items::{ControlResult, EquipConfig};

/// Held effect base name that forces `total("stealth")` unconditionally to `0.0`.
pub const EFFECT_SUN_NEVER_SETS: &str = "Sun That Never Sets";
/// Default Sealing Exhaustion penalty on `cultivation_speed_pct`.
pub const DEFAULT_SEALING_EXHAUSTION_PCT: f64 = -30.0;
/// Maximum single chunk magnitude for `art_cost_pct` combat export.
pub const ART_COST_PCT_CHUNK: f64 = 95.0;

/// Modifier provenance categories matching `stat_sheet.gd`.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Hash)]
pub enum ModKind {
    /// Uncategorized source (roots, formations, traits, capabilities, halls).
    #[default]
    General,
    /// Dao Do constellation node, mastery, or tree effect.
    Tree,
    /// Destiny perk or protagonist breakthrough edge.
    Perk,
    /// Controlled worn artifact or set bonus (excluded from `export_non_item_combat_lines`
    /// to avoid double-counting raw `combat_items.json` affixes).
    Item,
    /// Item side-tree passive modifier (distinct from [`ModKind::Item`] so combat export
    /// keeps all item side-tree stats without double-counting raw worn artifact affixes).
    ItemSideTree,
    /// Relationship tie row (`master`, `dao_lu`).
    Tie,
    /// Temporary interaction buff.
    Interaction,
    /// Lasting heavenly tribulation buff.
    Tribulation,
    /// Lasting quest boon.
    QuestBoon,
    /// Dao Way node or held Way effect.
    Way,
}

/// One attributed modifier fed into a [`StatSheet`].
#[derive(Debug, Clone, PartialEq)]
pub struct ModSource {
    /// Attribution label (localization key or legacy source tag).
    pub source: String,
    /// Stat key slug.
    pub stat: String,
    /// Numeric delta in stat units.
    pub value: f64,
    /// Modifier category (used by `breakthrough_chance` split and item exclusion).
    pub kind: ModKind,
    /// Optional scope tags (`["hoa"]`, `["sword"]`, etc.).
    pub scope: Vec<String>,
}

impl ModSource {
    /// Constructs a plain unscoped modifier of [`ModKind::General`].
    #[must_use]
    pub fn plain(source: impl Into<String>, stat: impl Into<String>, value: f64) -> Self {
        Self {
            source: source.into(),
            stat: stat.into(),
            value,
            kind: ModKind::General,
            scope: Vec::new(),
        }
    }

    /// Constructs a modifier with an explicit [`ModKind`].
    #[must_use]
    pub fn with_kind(
        source: impl Into<String>,
        stat: impl Into<String>,
        value: f64,
        kind: ModKind,
    ) -> Self {
        Self {
            source: source.into(),
            stat: stat.into(),
            value,
            kind,
            scope: Vec::new(),
        }
    }

    /// Constructs a scoped modifier.
    #[must_use]
    pub fn scoped(
        source: impl Into<String>,
        stat: impl Into<String>,
        value: f64,
        kind: ModKind,
        scope: Vec<String>,
    ) -> Self {
        Self {
            source: source.into(),
            stat: stat.into(),
            value,
            kind,
            scope,
        }
    }
}

/// Sect hall per-level stat modifier bundle for Phase 6.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HallStatDef {
    /// Display name.
    pub name: String,
    /// Stats applied to all sect members per hall level.
    pub member_stats: OrdMap<String, f64>,
    /// Extra stats applied when the member is at the sect headquarters seat.
    pub seat_stats: OrdMap<String, f64>,
}

/// Optional read-only external context supplied to full 8-phase sheet builds.
#[derive(Debug, Default, Clone)]
pub struct SheetContext<'a> {
    /// Candidate owned items (used to resolve controlled worn artifacts & sets).
    pub items: &'a [ItemRecord],
    /// Explicitly equipped item IDs; an empty slice falls back to `person.equipped`
    /// via `items::extract_equipped_ids(person)`.
    pub equipped_ids: &'a [String],
    /// Owned spirit beasts (for Phase 8 mount speed bonus).
    pub beasts: &'a [BeastRecordView],
    /// Optional per-beast injury season counts (`beast_id -> injured_seasons`).
    pub beast_injured_seasons: Option<&'a OrdMap<String, i64>>,
    /// Sect hall levels (hall_id -> level).
    pub sect_halls: Option<&'a OrdMap<String, f64>>,
    /// Hall definitions injected from outside `sim-rules`.
    pub hall_defs: Option<&'a OrdMap<String, HallStatDef>>,
    /// True when the character is currently at their sect HQ seat.
    pub at_sect_seat: bool,
    /// True when the character is currently at their cave abode.
    pub at_home: bool,
    /// Overrides `person.has_edge` for protagonist breakthrough bonus.
    pub edge_override: Option<bool>,
    /// Phase 1: Dao Do constellation modifiers.
    pub dao_do_mods: &'a [ModSource],
    /// Phase 1: technique side-tree modifiers.
    pub side_tree_tech_mods: &'a [ModSource],
    /// Phase 1: Dao Do cluster mastery modifiers.
    pub mastery_mods: &'a [ModSource],
    /// Phase 1: Dao Way modifiers.
    pub way_mods: &'a [ModSource],
    /// Phase 7: item side-tree modifiers (applied after controlled artifacts & sets).
    pub side_tree_item_mods: &'a [ModSource],
    /// Held effect names (e.g. `"Sun That Never Sets"`).
    pub held_effects: &'a [String],
    /// Cluster Mastery held effect names (emitted as `ModKind::Tree` / `"Đạo Đồ Mastery: ..."`).
    pub mastery_held_effects: &'a [String],
    /// Way-sourced held effect names (emitted as `ModKind::Way` / `"The Way: ..."`).
    pub way_held_effects: &'a [String],
    /// Dormant cave-abode formations (`"f:<id>"` or `<id>`) skipped in Phase 3 (`cave_abode.gd:138-140`).
    pub dormant_formations: &'a [String],
    /// Optional trait effect definitions for Phase 4.
    pub trait_effects: Option<&'a TraitEffects>,
    /// Optional cong phap tuning override for Phase 5.
    pub cong_phap_config: Option<&'a CongPhapConfig>,
    /// Optional equipment slot config override for Phase 7.
    pub equip_config: Option<&'a EquipConfig>,
    /// Optional capability #2 `than_thuc_pct` numeric override (`None` reads `gd` / default `20.0`).
    pub cap2_than_thuc_pct: Option<f64>,
    /// Optional capability #13 talisman keep bonus override (`None` reads `gd` / default `30.0`).
    pub cap13_talisman_keep_pct: Option<f64>,
    /// Optional capability #17 bonus beast slot delta override (`None` reads `gd` / default `-1.0`).
    pub cap17_bonus_slots: Option<f64>,
}

#[derive(Debug, Clone)]
struct StoredMod {
    source: String,
    value: f64,
    kind: ModKind,
}

/// Aggregated pure stat sheet supporting full `Breakdown` mode, numeric integer-grid mode,
/// and combat pre-item snapshots.
#[derive(Debug, Clone)]
pub struct StatSheet {
    numeric: bool,
    combat_mode: bool,
    mods: OrdMap<String, Vec<StoredMod>>,
    scoped: Vec<ModSource>,
    held_effects: Vec<String>,
    mastery_held_effects: Vec<String>,
    way_held_effects: Vec<String>,
    num_sums: OrdMap<String, i64>,
    kind_num_sums: [OrdMap<String, i64>; ModKind::COUNT],
    num_pos: OrdMap<String, i64>,
    num_neg: OrdMap<String, i64>,
    bt_tree_q: i64,
    bt_perk_q: i64,
    bt_other_q: i64,
    meta: Arc<StatSheetMeta>,
    cached_control: Option<ControlResult>,
    phase_trace: Vec<&'static str>,
}

impl StatSheet {
    /// Creates an empty sheet bound to cached `gd` precision and curve tables.
    #[must_use]
    pub fn new(gd: &GameData, numeric: bool, combat_mode: bool) -> Self {
        Self::new_with_meta(StatSheetMeta::cached(gd), numeric, combat_mode)
    }

    /// Creates an empty sheet reusing a precomputed [`StatSheetMeta`] (zero per-call fingerprinting).
    #[must_use]
    pub fn new_with_meta(meta: Arc<StatSheetMeta>, numeric: bool, combat_mode: bool) -> Self {
        Self {
            numeric,
            combat_mode,
            mods: OrdMap::new(),
            scoped: Vec::new(),
            held_effects: Vec::new(),
            mastery_held_effects: Vec::new(),
            way_held_effects: Vec::new(),
            num_sums: OrdMap::new(),
            kind_num_sums: std::array::from_fn(|_| OrdMap::new()),
            num_pos: OrdMap::new(),
            num_neg: OrdMap::new(),
            bt_tree_q: 0,
            bt_perk_q: 0,
            bt_other_q: 0,
            meta,
            cached_control: None,
            phase_trace: Vec::new(),
        }
    }

    /// Returns `true` when running in numeric-only integer-grid mode.
    #[must_use]
    pub const fn is_numeric_mode(&self) -> bool {
        self.numeric
    }

    /// Returns the ordered list of phases executed during assembly.
    #[must_use]
    pub fn phase_trace(&self) -> &[&'static str] {
        &self.phase_trace
    }

    /// Returns the cached [`ControlResult`] from Phase 7, if run.
    #[must_use]
    pub const fn cached_control(&self) -> Option<&ControlResult> {
        self.cached_control.as_ref()
    }

    /// Returns all held effect names recorded during build.
    #[must_use]
    pub fn held_effects(&self) -> &[String] {
        &self.held_effects
    }

    /// Returns `true` if a held effect matches `effect_name` (stripping trailing `" (...)"`).
    #[must_use]
    pub fn has_held_effect(&self, effect_name: &str) -> bool {
        self.held_effects.iter().any(|ename| {
            let base = ename.split(" (").next().unwrap_or(ename.as_str());
            base == effect_name
        })
    }

    /// Adds a modifier using exact grid quantization matching `stat_sheet.gd`.
    pub fn add_mod(&mut self, m: ModSource) {
        if !m.scope.is_empty() {
            if self.combat_mode && m.kind == ModKind::Item {
                return;
            }
            if self.numeric && !self.combat_mode {
                return;
            }
            let u = self.units_for(&m.stat);
            let q = gmath::floori(m.value * u + 1e-6);
            if q == 0 {
                return;
            }
            let q_val = (q as f64) / u;
            if (self.combat_mode || self.numeric)
                && let Some(pos) = self
                    .scoped
                    .iter()
                    .position(|s| s.stat == m.stat && s.scope == m.scope)
            {
                let pq = gmath::floori(self.scoped[pos].value * u + 1e-6);
                let new_q = pq + q;
                if new_q == 0 {
                    self.scoped.remove(pos);
                } else {
                    self.scoped[pos].value = (new_q as f64) / u;
                }
                return;
            }
            self.scoped.push(ModSource { value: q_val, ..m });
            if self.combat_mode {
                self.scoped.sort_by(cmp_scope_key);
            }
            return;
        }
        let u = self.units_for(&m.stat);
        let q = gmath::floori(m.value * u + 1e-6);
        let q_val = (q as f64) / u;

        if self.numeric {
            let cur = self.num_sums.get(&m.stat).copied().unwrap_or(0);
            self.num_sums.insert(m.stat.clone(), cur + q);
            let kmap = &mut self.kind_num_sums[m.kind.index()];
            let kc = kmap.get(&m.stat).copied().unwrap_or(0);
            kmap.insert(m.stat.clone(), kc + q);
            if m.stat == "breakthrough_chance" {
                match m.kind {
                    ModKind::Tree => self.bt_tree_q += q,
                    ModKind::Perk => self.bt_perk_q += q,
                    _ => self.bt_other_q += q,
                }
            }
            self.track_numeric_sign(&m.stat, q);
            return;
        }

        let entry = self.mods.get_mut(&m.stat);
        if let Some(list) = entry {
            list.push(StoredMod {
                source: m.source,
                value: q_val,
                kind: m.kind,
            });
        } else {
            self.mods.insert(
                m.stat,
                vec![StoredMod {
                    source: m.source,
                    value: q_val,
                    kind: m.kind,
                }],
            );
        }
    }

    /// Directly injects a pre-quantized integer delta into numeric-mode sums (for untracked tests).
    pub fn add_raw_quantized(&mut self, stat: &str, q: i64) {
        let cur = self.num_sums.get(stat).copied().unwrap_or(0);
        self.num_sums.insert(stat.to_owned(), cur + q);
    }

    /// Final total for `stat`, enforcing `Sun That Never Sets` stealth override,
    /// `breakthrough_chance` split, `bonus_curves`, and `bonus_ceilings`.
    #[must_use]
    pub fn total(&self, stat: &str) -> f64 {
        if stat == "stealth" && self.has_held_effect(EFFECT_SUN_NEVER_SETS) {
            return 0.0;
        }
        if self.numeric {
            let Some(total_q) = self.num_sums.get(stat).copied() else {
                return 0.0;
            };
            let u = self.units_for(stat);
            if stat == "breakthrough_chance" {
                let untracked_q = total_q - (self.bt_tree_q + self.bt_perk_q + self.bt_other_q);
                return self.tree_breakthrough()
                    + self.perk_breakthrough()
                    + self.other_breakthrough()
                    + (untracked_q as f64) / u;
            }
            if let Some(v) = self.curved_or_capped_total(stat) {
                return v;
            }
            return (total_q as f64) / u;
        }

        let Some(list) = self.mods.get(stat) else {
            return 0.0;
        };
        if list.is_empty() {
            return 0.0;
        }
        if stat == "breakthrough_chance" {
            return self.tree_breakthrough() + self.other_breakthrough() + self.perk_breakthrough();
        }
        if let Some(v) = self.curved_or_capped_total(stat) {
            return v;
        }
        let u = self.units_for(stat);
        let sum_q: i64 = list.iter().map(|m| gmath::roundf(m.value * u) as i64).sum();
        (sum_q as f64) / u
    }

    /// `max(0, 1 + total(stat) / 100)`.
    #[must_use]
    pub fn mult(&self, stat: &str) -> f64 {
        (1.0 + self.total(stat) / 100.0).max(0.0)
    }

    /// Returns `true` when `total(stat) > 0.0`.
    #[must_use]
    pub fn has_flag(&self, stat: &str) -> bool {
        self.total(stat) > 0.0
    }

    /// Total excluding modifiers matching `kind` (no ceiling applied).
    #[must_use]
    pub fn total_except_kind(&self, stat: &str, kind: ModKind) -> f64 {
        if self.numeric {
            let all = self.num_sums.get(stat).copied().unwrap_or(0);
            let excl = self.kind_num_sums[kind.index()]
                .get(stat)
                .copied()
                .unwrap_or(0);
            return ((all - excl) as f64) / self.units_for(stat);
        }
        self.sum_mods(stat, |m| m.kind != kind)
    }

    /// Total excluding all modifiers matching any kind in `excluded` (exact in both full and numeric modes).
    #[must_use]
    pub fn total_except_kinds(&self, stat: &str, excluded: &[ModKind]) -> f64 {
        if self.numeric {
            let mut sum = self.num_sums.get(stat).copied().unwrap_or(0);
            let mut seen = [false; ModKind::COUNT];
            for &k in excluded {
                let idx = k.index();
                if !seen[idx] {
                    seen[idx] = true;
                    sum -= self.kind_num_sums[idx].get(stat).copied().unwrap_or(0);
                }
            }
            return (sum as f64) / self.units_for(stat);
        }
        self.sum_mods(stat, |m| !excluded.contains(&m.kind))
    }

    /// Sum of positive modifiers on `stat`.
    #[must_use]
    pub fn positive(&self, stat: &str) -> f64 {
        if self.numeric {
            return self
                .num_pos
                .get(stat)
                .map_or(0.0, |q| (*q as f64) / self.units_for(stat));
        }
        self.sum_mods(stat, |m| m.value > 0.0)
    }

    /// Sum of negative modifiers on `stat`.
    #[must_use]
    pub fn negative(&self, stat: &str) -> f64 {
        if self.numeric {
            return self
                .num_neg
                .get(stat)
                .map_or(0.0, |q| (*q as f64) / self.units_for(stat));
        }
        self.sum_mods(stat, |m| m.value < 0.0)
    }

    /// Tree share of `breakthrough_chance` after logarithmic curve `k * ln(1 + raw / k)`.
    #[must_use]
    pub fn tree_breakthrough(&self) -> f64 {
        let raw = self.tree_breakthrough_raw();
        let k = self.meta.tree_bt_k;
        if raw <= 0.0 || k <= 0.0 {
            raw
        } else {
            k * gmath::ln(1.0 + raw / k)
        }
    }

    /// Raw pre-curve tree share of `breakthrough_chance`.
    #[must_use]
    pub fn tree_breakthrough_raw(&self) -> f64 {
        if self.numeric {
            return (self.bt_tree_q as f64) / self.units_for("breakthrough_chance");
        }
        self.sum_mods("breakthrough_chance", |m| m.kind == ModKind::Tree)
    }

    /// Perk share of `breakthrough_chance`.
    #[must_use]
    pub fn perk_breakthrough(&self) -> f64 {
        if self.numeric {
            return (self.bt_perk_q as f64) / self.units_for("breakthrough_chance");
        }
        self.sum_mods("breakthrough_chance", |m| m.kind == ModKind::Perk)
    }

    /// Itemized `(source, value)` rows for `ModKind::Perk` modifiers on `breakthrough_chance`
    /// (empty in numeric mode, where callers fall back to [`Self::perk_breakthrough`]).
    #[must_use]
    pub fn perk_breakthrough_sources(&self) -> Vec<(&str, f64)> {
        if self.numeric {
            return Vec::new();
        }
        self.mods
            .get("breakthrough_chance")
            .map(|list| {
                list.iter()
                    .filter(|m| m.kind == ModKind::Perk && m.value != 0.0)
                    .map(|m| (m.source.as_str(), m.value))
                    .collect()
            })
            .unwrap_or_default()
    }

    /// All non-tree, non-perk modifiers on `breakthrough_chance`.
    #[must_use]
    pub fn other_breakthrough(&self) -> f64 {
        if self.numeric {
            return (self.bt_other_q as f64) / self.units_for("breakthrough_chance");
        }
        self.sum_mods("breakthrough_chance", |m| {
            m.kind != ModKind::Tree && m.kind != ModKind::Perk
        })
    }

    /// Effective thiên phú (`base + total`, clamped to `[talent_min, talent_max]`).
    #[must_use]
    pub fn effective(&self, thien_phu_id: &str, person: &PersonRecord) -> f64 {
        gmath::clamp_f64(
            base_thien_phu(person, thien_phu_id) + self.total(thien_phu_id),
            self.meta.talent_min,
            self.meta.talent_max,
        )
    }

    /// Itemized [`Breakdown`] explanation for `stat` in canonical sorted source order.
    #[must_use]
    pub fn explain(&self, stat: &str) -> Breakdown {
        let mut b = Breakdown::new(stat);
        b.base("Base", 0.0);
        if self.numeric {
            if let Some(&q) = self.num_sums.get(stat) {
                b.add("total", (q as f64) / self.units_for(stat));
            }
        } else if let Some(list) = self.mods.get(stat) {
            let mut sorted: Vec<(&str, f64)> =
                list.iter().map(|m| (m.source.as_str(), m.value)).collect();
            sorted.sort_by(|a, b| a.0.cmp(b.0).then_with(|| a.1.to_bits().cmp(&b.1.to_bits())));
            for (src, val) in sorted {
                b.add(src, val);
            }
        }
        if stat == "stealth" && self.has_held_effect(EFFECT_SUN_NEVER_SETS) {
            b.clamp_to(
                0.0,
                0.0,
                "Đạo Đồ: Sun That Never Sets (Bất Lạc Nhật)",
                "ceil",
            );
            return b;
        }
        let expected = gmath::norm_zero(self.total(stat));
        if let Some((label, delta)) = self.explain_adjustment(stat) {
            b.add(label, delta);
        }
        b.total = expected;
        if let Some(last) = b.steps.last_mut() {
            last.after = Some(expected);
        }
        b
    }

    fn effective_pos_neg(&self, stat: &str) -> (f64, f64) {
        if !self.numeric {
            return (self.positive(stat), self.negative(stat));
        }
        let Some(total_q) = self.num_sums.get(stat).copied() else {
            return (0.0, 0.0);
        };
        let mut pos_q = self.num_pos.get(stat).copied().unwrap_or(0);
        let mut neg_q = self.num_neg.get(stat).copied().unwrap_or(0);
        let untracked = total_q - (pos_q + neg_q);
        if untracked > 0 {
            pos_q += untracked;
        } else if untracked < 0 {
            neg_q += untracked;
        }
        let u = self.units_for(stat);
        ((pos_q as f64) / u, (neg_q as f64) / u)
    }

    fn curved_or_capped_total(&self, stat: &str) -> Option<f64> {
        if let Some(k) = self.curve_of(stat) {
            let (pos, neg) = self.effective_pos_neg(stat);
            let curved = if pos > 0.0 {
                k * gmath::ln(1.0 + pos / k)
            } else {
                0.0
            };
            return Some(curved + neg);
        }
        if let Some(ceil) = self.ceiling_of(stat) {
            let (pos, neg) = self.effective_pos_neg(stat);
            return Some(pos.min(ceil) + neg);
        }
        None
    }

    fn explain_adjustment(&self, stat: &str) -> Option<(&'static str, f64)> {
        if stat == "breakthrough_chance" {
            let raw = self.tree_breakthrough_raw();
            let delta = self.tree_breakthrough() - raw;
            return (raw > 0.0 && self.meta.tree_bt_k > 0.0 && delta != 0.0)
                .then_some(("breakthrough_tree_curve", delta));
        }
        if let Some(k) = self.curve_of(stat) {
            let (pos, _) = self.effective_pos_neg(stat);
            if pos > 0.0 {
                let delta = k * gmath::ln(1.0 + pos / k) - pos;
                if delta != 0.0 {
                    return Some(("bonus_curve", delta));
                }
            }
            return None;
        }
        self.ceiling_of(stat).and_then(|ceil| {
            let (pos, _) = self.effective_pos_neg(stat);
            (pos > ceil).then_some(("bonus_ceiling", ceil - pos))
        })
    }

    /// Returns all scoped modifier lines.
    #[must_use]
    pub fn scoped_lines(&self) -> &[ModSource] {
        &self.scoped
    }

    /// Sorted list of stat keys with at least one recorded modifier.
    #[must_use]
    pub fn stat_keys(&self) -> Vec<String> {
        let mut keys: Vec<String> = if self.numeric {
            self.num_sums.keys().cloned().collect()
        } else {
            self.mods.keys().cloned().collect()
        };
        keys.sort();
        keys
    }

    /// Clones a pre-item combat snapshot and applies Phase 7 worn items + Phase 8 `sheet_from` effects.
    #[must_use]
    pub fn clone_and_apply_items(
        &self,
        person: &PersonRecord,
        gd: &GameData,
        ctx: &SheetContext<'_>,
    ) -> Self {
        let mut copy = self.clone();
        apply_phase7_items(&mut copy, person, gd, ctx);
        apply_phase8_post_item_sheet_from(&mut copy, gd);
        copy
    }

    /// Exports non-item combat key/value lines with `art_cost_pct` chunked to `±95.0`.
    #[must_use]
    pub fn export_non_item_combat_lines(&self, combat_keys: &[&str]) -> Vec<(String, f64)> {
        let mut out = Vec::new();
        for key in combat_keys {
            let v = self.total_except_kind(key, ModKind::Item);
            if v != 0.0 {
                chunk_combat_kv(key, v, &mut out);
            }
        }
        out
    }

    /// Returns the integer-grid unit multiplier (`1.0 / precision`) for `stat`.
    #[must_use]
    pub fn units_for(&self, stat: &str) -> f64 {
        self.meta.units.get(stat).copied().unwrap_or(100.0)
    }

    fn is_curved_or_capped(&self, stat: &str) -> bool {
        self.curve_of(stat).is_some() || self.ceiling_of(stat).is_some()
    }

    fn curve_of(&self, stat: &str) -> Option<f64> {
        self.meta
            .bonus_curves
            .get(stat)
            .copied()
            .filter(|k| k.is_finite() && *k > 0.0)
    }

    fn ceiling_of(&self, stat: &str) -> Option<f64> {
        self.meta
            .bonus_ceilings
            .get(stat)
            .copied()
            .filter(|c| c.is_finite() && *c >= 0.0)
    }

    fn track_numeric_sign(&mut self, stat: &str, q: i64) {
        if q == 0 || (!self.is_curved_or_capped(stat) && stat != "lifespan_years") {
            return;
        }
        if q > 0 {
            let prev = self.num_pos.get(stat).copied().unwrap_or(0);
            self.num_pos.insert(stat.to_owned(), prev + q);
        } else {
            let prev = self.num_neg.get(stat).copied().unwrap_or(0);
            self.num_neg.insert(stat.to_owned(), prev + q);
        }
    }

    fn sum_mods(&self, stat: &str, pred: impl Fn(&StoredMod) -> bool) -> f64 {
        let Some(list) = self.mods.get(stat) else {
            return 0.0;
        };
        let u = self.units_for(stat);
        let sum_q: i64 = list
            .iter()
            .filter(|m| pred(m))
            .map(|m| gmath::roundf(m.value * u) as i64)
            .sum();
        (sum_q as f64) / u
    }

    pub(super) fn merge_held_effects(&mut self, effects: &[String]) {
        for ef in effects {
            if !has_base_effect(&self.held_effects, ef) {
                self.held_effects.push(ef.clone());
            }
        }
    }

    pub(super) fn merge_mastery_held_effects(&mut self, effects: &[String]) {
        merge_tagged_held(
            &mut self.held_effects,
            &mut self.mastery_held_effects,
            effects,
        );
    }

    pub(super) fn merge_way_held_effects(&mut self, effects: &[String]) {
        merge_tagged_held(&mut self.held_effects, &mut self.way_held_effects, effects);
    }

    pub(super) fn is_mastery_held_effect(&self, effect: &str) -> bool {
        has_base_effect(&self.mastery_held_effects, effect)
    }

    pub(super) fn is_way_held_effect(&self, effect: &str) -> bool {
        has_base_effect(&self.way_held_effects, effect)
    }

    pub(super) fn push_phase(&mut self, label: &'static str) {
        self.phase_trace.push(label);
    }

    pub(super) fn set_cached_control(&mut self, ctrl: ControlResult) {
        self.cached_control = Some(ctrl);
    }
}
