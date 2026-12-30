//! Shared side-tree, Dao Way state, glimpse signals, and road-purity helpers split from `dao.rs`
//! to keep every file `<= 780` LOC.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{DaoSideTreeDto, DaoSideTreeNodeDto, DaoWayOfferDto};
use sim_core::OrdMap;
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::VariantMeta;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::side_tree::{
    ItemEntryView, LoadoutView, TechEntryView, free_allowance_for_tree, free_spent_in,
    resolve_item_template_id, resolve_tech_template_id, trees_for,
};
use sim_rules::dao::way::{
    BuildSignals, DaoWayCatalog, GlimpseDrawParams, ManualAffinity, WayCharState,
    can_glimpse as way_can_glimpse, glimpse_offers_with_manuals,
};
use sim_rules::dao::way_tables::{
    art_tag_category, item_base_signal, mastery_group_signal, sect_signature_list,
};
use sim_state::{SessionState, WorldDb};

use super::super::character::build_full_character_sheet_with_graphs;
use super::super::fight::fight_compile::CompileGraphs;
use super::super::fight::fight_compile::fight_companions::{
    parse_side_tree_ranks, resolve_tech_side_tree_override, slotted_tech_keys,
};
use super::super::fight::fight_compile::fight_compile_extra::{
    resolve_tech_template, tpl_abilities, tpl_elements,
};
use super::super::{
    equipped_slot_map, extract_masteries, extract_root_state, extract_unlocked_ways,
    extract_way_nodes_open, len_u32,
};

/// Shared builder resolving `entry.def == None` against `gd.items_cong_phap.templates` and
/// reading `it.extras["side_tree_template"]`.
#[must_use]
pub(crate) fn build_side_tree_inputs_with_data(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> (Vec<TechEntryView>, Vec<ItemEntryView>) {
    let techs = person
        .techniques
        .iter()
        .map(|(k, entry)| {
            let def = entry.def.as_deref();
            let tpl = match (def, gd) {
                (None, Some(data)) => resolve_tech_template(data, k, entry),
                _ => None,
            };
            let tech_id = def
                .map(|d| d.tech_id.clone())
                .or_else(|| tpl.map(|t| t.id.clone()))
                .unwrap_or_else(|| k.clone());
            let side_tree_template = resolve_tech_side_tree_override(person, gd, k, &tech_id);
            TechEntryView {
                key: k.clone(),
                tech_id,
                tech_kind: def
                    .map(|d| d.tech_kind.clone())
                    .or_else(|| tpl.map(|t| t.tech_kind.clone()))
                    .unwrap_or_default(),
                name: def
                    .map(|d| d.name.clone())
                    .or_else(|| tpl.map(|t| t.name.clone()))
                    .unwrap_or_else(|| k.clone()),
                layer: entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(0) as u32,
                names: def
                    .map(|d| d.names.clone())
                    .or_else(|| tpl.map(tpl_elements))
                    .unwrap_or_default(),
                side_tree_template,
            }
        })
        .collect();
    let items = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(|it| ItemEntryView {
            id: it.id.clone(),
            name: it.name.clone().unwrap_or_default(),
            kind: it.kind.clone().unwrap_or_default(),
            named: it.named.clone(),
            base: it.base.clone().unwrap_or_default(),
            family: it.family_id.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0).max(0) as u32,
            side_tree_template: it
                .extras
                .get("side_tree_template")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            destroyed: it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null()),
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consigned: it.consigned.unwrap_or(false),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    (techs, items)
}

/// Shared builder constructing [`WayCharState`] (merging typed `person.way_glimpses_used` + extras).
#[must_use]
pub(crate) fn way_state_from_person(person: &PersonRecord, db: &WorldDb) -> WayCharState {
    let sect_key = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .map(|s| s.key.clone())
        .unwrap_or_default();
    let mut glimpses = OrdMap::new();
    if let Some(obj) = person.way_glimpses_used.as_ref().and_then(Value::as_object) {
        for (k, v) in obj {
            if v.as_bool() == Some(true) || v.as_i64().is_some_and(|n| n > 0) {
                glimpses.insert(k.clone(), true);
            }
        }
    }
    for (k, v) in person.extras.iter() {
        if let Some(sk) = k.strip_prefix("way_glimpse_used:")
            && v.as_bool() == Some(true)
        {
            glimpses.insert(sk.to_owned(), true);
        }
    }
    // Prefer typed `PersonRecord::avatar_way_id` with legacy `extras` fallback (`RC505-P1-40`).
    let avatar_way_id = person
        .avatar_way_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| person.extras.get("avatar_way_id").and_then(Value::as_str))
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    WayCharState {
        id: person.id.clone(),
        realm_index: person.realm_index.max(0) as u32,
        sect_key,
        ways_unlocked: extract_unlocked_ways(person),
        way_nodes_open: extract_way_nodes_open(person),
        way_glimpses_used: glimpses,
        avatar_way_id,
        tree_points: person.tree_points.unwrap_or(0).max(0) as u32,
        root: extract_root_state(person),
    }
}

