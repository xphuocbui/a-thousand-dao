//! Shared worldgen NPC build helpers: leftover Dao Do allocation, mastery focus/parsing,
//! and ordinary NPC trait/technique/build seeding.

use std::sync::Arc;

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::records_entities::{NpcTraitsRecord, PersonTechRecord, TalentTraitRecord};
use sim_data::{CongPhapTemplateDef, DataVal, GameData, PersonRecord};
use sim_rules::cultivation::ladder::points_total;
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED};
use sim_rules::dao::{RootState, VariantMeta};
use sim_state::WorldDb;

use super::worldgen_cast_builds::{build_tech_def_from_template, populate_npc_talisman_pouch};
use super::worldgen_relics::OrdinaryArtifactPools;
use super::{ELEMENTS, roll_ordinary_fate_and_way, train_ordinary_skills};

/// Extracts `RootState` (elements, variants, road) from `PersonRecord.linh_can`.
pub(super) fn root_state_of(linh_can: Option<&Value>) -> RootState {
    let mut root = RootState::default();
    let Some(obj) = linh_can.and_then(Value::as_object) else {
        return root;
    };
    for (field, dst) in [
        ("elements", &mut root.elements),
        ("variants", &mut root.variants),
        ("road", &mut root.road),
    ] {
        if let Some(m) = obj.get(field).and_then(Value::as_object) {
            for (k, v) in m {
                if let Some(n) = v.as_f64() {
                    dst.insert(k.clone(), n);
                }
            }
        }
    }
    root
}

/// Returns strongest base element slug from `RootState` (fallback `"tho"`).
pub(super) fn strongest_element(root: &RootState) -> &'static str {
    ELEMENTS
        .iter()
        .copied()
        .max_by(|a, b| {
            let va = root.elements.get(&(*a).to_owned()).copied().unwrap_or(0.0);
            let vb = root.elements.get(&(*b).to_owned()).copied().unwrap_or(0.0);
            va.total_cmp(&vb)
        })
        .unwrap_or("tho")
}

/// Resolves focus tokens for Dao Do leftover allocation and scored Cluster Masteries:
/// `npc_builds.arch_focus[archetype]` -> `archetypes[archetype].tree_focus` -> start/strongest.
pub(super) fn build_focus_tokens(
    gd: &GameData,
    rec: &PersonRecord,
    start_hint: Option<&str>,
    dao_graph: Option<&DaoDoGraph>,
) -> Vec<String> {
    let mut focus: Vec<String> = Vec::new();
    let push_uniq = |dst: &mut Vec<String>, tok: &str| {
        let s = tok.trim();
        if !s.is_empty() && !dst.iter().any(|x| x == s) {
            dst.push(s.to_owned());
        }
    };
    if let Some(st) = start_hint {
        push_uniq(&mut focus, st);
    } else if let Some(first_nid) = rec.tree_nodes.first()
        && let Some(g) = dao_graph
        && let Some(st) = g.start_of.get(first_nid)
    {
        push_uniq(&mut focus, st);
    }
    if let Some(arch) = rec.archetype.as_deref().filter(|s| !s.is_empty()) {
        if let Some(list) = gd
            .world_generation
            .sections
            .get("npc_builds")
            .and_then(|c| c.get("arch_focus")?.get(arch)?.as_list())
        {
            for item in list {
                if let Some(s) = item.as_str() {
                    push_uniq(&mut focus, s);
                }
            }
        }
        if let Some(arch_def) = gd
            .world_generation
            .archetypes
            .iter()
            .find(|a| a.get("id").and_then(DataVal::as_str) == Some(arch))
            && let Some(list) = arch_def.get("tree_focus").and_then(DataVal::as_list)
        {
            for item in list {
                if let Some(s) = item.as_str() {
                    push_uniq(&mut focus, s);
                }
            }
        }
    }
    if focus.is_empty() {
        let root = root_state_of(rec.linh_can.as_ref());
        push_uniq(&mut focus, strongest_element(&root));
    }
    focus
}

