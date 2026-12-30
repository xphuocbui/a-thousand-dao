//! Live `PersonRecord` preflight extraction and `combat_effects` override enrichment
//! mirroring `build_preflight_analyzer.gd`.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::{CombatEffectDef, DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::cong_phap::{CongPhapConfig, slotted_with_gd};
use sim_rules::dao::{CHAOS_ELEMENT, RootState, VariantMeta};
use sim_state::WorldDb;

use super::preflight::{
    ArtTagGrantRule, PreflightContext, PreflightInput, PreflightReport, analyze_ex,
};
use super::preflight_clocks::{PreflightStatOverride, dv_f64, equipped_item_ids, short_eff_name};
use super::preflight_extract_sources::{
    ExtractAcc, ingest_equipped_items, ingest_masteries, ingest_side_trees,
    ingest_slotted_techniques, ingest_way_nodes,
};

/// Root & variant scaling context mirroring `sim_rules::dao::tree::area_scales`.
pub(super) struct TreeScaleCtx<'a> {
    pub root: &'a RootState,
    pub meta: &'a VariantMeta,
    pub chaos_gate: bool,
}

/// Computes the exact Dao Do node area scale factor for `area_key` (matches `DaoDoGraph::area_scales`).
#[must_use]
pub(super) fn area_scale_for_node(area_key: &str, sc: &TreeScaleCtx<'_>) -> f64 {
    let rate = |owned: bool, purity: f64| {
        let base = if owned {
            sc.meta.tree_scale_base
        } else {
            sc.meta.absent_element_tree_scale
        };
        base + purity / 100.0
    };
    let el_scale = |el: &str| {
        let key = el.to_owned();
        let mut owned = sc.root.elements.contains_key(&key);
        let mut best = sc.root.purity(el);
        if let Some(children) = sc.meta.element_children.get(&key) {
            for vid in children {
                if sc.root.variants.contains_key(vid) {
                    owned = true;
                    best = best.max(sc.root.purity(vid));
                }
            }
        }
        rate(owned, best)
    };
    let mut parts = area_key.split(':');
    match parts.next().unwrap_or("") {
        "el" => el_scale(parts.next().unwrap_or("")),
        "var" => {
            let vid = parts.next().unwrap_or("");
            rate(
                sc.root.variants.contains_key(&vid.to_owned()),
                sc.root.purity(vid),
            )
        }
        "border" => {
            let a = parts.next().unwrap_or("");
            let b = parts.next().unwrap_or("");
            (el_scale(a) + el_scale(b)) / 2.0
        }
        "chaos" => {
            if sc.root.variants.contains_key(&CHAOS_ELEMENT.to_owned()) {
                rate(true, sc.root.purity(CHAOS_ELEMENT))
            } else if sc.chaos_gate {
                rate(
                    true,
                    sc.root.purity(sc.root.weakest_element(&sc.meta.cycle)),
                )
            } else {
                rate(false, sc.root.purity(CHAOS_ELEMENT))
            }
        }
        _ => 1.0,
    }
}

/// Returns `true` iff `rec` is owned by `person`, live, unreserved/unconsigned, and controlled.
pub(super) fn is_item_active_for_preflight(
    person: &PersonRecord,
    rec: &ItemRecord,
    controlled: Option<&[String]>,
) -> bool {
    rec.owner_id.as_deref() == Some(person.id.as_str())
        && !rec.lost.unwrap_or(false)
        && rec.extras.get("destroyed_year").is_none_or(Value::is_null)
        && !rec.reserved.unwrap_or(false)
        && !rec.consigned.unwrap_or(false)
        && controlled.is_none_or(|used| used.iter().any(|u| u == &rec.id))
}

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
    let mut seen_arts: Vec<String> = Vec::new();

    let lc = LinhCan::from_person(person);
    let root = RootState {
        elements: lc.elements.clone(),
        variants: lc.variants.clone(),
        road: lc.road.clone(),
    };
    let meta = VariantMeta::from_game_data(gd);
    let chaos_gate = root.variants.contains_key(&CHAOS_ELEMENT.to_owned())
        || meta.cycle.iter().all(|el| {
            root.elements.contains_key(el)
                && root.purity(el) > f64::from(gd.dao_do_tree.chaos_gate_purity)
        });
    let scale_ctx = TreeScaleCtx {
        root: &root,
        meta: &meta,
        chaos_gate,
    };
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    let slotted_keys = slotted_with_gd(person, &lc, &cp_cfg, gd);
    let equipped_ids = equipped_item_ids(person.equipped.as_ref());
    let controlled = sheet
        .and_then(StatSheet::cached_control)
        .map(|c| c.used.as_slice());
    let mut seen_nodes = BTreeSet::new();
    let open_nodes: Vec<u32> = person
        .tree_nodes
        .iter()
        .copied()
        .filter(|nid| seen_nodes.insert(*nid))
        .collect();

    let fight_only_healing_pct = {
        let mut acc = ExtractAcc {
            input: &mut input,
            ctx: &mut ctx,
            seen_eff: &mut seen_eff,
            seen_arts: &mut seen_arts,
            fight_only_healing_pct: 0.0,
        };

        // 1. Open Dao Do nodes (deduped, area-scaled) -> effects + scoped/unscoped mods.
        for &nid in &open_nodes {
            let Some(nd) = gd.dao_do_map.nodes.iter().find(|n| n.id == nid) else {
                continue;
            };
            if let Some(ef) = nd.effect.as_deref() {
                acc.add_eff(ef);
            }
            let nname = if nd.name.is_empty() {
                format!("Node {nid}")
            } else {
                nd.name.clone()
            };
            let src_id = format!("tree:{nid}");
            let src_kind = if nd.kind == "notable" || nd.kind == "keystone" || !nd.name.is_empty() {
                "notable"
            } else {
                "mod"
            };
            let asc = area_scale_for_node(&nd.area, &scale_ctx);
            for m in &nd.mods {
                acc.ingest_scoped_mod_def(&src_id, &nname, src_kind, "dao_do", m, asc);
            }
        }

        // 2. Open Dao Ways -> effects, Way arts, and `mods_pack` scoped/companion/unscoped mods.
        ingest_way_nodes(&mut acc, person, gd);

        // 3. Dao Do cluster masteries -> held effects, flat/scoped/companion mods, and `cluster_amp_pct`.
        ingest_masteries(&mut acc, person, gd, &open_nodes, &scale_ctx);

        // 3b. Active Technique & Item Side-Tree mods scaled by invested rank.
        ingest_side_trees(
            &mut acc,
            person,
            gd,
            db,
            &slotted_keys,
            &equipped_ids,
            controlled,
        );

        // 4. Slotted techniques (hydrated + unhydrated via `resolve_tech_template`).
        ingest_slotted_techniques(&mut acc, person, gd, &slotted_keys);

        // 5. Equipped items (named + rolled) from WorldDb.
        if let Some(world) = db {
            ingest_equipped_items(&mut acc, person, gd, world, &equipped_ids, controlled);
        }

        acc.fight_only_healing_pct
    };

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
        let synced_heal = sh.total("healing_pct") + fight_only_healing_pct;
        ctx.unscoped_stats
            .insert("healing_pct".to_owned(), synced_heal);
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
