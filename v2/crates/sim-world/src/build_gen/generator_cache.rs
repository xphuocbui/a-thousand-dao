//! Cached allocator config, trait effects, mastery index, and zero-alloc `GameData` hashing
//! plus side-tree / Way point-spend parsers for `build_gen/generator.rs`.

use std::sync::{Arc, Mutex};

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, ScopedModDef};
use sim_rules::character::stat_sheet::{ModKind, ModSource};
use sim_rules::character::stat_sheet_meta::StatSheetMeta;
use sim_rules::character::traits::{TraitEffects, effects_from_game_data};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::dao::RootState;
use sim_rules::dao::allocator::AllocatorConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::items::EquipConfig;

use crate::build_gen::alloc_profile::AllocLibMeta;

/// Reusable per-`GameData` build-generator cache eliminating repeated config/meta fingerprinting.
#[derive(Debug, Clone)]
pub struct BuildGenCache {
    pub(crate) bundle: Arc<CachedBuildCfg>,
    pub(crate) mastery_idx: Option<Arc<MasteryIndex>>,
    pub(crate) sheet_meta: Arc<StatSheetMeta>,
}

impl BuildGenCache {
    /// Builds a reusable [`BuildGenCache`] once per attached `(gd, graph)`.
    #[must_use]
    pub fn build(gd: &GameData, graph: &DaoDoGraph) -> Self {
        let (gd_key, bundle) = cached_build_cfg(gd);
        let mastery_idx = cached_mastery_index_for_key(gd_key, gd, graph);
        let sheet_meta = StatSheetMeta::cached(gd);
        Self {
            bundle,
            mastery_idx,
            sheet_meta,
        }
    }
}

#[derive(Debug)]
pub(crate) struct CachedBuildCfg {
    pub(crate) cfg: Arc<AllocatorConfig>,
    pub(crate) trait_fx: Option<Arc<TraitEffects>>,
    pub(crate) cong_phap_cfg: Arc<CongPhapConfig>,
    pub(crate) equip_cfg: Arc<EquipConfig>,
    pub(crate) alloc_meta: Arc<AllocLibMeta>,
}

type CachedCfg = (u64, Arc<CachedBuildCfg>);
static BUILD_GEN_CACHE: Mutex<Option<CachedCfg>> = Mutex::new(None);
static MASTERY_IDX_CACHE: Mutex<Option<(u64, Arc<MasteryIndex>)>> = Mutex::new(None);
static DAO_GRAPH_CACHE: Mutex<Option<(u64, Arc<DaoDoGraph>)>> = Mutex::new(None);

/// Clears cached allocator configs, trait effects, mastery indices, and graphs for test/world isolation.
pub fn clear_build_gen_cache() {
    if let Ok(mut guard) = BUILD_GEN_CACHE.lock() {
        *guard = None;
    }
    if let Ok(mut guard) = MASTERY_IDX_CACHE.lock() {
        *guard = None;
    }
    if let Ok(mut guard) = DAO_GRAPH_CACHE.lock() {
        *guard = None;
    }
}

fn hash_debug<T: std::fmt::Debug>(h: u64, val: &T) -> u64 {
    struct FnvFmtWriter(u64);
    impl std::fmt::Write for FnvFmtWriter {
        fn write_str(&mut self, s: &str) -> std::fmt::Result {
            self.0 = hash_bytes(self.0, s.as_bytes());
            Ok(())
        }
    }
    let mut w = FnvFmtWriter(h);
    let _ = std::fmt::Write::write_fmt(&mut w, format_args!("{val:?}"));
    w.0
}

