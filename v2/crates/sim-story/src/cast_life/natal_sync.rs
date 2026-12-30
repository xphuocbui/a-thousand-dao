//! Natal treasure bonding pause/season sync (`S8_natal_sync`, zero `session.rng` draws).
//!
//! Mirrors v1 `sync_natal_pause` (`build_generator.gd:3467-3504`): validates `natal_item_id`
//! existence, non-destroyed state, ownership, and active base/extra equipment-slot assignment
//! (clearing bond fields if broken), pausing or resuming `natal_base_seasons` /
//! `natal_anchor_season` strictly on state transitions when `natal_item_id` is unslotted or
//! overflows `EXTRA`.

use serde_json::Value;
use sim_core::{EventId, ItemId, OrdMap, PersonId};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::{ModKind, ModSource, SheetContext, build_numeric};
use sim_rules::character::traits::{TraitEffects, effects_from_game_data};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::side_tree::{
    LoadoutView, TREE_PREFIX_TECH, TechEntryView, collect_mods as collect_side_tree_mods,
};
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::WayGraph;
use sim_rules::items::{EXTRA_SLOT, EquipConfig, extract_equipped_ids};
use sim_state::WorldDb;
use sim_world::build_gen::cast_builds::extract_root_state;
use sim_world::build_gen::natal_pause::person_has_capability;
use sim_world::tick_ctx::TickCtx;

/// Result summary for `S8_natal_sync`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8NatalSyncResult {
    /// Count of qualifying (`realm_index >= 2` with `natal_item_id`) cultivators synchronized.
    pub synced_count: usize,
}

fn collect_equipped_ids(person: &sim_data::PersonRecord) -> Vec<String> {
    extract_equipped_ids(person)
}

fn is_item_equipped(person: &sim_data::PersonRecord, item_id_str: &str) -> bool {
    match person.equipped.as_ref() {
        Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(item_id_str)),
        Some(Value::Object(map)) => map.values().any(|v| v.as_str() == Some(item_id_str)),
        _ => false,
    }
}

pub(crate) fn parse_active_masteries(val: Option<&Value>) -> OrdMap<u32, String> {
    let mut out = OrdMap::new();
    let Some(map) = val.and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in map {
        if let Ok(cid) = k.parse::<u32>()
            && let Some(mid) = v.as_str().filter(|s| !s.is_empty())
        {
            out.insert(cid, mid.to_owned());
        }
    }
    out
}

pub(crate) fn collect_way_mods_and_effects(
    person: &PersonRecord,
    gd: &GameData,
) -> (Vec<ModSource>, Vec<String>) {
    let mut mods = Vec::new();
    let mut effects = Vec::new();
    let Some(way_map) = person.way_nodes_open.as_ref().and_then(Value::as_object) else {
        return (mods, effects);
    };
    let mut wids: Vec<&str> = way_map.keys().map(String::as_str).collect();
    wids.sort();
    for wid in wids {
        let Some(def) = gd.dao_ways.get_by_key(wid) else {
            continue;
        };
        let Some(open_arr) = way_map.get(wid).and_then(Value::as_array) else {
            continue;
        };
        let graph = WayGraph::from_def(def);
        let scale = if person.avatar_way_id.as_deref() == Some(wid) {
            0.5
        } else {
            1.0
        };
        for raw_nid in open_arr {
            let Some(nid) = raw_nid
                .as_u64()
                .and_then(|u| u32::try_from(u).ok())
                .or_else(|| {
                    raw_nid
                        .as_f64()
                        .filter(|f| f.is_finite() && *f >= 0.0)
                        .map(|f| f as u32)
                })
            else {
                continue;
            };
            for m in graph.mods_of(nid) {
                let val = m.value * scale;
                if !m.stat.is_empty() && val != 0.0 {
                    mods.push(ModSource::scoped(
                        "",
                        m.stat.clone(),
                        val,
                        ModKind::Way,
                        m.scope.clone(),
                    ));
                }
            }
            if let Some(Some(eff)) = graph.node_effects.get(nid as usize)
                && !effects.iter().any(|e| e == eff)
            {
                effects.push(eff.clone());
            }
        }
    }
    (mods, effects)
}

