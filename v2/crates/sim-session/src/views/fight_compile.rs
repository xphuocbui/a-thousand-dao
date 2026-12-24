//! Real v1-faithful `PersonRecord` -> `sim-combat` `Profile` compiler (`fighter_compiler.gd`).

#[path = "fight_companions.rs"]
mod fight_companions;

use std::sync::{Arc, Mutex};

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data,
};
use sim_combat::types::{Constants, Profile};
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::rules::khi_huyet_max;
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, StatSheet, build_with_context, chunk_combat_kv,
};
use sim_rules::character::traits::{TraitEffects, effects_from_game_data as trait_effects_from_gd};
use sim_rules::cultivation::cong_phap::{self, CongPhapConfig};
use sim_rules::cultivation::ladder;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::person_capabilities;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::{
    DaoWayCatalog, WayCharState, add_mods as way_add_mods, held_effects as way_held_effects,
};
use sim_rules::items::EquipConfig;
use sim_state::WorldDb;

use self::fight_companions::{
    SCOPE_TO_ENGINE, character_mod_keys, collect_companions_json, collect_side_tree_mods,
    collect_tree_and_mastery_mods, merge_effects, push_lib_art, slotted_tech_keys,
    weapon_element_art_override,
};
use super::super::dao::way_state_from_person;
use super::super::{
    equipped_slot_map, extract_open_tree_nodes, extract_root_state, primary_element,
};

type CombatEnvCacheEntry = (String, Arc<Constants>, Arc<LibraryData>);

static COMBAT_ENV_CACHE: Mutex<Option<CombatEnvCacheEntry>> = Mutex::new(None);

/// Optional pre-built Dao/Mastery/Way graphs and rule configs passed during fighter compilation.
#[derive(Clone, Copy, Default)]
pub struct CompileGraphs<'a> {
    pub dao_graph: Option<&'a DaoDoGraph>,
    pub mastery_idx: Option<&'a MasteryIndex>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
    pub equip_config: Option<&'a EquipConfig>,
    pub cong_phap_config: Option<&'a CongPhapConfig>,
    pub trait_effects: Option<&'a TraitEffects>,
}

/// Loads or reuses the shared `Arc`-wrapped `(Constants, LibraryData)` pair (zero deep clone).
pub fn get_or_compile_combat_env_arc(
    gd: &GameData,
) -> Result<(Arc<Constants>, Arc<LibraryData>), String> {
    let sig = format!(
        "{}:{}:{}:{}:{}:{}:{}:{}",
        gd.version,
        gd.combat_effects.len(),
        gd.combat_arts.len(),
        gd.combat_items.len(),
        gd.items_sets.sets.len(),
        gd.combat_engine.mod_keys.len(),
        gd.combat_engine.k.len(),
        gd.combat_rules.fighter_pools.len(),
    );
    if let Ok(guard) = COMBAT_ENV_CACHE.lock()
        && let Some((cached_sig, k, lib)) = guard.as_ref()
        && *cached_sig == sig
    {
        return Ok((Arc::clone(k), Arc::clone(lib)));
    }
    let mut k = constants_from_game_data(gd)?;
    let lib = compile_library(&mut k, gd)?;
    let k_arc = Arc::new(k);
    let lib_arc = Arc::new(lib);
    if let Ok(mut guard) = COMBAT_ENV_CACHE.lock() {
        *guard = Some((sig, Arc::clone(&k_arc), Arc::clone(&lib_arc)));
    }
    Ok((k_arc, lib_arc))
}

/// Drops the static compiled `(Constants, LibraryData)` cache to reclaim ~60 MiB native RAM
/// after one-shot interactive practice fights.
pub fn clear_combat_env_cache() {
    if let Ok(mut guard) = COMBAT_ENV_CACHE.lock() {
        *guard = None;
    }
}

/// Loads or reuses the compiled `(Constants, LibraryData)` pair for `gd`.
pub fn get_or_compile_combat_env(gd: &GameData) -> Result<(Constants, LibraryData), String> {
    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    Ok(((*k).clone(), (*lib).clone()))
}