fn hash_bytes(mut h: u64, bytes: &[u8]) -> u64 {
    let (chunks, rem) = bytes.as_chunks::<8>();
    for chunk in chunks {
        h ^= u64::from_le_bytes(*chunk);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    for &b in rem {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    h
}

fn hash_data_val(mut h: u64, dv: &DataVal) -> u64 {
    match dv {
        DataVal::Null => hash_bytes(h, &[0x10]),
        DataVal::Bool(b) => hash_bytes(h, &[0x11, u8::from(*b)]),
        DataVal::Int(i) => {
            h = hash_bytes(h, &[0x12]);
            hash_bytes(h, &i.to_le_bytes())
        }
        DataVal::Float(f) => {
            h = hash_bytes(h, &[0x13]);
            hash_bytes(h, &f.to_bits().to_le_bytes())
        }
        DataVal::Str(s) => {
            h = hash_bytes(h, &[0x14]);
            h = hash_bytes(h, &(s.len() as u64).to_le_bytes());
            hash_bytes(h, s.as_bytes())
        }
        DataVal::List(items) => {
            h = hash_bytes(h, &[0x15]);
            h = hash_bytes(h, &(items.len() as u64).to_le_bytes());
            for item in items {
                h = hash_data_val(h, item);
            }
            h
        }
        DataVal::Map(map) => {
            h = hash_bytes(h, &[0x16]);
            h = hash_bytes(h, &(map.len() as u64).to_le_bytes());
            for (k, v) in map.iter() {
                h = hash_bytes(h, &(k.len() as u64).to_le_bytes());
                h = hash_bytes(h, k.as_bytes());
                h = hash_data_val(h, v);
            }
            h
        }
    }
}

fn hash_scoped_mod(mut h: u64, m: &ScopedModDef) -> u64 {
    h = hash_bytes(h, m.stat.as_bytes());
    h = hash_bytes(h, &m.value.to_bits().to_le_bytes());
    h = hash_bytes(h, &[u8::from(m.w.is_some())]);
    if let Some(w) = m.w {
        h = hash_bytes(h, &w.to_bits().to_le_bytes());
    }
    h = hash_bytes(h, &(m.scope.len() as u64).to_le_bytes());
    for sc in &m.scope {
        h = hash_bytes(h, sc.as_bytes());
        h = hash_bytes(h, &[0x2f]);
    }
    h
}

fn game_data_cache_key(gd: &GameData) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325_u64;
    h = hash_bytes(h, &(gd.traits.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.dao_do_map.nodes.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.dao_do_map.edges.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.realms.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.combat_rules.power.len() as u64).to_le_bytes());
    if let Some(nb) = gd.world_generation.sections.get("npc_builds") {
        h = hash_data_val(h, nb);
        h = hash_bytes(h, &[1]);
    }
    h = hash_bytes(h, &(gd.dao_do_capabilities.len() as u64).to_le_bytes());
    for (_, k, cap) in gd.dao_do_capabilities.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_bytes(h, &cap.id.to_le_bytes());
        for (nk, nv) in cap.npc_effect.iter() {
            h = hash_bytes(h, nk.as_bytes());
            h = hash_data_val(h, nv);
        }
        for (pk, pv) in cap.params.iter() {
            h = hash_bytes(h, pk.as_bytes());
            h = hash_data_val(h, pv);
        }
        for &inc in &cap.incompatible {
            h = hash_bytes(h, &inc.to_le_bytes());
        }
        for &exc in &cap.mutually_exclusive_with {
            h = hash_bytes(h, &exc.to_le_bytes());
        }
        h = hash_bytes(h, &[2]);
    }
    h = hash_bytes(
        h,
        &(gd.world_generation.archetypes.len() as u64).to_le_bytes(),
    );
    for arch in &gd.world_generation.archetypes {
        if let Some(aid) = arch.get("id").and_then(DataVal::as_str) {
            h = hash_bytes(h, aid.as_bytes());
            h = hash_bytes(h, &[3]);
        }
        if let Some(DataVal::List(tf)) = arch.get("tree_focus") {
            for f in tf {
                if let Some(fs) = f.as_str() {
                    h = hash_bytes(h, fs.as_bytes());
                    h = hash_bytes(h, &[4]);
                }
            }
        }
    }
    for (_, k, tr) in gd.traits.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_bytes(h, &[0]);
        for dv in &tr.boon {
            h = hash_data_val(h, dv);
        }
        for dv in &tr.cost {
            h = hash_data_val(h, dv);
        }
        for dv in &tr.rows {
            h = hash_data_val(h, dv);
        }
        for (rk, rv) in tr.regard.iter() {
            h = hash_bytes(h, rk.as_bytes());
            h = hash_data_val(h, rv);
        }
        for (pk, pv) in tr.pulls.iter() {
            h = hash_bytes(h, pk.as_bytes());
            h = hash_data_val(h, pv);
        }
    }
    if !gd.dao_do_map.map_sha256.is_empty()
        && !gd.dao_do_map.layout_sha256.is_empty()
        && !gd.dao_do_map.content_sha256.is_empty()
    {
        h = hash_bytes(h, gd.dao_do_map.map_sha256.as_bytes());
        h = hash_bytes(h, gd.dao_do_map.layout_sha256.as_bytes());
        h = hash_bytes(h, gd.dao_do_map.content_sha256.as_bytes());
        h = hash_bytes(h, &(gd.dao_do_map.starts.len() as u64).to_le_bytes());
    } else {
        for nd in &gd.dao_do_map.nodes {
            h = hash_bytes(h, &nd.id.to_le_bytes());
            h = hash_bytes(h, nd.kind.as_bytes());
            h = hash_bytes(h, &nd.cluster.unwrap_or(u32::MAX).to_le_bytes());
            for (gk, gv) in nd.grants.iter() {
                h = hash_bytes(h, gk.as_bytes());
                h = hash_bytes(h, &gv.to_bits().to_le_bytes());
            }
            for m in &nd.mods {
                h = hash_scoped_mod(h, m);
            }
            h = hash_bytes(h, &nd.cap.unwrap_or(u32::MAX).to_le_bytes());
            if let Some(eff) = nd.effect.as_deref() {
                h = hash_bytes(h, eff.as_bytes());
            }
            if let Some(cl) = nd.closes.as_deref() {
                h = hash_bytes(h, cl.as_bytes());
            }
        }
        for e in &gd.dao_do_map.edges {
            h = hash_bytes(h, &e.from.to_le_bytes());
            h = hash_bytes(h, &e.to.to_le_bytes());
        }
    }
    h = hash_bytes(h, &(gd.items_cong_phap.config.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.items_cong_phap.tiers.len() as u64).to_le_bytes());
    for (k, v) in gd.items_cong_phap.config.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_data_val(h, v);
    }
    h = hash_bytes(h, &(gd.items_artifacts.equip.len() as u64).to_le_bytes());
    h = hash_bytes(h, &(gd.items_artifacts.bases.len() as u64).to_le_bytes());
    for (k, v) in gd.items_artifacts.equip.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_data_val(h, v);
    }
    for base_dv in &gd.items_artifacts.bases {
        h = hash_data_val(h, base_dv);
    }
    // Hash full payloads + keys of all referenced combat/item/tech/dao/engine tables (`RC15-3B-P3-04`).
    h = hash_bytes(h, &(gd.combat_arts.len() as u64).to_le_bytes());
    for (_, k, v) in gd.combat_arts.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.combat_effects.len() as u64).to_le_bytes());
    for (_, k, v) in gd.combat_effects.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.combat_items.len() as u64).to_le_bytes());
    for (_, k, v) in gd.combat_items.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.combat_bases.len() as u64).to_le_bytes());
    for (_, k, v) in gd.combat_bases.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.items_sets.sets.len() as u64).to_le_bytes());
    for (_, k, v) in gd.items_sets.sets.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(
        h,
        &(gd.items_cong_phap.templates.len() as u64).to_le_bytes(),
    );
    for (_, k, v) in gd.items_cong_phap.templates.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.named_items.len() as u64).to_le_bytes());
    for (_, k, v) in gd.named_items.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.dao_ways.len() as u64).to_le_bytes());
    for (_, k, v) in gd.dao_ways.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(
        h,
        &(gd.combat_library_meta.tech_effects.len() as u64).to_le_bytes(),
    );
    for (k, v) in gd.combat_library_meta.tech_effects.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(h, &(gd.combat_engine.status.len() as u64).to_le_bytes());
    for (k, v) in gd.combat_engine.status.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_debug(h, v);
    }
    h = hash_bytes(
        h,
        &(gd.combat_engine.character_mods.len() as u64).to_le_bytes(),
    );
    for (k, v) in gd.combat_engine.character_mods.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_data_val(h, v);
    }
    h = hash_bytes(h, &[u8::from(gd.dao_do_masteries.npc_use)]);
    for &b in &gd.dao_do_masteries.npc_budget_by_realm {
        h = hash_bytes(h, &b.to_le_bytes());
    }
    for (gid, grp) in gd.dao_do_masteries.groups.iter() {
        h = hash_bytes(h, gid.as_bytes());
        for opt in &grp.options {
            h = hash_bytes(h, opt.id.as_bytes());
            h = hash_bytes(h, opt.effect.as_bytes());
            h = hash_bytes(h, &opt.cluster_amp_pct.to_bits().to_le_bytes());
            for m in &opt.mods {
                h = hash_scoped_mod(h, m);
            }
        }
    }
    for (_, k, r) in gd.realms.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_bytes(h, &r.power_base.to_bits().to_le_bytes());
    }
    for (k, v) in gd.combat_rules.power.iter() {
        h = hash_bytes(h, k.as_bytes());
        h = hash_bytes(h, &v.to_bits().to_le_bytes());
    }
    h
}