/// Shared builder populating 301-Way dynamic glimpse affinity signals from roots, items,
/// active Cluster Masteries, and slotted technique/art tags.
#[must_use]
pub fn build_signals_from_person(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    mastery_idx: Option<&MasteryIndex>,
) -> BuildSignals {
    let mut sig = BuildSignals::default();
    let bump = |map: &mut OrdMap<String, f64>, k: &str, v: f64| {
        if !k.is_empty() && v != 0.0 {
            let key = k.to_owned();
            let prev = map.get(&key).copied().unwrap_or(0.0);
            map.insert(key, prev + v);
        }
    };
    let root = extract_root_state(person);
    for (el, val) in root
        .elements
        .iter()
        .chain(root.variants.iter())
        .chain(root.road.iter())
    {
        // Do NOT floor zero/non-positive purity roots to `+0.2` (`RC5C-P2-06`).
        if *val > 0.0 {
            bump(&mut sig.elems, el, (*val / 50.0).max(0.2));
        }
    }
    let eq = equipped_slot_map(person);
    for item_id in eq.values() {
        let Some(iid) = item_id.parse::<sim_core::ItemId>().ok() else {
            continue;
        };
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if !crate::views::is_item_not_lost_or_destroyed(it) {
            continue;
        }
        if let Some(base) = it.base.as_deref()
            && let Some((scope, cat)) = item_base_signal(base)
        {
            bump(&mut sig.scopes, scope, 1.0);
            bump(&mut sig.tags, scope, 1.0);
            bump(&mut sig.categories, cat, 1.0);
        }
        if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
            bump(&mut sig.elems, el, 0.5);
        }
    }
    let active_masteries = extract_masteries(person);
    if let Some(mi) = mastery_idx {
        for (&cid, _) in active_masteries.iter() {
            if let Some(gid) = mi.cluster_group(cid)
                && let Some(ms) = mastery_group_signal(gid)
            {
                bump(&mut sig.categories, ms.category, 1.5);
                for st in ms.stats {
                    bump(&mut sig.stats, st, 1.0);
                }
                for sc in ms.scopes {
                    bump(&mut sig.scopes, sc, 1.0);
                    bump(&mut sig.tags, sc, 1.0);
                }
            }
        }
    }
    if let Some(data) = gd {
        let lc = sim_rules::character::linh_can::LinhCan::from_person(person);
        for key in crate::views::fight::fight_compile::fight_companions::slotted_tech_keys_with_gd(
            person, data, &lc,
        ) {
            let Some(te) = person.techniques.get(&key) else {
                continue;
            };
            if let Some(def) = te.def.as_deref() {
                for el in &def.names {
                    bump(&mut sig.elems, el, 0.4);
                }
                for ab in &def.abilities {
                    if let Some(adef) = data.combat_arts.get_by_key(&ab.ability_id) {
                        for tag in &adef.tags {
                            bump(&mut sig.tags, tag, 0.6);
                            if let Some(cat) = art_tag_category(tag) {
                                bump(&mut sig.categories, cat, 0.6);
                            }
                        }
                    }
                }
            } else if let Some(tpl) = resolve_tech_template(data, &key, te) {
                for el in tpl_elements(tpl) {
                    bump(&mut sig.elems, &el, 0.4);
                }
                for (aid, _) in tpl_abilities(tpl) {
                    if let Some(adef) = data.combat_arts.get_by_key(&aid) {
                        for tag in &adef.tags {
                            bump(&mut sig.tags, tag, 0.6);
                            if let Some(cat) = art_tag_category(tag) {
                                bump(&mut sig.categories, cat, 0.6);
                            }
                        }
                    }
                }
            }
        }
        // Include open Dao Do tree node stats/scopes (`RC5C-P2-06`).
        if !person.tree_nodes.is_empty() && !data.dao_do_map.nodes.is_empty() {
            let open_set: BTreeSet<u32> = person.tree_nodes.iter().copied().collect();
            for nd in &data.dao_do_map.nodes {
                if !open_set.contains(&nd.id) || nd.kind == "start" {
                    continue;
                }
                for m in &nd.mods {
                    bump(&mut sig.stats, &m.stat, 0.35);
                    for sc in &m.scope {
                        bump(&mut sig.scopes, sc, 0.35);
                        bump(&mut sig.tags, sc, 0.35);
                        if let Some(cat) = art_tag_category(sc) {
                            bump(&mut sig.categories, cat, 0.35);
                        }
                    }
                }
            }
        }
    }
    // Include owned living companion beasts & active insect colonies (`RC5C-P2-06`, `RC14-5C-42`, `RC14-5C-43`).
    let mut companion_hits = 0_u32;
    let mut record_beast = |b: &PersonRecord| {
        if !b.is_beast || !b.alive || b.owner_id.as_deref() != Some(person.id.as_str()) {
            return;
        }
        companion_hits = companion_hits.saturating_add(1);
        if let Some(el) = b
            .extras
            .get("element")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            bump(&mut sig.elems, el, 0.4);
        }
    };
    let explicit_beasts: Vec<sim_core::PersonId> = person
        .beasts
        .iter()
        .filter_map(|v| {
            v.as_str()
                .or_else(|| v.get("id").and_then(Value::as_str))
                .and_then(|s| sim_state::parse_prefixed_id::<sim_core::PersonId>("p", s))
        })
        .collect();
    if !explicit_beasts.is_empty() {
        for bid in explicit_beasts {
            if let Some(b) = db.people.get(bid) {
                record_beast(b);
            }
        }
    } else {
        for &bid in db.living() {
            if let Some(b) = db.people.get(bid) {
                record_beast(b);
            }
        }
    }
    let colony_hits = person
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0_u32, |arr| {
            arr.iter()
                .filter(|c| {
                    c.get("dormant").and_then(Value::as_bool) != Some(true)
                        && c.get("mode").and_then(Value::as_str) != Some("dormant")
                })
                .count() as u32
        });
    let total_companions = companion_hits.saturating_add(colony_hits);
    if total_companions > 0 {
        let w = (f64::from(total_companions)).min(3.0) * 0.8;
        bump(&mut sig.tags, "companion", w);
        if let Some(cat) = art_tag_category("companion") {
            bump(&mut sig.categories, cat, w);
        }
    }
    sig
}

