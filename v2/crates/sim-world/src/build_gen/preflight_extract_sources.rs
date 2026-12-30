//! Extracted live `PersonRecord` preflight source ingestion helpers (`T-012`):
//! Dao Ways (including `mods_pack` scoped/companion mods), Cluster Masteries (including `mods`),
//! active Technique & Item Side-Trees, hydrated + unhydrated Cong Phap manuals via
//! `resolve_tech_template`, and equipped items with `healing_pct` target attribution.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_core::{ItemId, OrdMap};
use sim_data::{
    CongPhapTemplateDef, DataVal, GameData, PersonRecord, PersonTechRecord, ScopedModDef,
};
use sim_rules::dao::side_tree::{
    ItemEntryView, TREE_PREFIX_ITEM, TREE_PREFIX_TECH, TechEntryView, resolve_item_template_id,
    resolve_tech_template_id,
};
use sim_state::WorldDb;

use super::preflight::{PreflightContext, PreflightInput, PreflightScopedMod};
use super::preflight_clocks::{dv_str, named_item_sources, resolve_art_from_lib, short_eff_name};
use super::preflight_extract::{TreeScaleCtx, area_scale_for_node, is_item_active_for_preflight};

/// Mutable accumulation bundle passed across `analyze_person` ingestion phases.
pub(super) struct ExtractAcc<'a> {
    pub input: &'a mut PreflightInput,
    pub ctx: &'a mut PreflightContext,
    pub seen_eff: &'a mut Vec<String>,
    pub seen_arts: &'a mut Vec<String>,
    /// Unscoped `healing_pct` from fight-only sources (tech passives + item modifiers/affixes)
    /// that `StatSheet` deliberately excludes (`RC-W5AR1-02`).
    pub fight_only_healing_pct: f64,
}

struct ModOrigin<'a> {
    source_id: &'a str,
    source_name: &'a str,
    source_kind: &'a str,
    healing_target: &'a str,
    fight_only_heal: bool,
}

impl ExtractAcc<'_> {
    pub(super) fn add_eff(&mut self, raw: &str) {
        let sn = short_eff_name(raw);
        if !sn.is_empty() && !self.seen_eff.contains(&sn) {
            self.seen_eff.push(sn.clone());
            self.ctx.held_effects.push(sn);
        }
    }

    pub(super) fn add_art(&mut self, aid: &str, gd: &GameData, adapted: bool, common_rolled: bool) {
        if !aid.is_empty() && !self.seen_arts.iter().any(|s| s == aid) {
            self.seen_arts.push(aid.to_owned());
            self.input
                .candidate_arts
                .push(resolve_art_from_lib(aid, gd, adapted, common_rolled));
        }
    }

    pub(super) fn record_source_name(&mut self, source_id: &str, source_name: &str) {
        let sid = source_id.trim();
        let sname = source_name.trim();
        if !sid.is_empty() && !sname.is_empty() {
            self.ctx
                .source_names
                .insert(sid.to_owned(), sname.to_owned());
        }
    }

    pub(super) fn add_healing_target(&mut self, target: &str, val: f64) {
        if val.is_finite() && val > 0.0 {
            let prev = self
                .ctx
                .healing_by_target
                .get(target)
                .copied()
                .unwrap_or(0.0);
            self.ctx
                .healing_by_target
                .insert(target.to_owned(), prev + val);
        }
    }

    fn push_mod_parts(
        &mut self,
        origin: ModOrigin<'_>,
        stat: &str,
        value: f64,
        scope: Vec<String>,
    ) {
        if stat.is_empty() || !value.is_finite() {
            return;
        }
        self.record_source_name(origin.source_id, origin.source_name);
        if scope.is_empty() {
            add_unscoped(&mut self.ctx.unscoped_stats, stat, value);
            if stat == "healing_pct" {
                if origin.fight_only_heal {
                    self.fight_only_healing_pct += value;
                }
                if value > 0.0 {
                    self.add_healing_target(origin.healing_target, value);
                }
            }
            if stat.starts_with("companion_") && value.abs() > 1e-9 {
                push_unique_str(
                    &mut self.ctx.companion_source_ids,
                    origin.source_id.to_owned(),
                );
            }
        } else {
            self.input.scoped_mods.push(PreflightScopedMod {
                source_id: origin.source_id.to_owned(),
                source_name: origin.source_name.to_owned(),
                source_kind: origin.source_kind.to_owned(),
                stat: stat.to_owned(),
                scope,
                value,
            });
        }
    }

    pub(super) fn ingest_scoped_mod_def(
        &mut self,
        source_id: &str,
        source_name: &str,
        source_kind: &str,
        healing_target: &str,
        m: &ScopedModDef,
        scale: f64,
    ) {
        let val = m.value * scale;
        if val.abs() <= 1e-9 {
            return;
        }
        self.push_mod_parts(
            ModOrigin {
                source_id,
                source_name,
                source_kind,
                healing_target,
                fight_only_heal: false,
            },
            &m.stat,
            val,
            m.scope.clone(),
        );
    }
}

