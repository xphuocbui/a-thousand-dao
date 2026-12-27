//! Live `PersonRecord` preflight extraction and `combat_effects` override enrichment
//! mirroring `build_preflight_analyzer.gd`.

use serde_json::Value;
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{CombatEffectDef, DataVal, GameData, PersonRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::cong_phap::{CongPhapConfig, slotted_with_gd};
use sim_state::WorldDb;

use super::preflight::{
    ArtTagGrantRule, PreflightContext, PreflightInput, PreflightReport, PreflightScopedMod,
    analyze_ex,
};
use super::preflight_clocks::{
    PreflightStatOverride, dv_f64, dv_str, equipped_item_ids, named_item_sources,
    resolve_art_from_lib, short_eff_name,
};

/// Runs pure preflight analysis on a [`PreflightInput`] + [`PreflightContext`],
/// enriching `held_effects` from `gd.combat_effects`.
#[must_use]
pub fn analyze_with_gd(
    input: &PreflightInput,
    ctx: &PreflightContext,
    gd: &GameData,
) -> PreflightReport {
    let mut enriched = input.clone();
    let mut ectx = ctx.clone();
    enrich_effects_from_gd(&mut enriched, &mut ectx, gd);
    analyze_ex(&enriched, &ectx)
}

/// Pure, zero-mutation preflight analysis for a live [`PersonRecord`] against [`GameData`],
/// optional [`WorldDb`] (items/beasts), and optional [`StatSheet`] (pre-override base stats & healing).
#[must_use]
pub fn analyze_person(
    person: &PersonRecord,
    gd: &GameData,
    db: Option<&WorldDb>,
    sheet: Option<&StatSheet>,
) -> PreflightReport {
    let mut input = PreflightInput::default();
    let mut ctx = PreflightContext::default();
    let mut seen_eff: Vec<String> = Vec::new();
    let mut add_eff = |raw: &str| {
        let sn = short_eff_name(raw);
        if !sn.is_empty() && !seen_eff.contains(&sn) {
            seen_eff.push(sn.clone());
            ctx.held_effects.push(sn);
        }
    };
    let mut seen_arts: Vec<String> = Vec::new();

    // 1. Open Dao Do nodes -> effects + scoped/unscoped mods.
    for &nid in &person.tree_nodes {
        let Some(nd) = gd.dao_do_map.nodes.iter().find(|n| n.id == nid) else {
            continue;
        };
        if let Some(ef) = nd.effect.as_deref() {
            add_eff(ef);
        }
        let nname = if nd.name.is_empty() {
            format!("Node {nid}")
        } else {
            nd.name.clone()
        };
        let src_kind = if nd.kind == "notable" || nd.kind == "keystone" || !nd.name.is_empty() {
            "notable"
        } else {
            "mod"
        };
        for m in &nd.mods {
            if m.scope.is_empty() {
                add_unscoped(&mut ctx.unscoped_stats, &m.stat, m.value);
                if m.stat.starts_with("companion_") && m.value.abs() > 1e-9 {
                    push_unique_str(&mut ctx.companion_source_ids, format!("tree:{nid}"));
                }
            } else {
                input.scoped_mods.push(PreflightScopedMod {
                    source_id: format!("tree:{nid}"),
                    source_name: nname.clone(),
                    source_kind: src_kind.to_owned(),
                    stat: m.stat.clone(),
                    scope: m.scope.clone(),
                    value: m.value,
                });
            }
        }
    }

    // 2. Open Dao Ways -> way effects + way arts.
    if let Some(Value::Object(way_map)) = person.way_nodes_open.as_ref() {
        for (way_id, nodes_v) in way_map {
            let Some(way) = gd.dao_ways.get_by_key(way_id) else {
                continue;
            };
            let Some(nodes_arr) = nodes_v.as_array() else {
                continue;
            };
            for nv in nodes_arr {
                let Some(lid) = nv.as_u64().map(|x| x as u32) else {
                    continue;
                };
                let Some(nd) = way.nodes.iter().find(|n| n.local_id == lid) else {
                    continue;
                };
                if let Some(ef) = nd.effect.as_deref() {
                    add_eff(ef);
                }
                if let Some(waid) = nd.art_id.as_deref()
                    && !waid.is_empty()
                    && gd.combat_arts.get_by_key(waid).is_some()
                    && !seen_arts.iter().any(|s| s == waid)
                {
                    seen_arts.push(waid.to_owned());
                    input
                        .candidate_arts
                        .push(resolve_art_from_lib(waid, gd, false, false));
                }
            }
        }
    }

    // 3. Dao Do cluster masteries -> held effects (values are option IDs; keys are numeric cluster IDs).
    if let Some(Value::Object(mmap)) = person.dao_do_masteries.as_ref() {
        for opt_v in mmap.values() {
            let Some(opt_id) = opt_v.as_str() else {
                continue;
            };
            if let Some(opt) = gd
                .dao_do_masteries
                .groups
                .values()
                .find_map(|grp| grp.options.iter().find(|o| o.id == opt_id))
                && !opt.effect.is_empty()
            {
                add_eff(&opt.effect);
            }
        }
    }

    // 4. Slotted techniques -> passives, abilities (honoring adapted_copy & unlock_layer), tech effects.
    let lc = LinhCan::from_person(person);
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    for key in slotted_with_gd(person, &lc, &cp_cfg, gd) {
        let Some(tr) = person.techniques.get(&key) else {
            continue;
        };
        let Some(def) = tr.def.as_deref() else {
            continue;
        };
        let is_adapted = def.adapted_copy || tr.adapted_copy == Some(true);
        let layer = tr.layer.unwrap_or(1);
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
                if let Some(obj) = pv.as_object() {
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
                    if sc.is_empty() {
                        add_unscoped(&mut ctx.unscoped_stats, sk, sv);
                    } else {
                        input.scoped_mods.push(PreflightScopedMod {
                            source_id: tid.clone(),
                            source_name: tname.clone(),
                            source_kind: "tech".to_owned(),
                            stat: sk.to_owned(),
                            scope: sc,
                            value: sv,
                        });
                    }
                }
            }
        }
        for ab in &def.abilities {
            let aid = ab.ability_id.as_str();
            if (layer as f64) >= ab.unlock_layer
                && !aid.is_empty()
                && !seen_arts.iter().any(|s| s == aid)
            {
                seen_arts.push(aid.to_owned());
                input
                    .candidate_arts
                    .push(resolve_art_from_lib(aid, gd, is_adapted, false));
            }
        }
        if !def.effects.is_empty() {
            for ev in &def.effects {
                match ev {
                    Value::String(s) => add_eff(s),
                    Value::Object(m) => {
                        let ul = m.get("unlock_layer").and_then(Value::as_i64).unwrap_or(1);
                        if layer >= ul
                            && let Some(nm) = m
                                .get("name")
                                .or_else(|| m.get("id"))
                                .and_then(Value::as_str)
                        {
                            add_eff(nm);
                        }
                    }
                    _ => {}
                }
            }
        } else if let Some(te_list) = gd.combat_library_meta.tech_effects.get(&tid) {
            for te in te_list {
                if layer >= i64::from(te.unlock_layer) {
                    add_eff(&te.name);
                }
            }
        }
    }

    // 5. Equipped items (named + rolled) from WorldDb.
    if let Some(world) = db {
        for iid_s in equipped_item_ids(person.equipped.as_ref()) {
            let Some(rec) = iid_s
                .parse::<ItemId>()
                .ok()
                .and_then(|id| world.items.get(id))
            else {
                continue;
            };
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
                    let aids = av.as_str().unwrap_or("");
                    if !aids.is_empty() && !seen_arts.iter().any(|s| s == aids) {
                        seen_arts.push(aids.to_owned());
                        input
                            .candidate_arts
                            .push(resolve_art_from_lib(aids, gd, false, false));
                    }
                }
                for m in modifiers {
                    if m.scope.is_empty() {
                        add_unscoped(&mut ctx.unscoped_stats, &m.key, m.value);
                    } else {
                        input.scoped_mods.push(PreflightScopedMod {
                            source_id: iid_s.to_owned(),
                            source_name: iname.clone(),
                            source_kind: "item".to_owned(),
                            stat: m.key.clone(),
                            scope: m.scope.clone(),
                            value: m.value,
                        });
                    }
                }
                for ef in effects {
                    if let Some(s) = ef.as_str() {
                        add_eff(s);
                    } else if let DataVal::Map(m) = ef {
                        add_eff(&dv_str(m.get("name").or_else(|| m.get("id"))));
                    }
                }
            } else {
                if let Some(Value::Array(affixes)) = rec.affixes.as_ref() {
                    for af in affixes {
                        if let Some(obj) = af.as_object() {
                            let sk = obj
                                .get("stat")
                                .or_else(|| obj.get("key"))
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
                            if sc.is_empty() {
                                add_unscoped(&mut ctx.unscoped_stats, sk, sv);
                            } else {
                                input.scoped_mods.push(PreflightScopedMod {
                                    source_id: iid_s.to_owned(),
                                    source_name: iname.clone(),
                                    source_kind: "item".to_owned(),
                                    stat: sk.to_owned(),
                                    scope: sc,
                                    value: sv,
                                });
                            }
                        }
                    }
                }
                if let Some(base_s) = rec.base.as_deref()
                    && let Some(bdef) = gd.combat_bases.get_by_key(base_s)
                    && let Some(ca) = bdef.common_art.as_deref()
                    && !ca.is_empty()
                    && gd.combat_arts.get_by_key(ca).is_some()
                    && !seen_arts.iter().any(|s| s == ca)
                {
                    seen_arts.push(ca.to_owned());
                    input
                        .candidate_arts
                        .push(resolve_art_from_lib(ca, gd, false, true));
                }
            }
        }
    }

    // 6. Root purity from LinhCan (elements + variants + road).
    for (k, _) in lc.elements.iter() {
        input.root_purity.insert(k.clone(), lc.purity(k));
    }
    for (k, _) in lc.variants.iter() {
        input.root_purity.insert(k.clone(), lc.purity(k));
    }
    for (k, _) in lc.road.iter() {
        if !input.root_purity.contains_key(k) {
            input.root_purity.insert(k.clone(), lc.purity(k));
        }
    }

    // 7. Pre-override base stats from StatSheet or unscoped totals.
    if let Some(sh) = sheet {
        let br = sh.total("block_rating").round();
        ctx.base_stats.insert("block_rating".to_owned(), br);
        ctx.base_stats.insert("block".to_owned(), br);
        ctx.base_stats.insert(
            "crit_chance".to_owned(),
            sh.total("crit_chance_pct").round(),
        );
        ctx.base_stats
            .insert("evade".to_owned(), sh.total("evade_pct").round());
        ctx.base_stats.insert(
            "art_speed_pct".to_owned(),
            sh.total("art_speed_pct").round(),
        );
        if ctx
            .unscoped_stats
            .get("healing_pct")
            .copied()
            .unwrap_or(0.0)
            .abs()
            <= 1e-9
        {
            ctx.unscoped_stats
                .insert("healing_pct".to_owned(), sh.total("healing_pct"));
        }
    } else {
        let br = ctx
            .unscoped_stats
            .get("block_rating")
            .copied()
            .unwrap_or(0.0)
            .round();
        ctx.base_stats.insert("block_rating".to_owned(), br);
        ctx.base_stats.insert("block".to_owned(), br);
        for (dst, src) in [
            ("crit_chance", "crit_chance_pct"),
            ("evade", "evade_pct"),
            ("art_speed_pct", "art_speed_pct"),
        ] {
            let v = ctx.unscoped_stats.get(src).copied().unwrap_or(0.0).round();
            ctx.base_stats.insert(dst.to_owned(), v);
        }
    }

    // 8. Companion liveness & beast_bonded trait.
    if let Some(nt) = person.npc_traits.as_ref()
        && nt
            .path
            .iter()
            .any(|p| p.eq_ignore_ascii_case("beast_bonded"))
    {
        ctx.beast_bonded = true;
    }
    let mut active_comps = 0_usize;
    if let Some(world) = db {
        let mut seen_b = Vec::new();
        for bv in &person.beasts {
            let Some(bid_s) = bv.as_str() else {
                continue;
            };
            if bid_s.is_empty() || seen_b.iter().any(|s| s == bid_s) {
                continue;
            }
            seen_b.push(bid_s.to_owned());
            if let Some(brec) = bid_s
                .parse::<PersonId>()
                .ok()
                .and_then(|id| world.people.get(id))
                && brec.alive
                && brec.owner_id.as_deref() == Some(person.id.as_str())
                && brec.active_in_combat != Some(false)
                && brec.loyalty.unwrap_or(0.0) >= 30.0
            {
                active_comps += 1;
            }
        }
    } else {
        active_comps += person.beasts.len();
    }
    if let Some(cols) = person.insect_colonies.as_ref() {
        let mut count_col = |v: &Value| {
            if let Some(m) = v.as_object() {
                let mode = m.get("mode").and_then(Value::as_str).unwrap_or("maintain");
                let dep = m.get("deploy_count").and_then(Value::as_i64).unwrap_or(0);
                let cnt = m
                    .get("count")
                    .or_else(|| m.get("population"))
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                if mode != "dormant" && dep > 0 && cnt > 0 {
                    active_comps += 1;
                }
            }
        };
        match cols {
            Value::Array(arr) => arr.iter().for_each(&mut count_col),
            Value::Object(map) => map.values().for_each(&mut count_col),
            _ => {}
        }
    }
    input.active_companion_count = active_comps;

    enrich_effects_from_gd(&mut input, &mut ctx, gd);
    analyze_ex(&input, &ctx)
}

