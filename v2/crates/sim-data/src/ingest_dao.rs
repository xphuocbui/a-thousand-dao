//! Ingestion helpers for Dao Do v5 map, Dao Ways, rule constants, Cluster Masteries, and Side-Trees.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{
    DaoConstantsDef, DaoDoEdge, DaoDoMapDef, DaoDoMasteriesDef, DaoDoNodeDef, DaoDoSideTreesDef,
    DaoDoTreeDef, DaoFacetDef, DaoWayDef, MasteryClassificationDef, MasteryGroupDef,
    MasteryOptionDef, ScopedModDef, SideTreeNodeDef, SideTreeTemplateDef, StartTargetsDef,
};
use crate::ingest_dao_pack::{parse_dao_edges_pack, parse_dao_mods_pack, parse_dao_nodes_pack};
use crate::ingest_util::{ordered_object_entries, req_f32};
use crate::loader::OrderedKeyTree;
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_f64, opt_str, opt_str_vec, opt_u32, req_array, req_object, req_str, req_u32,
};

fn opt_req_str_ref<'a>(value: &'a Value, field: &str, ctx: &str) -> SimResult<&'a str> {
    match value.get(field) {
        None => Ok(""),
        Some(Value::String(s)) => Ok(s.as_str()),
        Some(_) => Err(SimError::Invariant {
            reason: format!("'{ctx}' field '{field}' must be a string when present"),
        }),
    }
}

/// Parses a JSON array of `{stat, value, w?, scope?}` entries into [`ScopedModDef`].
pub(crate) fn parse_scoped_mods(value: Option<&Value>) -> Vec<ScopedModDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    let mut out = Vec::with_capacity(arr.len());
    for entry in arr {
        let stat = entry
            .get("stat")
            .or_else(|| entry.get("key"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if stat.is_empty() {
            continue;
        }
        let value = opt_f64(entry, "value");
        let w = entry.get("w").and_then(Value::as_f64);
        let scope = opt_str_vec(entry, "scope");
        out.push(ScopedModDef {
            stat,
            value,
            w,
            scope,
        });
    }
    out
}

/// Parses `dao_do_map.json` (`8,066` nodes / `8,933` edges) including node mods, grants, cluster, cap, effect, and closes.
pub fn parse_dao_do_map(value: &Value) -> SimResult<DaoDoMapDef> {
    let nodes_arr = req_array(value, "nodes", "dao_do_map")?;
    let edges_arr = req_array(value, "edges", "dao_do_map")?;
    let mut nodes = Vec::with_capacity(nodes_arr.len());
    let mut seen_ids: OrdMap<u32, ()> = OrdMap::new();
    for (node_idx, n) in nodes_arr.iter().enumerate() {
        if !n.is_object() {
            return Err(SimError::Invariant {
                reason: format!("dao_do_map.nodes[{node_idx}] must be a JSON object"),
            });
        }
        let id = req_u32(n, "id", "dao_do_map.nodes")?;
        if seen_ids.contains_key(&id) {
            return Err(SimError::Invariant {
                reason: format!("duplicate node id {id} in 'dao_do_map.nodes'"),
            });
        }
        seen_ids.insert(id, ());
        let x = req_f32(n, "x", &format!("dao_do_map.nodes[{id}]"))?;
        let y = req_f32(n, "y", &format!("dao_do_map.nodes[{id}]"))?;
        let cluster = n
            .get("cluster")
            .and_then(Value::as_u64)
            .and_then(|v| u32::try_from(v).ok());
        let mut grants = OrdMap::new();
        if let Some(obj) = n.get("grants").and_then(Value::as_object) {
            for (gk, gv) in obj {
                if let Some(val) = gv.as_f64() {
                    grants.insert(gk.clone(), val);
                }
            }
        }
        let mods = parse_scoped_mods(n.get("mods"));
        let cap = n
            .get("cap")
            .and_then(Value::as_u64)
            .and_then(|v| u32::try_from(v).ok());
        let effect = n
            .get("effect")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let closes = n
            .get("closes")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        nodes.push(DaoDoNodeDef {
            id,
            x,
            y,
            kind: opt_str(n, "kind"),
            name: opt_str(n, "name"),
            area: opt_str(n, "area"),
            gate: opt_str(n, "gate"),
            cluster,
            grants,
            mods,
            cap,
            effect,
            closes,
        });
    }
    let parse_edge_id = |v: &Value, ctx: &str| -> SimResult<u32> {
        if let Some(u) = v.as_u64() {
            return u32::try_from(u).map_err(|_| SimError::Invariant {
                reason: format!("{ctx} overflows u32: {u}"),
            });
        }
        if let Some(f) = v.as_f64()
            && f.is_finite()
            && f.fract() == 0.0
            && f >= 0.0
            && f <= f64::from(u32::MAX)
        {
            return Ok(f as u32);
        }
        Err(SimError::Invariant {
            reason: format!("{ctx} must be a non-negative integer u32"),
        })
    };
    let mut edges = Vec::with_capacity(edges_arr.len());
    for (edge_idx, e) in edges_arr.iter().enumerate() {
        let pair = e.as_array().ok_or_else(|| SimError::Invariant {
            reason: format!("dao_do_map.edges[{edge_idx}] must be a [from, to] array"),
        })?;
        if pair.len() != 2 {
            return Err(SimError::Invariant {
                reason: format!("dao_do_map.edges[{edge_idx}] must contain exactly 2 node IDs"),
            });
        }
        let from = parse_edge_id(&pair[0], &format!("dao_do_map.edges[{edge_idx}][0]"))?;
        let to = parse_edge_id(&pair[1], &format!("dao_do_map.edges[{edge_idx}][1]"))?;
        if !seen_ids.contains_key(&from) || !seen_ids.contains_key(&to) {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao_do_map.edges[{edge_idx}] references unknown node ({from} -> {to})"
                ),
            });
        }
        edges.push(DaoDoEdge { from, to });
    }
    let starts_obj = req_object(value, "starts", "dao_do_map")?;
    let mut starts = OrdMap::new();
    for (k, v) in starts_obj {
        let idx = parse_edge_id(v, &format!("dao_do_map.starts['{k}']"))?;
        if !seen_ids.contains_key(&idx) {
            return Err(SimError::Invariant {
                reason: format!("dao_do_map.starts['{k}'] references unknown node id {idx}"),
            });
        }
        starts.insert(k.clone(), idx);
    }
    Ok(DaoDoMapDef {
        map: opt_str(value, "map"),
        layout: opt_str(value, "layout"),
        baseline: opt_str(value, "baseline"),
        map_sha256: opt_str(value, "map_sha256"),
        layout_sha256: opt_str(value, "layout_sha256"),
        content_sha256: opt_str(value, "content_sha256"),
        starts,
        nodes,
        edges,
    })
}