/// Parses existing `dao_do_masteries` JSON object into `OrdMap<u32, String>`.
pub(super) fn parse_existing_masteries(v: Option<&Value>) -> OrdMap<u32, String> {
    let mut out = OrdMap::new();
    let Some(obj) = v.and_then(Value::as_object) else {
        return out;
    };
    for (k, val) in obj {
        if let (Ok(cid), Some(mid)) = (k.parse::<u32>(), val.as_str())
            && !mid.is_empty()
        {
            out.insert(cid, mid.to_owned());
        }
    }
    out
}

/// Returns `true` when `effect_name` resolves to a combat effect with `npc == false` (`RC14-5B-07`).
pub(super) fn is_effect_npc_forbidden(gd: &GameData, effect_name: &str) -> bool {
    let short = effect_name.split(" (").next().unwrap_or(effect_name).trim();
    gd.combat_effects
        .get_by_key(short)
        .or_else(|| gd.combat_effects.get_by_key(effect_name.trim()))
        .is_some_and(|ed| ed.npc.as_ref().and_then(DataVal::as_bool) == Some(false))
}

/// Guard inputs for [`node_blocked_for_npc`] (avoids long parameter lists).
pub(super) struct NpcNodeGuard<'a> {
    pub(super) gd: &'a GameData,
    pub(super) graph: &'a DaoDoGraph,
    pub(super) root: &'a RootState,
    pub(super) variant_meta: &'a VariantMeta,
    pub(super) realm_u32: u32,
    pub(super) multi_comp: bool,
}

/// Returns `true` when `nid` cannot legally be opened by an NPC (`RC14-5B-07`, `RC14-5B-37`):
/// checks unknown node, Chaos gate, capability realm minimum, Cap #17 on multi-companion owners,
/// rival capability conflict, and `npc == false` effects.
pub(super) fn node_blocked_for_npc(guard: &NpcNodeGuard<'_>, held_caps: &[u32], nid: u32) -> bool {
    let Some(nd) = guard.graph.node(nid) else {
        return true;
    };
    if (nd.flags & NODE_FLAG_GATED) != 0
        && !guard.graph.gate_open(
            guard.root,
            guard.variant_meta,
            f64::from(guard.gd.dao_do_tree.chaos_gate_purity),
        )
    {
        return true;
    }
    if let Some(c) = nd.cap.filter(|&c| c > 0) {
        if guard.realm_u32 < guard.gd.dao_do_tree.cap_realm_min {
            return true;
        }
        if c == 17 && guard.multi_comp {
            return true;
        }
        if DaoDoGraph::rival_cap_conflict_gd(guard.gd, c, held_caps).is_some() {
            return true;
        }
    }
    nd.effect
        .as_deref()
        .is_some_and(|eff| is_effect_npc_forbidden(guard.gd, eff))
}

