//! Auxiliary `DaoDoView` and `DaoSideTreeDto` metadata helpers split from `dao.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::side_tree::{ItemEntryView, TechEntryView};
use sim_rules::dao::tree::respec_unit_cost_lt;
use sim_rules::dao::way::{DaoWayCatalog, has_avatar_fifth_dao};
use sim_rules::dao::way_tables::AVATAR_GLIMPSE_KEY;
use sim_state::{SessionState, WorldDb};

use super::dao_helpers::way_state_from_person;
use super::is_fixed_way_glimpse;
use crate::views::dao_node_detail::{count_respec_pills, mastery_budget_for_person};
use crate::views::realm_display_name;

const FALLBACK_MASTERY_BY_REALM: [u32; 5] = [0, 1, 2, 4, 8];

/// Resolved extra fields for [`sim_api::DaoDoView`] (Audit 9 wire parity).
pub(super) struct DaoDoViewExtras {
    pub respec_pills: u32,
    pub realm_index: i32,
    pub realm_label: String,
    pub mastery_budget: u32,
    pub mastery_remaining: u32,
    pub has_fifth_dao_slot: bool,
    pub avatar_way_id: Option<String>,
    pub is_avatar_glimpse: bool,
    pub max_rerolls: u32,
    pub resumed: bool,
}

pub(super) struct DaoViewExtrasInput<'a> {
    pub person: &'a PersonRecord,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
    pub active_masteries: &'a OrdMap<u32, String>,
    pub has_pending_glimpse: bool,
    pub pending_rerolls_used: u32,
}

/// Computes authoritative `DaoDoView` extras without inflating `dao.rs` past the LOC cap.
#[must_use]
pub(super) fn compute_dao_view_extras(input: &DaoViewExtrasInput<'_>) -> DaoDoViewExtras {
    let DaoViewExtrasInput {
        person,
        session,
        db,
        game_data,
        way_catalog,
        active_masteries,
        has_pending_glimpse,
        pending_rerolls_used,
    } = *input;
    let respec_pills = count_respec_pills(db, &person.id);
    let realm_index = person.realm_index as i32;
    let realm_label = realm_display_name(game_data, person.realm_index);

    let mastery_budget = match game_data {
        Some(gd) => mastery_budget_for_person(person, gd),
        None => {
            let bonus = person
                .bonus_mastery_points
                .map(|v| v.max(0) as u32)
                .unwrap_or(0);
            let idx = (person.realm_index.clamp(0, 4)) as usize;
            FALLBACK_MASTERY_BY_REALM[idx].saturating_add(bonus)
        }
    };
    let spent_masteries = u32::try_from(active_masteries.len()).unwrap_or(u32::MAX);
    let mastery_remaining = mastery_budget.saturating_sub(spent_masteries);

    let way_state = way_state_from_person(person, db);
    let owned_cat;
    let cat_opt = if let Some(c) = way_catalog {
        Some(c)
    } else if let Some(gd) = game_data {
        owned_cat = DaoWayCatalog::from_game_data_unchecked(gd);
        Some(&owned_cat)
    } else {
        None
    };
    let has_fifth_dao_slot = cat_opt.is_some_and(|c| has_avatar_fifth_dao(c, &way_state));
    let avatar_way_id = way_state.avatar_way_id.clone();

    let pending = &session.pending_way_glimpse;
    let is_avatar_glimpse = if has_pending_glimpse {
        pending.get("is_avatar").and_then(Value::as_bool) == Some(true)
            || pending.get("slot_key").and_then(Value::as_str) == Some(AVATAR_GLIMPSE_KEY)
            || (has_fifth_dao_slot && avatar_way_id.is_none() && way_state.ways_unlocked.len() >= 4)
    } else {
        has_fifth_dao_slot && avatar_way_id.is_none() && way_state.ways_unlocked.len() >= 4
    };

    let max_rerolls = if has_pending_glimpse {
        if is_fixed_way_glimpse(pending) {
            0
        } else {
            pending
                .get("max_rerolls")
                .and_then(Value::as_u64)
                .map_or(1, |n| n.min(u64::from(u32::MAX)) as u32)
        }
    } else {
        1
    };

    let resumed = has_pending_glimpse
        && (pending.get("resumed").and_then(Value::as_bool) == Some(true)
            || pending_rerolls_used > 0
            || pending
                .get("offers")
                .or_else(|| pending.get("offer"))
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty()));

    DaoDoViewExtras {
        respec_pills,
        realm_index,
        realm_label,
        mastery_budget,
        mastery_remaining,
        has_fifth_dao_slot,
        avatar_way_id,
        is_avatar_glimpse,
        max_rerolls,
        resumed,
    }
}

/// Resolves the primary element slug for a side-tree from its backing technique or item.
#[must_use]
pub(super) fn resolve_side_tree_element(
    kind: &str,
    source_id: &str,
    tech_views: &[TechEntryView],
    item_views: &[ItemEntryView],
    db: &WorldDb,
) -> Option<String> {
    if kind == "item" {
        let item_id = item_views
            .iter()
            .find(|it| it.id == source_id)
            .map(|it| it.id.as_str())
            .unwrap_or(source_id);
        let iid = item_id.parse::<sim_core::ItemId>().ok()?;
        let rec = db.items.get(iid)?;
        rec.element
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| {
                rec.elements
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|arr| arr.iter().filter_map(Value::as_str).find(|s| !s.is_empty()))
                    .map(str::to_owned)
            })
    } else {
        tech_views
            .iter()
            .find(|t| t.key == source_id || t.tech_id == source_id)
            .and_then(|t| {
                t.names
                    .iter()
                    .map(String::as_str)
                    .map(str::trim)
                    .find(|s| !s.is_empty())
            })
            .map(str::to_owned)
    }
}

/// Resolves the per-rank LT respec fee for side-tree nodes at `person`'s realm.
#[must_use]
pub(super) fn side_tree_respec_cost_lt(person: &PersonRecord, gd: Option<&GameData>) -> u32 {
    respec_unit_cost_lt(person.realm_index.max(0) as u32, gd).clamp(0, i64::from(u32::MAX)) as u32
}
