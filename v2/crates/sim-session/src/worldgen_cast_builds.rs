//! Authored cast build hydration, shared `CongPhap` def builder, `thien_phu` roller, and
//! `economy.json` starter purse helper (extracted from `worldgen_history.rs`).

#[path = "worldgen_cast_helpers.rs"]
mod worldgen_cast_helpers;
use worldgen_cast_helpers::authored_gate_fate;
pub(crate) use worldgen_cast_helpers::{
    attune_npc_natal, build_named_item_record, build_tech_def_from_template, extra_slot_cap,
    is_named_item_available, is_unique_named, npc_point_split_map_points,
    populate_npc_talisman_pouch, realm_climb_years, roll_thien_phu_6, starter_purse_for_realm,
    way_matches_element,
};

use std::sync::Arc;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, SectId};
use sim_data::records_entities::{BtFateRecord, PersonTechRecord, SkillEntryRecord};
use sim_data::{CastBuildDef, DataVal, GameData, HistoryPersonDef, ItemRecord, PersonRecord};
use sim_rules::cultivation::ladder::{points_total, stage_first_level};
use sim_rules::dao::VariantMeta;
use sim_rules::dao::allocator::AllocatorConfig;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::items::slots::{EXTRA_SLOT, EquipConfig, can_equip_in_slot};
use sim_state::WorldDb;
use sim_world::build_gen::BuildGenCache;
use sim_world::economy::data_val_to_json;

use super::WORLD_START_YEAR;
use super::worldgen_npc_builds::{
    NpcNodeGuard, apply_opened_node_grants, node_blocked_for_npc, open_targets_along_graph,
    root_state_of, strongest_element,
};
use super::worldgen_player::{CastLeftoverAllocCtx, allocate_cast_leftover_tree};

