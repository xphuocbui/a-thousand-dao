//! Extracted `InventoryView` builder split from `views/character.rs` (`<= 780` LOC,
//! `RC505-P2-13`, `RC505-P3-07`).

#[path = "character_inventory_extra.rs"]
mod extra;

pub(crate) use extra::market_for_place_readonly;
use extra::{
    ItemCardExtrasCtx, build_item_to_slot_map, is_junk_card_eligible, quote_item_pawn_offer,
    resolve_item_card_extras,
};
use serde_json::Value;
use sim_api::{InventoryView, ItemCardDto};
use sim_core::{OrdMap, text_norm};
use sim_data::{GameData, ItemRecord};
use sim_rules::character::StatSheet;
use sim_rules::items;
use sim_rules::items::slots::EquipConfig;
use sim_state::{SessionState, WorldDb};

use super::character_extra::compute_natal_info;
use super::character_sheet::{build_full_character_sheet_with_graphs, build_set_bonuses};
use crate::views::fight::fight_compile::CompileGraphs;
use crate::views::fight::fight_compile::fight_compile_extra::parse_known_diagrams;
use crate::views::{
    Lang, equipped_slot_map, humanize_stat_or_art_label, is_item_not_lost_or_destroyed,
    item_card_template_id, item_template_id, len_u32, resolve_abs_season, resolve_person_id,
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
    build_inventory_with_graphs_for_locale(query, "en", session, db, game_data, graphs)
}