/// Walks shortest paths along `DaoDoGraph` for authored cast targets without teleporting on
/// empty paths, enforcing Chaos gates, realm mins, rival/multi-companion caps, and `npc:false` (`RC14-5B-07`).
pub(super) fn open_targets_along_graph(
    rec: &mut PersonRecord,
    graph: &DaoDoGraph,
    gd: &GameData,
    root: &RootState,
    targets: &[u32],
    multi_comp: bool,
    remaining_pts: &mut i64,
) {
    let realm_u32 = rec.realm_index.max(0) as u32;
    let road_purity = gd.dao_do_tree.road_purity;
    let variant_meta = VariantMeta::from_game_data(gd);
    let mut cur_root = root.clone();
    let mut held_caps: Vec<u32> = rec
        .capabilities
        .as_ref()
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_u64().map(|u| u as u32))
                .collect()
        })
        .unwrap_or_default();
    for &nid in &rec.tree_nodes {
        if let Some(c) = graph.node(nid).and_then(|nd| nd.cap).filter(|&c| c > 0)
            && !held_caps.contains(&c)
        {
            held_caps.push(c);
        }
    }
    for &tid in targets {
        if *remaining_pts <= 0 {
            break;
        }
        let guard = NpcNodeGuard {
            gd,
            graph,
            root: &cur_root,
            variant_meta: &variant_meta,
            realm_u32,
            multi_comp,
        };
        if rec.tree_nodes.contains(&tid) || node_blocked_for_npc(&guard, &held_caps, tid) {
            continue;
        }
        let path = graph.path_to(&rec.tree_nodes, &cur_root, realm_u32, gd, tid);
        // Never teleport disconnected/gated/unqualified targets (`cast_builds.gd` + `RC14-5B-07`).
        if path.is_empty() {
            continue;
        }
        if path.iter().any(|&nid| {
            !rec.tree_nodes.contains(&nid) && node_blocked_for_npc(&guard, &held_caps, nid)
        }) {
            continue;
        }
        let mut step_opened: Vec<u32> = Vec::new();
        for nid in path {
            if *remaining_pts <= 0 {
                break;
            }
            let step_guard = NpcNodeGuard {
                gd,
                graph,
                root: &cur_root,
                variant_meta: &variant_meta,
                realm_u32,
                multi_comp,
            };
            if rec.tree_nodes.contains(&nid) || node_blocked_for_npc(&step_guard, &held_caps, nid) {
                continue;
            }
            rec.tree_nodes.push(nid);
            step_opened.push(nid);
            if let Some(c) = graph.node(nid).and_then(|nd| nd.cap).filter(|&c| c > 0)
                && !held_caps.contains(&c)
            {
                held_caps.push(c);
            }
            if let Some(nd) = graph.node(nid) {
                for (el, weight) in &nd.grants {
                    let delta = *weight * road_purity;
                    if delta > 0.0 {
                        let next = cur_root.road.get(el).copied().unwrap_or(0.0) + delta;
                        cur_root.road.insert(el.clone(), next);
                    }
                }
            }
            if !graph.start_of.contains_key(&nid) {
                *remaining_pts -= 1;
            }
        }
        if !step_opened.is_empty() {
            apply_opened_node_grants(rec, graph, road_purity, &step_opened);
            cur_root.recompute_derived(&variant_meta);
        }
    }
}

/// Applies road purity grants and capability IDs from opened `DaoDoGraph` nodes onto `rec`.
pub(super) fn apply_opened_node_grants(
    rec: &mut PersonRecord,
    graph: &DaoDoGraph,
    road_purity: f64,
    opened: &[u32],
) {
    let mut road_adds: OrdMap<String, f64> = OrdMap::new();
    let mut cap_adds: Vec<u32> = Vec::new();
    for &nid in opened {
        let Some(nd) = graph.node(nid) else {
            continue;
        };
        if let Some(cap_id) = nd.cap.filter(|&c| c > 0)
            && !cap_adds.contains(&cap_id)
        {
            cap_adds.push(cap_id);
        }
        for (el, weight) in &nd.grants {
            let delta = *weight * road_purity;
            if delta > 0.0 {
                let next = road_adds.get(el).copied().unwrap_or(0.0) + delta;
                road_adds.insert(el.clone(), next);
            }
        }
    }
    if !road_adds.is_empty() {
        let mut lc = match rec.linh_can.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let mut road = match lc.remove("road") {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        for (k, delta) in road_adds.iter() {
            let cur = road.get(k).and_then(Value::as_f64).unwrap_or(0.0);
            road.insert(k.clone(), json!(cur + *delta));
        }
        lc.insert("road".to_owned(), Value::Object(road));
        rec.linh_can = Some(Value::Object(lc));
    }
    if !cap_adds.is_empty() {
        let mut caps = match rec.capabilities.take() {
            Some(Value::Array(arr)) => arr,
            _ => Vec::new(),
        };
        for cid in cap_adds {
            let cid_u = u64::from(cid);
            if !caps.iter().any(|v| v.as_u64() == Some(cid_u)) {
                caps.push(Value::from(cid_u));
            }
        }
        rec.capabilities = Some(Value::Array(caps));
    }
}

/// Precomputed deterministic pools for fast ordinary NPC trait, archetype, and technique seeding.
pub(crate) struct OrdinaryBuildPools<'a> {
    personality: Vec<(String, i64, f64)>,
    callings: Vec<(String, f64)>,
    upbringings: Vec<(String, f64)>,
    lifestyles: Vec<(String, f64)>,
    talents: Vec<(String, f64)>,
    opposed_pairs: Vec<(String, String)>,
    archetypes: Vec<(String, f64)>,
    main_templates: Vec<&'a CongPhapTemplateDef>,
    aux_body_templates: Vec<&'a CongPhapTemplateDef>,
    aux_secret_templates: Vec<&'a CongPhapTemplateDef>,
}

