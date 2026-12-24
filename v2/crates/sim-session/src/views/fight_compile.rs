//! Real v1-faithful `PersonRecord` -> `sim-combat` `Profile` compiler (`fighter_compiler.gd`).
//!
//! Uses `StatSheet`, equipped gear/sets, traits, Dao Do, Cluster Masteries, Side-Trees,
//! Dao Ways, wards, resists, companions, slotted talismans, and real learned/diagram arts
//! (falling back to `gd.combat_library_meta.typical[realm]` only when an NPC has no custom arts).

use std::sync::Mutex;

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data,
};
use sim_combat::types::{Constants, Profile};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::rules::{khi_huyet_max, than_thuc};
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, StatSheet, build_with_context, chunk_combat_kv,
};
use sim_rules::character::traits::effects_from_game_data as trait_effects_from_gd;
use sim_rules::dao::base_effect_name;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::side_tree::{
    ItemEntryView, LoadoutView, TechEntryView, collect_mods as side_tree_collect_mods,
};
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::{
    DaoWayCatalog, WayCharState, add_mods as way_add_mods, held_effects as way_held_effects,
};
use sim_rules::items::{ControlOptions, EquipConfig, controlled as controlled_items};
use sim_state::WorldDb;

use super::super::{
    equipped_slot_map, extract_masteries, extract_open_tree_nodes, extract_root_state,
    extract_unlocked_ways, extract_way_nodes_open, primary_element,
};

const SCOPE_TO_ENGINE: &[(&str, &str)] = &[
    ("hoa", "fire"),
    ("thuy", "water"),
    ("tho", "earth"),
    ("kim", "metal"),
    ("moc", "wood"),
    ("bang", "ice"),
    ("loi", "thunder"),
    ("phong", "wind"),
    ("quang", "light"),
    ("am", "dark"),
];

static COMBAT_ENV_CACHE: Mutex<Option<(String, Constants, LibraryData)>> = Mutex::new(None);

/// Optional pre-built Dao/Mastery/Way graph references passed during fighter compilation.
#[derive(Clone, Copy, Default)]
pub struct CompileGraphs<'a> {
    pub dao_graph: Option<&'a DaoDoGraph>,
    pub mastery_idx: Option<&'a MasteryIndex>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
}

/// Loads or reuses the compiled `(Constants, LibraryData)` pair for `gd`.
pub fn get_or_compile_combat_env(gd: &GameData) -> Result<(Constants, LibraryData), String> {
    let sig = format!(
        "{}:{}:{}:{}:{}",
        gd.version,
        gd.combat_effects.len(),
        gd.combat_arts.len(),
        gd.combat_items.len(),
        gd.items_sets.sets.len()
    );
    if let Ok(guard) = COMBAT_ENV_CACHE.lock()
        && let Some((cached_sig, k, lib)) = guard.as_ref()
        && *cached_sig == sig
    {
        return Ok((k.clone(), lib.clone()));
    }
    let mut k = constants_from_game_data(gd)?;
    let lib = compile_library(&mut k, gd)?;
    if let Ok(mut guard) = COMBAT_ENV_CACHE.lock() {
        *guard = Some((sig, k.clone(), lib.clone()));
    }
    Ok((k, lib))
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
        .filter_map(|&iid| db.items.get(iid).cloned())
        .collect();
    let eq_map = equipped_slot_map(person);
    let equipped_ids: Vec<String> = eq_map.values().cloned().collect();
    let root = extract_root_state(person);
    let open_nodes = extract_open_tree_nodes(person);

    let owned_graph = if graphs.dao_graph.is_none()
        && !open_nodes.is_empty()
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

    let way_state = WayCharState {
        id: person.id.clone(),
        realm_index: person.realm_index.max(0) as u32,
        sect_key: String::new(),
        ways_unlocked: extract_unlocked_ways(person),
        way_nodes_open: extract_way_nodes_open(person),
        way_glimpses_used: OrdMap::new(),
        avatar_way_id: None,
        tree_points: person.tree_points.unwrap_or(0).max(0) as u32,
        root,
    };
    let way_mods: Vec<ModSource> = wc_ref
        .map(|wc| {
            merge_effects(&mut held_effects, &way_held_effects(wc, &way_state));
            way_add_mods(wc, &way_state)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Way, m.scope))
                .collect()
        })
        .unwrap_or_default();

    let (side_tech_mods, side_item_mods) =
        collect_side_tree_mods(person, gd, &owned_items, &equipped_ids);
    let trait_fx = (!gd.traits.is_empty()).then(|| trait_effects_from_gd(gd));
    let sheet_ctx = SheetContext {
        items: &owned_items,
        equipped_ids: &equipped_ids,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        side_tree_item_mods: &side_item_mods,
        held_effects: &held_effects,
        trait_effects: trait_fx.as_ref(),
        ..SheetContext::default()
    };
    let sheet = build_with_context(gd, person, &sheet_ctx, &[]);
    let used_ids: Vec<String> = sheet
        .cached_control()
        .map(|c| c.used.clone())
        .unwrap_or(equipped_ids);

    let bundle = BuildBundle {
        person,
        db,
        gd,
        sheet: &sheet,
        owned_items: &owned_items,
        used_ids: &used_ids,
        held_effects: &held_effects,
        way_catalog: wc_ref,
        way_state: &way_state,
    };
    assemble_build_file_json(&bundle)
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
}