pub(super) fn enrich_effects_from_gd(
    input: &mut PreflightInput,
    ctx: &mut PreflightContext,
    gd: &GameData,
) {
    let held: Vec<String> = ctx.held_effects.clone();
    for raw in &held {
        let ef_short = short_eff_name(raw);
        if ef_short.is_empty() {
            continue;
        }
        let edef = gd.combat_effects.get_by_key(&ef_short);
        collect_effect_overrides(
            &ef_short,
            edef,
            &ctx.base_stats,
            &mut ctx.stat_overrides,
            &mut input.only_tags,
        );
        if let Some(ed) = edef
            && !ed.not_run
        {
            for rule in &ed.art_tag_grant {
                let converted = ArtTagGrantRule {
                    if_tag: rule.if_tag.clone(),
                    add_tags: rule.add_tags.clone(),
                    also_element: rule.also_element.clone(),
                };
                if !input.art_tag_grants.contains(&converted) {
                    input.art_tag_grants.push(converted);
                }
            }
            for rec in &ed.records {
                for act in &rec.actions {
                    if act.verb == "heal" {
                        ctx.has_heal_effect = true;
                    }
                    if act.verb == "free_hit" || act.verb == "return_damage" {
                        input.has_dot_or_free_hit = true;
                    }
                    if act.verb == "summon"
                        && let DataVal::Map(sm) = &act.payload
                        && dv_f64(sm.get("c")) > 0.0
                    {
                        input.has_dot_or_free_hit = true;
                    }
                    if act.verb == "mod"
                        && let DataVal::Map(mm) = &act.payload
                        && dv_f64(mm.get("protect_counter")) > 0.0
                    {
                        ctx.has_protect_counter = true;
                    }
                }
            }
        }
    }
}