/// Builds a localized live paginated [`InventoryView`] (`W21-00-W01`) reusing cached Dao/Mastery/Way graphs.
#[must_use]
pub fn build_inventory_with_graphs_for_locale(
    query: InventoryQuery<'_>,
    locale: &str,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> InventoryView {
    let lang = Lang::of(locale);
    let InventoryQuery {
        filter,
        category,
        offset,
        limit,
    } = query;
    let Some(pid) = resolve_person_id(None, session, db) else {
        return empty_inventory_view(filter, category, offset, limit);
    };
    let Some(person) = db.people.get(pid) else {
        return empty_inventory_view(filter, category, offset, limit);
    };

    let empty_gd = GameData::empty();
    let gd = game_data.unwrap_or(&empty_gd);
    let slot_map = equipped_slot_map(person);

    let mut material_count = 0_u32;
    let mut pill_count = 0_u32;
    let mut item_by_id: OrdMap<&str, &ItemRecord> = OrdMap::new();
    let folded_query = filter.map(text_norm::fold).filter(|s| !s.is_empty());
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all");

    let owned_all: Vec<&ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| {
            it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && !sim_world::economy::outbound::is_planted_herb(it)
        })
        .collect();
    // RC15-5C-20: lost items never contribute to the compiled sheet; cards still list them
    // flagged `lost: true` (`IC-W15-M4-01`).
    let sheet_items: Vec<ItemRecord> = owned_all
        .iter()
        .copied()
        .filter(|it| is_item_not_lost_or_destroyed(it))
        .cloned()
        .collect();
    let sheet = game_data
        .map(|d| build_full_character_sheet_with_graphs(person, db, d, &sheet_items, graphs));
    let ctrl = sheet.as_ref().and_then(StatSheet::cached_control);
    let mut item_to_slot = build_item_to_slot_map(person, ctrl, &slot_map);
    let protected_ids = sim_world::economy::outbound::protected_item_ids(person);
    let player_loc = person.location_id.as_deref().unwrap_or("");
    let abs_season = resolve_abs_season(session, db);
    let (natal_seasons, natal_bonus_pct, natal_paused) = compute_natal_info(person, gd, abs_season);
    let known_diag_map = parse_known_diagrams(person);
    let sealing_item_id = person
        .sealing_job
        .as_ref()
        .and_then(|sj| {
            sj.get("item_id")
                .or_else(|| sj.get("artifact_id"))
                .and_then(Value::as_str)
        })
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let consigned_count = len_u32(
        owned_all
            .iter()
            .filter(|it| it.consigned.unwrap_or(false))
            .count(),
    );

    // RC17-5C-08 / RC-W4R4-05: share one authoritative equipped-manual resolution with
    // `sim-world::economy::outbound` while keeping `overflow`/`controlled` gated on `slot_map`.
    for mid in sim_world::economy::outbound::equipped_manual_item_ids(db, person) {
        if !item_to_slot.contains_key(&mid) {
            item_to_slot.insert(mid, "manual".to_owned());
        }
    }
    let slotted_pb_id = person
        .slotted_phu_bao
        .as_ref()
        .and_then(|v| v.get("item_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let mut slotted_tal_ids: Vec<&str> = Vec::new();
    let mut slotted_tal_tpls: Vec<(&str, Option<i64>)> = Vec::new();
    if let Some(arr) = person.slotted_talismans.as_ref().and_then(Value::as_array) {
        for entry in arr {
            if let Some(s) = entry.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                slotted_tal_tpls.push((s, None));
                continue;
            }
            let explicit_id = entry
                .get("item_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if let Some(iid) = explicit_id
                && sheet_items.iter().any(|it| it.id == iid)
            {
                slotted_tal_ids.push(iid);
                continue;
            }
            if let Some(tpl) = entry
                .get("template_id")
                .or_else(|| entry.get("template"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                let tier = entry.get("tier").and_then(Value::as_i64);
                slotted_tal_tpls.push((tpl, tier));
            }
        }
    }
    for it in &sheet_items {
        if item_to_slot.contains_key(&it.id) {
            continue;
        }
        let is_slotted_pb = slotted_pb_id == Some(it.id.as_str());
        let is_slotted_tal = slotted_tal_ids.iter().any(|&id| id == it.id)
            || item_template_id(it).is_some_and(|tpl| {
                let k_low = it.kind.as_deref().unwrap_or("").to_ascii_lowercase();
                let is_tal_kind = k_low.contains("talisman") || it.is_phu_bao == Some(true);
                is_tal_kind
                    && slotted_tal_tpls.iter().any(|&(stpl, stier)| {
                        stpl == tpl && stier.is_none_or(|t| it.tier == Some(t))
                    })
            });
        if is_slotted_pb || is_slotted_tal {
            item_to_slot.insert(it.id.clone(), "talisman".to_owned());
        }
    }

    // Pass 1: count materials/pills/junk, index borrowed `&ItemRecord`s, and collect matching refs
    // BEFORE pagination so expensive `ItemCardDto` materialization only runs on the visible page (`T-147`).
    let mut matched: Vec<&ItemRecord> = Vec::new();
    let mut junk_pawn_count = 0_u32;
    let mut junk_pawn_total_lt = 0.0_f64;
    for &it in &owned_all {
        item_by_id.insert(it.id.as_str(), it);
        let kind_str = it.kind.as_deref().unwrap_or("misc");
        let k_low = kind_str.to_ascii_lowercase();
        let is_material = matches!(
            k_low.as_str(),
            "material" | "ore" | "spirit_ore" | "mineral" | "beast_mat"
        ) || k_low.contains("material");
        if is_material {
            material_count = material_count.saturating_add(1);
        } else if k_low == "pill" {
            pill_count = pill_count.saturating_add(1);
        }
        let outbound_p1 = !item_to_slot.contains_key(&it.id)
            && !protected_ids.iter().any(|p| p == &it.id)
            && !it.bound.unwrap_or(false)
            && !it.reserved.unwrap_or(false)
            && !it.consigned.unwrap_or(false)
            && !sim_world::economy::outbound::is_spent_phu_bao(it);
        let forb_p1 = !player_loc.is_empty()
            && sim_world::economy::outbound::is_forbidden_manual_here(db, it, player_loc);
        if is_junk_card_eligible(it, outbound_p1, forb_p1)
            && let Some(offer) =
                quote_item_pawn_offer(db, it, player_loc, outbound_p1, true, forb_p1)
        {
            junk_pawn_count = junk_pawn_count.saturating_add(1);
            junk_pawn_total_lt += offer as f64;
        }
        if let Some(ref cat) = cat_filter {
            let matches_cat = match cat.as_str() {
                "artifact" | "artifacts" => matches!(
                    k_low.as_str(),
                    "artifact" | "weapon" | "armour" | "armor" | "accessory" | "relic" | "gear"
                ),
                "talisman" | "talismans" => {
                    k_low.contains("talisman") || k_low == "phu_bao" || it.is_phu_bao == Some(true)
                }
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
        if let Some(ref q) = folded_query {
            let name_str = it.name.as_deref().unwrap_or(it.id.as_str());
            let hay = text_norm::fold(&format!("{name_str} {kind_str} {}", it.id));
            if !hay.contains(q) {
                continue;
            }
        }
        matched.push(it);
    }

    let total = len_u32(matched.len());
    let applied_limit = limit.clamp(1, 500);
    let mut page: Vec<ItemCardDto> = Vec::with_capacity(
        matched
            .len()
            .saturating_sub(offset as usize)
            .min(applied_limit as usize),
    );
    for it in matched
        .into_iter()
        .skip(offset as usize)
        .take(applied_limit as usize)
    {
        let kind = it.kind.clone().unwrap_or_else(|| "misc".to_owned());
        let k_low = kind.to_ascii_lowercase();
        let name = it.name.clone().unwrap_or_else(|| it.id.clone());
        let eq_slot = item_to_slot.get(&it.id).cloned();
        let is_eq = eq_slot.is_some();
        let is_artifact_eq = slot_map.values().any(|v| v == &it.id);
        let is_equippable = matches!(
            k_low.as_str(),
            "artifact" | "weapon" | "armour" | "armor" | "accessory" | "relic" | "gear"
        );
        let reserved = it.reserved.unwrap_or(false);
        let consigned = it.consigned.unwrap_or(false);
        let overflow =
            is_artifact_eq && ctrl.is_some_and(|c| c.unslotted.iter().any(|u| u == &it.id));
        // T-051: Only equippable artifacts can ever be uncontrolled; non-equippables (herbs, pills,
        // manuals, materials) are never flagged uncontrolled even when reserved or consigned.
        let is_uncontrolled = is_equippable
            && is_artifact_eq
            && (overflow
                || reserved
                || consigned
                || ctrl.is_some_and(|c| !c.used.iter().any(|u| u == &it.id)));
        let controlled = !is_uncontrolled;
        let stat_labels = format_item_stat_labels(it, gd, lang);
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
            && !is_eq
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
        let is_combat_pill = k_low == "pill"
            && item_template_id(it).is_some_and(|tpl| {
                gd.items_recipes
                    .recipes
                    .get_by_key(tpl)
                    .is_some_and(|r| r.combat_belt.is_some())
            });
        let value_lt = it.value.unwrap_or_else(|| {
            if k_low == "herb"
                && let Some(data) = game_data
                && let Some(tpl) = item_template_id(it)
                && let Some(hdef) = sim_rules::crafting::herbs::herb_def_from_gd(data, tpl)
            {
                let eq = sim_rules::crafting::herbs::herb_equiv_params_from_gd(data);
                sim_core::gmath::round(sim_rules::crafting::herbs::value_at(
                    &hdef,
                    it.age.unwrap_or(0.0),
                    eq,
                ))
                .max(1.0)
            } else {
                0.0
            }
        });
        let resolved_tier: Option<i32> = if let Some(t) = it.tier
            && (t > 0 || k_low != "pill")
        {
            Some(t.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32)
        } else if k_low == "pill" {
            let from_cat = item_template_id(it)
                .and_then(|tpl| sim_world::economy::goods::goods_catalogue()?.good(tpl))
                .map(|g| g.tier.max(1));
            let from_class = it
                .extras
                .get("market_class")
                .and_then(Value::as_str)
                .and_then(|mc| mc.strip_prefix("pill"))
                .and_then(|d| d.parse::<i64>().ok())
                .filter(|&t| t >= 1);
            let from_price = item_template_id(it)
                .and_then(|tpl| gd.items_recipes.recipes.get_by_key(tpl))
                .map(|r| {
                    let edges = &gd.items_rarity.pill_band_edges;
                    if edges.is_empty() {
                        1_i64
                    } else {
                        1 + edges.iter().filter(|&&e| f64::from(e) < r.price).count() as i64
                    }
                });
            let t = from_cat.or(from_class).or(from_price).unwrap_or(1).max(1);
            Some(t.clamp(1, i64::from(i32::MAX)) as i32)
        } else {
            None
        };
        let resolved_grade = it
            .grade
            .or_else(|| {
                (k_low == "pill")
                    .then(|| resolved_tier.map(i64::from))
                    .flatten()
            })
            .unwrap_or(0) as i32;
        let is_natal_item = person.natal_item_id.as_deref() == Some(it.id.as_str());
        let item_extras = resolve_item_card_extras(
            it,
            &k_low,
            consigned,
            &ItemCardExtrasCtx {
                person,
                db,
                gd,
                lang,
                known_diags: &known_diag_map,
                sealing_item_id,
                forbidden_here,
            },
        );
        let is_junk = is_junk_card_eligible(it, outbound_ok, forbidden_here);
        let pawn_offer_lt = quote_item_pawn_offer(
            db,
            it,
            player_loc,
            outbound_ok,
            is_non_fungible,
            forbidden_here,
        )
        .map(|raw| raw as f64);
        page.push(ItemCardDto {
            id: it.id.clone(),
            name,
            kind,
            template_id: item_card_template_id(it).map(str::to_owned),
            element: it.element.clone(),
            grade: resolved_grade,
            rarity: it.rarity.unwrap_or(0) as i32,
            qty: it.qty.unwrap_or(1.0),
            value_lt,
            equipped: is_eq,
            equipped_slot: eq_slot,
            bound: it.bound.unwrap_or(false),
            controlled,
            overflow,
            set_id,
            stat_labels,
            reserved,
            consigned,
            is_natal: is_natal_item,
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
            tier: resolved_tier,
            is_combat_pill,
            attack: it.attack,
            defense: it.defense,
            weight: Some(item_extras.weight),
            unique: item_extras.unique,
            known: item_extras.known,
            layers: item_extras.layers,
            provenance: item_extras.provenance,
            lore: item_extras.lore,
            natal_seasons: is_natal_item.then_some(natal_seasons),
            natal_bonus_pct: is_natal_item.then_some(natal_bonus_pct),
            natal_paused: is_natal_item.then_some(natal_paused),
            reserved_sealing: Some(item_extras.reserved_sealing),
            consigned_place_name: item_extras.consigned_place_name,
            npc_cap_ratio: item_extras.npc_cap_ratio,
            sect_owner_id: item_extras.sect_owner_id,
            contraband_tag: item_extras.contraband_tag,
            is_forbidden_outside: Some(item_extras.is_forbidden_outside),
            modifiers: (!item_extras.modifiers.is_empty()).then_some(item_extras.modifiers),
            granted: (!item_extras.granted.is_empty()).then_some(item_extras.granted),
            effects: (!item_extras.effects.is_empty()).then_some(item_extras.effects),
            base_value: item_extras.base_value,
            herb_value: item_extras.herb_value,
            resource_kind: item_extras.resource_kind,
            uncontrolled: Some(is_uncontrolled),
            is_junk: Some(is_junk),
            pawn_offer_lt,
        });
    }

    let ctrl_used_opt = ctrl.map(|c| c.used.as_slice());
    let set_bonuses = build_set_bonuses(gd, &slot_map, ctrl_used_opt, &item_by_id);
    let eq_cfg = EquipConfig::from_game_data(gd);
    let base_total: u32 = eq_cfg.base_slots.iter().map(|(_, cap)| *cap).sum();
    let base_used = ctrl.map(|c| len_u32(c.base_used.len())).unwrap_or(0);
    let extra_used = ctrl.map(|c| len_u32(c.extra.len())).unwrap_or(0);
    let extra_limit = ctrl.map(|c| c.limit.max(0) as u32).unwrap_or(0);
    let unslotted_count = ctrl.map(|c| len_u32(c.unslotted.len())).unwrap_or(0);
    let has_cap17 = sim_rules::dao::person_capabilities(person).contains(&17);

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
        consigned_count: Some(consigned_count),
        base_used: Some(base_used),
        base_total: Some(base_total),
        extra_used: Some(extra_used),
        extra_limit: Some(extra_limit),
        unslotted_count: Some(unslotted_count),
        has_cap17: Some(has_cap17),
        junk_pawn_count: Some(junk_pawn_count),
        junk_pawn_total_lt: Some(junk_pawn_total_lt),
    }
}

fn empty_inventory_view(
    filter: Option<&str>,
    category: Option<&str>,
    offset: u32,
    limit: u32,
) -> InventoryView {
    InventoryView {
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
        consigned_count: Some(0),
        base_used: Some(0),
        base_total: Some(5),
        extra_used: Some(0),
        extra_limit: Some(0),
        unslotted_count: Some(0),
        has_cap17: Some(false),
        junk_pawn_count: Some(0),
        junk_pawn_total_lt: Some(0.0),
    }
}

/// Formats an item's modifier lines into human-readable localized labels with units (`+12%`,
/// `+50`, `+20 yr`) and honest scope annotations (`T-051`), appending a localized `"+N more"`
/// summary when more than 6 lines exist (`W21-00-W01`).
#[must_use]
pub(crate) fn format_item_stat_labels(it: &ItemRecord, gd: &GameData, lang: Lang) -> Vec<String> {
    let all = items::all_lines(it);
    let mut out: Vec<String> = all
        .iter()
        .take(6)
        .map(|line| format_single_stat_line_scoped(&line.stat, line.value, &line.scope, gd, lang))
        .collect();
    if all.len() > 6 {
        let extra = all.len() - 6;
        out.push(match lang {
            Lang::Vi => format!("+{extra} dòng nữa"),
            Lang::Zh => format!("+{extra} 项更多"),
            Lang::En => format!("+{extra} more"),
        });
    }
    out
}

pub(super) fn format_single_stat_line_scoped(
    stat: &str,
    value: f64,
    scope: &[String],
    gd: &GameData,
    lang: Lang,
) -> String {
    let base = format_single_stat_line(stat, value, gd, lang);
    if scope.is_empty() {
        return base;
    }
    let tags: Vec<String> = scope
        .iter()
        .map(|s| humanize_stat_or_art_label(s))
        .collect();
    format!("{base} ({})", tags.join(", "))
}

fn format_signed_num(v: f64) -> String {
    let rounded = v.round();
    if (v - rounded).abs() < 1e-6 {
        let n = if rounded == 0.0 { 0.0 } else { rounded };
        format!("{n:+.0}")
    } else if (v * 10.0 - (v * 10.0).round()).abs() < 1e-6 {
        format!("{v:+.1}")
    } else {
        let s = format!("{v:+.2}");
        s.trim_end_matches('0').trim_end_matches('.').to_owned()
    }
}

pub(super) fn format_single_stat_line(stat: &str, value: f64, gd: &GameData, lang: Lang) -> String {
    let meta = gd.character_stat_labels.labels.get(stat);
    let label = localized_stat_label(stat, meta.map(|m| m.name.as_str()), lang);
    let unit = meta.map_or_else(
        || {
            if stat.ends_with("_pct") || stat.ends_with("_chance") || stat.ends_with("_success") {
                "pct"
            } else if stat.ends_with("_years") {
                "years"
            } else {
                "flat"
            }
        },
        |m| m.unit.as_str(),
    );
    let num = format_signed_num(value);
    match unit {
        "pct" => format!("{label}: {num}%"),
        "years" => format!("{label}: {num} {}", lang.pick("yr", "năm", "年")),
        "flag" if value > 0.0 => label,
        _ => format!("{label}: {num}"),
    }
}

fn localized_stat_label(stat: &str, meta_name: Option<&str>, lang: Lang) -> String {
    let known = match stat.trim().to_ascii_lowercase().as_str() {
        "attack_pct" | "attack" => Some(lang.pick("Attack", "Công Kích", "攻击")),
        "defense_pct" | "defense" => Some(lang.pick("Defense", "Phòng Thủ", "防御")),
        "khi_huyet_pct" | "khi_huyet_max" | "hp_max" | "health_pct" => {
            Some(lang.pick("HP", "Khí Huyết", "气血"))
        }
        "linh_luc_pct" | "linh_luc_max" | "linh_luc_max_pct" => {
            Some(lang.pick("Spirit Qi", "Linh Lực", "灵力"))
        }
        "than_thuc_pct" | "than_thuc_max" => Some(lang.pick("Divine Sense", "Thần Thức", "神识")),
        "crit_chance_pct" | "crit_pct" => Some(lang.pick("Crit Chance", "Bạo Kích", "暴击率")),
        "crit_dmg_pct" | "crit_damage_pct" => {
            Some(lang.pick("Crit Damage", "Sát Thương Bạo", "暴击伤害"))
        }
        "pierce_pct" => Some(lang.pick("Armor Pierce", "Xuyên Giáp", "破甲")),
        "soul_res_pct" => Some(lang.pick("Soul Resist", "Kháng Thần Hồn", "神魂抗性")),
        "ward_efficiency_pct" | "ward_power_pct" => {
            Some(lang.pick("Ward Efficiency", "Hiệu Suất Hộ Thuẫn", "护盾效能"))
        }
        "health_regen_inc_pct" | "hp_regen_pct" => {
            Some(lang.pick("HP Regen", "Hồi Khí Huyết", "气血回复"))
        }
        "linh_luc_regen_inc_pct" | "linh_luc_regen_pct" => {
            Some(lang.pick("Qi Regen", "Hồi Linh Lực", "灵力回复"))
        }
        "artifact_attack_pct" => Some(lang.pick("Artifact Attack", "Công Pháp Bảo", "法宝攻击")),
        "artifact_defense_pct" => Some(lang.pick("Artifact Defense", "Thủ Pháp Bảo", "法宝防御")),
        "artifact_power_pct" => Some(lang.pick("Artifact Power", "Uy Lực Pháp Bảo", "法宝威力")),
        "element_affinity_pct" => {
            Some(lang.pick("Element Match", "Tương Hợp Ngũ Hành", "五行契合"))
        }
        "cultivation_speed_pct" => {
            Some(lang.pick("Cultivation Speed", "Tốc Độ Tu Luyện", "修炼速度"))
        }
        "tam_ma_resist_pct" => Some(lang.pick("Heart Demon Resist", "Kháng Tâm Ma", "心魔抗性")),
        "dan_doc_resist_pct" => Some(lang.pick("Pill Toxin Resist", "Kháng Đan Độc", "丹毒抗性")),
        "companion_power_pct" => {
            Some(lang.pick("Companion Power", "Chiến Lực Linh Thú", "灵兽战力"))
        }
        "breakthrough_chance" => {
            Some(lang.pick("Breakthrough Chance", "Tỉ Lệ Đột Phá", "突破几率"))
        }
        "lifespan_years" | "lifespan_pct" => Some(lang.pick("Lifespan", "Thọ Nguyên", "寿元")),
        "speed_pct" | "speed" => Some(lang.pick("Speed", "Thân Pháp", "身法")),
        "dodge_pct" => Some(lang.pick("Dodge", "Né Tránh", "闪避")),
        _ => None,
    };
    if let Some(s) = known {
        return s.to_owned();
    }
    match (lang, meta_name.filter(|s| !s.is_empty())) {
        (Lang::Vi, Some(raw)) => raw.to_owned(),
        (_, Some(raw)) => humanize_stat_or_art_label(raw),
        (_, None) => humanize_stat_or_art_label(stat),
    }
}