fn collect_tree_and_mastery_mods(
    person: &PersonRecord,
    gd: &GameData,
    root: &sim_rules::dao::RootState,
    open_nodes: &[u32],
    graph_ref: Option<&DaoDoGraph>,
    mi_ref: Option<&MasteryIndex>,
    held_effects: &mut Vec<String>,
) -> (Vec<ModSource>, Vec<ModSource>) {
    let mut dao_do_mods = Vec::new();
    let mut mastery_mods = Vec::new();
    let Some(g) = graph_ref else {
        return (dao_do_mods, mastery_mods);
    };
    if open_nodes.is_empty() {
        return (dao_do_mods, mastery_mods);
    }
    dao_do_mods = g
        .collect_mods(open_nodes, root, gd)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
        .collect();
    merge_effects(held_effects, &g.held_effects(open_nodes));
    if let Some(mi) = mi_ref {
        for (cid, mid) in extract_masteries(person).iter() {
            if let Some((_, opt)) = mi.option(mid) {
                if !opt.effect.is_empty() {
                    merge_effects(held_effects, std::slice::from_ref(&opt.effect));
                }
                for m in &opt.mods {
                    mastery_mods.push(ModSource::scoped(
                        format!("Mastery {cid}: {}", opt.name),
                        m.stat.clone(),
                        m.value,
                        ModKind::Tree,
                        m.scope.clone(),
                    ));
                }
            }
        }
    }
    (dao_do_mods, mastery_mods)
}

