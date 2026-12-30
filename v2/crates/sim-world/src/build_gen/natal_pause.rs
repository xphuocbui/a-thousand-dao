//! Natal treasure pause/resume synchronization and effective nourishment calculation
//! (`build_generator.gd:3263-3510`, `RC6-03-P1-38`).
//!
//! Extracted from `generator.rs` so both modules stay well under the 780 LOC cap while
//! forwarding `dao_do_mods`, `mastery_mods`, and `held_effects` into `SheetContext`,
//! evaluating exact slot assignment of `natal_item_id`, and banking tenure at 2x speed
//! under `capability(3)`.

use serde_json::Value;
use sim_core::{ItemId, OrdMap, PersonId, gmath};
use sim_data::{GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, build_numeric, build_numeric_with_meta,
};
use sim_rules::dao::RootState;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::items::{
    ControlResult, EXTRA_SLOT, EquipConfig, LinearControlOptions, can_equip_in_slot,
    controlled_linear,
};
use sim_state::WorldDb;

use crate::build_gen::cast_builds::extract_root_state;
use crate::build_gen::generator::cache::{
    BuildGenCache, cached_build_cfg, cached_dao_graph_for_key, cached_mastery_index_for_key,
    collect_mastery_mods, merge_held_effects, parse_existing_masteries,
};

/// Returns `true` when `person.capabilities` holds `cap_id` (array or map encoding).
#[must_use]
pub fn person_has_capability(person: &PersonRecord, cap_id: u64) -> bool {
    match person.capabilities.as_ref() {
        Some(Value::Array(arr)) => arr.iter().any(|v| {
            v.as_u64() == Some(cap_id)
                || v.as_i64().is_some_and(|i| i >= 0 && i as u64 == cap_id)
                || v.as_f64()
                    .is_some_and(|f| f >= 0.0 && f.fract() == 0.0 && f as u64 == cap_id)
        }),
        Some(Value::Object(map)) => map
            .get(&cap_id.to_string())
            .and_then(Value::as_bool)
            .unwrap_or(false),
        _ => false,
    }
}