pub(crate) fn collect_tech_side_tree_mods(person: &PersonRecord, gd: &GameData) -> Vec<ModSource> {
    let Some(raw_ranks) = person.side_tree_ranks.as_ref().and_then(Value::as_object) else {
        return Vec::new();
    };
    if gd.dao_do_side_trees.templates.is_empty() {
        return Vec::new();
    }
    let mut all_ranks: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    for (tid, rval) in raw_ranks {
        if !tid.starts_with(TREE_PREFIX_TECH) {
            continue;
        }
        let Some(rmap) = rval.as_object() else {
            continue;
        };
        let mut parsed = OrdMap::new();
        for (nk, nv) in rmap {
            if let Some(rk) = nv.as_u64().and_then(|u| u32::try_from(u).ok()) {
                parsed.insert(nk.clone(), rk);
            }
        }
        if !parsed.is_empty() {
            all_ranks.insert(tid.clone(), parsed);
        }
    }
    if all_ranks.is_empty() {
        return Vec::new();
    }
    let mut slotted = Vec::new();
    for opt in [person.main_tech.as_deref(), person.second_tech.as_deref()] {
        if let Some(k) = opt.filter(|s| !s.is_empty())
            && !slotted.iter().any(|x| x == k)
        {
            slotted.push(k.to_owned());
        }
    }
    for k in &person.aux_tech {
        if !k.is_empty() && !slotted.iter().any(|x| x == k) {
            slotted.push(k.clone());
        }
    }
    let techs: Vec<TechEntryView> = person
        .techniques
        .iter()
        .map(|(k, rec)| {
            let def = rec.def.as_ref();
            TechEntryView {
                key: k.clone(),
                tech_id: def
                    .map(|d| d.tech_id.clone())
                    .or_else(|| rec.id.clone())
                    .unwrap_or_else(|| k.clone()),
                tech_kind: def.map(|d| d.tech_kind.clone()).unwrap_or_default(),
                name: def.map(|d| d.name.clone()).unwrap_or_else(|| k.clone()),
                layer: rec.layer.or(rec.level).unwrap_or(1).max(0) as u32,
                names: def.map(|d| d.names.clone()).unwrap_or_default(),
                side_tree_template: None,
            }
        })
        .collect();
    let loadout = LoadoutView {
        owner_id: &person.id,
        techs: &techs,
        items: &[],
        slotted_cong_phap: &slotted,
        equipped_ids: &[],
        controlled_items: &[],
        all_ranks: &all_ranks,
    };
    collect_side_tree_mods(gd, &loadout)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
        .collect()
}

struct NatalEvalCache<'a> {
    gd: &'a GameData,
    equip_cfg: EquipConfig,
    trait_fx: Option<TraitEffects>,
    dao_graph: Option<DaoDoGraph>,
    mastery_idx: Option<MasteryIndex>,
}