fn make_cast_gear_item(
    gd: &GameData,
    db: &mut WorldDb,
    pid: PersonId,
    realm_idx: i64,
    g: &DataVal,
) -> Option<(String, String, Option<String>)> {
    let named = g.get("named").and_then(DataVal::as_str);
    let base = g.get("base").and_then(DataVal::as_str);
    if named.is_none() && base.is_none() {
        return None;
    }
    let tier = realm_idx.clamp(0, 4);
    // Default omitted non-named cast gear grade to `1` (`cast_builds.gd:336`, `RC14-5B-34`).
    let authored_grade = g.get("grade").and_then(DataVal::as_i64).unwrap_or(1);
    let element_ov = g
        .get("element")
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let (item_rec, item_base) = if let Some(nk) = named {
        let ni = gd.named_items.get_by_key(nk);
        if let Some(d) = ni {
            if d.npc_allowed == Some(false) {
                return None;
            }
            if !is_named_item_available(gd, db, d, i64::from(super::WORLD_START_YEAR)) {
                return None;
            }
            let iid = ItemId::from_u32(db.alloc_id("items"))?;
            let mut rec = build_named_item_record(
                gd,
                iid,
                d,
                tier,
                Some(pid.to_string()),
                false,
                OrdMap::new(),
            );
            if rec.element.is_none() {
                rec.element = element_ov;
            }
            let nb = rec.base.clone();
            db.upsert_item(iid, rec);
            let role_opt = nb
                .as_deref()
                .and_then(|bk| gd.combat_bases.get_by_key(bk))
                .and_then(|bd| bd.roles.first())
                .cloned();
            return Some((
                iid.to_string(),
                role_opt.unwrap_or_default(),
                Some(d.id.clone()),
            ));
        }
        let iid = ItemId::from_u32(db.alloc_id("items"))?;
        (
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(pid.to_string()),
                kind: Some("artifact".to_owned()),
                name: Some(nk.to_owned()),
                named: Some(nk.to_owned()),
                template_id: Some(nk.to_owned()),
                tier: Some(tier),
                grade: Some(authored_grade),
                element: element_ov,
                qty: Some(1.0),
                ..ItemRecord::default()
            },
            None,
        )
    } else {
        let bk = base.unwrap_or("phi_kiem");
        let base_dv = gd
            .items_artifacts
            .bases
            .iter()
            .find(|b| b.get("id").and_then(DataVal::as_str) == Some(bk));
        let b_name = base_dv
            .and_then(|b| b.get("name"))
            .and_then(DataVal::as_str)
            .map_or_else(|| bk.to_owned(), str::to_owned);
        let grade_dv = gd
            .items_artifacts
            .grades
            .iter()
            .find(|gr| gr.get("rank").and_then(DataVal::as_i64) == Some(authored_grade));
        let tier_dv = gd.items_artifacts.tiers.get(tier as usize);
        let scale = grade_dv
            .and_then(|gr| gr.get("power_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
            * tier_dv
                .and_then(|t| t.get("power_scale"))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
        let atk = base_dv
            .and_then(|b| b.get("attack"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0)
            * scale;
        let def = base_dv
            .and_then(|b| b.get("defense"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0)
            * scale;
        let val = (base_dv
            .and_then(|b| b.get("base_value"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
            * grade_dv
                .and_then(|gr| gr.get("value_mult"))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
            * tier_dv
                .and_then(|t| t.get("value_scale"))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
            + 0.5)
            .floor()
            .max(1.0);
        let iid = ItemId::from_u32(db.alloc_id("items"))?;
        (
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(pid.to_string()),
                kind: Some("artifact".to_owned()),
                name: Some(b_name),
                base: Some(bk.to_owned()),
                tier: Some(tier),
                grade: Some(authored_grade),
                element: element_ov,
                attack: Some(atk),
                defense: Some(def),
                value: Some(val),
                v_q0: Some(val),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
            Some(bk.to_owned()),
        )
    };
    let iid_str = item_rec.id.clone();
    let iid = iid_str.parse::<ItemId>().ok()?;
    let role_opt = item_base
        .as_deref()
        .and_then(|bk| gd.combat_bases.get_by_key(bk))
        .and_then(|bd| bd.roles.first())
        .cloned();
    db.upsert_item(iid, item_rec);
    Some((
        iid_str,
        role_opt.unwrap_or_default(),
        named.map(str::to_owned),
    ))
}

/// Inputs for [`apply_cast_build`].
pub(crate) struct CastBuildCtx<'a> {
    pub(crate) hp: &'a HistoryPersonDef,
    pub(crate) build: &'a CastBuildDef,
    pub(crate) gd: &'a GameData,
    pub(crate) dao_graph: Option<&'a DaoDoGraph>,
    pub(crate) alloc_cfg: Option<&'a AllocatorConfig>,
    pub(crate) build_cache: Option<&'a BuildGenCache>,
    pub(crate) pid: PersonId,
    pub(crate) sect_id: Option<SectId>,
    pub(crate) authored_beast_count: usize,
    pub(crate) seed: u64,
}

fn insert_tech_entry(
    rec: &mut PersonRecord,
    gd: &GameData,
    tech_id: &str,
    raw_layer: i64,
    adapted_copy: bool,
) {
    let tpl_opt = gd.items_cong_phap.templates.get_by_key(tech_id);
    let max_layers = tpl_opt.and_then(|t| t.layers.as_i64()).unwrap_or(12).max(1);
    let lv = raw_layer.clamp(1, max_layers);
    let def = tpl_opt.map(|tpl| Arc::new(build_tech_def_from_template(gd, tpl, adapted_copy)));
    rec.techniques.insert(
        tech_id.to_owned(),
        PersonTechRecord {
            id: Some(tech_id.to_owned()),
            level: Some(lv),
            layer: Some(lv),
            mastery: Some(0.0),
            seal_seasons: Some(0),
            source: Some("authored".to_owned()),
            def,
            adapted_copy: adapted_copy.then_some(true),
        },
    );
}

/// Applies an authored [`CastBuildDef`] onto `rec`, hydrating `thien_phu`, `CongPhap` defs,
/// `DaoDoGraph` shortest paths, leftover allocation, named item stats, natal attunement, and pouch.
pub(crate) fn apply_cast_build(rec: &mut PersonRecord, ctx: CastBuildCtx<'_>, db: &mut WorldDb) {
    let CastBuildCtx {
        hp,
        build,
        gd,
        dao_graph,
        alloc_cfg,
        build_cache,
        pid,
        sect_id,
        authored_beast_count,
        seed,
    } = ctx;
    if let Some(root) = build.fields.get("root") {
        rec.linh_can = Some(data_val_to_json(root));
    }
    if let Some(st) = build
        .fields
        .get("stage")
        .and_then(DataVal::as_i64)
        .or_else(|| (build.stage > 0).then_some(i64::from(build.stage)))
    {
        let clamped = st.clamp(0, 3);
        rec.stage = clamped;
        let lv = stage_first_level(gd, rec.realm_index, clamped);
        rec.level = lv;
        rec.level_peak = rec.level_peak.max(lv);
    }
    // Always roll missing `thien_phu` keys (1,348/1,851 cast builds omit `thien_phu`).
    let mut tp_rng = GodotPcg32::keyed_str(&format!("{seed}:cast_tp:{}", hp.key));
    let mut tp = roll_thien_phu_6(gd, &mut tp_rng);
    if let Some(authored_tp) = build.fields.get("thien_phu") {
        if let Some(v) = authored_tp.get("ngo_tinh").and_then(DataVal::as_f64) {
            tp.ngo_tinh = v;
        }
        if let Some(v) = authored_tp.get("can_cot").and_then(DataVal::as_f64) {
            tp.can_cot = v;
        }
        if let Some(v) = authored_tp.get("than_hon").and_then(DataVal::as_f64) {
            tp.than_hon = v;
        }
        if let Some(v) = authored_tp.get("khi_van").and_then(DataVal::as_f64) {
            tp.khi_van = v;
        }
        if let Some(v) = authored_tp.get("dao_tam").and_then(DataVal::as_f64) {
            tp.dao_tam = v;
        }
        if let Some(v) = authored_tp.get("mi_luc").and_then(DataVal::as_f64) {
            tp.mi_luc = v;
        }
    }
    rec.thien_phu = Some(tp);

    if let Some(perks) = build.fields.get("perks").and_then(DataVal::as_list) {
        for pk in perks {
            if let Some(ps) = pk.as_str().filter(|s| !s.is_empty()) {
                let v = Value::String(ps.to_owned());
                if !rec.perks.contains(&v) {
                    rec.perks.push(v);
                }
            }
        }
    }
    if let Some(bg) = build.fields.get("background") {
        rec.background = Some(data_val_to_json(bg));
    }
    if let Some(sd) = build
        .fields
        .get("scripted_dao")
        .or_else(|| hp.extra.get("scripted_dao"))
    {
        rec.scripted_dao = Some(data_val_to_json(sd));
    }
    let max_realm = gd.realms.len().saturating_sub(1) as i64;
    let min_age = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| p.get("age_min_by_realm"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(rec.realm_index.max(0) as usize))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let is_mature = rec.age > min_age + realm_climb_years(gd, rec.realm_index);
    let is_peak = rec.stage >= 3;
    if (is_peak || is_mature) && rec.realm_index < max_realm {
        if let Some(af) = authored_gate_fate(hp, rec.realm_index) {
            rec.bt_fate = Some(BtFateRecord {
                realm: Some(rec.realm_index),
                ok: Some(af),
                authored: Some(true),
            });
        } else {
            let custom_q = build
                .fields
                .get("bt_fate_chance")
                .or_else(|| hp.extra.get("bt_fate_chance"))
                .and_then(DataVal::as_f64);
            let q_start = gd
                .character_edges
                .sections
                .get("npc")
                .and_then(|n| n.get("fate_start_share"))
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(rec.realm_index.max(0) as usize))
                .and_then(DataVal::as_f64);
            if let Some(q_raw) = custom_q.or(q_start) {
                let mut frng = GodotPcg32::keyed_str(&format!("{seed}:cast_fate:{}", hp.key));
                rec.bt_fate = Some(BtFateRecord {
                    realm: Some(rec.realm_index),
                    ok: Some(f64::from(frng.randf()) < q_raw.clamp(0.0, 1.0)),
                    authored: None,
                });
            }
        }
    }
    if let Some(diag) = build.fields.get("diagram")
        && let Ok(parsed) = serde_json::from_value(data_val_to_json(diag))
    {
        rec.diagram = Some(parsed);
    }

    // Hydrate `main` & `aux` techniques with materialized `PersonTechDefRecord` + `adapted_copy`.
    if let Some(main_t) = build.fields.get("main")
        && let Some(id_s) = main_t
            .get("tech")
            .and_then(DataVal::as_str)
            .or_else(|| main_t.get("id").and_then(DataVal::as_str))
            .or_else(|| main_t.as_str())
    {
        let lv = main_t.get("layer").and_then(DataVal::as_i64).unwrap_or(1);
        let adapted = main_t
            .get("adapted_copy")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        rec.main_tech = Some(id_s.to_owned());
        insert_tech_entry(rec, gd, id_s, lv, adapted);
    }
    if let Some(aux_list) = build.fields.get("aux").and_then(DataVal::as_list) {
        for aux_t in aux_list {
            if let Some(id_s) = aux_t
                .get("tech")
                .and_then(DataVal::as_str)
                .or_else(|| aux_t.get("id").and_then(DataVal::as_str))
                .or_else(|| aux_t.as_str())
            {
                let lv = aux_t.get("layer").and_then(DataVal::as_i64).unwrap_or(1);
                let adapted = aux_t
                    .get("adapted_copy")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false);
                if !rec.aux_tech.iter().any(|x| x == id_s) {
                    rec.aux_tech.push(id_s.to_owned());
                }
                if !rec.techniques.contains_key(id_s) {
                    insert_tech_entry(rec, gd, id_s, lv, adapted);
                }
            }
        }
    }

    // Hydrate Dao Ways & archetype BEFORE `DaoDo` tree so `map_pts` split sees `ways_unlocked`.
    let root_state = root_state_of(rec.linh_can.as_ref());
    if let Some(cd) = build.fields.get("canonical_dao").and_then(DataVal::as_str) {
        rec.canonical_dao = Some(cd.to_owned());
    }
    if let Some(df) = build.fields.get("dao_facet").and_then(DataVal::as_str) {
        rec.dao_facet = Some(df.to_owned());
    }
    if let Some(wu) = build
        .fields
        .get("ways_unlocked")
        .or_else(|| hp.extra.get("ways_unlocked"))
    {
        let mut resolved = Vec::new();
        if let Some(list) = wu.as_list() {
            for v in list {
                if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty())
                    && (gd.dao_ways.is_empty() || gd.dao_ways.get_by_key(s).is_some())
                    && !resolved.iter().any(|x| x == s)
                {
                    resolved.push(s.to_owned());
                }
            }
        }
        if !resolved.is_empty()
            && let Some(cd) = rec.canonical_dao.as_deref().filter(|s| !s.is_empty())
            && (gd.dao_ways.is_empty() || gd.dao_ways.get_by_key(cd).is_some())
        {
            resolved.retain(|w| w != cd);
            resolved.insert(0, cd.to_owned());
        }
        if !resolved.is_empty() {
            rec.ways_unlocked = Some(json!(resolved));
        }
    } else if rec.realm_index >= 2
        && rec.scripted_dao.is_none()
        && build
            .fields
            .get("roll_dao_way")
            .and_then(DataVal::as_bool)
            .unwrap_or(true)
        && !gd.dao_ways.is_empty()
    {
        let dom = strongest_element(&root_state);
        let pool: Vec<&str> = gd
            .dao_ways
            .iter()
            .filter_map(|(_, k, w)| way_matches_element(&w.req, dom).then_some(k))
            .collect();
        if !pool.is_empty() {
            let mut wrng = GodotPcg32::keyed_str(&format!("{seed}:cast_way:{}", hp.key));
            let pick = pool[wrng.rand_bounded(pool.len() as u32) as usize];
            rec.ways_unlocked = Some(json!([pick]));
        }
    }
    if !build.archetype.is_empty() {
        rec.archetype = Some(build.archetype.clone());
    }

    // Hydrate skills, calling skill floor, and gear `ItemRecord`s BEFORE leftover Dao Do
    // allocation so `AllocProfile` sees full authored skills, weapon/shield/ward/art tags (`RC14-5B-07`).
    if let Some(skills_map) = build.fields.get("skills").and_then(DataVal::as_map) {
        let sk = rec.skills.get_or_insert_with(OrdMap::new);
        for (k, v) in skills_map.iter() {
            if let Some(lv) = v.as_i64() {
                sk.insert(k.clone(), SkillEntryRecord { level: lv, xp: 0.0 });
            }
        }
    }
    let nb_cfg = gd.world_generation.sections.get("npc_builds");
    if let Some(calling) = rec.npc_traits.as_ref().and_then(|nt| nt.calling.as_deref())
        && let Some(call_sk) = nb_cfg
            .and_then(|c| c.get("calling_skills")?.get(calling)?.as_str())
            .filter(|s| !s.is_empty())
    {
        let lv_min = nb_cfg
            .and_then(|c| c.get("skill_level_min")?.as_i64())
            .unwrap_or(1);
        let lv_max = nb_cfg
            .and_then(|c| c.get("skill_level_max")?.as_i64())
            .unwrap_or(9)
            .max(lv_min);
        let floor_lv = (nb_cfg
            .and_then(|c| c.get("skill_level_base")?.as_i64())
            .unwrap_or(1)
            + rec.realm_index)
            .clamp(lv_min, lv_max);
        let sk = rec.skills.get_or_insert_with(OrdMap::new);
        if sk.get(call_sk).map_or(0, |e| e.level) < floor_lv {
            sk.insert(
                call_sk.to_owned(),
                SkillEntryRecord {
                    level: floor_lv,
                    xp: 0.0,
                },
            );
        }
    }
    let mut gear_item_ids: Vec<String> = Vec::new();
    if let Some(gear_list) = build.fields.get("gear").and_then(DataVal::as_list) {
        for g in gear_list {
            if let Some((iid_str, _role, _named)) =
                make_cast_gear_item(gd, db, pid, rec.realm_index, g)
            {
                gear_item_ids.push(iid_str);
            }
        }
    }

    // `npc_point_split` (`dao_way.gd:3292`, `RC505-P1-18`).
    let total_pts = points_total(gd, rec.level).max(0);
    let map_pts = npc_point_split_map_points(gd, rec, total_pts);
    let multi_comp = authored_beast_count > 1;

    // Hydrate `DaoDo` tree: cap targets & sect `lineage.tree_route` at `map_pts`, then allocate leftovers.
    let mut start_hint: Option<String> = None;
    let mut remaining_pts = map_pts.max(0);
    if let Some(tree_val) = build.fields.get("tree") {
        if let Some(list) = tree_val.as_list() {
            // Deduplicate `chosen` and count ONLY non-start nodes for `spent` (`RC14-5B-37`).
            let mut held_caps: Vec<u32> = Vec::new();
            let mut chosen: Vec<u32> = Vec::new();
            let mut non_start_spent: i64 = 0;
            let variant_meta = VariantMeta::from_game_data(gd);
            let realm_u32 = rec.realm_index.max(0) as u32;
            for nid in list
                .iter()
                .filter_map(|v| v.as_i64().and_then(|n| u32::try_from(n).ok()))
            {
                if chosen.contains(&nid) {
                    continue;
                }
                let is_start = dao_graph.is_some_and(|g| g.start_of.contains_key(&nid));
                if !is_start && non_start_spent >= map_pts.max(0) {
                    continue;
                }
                if let Some(graph) = dao_graph {
                    let guard = NpcNodeGuard {
                        gd,
                        graph,
                        root: &root_state,
                        variant_meta: &variant_meta,
                        realm_u32,
                        multi_comp,
                    };
                    if node_blocked_for_npc(&guard, &held_caps, nid) {
                        continue;
                    }
                    if let Some(c) = graph.node(nid).and_then(|nd| nd.cap).filter(|&c| c > 0)
                        && !held_caps.contains(&c)
                    {
                        held_caps.push(c);
                    }
                }
                chosen.push(nid);
                if !is_start {
                    non_start_spent += 1;
                }
            }
            rec.tree_nodes = chosen;
            if let Some(graph) = dao_graph {
                let opened = rec.tree_nodes.clone();
                apply_opened_node_grants(rec, graph, gd.dao_do_tree.road_purity, &opened);
            }
            remaining_pts = (map_pts - non_start_spent).max(0);
        } else {
            let start_key = tree_val
                .get("start")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| strongest_element(&root_state));
            start_hint = Some(start_key.to_owned());
            rec.extras
                .insert("dao_start".to_owned(), Value::String(start_key.to_owned()));
            if let Some(&start_nid) = gd
                .dao_do_map
                .starts
                .get(&start_key.to_owned())
                .or_else(|| gd.dao_do_map.starts.values().next())
            {
                rec.tree_nodes = vec![start_nid];
            }
            let targets: Vec<u32> = tree_val
                .get("targets")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(|v| v.as_i64().and_then(|n| u32::try_from(n).ok()))
                        .collect()
                })
                .unwrap_or_default();
            if let Some(graph) = dao_graph {
                open_targets_along_graph(
                    rec,
                    graph,
                    gd,
                    &root_state,
                    &targets,
                    multi_comp,
                    &mut remaining_pts,
                );
                if remaining_pts > 0
                    && let Some(sid) = sect_id
                    && let Some(route) = db
                        .sects
                        .get(sid)
                        .and_then(|s| s.extras.get("lineage"))
                        .and_then(|l| l.get("tree_route"))
                        .and_then(Value::as_array)
                {
                    let route_ids: Vec<u32> = route
                        .iter()
                        .filter_map(|v| v.as_u64().and_then(|n| u32::try_from(n).ok()))
                        .collect();
                    if !route_ids.is_empty() {
                        let updated_root = root_state_of(rec.linh_can.as_ref());
                        open_targets_along_graph(
                            rec,
                            graph,
                            gd,
                            &updated_root,
                            &route_ids,
                            multi_comp,
                            &mut remaining_pts,
                        );
                    }
                }
            } else {
                for tid in targets {
                    if remaining_pts <= 0 {
                        break;
                    }
                    if !rec.tree_nodes.contains(&tid) {
                        rec.tree_nodes.push(tid);
                        remaining_pts -= 1;
                    }
                }
            }
        }
    }
    rec.tree_points = Some(remaining_pts.max(0));
    if hp.alive
        && remaining_pts > 0
        && let (Some(graph), Some(cfg)) = (dao_graph, alloc_cfg)
    {
        let seed_key = format!("{seed}:cast_alloc:{}", hp.key);
        allocate_cast_leftover_tree(
            rec,
            db,
            &CastLeftoverAllocCtx {
                gd,
                graph,
                alloc_cfg: cfg,
                build_cache,
                pid,
                gear_item_ids: &gear_item_ids,
                authored_beast_count,
                start_hint: start_hint.as_deref(),
                seed_key: &seed_key,
            },
        );
    }

    // Assign slots over pre-created `gear_item_ids` using final `extra_slot_cap` (seeing Cap #2/#3/#17).
    let qr_cap = nb_cfg
        .and_then(|c| c.get("artifacts_base")?.as_i64())
        .unwrap_or(1)
        .min(
            nb_cfg
                .and_then(|c| c.get("artifacts_max")?.as_i64())
                .unwrap_or(3),
        ) as usize;
    let eq_cfg = EquipConfig::from_game_data(gd);
    let extra_cap = extra_slot_cap(gd, rec, &eq_cfg) as usize;
    if !gear_item_ids.is_empty() {
        let mut eq_arr: Vec<Value> = rec
            .equipped
            .as_ref()
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let eq_slots = rec.equip_slots.get_or_insert_with(OrdMap::new);
        let mut used_base: OrdMap<String, usize> = OrdMap::new();
        let mut extra_used = 0usize;
        for slot in eq_slots.values() {
            if slot == EXTRA_SLOT {
                extra_used += 1;
            } else {
                let next = used_base.get(slot).copied().unwrap_or(0) + 1;
                used_base.insert(slot.clone(), next);
            }
        }
        for iid_str in gear_item_ids {
            if rec.realm_index == 0 && eq_arr.len() >= qr_cap {
                continue;
            }
            let base_slot_opt = iid_str
                .parse::<ItemId>()
                .ok()
                .and_then(|iid| db.items.get(iid))
                .and_then(|it| {
                    eq_cfg.base_slots.iter().find_map(|(s, cap)| {
                        (used_base.get(s).copied().unwrap_or(0) < *cap as usize
                            && can_equip_in_slot(it, s, &eq_cfg))
                        .then(|| {
                            used_base.insert(s.clone(), used_base.get(s).copied().unwrap_or(0) + 1);
                            s.as_str()
                        })
                    })
                });
            let slot_opt = base_slot_opt.or_else(|| {
                if extra_used < extra_cap {
                    extra_used += 1;
                    Some(EXTRA_SLOT)
                } else {
                    None
                }
            });
            if let Some(slot_name) = slot_opt {
                eq_arr.push(Value::String(iid_str.clone()));
                eq_slots.insert(iid_str, slot_name.to_owned());
            }
        }
        if !eq_arr.is_empty() {
            rec.equipped = Some(Value::Array(eq_arr));
        }
    }
    if let Some(held_list) = build.fields.get("held_gear").and_then(DataVal::as_list) {
        for hg in held_list {
            let _ = make_cast_gear_item(gd, db, pid, rec.realm_index, hg);
        }
    }
    if hp.alive {
        let spy = gd
            .cultivation_realms_meta
            .sections
            .get("cultivation")
            .and_then(|c| c.get("seasons_per_year"))
            .and_then(DataVal::as_i64)
            .unwrap_or(4)
            .max(1);
        let now_season = i64::from(WORLD_START_YEAR) * spy;
        attune_npc_natal(rec, gd, db, &eq_cfg, now_season);
        populate_npc_talisman_pouch(rec, gd, db, seed);
    }
}