pub(crate) fn cached_build_cfg(gd: &GameData) -> (u64, Arc<CachedBuildCfg>) {
    let key = game_data_cache_key(gd);
    if let Ok(guard) = BUILD_GEN_CACHE.lock()
        && let Some((k, bundle)) = guard.as_ref()
        && *k == key
    {
        return (key, Arc::clone(bundle));
    }
    let bundle = Arc::new(CachedBuildCfg {
        cfg: Arc::new(AllocatorConfig::from_game_data(gd)),
        trait_fx: (!gd.traits.is_empty()).then(|| Arc::new(effects_from_game_data(gd))),
        cong_phap_cfg: Arc::new(CongPhapConfig::from_game_data(gd)),
        equip_cfg: Arc::new(EquipConfig::from_game_data(gd)),
        alloc_meta: Arc::new(AllocLibMeta::from_game_data(gd)),
    });
    if let Ok(mut guard) = BUILD_GEN_CACHE.lock() {
        *guard = Some((key, Arc::clone(&bundle)));
    }
    (key, bundle)
}

pub(crate) fn cached_dao_graph_for_key(gd_key: u64, gd: &GameData) -> Option<Arc<DaoDoGraph>> {
    if gd.dao_do_map.nodes.is_empty() {
        return None;
    }
    if let Ok(guard) = DAO_GRAPH_CACHE.lock()
        && let Some((k, graph)) = guard.as_ref()
        && *k == gd_key
    {
        return Some(Arc::clone(graph));
    }
    let graph = Arc::new(DaoDoGraph::from_game_data(gd).ok()?);
    if let Ok(mut guard) = DAO_GRAPH_CACHE.lock() {
        *guard = Some((gd_key, Arc::clone(&graph)));
    }
    Some(graph)
}