/// Resolves a character's technique entry against `gd.items_cong_phap.templates`, mirroring
/// `fight_compile_extra::resolve_tech_template` for unhydrated (`entry.def == None`) manuals.
#[must_use]
pub fn resolve_tech_template<'a>(
    gd: &'a GameData,
    key: &str,
    entry: &PersonTechRecord,
) -> Option<&'a CongPhapTemplateDef> {
    let id_hint = entry
        .def
        .as_deref()
        .map(|d| d.tech_id.as_str())
        .or(entry.id.as_deref())
        .filter(|s| !s.is_empty())
        .unwrap_or(key);
    gd.items_cong_phap
        .templates
        .get_by_key(id_hint)
        .or_else(|| gd.items_cong_phap.templates.get_by_key(key))
}

/// Ingests open Dao Way nodes: held effects, Way arts, and `mods_pack` scoped/companion/unscoped mods.
pub(super) fn ingest_way_nodes(acc: &mut ExtractAcc<'_>, person: &PersonRecord, gd: &GameData) {
    let Some(Value::Object(way_map)) = person.way_nodes_open.as_ref() else {
        return;
    };
    for (way_id, nodes_v) in way_map {
        let Some(way) = gd.dao_ways.get_by_key(way_id) else {
            continue;
        };
        let Some(nodes_arr) = nodes_v.as_array() else {
            continue;
        };
        let way_name = if way.name.trim().is_empty() {
            way_id.as_str()
        } else {
            way.name.trim()
        };
        let scale = if person.avatar_way_id.as_deref() == Some(way_id.as_str()) {
            0.5
        } else {
            1.0
        };
        let mut seen_lids = BTreeSet::new();
        for nv in nodes_arr {
            let Some(lid) = nv.as_u64().map(|x| x as u32) else {
                continue;
            };
            if !seen_lids.insert(lid) {
                continue;
            }
            let Some(nd) = way.nodes.iter().find(|n| n.local_id == lid) else {
                continue;
            };
            if let Some(ef) = nd.effect.as_deref() {
                acc.add_eff(ef);
            }
            if let Some(waid) = nd.art_id.as_deref()
                && !waid.is_empty()
                && gd.combat_arts.get_by_key(waid).is_some()
            {
                acc.add_art(waid, gd, false, false);
            }
            if let Some(row_idx) = nd.mod_row
                && let Some(mods) = way.mods.get(row_idx as usize)
            {
                let src_id = format!("way:{way_id}:{lid}");
                let src_name = if !nd.label.trim().is_empty() {
                    format!("{way_name} — {}", nd.label.trim())
                } else {
                    format!("{way_name} #{lid}")
                };
                for m in mods {
                    acc.ingest_scoped_mod_def(&src_id, &src_name, "notable", "dao_do", m, scale);
                }
            }
        }
    }
}

