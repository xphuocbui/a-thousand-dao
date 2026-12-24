//! Pure equipment slot assignment and legality (`EquipSlots` parity).
//!
//! Base slots (`weapon`, `armour`, `ring`, `necklace`) are free; extra slots depend on
//! realm, `than_thuc`, and `artifact_slots` from base-slot pieces only — extra-slot pieces
//! can NEVER open their own slot.

use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};

use crate::items::stats;

/// Canonical extra-slot identifier.
pub const EXTRA_SLOT: &str = "extra";

/// Configuration for base equipment slots, role matching, and extra-slot scaling.
#[derive(Debug, Clone, PartialEq)]
pub struct EquipConfig {
    /// Base slot names and capacities in deterministic order.
    pub base_slots: Vec<(String, u32)>,
    /// Slot name -> accepted artifact roles.
    pub slot_roles: OrdMap<String, Vec<String>>,
    /// Artifact base slug -> roles list.
    pub base_roles: OrdMap<String, Vec<String>>,
    /// Free extra slots indexed by realm (`0..=4`).
    pub extra_slots_by_realm: Vec<i64>,
    /// `than_thuc` divisor step per extra slot.
    pub artifact_slot_sense_step: f64,
    /// Reference `than_thuc` scale per realm (`0..=4`).
    pub ds_ref_by_realm: Vec<f64>,
    /// Extra slots granted by capability #2 (if held).
    pub cap2_slots: i64,
    /// Extra slots granted by capability #3 (if held).
    pub cap3_slots: i64,
}

impl EquipConfig {
    /// Builds an [`EquipConfig`] from live [`GameData`] (`items_artifacts.equip` + `bases[].roles` + realm `than_thuc_mult`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let eq = &gd.items_artifacts.equip;
        if eq.is_empty() && gd.items_artifacts.bases.is_empty() {
            return Self::default();
        }
        let mut base_slots: Vec<(String, u32)> = Vec::new();
        if let Some(bs) = eq.get("base_slots").and_then(DataVal::as_map) {
            for (k, v) in bs.iter() {
                if let Some(cap) = v.as_i64() {
                    base_slots.push((k.clone(), cap.max(0) as u32));
                }
            }
        }
        if base_slots.is_empty() {
            base_slots = Self::default().base_slots;
        }
        let mut slot_roles: OrdMap<String, Vec<String>> = OrdMap::new();
        if let Some(sr) = eq.get("slot_roles").and_then(DataVal::as_map) {
            for (k, v) in sr.iter() {
                if let Some(list) = v.as_list() {
                    let roles: Vec<String> = list
                        .iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect();
                    slot_roles.insert(k.clone(), roles);
                }
            }
        }
        if slot_roles.is_empty() {
            slot_roles = Self::default().slot_roles;
        }
        let mut base_roles: OrdMap<String, Vec<String>> = OrdMap::new();
        for b in &gd.items_artifacts.bases {
            if let Some(bid) = b.get("id").and_then(DataVal::as_str)
                && let Some(list) = b.get("roles").and_then(DataVal::as_list)
            {
                let roles: Vec<String> = list
                    .iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect();
                base_roles.insert(bid.to_owned(), roles);
            }
        }
        let extra_slots_by_realm: Vec<i64> = eq
            .get("extra_slots_by_realm")
            .and_then(DataVal::as_list)
            .map(|list| list.iter().filter_map(DataVal::as_i64).collect())
            .filter(|v: &Vec<i64>| !v.is_empty())
            .unwrap_or_else(|| vec![2, 3, 4, 5, 6]);
        let sense_step_base = eq
            .get("artifact_slot_sense_step")
            .and_then(DataVal::as_f64)
            .unwrap_or(1.75);
        let sense_ref_talent = eq
            .get("sense_ref_talent")
            .and_then(DataVal::as_f64)
            .unwrap_or(45.0);
        let ds_ref_by_realm: Vec<f64> = if !gd.realms.is_empty() {
            gd.realms
                .iter()
                .map(|(_, _, r)| r.than_thuc_mult.max(1e-6))
                .collect()
        } else {
            vec![1.0, 3.0, 10.0, 30.0, 100.0]
        };
        let cap2_slots = crate::dao::capability_param_f64(gd, 2, "extra_slots", 1.0) as i64;
        let cap3_slots = crate::dao::capability_param_f64(gd, 3, "extra_slots", 1.0) as i64;
        Self {
            base_slots,
            slot_roles,
            base_roles,
            extra_slots_by_realm,
            artifact_slot_sense_step: sense_step_base * sense_ref_talent,
            ds_ref_by_realm,
            cap2_slots,
            cap3_slots,
        }
    }
}