/// Extracts capability IDs from both `Value::Array` and `Value::Object` (`{"3": true}`) shapes (`RC3B-P2-11`).
pub(crate) fn read_capability_ids(val: Option<&Value>) -> Vec<u32> {
    let mut ids = Vec::new();
    match val {
        Some(Value::Array(arr)) => {
            for v in arr {
                let parsed = v
                    .as_u64()
                    .and_then(|u| u32::try_from(u).ok())
                    .or_else(|| {
                        v.as_i64()
                            .filter(|&i| i >= 0)
                            .and_then(|i| u32::try_from(i).ok())
                    })
                    .or_else(|| {
                        v.as_f64()
                            .filter(|f| f.is_finite() && *f >= 0.0 && f.fract() == 0.0)
                            .map(|f| f as u32)
                    });
                if let Some(id) = parsed {
                    ids.push(id);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if v.as_bool() == Some(true)
                    && let Ok(id) = k.parse::<u32>()
                {
                    ids.push(id);
                }
            }
        }
        _ => {}
    }
    ids.sort();
    ids.dedup();
    ids
}

/// Advances slotted `main_tech`/`second_tech`/`aux_tech` by `+1` layer up to realm cap (`RC3B-P2-04`).
pub(crate) fn advance_slotted_techniques(db: &mut WorldDb, pid: PersonId, gd: &GameData) {
    let layers_per_realm = gd
        .world_generation
        .sections
        .get("npc_builds")
        .and_then(|s| s.get("tech_layers_per_realm"))
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(3)
        .max(1);
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    if !p.alive || p.is_beast || p.techniques.is_empty() {
        return;
    }
    let cap_base = layers_per_realm.saturating_mul(p.realm_index.max(0) + 1);
    let mut slotted: Vec<String> = Vec::with_capacity(2 + p.aux_tech.len());
    for opt in [p.main_tech.as_deref(), p.second_tech.as_deref()] {
        if let Some(id) = opt.filter(|s| !s.is_empty())
            && !slotted.iter().any(|x| x == id)
        {
            slotted.push(id.to_owned());
        }
    }
    for id in &p.aux_tech {
        if !id.is_empty() && !slotted.iter().any(|x| x == id) {
            slotted.push(id.clone());
        }
    }
    for tid in slotted {
        let Some(trec) = p.techniques.get_mut(&tid) else {
            continue;
        };
        let max_layers = trec
            .def
            .as_ref()
            .map(|d| d.layers)
            .filter(|&l| l > 0)
            .or_else(|| {
                gd.items_cong_phap
                    .templates
                    .get_by_key(&tid)
                    .and_then(|tpl| {
                        tpl.layers
                            .as_i64()
                            .or_else(|| tpl.layers.as_list().map(|l| l.len() as i64))
                    })
            })
            .unwrap_or(9)
            .max(1);
        let cur = trec.layer.or(trec.level).unwrap_or(1);
        let target_cap = max_layers.min(cap_base);
        if cur < target_cap {
            let next = cur + 1;
            trec.layer = Some(next);
            if trec.level.is_some() {
                trec.level = Some(next);
            }
        }
    }
}

/// Attunes the highest-priority controlled non-0/0 equipped artifact as Natal Treasure on
/// Kim Đan+ (`realm_index >= 2`) breakthrough when unattuned (`build_generator.gd:3339-3440`,
/// `RC15-3B-P1-03`): excludes 0/0 jewellery and uncontrolled overflow slots, ranking strictly by
/// `(unique=2 > named=1 > rolled=0, is_weapon, tier, grade, attack+defense, Reverse(eq_idx))`.
pub(crate) fn attune_npc_natal_on_breakthrough(
    db: &mut WorldDb,
    pid: PersonId,
    gd: Option<&GameData>,
    graph: Option<&DaoDoGraph>,
    cache: Option<&BuildGenCache>,
    abs_season: i64,
) {
    let Some(p) = db.people.get(pid) else {
        return;
    };
    if !p.alive
        || p.is_player
        || p.is_beast
        || p.realm_index < 2
        || p.natal_item_id.as_deref().is_some_and(|s| !s.is_empty())
    {
        return;
    }
    let pid_s = p.id.clone();
    let eq_ids = equipped_id_list(p.equipped.as_ref());
    if eq_ids.is_empty() {
        return;
    }
    let owned_items = clone_equipped_items_fast(db, &pid_s, &eq_ids);
    let has_waning = p
        .npc_traits
        .as_ref()
        .is_some_and(|nt| nt.health.iter().any(|s| s == "waning_years"));
    let ctrl_opt = evaluate_control(p, &owned_items, &eq_ids, gd, graph, cache, has_waning);
    let used_ids: Vec<String> = ctrl_opt
        .as_ref()
        .map_or_else(|| eq_ids.clone(), |c| c.used.clone());
    let ecfg = gd.map_or_else(EquipConfig::default, EquipConfig::from_game_data);

    let mut best: Option<(u8, u8, i64, i64, i64, usize, ItemId)> = None;
    for eid in &used_ids {
        let Ok(iid) = eid.parse::<ItemId>() else {
            continue;
        };
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.owner_id.as_deref() != Some(pid_s.as_str())
            || it.kind.as_deref() != Some("artifact")
            || it.lost == Some(true)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            continue;
        }
        let atk = it.attack.unwrap_or(0.0);
        let dfn = it.defense.unwrap_or(0.0);
        if atk <= 0.0 && dfn <= 0.0 {
            continue;
        }
        let cat = if it.unique == Some(true) {
            2_u8
        } else if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            1_u8
        } else {
            0_u8
        };
        let is_weapon = u8::from(
            it.extras.get("slot").and_then(Value::as_str) == Some("weapon")
                || can_equip_in_slot(it, "weapon", &ecfg),
        );
        let tier = it.tier.unwrap_or(0);
        let grade = it.grade.unwrap_or(0);
        let stat_sum_q = if cat == 0 {
            gmath::round((atk + dfn) * 100.0) as i64
        } else {
            0
        };
        let eq_idx = eq_ids.iter().position(|x| x == eid).unwrap_or(usize::MAX);
        let cand = (cat, is_weapon, tier, grade, stat_sum_q, eq_idx, iid);
        let is_better = match best {
            None => true,
            Some(prev) => {
                (cand.0, cand.1, cand.2, cand.3, cand.4) > (prev.0, prev.1, prev.2, prev.3, prev.4)
                    || ((cand.0, cand.1, cand.2, cand.3, cand.4)
                        == (prev.0, prev.1, prev.2, prev.3, prev.4)
                        && cand.5 < prev.5)
            }
        };
        if is_better {
            best = Some(cand);
        }
    }
    if let Some((_, _, _, _, _, _, best_iid)) = best
        && let Some(pm) = db.people.get_mut(pid)
    {
        pm.natal_item_id = Some(best_iid.to_string());
        pm.natal_anchor_season = Some(abs_season);
        pm.natal_base_seasons = Some(0);
        pm.natal_seasons = Some(0.0);
        pm.natal_paused = Some(false);
    }
}

