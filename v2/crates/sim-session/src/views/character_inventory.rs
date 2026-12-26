//! Extracted `InventoryView` builder split from `views/character.rs` (`<= 780` LOC,
//! `RC505-P2-13`, `RC505-P3-07`).

use serde_json::Value;
use sim_api::{InventoryView, ItemCardDto};
use sim_core::{OrdMap, text_norm};
use sim_data::{GameData, ItemRecord};
use sim_rules::character::StatSheet;
use sim_rules::items;
use sim_state::{SessionState, WorldDb};

use super::character_sheet::{build_full_character_sheet_with_graphs, build_set_bonuses};
use crate::views::fight::fight_compile::CompileGraphs;
use crate::views::{
    equipped_slot_map, is_item_not_lost_or_destroyed, item_template_id, len_u32, resolve_person_id,
};

/// True when `it` is a breakthrough pill (`effect.type == "breakthrough"`) or a breakthrough
/// recipe's main herb (`IC-W15-M4-01`).
fn is_bt_item(it: &ItemRecord, k_low: &str, gd: &GameData) -> bool {
    let tpl = item_template_id(it).unwrap_or("");
    if tpl.is_empty() {
        return false;
    }
    match k_low {
        "pill" => gd.items_recipes.recipes.get_by_key(tpl).is_some_and(|r| {
            r.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("breakthrough")
        }),
        "herb" => sim_world::economy::goods::goods_catalogue()
            .is_some_and(|c| c.is_breakthrough_main_herb(tpl)),
        _ => false,
    }
}

/// Query parameters for paginated [`build_inventory_with_graphs`] calls.
#[derive(Clone, Copy, Default)]
pub struct InventoryQuery<'a> {
    pub filter: Option<&'a str>,
    pub category: Option<&'a str>,
    pub offset: u32,
    pub limit: u32,
}