/// Builds all side-tree DTOs with real `free_available`, `free_spent`, and `free_remaining`
/// computed via `sim_rules::dao::side_tree` (`IC-04`, `RC5C-P0-08`).
pub(super) fn build_all_side_trees(
    person: &PersonRecord,
    db: &WorldDb,
    game_data: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> (u32, Vec<DaoSideTreeDto>) {
    let all_ranks = parse_side_tree_ranks(person);
    let mut side_spent = 0_u32;
    let mut side_trees = Vec::new();
    let (tech_views, item_views) = build_side_tree_inputs_with_data(person, db, game_data);
    let slotted_cp = match game_data {
        Some(gd) => {
            let lc = sim_rules::character::linh_can::LinhCan::from_person(person);
            crate::views::fight::fight_compile::fight_companions::slotted_tech_keys_with_gd(
                person, gd, &lc,
            )
        }
        None => slotted_tech_keys(person),
    };
    let eq_ids: Vec<String> = equipped_slot_map(person).values().cloned().collect();
    let controlled: Vec<String> = game_data
        .map(|gd| {
            let owned_items: Vec<_> = db
                .items_by_owner(&person.id)
                .iter()
                .filter_map(|&iid| db.items.get(iid))
                .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
                .cloned()
                .collect();
            let sh = build_full_character_sheet_with_graphs(person, db, gd, &owned_items, graphs);
            sh.cached_control()
                .map(|c| c.used.clone())
                .unwrap_or_else(|| eq_ids.clone())
        })
        .unwrap_or_else(|| eq_ids.clone());

    let mut seen_ids: Vec<String> = Vec::new();
    if let Some(gd) = game_data {
        let lv = LoadoutView {
            owner_id: &person.id,
            techs: &tech_views,
            items: &item_views,
            slotted_cong_phap: &slotted_cp,
            equipped_ids: &eq_ids,
            controlled_items: &controlled,
            all_ranks: &all_ranks,
        };
        for desc in trees_for(gd, &lv) {
            seen_ids.push(desc.tree_id.clone());
            let ranks_map = all_ranks.get(&desc.tree_id);
            let free_spent = ranks_map.map_or(0, free_spent_in);
            let free_available = desc.free_allowance;
            let free_remaining = free_available.saturating_sub(free_spent);
            let shared = desc.points_spent.saturating_sub(free_spent);
            side_spent = side_spent.saturating_add(shared);
            let tpl = gd.dao_do_side_trees.templates.get(&desc.template_id);
            let nodes = tpl.map_or_else(Vec::new, |t| {
                t.nodes
                    .iter()
                    .map(|nd| DaoSideTreeNodeDto {
                        id: nd.id.clone(),
                        name: nd.name.clone(),
                        kind: nd.kind.clone(),
                        x: nd.x,
                        y: nd.y,
                        rank: ranks_map.and_then(|m| m.get(&nd.id).copied()).unwrap_or(0),
                        max_rank: nd.max_rank,
                        parents: nd.parents.clone(),
                        desc: nd.desc.clone(),
                    })
                    .collect()
            });
            let element = super::dao_view_extras::resolve_side_tree_element(
                desc.kind,
                &desc.source_id,
                &tech_views,
                &item_views,
                db,
            );
            let respec_cost_lt =
                super::dao_view_extras::side_tree_respec_cost_lt(person, game_data);
            side_trees.push(DaoSideTreeDto {
                tree_id: desc.tree_id,
                kind: desc.kind.to_owned(),
                template_id: desc.template_id,
                title: tpl.map_or_else(|| desc.name.clone(), |t| t.title.clone()),
                points_spent: desc.points_spent,
                free_spent,
                free_remaining,
                free_available,
                nodes,
                active: Some(desc.active),
                dormant: Some(!desc.active),
                element,
                respec_cost_lt: Some(respec_cost_lt),
            });
        }
    }

    for (tree_id, ranks_map) in all_ranks.iter() {
        if seen_ids.iter().any(|s| s == tree_id) {
            continue;
        }
        let free_spent = free_spent_in(ranks_map);
        let free_available = game_data
            .map_or(free_spent, |gd| {
                free_allowance_for_tree(gd, &tech_views, tree_id)
            })
            .max(free_spent);
        let free_remaining = free_available.saturating_sub(free_spent);
        let total_ranks: u32 = ranks_map
            .iter()
            .filter(|(nk, _)| !nk.starts_with("__"))
            .map(|(_, &rv)| rv)
            .sum();
        side_spent = side_spent.saturating_add(total_ranks.saturating_sub(free_spent));
        let is_item = tree_id.starts_with("item:");
        let source_id = tree_id.split(':').nth(1).unwrap_or(tree_id.as_str());
        let resolved_tpl_id = game_data.and_then(|gd| {
            if is_item {
                item_views
                    .iter()
                    .find(|it| it.id == source_id)
                    .and_then(|it| resolve_item_template_id(gd, it))
            } else {
                tech_views
                    .iter()
                    .find(|t| t.key == source_id || t.tech_id == source_id)
                    .and_then(|t| resolve_tech_template_id(gd, t))
            }
        });
        let tpl = game_data.and_then(|gd| {
            resolved_tpl_id
                .and_then(|tid| gd.dao_do_side_trees.templates.get(tid))
                .or_else(|| gd.dao_do_side_trees.templates.get(source_id))
        });
        let nodes = tpl.map_or_else(Vec::new, |t| {
            t.nodes
                .iter()
                .map(|nd| DaoSideTreeNodeDto {
                    id: nd.id.clone(),
                    name: nd.name.clone(),
                    kind: nd.kind.clone(),
                    x: nd.x,
                    y: nd.y,
                    rank: ranks_map.get(&nd.id).copied().unwrap_or(0),
                    max_rank: nd.max_rank,
                    parents: nd.parents.clone(),
                    desc: nd.desc.clone(),
                })
                .collect()
        });
        let kind_str = if is_item { "item" } else { "technique" };
        let element = super::dao_view_extras::resolve_side_tree_element(
            kind_str,
            source_id,
            &tech_views,
            &item_views,
            db,
        );
        let respec_cost_lt = super::dao_view_extras::side_tree_respec_cost_lt(person, game_data);
        side_trees.push(DaoSideTreeDto {
            tree_id: tree_id.clone(),
            kind: kind_str.to_owned(),
            template_id: tpl.map_or_else(
                || resolved_tpl_id.unwrap_or(source_id).to_owned(),
                |t| t.id.clone(),
            ),
            title: tpl.map_or_else(|| tree_id.clone(), |t| t.title.clone()),
            points_spent: total_ranks,
            free_spent,
            free_remaining,
            free_available,
            nodes,
            active: Some(false),
            dormant: Some(true),
            element,
            respec_cost_lt: Some(respec_cost_lt),
        });
    }
    (side_spent, side_trees)
}

fn extract_pending_offer_entries(pending: &Value) -> Vec<(String, Option<String>)> {
    let parse_arr = |arr: &[Value]| -> Vec<(String, Option<String>)> {
        let mut out = Vec::new();
        for item in arr {
            if let Some(s) = item.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                out.push((s.to_owned(), None));
            } else if let Some(obj) = item.as_object()
                && let Some(wid) = obj
                    .get("way_id")
                    .or_else(|| obj.get("id"))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
            {
                let src = obj
                    .get("source")
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned);
                out.push((wid.to_owned(), src));
            }
        }
        out
    };
    for key in ["offers", "offer"] {
        if let Some(arr) = pending.get(key).and_then(Value::as_array) {
            let parsed = parse_arr(arr);
            if !parsed.is_empty() {
                return parsed;
            }
        }
    }
    for key in ["way_id", "pinned_way_id"] {
        if let Some(wid) = pending
            .get(key)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            return vec![(wid.to_owned(), Some("pinned".to_owned()))];
        }
    }
    if let Some(arr) = pending.get("preferred_ways").and_then(Value::as_array) {
        let parsed = parse_arr(arr);
        if !parsed.is_empty() {
            return parsed;
        }
    }
    Vec::new()
}