/// Evaluates effective Natal nourishment seasons for `person` at `now_season` with zero DB writes
/// (`build_generator.gd:3263-3302`). Applies `capability(3)` 2x speed for unpaused lazy NPCs.
#[must_use]
pub fn natal_seasons_eff(person: &PersonRecord, now_season: i64) -> i64 {
    let nid = person.natal_item_id.as_deref().unwrap_or("");
    if nid.is_empty() || person.natal_paused.unwrap_or(false) {
        return 0;
    }
    let ticked = person
        .natal_seasons
        .map_or(0, |v| gmath::floori(v.max(0.0)));
    if person.is_player {
        return ticked;
    }
    let base_s = person.natal_base_seasons.unwrap_or(0).max(0);
    let anchor = person.natal_anchor_season.unwrap_or(-1);
    if anchor >= 0 {
        let mult = if person_has_capability(person, 3) {
            2
        } else {
            1
        };
        return base_s + (now_season - anchor).max(0) * mult;
    }
    if ticked > 0 && base_s == 0 { ticked } else { 0 }
}

/// Synchronizes `natal_paused` on `pid` using default realm slot caps.
pub fn sync_natal_pause(db: &mut WorldDb, pid: PersonId, abs_season: i64) -> bool {
    sync_natal_pause_with_gd(db, None, pid, abs_season)
}

/// Synchronizes `natal_paused` on `pid` using live `GameData` (auto-loading cached `DaoDoGraph`
/// when `person.tree_nodes` is non-empty so Dao Do / Mastery `artifact_slots` and `single_artifact`
/// are honored even without an explicit graph handle).
pub fn sync_natal_pause_with_gd(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    abs_season: i64,
) -> bool {
    sync_natal_pause_cached(db, gd, None, None, pid, abs_season)
}

/// Synchronizes `natal_paused` on `pid` with an explicit [`DaoDoGraph`] handle.
pub fn sync_natal_pause_with_graph(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    graph: Option<&DaoDoGraph>,
    pid: PersonId,
    abs_season: i64,
) -> bool {
    sync_natal_pause_cached(db, gd, graph, None, pid, abs_season)
}