fn collect_side_tree_mods(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[ItemRecord],
    equipped_ids: &[String],
) -> (Vec<ModSource>, Vec<ModSource>) {
    let side_ranks = parse_side_tree_ranks(person);
    if side_ranks.is_empty() {
        return (Vec::new(), Vec::new());
    }
    let (tech_views, item_views, slotted_cp) = build_side_tree_views(person, owned_items);
    let eq_cfg = EquipConfig::default();
    let pre_ctrl = controlled_items(
        person,
        gd,
        owned_items,
        equipped_ids,
        &ControlOptions {
            base_than_thuc: 50.0,
            extra_artifact_slots: 0,
            single_artifact: false,
            cfg: &eq_cfg,
        },
    );
    let mut tech_ranks = OrdMap::new();
    let mut item_ranks = OrdMap::new();
    for (k, v) in side_ranks.iter() {
        if k.starts_with("item:") {
            item_ranks.insert(k.clone(), v.clone());
        } else {
            tech_ranks.insert(k.clone(), v.clone());
        }
    }
    let collect_kind = |ranks: &OrdMap<String, OrdMap<String, u32>>, kind: ModKind| {
        if ranks.is_empty() {
            return Vec::new();
        }
        let lv = LoadoutView {
            owner_id: &person.id,
            techs: &tech_views,
            items: &item_views,
            slotted_cong_phap: &slotted_cp,
            equipped_ids,
            controlled_items: &pre_ctrl.used,
            all_ranks: ranks,
        };
        side_tree_collect_mods(gd, &lv)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, kind, m.scope))
            .collect()
    };
    (
        collect_kind(&tech_ranks, ModKind::Tree),
        collect_kind(&item_ranks, ModKind::Item),
    )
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
    } = *b;
    let r = person.realm_index.clamp(0, 4) as usize;
    let stage_mult = stage_mult_from_gd(gd, person.stage);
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
    let ref_talent = fp("ref_talent", 45.0).max(1.0);
    let ref_tech_pow = fp("ref_tech_power", 1.0).max(0.1);
    let n_min = fp("n_min", 0.25);
    let n_max = fp("n_max", 8.0);
    let kh_base = khi_huyet_max(person, gd, sheet).total;
    let ref_kh = (ref_talent * 10.0 * stage_mult * (r as f64 + 1.0)).max(1.0);
    let n_body = (kh_base / ref_kh).clamp(n_min, n_max);
    let n_qi = ((person.level.max(1) as f64 * 0.05 + 1.0) * ref_tech_pow).clamp(n_min, n_max);

    let combat_keys: Vec<&str> = gd
        .combat_engine
        .mod_keys
        .iter()
        .map(String::as_str)
        .collect();
    let mut modifiers = Vec::new();
    for (k, v) in sheet.export_non_item_combat_lines(&combat_keys) {
        modifiers.push(json!({"key": k, "value": v}));
    }
    for m in sheet.scoped_lines() {
        if m.kind != ModKind::Item && combat_keys.contains(&m.stat.as_str()) {
            let mut out = Vec::new();
            chunk_combat_kv(&m.stat, m.value, &mut out);
            for (ck, cv) in out {
                modifiers.push(json!({"key": ck, "value": cv, "scope": m.scope}));
            }
        }
    }

    let mut arts = Vec::new();
    let mut art_seen = Vec::new();
    let mut wards = Vec::new();
    let mut named_items = Vec::new();
    let mut tech_layers = serde_json::Map::new();
    let mut tech_effects = Vec::new();
    let mut def_w = 0.0_f64;
    let mut def_b = 0.0_f64;

    if let Some(diag) = person.diagram.as_ref().filter(|d| d.lay) {
        for slot in &diag.slots {
            if let Some(aid) = slot.art_id.as_deref() {
                push_lib_art(gd, aid, false, &mut art_seen, &mut arts);
            }
        }
    }
    for key in slotted_tech_keys(person) {
        let Some(entry) = person.techniques.get(&key) else {
            continue;
        };
        let layer = entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(1);
        tech_layers.insert(key.clone(), json!(layer));
        if let Some(def) = &entry.def {
            for ab in &def.abilities {
                if (layer as f64) >= ab.unlock_layer {
                    push_lib_art(gd, &ab.ability_id, false, &mut art_seen, &mut arts);
                }
            }
            if let Some(passives) = &def.passives {
                modifiers.extend(passives.iter().cloned());
            }
            for ef in &def.effects {
                if let Some(nm) = ef.get("name").and_then(Value::as_str) {
                    tech_effects.push(Value::String(nm.to_owned()));
                }
            }
        }
    }
    for iid in used_ids {
        let Some(it) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        let base_id = it.base.as_deref().unwrap_or("");
        let is_body = gd
            .combat_bases
            .get_by_key(base_id)
            .is_some_and(|bd| bd.roles.iter().any(|rl| rl == "body_gear"));
        if is_body {
            def_b += it.defense.unwrap_or(0.0).max(0.0);
        } else {
            def_w += it.defense.unwrap_or(0.0).max(0.0);
        }
        if let Some(named) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(c_it) = gd.combat_items.get_by_key(named)
        {
            named_items.push(Value::String(named.to_owned()));
            for av in &c_it.arts {
                if let Some(aid) = av.as_str() {
                    push_lib_art(gd, aid, false, &mut art_seen, &mut arts);
                }
            }
        }
        if let Some(aff_arr) = it.affixes.as_ref().and_then(Value::as_array) {
            for a in aff_arr {
                if let (Some(st), Some(val)) = (
                    a.get("stat").and_then(Value::as_str),
                    a.get("value").and_then(Value::as_f64),
                ) && combat_keys.contains(&st)
                {
                    let mut line = json!({"key": st, "value": val});
                    if let Some(sc) = a.get("scope").filter(|v| v.is_array()) {
                        line["scope"] = sc.clone();
                    }
                    modifiers.push(line);
                }
            }
        }
        if let Some(raw_arts) = it.arts.as_ref().and_then(Value::as_array) {
            for rv in raw_arts {
                if let Some(aid) = rv.as_str() {
                    push_lib_art(gd, aid, false, &mut art_seen, &mut arts);
                }
            }
        }
        if let Some(bdef) = gd.combat_bases.get_by_key(base_id) {
            if bdef.roles.iter().any(|rl| rl == "weapon")
                && let Some(ca) = bdef.common_art.as_deref()
            {
                push_lib_art(gd, ca, true, &mut art_seen, &mut arts);
            }
            if let Some(cw) = bdef.common_ward.as_deref().filter(|s| !s.is_empty())
                && (is_body || bdef.roles.iter().any(|rl| rl == "ward_gear"))
            {
                wards.push(json!({"id": cw, "own_slot": is_body}));
            }
        }
    }
    if let Some(wc) = way_catalog {
        for (wid, open) in way_state.way_nodes_open.iter() {
            let Some(wg) = wc.way(wid) else { continue };
            for &nid in open {
                if let Some(aid) = wg.nodes.get(nid as usize).and_then(|n| n.art_id.as_deref()) {
                    push_lib_art(gd, aid, false, &mut art_seen, &mut arts);
                }
            }
        }
    }
    if let Some(arr) = person.slotted_talismans.as_ref().and_then(Value::as_array) {
        for entry in arr {
            let aid = entry
                .as_str()
                .or_else(|| entry.get("art_id").and_then(Value::as_str))
                .or_else(|| entry.get("template").and_then(Value::as_str));
            if let Some(id) = aid {
                push_lib_art(gd, id, false, &mut art_seen, &mut arts);
            }
        }
    }
    // Typical kit fallback ONLY when character has zero custom arts (matches v1 _apply_typical_kit_fallback).
    if arts.is_empty()
        && let Some(typ_arts) = typ_val
            .as_ref()
            .and_then(|v| v.get("arts"))
            .and_then(Value::as_array)
    {
        arts.extend(typ_arts.iter().cloned());
    }

    let power_base = gd
        .realms
        .iter()
        .nth(r)
        .map(|(_, _, rm)| rm.power_base)
        .filter(|&v| v > 0.0)
        .unwrap_or(10.0 * sim_core::gmath::pow(4.0, r as f64));
    let denom = (power_base * stage_mult).max(1.0);
    let a_w = def_w / denom;
    let a_b = def_b / denom;
    let ws_base = 100.0 * fg("ward_gear_scale", 0.30) * a_w;
    layers[2] = 100.0 * fg("layer_gear_scale", 0.47) * (a_w + a_b);
    let ward_block = fg("flesh_block", 4.4) * n_body + fg("gear_block", 12.0) * a_w.min(1.0);
    let typ_ws = typ_val
        .as_ref()
        .and_then(|v| v.get("ward"))
        .and_then(|w| w.get("ws_base"))
        .and_then(Value::as_f64)
        .unwrap_or(30.8);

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
        "stage_mult": stage_mult,
        "divine_sense": (than_thuc(person, gd, sheet).total / 100.0).max(0.5),
        "ward": {
            "ws_base": if ws_base > 0.0 { ws_base } else { typ_ws },
            "we": sheet.total("ward_efficiency_pct"),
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
        "companions": collect_companions_json(person, db),
    });
    if a_b > 0.0 {
        out["body"] = json!({
            "block": fg("gear_block", 12.0) * a_b,
            "resistance": sheet.total("resist_pct"),
            "shield": 0.1 + sheet.total("body_shield_pct") * 0.01,
            "layers": [100.0 * fg("layer_gear_scale", 0.47) * a_b, 0.0, 0.0, 0.0],
        });
    }
    out
}