/// Ingests Dao Do Cluster Masteries: held effects, flat/scoped/companion `opt.mods`, and unscoped `cluster_amp_pct`.
pub(super) fn ingest_masteries(
    acc: &mut ExtractAcc<'_>,
    person: &PersonRecord,
    gd: &GameData,
    open_nodes: &[u32],
    scale_ctx: &TreeScaleCtx<'_>,
) {
    let Some(Value::Object(mmap)) = person.dao_do_masteries.as_ref() else {
        return;
    };
    for (cid_str, opt_v) in mmap {
        let Some(opt_id) = opt_v.as_str() else {
            continue;
        };
        let Some(opt) = gd
            .dao_do_masteries
            .groups
            .values()
            .find_map(|grp| grp.options.iter().find(|o| o.id == opt_id))
        else {
            continue;
        };
        if !opt.effect.is_empty() {
            acc.add_eff(&opt.effect);
        }
        let src_id = format!("mastery:{cid_str}:{}", opt.id);
        let src_name = if opt.name.trim().is_empty() {
            opt.id.as_str()
        } else {
            opt.name.trim()
        };
        for m in &opt.mods {
            acc.ingest_scoped_mod_def(&src_id, src_name, "notable", "dao_do", m, 1.0);
        }
        if opt.cluster_amp_pct.abs() > 1e-9
            && let Ok(cid) = cid_str.parse::<u32>()
        {
            let amp = opt.cluster_amp_pct / 100.0;
            for &nid in open_nodes {
                let Some(nd) = gd.dao_do_map.nodes.iter().find(|n| n.id == nid) else {
                    continue;
                };
                if nd.cluster != Some(cid) {
                    continue;
                }
                let asc = area_scale_for_node(&nd.area, scale_ctx);
                for m in &nd.mods {
                    if !m.scope.is_empty() {
                        continue;
                    }
                    let delta = m.value * asc * amp;
                    if delta.is_finite() && delta.abs() > 1e-9 {
                        add_unscoped(&mut acc.ctx.unscoped_stats, &m.stat, delta);
                        if m.stat == "healing_pct" && delta > 0.0 {
                            acc.add_healing_target("dao_do", delta);
                        }
                    }
                }
            }
        }
    }
}

/// Ingests active Technique and Item Side-Tree mods scaled by invested node rank.
pub(super) fn ingest_side_trees(
    acc: &mut ExtractAcc<'_>,
    person: &PersonRecord,
    gd: &GameData,
    db: Option<&WorldDb>,
    slotted_keys: &[String],
    equipped_ids: &[&str],
    controlled: Option<&[String]>,
) {
    let Some(Value::Object(st_map)) = person.side_tree_ranks.as_ref() else {
        return;
    };
    if gd.dao_do_side_trees.templates.is_empty() {
        return;
    }
    let mut tree_ids: Vec<&String> = st_map.keys().collect();
    tree_ids.sort();
    for tree_id in tree_ids {
        let Some(ranks_obj) = st_map.get(tree_id).and_then(Value::as_object) else {
            continue;
        };
        let (tmpl_id, tree_name, src_kind, healing_target) =
            if let Some(tk) = tree_id.strip_prefix(TREE_PREFIX_TECH) {
                if !slotted_keys.iter().any(|k| k == tk) {
                    continue;
                }
                let Some(entry) = person.techniques.get(tk) else {
                    continue;
                };
                let tview = build_tech_entry_view(person, gd, tk, entry);
                let Some(tid) = resolve_tech_template_id(gd, &tview) else {
                    continue;
                };
                (tid, tview.name, "notable", "dao_do")
            } else if let Some(iid) = tree_id.strip_prefix(TREE_PREFIX_ITEM) {
                if !equipped_ids.contains(&iid) {
                    continue;
                }
                let Some(world) = db else {
                    continue;
                };
                let Some(rec) = iid
                    .parse::<ItemId>()
                    .ok()
                    .and_then(|id| world.items.get(id))
                else {
                    continue;
                };
                if !is_item_active_for_preflight(person, rec, controlled) {
                    continue;
                }
                let iview = build_item_entry_view(rec);
                let Some(tid) = resolve_item_template_id(gd, &iview) else {
                    continue;
                };
                let nm = if iview.name.trim().is_empty() {
                    iid.to_owned()
                } else {
                    iview.name
                };
                (tid, nm, "item", "inventory")
            } else {
                continue;
            };
        let Some(tmpl) = gd.dao_do_side_trees.templates.get(tmpl_id) else {
            continue;
        };
        for nd in &tmpl.nodes {
            let max_rank = nd.max_rank.max(1);
            let rk = ranks_obj
                .get(&nd.id)
                .and_then(Value::as_u64)
                .unwrap_or(0)
                .min(u64::from(max_rank)) as u32;
            if rk == 0 {
                continue;
            }
            let src_id = format!("side_tree:{tree_id}:{}", nd.id);
            let nd_name = if nd.name.trim().is_empty() {
                nd.id.as_str()
            } else {
                nd.name.trim()
            };
            let src_name = format!("{tree_name} — {nd_name}");
            for m in &nd.mods {
                acc.ingest_scoped_mod_def(
                    &src_id,
                    &src_name,
                    src_kind,
                    healing_target,
                    m,
                    f64::from(rk),
                );
            }
        }
    }
}