fn resolve_offer_source(explicit_source: Option<String>, way_id: &str, sect_key: &str) -> String {
    if let Some(src) = explicit_source {
        return src;
    }
    if sect_signature_list(sect_key).contains(&way_id) {
        "sect_signature".to_owned()
    } else {
        "build_affinity".to_owned()
    }
}

/// Builds `DaoWayOfferDto` entries directly from `session.pending_way_glimpse` (`IC-08`, `RC5C-P0-09`).
#[must_use]
pub(crate) fn build_pending_glimpse_offers(
    person: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Vec<DaoWayOfferDto> {
    let entries = extract_pending_offer_entries(&session.pending_way_glimpse);
    if entries.is_empty() {
        return Vec::new();
    }
    let sect_key = person
        .and_then(|p| p.sect_id.as_deref())
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .map_or("", |s| s.key.as_str());
    let mut offers = Vec::new();
    for (idx, (wid, explicit_src)) in entries.into_iter().enumerate() {
        let source = resolve_offer_source(explicit_src, &wid, sect_key);
        if let Some(def) = gd.and_then(|d| d.dao_ways.get_by_key(&wid)) {
            offers.push(DaoWayOfferDto {
                slot_index: len_u32(idx),
                way_id: def.id.clone(),
                name: def.name.clone(),
                category: def.category.clone(),
                source,
                summary: def.summary.clone(),
            });
        } else {
            offers.push(DaoWayOfferDto {
                slot_index: len_u32(idx),
                way_id: wid.clone(),
                name: wid,
                category: String::new(),
                source,
                summary: String::new(),
            });
        }
    }
    offers
}

/// Builds glimpse offer cards from pending state (`"offers"` -> `"offer"` -> `way_id`/`pinned_way_id`
/// -> `"preferred_ways"`) or deterministic live draw (`IC-08`, `RC5C-P0-09`, `RC5C-P3-01`).
pub(super) fn build_glimpse_offers(
    person: &PersonRecord,
    host_seed: u64,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    mastery_idx: Option<&MasteryIndex>,
    way_catalog: Option<&DaoWayCatalog>,
) -> Vec<DaoWayOfferDto> {
    let is_player =
        person.is_player || (!session.player_id.is_empty() && session.player_id == person.id);
    let has_pending_glimpse = is_player
        && !sim_story::events::pulse::is_empty_pending_event(&session.pending_way_glimpse);
    if has_pending_glimpse {
        // IC-W16-M2-09 & RC16-5C-24: when a Way glimpse modal is pending, read strictly from
        // the materialized `pending_way_glimpse` (identical to `PendingModalView`), never
        // fabricating live-drawn unpickable fallback offers that `way_apply` would reject.
        return build_pending_glimpse_offers(Some(person), session, db, gd);
    }
    let Some(data) = gd else {
        return Vec::new();
    };
    let pending_entries: Vec<(String, Option<String>)> = Vec::new();
    let sect_key = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .map_or("", |s| s.key.as_str());
    let offer_entries: Vec<(String, Option<String>)> = if !pending_entries.is_empty() {
        pending_entries
    } else {
        let owned_cat;
        let cat = match way_catalog {
            Some(c) => c,
            None => {
                owned_cat = DaoWayCatalog::from_game_data_unchecked(data);
                &owned_cat
            }
        };
        let state = way_state_from_person(person, db);
        if !way_can_glimpse(cat, &state, data) {
            return Vec::new();
        }
        let signals = build_signals_from_person(person, db, Some(data), mastery_idx);
        let manuals = ManualAffinity::from_person(person, data);
        // Align exact glimpse draw parameters with `actions/dao.rs:way_glimpse` (`RC14-5C-47`).
        let offer_bonus = person
            .extras
            .get("dao_offer_bonus")
            .and_then(Value::as_u64)
            .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32);
        let focus_category = person
            .extras
            .get("dao_focus_category")
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or("");
        glimpse_offers_with_manuals(
            cat,
            &state,
            &signals,
            &manuals,
            data,
            &GlimpseDrawParams {
                game_seed: &host_seed.to_string(),
                offer_bonus,
                focus_category,
            },
        )
        .into_iter()
        .map(|wid| (wid, None))
        .collect()
    };
    let mut offers = Vec::new();
    for (idx, (wid, explicit_src)) in offer_entries.into_iter().enumerate() {
        let Some(def) = data.dao_ways.get_by_key(&wid) else {
            continue;
        };
        let source = resolve_offer_source(explicit_src, &def.id, sect_key);
        offers.push(DaoWayOfferDto {
            slot_index: len_u32(idx),
            way_id: def.id.clone(),
            name: def.name.clone(),
            category: def.category.clone(),
            source,
            summary: def.summary.clone(),
        });
    }
    offers
}