fn collect_effect_overrides(
    ef_short: &str,
    edef: Option<&CombatEffectDef>,
    base_stats: &OrdMap<String, f64>,
    stat_overrides: &mut OrdMap<String, PreflightStatOverride>,
    only_tags: &mut Vec<(String, String)>,
) {
    let ot = edef
        .and_then(|e| e.only_tag.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            matches!(
                ef_short,
                "Ten Thousand Swords Return" | "Ten Thousand Swords"
            )
            .then_some("sword")
        });
    if let Some(tag) = ot {
        let pair = (tag.to_owned(), ef_short.to_owned());
        if !only_tags.contains(&pair) {
            only_tags.push(pair);
        }
    }
    if edef.is_some_and(|e| e.no_ward) || ef_short == "No Ward" {
        insert_ov(
            stat_overrides,
            "ward_strength",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    let (mut b0, mut b1s, mut c0, mut e0, mut bs0, mut nr, mut sl) =
        (false, false, false, false, false, false, false);
    if let Some(ed) = edef {
        for rec in &ed.records {
            for act in &rec.actions {
                if act.verb == "mod"
                    && let DataVal::Map(m) = &act.payload
                {
                    if dv_f64(m.get("no_block")) > 0.0 {
                        b0 = true;
                    }
                    if m.contains_key("block") && dv_f64(m.get("block")) <= -100.0 {
                        b1s = true;
                    }
                    if dv_f64(m.get("no_crit")) > 0.0
                        || (m.contains_key("crit") && dv_f64(m.get("crit")) <= -100.0)
                    {
                        c0 = true;
                    }
                    if dv_f64(m.get("no_evade")) > 0.0 {
                        e0 = true;
                    }
                    if dv_f64(m.get("no_body_shield")) > 0.0 {
                        bs0 = true;
                    }
                    if dv_f64(m.get("no_regen")) > 0.0 {
                        nr = true;
                    }
                    if dv_f64(m.get("speed_locked")) > 0.0 {
                        sl = true;
                    }
                }
            }
        }
    } else {
        match ef_short {
            "Keen Edge" => b0 = true,
            "One Sword Only" => b1s = true,
            "Iron Covenant" => c0 = true,
            "Layered Earth" => e0 = true,
            "Hidden Moon" => {
                b0 = true;
                bs0 = true;
            }
            "Boundless Sea" => nr = true,
            "Immovable Mountain" => sl = true,
            "Heaven's Eye" => {
                insert_ov(
                    stat_overrides,
                    "ward_strength",
                    base_stats,
                    "-30%",
                    ef_short,
                    "warn",
                    "tax",
                );
            }
            _ => {}
        }
    }
    if b0 {
        insert_ov(
            stat_overrides,
            "block_rating",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    if b1s {
        insert_ov(
            stat_overrides,
            "block",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    if c0 {
        insert_ov(
            stat_overrides,
            "crit_chance",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    if e0 {
        insert_ov(
            stat_overrides,
            "evade",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    if bs0 {
        insert_ov(
            stat_overrides,
            "body_shield",
            base_stats,
            "0",
            ef_short,
            "error",
            "zero",
        );
    }
    if nr {
        insert_ov(
            stat_overrides,
            "passive_qi_regen",
            base_stats,
            "0/s",
            ef_short,
            "error",
            "zero",
        );
    }
    if sl {
        insert_ov(
            stat_overrides,
            "art_speed_pct",
            base_stats,
            "0",
            ef_short,
            "warn",
            "lock",
        );
    }
    if let Some(ed) = edef {
        for ln in &ed.lines {
            if ln.key == "defense_pct"
                && ln.value <= -15.0
                && !stat_overrides.contains_key("ward_strength")
            {
                insert_ov(
                    stat_overrides,
                    "ward_strength",
                    base_stats,
                    &format!("{:.0}%", ln.value),
                    ef_short,
                    "warn",
                    "tax",
                );
            } else if ln.key == "healing_taken_pct" && ln.value <= -25.0 {
                insert_ov(
                    stat_overrides,
                    "healing_taken",
                    base_stats,
                    &format!("{:.0}%", ln.value),
                    ef_short,
                    "warn",
                    "tax",
                );
            } else if ln.key == "khi_huyet_pct" && ln.value <= -15.0 {
                insert_ov(
                    stat_overrides,
                    "max_hp",
                    base_stats,
                    &format!("{:.0}%", ln.value),
                    ef_short,
                    "warn",
                    "tax",
                );
            }
        }
    }
}

fn insert_ov(
    out: &mut OrdMap<String, PreflightStatOverride>,
    stat: &str,
    base_stats: &OrdMap<String, f64>,
    after: &str,
    source_name: &str,
    severity: &str,
    kind: &str,
) {
    let before = base_stats
        .get(stat)
        .or_else(|| {
            if stat == "block_rating" {
                base_stats.get("block")
            } else if stat == "block" {
                base_stats.get("block_rating")
            } else {
                None
            }
        })
        .copied()
        .unwrap_or(0.0);
    out.insert(
        stat.to_owned(),
        PreflightStatOverride {
            stat: stat.to_owned(),
            before,
            after: after.to_owned(),
            source_name: source_name.to_owned(),
            severity: severity.to_owned(),
            kind: kind.to_owned(),
        },
    );
}

fn add_unscoped(map: &mut OrdMap<String, f64>, key: &str, val: f64) {
    if key.is_empty() {
        return;
    }
    let prev = map.get(key).copied().unwrap_or(0.0);
    map.insert(key.to_owned(), prev + val);
}

fn push_unique_str(vec: &mut Vec<String>, item: String) {
    if !item.is_empty() && !vec.contains(&item) {
        vec.push(item);
    }
}