impl<'a> OrdinaryBuildPools<'a> {
    pub(super) fn from_gd(gd: &'a GameData) -> Self {
        let mut personality = Vec::new();
        let mut callings = Vec::new();
        let mut upbringings = Vec::new();
        let mut lifestyles = Vec::new();
        let mut talents = Vec::new();
        for (_, _, tr) in gd.traits.iter() {
            let w = f64::from(tr.weight.unwrap_or(1.0)).max(0.0);
            if w <= 0.0 {
                continue;
            }
            match tr.category.as_str() {
                "personality" => {
                    let set_id = tr.fields.get("set").and_then(DataVal::as_i64).unwrap_or(0);
                    personality.push((tr.id.clone(), set_id, w));
                }
                "callings" => {
                    let cw = gd
                        .traits_meta
                        .calling_weights
                        .get(&tr.id)
                        .and_then(DataVal::as_f64)
                        .unwrap_or(w)
                        .max(0.0);
                    if cw > 0.0 {
                        callings.push((tr.id.clone(), cw));
                    }
                }
                "upbringing" => upbringings.push((tr.id.clone(), w)),
                "lifestyle" => lifestyles.push((tr.id.clone(), w)),
                "talent" => talents.push((tr.id.clone(), w)),
                _ => {}
            }
        }
        let mut opposed_pairs = Vec::new();
        for pair in &gd.traits_meta.opposed_v2 {
            if pair.len() >= 2 {
                opposed_pairs.push((pair[0].clone(), pair[1].clone()));
            }
        }
        let mut archetypes: Vec<(String, f64)> = gd
            .world_generation
            .archetypes
            .iter()
            .filter_map(|a| {
                let id = a.get("id").and_then(DataVal::as_str)?.to_owned();
                let w = a.get("weight").and_then(DataVal::as_f64).unwrap_or(1.0);
                (w > 0.0).then_some((id, w))
            })
            .collect();
        if archetypes.is_empty() {
            archetypes.push(("tan_tu".to_owned(), 1.0));
        }
        let main_templates: Vec<&CongPhapTemplateDef> = gd
            .items_cong_phap
            .templates
            .iter()
            .filter_map(|(_, _, t)| (t.tech_kind == "main").then_some(t))
            .collect();
        let aux_body_templates: Vec<&CongPhapTemplateDef> = gd
            .items_cong_phap
            .templates
            .iter()
            .filter_map(|(_, _, t)| (t.tech_kind == "body").then_some(t))
            .collect();
        let aux_secret_templates: Vec<&CongPhapTemplateDef> = gd
            .items_cong_phap
            .templates
            .iter()
            .filter_map(|(_, _, t)| (t.tech_kind == "secret").then_some(t))
            .collect();
        Self {
            personality,
            callings,
            upbringings,
            lifestyles,
            talents,
            opposed_pairs,
            archetypes,
            main_templates,
            aux_body_templates,
            aux_secret_templates,
        }
    }

    pub(crate) fn roll_archetype(&self, rng: &mut GodotPcg32) -> String {
        pick_weighted(&self.archetypes, rng).unwrap_or_else(|| "tan_tu".to_owned())
    }

    pub(crate) fn roll_npc_traits(&self, rng: &mut GodotPcg32) -> NpcTraitsRecord {
        let mut out = NpcTraitsRecord::default();
        let mut used_sets: Vec<i64> = Vec::new();
        for _ in 0..3 {
            let mut total = 0.0_f64;
            for (id, set_id, w) in &self.personality {
                if out.personality.iter().any(|x| x == id) {
                    continue;
                }
                if *set_id > 0 && used_sets.contains(set_id) {
                    continue;
                }
                if self.is_opposed_to_any(id, &out.personality) {
                    continue;
                }
                total += *w;
            }
            if total <= 0.0 {
                break;
            }
            let mut roll = f64::from(rng.randf()) * total;
            let mut picked: Option<(String, i64)> = None;
            for (id, set_id, w) in &self.personality {
                if out.personality.iter().any(|x| x == id)
                    || (*set_id > 0 && used_sets.contains(set_id))
                    || self.is_opposed_to_any(id, &out.personality)
                {
                    continue;
                }
                roll -= *w;
                picked = Some((id.clone(), *set_id));
                if roll <= 0.0 {
                    break;
                }
            }
            if let Some((pid, sid)) = picked {
                out.personality.push(pid);
                if sid > 0 {
                    used_sets.push(sid);
                }
            }
        }
        out.calling = pick_weighted(&self.callings, rng);
        out.upbringing = pick_weighted(&self.upbringings, rng);
        out.lifestyle = pick_weighted(&self.lifestyles, rng);
        if !self.talents.is_empty()
            && f64::from(rng.randf()) < 0.35
            && let Some(tid) = pick_weighted(&self.talents, rng)
        {
            let tier = if f64::from(rng.randf()) < 0.25 { 2 } else { 1 };
            out.talent.push(TalentTraitRecord { id: tid, tier });
        }
        out
    }

