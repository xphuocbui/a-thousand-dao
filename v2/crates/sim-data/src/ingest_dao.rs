//! Ingestion helpers for Dao Do v5 map, Dao Ways, rule constants, Cluster Masteries, and Side-Trees.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::def_id::Interner;
use crate::defs::{
    DaoConstantsDef, DaoDoEdge, DaoDoMapDef, DaoDoMasteriesDef, DaoDoNodeDef, DaoDoSideTreesDef,
    DaoDoTreeDef, DaoFacetDef, DaoNodeDef, DaoWayDef, MasteryClassificationDef, MasteryGroupDef,
    MasteryOptionDef, ScopedModDef, SideTreeNodeDef, SideTreeTemplateDef, StartTargetsDef,
};
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_f64, opt_str, opt_str_ref, opt_str_vec, opt_u32, req_array, req_str,
};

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

/// Parses `dao_do_map.json` (`8,066` nodes / `8,933` edges) including node mods, grants, cluster, cap, effect, closes, pending.
pub fn parse_dao_do_map(value: &Value) -> SimResult<DaoDoMapDef> {
    let nodes_arr = req_array(value, "nodes", "dao_do_map")?;
    let edges_arr = req_array(value, "edges", "dao_do_map")?;
    let mut nodes = Vec::with_capacity(nodes_arr.len());
    for n in nodes_arr {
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
        let pending = match n.get("pending") {
            Some(Value::Bool(b)) => *b,
            Some(Value::Array(arr)) => !arr.is_empty(),
            _ => false,
        };
        nodes.push(DaoDoNodeDef {
            id: opt_u32(n, "id"),
            x: opt_f64(n, "x") as f32,
            y: opt_f64(n, "y") as f32,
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
            pending,
        });
    }
    let mut edges = Vec::with_capacity(edges_arr.len());
    for e in edges_arr {
        if let Some(pair) = e.as_array()
            && pair.len() >= 2
            && let (Some(a), Some(b)) = (pair[0].as_u64(), pair[1].as_u64())
            && let (Ok(from), Ok(to)) = (u32::try_from(a), u32::try_from(b))
        {
            edges.push(DaoDoEdge { from, to });
        }
    }
    let mut starts = OrdMap::new();
    if let Some(obj) = value.get("starts").and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(idx) = v.as_u64().and_then(|n| u32::try_from(n).ok()) {
                starts.insert(k.clone(), idx);
            }
        }
    }
    Ok(DaoDoMapDef {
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
    data.dao_constants = parse_dao_constants(value.get("constants"));
    if let Some(prep) = value.get("prep_choices").and_then(Value::as_array) {
        data.dao_prep_choices = prep
            .iter()
            .map(crate::data_val::DataVal::from_json)
            .collect();
    }
    let ways = req_array(value, "ways", "dao")?;
    data.dao_ways = Interner::with_capacity(ways.len());
    for w in ways {
        let id = req_str(w, "id", "dao.ways")?;
        let nodes = parse_dao_nodes_pack(opt_str_ref(w, "nodes_pack"));
        let edges = parse_dao_edges_pack(opt_str_ref(w, "edges_pack"));
        let mods = parse_dao_mods_pack(opt_str_ref(w, "mods_pack"));
        let mod_row_count = u16::try_from(mods.len()).unwrap_or(u16::MAX);
        let facets = parse_dao_facets(w.get("facets"));
        data.dao_ways.intern(
            id.clone(),
            DaoWayDef {
                id,
                name: opt_str(w, "name"),
                title: opt_str(w, "title"),
                gloss: opt_str(w, "gloss"),
                summary: opt_str(w, "summary"),
                road_name: opt_str(w, "road_name"),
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
                start_id: opt_u32(w, "start_id"),
                node_count: opt_u32(w, "node_count"),
                edge_count: opt_u32(w, "edge_count"),
                nodes,
                edges,
                mods,
                mod_row_count,
            },
        );
    }
    Ok(())
}

fn parse_dao_constants(value: Option<&Value>) -> DaoConstantsDef {
    let Some(obj) = value.and_then(Value::as_object) else {
        return DaoConstantsDef::default();
    };
    let mut raw = OrdMap::new();
    for (k, v) in obj {
        if let Some(num) = v.as_f64() {
            raw.insert(k.clone(), num);
        }
    }
    let val = Value::Object(obj.clone());
    DaoConstantsDef {
        dao_node_cost: opt_u32(&val, "dao_node_cost"),
        dao_premium: opt_f64(&val, "dao_premium"),
        dao_node_count: opt_u32(&val, "dao_node_count"),
        dao_node_min: opt_u32(&val, "dao_node_min"),
        dao_node_max: opt_u32(&val, "dao_node_max"),
        dao_keystone_min: opt_u32(&val, "dao_keystone_min"),
        dao_keystone_max: opt_u32(&val, "dao_keystone_max"),
        dao_capstone_depth: opt_u32(&val, "dao_capstone_depth"),
        dao_node_tol: opt_f64(&val, "dao_node_tol"),
        dao_rate_cap_pct: opt_f64(&val, "dao_rate_cap_pct"),
        dao_req_purity_min: opt_u32(&val, "dao_req_purity_min"),
        dao_shared_minor_max: opt_u32(&val, "dao_shared_minor_max"),
        dao_art_share_max: opt_f64(&val, "dao_art_share_max"),
        dao_two_art_max: opt_u32(&val, "dao_two_art_max"),
        dao_glimpses_per_realm: opt_u32(&val, "dao_glimpses_per_realm"),
        dao_glimpse_realm_min: opt_u32(&val, "dao_glimpse_realm_min"),
        dao_offer_size: opt_u32(&val, "dao_offer_size"),
        dao_open_min: opt_u32(&val, "dao_open_min"),
        npc_dao_chance: opt_f64(&val, "npc_dao_chance"),
        npc_dao_share: opt_f64(&val, "npc_dao_share"),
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

fn parse_dao_mods_pack(pack: &str) -> Vec<Vec<ScopedModDef>> {
    if pack.is_empty() {
        return Vec::new();
    }
    pack.lines()
        .map(|line| {
            if line.is_empty() {
                return Vec::new();
            }
            line.split(';')
                .filter_map(|part| {
                    if part.is_empty() {
                        return None;
                    }
                    let mut cols = part.split(':');
                    let stat = cols.next()?.to_owned();
                    let value = cols.next().and_then(|s| s.parse::<f64>().ok())?;
                    let w = cols.next().and_then(|s| s.parse::<f64>().ok());
                    let scope = cols
                        .next()
                        .map(|sc| {
                            sc.split(',')
                                .filter(|s| !s.is_empty())
                                .map(str::to_owned)
                                .collect()
                        })
                        .unwrap_or_default();
                    Some(ScopedModDef {
                        stat,
                        value,
                        w,
                        scope,
                    })
                })
                .collect()
        })
        .collect()
}

fn parse_dao_nodes_pack(pack: &str) -> Vec<DaoNodeDef> {
    if pack.is_empty() {
        return Vec::new();
    }
    let mut nodes = Vec::new();
    for (idx, line) in pack.lines().enumerate() {
        let Ok(local_id) = u32::try_from(idx) else {
            break;
        };
        let cols_all: Vec<&str> = line.split('\t').collect();
        let head = cols_all.first().copied().unwrap_or("");
        let label = cols_all.get(1).copied().unwrap_or("").to_owned();
        let mut cols = head.split(',');
        let x = cols
            .next()
            .and_then(|s| s.parse::<f32>().ok())
            .unwrap_or(0.0);
        let y = cols
            .next()
            .and_then(|s| s.parse::<f32>().ok())
            .unwrap_or(0.0);
        let kind = cols.next().unwrap_or("").to_owned();
        let facet = cols.next().and_then(|s| s.parse::<u8>().ok());
        let mod_row = cols.next().and_then(|s| s.parse::<u16>().ok());
        let opt_nonempty = |idx: usize| -> Option<String> {
            cols_all
                .get(idx)
                .copied()
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        };
        let split_csv = |s: &str| -> Vec<String> {
            s.split(',')
                .filter(|part| !part.is_empty())
                .map(str::to_owned)
                .collect()
        };
        let effect = opt_nonempty(2);
        let effect_tier = opt_nonempty(3).map(|tc| {
            match tc.as_str() {
                "M" => "major",
                "m" => "minor",
                "K" => "keystone",
                "E" => "enabler",
                other => other,
            }
            .to_owned()
        });
        let host_dao = cols_all.get(4).copied().map_or_else(Vec::new, split_csv);
        let closes = opt_nonempty(5);
        let rivals = cols_all.get(6).copied().map_or_else(Vec::new, split_csv);
        let (closes_tags, requires_tags) = match cols_all.get(7).copied().filter(|s| !s.is_empty())
        {
            Some(tag_s) => {
                let mut parts = tag_s.splitn(2, '|');
                let ct = parts.next().map_or_else(Vec::new, split_csv);
                let rt = parts.next().map_or_else(Vec::new, split_csv);
                (ct, rt)
            }
            None => (Vec::new(), Vec::new()),
        };
        let art_id = opt_nonempty(8);
        nodes.push(DaoNodeDef {
            local_id,
            x,
            y,
            kind,
            facet,
            mod_row,
            label,
            effect,
            effect_tier,
            host_dao,
            closes,
            rivals,
            closes_tags,
            requires_tags,
            art_id,
        });
    }
    nodes
}

fn parse_dao_edges_pack(pack: &str) -> Vec<DaoDoEdge> {
    if pack.is_empty() {
        return Vec::new();
    }
    let mut edges = Vec::new();
    for (src_idx, group) in pack.split(';').enumerate() {
        if group.is_empty() {
            continue;
        }
        let Ok(from) = u32::try_from(src_idx) else {
            break;
        };
        for tok in group.split(',') {
            if let Ok(to) = tok.parse::<u32>() {
                edges.push(DaoDoEdge { from, to });
            }
        }
    }
    edges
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
pub fn parse_dao_do_masteries(value: &Value) -> DaoDoMasteriesDef {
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
    if let Some(obj) = value.get("groups").and_then(Value::as_object) {
        for (gid, gval) in obj {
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
                gid.clone(),
                MasteryGroupDef {
                    id: gid.clone(),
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