/// Parses `dao.json` (`301` Ways / `44,599` nodes / `60,251` edges), decoding `mods_pack` and retaining `constants`, `theme_stats`, and `facets`.
pub fn ingest_dao(data: &mut GameData, value: &Value) -> SimResult<()> {
    data.dao_constants = parse_dao_constants(value.get("constants"), opt_str(value, "baseline"));
    if let Some(prep) = value.get("prep_choices").and_then(Value::as_array) {
        data.dao_prep_choices = prep
            .iter()
            .map(crate::data_val::DataVal::from_json)
            .collect();
    }
    let ways = req_array(value, "ways", "dao")?;
    if ways.is_empty() {
        return Err(SimError::Invariant {
            reason: "'dao.ways' must not be empty".to_owned(),
        });
    }
    data.dao_ways = Interner::with_capacity(ways.len());
    for w in ways {
        let id = req_str(w, "id", "dao.ways")?;
        if id.trim().is_empty() {
            return Err(SimError::Invariant {
                reason: "'dao.ways' entry has empty id".to_owned(),
            });
        }
        let way_ctx = format!("dao.ways['{id}']");
        let edges = parse_dao_edges_pack(opt_req_str_ref(w, "edges_pack", &way_ctx)?, &id)?;
        let mods = parse_dao_mods_pack(opt_req_str_ref(w, "mods_pack", &way_ctx)?, &id)?;
        let mod_row_count = u16::try_from(mods.len()).unwrap_or(u16::MAX);
        let facets = parse_dao_facets(w.get("facets"));
        let road_name = opt_str(w, "road_name");
        let nodes = parse_dao_nodes_pack(
            opt_req_str_ref(w, "nodes_pack", &way_ctx)?,
            &road_name,
            &facets,
            &id,
        )?;
        let start_id = req_u32(w, "start_id", &format!("dao.ways['{id}']"))?;
        if (!nodes.is_empty() && (start_id as usize) >= nodes.len())
            || (nodes.is_empty() && start_id > 0)
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao way '{id}' start_id {start_id} out of range for {} nodes",
                    nodes.len()
                ),
            });
        }
        for edge in &edges {
            if (edge.from as usize) >= nodes.len() || (edge.to as usize) >= nodes.len() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{id}' edge ({} -> {}) out of range for {} nodes",
                        edge.from,
                        edge.to,
                        nodes.len()
                    ),
                });
            }
        }
        for node in &nodes {
            if let Some(mr) = node.mod_row
                && usize::from(mr) >= mods.len()
            {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{id}' node {} mod_row {mr} out of range for {} mod rows",
                        node.local_id,
                        mods.len()
                    ),
                });
            }
            if let Some(fi) = node.facet
                && usize::from(fi) >= facets.len()
            {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{id}' node {} facet {fi} out of range for {} facets",
                        node.local_id,
                        facets.len()
                    ),
                });
            }
        }
        let node_count = if w.get("node_count").is_some() {
            let nc = req_u32(w, "node_count", &format!("dao.ways['{id}']"))?;
            if nc as usize != nodes.len() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{id}' node_count {nc} != parsed nodes.len() {}",
                        nodes.len()
                    ),
                });
            }
            nc
        } else {
            u32::try_from(nodes.len()).map_err(|_| SimError::Invariant {
                reason: format!("dao way '{id}' nodes.len() overflows u32"),
            })?
        };
        let edge_count = if w.get("edge_count").is_some() {
            let ec = req_u32(w, "edge_count", &format!("dao.ways['{id}']"))?;
            if ec as usize != edges.len() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dao way '{id}' edge_count {ec} != parsed edges.len() {}",
                        edges.len()
                    ),
                });
            }
            ec
        } else {
            u32::try_from(edges.len()).map_err(|_| SimError::Invariant {
                reason: format!("dao way '{id}' edges.len() overflows u32"),
            })?
        };
        data.dao_ways.try_intern_unique(
            id.clone(),
            DaoWayDef {
                id,
                name: opt_str(w, "name"),
                title: opt_str(w, "title"),
                gloss: opt_str(w, "gloss"),
                summary: opt_str(w, "summary"),
                road_name,
                dao_quote: opt_str(w, "dao_quote"),
                req: w.get("req").map_or(
                    crate::data_val::DataVal::Null,
                    crate::data_val::DataVal::from_json,
                ),
                silhouette: opt_str(w, "silhouette"),
                theme_stats: opt_str_vec(w, "theme_stats"),
                facets,
                category: opt_str(w, "category"),
                accent: opt_str(w, "accent"),
                start_id,
                node_count,
                edge_count,
                nodes,
                edges,
                mods,
                mod_row_count,
            },
            "dao.ways",
        )?;
    }
    Ok(())
}