pub(crate) fn sync_natal_pause_cached(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    graph: Option<&DaoDoGraph>,
    cache: Option<&BuildGenCache>,
    pid: PersonId,
    abs_season: i64,
) -> bool {
    let Some(person) = db.people.get(pid) else {
        return false;
    };
    if !person.alive || person.is_player || person.is_beast || person.realm_index < 2 {
        return false;
    }
    let natal_id = person.natal_item_id.clone().unwrap_or_default();
    if natal_id.is_empty() {
        return false;
    }
    let eq_opt = person.equipped.clone();
    let was_paused = person.natal_paused.unwrap_or(false);
    let anchor = person.natal_anchor_season.unwrap_or(-1);
    let base_s = person.natal_base_seasons.unwrap_or(0).max(0);
    let ticked_s = person
        .natal_seasons
        .map_or(0, |v| gmath::floori(v.max(0.0)));
    let has_cap3 = person_has_capability(person, 3);
    let pid_s = person.id.clone();
    let has_waning = person
        .npc_traits
        .as_ref()
        .is_some_and(|nt| nt.health.iter().any(|s| s == "waning_years"));

    let natal_item = natal_id
        .parse::<ItemId>()
        .ok()
        .and_then(|id| db.items.get(id));
    let item_valid = natal_item.is_some_and(|it| {
        it.owner_id.as_deref() == Some(pid_s.as_str())
            && it.lost != Some(true)
            && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            && is_item_equipped(eq_opt.as_ref(), &natal_id)
    });
    if !item_valid {
        let natal_it = natal_item.cloned();
        if let Some(p) = db.people.get_mut(pid) {
            sim_rules::dao::revoke_natal_side_tree_subsidy_on_person(
                p,
                &natal_id,
                natal_it.as_ref(),
                gd,
            );
            p.natal_item_id = None;
            p.natal_paused = None;
            p.natal_anchor_season = None;
            p.natal_base_seasons = None;
            p.natal_seasons = None;
        }
        return true;
    }

    let eq_ids = equipped_id_list(eq_opt.as_ref());
    let owned_items = clone_equipped_items_fast(db, &pid_s, &eq_ids);
    // Always evaluate exact slot assignment via `EquipSlots::controlled_linear` rather than
    // trusting cached base-slot names, which misses 2nd-weapon overflow into capped `EXTRA`
    // slots (`RC3B-P2-01`).
    let should_pause =
        evaluate_control(person, &owned_items, &eq_ids, gd, graph, cache, has_waning).is_some_and(
            |ctrl| {
                let slot_entry = ctrl.slot_of.get(&natal_id).map(String::as_str);
                slot_entry.is_none()
                    || ctrl.unslotted.iter().any(|u| u == &natal_id)
                    || (slot_entry == Some(EXTRA_SLOT) && ctrl.limit <= 0)
            },
        );

    if should_pause && !was_paused {
        let mult = if has_cap3 { 2 } else { 1 };
        let banked = if anchor >= 0 {
            base_s + (abs_season - anchor).max(0) * mult
        } else if base_s > 0 {
            base_s
        } else {
            ticked_s
        };
        if let Some(p) = db.people.get_mut(pid) {
            p.natal_base_seasons = Some(banked);
            p.natal_paused = Some(true);
            p.natal_anchor_season = Some(-1);
        }
        return true;
    }
    if !should_pause && was_paused {
        if let Some(p) = db.people.get_mut(pid) {
            p.natal_paused = Some(false);
            p.natal_anchor_season = Some(abs_season);
        }
        return true;
    }
    false
}

fn evaluate_control(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    eq_ids: &[String],
    gd: Option<&GameData>,
    graph: Option<&DaoDoGraph>,
    cache: Option<&BuildGenCache>,
    has_waning: bool,
) -> Option<ControlResult> {
    if let Some(gd_ref) = gd {
        evaluate_control_with_sheet(person, owned_items, eq_ids, gd_ref, graph, cache)
    } else {
        Some(evaluate_control_fallback(
            person,
            owned_items,
            eq_ids,
            has_waning,
        ))
    }
}