pub(crate) fn cached_mastery_index_for_key(
    gd_key: u64,
    gd: &GameData,
    graph: &DaoDoGraph,
) -> Option<Arc<MasteryIndex>> {
    if gd.dao_do_masteries.groups.is_empty() {
        return None;
    }
    let mut key = hash_bytes(gd_key, graph.map_sha256.as_bytes());
    key = hash_bytes(key, &(graph.nodes.len() as u64).to_le_bytes());
    if let Ok(guard) = MASTERY_IDX_CACHE.lock()
        && let Some((k, idx)) = guard.as_ref()
        && *k == key
    {
        return Some(Arc::clone(idx));
    }
    let idx = Arc::new(MasteryIndex::build(graph, &gd.dao_do_masteries));
    if let Ok(mut guard) = MASTERY_IDX_CACHE.lock() {
        *guard = Some((key, Arc::clone(&idx)));
    }
    Some(idx)
}

pub(crate) fn parse_existing_masteries(val: Option<&Value>) -> OrdMap<u32, String> {
    let mut out = OrdMap::new();
    let Some(Value::Object(map)) = val else {
        return out;
    };
    for (k, v) in map {
        if let (Ok(cid), Some(mid)) = (k.parse::<u32>(), v.as_str())
            && !mid.is_empty()
        {
            out.insert(cid, mid.to_owned());
        }
    }
    out
}

pub(super) fn parse_side_tree_ranks(val: Option<&Value>) -> OrdMap<String, OrdMap<String, u32>> {
    let mut out = OrdMap::new();
    let Some(Value::Object(trees)) = val else {
        return out;
    };
    for (tid, rv) in trees {
        let Some(ranks_obj) = rv.as_object() else {
            continue;
        };
        let mut inner = OrdMap::new();
        for (nk, nv) in ranks_obj {
            if let Some(u) = nv.as_i64().filter(|&n| n > 0) {
                inner.insert(nk.clone(), u as u32);
            }
        }
        out.insert(tid.clone(), inner);
    }
    out
}

pub(super) fn way_points_spent_from_record(gd: &GameData, val: Option<&Value>) -> i64 {
    let Some(Value::Object(ways)) = val else {
        return 0;
    };
    let node_cost = i64::from(sim_rules::dao::way::node_cost(gd));
    let mut total = 0_i64;
    for (wid, nodes_v) in ways {
        let start_id = gd
            .dao_ways
            .iter()
            .find(|(_, k, _)| *k == wid)
            .map_or(0, |(_, _, w)| w.start_id);
        let mut seen: Vec<u32> = Vec::new();
        match nodes_v {
            Value::Array(arr) => {
                for nv in arr {
                    if let Some(u) = nv.as_u64().map(|x| x as u32)
                        && u != start_id
                        && !seen.contains(&u)
                    {
                        seen.push(u);
                    }
                }
            }
            Value::Object(obj) => {
                for k in obj.keys() {
                    if let Ok(u) = k.parse::<u32>()
                        && u != start_id
                        && !seen.contains(&u)
                    {
                        seen.push(u);
                    }
                }
            }
            _ => {}
        }
        total = total.saturating_add((seen.len() as i64).saturating_mul(node_cost));
    }
    total
}

pub(crate) fn collect_mastery_mods(
    idx: &MasteryIndex,
    graph: &DaoDoGraph,
    open_ids: &[u32],
    masteries: &OrdMap<u32, String>,
    root: &RootState,
    gd: &GameData,
) -> Vec<ModSource> {
    if masteries.is_empty() {
        return Vec::new();
    }
    idx.collect_mods(graph, open_ids, masteries, root, gd)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
        .collect()
}

pub(crate) fn merge_held_effects(dst: &mut Vec<String>, extra: Vec<String>) {
    for eff in extra {
        if !dst.iter().any(|e| e == &eff) {
            dst.push(eff);
        }
    }
}
