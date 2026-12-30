//! Cached immutable [`StatSheetMeta`] derived from [`GameData`] so `StatSheet::new`
//! avoids cloning ~150+ precision keys, `bonus_curves`, and `bonus_ceilings` on every build.

use std::sync::{Arc, Mutex, PoisonError};

use sim_core::OrdMap;
use sim_core::rng::FNV1A_64_OFFSET_BASIS;
use sim_data::{DataVal, GameData};

use super::stat_sheet::{ModKind, ModSource};
use super::stat_sheet_phases::stat_precision;

impl ModKind {
    /// Total number of [`ModKind`] variants.
    pub const COUNT: usize = 10;

    /// Deterministic dense array index (`0..Self::COUNT`) for numeric-mode per-kind tracking.
    #[must_use]
    pub const fn index(self) -> usize {
        match self {
            Self::General => 0,
            Self::Tree => 1,
            Self::Perk => 2,
            Self::Item => 3,
            Self::ItemSideTree => 4,
            Self::Tie => 5,
            Self::Interaction => 6,
            Self::Tribulation => 7,
            Self::QuestBoon => 8,
            Self::Way => 9,
        }
    }
}

/// Read-only precision, curve, ceiling, and clamp metadata shared across [`super::StatSheet`] builds.
#[derive(Debug, Clone)]
pub struct StatSheetMeta {
    pub(super) units: OrdMap<String, f64>,
    pub(super) bonus_curves: OrdMap<String, f64>,
    pub(super) bonus_ceilings: OrdMap<String, f64>,
    pub(super) tree_bt_k: f64,
    pub(super) talent_min: f64,
    pub(super) talent_max: f64,
}

static META_CACHE: Mutex<Option<(u64, Arc<StatSheetMeta>)>> = Mutex::new(None);

impl StatSheetMeta {
    /// Builds an immutable [`StatSheetMeta`] snapshot from `gd` without consulting the cache.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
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
            units,
            bonus_curves: gd.character_attributes.bonus_curves.clone(),
            bonus_ceilings: gd.character_attributes.bonus_ceilings.clone(),
            tree_bt_k,
            talent_min,
            talent_max,
        }
    }

    /// Returns a shared cached [`Arc<StatSheetMeta>`] keyed by a deterministic fingerprint of `gd`.
    #[must_use]
    pub fn cached(gd: &GameData) -> Arc<Self> {
        let fp = fingerprint(gd);
        let mut guard = META_CACHE.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some((cached_fp, ref meta)) = *guard
            && cached_fp == fp
        {
            return Arc::clone(meta);
        }
        let meta = Arc::new(Self::from_game_data(gd));
        *guard = Some((fp, Arc::clone(&meta)));
        meta
    }
}

/// Clears the single-slot [`StatSheetMeta`] cache (intended for tests or hot-reloaded data).
pub fn clear_stat_sheet_meta_cache() {
    let mut guard = META_CACHE.lock().unwrap_or_else(PoisonError::into_inner);
    *guard = None;
}

fn derived_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn fingerprint(gd: &GameData) -> u64 {
    let mut h = FNV1A_64_OFFSET_BASIS;
    let mix_u64 = |h: &mut u64, v: u64| {
        *h ^= v;
        *h = h.wrapping_mul(0x0000_0100_0000_01b3);
    };
    let mix_str = |h: &mut u64, s: &str| {
        let (chunks, rem) = s.as_bytes().as_chunks::<8>();
        for c in chunks {
            *h ^= u64::from_le_bytes(*c);
            *h = h.wrapping_mul(0x0000_0100_0000_01b3);
        }
        if !rem.is_empty() {
            let mut tail = [0_u8; 8];
            tail[..rem.len()].copy_from_slice(rem);
            *h ^= u64::from_le_bytes(tail);
            *h = h.wrapping_mul(0x0000_0100_0000_01b3);
        }
        *h ^= s.len() as u64;
        *h = h.wrapping_mul(0x0000_0100_0000_01b3);
    };

    mix_u64(&mut h, gd.character_stat_labels.labels.len() as u64);
    for (k, v) in gd.character_stat_labels.labels.iter() {
        mix_str(&mut h, k);
        mix_str(&mut h, &v.unit);
    }
    mix_u64(
        &mut h,
        gd.character_stat_labels.precision_by_unit.len() as u64,
    );
    for (k, v) in gd.character_stat_labels.precision_by_unit.iter() {
        mix_str(&mut h, k);
        mix_u64(&mut h, v.to_bits());
    }
    mix_u64(
        &mut h,
        gd.character_stat_labels.precision_overrides.len() as u64,
    );
    for (k, v) in gd.character_stat_labels.precision_overrides.iter() {
        mix_str(&mut h, k);
        mix_u64(&mut h, v.to_bits());
    }
    mix_u64(&mut h, gd.character_attributes.bonus_curves.len() as u64);
    for (k, v) in gd.character_attributes.bonus_curves.iter() {
        mix_str(&mut h, k);
        mix_u64(&mut h, v.to_bits());
    }
    mix_u64(&mut h, gd.character_attributes.bonus_ceilings.len() as u64);
    for (k, v) in gd.character_attributes.bonus_ceilings.iter() {
        mix_str(&mut h, k);
        mix_u64(&mut h, v.to_bits());
    }
    mix_u64(&mut h, gd.dao_do_tree.tree_breakthrough_k as u64);
    mix_u64(
        &mut h,
        derived_f64(gd, "effective_talent_min", 1.0).to_bits(),
    );
    mix_u64(
        &mut h,
        derived_f64(gd, "effective_talent_max", 150.0).to_bits(),
    );
    h
}

/// Zero-allocation comparator matching oracle `stat + "|" + ",".join(scope)` (`stat_sheet.gd:267`).
fn scope_key_bytes(m: &ModSource) -> impl Iterator<Item = u8> + '_ {
    let scope_iter = m
        .scope
        .iter()
        .enumerate()
        .flat_map(|(i, s)| (i > 0).then_some(b',').into_iter().chain(s.bytes()));
    m.stat
        .bytes()
        .chain(std::iter::once(b'|'))
        .chain(scope_iter)
}

pub(super) fn cmp_scope_key(a: &ModSource, b: &ModSource) -> std::cmp::Ordering {
    scope_key_bytes(a).cmp(scope_key_bytes(b))
}

pub(super) fn has_base_effect(list: &[String], effect: &str) -> bool {
    let base = crate::dao::base_effect_name(effect);
    list.iter().any(|e| crate::dao::base_effect_name(e) == base)
}

pub(super) fn merge_tagged_held(
    held: &mut Vec<String>,
    tagged: &mut Vec<String>,
    effects: &[String],
) {
    for ef in effects {
        if !has_base_effect(held, ef) {
            held.push(ef.clone());
            if !has_base_effect(tagged, ef) {
                tagged.push(ef.clone());
            }
        }
    }
}