impl Default for EquipConfig {
    fn default() -> Self {
        let mut slot_roles = OrdMap::new();
        slot_roles.insert(
            "weapon".to_owned(),
            vec![
                "attack".to_owned(),
                "offense".to_owned(),
                "weapon".to_owned(),
            ],
        );
        slot_roles.insert(
            "armour".to_owned(),
            vec![
                "defense".to_owned(),
                "armour".to_owned(),
                "guard".to_owned(),
            ],
        );
        slot_roles.insert(
            "ring".to_owned(),
            vec![
                "utility".to_owned(),
                "ring".to_owned(),
                "support".to_owned(),
            ],
        );
        slot_roles.insert(
            "necklace".to_owned(),
            vec![
                "utility".to_owned(),
                "necklace".to_owned(),
                "soul".to_owned(),
            ],
        );
        Self {
            base_slots: vec![
                ("weapon".to_owned(), 1),
                ("armour".to_owned(), 1),
                ("ring".to_owned(), 2),
                ("necklace".to_owned(), 1),
            ],
            slot_roles,
            base_roles: OrdMap::new(),
            extra_slots_by_realm: vec![0, 1, 2, 3, 4],
            artifact_slot_sense_step: 100.0,
            ds_ref_by_realm: vec![1.0, 3.0, 10.0, 30.0, 100.0],
            cap2_slots: 1,
            cap3_slots: 1,
        }
    }
}

/// Result of assigning worn items into base, extra, and unslotted overflow slots.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ControlResult {
    /// Item ID -> assigned slot (`"weapon"`, `"armour"`, `"ring"`, `"necklace"`, or `"extra"`).
    pub slot_of: OrdMap<String, String>,
    /// Controlled items sitting in base slots (in equip order).
    pub base_used: Vec<String>,
    /// Controlled items sitting in extra slots (in equip order).
    pub extra: Vec<String>,
    /// Overflow items equipped beyond the extra-slot limit (dormant, contribute no stats).
    pub unslotted: Vec<String>,
    /// All controlled item IDs (`base_used` followed by `extra`).
    pub used: Vec<String>,
    /// Total computed extra-slot limit.
    pub limit: i64,
    /// Effective `than_thuc` used to compute `limit` (includes base-slot grants only).
    pub than_thuc_used: f64,
}

/// Returns `true` if `item` is legally allowed inside `slot` under `cfg`.
#[must_use]
pub fn can_equip_in_slot(item: &ItemRecord, slot: &str, cfg: &EquipConfig) -> bool {
    if slot == EXTRA_SLOT {
        return true;
    }
    let Some(accepted) = cfg.slot_roles.get(&slot.to_owned()) else {
        return false;
    };
    if let Some(base) = item.base.as_deref()
        && let Some(roles) = cfg.base_roles.get(&base.to_owned())
    {
        return roles.iter().any(|r| accepted.iter().any(|a| a == r));
    }
    if let Some(kind) = item.kind.as_deref() {
        if kind == slot {
            return true;
        }
        if accepted.iter().any(|a| a == kind) {
            return true;
        }
    }
    if let Some(tags) = &item.tags {
        let val = DataVal::from_json(tags);
        if let Some(list) = val.as_list() {
            for t in list {
                if let Some(ts) = t.as_str()
                    && accepted.iter().any(|a| a == ts)
                {
                    return true;
                }
            }
        }
    }
    false
}