fn evaluate_control_with_sheet(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    eq_ids: &[String],
    gd: &GameData,
    graph: Option<&DaoDoGraph>,
    cache: Option<&BuildGenCache>,
) -> Option<ControlResult> {
    let owned_bundle;
    let (gd_key, bundle) = match cache {
        Some(c) => (0_u64, c.bundle.as_ref()),
        None => {
            owned_bundle = cached_build_cfg(gd);
            (owned_bundle.0, owned_bundle.1.as_ref())
        }
    };
    let owned_graph;
    let eff_graph: Option<&DaoDoGraph> = match graph {
        Some(g) => Some(g),
        None if !person.tree_nodes.is_empty() && !gd.dao_do_map.nodes.is_empty() => {
            let key = if gd_key != 0 {
                gd_key
            } else {
                cached_build_cfg(gd).0
            };
            owned_graph = cached_dao_graph_for_key(key, gd);
            owned_graph.as_deref()
        }
        None => None,
    };

    let has_tree = !person.tree_nodes.is_empty();
    let active_masteries = if eff_graph.is_some() && person.dao_do_masteries.is_some() {
        parse_existing_masteries(person.dao_do_masteries.as_ref())
    } else {
        OrdMap::new()
    };
    let root = if has_tree || !active_masteries.is_empty() {
        extract_root_state(person)
    } else {
        RootState::default()
    };
    let dao_mods: Vec<ModSource> = if has_tree {
        eff_graph.map_or_else(Vec::new, |g| {
            g.collect_mods(&person.tree_nodes, &root, gd)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
                .collect()
        })
    } else {
        Vec::new()
    };
    let mut held = if has_tree {
        eff_graph.map_or_else(Vec::new, |g| g.held_effects(&person.tree_nodes))
    } else {
        Vec::new()
    };
    let mut mastery_mods = Vec::new();
    if let Some(g) = eff_graph
        && !active_masteries.is_empty()
    {
        let owned_mi;
        let m_idx_opt = match cache {
            Some(c) => c.mastery_idx.as_deref(),
            None => {
                let key = if gd_key != 0 {
                    gd_key
                } else {
                    cached_build_cfg(gd).0
                };
                owned_mi = cached_mastery_index_for_key(key, gd, g);
                owned_mi.as_deref()
            }
        };
        if let Some(m_idx) = m_idx_opt {
            mastery_mods =
                collect_mastery_mods(m_idx, g, &person.tree_nodes, &active_masteries, &root, gd);
            merge_held_effects(&mut held, m_idx.held_effects(&active_masteries));
        }
    }

    let ctx = SheetContext {
        items: owned_items,
        equipped_ids: eq_ids,
        dao_do_mods: &dao_mods,
        mastery_mods: &mastery_mods,
        held_effects: &held,
        trait_effects: bundle.trait_fx.as_deref(),
        cong_phap_config: Some(&bundle.cong_phap_cfg),
        equip_config: Some(&bundle.equip_cfg),
        ..SheetContext::default()
    };
    let sheet = match cache {
        Some(c) => build_numeric_with_meta(person, gd, &ctx, std::sync::Arc::clone(&c.sheet_meta)),
        None => build_numeric(person, gd, &ctx),
    };
    sheet.cached_control().cloned()
}

fn evaluate_control_fallback(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    eq_ids: &[String],
    has_waning: bool,
) -> ControlResult {
    let ecfg = EquipConfig::default();
    let empty_gd = GameData::default();
    controlled_linear(
        person,
        &empty_gd,
        owned_items,
        eq_ids,
        &LinearControlOptions {
            raw_than_thuc: 0.0,
            non_item_than_thuc_pct: 0.0,
            extra_artifact_slots: if has_waning { -1 } else { 0 },
            single_artifact: false,
            cfg: &ecfg,
        },
    )
}

fn is_item_equipped(equipped: Option<&Value>, item_id: &str) -> bool {
    match equipped {
        Some(Value::Array(arr)) => arr.iter().any(|v| {
            v.as_str() == Some(item_id) || v.get("id").and_then(Value::as_str) == Some(item_id)
        }),
        Some(Value::Object(map)) => map.values().any(|v| {
            v.as_str() == Some(item_id) || v.get("id").and_then(Value::as_str) == Some(item_id)
        }),
        _ => false,
    }
}

fn equipped_id_list(eq_opt: Option<&Value>) -> Vec<String> {
    let mut out = Vec::new();
    match eq_opt {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str))
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        Some(Value::Object(map)) => {
            for v in map.values() {
                if let Some(s) = v.as_str().or_else(|| v.get("id").and_then(Value::as_str))
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        _ => {}
    }
    out
}

fn clone_equipped_items_fast(
    db: &WorldDb,
    owner_id: &str,
    equipped_ids: &[String],
) -> Vec<ItemRecord> {
    if equipped_ids.is_empty() {
        return Vec::new();
    }
    let mut out = Vec::with_capacity(equipped_ids.len());
    for eq in equipped_ids {
        if let Ok(iid) = eq.parse::<ItemId>()
            && let Some(it) = db.items.get(iid)
            && it.owner_id.as_deref() == Some(owner_id)
        {
            out.push(it.clone());
        }
    }
    out
}