/// Compiles a real [`PersonRecord`] into a `sim-combat` [`Profile`] using cached env.
pub fn compile_person_profile(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Result<Profile, String> {
    let (k, lib) = get_or_compile_combat_env(gd)?;
    compile_person_profile_with_env(person, db, gd, &k, &lib, graphs)
}

/// Compiles a real [`PersonRecord`] using a caller-provided `(Constants, LibraryData)` pair.
pub fn compile_person_profile_with_env(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    k: &Constants,
    lib: &LibraryData,
    graphs: CompileGraphs<'_>,
) -> Result<Profile, String> {
    let mut k_local = k.clone();
    if gd.combat_arts.is_empty() {
        let fallback = minimal_sim_build_json(person, gd);
        return compile_sim_build_json(&mut k_local, &fallback);
    }
    let bf = person_to_sim_build_full(person, db, gd, graphs);
    compile_build_json(&mut k_local, lib, &bf)
}

/// Builds the full v1-faithful `character_build_file` JSON for `person`.
#[must_use]
pub fn person_to_sim_build_full(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    graphs: CompileGraphs<'_>,
) -> Value {
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))
        .cloned()
        .collect();
    let eq_map = equipped_slot_map(person);
    let equipped_ids: Vec<String> = eq_map.values().cloned().collect();
    let root = extract_root_state(person);
    let open_nodes = extract_open_tree_nodes(person);

    let owned_graph = if graphs.dao_graph.is_none()
        && (!open_nodes.is_empty() || person.dao_do_masteries.is_some())
        && !gd.dao_do_map.nodes.is_empty()
    {
        DaoDoGraph::from_map(&gd.dao_do_map).ok()
    } else {
        None
    };
    let graph_ref = graphs.dao_graph.or(owned_graph.as_ref());
    let owned_mi = if graphs.mastery_idx.is_none() && person.dao_do_masteries.is_some() {
        graph_ref.map(|g| MasteryIndex::build(g, &gd.dao_do_masteries))
    } else {
        None
    };
    let mi_ref = graphs.mastery_idx.or(owned_mi.as_ref());
    let owned_wc = if graphs.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !gd.dao_ways.is_empty()
    {
        Some(DaoWayCatalog::from_game_data_unchecked(gd))
    } else {
        None
    };
    let wc_ref = graphs.way_catalog.or(owned_wc.as_ref());

    let mut held_effects: Vec<String> = Vec::new();
    let (dao_do_mods, mastery_mods) = collect_tree_and_mastery_mods(
        person,
        gd,
        &root,
        &open_nodes,
        graph_ref,
        mi_ref,
        &mut held_effects,
    );
    let way_state = way_state_from_person(person, db);
    let way_mods: Vec<ModSource> = wc_ref
        .map(|wc| {
            merge_effects(&mut held_effects, &way_held_effects(wc, &way_state));
            way_add_mods(wc, &way_state)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Way, m.scope))
                .collect()
        })
        .unwrap_or_default();

    let owned_eq_cfg;
    let eq_cfg = match graphs.equip_config {
        Some(cfg) => cfg,
        None => {
            owned_eq_cfg = EquipConfig::from_game_data(gd);
            &owned_eq_cfg
        }
    };
    let owned_cp_cfg;
    let cp_cfg = match graphs.cong_phap_config {
        Some(cfg) => cfg,
        None => {
            owned_cp_cfg = CongPhapConfig::from_game_data(gd);
            &owned_cp_cfg
        }
    };
    let owned_trait_fx;
    let trait_fx = match graphs.trait_effects {
        Some(fx) => Some(fx),
        None if !gd.traits.is_empty() => {
            owned_trait_fx = trait_effects_from_gd(gd);
            Some(&owned_trait_fx)
        }
        None => None,
    };

    // Pre-item sheet supplies real than_thuc/artifact_slots/single_artifact for side-tree gating.
    let pre_ctx = SheetContext {
        dao_do_mods: &dao_do_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        held_effects: &held_effects,
        trait_effects: trait_fx,
        equip_config: Some(eq_cfg),
        cong_phap_config: Some(cp_cfg),
        ..SheetContext::default()
    };
    let pre_sheet = build_with_context(gd, person, &pre_ctx, &[]);
    let (side_tech_mods, side_item_mods) =
        collect_side_tree_mods(person, gd, &owned_items, &equipped_ids, eq_cfg, &pre_sheet);

    let sheet_ctx = SheetContext {
        items: &owned_items,
        equipped_ids: &equipped_ids,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        side_tree_item_mods: &side_item_mods,
        held_effects: &held_effects,
        trait_effects: trait_fx,
        equip_config: Some(eq_cfg),
        cong_phap_config: Some(cp_cfg),
        ..SheetContext::default()
    };
    let sheet = build_with_context(gd, person, &sheet_ctx, &[]);
    let used_ids: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or(equipped_ids);

    assemble_build_file_json(&BuildBundle {
        person,
        db,
        gd,
        sheet: &sheet,
        owned_items: &owned_items,
        used_ids: &used_ids,
        held_effects: &held_effects,
        way_catalog: wc_ref,
        way_state: &way_state,
        cp_cfg,
    })
}

