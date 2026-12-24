//! Pure 8-phase `StatSheet` calculation with integer-grid quantization,
//! `Breakdown` explainability, `Sun That Never Sets` stealth override,
//! `breakthrough_chance` split, `bonus_curves`, and order-independent sums.

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};

use super::beasts::BeastRecordView;
use super::rules::base_thien_phu;
use super::stat_sheet_phases::{apply_phase7_items, apply_phase8_post_item_sheet_from};
pub use super::stat_sheet_phases::{
    build, build_combat_pre_item, build_numeric, build_with_context,
};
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
    /// Controlled worn artifact, set bonus, or item side-tree.
    Item,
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
    /// Explicitly equipped item IDs (falls back to `person.equipped` when empty).
    pub equipped_ids: &'a [String],
    /// Owned spirit beasts (for Phase 8 mount speed bonus).
    pub beasts: &'a [BeastRecordView],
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
    /// Optional trait effect definitions for Phase 4.
    pub trait_effects: Option<&'a TraitEffects>,
    /// Optional cong phap tuning override for Phase 5.
    pub cong_phap_config: Option<&'a CongPhapConfig>,
    /// Optional equipment slot config override for Phase 7.
    pub equip_config: Option<&'a EquipConfig>,
    /// Optional capability #2/#13/#17 numeric overrides.
    pub cap2_than_thuc_pct: f64,
    /// Optional capability #13 talisman keep bonus.
    pub cap13_talisman_keep_pct: f64,
    /// Optional capability #17 bonus beast slot delta.
    pub cap17_bonus_slots: f64,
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
    split_item_sums: bool,
    mods: OrdMap<String, Vec<StoredMod>>,
    scoped: Vec<ModSource>,
    held_effects: Vec<String>,
    num_sums: OrdMap<String, i64>,
    num_sums_no_item: OrdMap<String, i64>,
    item_num_sums: OrdMap<String, i64>,
    num_pos: OrdMap<String, i64>,
    num_neg: OrdMap<String, i64>,
    units: OrdMap<String, f64>,
    bonus_curves: OrdMap<String, f64>,
    bonus_ceilings: OrdMap<String, f64>,
    tree_bt_k: f64,
    talent_min: f64,
    talent_max: f64,
    cached_control: Option<ControlResult>,
    phase_trace: Vec<&'static str>,
}