fn is_natal_slot_overflowed(
    db: &WorldDb,
    person: &PersonRecord,
    natal_id: &str,
    eval: &mut NatalEvalCache<'_>,
) -> bool {
    let gd = eval.gd;
    let eq_ids = collect_equipped_ids(person);
    let owned_items: Vec<ItemRecord> = eq_ids
        .iter()
        .filter_map(|id_s| id_s.parse::<ItemId>().ok())
        .filter_map(|iid| db.items.get(iid).cloned())
        .collect();

    let has_tree = !person.tree_nodes.is_empty() && !gd.dao_do_map.nodes.is_empty();
    let active_masteries = parse_active_masteries(person.dao_do_masteries.as_ref());
    if (has_tree || !active_masteries.is_empty())
        && eval.dao_graph.is_none()
        && !gd.dao_do_map.nodes.is_empty()
    {
        eval.dao_graph = DaoDoGraph::from_game_data(gd).ok();
    }
    if !active_masteries.is_empty()
        && eval.mastery_idx.is_none()
        && let Some(g) = eval.dao_graph.as_ref()
    {
        eval.mastery_idx = Some(MasteryIndex::build(g, &gd.dao_do_masteries));
    }
    let root = if has_tree || !active_masteries.is_empty() {
        extract_root_state(person)
    } else {
        sim_rules::dao::RootState::default()
    };
    let dao_do_mods: Vec<ModSource> = if has_tree && let Some(g) = eval.dao_graph.as_ref() {
        g.collect_mods(&person.tree_nodes, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect()
    } else {
        Vec::new()
    };
    let held_effects: Vec<String> = if has_tree && let Some(g) = eval.dao_graph.as_ref() {
        g.held_effects(&person.tree_nodes)
    } else {
        Vec::new()
    };
    let (mastery_mods, mastery_held_effects) = if !active_masteries.is_empty()
        && let (Some(g), Some(mi)) = (eval.dao_graph.as_ref(), eval.mastery_idx.as_ref())
    {
        let mm = mi
            .collect_mods(g, &person.tree_nodes, &active_masteries, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect();
        let mh = mi.held_effects(&active_masteries);
        (mm, mh)
    } else {
        (Vec::new(), Vec::new())
    };
    let (way_mods, way_held_effects) = collect_way_mods_and_effects(person, gd);
    let side_tree_tech_mods = collect_tech_side_tree_mods(person, gd);

    let sctx = SheetContext {
        items: &owned_items,
        equipped_ids: &eq_ids,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tree_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        held_effects: &held_effects,
        mastery_held_effects: &mastery_held_effects,
        way_held_effects: &way_held_effects,
        trait_effects: eval.trait_fx.as_ref(),
        equip_config: Some(&eval.equip_cfg),
        ..SheetContext::default()
    };
    let sheet = build_numeric(person, gd, &sctx);
    let Some(ctrl) = sheet.cached_control() else {
        return true;
    };
    let in_used = ctrl.used.iter().any(|id| id == natal_id);
    let in_unslotted = ctrl.unslotted.iter().any(|id| id == natal_id);
    let slot = ctrl.slot_of.get(natal_id).map(String::as_str);
    !in_used || in_unslotted || (slot == Some(EXTRA_SLOT) && ctrl.limit <= 0)
}

/// Synchronizes natal bonds for people touched by `s8_event_ids` (zero `session.rng` draws).
pub fn tick_s8_natal_sync(
    db: &mut WorldDb,
    s8_event_ids: &[EventId],
    ctx: &TickCtx,
) -> S8NatalSyncResult {
    let mut seen = OrdMap::<PersonId, ()>::new();
    for &eid in s8_event_ids {
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        if ev.event_type.as_deref() == Some("npc_agency") {
            continue;
        }
        for raw_pid in &ev.people {
            if let Some(pid_str) = raw_pid.as_str()
                && let Ok(pid) = pid_str.parse::<PersonId>()
            {
                seen.insert(pid, ());
            }
        }
    }

    let cached = crate::data_cache::story_data();
    let gd = &cached.facts.rules;
    let mut eval_cache = NatalEvalCache {
        gd,
        equip_cfg: EquipConfig::from_game_data(gd),
        trait_fx: (!gd.traits.is_empty()).then(|| effects_from_game_data(gd)),
        dao_graph: None,
        mastery_idx: None,
    };

    let mut synced_count = 0usize;
    for &pid in seen.keys() {
        let Some((
            natal_id,
            alive,
            is_player,
            realm_index,
            was_paused,
            anchor,
            base_seasons,
            ticked_seasons,
            has_cap3,
        )) = db.people.get(pid).map(|p| {
            (
                p.natal_item_id.clone().unwrap_or_default(),
                p.alive,
                p.is_player,
                p.realm_index,
                p.natal_paused.unwrap_or(false),
                p.natal_anchor_season,
                p.natal_base_seasons.unwrap_or(0).max(0),
                p.natal_seasons
                    .map_or(0, |v| sim_core::gmath::floori(v.max(0.0))),
                person_has_capability(p, 3),
            )
        })
        else {
            continue;
        };
        // Match v1 `build_generator.gd:3467`: only living NPCs with realm >= 2 and a natal bond.
        if !alive || is_player || realm_index < 2 || natal_id.is_empty() {
            continue;
        }
        let pid_str = pid.to_string();
        let item_valid = natal_id
            .parse::<ItemId>()
            .ok()
            .and_then(|iid| db.items.get(iid))
            .is_some_and(|it| {
                it.owner_id.as_deref() == Some(pid_str.as_str())
                    && !it.lost.unwrap_or(false)
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            });
        let equipped_ok = item_valid
            && db
                .people
                .get(pid)
                .is_some_and(|p| is_item_equipped(p, &natal_id));
        if !item_valid || !equipped_ok {
            // Match v1 `clear_natal_bond`: clear bond when missing/destroyed/unowned/unequipped
            // and store `-1` sentinel for `natal_anchor_season`.
            let natal_it = natal_id
                .parse::<ItemId>()
                .ok()
                .filter(|_| item_valid)
                .and_then(|iid| db.items.get(iid).cloned());
            if let Some(person) = db.people.get_mut(pid) {
                sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(
                    person,
                    &natal_id,
                    natal_it.as_ref(),
                    Some(gd),
                );
                person.natal_item_id = None;
                person.natal_anchor_season = Some(-1);
                person.natal_base_seasons = Some(0);
                person.natal_seasons = None;
                person.natal_paused = Some(false);
            }
            synced_count += 1;
            continue;
        }

        let should_pause = db.people.get(pid).is_some_and(|p| {
            !p.alive || p.is_beast || is_natal_slot_overflowed(db, p, &natal_id, &mut eval_cache)
        });
        if let Some(person) = db.people.get_mut(pid) {
            if should_pause && !was_paused {
                let mult = if has_cap3 { 2 } else { 1 };
                let banked = if let Some(a) = anchor.filter(|&a| a >= 0) {
                    base_seasons + (ctx.abs_season - a).max(0) * mult
                } else if base_seasons > 0 {
                    base_seasons
                } else {
                    ticked_seasons
                };
                person.natal_base_seasons = Some(banked);
                person.natal_anchor_season = Some(-1);
                person.natal_paused = Some(true);
            } else if !should_pause && was_paused {
                person.natal_anchor_season = Some(ctx.abs_season);
                person.natal_paused = Some(false);
            }
        }
        synced_count += 1;
    }

    S8NatalSyncResult { synced_count }
}