fn push_lib_art(
    gd: &GameData,
    aid: &str,
    common: bool,
    seen: &mut Vec<String>,
    arts: &mut Vec<Value>,
) {
    if gd.combat_arts.get_by_key(aid).is_some() && !seen.iter().any(|x| x == aid) {
        seen.push(aid.to_owned());
        if common {
            arts.push(json!({"lib": aid, "is_common_rolled": true}));
        } else {
            arts.push(json!({"lib": aid}));
        }
    }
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
        "stage_mult": stage_mult_from_gd(gd, person.stage),
        "arts": [{ "name": "basic_strike", "c": 1.2, "cost": 0.02, "cd": 1.5, "element": elem, "dtype": "phys" }],
    })
}

fn stage_mult_from_gd(gd: &GameData, stage: i64) -> f64 {
    let step = gd
        .cultivation_realms_meta
        .sections
        .get(&"ladder".to_owned())
        .and_then(|l| l.get("stage_power_step"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.12);
    1.0 + (stage.clamp(0, 3) as f64) * step
}

fn slotted_tech_keys(person: &PersonRecord) -> Vec<String> {
    let mut keys = Vec::new();
    for opt in [person.main_tech.as_deref(), person.second_tech.as_deref()] {
        if let Some(k) = opt.filter(|s| !s.is_empty()) {
            keys.push(k.to_owned());
        }
    }
    for k in &person.aux_tech {
        if !k.is_empty() && !keys.contains(k) {
            keys.push(k.clone());
        }
    }
    keys
}

fn build_side_tree_views(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
) -> (Vec<TechEntryView>, Vec<ItemEntryView>, Vec<String>) {
    let techs = person
        .techniques
        .iter()
        .map(|(k, entry)| {
            let def = entry.def.as_deref();
            TechEntryView {
                key: k.clone(),
                tech_id: def.map_or_else(|| k.clone(), |d| d.tech_id.clone()),
                tech_kind: def.map_or_else(String::new, |d| d.tech_kind.clone()),
                name: def.map_or_else(|| k.clone(), |d| d.name.clone()),
                layer: entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(0) as u32,
                names: def.map_or_else(Vec::new, |d| d.names.clone()),
                side_tree_template: None,
            }
        })
        .collect();
    let items = owned_items
        .iter()
        .map(|it| ItemEntryView {
            id: it.id.clone(),
            name: it.name.clone().unwrap_or_default(),
            kind: it.kind.clone().unwrap_or_default(),
            named: it.named.clone(),
            base: it.base.clone().unwrap_or_default(),
            family: it.family_id.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0).max(0) as u32,
            side_tree_template: None,
            destroyed: false,
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    (techs, items, slotted_tech_keys(person))
}

fn parse_side_tree_ranks(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
    let mut out = OrdMap::new();
    let Some(obj) = person.side_tree_ranks.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (tid, nv) in obj {
        let Some(nodes) = nv.as_object() else {
            continue;
        };
        let mut inner = OrdMap::new();
        for (nid, rv) in nodes {
            if let Some(rk) = rv.as_u64() {
                inner.insert(nid.clone(), rk as u32);
            }
        }
        out.insert(tid.clone(), inner);
    }
    out
}

fn collect_companions_json(person: &PersonRecord, db: &WorldDb) -> Vec<Value> {
    let mut comps = Vec::new();
    for &bid in db.living() {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if b.is_beast
            && b.owner_id.as_deref() == Some(person.id.as_str())
            && b.hatched.unwrap_or(true)
            && b.active_in_combat.unwrap_or(false)
        {
            comps.push(json!({
                "id": b.id, "name": b.name,
                "realm": b.realm_index.clamp(0, 4),
                "n_body": 0.4 + 0.15 * b.stage.max(0) as f64,
            }));
        }
    }
    if let Some(arr) = person.insect_colonies.as_ref().and_then(Value::as_array) {
        for c in arr {
            if c.get("deployed").and_then(Value::as_bool) == Some(true) {
                let pop = c
                    .get("population")
                    .or_else(|| c.get("count"))
                    .and_then(Value::as_u64)
                    .unwrap_or(10) as f64;
                comps.push(json!({
                    "id": c.get("id").and_then(Value::as_str).unwrap_or("swarm"),
                    "name": c.get("species").and_then(Value::as_str).unwrap_or("swarm"),
                    "realm": c.get("realm_index").and_then(Value::as_i64).unwrap_or(0).clamp(0, 4),
                    "n_body": (pop / 40.0).clamp(0.15, 1.5),
                }));
            }
        }
    }
    comps
}

fn merge_effects(dst: &mut Vec<String>, src: &[String]) {
    for raw in src {
        let base = base_effect_name(raw);
        if !base.is_empty() && !dst.iter().any(|x| base_effect_name(x) == base) {
            dst.push(raw.clone());
        }
    }
}