impl StatSheet {
    /// Creates an empty sheet bound to `gd` precision and curve tables.
    #[must_use]
    pub fn new(gd: &GameData, numeric: bool, combat_mode: bool) -> Self {
        let mut units = OrdMap::new();
        for k in gd.character_stat_labels.labels.keys() {
            units.insert(k.clone(), 1.0 / stat_precision(gd, k));
        }
        for k in gd.character_stat_labels.precision_overrides.keys() {
            units.insert(k.clone(), 1.0 / stat_precision(gd, k));
        }
        let talent_min = derived_f64(gd, "effective_talent_min", 1.0);
        let talent_max = derived_f64(gd, "effective_talent_max", 150.0);
        let tree_bt_k = if gd.dao_do_tree.tree_breakthrough_k > 0 {
            f64::from(gd.dao_do_tree.tree_breakthrough_k)
        } else {
            0.0
        };
        Self {
            numeric,
            combat_mode,
            split_item_sums: false,
            mods: OrdMap::new(),
            scoped: Vec::new(),
            held_effects: Vec::new(),
            num_sums: OrdMap::new(),
            num_sums_no_item: OrdMap::new(),
            item_num_sums: OrdMap::new(),
            num_pos: OrdMap::new(),
            num_neg: OrdMap::new(),
            units,
            bonus_curves: gd.character_attributes.bonus_curves.clone(),
            bonus_ceilings: gd.character_attributes.bonus_ceilings.clone(),
            tree_bt_k,
            talent_min,
            talent_max,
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
            let u = self.units_for(&m.stat);
            let q_val = gmath::floor(m.value * u + 1e-6) / u;
            self.scoped.push(ModSource { value: q_val, ..m });
            return;
        }
        let u = self.units_for(&m.stat);
        let q = gmath::floori(m.value * u + 1e-6);
        let q_val = (q as f64) / u;

        if self.numeric {
            let cur = self.num_sums.get(&m.stat).copied().unwrap_or(0);
            self.num_sums.insert(m.stat.clone(), cur + q);
            if self.split_item_sums && m.kind != ModKind::Item {
                let ni = self.num_sums_no_item.get(&m.stat).copied().unwrap_or(0);
                self.num_sums_no_item.insert(m.stat.clone(), ni + q);
            }
            if m.kind == ModKind::Item {
                let ic = self.item_num_sums.get(&m.stat).copied().unwrap_or(0);
                self.item_num_sums.insert(m.stat.clone(), ic + q);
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
        let key = stat.to_owned();
        let cur = self.num_sums.get(&key).copied().unwrap_or(0);
        self.num_sums.insert(key, cur + q);
    }

    /// Final total for `stat`, enforcing `Sun That Never Sets` stealth override,
    /// `breakthrough_chance` split, `bonus_curves`, and `bonus_ceilings`.
    #[must_use]
    pub fn total(&self, stat: &str) -> f64 {
        if stat == "stealth" && self.has_held_effect(EFFECT_SUN_NEVER_SETS) {
            return 0.0;
        }
        let key = stat.to_owned();
        if self.numeric {
            let Some(total_q) = self.num_sums.get(&key).copied() else {
                return 0.0;
            };
            let u = self.units_for(stat);
            if self.is_curved_or_capped(stat) {
                let mut pos_q = self.num_pos.get(&key).copied().unwrap_or(0);
                let mut neg_q = self.num_neg.get(&key).copied().unwrap_or(0);
                let untracked = total_q - (pos_q + neg_q);
                if untracked > 0 {
                    pos_q += untracked;
                } else if untracked < 0 {
                    neg_q += untracked;
                }
                let pos_val = (pos_q as f64) / u;
                let neg_val = (neg_q as f64) / u;
                if let Some(k) = self.curve_of(stat) {
                    let curved = if pos_val > 0.0 {
                        k * gmath::ln(1.0 + pos_val / k)
                    } else {
                        0.0
                    };
                    return curved + neg_val;
                }
                if let Some(ceil) = self.ceiling_of(stat) {
                    return pos_val.min(ceil) + neg_val;
                }
            }
            return (total_q as f64) / u;
        }

        let Some(list) = self.mods.get(&key) else {
            return 0.0;
        };
        if list.is_empty() {
            return 0.0;
        }
        if stat == "breakthrough_chance" {
            return self.tree_breakthrough() + self.other_breakthrough() + self.perk_breakthrough();
        }
        if let Some(k) = self.curve_of(stat) {
            let pos = self.positive(stat);
            let curved = if pos > 0.0 {
                k * gmath::ln(1.0 + pos / k)
            } else {
                0.0
            };
            return curved + self.negative(stat);
        }
        if let Some(ceil) = self.ceiling_of(stat) {
            return self.positive(stat).min(ceil) + self.negative(stat);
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
        let key = stat.to_owned();
        if self.combat_mode && kind == ModKind::Item {
            let src = if self.split_item_sums {
                &self.num_sums_no_item
            } else {
                &self.num_sums
            };
            return src
                .get(&key)
                .map_or(0.0, |q| (*q as f64) / self.units_for(stat));
        }
        if self.numeric && kind == ModKind::Item {
            let all = self.num_sums.get(&key).copied().unwrap_or(0);
            let item = self.item_num_sums.get(&key).copied().unwrap_or(0);
            return ((all - item) as f64) / self.units_for(stat);
        }
        self.sum_mods(stat, |m| m.kind != kind)
    }

    /// Sum of positive modifiers on `stat`.
    #[must_use]
    pub fn positive(&self, stat: &str) -> f64 {
        if self.numeric {
            return self
                .num_pos
                .get(&stat.to_owned())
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
                .get(&stat.to_owned())
                .map_or(0.0, |q| (*q as f64) / self.units_for(stat));
        }
        self.sum_mods(stat, |m| m.value < 0.0)
    }

    /// Tree share of `breakthrough_chance` after logarithmic curve `k * ln(1 + raw / k)`.
    #[must_use]
    pub fn tree_breakthrough(&self) -> f64 {
        let raw = self.tree_breakthrough_raw();
        if raw <= 0.0 || self.tree_bt_k <= 0.0 {
            raw
        } else {
            self.tree_bt_k * gmath::ln(1.0 + raw / self.tree_bt_k)
        }
    }

    /// Raw pre-curve tree share of `breakthrough_chance`.
    #[must_use]
    pub fn tree_breakthrough_raw(&self) -> f64 {
        self.sum_mods("breakthrough_chance", |m| m.kind == ModKind::Tree)
    }

    /// Perk share of `breakthrough_chance`.
    #[must_use]
    pub fn perk_breakthrough(&self) -> f64 {
        self.sum_mods("breakthrough_chance", |m| m.kind == ModKind::Perk)
    }

    /// All non-tree, non-perk modifiers on `breakthrough_chance`.
    #[must_use]
    pub fn other_breakthrough(&self) -> f64 {
        self.sum_mods("breakthrough_chance", |m| {
            m.kind != ModKind::Tree && m.kind != ModKind::Perk
        })
    }

    /// Effective thiên phú (`base + total`, clamped to `[talent_min, talent_max]`).
    #[must_use]
    pub fn effective(&self, thien_phu_id: &str, person: &PersonRecord) -> f64 {
        gmath::clamp_f64(
            base_thien_phu(person, thien_phu_id) + self.total(thien_phu_id),
            self.talent_min,
            self.talent_max,
        )
    }

    /// Itemized [`Breakdown`] explanation for `stat` in canonical sorted source order.
    #[must_use]
    pub fn explain(&self, stat: &str) -> Breakdown {
        let mut b = Breakdown::new(stat);
        b.base("Base", 0.0);
        if let Some(list) = self.mods.get(&stat.to_owned()) {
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
        }
        b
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
        copy.split_item_sums = true;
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
        self.units.get(&stat.to_owned()).copied().unwrap_or(100.0)
    }

    fn is_curved_or_capped(&self, stat: &str) -> bool {
        self.curve_of(stat).is_some() || self.ceiling_of(stat).is_some()
    }

    fn curve_of(&self, stat: &str) -> Option<f64> {
        self.bonus_curves
            .get(&stat.to_owned())
            .copied()
            .filter(|k| *k > 0.0)
    }

    fn ceiling_of(&self, stat: &str) -> Option<f64> {
        self.bonus_ceilings
            .get(&stat.to_owned())
            .copied()
            .filter(|c| *c >= 0.0)
    }

    fn track_numeric_sign(&mut self, stat: &str, q: i64) {
        if q == 0 || !self.is_curved_or_capped(stat) {
            return;
        }
        let key = stat.to_owned();
        if q > 0 {
            let prev = self.num_pos.get(&key).copied().unwrap_or(0);
            self.num_pos.insert(key, prev + q);
        } else {
            let prev = self.num_neg.get(&key).copied().unwrap_or(0);
            self.num_neg.insert(key, prev + q);
        }
    }

    fn sum_mods(&self, stat: &str, pred: impl Fn(&StoredMod) -> bool) -> f64 {
        let Some(list) = self.mods.get(&stat.to_owned()) else {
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
            if !self.held_effects.contains(ef) {
                self.held_effects.push(ef.clone());
            }
        }
    }

    pub(super) fn push_phase(&mut self, label: &'static str) {
        self.phase_trace.push(label);
    }

    pub(super) fn finalize_pre_item_split(&mut self) {
        self.num_sums_no_item = self.num_sums.clone();
        self.split_item_sums = true;
    }

    pub(super) fn set_cached_control(&mut self, ctrl: ControlResult) {
        self.cached_control = Some(ctrl);
    }
}

/// Splits `art_cost_pct` values with `|v| > 95.0` into `±95.0` chunks plus remainder.
pub fn chunk_combat_kv(key: &str, value: f64, out: &mut Vec<(String, f64)>) {
    if key == "art_cost_pct" && value.abs() > ART_COST_PCT_CHUNK {
        let mut rem = value;
        while rem.abs() > ART_COST_PCT_CHUNK {
            let chunk = if rem > 0.0 {
                ART_COST_PCT_CHUNK
            } else {
                -ART_COST_PCT_CHUNK
            };
            out.push((key.to_owned(), chunk));
            rem -= chunk;
        }
        if rem.abs() > 1e-12 {
            out.push((key.to_owned(), rem));
        }
    } else {
        out.push((key.to_owned(), value));
    }
}

/// Resolves grid precision for `stat` from `character_stat_labels` (default `0.01`).
#[must_use]
pub fn stat_precision(gd: &GameData, stat: &str) -> f64 {
    let key = stat.to_owned();
    if let Some(p) = gd.character_stat_labels.precision_overrides.get(&key)
        && *p > 0.0
    {
        return *p;
    }
    if let Some(label) = gd.character_stat_labels.labels.get(&key)
        && let Some(p) = gd.character_stat_labels.precision_by_unit.get(&label.unit)
        && *p > 0.0
    {
        return *p;
    }
    0.01
}

fn derived_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.character_attributes
        .sections
        .get(&"derived".to_owned())
        .and_then(|d| d.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}