/// Ingests slotted techniques (both hydrated `tr.def == Some(..)` and unhydrated manuals via
/// [`resolve_tech_template`]): passives, unlocked abilities, and unlocked tech effects.
pub(super) fn ingest_slotted_techniques(
    acc: &mut ExtractAcc<'_>,
    person: &PersonRecord,
    gd: &GameData,
    slotted_keys: &[String],
) {
    for key in slotted_keys {
        let Some(tr) = person.techniques.get(key) else {
            continue;
        };
        let layer = tr.layer.or(tr.level).unwrap_or(1).max(1);
        if let Some(def) = tr.def.as_deref() {
            let is_adapted = def.adapted_copy || tr.adapted_copy == Some(true);
            let tid = if def.tech_id.is_empty() {
                key.clone()
            } else {
                def.tech_id.clone()
            };
            let tname = if def.name.is_empty() {
                tid.clone()
            } else {
                def.name.clone()
            };
            if let Some(passives) = def.passives.as_ref() {
                for pv in passives {
                    ingest_json_passive(acc, &tid, &tname, "tech", "fight", pv);
                }
            }
            for ab in &def.abilities {
                if (layer as f64) >= ab.unlock_layer {
                    acc.add_art(ab.ability_id.as_str(), gd, is_adapted, false);
                }
            }
            if !def.effects.is_empty() {
                for ev in &def.effects {
                    match ev {
                        Value::String(s) => acc.add_eff(s),
                        Value::Object(m) => {
                            let ul = m
                                .get("unlock_layer")
                                .and_then(|v| v.as_f64().or_else(|| v.as_i64().map(|i| i as f64)))
                                .unwrap_or(1.0);
                            if (layer as f64) >= ul
                                && let Some(nm) = m
                                    .get("name")
                                    .or_else(|| m.get("id"))
                                    .and_then(Value::as_str)
                            {
                                acc.add_eff(nm);
                            }
                        }
                        _ => {}
                    }
                }
            } else {
                ingest_lib_tech_effects(acc, gd, &tid, layer);
            }
        } else if let Some(tpl) = resolve_tech_template(gd, key, tr) {
            let is_adapted = tr.adapted_copy == Some(true);
            let tid = if tpl.id.is_empty() {
                key.clone()
            } else {
                tpl.id.clone()
            };
            let tname = if tpl.name.is_empty() {
                tid.clone()
            } else {
                tpl.name.clone()
            };
            for pv in &tpl.passives {
                ingest_dv_passive(acc, &tid, &tname, "tech", "fight", pv);
            }
            for ab in &tpl.abilities {
                let aid = ab.get("ability_id").and_then(DataVal::as_str).unwrap_or("");
                let ul = ab
                    .get("unlock_layer")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0);
                if (layer as f64) >= ul {
                    acc.add_art(aid, gd, is_adapted, false);
                }
            }
            if !tpl.effects.is_empty() {
                for ef in &tpl.effects {
                    match ef {
                        DataVal::Str(s) => acc.add_eff(s),
                        DataVal::Map(m) => {
                            let ul = m
                                .get("unlock_layer")
                                .and_then(DataVal::as_f64)
                                .unwrap_or(1.0);
                            if (layer as f64) >= ul {
                                let nm = dv_str(m.get("name").or_else(|| m.get("id")));
                                if !nm.is_empty() {
                                    acc.add_eff(&nm);
                                }
                            }
                        }
                        _ => {}
                    }
                }
            } else {
                ingest_lib_tech_effects(acc, gd, &tid, layer);
            }
        }
    }
}