fn parse_dao_constants(value: Option<&Value>, baseline: String) -> DaoConstantsDef {
    let Some(val) = value else {
        return DaoConstantsDef {
            baseline,
            ..DaoConstantsDef::default()
        };
    };
    let Some(obj) = val.as_object() else {
        return DaoConstantsDef {
            baseline,
            ..DaoConstantsDef::default()
        };
    };
    let mut raw = OrdMap::new();
    for (k, v) in obj {
        if let Some(num) = v.as_f64() {
            raw.insert(k.clone(), num);
        }
    }
    DaoConstantsDef {
        baseline,
        dao_node_cost: opt_u32(val, "dao_node_cost"),
        dao_premium: opt_f64(val, "dao_premium"),
        dao_node_count: opt_u32(val, "dao_node_count"),
        dao_node_min: opt_u32(val, "dao_node_min"),
        dao_node_max: opt_u32(val, "dao_node_max"),
        dao_keystone_min: opt_u32(val, "dao_keystone_min"),
        dao_keystone_max: opt_u32(val, "dao_keystone_max"),
        dao_capstone_depth: opt_u32(val, "dao_capstone_depth"),
        dao_node_tol: opt_f64(val, "dao_node_tol"),
        dao_rate_cap_pct: opt_f64(val, "dao_rate_cap_pct"),
        dao_req_purity_min: opt_u32(val, "dao_req_purity_min"),
        dao_shared_minor_max: opt_u32(val, "dao_shared_minor_max"),
        dao_art_share_max: opt_f64(val, "dao_art_share_max"),
        dao_two_art_max: opt_u32(val, "dao_two_art_max"),
        dao_glimpses_per_realm: opt_u32(val, "dao_glimpses_per_realm"),
        dao_glimpse_realm_min: opt_u32(val, "dao_glimpse_realm_min"),
        dao_offer_size: opt_u32(val, "dao_offer_size"),
        dao_open_min: opt_u32(val, "dao_open_min"),
        npc_dao_chance: opt_f64(val, "npc_dao_chance"),
        npc_dao_share: opt_f64(val, "npc_dao_share"),
        raw,
    }
}