/// Builds a live paginated [`InventoryView`] for the active player.
#[must_use]
pub fn build_inventory(
    filter: Option<&str>,
    category: Option<&str>,
    offset: u32,
    limit: u32,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> InventoryView {
    build_inventory_with_graphs(
        InventoryQuery {
            filter,
            category,
            offset,
            limit,
        },
        session,
        db,
        game_data,
        CompileGraphs::default(),
    )
}

/// Builds a live paginated [`InventoryView`] reusing cached Dao/Mastery/Way graphs (`RC505-P2-13`).
#[must_use]
pub fn build_inventory_with_graphs(
    query: InventoryQuery<'_>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> InventoryView {
    let InventoryQuery {
        filter,
        category,
        offset,
        limit,
    } = query;
    let Some(pid) = resolve_person_id(None, session, db) else {
        return InventoryView {
            filter: filter.map(str::to_owned),
            category: category.map(str::to_owned),
            offset,
            limit,
            total: 0,
            items: Vec::new(),
            set_bonuses: Vec::new(),
            material_count: 0,
            pill_count: 0,
            balance_lt: 0.0,
        };
    };
    let Some(person) = db.people.get(pid) else {
        return InventoryView {
            filter: filter.map(str::to_owned),
            category: category.map(str::to_owned),
            offset,
            limit,
            total: 0,
            items: Vec::new(),
            set_bonuses: Vec::new(),
            material_count: 0,
            pill_count: 0,
            balance_lt: 0.0,
        };
    };

    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);
    let slot_map = equipped_slot_map(person);
    let mut item_to_slot: OrdMap<String, String> = OrdMap::new();
    for (slot, iid) in slot_map.iter() {
        item_to_slot.insert(iid.clone(), slot.clone());
    }

    let mut material_count = 0_u32;
    let mut pill_count = 0_u32;
    let mut item_by_id: OrdMap<String, ItemRecord> = OrdMap::new();
    let mut cards = Vec::new();
    let folded_query = filter.map(text_norm::fold).filter(|s| !s.is_empty());
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");

    let owned_all: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))
        .cloned()
        .collect();
    // RC15-5C-20: lost items never contribute to the compiled sheet; cards still list them
    // flagged `lost: true` (`IC-W15-M4-01`).
    let sheet_items: Vec<ItemRecord> = owned_all
        .iter()
        .filter(|it| is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let sheet = game_data
        .map(|d| build_full_character_sheet_with_graphs(person, db, d, &sheet_items, graphs));
    let ctrl = sheet.as_ref().and_then(StatSheet::cached_control);
    let protected_ids = sim_world::economy::outbound::protected_item_ids(person);
    let player_loc = person.location_id.as_deref().unwrap_or("");

    for it in &owned_all {
        item_by_id.insert(it.id.clone(), it.clone());
        let kind = it.kind.clone().unwrap_or_else(|| "misc".to_owned());
        let k_low = kind.to_ascii_lowercase();
        let is_material = matches!(
            k_low.as_str(),
            "material" | "ore" | "spirit_ore" | "mineral" | "beast_mat"
        ) || k_low.contains("material");
        if is_material {
            material_count = material_count.saturating_add(1);
        } else if k_low == "pill" {
            pill_count = pill_count.saturating_add(1);
        }
        if let Some(ref cat) = cat_filter {
            let matches_cat = match cat.as_str() {
                "manual" | "manuals" => matches!(
                    k_low.as_str(),
                    "manual"
                        | "cong_phap"
                        | "diagram"
                        | "diagram_manual"
                        | "blueprint"
                        | "artifact_blueprint"
                        | "pattern"
                        | "talisman_pattern"
                ),
                "material" | "materials" => is_material,
                _ => k_low.contains(cat),
            };
            if !matches_cat {
                continue;
            }
        }
        let name = it.name.clone().unwrap_or_else(|| it.id.clone());
        if let Some(ref q) = folded_query {
            let hay = text_norm::fold(&format!("{name} {kind} {}", it.id));
            if !hay.contains(q) {
                continue;
            }
        }
        let eq_slot = item_to_slot.get(&it.id).cloned();
        let is_eq = eq_slot.is_some();
        let reserved = it.reserved.unwrap_or(false);
        let consigned = it.consigned.unwrap_or(false);
        let overflow = is_eq && ctrl.is_some_and(|c| c.unslotted.iter().any(|u| u == &it.id));
        let controlled = !reserved
            && !consigned
            && (!is_eq || ctrl.is_none_or(|c| !overflow && c.used.iter().any(|u| u == &it.id)));
        let stat_labels = items::all_lines(it)
            .into_iter()
            .take(6)
            .map(|line| format!("{}: {:+.2}", line.stat, line.value))
            .collect();
        let set_id = it
            .named
            .as_deref()
            .filter(|s| !s.is_empty())
            .and_then(|named| {
                gd.items_sets
                    .sets
                    .iter()
                    .find(|(_, _, def)| def.pieces.iter().any(|p| p == named))
                    .map(|(_, sk, _)| sk.to_owned())
            });
        let attuned_way_id = it
            .extras
            .get("way_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let is_living_companion = matches!(
            k_low.as_str(),
            "beast" | "spirit_beast" | "beast_companion" | "insect_colony" | "colony"
        ) || it.extras.get("is_beast").and_then(Value::as_bool)
            == Some(true);
        let outbound_ok = !is_living_companion
            && !consigned
            && !it
                .owner_id
                .as_deref()
                .is_some_and(|o| o.starts_with("auction:"))
            && !protected_ids.iter().any(|p| p == &it.id)
            && !sim_world::economy::outbound::is_planted_herb(it)
            && !it.bound.unwrap_or(false)
            && !reserved
            && !sim_world::economy::outbound::is_spent_phu_bao(it);
        let is_non_fungible = sim_world::economy::market_eval::is_non_fungible(it);
        let is_hot = it
            .extras
            .get("sect_owner_id")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
            || it
                .extras
                .get("contraband_tag")
                .and_then(Value::as_str)
                .is_some_and(|s| !s.is_empty())
            || it
                .extras
                .get("contraband_tags")
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty());
        let v_app = sim_world::economy::market_eval::v_appraised(it);
        let fence_eligible = outbound_ok
            && (is_non_fungible || is_hot)
            && v_app.max(it.value.unwrap_or(0.0).floor() as i64) > 0;
        let forbidden_here = !player_loc.is_empty()
            && sim_world::economy::outbound::is_forbidden_manual_here(db, it, player_loc);
        let consign_eligible = outbound_ok
            && !forbidden_here
            && is_non_fungible
            && !sim_world::economy::market_eval::is_t2_low_grade_junk(it)
            && v_app > 0;
        cards.push(ItemCardDto {
            id: it.id.clone(),
            name,
            kind,
            template_id: item_template_id(it).map(str::to_owned),
            element: it.element.clone(),
            grade: it.grade.unwrap_or(0) as i32,
            rarity: it.rarity.unwrap_or(0) as i32,
            qty: it.qty.unwrap_or(1.0),
            value_lt: it.value.unwrap_or(0.0),
            equipped: is_eq,
            equipped_slot: eq_slot,
            bound: it.bound.unwrap_or(false),
            controlled,
            overflow,
            set_id,
            stat_labels,
            reserved,
            consigned,
            is_natal: person.natal_item_id.as_deref() == Some(it.id.as_str()),
            is_phu_bao: it.is_phu_bao == Some(true),
            attuned_way_id,
            is_non_fungible,
            fence_eligible: fence_eligible && it.lost != Some(true),
            consign_eligible: consign_eligible && it.lost != Some(true),
            charges: it.charges,
            max_charges: it.max_charges,
            appraised_lt: (v_app > 0).then_some(v_app as f64),
            lost: it.lost == Some(true),
            planted: sim_world::economy::outbound::is_planted_herb(it),
            is_bt: is_bt_item(it, &k_low, gd),
            tier: it
                .tier
                .map(|t| t.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32),
        });
    }

    let total = len_u32(cards.len());
    let applied_limit = limit.clamp(1, 500);
    let page: Vec<ItemCardDto> = cards
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
        .collect();

    let ctrl_used_opt = ctrl.map(|c| c.used.as_slice());
    let set_bonuses = build_set_bonuses(gd, &slot_map, ctrl_used_opt, &item_by_id);

    InventoryView {
        filter: filter.map(str::to_owned),
        category: category.map(str::to_owned),
        offset,
        limit: applied_limit,
        total,
        items: page,
        set_bonuses,
        material_count,
        pill_count,
        balance_lt: db.ledger.person_balance(pid),
    }
}