/// Applies road-purity deltas (positive grant or negative reversal) to `person.linh_can["road"]`,
/// erases entries `< 1e-6`, and recomputes derived variant purities when variants exist.
pub(crate) fn apply_road_delta_to_person(
    person: &mut PersonRecord,
    deltas: &OrdMap<String, f64>,
    meta: &VariantMeta,
) {
    if deltas.is_empty() {
        return;
    }
    let mut root = extract_root_state(person);
    for (el, &d) in deltas.iter() {
        let next = root.road.get(el).copied().unwrap_or(0.0) + d;
        if next < 1e-6 {
            root.road.shift_remove(el);
        } else {
            root.road.insert(el.clone(), next);
        }
    }
    if !root.variants.is_empty() {
        root.recompute_derived(meta);
    }
    let slot = person
        .linh_can
        .get_or_insert_with(|| serde_json::json!({ "elements": {}, "variants": {}, "road": {} }));
    if let Some(obj) = slot.as_object_mut() {
        let mut road_obj = serde_json::Map::new();
        for (k, &v) in root.road.iter() {
            if v >= 1e-6 {
                road_obj.insert(k.clone(), serde_json::json!(v));
            }
        }
        obj.insert("road".to_owned(), Value::Object(road_obj));
        // Persist recomputed derived variant purities (`R2-04 P1-01`).
        let mut var_obj = serde_json::Map::new();
        for (k, &v) in root.variants.iter() {
            if v >= 1e-6 {
                var_obj.insert(k.clone(), serde_json::json!(v));
            }
        }
        obj.insert("variants".to_owned(), Value::Object(var_obj));
    }
}