/// Ingests equipped named + rolled items from [`WorldDb`].
pub(super) fn ingest_equipped_items(
    acc: &mut ExtractAcc<'_>,
    person: &PersonRecord,
    gd: &GameData,
    world: &WorldDb,
    equipped_ids: &[&str],
    controlled: Option<&[String]>,
) {
    for &iid_s in equipped_ids {
        let Some(rec) = iid_s
            .parse::<ItemId>()
            .ok()
            .and_then(|id| world.items.get(id))
        else {
            continue;
        };
        if !is_item_active_for_preflight(person, rec, controlled) {
            continue;
        }
        let iname = rec
            .name
            .as_deref()
            .filter(|s| !s.is_empty())
            .unwrap_or(iid_s)
            .to_owned();
        let named_id = rec.named.as_deref().unwrap_or("");
        if !named_id.is_empty()
            && let Some((arts, modifiers, effects)) = named_item_sources(gd, named_id)
        {
            for av in arts {
                if let Some(aids) = av.as_str() {
                    acc.add_art(aids, gd, false, false);
                }
            }
            for m in modifiers {
                acc.push_mod_parts(
                    ModOrigin {
                        source_id: iid_s,
                        source_name: &iname,
                        source_kind: "item",
                        healing_target: "inventory",
                        fight_only_heal: true,
                    },
                    &m.key,
                    m.value,
                    m.scope.clone(),
                );
            }
            for ef in effects {
                if let Some(s) = ef.as_str() {
                    acc.add_eff(s);
                } else if let DataVal::Map(m) = ef {
                    acc.add_eff(&dv_str(m.get("name").or_else(|| m.get("id"))));
                }
            }
        } else {
            if let Some(Value::Array(affixes)) = rec.affixes.as_ref() {
                for af in affixes {
                    ingest_json_passive(acc, iid_s, &iname, "item", "inventory", af);
                }
            }
            if let Some(base_s) = rec.base.as_deref()
                && let Some(bdef) = gd.combat_bases.get_by_key(base_s)
                && let Some(ca) = bdef.common_art.as_deref()
                && !ca.is_empty()
                && gd.combat_arts.get_by_key(ca).is_some()
            {
                acc.add_art(ca, gd, false, true);
            }
        }
    }
}

fn ingest_lib_tech_effects(acc: &mut ExtractAcc<'_>, gd: &GameData, tid: &str, layer: i64) {
    if let Some(te_list) = gd.combat_library_meta.tech_effects.get(tid) {
        for te in te_list {
            if layer >= i64::from(te.unlock_layer) {
                acc.add_eff(&te.name);
            }
        }
    }
}

fn ingest_json_passive(
    acc: &mut ExtractAcc<'_>,
    source_id: &str,
    source_name: &str,
    source_kind: &str,
    healing_target: &str,
    val: &Value,
) {
    let Some(obj) = val.as_object() else {
        return;
    };
    let sk = obj
        .get("key")
        .or_else(|| obj.get("stat"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let sv = obj.get("value").and_then(Value::as_f64).unwrap_or(0.0);
    let sc: Vec<String> = obj
        .get("scope")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(ToOwned::to_owned)
                .collect()
        })
        .unwrap_or_default();
    acc.push_mod_parts(
        ModOrigin {
            source_id,
            source_name,
            source_kind,
            healing_target,
            fight_only_heal: true,
        },
        sk,
        sv,
        sc,
    );
}