/// Extra parameters controlling [`controlled`].
#[derive(Debug, Clone)]
pub struct ControlOptions<'a> {
    /// Pre-computed base `than_thuc` before base-slot `than_thuc_pct`.
    pub base_than_thuc: f64,
    /// Sheet-level `artifact_slots` bonus (excluding extra-slot pieces).
    pub extra_artifact_slots: i64,
    /// Whether `single_artifact` limits the wearer to 1 active piece.
    pub single_artifact: bool,
    /// Slot & scaling configuration.
    pub cfg: &'a EquipConfig,
}

/// Resolves equipped item slot assignments and extra-slot control limits.
///
/// Matches `EquipSlots` invariants:
/// - Base-slot grants of `artifact_slots` and `than_thuc_pct` count toward `limit`.
/// - Extra-slot grants NEVER count toward `limit` (no item opens its own slot).
/// - `single_artifact` (if `true`) caps controlled extra slots to `0` and leaves at most 1 piece active.
#[must_use]
pub fn controlled(
    person: &PersonRecord,
    _gd: &GameData,
    items: &[ItemRecord],
    equipped_ids: &[String],
    opts: &ControlOptions<'_>,
) -> ControlResult {
    let base_than_thuc = opts.base_than_thuc;
    let extra_artifact_slots = opts.extra_artifact_slots;
    let single_artifact = opts.single_artifact;
    let cfg = opts.cfg;
    let by_id: OrdMap<String, &ItemRecord> =
        items
            .iter()
            .map(|it| (it.id.clone(), it))
            .fold(OrdMap::new(), |mut acc, (k, v)| {
                acc.insert(k, v);
                acc
            });

    let pins = extract_pins(person);
    let mut remaining_caps: OrdMap<String, u32> = OrdMap::new();
    for (slot, cap) in &cfg.base_slots {
        remaining_caps.insert(slot.clone(), *cap);
    }

    let mut result = ControlResult::default();
    let mut pending_extra: Vec<String> = Vec::new();
    let mut base_slot_bonus_slots = 0_i64;
    let mut base_slot_than_thuc_pct = 0.0_f64;

    let mut ordered_ids: Vec<String> = if equipped_ids.is_empty() {
        extract_equipped_ids(person)
    } else {
        equipped_ids.to_vec()
    };
    ordered_ids.retain(|id| {
        by_id.get(id).is_some_and(|it| {
            it.extras.get("destroyed_year").is_none_or(|v| v.is_null())
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
        })
    });

    if single_artifact {
        if let Some(first_id) = ordered_ids.first() {
            result.slot_of.insert(first_id.clone(), "weapon".to_owned());
            result.base_used.push(first_id.clone());
            result.used.push(first_id.clone());
        }
        for id in ordered_ids.into_iter().skip(1) {
            result.unslotted.push(id);
        }
        result.limit = 0;
        result.than_thuc_used = base_than_thuc;
        return result;
    }

    // Pass 1: honor explicit pins to fitting base slots.
    let mut assigned = OrdMap::new();
    for id in &ordered_ids {
        let Some(item) = by_id.get(id) else {
            continue;
        };
        if let Some(pinned) = pins.get(id)
            && pinned != EXTRA_SLOT
            && can_equip_in_slot(item, pinned, cfg)
            && let Some(cap) = remaining_caps.get_mut(pinned)
            && *cap > 0
        {
            *cap -= 1;
            assigned.insert(id.clone(), pinned.clone());
        }
    }

    // Pass 2: assign remaining unpinned items to first fitting free base slot, else extra queue.
    for id in &ordered_ids {
        if assigned.contains_key(id) {
            continue;
        }
        let Some(item) = by_id.get(id) else {
            continue;
        };
        let pinned_extra = pins.get(id).is_some_and(|p| p == EXTRA_SLOT);
        let mut placed = false;
        if !pinned_extra {
            for (slot, _) in &cfg.base_slots {
                if can_equip_in_slot(item, slot, cfg)
                    && let Some(cap) = remaining_caps.get_mut(slot)
                    && *cap > 0
                {
                    *cap -= 1;
                    assigned.insert(id.clone(), slot.clone());
                    placed = true;
                    break;
                }
            }
        }
        if !placed {
            pending_extra.push(id.clone());
        }
    }

    // Base-slot pieces contribute to slot limit; extra-slot pieces NEVER do.
    for id in &ordered_ids {
        if let Some(slot) = assigned.get(id)
            && let Some(item) = by_id.get(id)
        {
            result.slot_of.insert(id.clone(), slot.clone());
            result.base_used.push(id.clone());
            result.used.push(id.clone());
            base_slot_bonus_slots += gmath::floori(stats::total(item, "artifact_slots"));
            base_slot_than_thuc_pct += stats::total(item, "than_thuc_pct");
        }
    }

    let r_idx = person.realm_index.max(0) as usize;
    let realm_extra = cfg
        .extra_slots_by_realm
        .get(r_idx.min(cfg.extra_slots_by_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(0);
    let ds_ref = cfg
        .ds_ref_by_realm
        .get(r_idx.min(cfg.ds_ref_by_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(1.0)
        .max(1e-6);
    let eff_than_thuc = (base_than_thuc * (1.0 + base_slot_than_thuc_pct / 100.0)).max(0.0);
    let sense_step = (cfg.artifact_slot_sense_step * ds_ref).max(1e-6);
    let sense_slots = gmath::floori(eff_than_thuc / sense_step).max(0);
    let has_natal = person
        .natal_item_id
        .as_deref()
        .is_some_and(|s| !s.is_empty());
    let cap_slots = (if has_cap(person, 2) {
        cfg.cap2_slots
    } else {
        0
    }) + (if has_cap(person, 3) && has_natal {
        cfg.cap3_slots
    } else {
        0
    });

    let limit =
        (realm_extra + sense_slots + extra_artifact_slots + base_slot_bonus_slots + cap_slots)
            .max(0);
    result.limit = limit;
    result.than_thuc_used = eff_than_thuc;

    // Place natal item first in the extra pool (matching v1 equip_slots.gd:312-316).
    if let Some(natal_id) = person.natal_item_id.as_deref()
        && let Some(pos) = pending_extra.iter().position(|id| id == natal_id)
    {
        let natal = pending_extra.remove(pos);
        pending_extra.insert(0, natal);
    }

    for (idx, id) in pending_extra.into_iter().enumerate() {
        if (idx as i64) < limit {
            result.slot_of.insert(id.clone(), EXTRA_SLOT.to_owned());
            result.extra.push(id.clone());
            result.used.push(id);
        } else {
            result.unslotted.push(id);
        }
    }

    result
}

/// Extracts equipped item IDs stored on [`PersonRecord::equipped`].
#[must_use]
pub fn extract_equipped_ids(person: &PersonRecord) -> Vec<String> {
    let Some(raw) = &person.equipped else {
        return Vec::new();
    };
    let val = DataVal::from_json(raw);
    match val {
        DataVal::List(items) => items
            .iter()
            .filter_map(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
        DataVal::Map(map) => map
            .values()
            .filter_map(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    }
}

fn extract_pins(person: &PersonRecord) -> OrdMap<String, String> {
    let mut pins = OrdMap::new();
    let Some(map) = &person.equip_slots else {
        return pins;
    };
    for (item_id, slot) in map.iter() {
        if !slot.is_empty() {
            pins.insert(item_id.clone(), slot.clone());
        }
    }
    pins
}

fn has_cap(person: &PersonRecord, cap_id: i64) -> bool {
    let Some(raw) = &person.capabilities else {
        return false;
    };
    let val = DataVal::from_json(raw);
    match val {
        DataVal::List(list) => list.iter().any(|v| v.as_i64() == Some(cap_id)),
        DataVal::Map(map) => map
            .get(&cap_id.to_string())
            .and_then(DataVal::as_bool)
            .unwrap_or(false),
        _ => false,
    }
}