fn parse_dao_facets(value: Option<&Value>) -> Vec<DaoFacetDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|f| DaoFacetDef {
            id: opt_str(f, "id"),
            name: opt_str(f, "name"),
            gloss: opt_str(f, "gloss"),
            angle_deg: opt_f64(f, "angle_deg") as f32,
            small_name: opt_str(f, "small_name"),
        })
        .collect()
}

/// Parses `dao_do_tree.json` rule constants.
#[must_use]
pub fn parse_dao_do_tree(value: &Value) -> DaoDoTreeDef {
    let st = value.get("start_targets");
    let start_targets = StartTargetsDef {
        first_notable_max: st.map_or(0, |s| opt_u32(s, "first_notable_max")),
        keystone_min: st.map_or(0, |s| opt_u32(s, "keystone_min")),
        keystone_max: st.map_or(0, |s| opt_u32(s, "keystone_max")),
        farthest_max: st.map_or(0, |s| opt_u32(s, "farthest_max")),
    };
    DaoDoTreeDef {
        name: opt_str(value, "name"),
        road_purity: opt_f64(value, "road_purity"),
        purity_price: opt_f64(value, "purity_price"),
        tree_breakthrough_k: opt_u32(value, "tree_breakthrough_k"),
        cap_realm_min: opt_u32(value, "cap_realm_min"),
        chaos_gate_purity: opt_u32(value, "chaos_gate_purity"),
        w_target: opt_f64(value, "w_target"),
        start_targets,
        sword_bases: opt_str_vec(value, "sword_bases"),
    }
}

/// Parses `dao_do_masteries.json` (`19` groups, classification rules, player/NPC budgets).
#[must_use]
pub fn parse_dao_do_masteries(value: &Value, order: Option<&OrderedKeyTree>) -> DaoDoMasteriesDef {
    let read_str_map = |parent: Option<&Value>, key: &str| -> OrdMap<String, String> {
        let mut out = OrdMap::new();
        if let Some(obj) = parent.and_then(|p| p.get(key)).and_then(Value::as_object) {
            for (k, v) in obj {
                if let Some(s) = v.as_str() {
                    out.insert(k.clone(), s.to_owned());
                }
            }
        }
        out
    };
    let cls_val = value.get("classification");
    let classification = MasteryClassificationDef {
        stat_groups: read_str_map(cls_val, "stat_groups"),
        attack_scope_groups: read_str_map(cls_val, "attack_scope_groups"),
        area_fallback_groups: read_str_map(cls_val, "area_fallback_groups"),
    };
    let mut groups = OrdMap::new();
    if let Some(groups_val) = value.get("groups") {
        let groups_ord = order.and_then(|o| o.get("groups"));
        for (gid, gval, _) in ordered_object_entries(groups_val, groups_ord) {
            let options = gval
                .get("options")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .map(|o| MasteryOptionDef {
                            id: opt_str(o, "id"),
                            name: opt_str(o, "name"),
                            desc: opt_str(o, "desc"),
                            cluster_amp_pct: opt_f64(o, "cluster_amp_pct"),
                            mods: parse_scoped_mods(o.get("mods")),
                            effect: opt_str(o, "effect"),
                        })
                        .collect()
                })
                .unwrap_or_default();
            groups.insert(
                gid.to_owned(),
                MasteryGroupDef {
                    id: gid.to_owned(),
                    name: opt_str(gval, "name"),
                    accent: opt_str(gval, "accent"),
                    options,
                },
            );
        }
    }
    DaoDoMasteriesDef {
        budget_by_realm: opt_u32_vec(value, "budget_by_realm"),
        allow_reallocate: value
            .get("allow_reallocate")
            .and_then(Value::as_bool)
            .unwrap_or(false),
        reallocate_cost_lt_by_realm: opt_i64_vec(value, "reallocate_cost_lt_by_realm"),
        npc_use: value
            .get("npc_use")
            .and_then(Value::as_bool)
            .unwrap_or(false),
        npc_budget_by_realm: opt_u32_vec(value, "npc_budget_by_realm"),
        classification,
        groups,
    }
}