fn ingest_dv_passive(
    acc: &mut ExtractAcc<'_>,
    source_id: &str,
    source_name: &str,
    source_kind: &str,
    healing_target: &str,
    val: &DataVal,
) {
    let DataVal::Map(obj) = val else {
        return;
    };
    let sk = obj
        .get("key")
        .or_else(|| obj.get("stat"))
        .and_then(DataVal::as_str)
        .unwrap_or("");
    let sv = obj.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
    let sc: Vec<String> = obj
        .get("scope")
        .and_then(DataVal::as_list)
        .map(|a| {
            a.iter()
                .filter_map(DataVal::as_str)
                .map(ToOwned::to_owned)
                .collect()
        })
        .unwrap_or_default();
    acc.push_mod_parts(
        ModOrigin {
            source_id,
            source_name,
            source_kind,
            healing_target,
            fight_only_heal: true,
        },
        sk,
        sv,
        sc,
    );
}

fn build_tech_entry_view(
    person: &PersonRecord,
    gd: &GameData,
    key: &str,
    entry: &PersonTechRecord,
) -> TechEntryView {
    let tpl = resolve_tech_template(gd, key, entry);
    let def = entry.def.as_deref();
    let tech_id = def
        .map(|d| d.tech_id.clone())
        .filter(|s| !s.is_empty())
        .or_else(|| tpl.map(|t| t.id.clone()).filter(|s| !s.is_empty()))
        .or_else(|| entry.id.clone().filter(|s| !s.is_empty()))
        .unwrap_or_else(|| key.to_owned());
    let name = def
        .map(|d| d.name.clone())
        .filter(|s| !s.is_empty())
        .or_else(|| tpl.map(|t| t.name.clone()).filter(|s| !s.is_empty()))
        .unwrap_or_else(|| key.to_owned());
    let tech_kind = def
        .map(|d| d.tech_kind.clone())
        .filter(|s| !s.is_empty())
        .or_else(|| tpl.map(|t| t.tech_kind.clone()).filter(|s| !s.is_empty()))
        .unwrap_or_default();
    let names = def
        .map(|d| d.names.clone())
        .filter(|v| !v.is_empty())
        .or_else(|| {
            tpl.and_then(|t| t.names.as_list()).map(|list| {
                list.iter()
                    .filter_map(DataVal::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
                    .collect()
            })
        })
        .unwrap_or_default();
    let side_tree_template = person
        .extras
        .get("side_tree_templates")
        .and_then(|m| m.get(key).or_else(|| m.get(&tech_id)))
        .or_else(|| person.extras.get(&format!("side_tree_template:{key}")))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    TechEntryView {
        key: key.to_owned(),
        tech_id,
        tech_kind,
        name,
        layer: entry.layer.or(entry.level).unwrap_or(1).max(0) as u32,
        names,
        side_tree_template,
    }
}

fn build_item_entry_view(rec: &sim_data::ItemRecord) -> ItemEntryView {
    ItemEntryView {
        id: rec.id.clone(),
        name: rec.name.clone().unwrap_or_default(),
        kind: rec.kind.clone().unwrap_or_default(),
        named: rec.named.clone(),
        base: rec.base.clone().unwrap_or_default(),
        family: rec.family_id.clone().unwrap_or_default(),
        grade: rec.grade.unwrap_or(0).max(0) as u32,
        side_tree_template: rec
            .extras
            .get("side_tree_template")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned),
        destroyed: rec
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null()),
        owner_id: rec.owner_id.clone().unwrap_or_default(),
        consigned: rec.consigned.unwrap_or(false),
        consignor_id: rec.consignor_id.clone(),
    }
}

pub(super) fn add_unscoped(map: &mut OrdMap<String, f64>, key: &str, val: f64) {
    if key.is_empty() {
        return;
    }
    let prev = map.get(key).copied().unwrap_or(0.0);
    map.insert(key.to_owned(), prev + val);
}

pub(super) fn push_unique_str(vec: &mut Vec<String>, item: String) {
    if !item.is_empty() && !vec.contains(&item) {
        vec.push(item);
    }
}