struct BuildBundle<'a> {
    person: &'a PersonRecord,
    db: &'a WorldDb,
    gd: &'a GameData,
    sheet: &'a StatSheet,
    owned_items: &'a [ItemRecord],
    used_ids: &'a [String],
    held_effects: &'a [String],
    way_catalog: Option<&'a DaoWayCatalog>,
    way_state: &'a WayCharState,
    cp_cfg: &'a CongPhapConfig,
}

fn assemble_build_file_json(b: &BuildBundle<'_>) -> Value {
    let BuildBundle {
        person,
        db,
        gd,
        sheet,
        owned_items,
        used_ids,
        held_effects,
        way_catalog,
        way_state,
        cp_cfg,
    } = *b;
    let r = person.realm_index.clamp(0, 4) as usize;
    let stage_m = ladder::stage_mult(gd, person.stage);
    let typ_val = gd.combat_library_meta.typical.get(r).map(data_val_to_json);
    let mut layers = vec![0.0; 5];
    if let Some(arr) = typ_val
        .as_ref()
        .and_then(|v| v.get("layers"))
        .and_then(Value::as_array)
    {
        for (i, lv) in arr.iter().enumerate().take(5) {
            layers[i] = lv.as_f64().unwrap_or(0.0);
        }
    }
    layers[0] = 0.0;

    let fp = |k: &str, d: f64| {
        gd.combat_rules
            .fighter_pools
            .get(&k.to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let fg = |k: &str, d: f64| {
        gd.combat_rules
            .fighter_gear
            .get(&k.to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let attr_d = |k: &str, d: f64| {
        gd.character_attributes
            .sections
            .get("derived")
            .and_then(|s| s.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let lc = LinhCan::from_person(person);
    let realm_def = gd.realms.iter().nth(r).map(|(_, _, rm)| rm);
    let per_cc = attr_d("khi_huyet_per_can_cot", 10.0);
    let kh_mult = realm_def.map_or(1.0, |rm| rm.khi_huyet_mult.max(1e-6));
    let ll_base = realm_def.map_or(100.0, |rm| rm.linh_luc_base.max(1e-6));
    let ref_talent = fp("ref_talent", 45.0).max(1.0);
    let ref_tech_pow = fp("ref_tech_power", 1.0).max(0.1);
    let n_min = fp("n_min", 0.25);
    let n_max = fp("n_max", 8.0);
    let body_pool = (sheet.effective("can_cot", person) * per_cc * kh_mult * stage_m).max(1.0);
    let mut qi_pool = ll_base
        * stage_m
        * cong_phap::tech_power(person, &lc, cp_cfg, sheet.effective("ngo_tinh", person));
    if person_capabilities(person).contains(&4) {
        let conv = attr_d("linh_luc_conversion", 0.0) * khi_huyet_max(person, gd, sheet).total;
        let pct_mult = sheet.mult("linh_luc_pct");
        if pct_mult > 0.0 {
            qi_pool += conv / pct_mult;
        }
    }
    let n_body = (body_pool / (ref_talent * per_cc * kh_mult).max(1.0)).clamp(n_min, n_max);
    let n_qi = (qi_pool / (ll_base * ref_tech_pow).max(1.0)).clamp(n_min, n_max);
    let n_body_eff = n_body * sheet.mult("khi_huyet_pct");

    let owned_keys = character_mod_keys(gd);
    let combat_keys: Vec<&str> = owned_keys.iter().map(String::as_str).collect();
    let mut modifiers = Vec::new();
    for (k, v) in sheet.export_non_item_combat_lines(&combat_keys) {
        modifiers.push(json!({"key": k, "value": v}));
    }
    let mut scoped_agg: OrdMap<(String, Vec<String>), f64> = OrdMap::new();
    for m in sheet.scoped_lines() {
        if m.kind != ModKind::Item && combat_keys.contains(&m.stat.as_str()) {
            let key = (m.stat.clone(), m.scope.clone());
            let prev = scoped_agg.get(&key).copied().unwrap_or(0.0);
            scoped_agg.insert(key, prev + m.value);
        }
    }
    for ((st, sc), val) in scoped_agg.iter() {
        if *val == 0.0 {
            continue;
        }
        let mut out = Vec::new();
        chunk_combat_kv(st, *val, &mut out);
        for (ck, cv) in out {
            modifiers.push(json!({"key": ck, "value": cv, "scope": sc}));
        }
    }

    let max_art_slots = gd
        .combat_library_meta
        .constants
        .get("slots_by_realm")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(r))
        .and_then(DataVal::as_i64)
        .unwrap_or(3 + r as i64)
        .max(1) as usize;
    let bonus_slots = gmath::floori(sheet.total("bonus_slots")).max(0) as usize;
    let art_cap = max_art_slots + bonus_slots;

    let mut arts = Vec::new();
    let mut art_seen = Vec::new();
    let mut wards = Vec::new();
    let mut named_items = Vec::new();
    let mut tech_layers = serde_json::Map::new();
    let mut tech_effects: Vec<Value> = Vec::new();
    let mut atk_total = 0.0_f64;
    let mut def_w = 0.0_f64;
    let mut def_b = 0.0_f64;

    if let Some(diag) = person.diagram.as_ref().filter(|d| d.lay) {
        for slot in &diag.slots {
            if let Some(aid) = slot.art_id.as_deref() {
                push_lib_art(gd, aid, false, art_cap, &mut art_seen, &mut arts, None);
            }
        }
    }
    for key in slotted_tech_keys(person) {
        let Some(entry) = person.techniques.get(&key) else {
            continue;
        };
        let Some(tview) = cong_phap::technique_entry(person, &key) else {
            continue;
        };
        if !cong_phap::usable(&lc, &tview) {
            continue;
        }
        let is_adapted = cong_phap::is_adapted_bypass(&lc, &tview);
        let layer = entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(1);
        let tid = entry
            .def
            .as_deref()
            .map_or_else(|| key.clone(), |d| d.tech_id.clone());
        tech_layers.insert(tid.clone(), json!(layer));
        if let Some(def) = &entry.def {
            for ab in &def.abilities {
                if (layer as f64) >= ab.unlock_layer {
                    let extra = is_adapted.then(|| json!({"adapted_copy": true}));
                    push_lib_art(
                        gd,
                        &ab.ability_id,
                        false,
                        art_cap,
                        &mut art_seen,
                        &mut arts,
                        extra,
                    );
                }
            }
            if let Some(passives) = &def.passives {
                for pl in passives {
                    let mut p = pl.clone();
                    if is_adapted && let Some(v) = p.get("value").and_then(Value::as_f64) {
                        p["value"] = json!(v * 0.90);
                    }
                    modifiers.push(p);
                }
            }
            if !def.effects.is_empty() {
                for ef in &def.effects {
                    let ul = ef.get("unlock_layer").and_then(Value::as_i64).unwrap_or(1);
                    if layer >= ul
                        && let Some(nm) = ef
                            .get("name")
                            .and_then(Value::as_str)
                            .or_else(|| ef.as_str())
                        && !tech_effects.iter().any(|x| x.as_str() == Some(nm))
                    {
                        tech_effects.push(Value::String(nm.to_owned()));
                    }
                }
            } else if let Some(lib_te) = gd.combat_library_meta.tech_effects.get(&tid) {
                for ef in lib_te {
                    if layer >= i64::from(ef.unlock_layer)
                        && !tech_effects
                            .iter()
                            .any(|x| x.as_str() == Some(ef.name.as_str()))
                    {
                        tech_effects.push(Value::String(ef.name.clone()));
                    }
                }
            }
        }
    }

    for iid in used_ids {
        let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        if it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
            || it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
        {
            continue;
        }
        let base_id = it.base.as_deref().unwrap_or("");
        let bdef = gd.combat_bases.get_by_key(base_id);
        let roles: &[String] = bdef.map_or(&[], |bd| bd.roles.as_slice());
        let is_body = roles.iter().any(|rl| rl == "body_gear");
        atk_total += it.attack.unwrap_or(0.0).max(0.0);
        if is_body {
            def_b += it.defense.unwrap_or(0.0).max(0.0);
        } else {
            def_w += it.defense.unwrap_or(0.0).max(0.0);
        }

        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty()) {
            if let Some(c_it) = gd.combat_items.get_by_key(named) {
                named_items.push(Value::String(named.to_owned()));
                for av in &c_it.arts {
                    if let Some(aid) = av.as_str() {
                        push_lib_art(gd, aid, false, art_cap, &mut art_seen, &mut arts, None);
                    }
                }
            }
            continue;
        }
        if let Some(aff_arr) = it.affixes.as_ref().and_then(Value::as_array) {
            for a in aff_arr {
                if let (Some(st), Some(val)) = (
                    a.get("stat").and_then(Value::as_str),
                    a.get("value").and_then(Value::as_f64),
                ) && combat_keys.contains(&st)
                {
                    let mut out = Vec::new();
                    chunk_combat_kv(st, val, &mut out);
                    for (ck, cv) in out {
                        let mut line = json!({"key": ck, "value": cv});
                        if let Some(sc) = a.get("scope").filter(|v| v.is_array()) {
                            line["scope"] = sc.clone();
                        }
                        modifiers.push(line);
                    }
                }
            }
        }
        if let Some(raw_arts) = it.arts.as_ref().and_then(Value::as_array) {
            for rv in raw_arts {
                if let Some(aid) = rv.as_str() {
                    push_lib_art(gd, aid, false, art_cap, &mut art_seen, &mut arts, None);
                }
            }
        }
        if let Some(bd) = bdef {
            if roles.iter().any(|rl| rl == "weapon")
                && let Some(ca) = bd.common_art.as_deref()
            {
                let ov = weapon_element_art_override(gd, it, ca);
                push_lib_art(gd, ca, true, art_cap, &mut art_seen, &mut arts, ov);
            }
            if let Some(r0) = roles.first()
                && (r0 == "body_gear" || r0 == "ward_gear")
                && let Some(cw_obj) = bd.common_ward_obj.as_ref()
            {
                let mut w = data_val_to_json(cw_obj);
                if let Some(obj) = w.as_object_mut() {
                    obj.insert(
                        "source".to_owned(),
                        json!(format!("item {}", it.name.as_deref().unwrap_or(iid))),
                    );
                    obj.insert("own_slot".to_owned(), json!(r0 == "body_gear"));
                }
                wards.push(w);
            }
        }
    }
    if let Some(wc) = way_catalog {
        for (wid, open) in way_state.way_nodes_open.iter() {
            let Some(wg) = wc.way(wid) else { continue };
            for &nid in open {
                if let Some(aid) = wg.nodes.get(nid as usize).and_then(|n| n.art_id.as_deref()) {
                    push_lib_art(gd, aid, false, art_cap, &mut art_seen, &mut arts, None);
                }
            }
        }
    }
    // Typical kit fallback ONLY when character has zero custom arts.
    if arts.is_empty()
        && let Some(typ_arts) = typ_val
            .as_ref()
            .and_then(|v| v.get("arts"))
            .and_then(Value::as_array)
    {
        for ta in typ_arts.iter().take(art_cap) {
            arts.push(ta.clone());
        }
    }

    // F15: Deduct own unscoped damage_more from typical L2 so L2 is never double-counted.
    let mut own_l2 = 0.0_f64;
    for mv in &modifiers {
        let is_unscoped = mv
            .get("scope")
            .and_then(Value::as_array)
            .is_none_or(Vec::is_empty);
        if is_unscoped && mv.get("key").and_then(Value::as_str) == Some("damage_more") {
            own_l2 += mv.get("value").and_then(Value::as_f64).unwrap_or(0.0);
        }
    }
    for n_id in &named_items {
        if let Some(nid) = n_id.as_str()
            && let Some(cit) = gd.combat_items.get_by_key(nid)
        {
            for cm in &cit.modifiers {
                if cm.key == "damage_more" && cm.scope.is_empty() {
                    own_l2 += cm.value;
                }
            }
        }
    }
    layers[1] = (layers[1] - own_l2).max(0.0);

    let power_base = realm_def
        .map(|rm| rm.power_base)
        .filter(|&v| v > 0.0)
        .unwrap_or_else(|| 10.0 * gmath::pow(4.0, r as f64));
    let unit = (power_base * gmath::sqrt(stage_m.max(1e-9))).max(1.0);
    let a_w = def_w / unit;
    let a_b = def_b / unit;
    layers[2] = 100.0 * atk_total / unit;

    let mut w_layers = vec![40.0, 40.0, 20.0, 10.0];
    if let Some(arr) = typ_val
        .as_ref()
        .and_then(|v| v.get("ward"))
        .and_then(|w| w.get("layers"))
        .and_then(Value::as_array)
    {
        for (i, lv) in arr.iter().enumerate().take(4) {
            w_layers[i] = lv.as_f64().unwrap_or(w_layers[i]);
        }
    }
    w_layers[1] = 100.0 * fg("layer_gear_scale", 0.47) * a_w;
    let ws = 100.0 * fg("ward_gear_scale", 0.30) * a_w;
    let ward_block = fg("flesh_block", 4.4) * n_body_eff + fg("gear_block", 12.0) * a_w.min(1.0);

    let mut purity = serde_json::Map::new();
    let root = extract_root_state(person);
    for (el, val) in root
        .elements
        .iter()
        .chain(root.variants.iter())
        .chain(root.road.iter())
    {
        if let Some((_, eng)) = SCOPE_TO_ENGINE.iter().find(|(vi, _)| *vi == el.as_str())
            && *val > 0.0
        {
            purity.insert((*eng).to_owned(), json!(root.purity(el)));
        }
    }
    let mut out = json!({
        "name": if person.name.is_empty() { person.id.as_str() } else { person.name.as_str() },
        "realm": r,
        "layers": layers,
        "n_body": n_body,
        "n_qi": n_qi,
        "stage_mult": stage_m,
        "bonus_slots": bonus_slots,
        "ward": {
            "ws_base": ws,
            "we": ws,
            "layers": w_layers,
            "block": ward_block,
        },
        "modifiers": modifiers,
        "items": named_items,
        "arts": arts,
        "wards": wards,
        "purity": Value::Object(purity),
        "tech_layers": Value::Object(tech_layers),
        "tech_effects": tech_effects,
        "tree_effects": held_effects,
        "tree_lines_on_sheet": true,
        "companions": collect_companions_json(person, db, gd),
    });
    if a_b > 0.0 {
        out["body"] = json!({
            "block": fg("gear_block", 12.0) * a_b,
            "layers": [0.0, 100.0 * fg("layer_gear_scale", 0.47) * a_b, 0.0, 0.0],
        });
    }
    out
}

fn minimal_sim_build_json(person: &PersonRecord, gd: &GameData) -> Value {
    let elem = primary_element(person);
    let realm = person.realm_index.clamp(0, 4);
    let sheet = build_with_context(gd, person, &SheetContext::default(), &[]);
    json!({
        "name": person.name,
        "realm": realm,
        "M": 3.0 + realm as f64,
        "n_body": (1.0 + (person.level.max(0) as f64) * 0.02 + sheet.total("khi_huyet_pct") * 0.01).max(0.25),
        "n_qi": (1.0 + (person.level.max(0) as f64) * 0.02 + sheet.total("linh_luc_pct") * 0.01).max(0.25),
        "crit": (0.05 + sheet.total("crit_chance_pct") * 0.01).clamp(0.0, 0.9),
        "evade": (sheet.total("evade_pct") * 0.01).clamp(0.0, 0.75),
        "stage_mult": ladder::stage_mult(gd, person.stage),
        "arts": [{ "name": "basic_strike", "c": 1.2, "cost": 0.02, "cd": 1.5, "element": elem, "dtype": "phys" }],
    })
}