/// Parses `dao_do_side_trees.json` bindings, respec curve parameters, and templates.
#[must_use]
pub fn parse_dao_do_side_trees(value: &Value) -> DaoDoSideTreesDef {
    let str_map = |key: &str| -> OrdMap<String, String> {
        let mut out = OrdMap::new();
        if let Some(obj) = value.get(key).and_then(Value::as_object) {
            for (k, v) in obj {
                if let Some(s) = v.as_str() {
                    out.insert(k.clone(), s.to_owned());
                }
            }
        }
        out
    };
    let fma = value.get("free_mastery_allowance");
    let mut free_by_layer = OrdMap::new();
    if let Some(obj) = fma
        .and_then(|f| f.get("by_tech_layer"))
        .and_then(Value::as_object)
    {
        for (k, v) in obj {
            if let (Ok(layer), Some(allow)) = (
                k.parse::<u32>(),
                v.as_u64().and_then(|n| u32::try_from(n).ok()),
            ) {
                free_by_layer.insert(layer, allow);
            }
        }
    }
    let free_max = fma.map_or(0, |f| opt_u32(f, "max_per_tree"));
    let mut templates = OrdMap::new();
    if let Some(obj) = value.get("templates").and_then(Value::as_object) {
        for (tid, tval) in obj {
            let nodes = tval
                .get("nodes")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .map(|n| SideTreeNodeDef {
                            id: opt_str(n, "id"),
                            name: opt_str(n, "name"),
                            kind: opt_str(n, "kind"),
                            x: opt_f64(n, "x") as f32,
                            y: opt_f64(n, "y") as f32,
                            max_rank: opt_u32(n, "max_rank"),
                            parents: opt_str_vec(n, "parents"),
                            mods: parse_scoped_mods(n.get("mods")),
                            desc: opt_str(n, "desc"),
                        })
                        .collect()
                })
                .unwrap_or_default();
            templates.insert(
                tid.clone(),
                SideTreeTemplateDef {
                    id: opt_str(tval, "id"),
                    title: opt_str(tval, "title"),
                    subtitle: opt_str(tval, "subtitle"),
                    kind: opt_str(tval, "kind"),
                    element: opt_str(tval, "element"),
                    nodes,
                },
            );
        }
    }
    DaoDoSideTreesDef {
        tech_bindings: str_map("tech_bindings"),
        item_bindings: str_map("item_bindings"),
        item_family_templates: str_map("item_family_templates"),
        item_base_templates: str_map("item_base_templates"),
        min_item_grade_for_tree: opt_u32(value, "min_item_grade_for_tree"),
        free_mastery_allowance_by_tech_layer: free_by_layer,
        free_mastery_allowance_max_per_tree: free_max,
        respec_cost_lt_by_realm: opt_i64_vec(value, "respec_cost_lt_by_realm"),
        respec_subtree_cap_mult: opt_u32(value, "respec_subtree_cap_mult"),
        respec_subtree_log_scale: opt_f64(value, "respec_subtree_log_scale"),
        respec_subtree_log_div: opt_f64(value, "respec_subtree_log_div"),
        respec_subtree_linear_tail: opt_f64(value, "respec_subtree_linear_tail"),
        respec_subtree_pill_knee: opt_u32(value, "respec_subtree_pill_knee"),
        respec_subtree_pill_log_div: opt_f64(value, "respec_subtree_pill_log_div"),
        way_respec_mult: opt_u32(value, "way_respec_mult"),
        templates,
    }
}

fn opt_u32_vec(value: &Value, field: &str) -> Vec<u32> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|v| v.as_u64().and_then(|n| u32::try_from(n).ok()))
                .collect()
        })
        .unwrap_or_default()
}

fn opt_i64_vec(value: &Value, field: &str) -> Vec<i64> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_i64).collect())
        .unwrap_or_default()
}