    fn is_opposed_to_any(&self, cand: &str, held: &[String]) -> bool {
        held.iter().any(|h| {
            self.opposed_pairs
                .iter()
                .any(|(a, b)| (a == cand && b == h) || (b == cand && a == h))
        })
    }

    pub(super) fn assign_starter_cong_phap(
        &self,
        rec: &mut PersonRecord,
        gd: &GameData,
        strongest_el: &str,
        rng: &mut GodotPcg32,
    ) {
        if self.main_templates.is_empty() {
            return;
        }
        let nb = gd.world_generation.sections.get("npc_builds");
        let tier_per_r = nb
            .and_then(|c| c.get("cong_phap_tier_per_realm"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.75);
        let tier_max = nb
            .and_then(|c| c.get("cong_phap_tier_max"))
            .and_then(DataVal::as_i64)
            .unwrap_or(3)
            .max(0) as u32;
        let target_tier = ((rec.realm_index.max(0) as f64) * tier_per_r)
            .floor()
            .clamp(0.0, f64::from(tier_max)) as u32;
        let matches_el = |t: &&CongPhapTemplateDef| {
            t.names
                .as_list()
                .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(strongest_el)))
        };
        let mut cands: Vec<&CongPhapTemplateDef> = self
            .main_templates
            .iter()
            .copied()
            .filter(|t| t.tier <= target_tier && matches_el(t))
            .collect();
        if cands.is_empty() {
            cands = self
                .main_templates
                .iter()
                .copied()
                .filter(|t| t.tier <= target_tier)
                .collect();
        }
        let tpl = if !cands.is_empty() {
            cands[rng.rand_bounded(cands.len() as u32) as usize]
        } else {
            self.main_templates[rng.rand_bounded(self.main_templates.len() as u32) as usize]
        };
        let layers_per_r = nb
            .and_then(|c| c.get("tech_layers_per_realm"))
            .and_then(DataVal::as_i64)
            .unwrap_or(3);
        let max_l = tpl.layers.as_i64().unwrap_or(6).max(1);
        let lv = (1 + rec.realm_index.max(0) * layers_per_r + rec.stage.max(0)).clamp(1, max_l);
        let tid = tpl.id.clone();
        let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
        rec.main_tech = Some(tid.clone());
        rec.techniques.insert(
            tid.clone(),
            PersonTechRecord {
                id: Some(tid),
                level: Some(lv),
                layer: Some(lv),
                mastery: Some(0.0),
                seal_seasons: Some(0),
                source: Some("worldgen".to_owned()),
                def: Some(def),
                ..PersonTechRecord::default()
            },
        );
    }

    fn assign_aux_techniques(
        &self,
        rec: &mut PersonRecord,
        gd: &GameData,
        strongest_el: &str,
        rng: &mut GodotPcg32,
    ) {
        let nb = gd.world_generation.sections.get("npc_builds");
        let r = rec.realm_index.max(0);
        let aux_count = nb
            .and_then(|c| {
                c.get("aux_techniques_by_realm")?
                    .as_list()?
                    .get(r as usize)?
                    .as_i64()
            })
            .unwrap_or(if r == 0 { 1 } else { 2 })
            .max(0) as usize;
        let tier_per_r = nb
            .and_then(|c| c.get("cong_phap_tier_per_realm")?.as_f64())
            .unwrap_or(0.75);
        let tier_max = nb
            .and_then(|c| c.get("cong_phap_tier_max")?.as_i64())
            .unwrap_or(3)
            .max(0) as u32;
        let target_tier = ((r as f64) * tier_per_r)
            .floor()
            .clamp(0.0, f64::from(tier_max)) as u32;
        let layers_per_r = nb
            .and_then(|c| c.get("tech_layers_per_realm")?.as_i64())
            .unwrap_or(3);
        let prefers_body = rec.archetype.as_deref() == Some("the_tu");
        let pool = if prefers_body && !self.aux_body_templates.is_empty() {
            &self.aux_body_templates
        } else if !self.aux_secret_templates.is_empty() {
            &self.aux_secret_templates
        } else {
            &self.aux_body_templates
        };
        if pool.is_empty() || aux_count == 0 {
            return;
        }
        let matches_el = |t: &&CongPhapTemplateDef| {
            t.names
                .as_list()
                .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(strongest_el)))
        };
        let mut cands: Vec<&CongPhapTemplateDef> = pool
            .iter()
            .copied()
            .filter(|t| t.tier <= target_tier && matches_el(t))
            .collect();
        if cands.len() < aux_count {
            cands = pool
                .iter()
                .copied()
                .filter(|t| t.tier <= target_tier)
                .collect();
        }
        if cands.is_empty() {
            cands = pool.clone();
        }
        for _ in 0..aux_count {
            if cands.is_empty() {
                break;
            }
            let idx = rng.rand_bounded(cands.len() as u32) as usize;
            let tpl = cands.remove(idx);
            if rec.techniques.contains_key(&tpl.id) {
                continue;
            }
            let max_l = tpl.layers.as_i64().unwrap_or(6).max(1);
            let lv = (1 + r * layers_per_r + rec.stage.max(0)).clamp(1, max_l);
            let tid = tpl.id.clone();
            let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
            rec.aux_tech.push(tid.clone());
            rec.techniques.insert(
                tid.clone(),
                PersonTechRecord {
                    id: Some(tid),
                    level: Some(lv),
                    layer: Some(lv),
                    mastery: Some(0.0),
                    seal_seasons: Some(0),
                    source: Some("worldgen".to_owned()),
                    def: Some(def),
                    ..PersonTechRecord::default()
                },
            );
        }
    }

    /// Full ordinary/stand-in NPC hydration before `finalize_ordinary_npc_build` (`RC14-5B-08`, `RC14-5B-26`):
    /// main + aux `CongPhap`, skills, `bt_fate`, R2+ Dao Way + `npc_point_split`, equipped gear, talisman pouch.
    pub(crate) fn hydrate_ordinary_npc_record(
        &self,
        art_pools: &OrdinaryArtifactPools,
        gd: &GameData,
        db: &mut WorldDb,
        rec: &mut PersonRecord,
        seed: u64,
        rng: &mut GodotPcg32,
    ) {
        let root = root_state_of(rec.linh_can.as_ref());
        let strongest_el = strongest_element(&root);
        self.assign_starter_cong_phap(rec, gd, strongest_el, rng);
        self.assign_aux_techniques(rec, gd, strongest_el, rng);
        train_ordinary_skills(gd, rec, rng);
        let total_pts = points_total(gd, rec.level).max(0);
        roll_ordinary_fate_and_way(gd, rec, strongest_el, total_pts, rng);
        if let Ok(pid) = rec.id.parse::<PersonId>() {
            art_pools.equip_ordinary_npc_gear(gd, db, pid, rec, strongest_el, rng);
        }
        populate_npc_talisman_pouch(rec, gd, db, seed);
    }
}

fn pick_weighted(items: &[(String, f64)], rng: &mut GodotPcg32) -> Option<String> {
    if items.is_empty() {
        return None;
    }
    let total: f64 = items.iter().map(|(_, w)| *w).sum();
    if total <= 0.0 {
        return items.first().map(|(id, _)| id.clone());
    }
    let mut roll = f64::from(rng.randf()) * total;
    for (id, w) in items {
        roll -= *w;
        if roll <= 0.0 {
            return Some(id.clone());
        }
    }
    items.last().map(|(id, _)| id.clone())
}
