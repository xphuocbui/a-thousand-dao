//! Companion compilation helpers for `fight_compile.rs` (v1 `FighterCompiler::compile_companions` parity).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::beasts::{BeastRecordView, loyalty_min_for};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::cong_phap::{self, CongPhapConfig};
use sim_rules::cultivation::ladder;
use sim_rules::dao::{capability_param_f64, person_capabilities};
use sim_state::WorldDb;

use super::fight_compile_extra::{is_combat_element, resolve_tech_template, tpl_elements};
pub(super) use super::fight_compile_gear::scaled_artifact_numbers;
use super::fight_compile_gear::{
    SwarmCtx, append_insect_swarms, compile_beast_hooks, infer_beast_family,
};
use crate::views::{beast_loyalty, extract_masteries, extract_root_state};

/// Builds `(companions, companion_inline_effects)` with real `c`, `dtype`, `cd`, `tags`,
/// and `comp_id`. Inline beast/insect hooks are returned SEPARATELY so `fight_compile.rs`
/// appends them to top-level `out["effects"]` — NEVER inside `companions[]` (`RC505-P0-22`).
#[must_use]
pub(super) fn collect_companions_json(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    sheet: &StatSheet,
    held_effects: &[String],
    beasts_by_owner: Option<&crate::host_graph_cache::BeastsByOwnerIndex>,
) -> (Vec<Value>, Vec<Value>) {
    if sim_rules::dao::way_closes::collect_way_close_restrictions(gd, held_effects).no_companions {
        return (Vec::new(), Vec::new());
    }
    let b_cfg = &gd.creatures_linh_thu.config;
    let i_cfg = &gd.creatures_linh_trung.config;
    let u_table = u_table_from_gd(gd);
    let basic_cd = gd
        .combat_engine
        .k
        .get("basic_cooldown")
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0);
    let r_o = person
        .realm_index
        .clamp(0, (u_table.len().saturating_sub(1)) as i64) as usize;
    let u_owner = u_table[r_o].max(1e-9);
    let stage_o = ladder::stage_mult(gd, person.stage).max(1e-9);

    let caps = person_capabilities(person);
    let has_cap16 = caps.contains(&16);
    let has_cap17 = caps.contains(&17);
    let base_share_b = cfg_f(b_cfg, "beast_base_share", 0.35)
        * if has_cap17 {
            capability_param_f64(gd, 17, "share_mult", 2.0)
        } else {
            1.0
        };
    let inj_mult_cfg = cfg_f(b_cfg, "injured_power_mult", 0.70);
    let cap17_natal_cfg = if has_cap17 {
        capability_param_f64(gd, 17, "natal_bonus_pct", 20.0)
    } else {
        0.0
    };
    let mb_mults: Vec<f64> = b_cfg
        .get("multi_beast_share_mults")
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| vec![1.0, 0.75, 0.55]);
    let mb_floor = cfg_f(b_cfg, "multi_beast_share_floor", 0.45);

    // Iterate `person.beasts` directly when populated; fall back to `owned_living_beasts`
    // (`BeastsByOwnerIndex` or `db.living()`) ONLY on legacy fixtures where `person.beasts`
    // is empty (`RC14-5C-43`, `T-125`).
    let candidate_ids: Vec<PersonId> = if !person.beasts.is_empty() {
        let mut ids: Vec<PersonId> = Vec::new();
        for raw_b in &person.beasts {
            let bstr = raw_b
                .as_str()
                .or_else(|| raw_b.get("id").and_then(Value::as_str))
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if let Some(bs) = bstr
                && let Ok(bid) = bs.parse::<PersonId>()
                && !ids.contains(&bid)
            {
                ids.push(bid);
            }
        }
        ids.sort_by_key(ToString::to_string);
        ids
    } else {
        crate::host_graph_cache::owned_living_beasts(person, db, beasts_by_owner)
    };
    let mut loyal_beasts: Vec<&PersonRecord> = Vec::new();
    for bid in candidate_ids {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || !b.alive || b.owner_id.as_deref() != Some(person.id.as_str()) {
            continue;
        }
        // RC15-5C-01: living beast records are never eggs; v1 writes `hatched: false` on worldgen
        // companions and `fighter_compiler.gd:2420-2433` never checks it.
        if !b.active_in_combat.unwrap_or(true) {
            continue;
        }
        let loy = beast_loyalty(b);
        let bview = BeastRecordView {
            id: b.id.clone(),
            name: b.name.clone(),
            realm_index: b.realm_index,
            loyalty: loy,
            alive: b.alive,
            hatched: true,
            active_in_combat: true,
            ..BeastRecordView::default()
        };
        if (loy as i64) < loyalty_min_for(gd, person.realm_index, &bview) {
            continue;
        }
        loyal_beasts.push(b);
    }

    // Cap simultaneous active +1 realm Spirit Beasts at 1 (natal first, else ID ascending).
    let mut kept_plus_one: Option<String> = None;
    let mut plus_ones: Vec<&PersonRecord> = loyal_beasts
        .iter()
        .copied()
        .filter(|b| b.realm_index > person.realm_index)
        .collect();
    if !plus_ones.is_empty() {
        plus_ones.sort_by(|x, y| {
            let nx = beast_is_natal(x);
            let ny = beast_is_natal(y);
            ny.cmp(&nx).then_with(|| x.id.cmp(&y.id))
        });
        kept_plus_one = Some(plus_ones[0].id.clone());
    }

    struct Eligible<'a> {
        rec: &'a PersonRecord,
        is_natal: bool,
        c_raw: f64,
        has_explicit: bool,
        u_ratio: f64,
        natal_pct: f64,
        inj_mult: f64,
    }
    let natal_bond_k = cfg_f(b_cfg, "natal_bond_k", 5.0);
    let mut eligible: Vec<Eligible<'_>> = Vec::new();
    for b in loyal_beasts {
        if b.realm_index > person.realm_index && kept_plus_one.as_deref() != Some(b.id.as_str()) {
            continue;
        }
        let r_b = b
            .realm_index
            .clamp(0, (u_table.len().saturating_sub(1)) as i64) as usize;
        let u_ratio = u_table[r_b] / u_owner;
        let stage_b = ladder::stage_mult(gd, b.stage);
        let is_natal = beast_is_natal(b);
        let natal_pct = if is_natal {
            b.bond_years
                .map(|yrs| natal_bond_k * gmath::sqrt(yrs.max(0.0)))
                .or_else(|| b.extras.get("natal_bond_pct").and_then(Value::as_f64))
                .unwrap_or(0.0)
        } else {
            0.0
        };
        let loy = beast_loyalty(b);
        let loy_mult = 0.85 + 0.15 * gmath::clamp_f64((loy - 30.0) / 70.0, 0.0, 1.0);
        let inj_mult = if beast_injured_seasons(b) > 0 {
            inj_mult_cfg
        } else {
            1.0
        };
        let explicit_share = b.extras.get("power_share").and_then(Value::as_f64);
        let share_base = explicit_share.unwrap_or(base_share_b);
        let c_raw = (u_ratio
            * (stage_b / stage_o)
            * share_base
            * (1.0 + (natal_pct + if is_natal { cap17_natal_cfg } else { 0.0 }) / 100.0)
            * loy_mult
            * inj_mult)
            .max(0.0);
        eligible.push(Eligible {
            rec: b,
            is_natal,
            c_raw,
            has_explicit: explicit_share.is_some(),
            u_ratio,
            natal_pct,
            inj_mult,
        });
    }
    eligible.sort_by(|x, y| {
        y.is_natal
            .cmp(&x.is_natal)
            .then_with(|| y.c_raw.total_cmp(&x.c_raw))
            .then_with(|| x.rec.id.cmp(&y.rec.id))
    });

    let mut comps = Vec::new();
    let mut comp_effects = Vec::new();
    let mut active_beasts: Vec<(i64, String)> = Vec::new();
    for (idx, ent) in eligible.iter().enumerate() {
        let dr_mult = if ent.has_explicit {
            1.0
        } else {
            mb_mults.get(idx).copied().unwrap_or(mb_floor)
        };
        let c_comp = ent.c_raw * dr_mult;
        let cd = basic_cd / (1.0 + ent.natal_pct / 100.0).max(0.01);
        let comp_id = format!("beast:{}", ent.rec.id);
        let mut tags = vec!["companion".to_owned(), "beast".to_owned()];
        for tv in &ent.rec.tags {
            if let Some(ts) = tv.as_str().filter(|s| !s.is_empty())
                && !tags.iter().any(|x| x == ts)
            {
                tags.push(ts.to_owned());
            }
        }
        // Prefer typed `PersonRecord::family_id` with legacy `extras` fallback (`RC505-P1-40`).
        let mut fid = ent
            .rec
            .family_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| ent.rec.extras.get("family_id").and_then(Value::as_str))
            .unwrap_or("")
            .to_owned();
        if fid.is_empty() {
            fid = infer_beast_family(b_cfg, &tags);
        }
        if !fid.is_empty() && !tags.iter().any(|x| x == &fid) {
            tags.push(fid.clone());
        }
        if !tags.iter().any(|x| x == &comp_id) {
            tags.push(comp_id.clone());
        }
        let fdef = b_cfg
            .get("beast_families")
            .and_then(DataVal::as_map)
            .and_then(|m| m.get(&fid));
        let root = extract_root_state(ent.rec);
        // RC15-5C-13: primary element honors `combat.strikes`, then the strongest variant, then the
        // strongest base element (`companion_rules.gd:237-258`).
        let primary_vi_res = resolve_beast_primary_vi(ent.rec, fdef);
        let mut primary_vi = "";
        let mut best_eng = ("", 0.0_f64);
        if let Some((vi, eng)) = SCOPE_TO_ENGINE
            .iter()
            .find(|(vi, _)| *vi == primary_vi_res.as_str())
        {
            primary_vi = vi;
            best_eng = (eng, root.purity(vi));
        }
        if best_eng.0.is_empty()
            && let Some(def_el) = fdef
                .and_then(|d| d.get("default_element"))
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
        {
            primary_vi = def_el;
            let eng = SCOPE_TO_ENGINE
                .iter()
                .find(|(vi, _)| *vi == def_el)
                .map_or(def_el, |(_, eng)| *eng);
            if is_combat_element(eng) {
                best_eng = (eng, 0.0);
            }
        }
        let dtype = ent
            .rec
            .extras
            .get("combat_dtype")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                let el = best_eng.0;
                if el == "metal" || el == "earth" {
                    Some("phys")
                } else if !el.is_empty() {
                    gd.combat_engine.elem_type.get(el).map(String::as_str)
                } else {
                    None
                }
            })
            .or_else(|| {
                fdef.and_then(|d| d.get("default_dtype"))
                    .and_then(DataVal::as_str)
            })
            .unwrap_or("phys");
        // v1 `fighter_compiler.gd:2516-2518`: scale beast hooks by `(sqrt(u_ratio) if +1R else u_ratio) * inj_mult`.
        let hook_scale = (if ent.rec.realm_index > person.realm_index {
            gmath::sqrt(ent.u_ratio.max(0.0))
        } else {
            ent.u_ratio
        }) * ent.inj_mult;
        active_beasts.push((ent.rec.realm_index, primary_vi_res));
        let hooks = compile_beast_hooks(b_cfg, fdef, best_eng.0, primary_vi, &comp_id, hook_scale);
        comp_effects.extend(hooks);
        comps.push(json!({
            "c": c_comp,
            "dtype": dtype,
            "cd": cd,
            "tags": tags,
            "comp_id": comp_id,
            "comp_name": ent
                .rec
                .nickname
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or(ent.rec.name.as_str()),
            "comp_kind": "beast",
            "count": 1,
            "share_dr_applied": true,
        }));
    }

    // Active spirit insect colonies (`linh_trung`) — Formula F5 swarm metrics, overload trim,
    // Beast Pen / Cap #16, and dynamic pack resonance (`RC505-P0-22`, `RC14-5C-25`).
    append_insect_swarms(
        &SwarmCtx {
            person,
            db,
            sheet,
            i_cfg,
            u_table: &u_table,
            u_owner,
            basic_cd,
            has_cap16,
            has_cap17,
            active_beasts: &active_beasts,
            gd,
        },
        &mut comps,
        &mut comp_effects,
    );
    (comps, comp_effects)
}

pub(super) fn resolve_beast_primary_vi(b: &PersonRecord, fdef: Option<&DataVal>) -> String {
    if let Some(strikes) = b
        .combat
        .as_ref()
        .and_then(|c| c.get("strikes"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return strikes.to_owned();
    }
    let highest_key = |raw_map: Option<&Value>| -> Option<String> {
        let map = raw_map?.as_object()?;
        let mut keys: Vec<&String> = map.keys().collect();
        keys.sort();
        let mut best: Option<(String, f64)> = None;
        for k in keys {
            let v = map.get(k).and_then(Value::as_f64).unwrap_or(0.0);
            if v > 0.0 && best.as_ref().is_none_or(|(_, bv)| v > *bv) {
                best = Some((k.clone(), v));
            }
        }
        best.map(|(k, _)| k)
    };
    for root_v in [b.root.as_ref(), b.linh_can.as_ref()].into_iter().flatten() {
        if let Some(v) = highest_key(root_v.get("variants")) {
            return v;
        }
        if let Some(e) = highest_key(root_v.get("elements")) {
            return e;
        }
    }
    fdef.and_then(|d| d.get("default_element"))
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned()
}

fn beast_is_natal(b: &PersonRecord) -> bool {
    b.is_natal.unwrap_or(false)
}

fn beast_injured_seasons(b: &PersonRecord) -> i64 {
    b.injured_seasons.unwrap_or(0)
}

fn u_table_from_gd(gd: &GameData) -> Vec<f64> {
    if !gd.combat_engine.u.is_empty() {
        gd.combat_engine.u.clone()
    } else {
        vec![10.0, 40.0, 160.0, 640.0, 2560.0]
    }
}

fn cfg_f(cfg: &OrdMap<String, DataVal>, key: &str, default: f64) -> f64 {
    cfg.get(key).and_then(DataVal::as_f64).unwrap_or(default)
}

pub(crate) fn slotted_tech_keys(person: &PersonRecord) -> Vec<String> {
    let lc = LinhCan::from_person(person);
    let mut keys = Vec::new();
    for k in cong_phap::slotted(person, &lc) {
        if !k.is_empty() && !keys.contains(&k) {
            keys.push(k);
        }
    }
    keys
}

pub(crate) fn slotted_tech_keys_with_gd(
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
) -> Vec<String> {
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    let mut keys = Vec::new();
    for k in cong_phap::slotted_with_gd(person, lc, &cp_cfg, gd) {
        if !k.is_empty() && !keys.contains(&k) {
            keys.push(k);
        }
    }
    keys
}

/// Resolves an optional explicit `side_tree_template` override for a technique (`RC505-P3-09`).
/// Note: `PersonTechRecord` has no `extras` field yet in `sim-data`, so check
/// `person.extras["side_tree_templates"][key]`, `person.extras["side_tree_template:<key>"]`,
/// and `gd.dao_do_side_trees.tech_bindings`.
pub(crate) fn resolve_tech_side_tree_override(
    person: &PersonRecord,
    gd: Option<&GameData>,
    key: &str,
    tech_id: &str,
) -> Option<String> {
    person
        .extras
        .get("side_tree_templates")
        .and_then(|m| m.get(key).or_else(|| m.get(tech_id)))
        .or_else(|| person.extras.get(&format!("side_tree_template:{key}")))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            gd.and_then(|d| {
                d.dao_do_side_trees
                    .tech_bindings
                    .get(key)
                    .or_else(|| d.dao_do_side_trees.tech_bindings.get(tech_id))
                    .cloned()
                    .filter(|s| !s.is_empty())
            })
        })
}

pub(super) fn build_side_tree_views(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[ItemRecord],
) -> (
    Vec<sim_rules::dao::side_tree::TechEntryView>,
    Vec<sim_rules::dao::side_tree::ItemEntryView>,
    Vec<String>,
) {
    let techs = person
        .techniques
        .iter()
        .map(|(k, entry)| {
            let def = entry.def.as_deref();
            let tpl = def
                .is_none()
                .then(|| resolve_tech_template(gd, k, entry))
                .flatten();
            let tech_id = def
                .map(|d| d.tech_id.clone())
                .or_else(|| tpl.map(|t| t.id.clone()))
                .unwrap_or_else(|| k.clone());
            let side_tree_template = resolve_tech_side_tree_override(person, Some(gd), k, &tech_id);
            sim_rules::dao::side_tree::TechEntryView {
                key: k.clone(),
                tech_id,
                tech_kind: def
                    .map(|d| d.tech_kind.clone())
                    .or_else(|| tpl.map(|t| t.tech_kind.clone()))
                    .unwrap_or_default(),
                name: def
                    .map(|d| d.name.clone())
                    .or_else(|| tpl.map(|t| t.name.clone()))
                    .unwrap_or_else(|| k.clone()),
                layer: entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(0) as u32,
                names: def
                    .map(|d| d.names.clone())
                    .or_else(|| tpl.map(tpl_elements))
                    .unwrap_or_default(),
                side_tree_template,
            }
        })
        .collect();
    let items = owned_items
        .iter()
        .map(|it| sim_rules::dao::side_tree::ItemEntryView {
            id: it.id.clone(),
            name: it.name.clone().unwrap_or_default(),
            kind: it.kind.clone().unwrap_or_default(),
            named: it.named.clone(),
            base: it.base.clone().unwrap_or_default(),
            family: it.family_id.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0).max(0) as u32,
            side_tree_template: it
                .extras
                .get("side_tree_template")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            destroyed: it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null()),
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consigned: it.consigned.unwrap_or(false),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    let lc = LinhCan::from_person(person);
    (techs, items, slotted_tech_keys_with_gd(person, gd, &lc))
}

pub(crate) fn parse_side_tree_ranks(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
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

pub(super) fn merge_effects(dst: &mut Vec<String>, src: &[String]) {
    for raw in src {
        let base = sim_rules::dao::base_effect_name(raw);
        if !base.is_empty()
            && !dst
                .iter()
                .any(|x| sim_rules::dao::base_effect_name(x) == base)
        {
            dst.push(raw.clone());
        }
    }
}

pub(super) const SCOPE_TO_ENGINE: &[(&str, &str)] = &[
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

pub(super) fn collect_tree_and_mastery_mods(
    person: &PersonRecord,
    gd: &GameData,
    root: &sim_rules::dao::RootState,
    open_nodes: &[u32],
    graph_ref: Option<&sim_rules::dao::tree::DaoDoGraph>,
    mi_ref: Option<&sim_rules::dao::mastery::MasteryIndex>,
    held_effects: &mut Vec<String>,
) -> (
    Vec<sim_rules::character::stat_sheet::ModSource>,
    Vec<sim_rules::character::stat_sheet::ModSource>,
) {
    use sim_rules::character::stat_sheet::{ModKind, ModSource};
    let mut dao_do_mods = Vec::new();
    let mut mastery_mods = Vec::new();
    let Some(g) = graph_ref else {
        return (dao_do_mods, mastery_mods);
    };
    if !open_nodes.is_empty() {
        dao_do_mods = g
            .collect_mods(open_nodes, root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect();
        merge_effects(held_effects, &g.held_effects(open_nodes));
    }
    if let Some(mi) = mi_ref {
        let active = extract_masteries(person);
        if !active.is_empty() {
            merge_effects(held_effects, &mi.held_effects(&active));
            mastery_mods = mi
                .collect_mods(g, open_nodes, &active, root, gd)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
                .collect();
        }
    }
    (dao_do_mods, mastery_mods)
}

pub(super) fn character_mod_keys(gd: &GameData) -> Vec<String> {
    let mut out = Vec::new();
    for sec in ["passive", "static"] {
        match gd.combat_engine.character_mods.get(sec) {
            Some(DataVal::Map(map)) => {
                for k in map.keys() {
                    if !out.iter().any(|x: &String| x == k) {
                        out.push(k.clone());
                    }
                }
            }
            Some(DataVal::List(list)) => {
                for v in list {
                    if let Some(k) = v.as_str()
                        && !out.iter().any(|x: &String| x == k)
                    {
                        out.push(k.to_owned());
                    }
                }
            }
            _ => {}
        }
    }
    if out.is_empty() {
        out.extend(gd.combat_engine.mod_keys.iter().cloned());
    }
    out
}

pub(super) fn weapon_element_art_override(
    gd: &GameData,
    it: &ItemRecord,
    art_id: &str,
) -> Option<Value> {
    let raw_el = it.element.as_deref()?.trim().to_ascii_lowercase();
    if raw_el.is_empty() {
        return None;
    }
    let eng_el = SCOPE_TO_ENGINE
        .iter()
        .find(|(vi, _)| *vi == raw_el.as_str())
        .map_or(raw_el.as_str(), |(_, eng)| *eng);
    if !is_combat_element(eng_el) {
        return None;
    }
    let art_def = gd.combat_arts.get_by_key(art_id)?;
    let mut ov = serde_json::Map::new();
    if art_def.element.is_empty() {
        ov.insert("element".to_owned(), json!(eng_el));
    } else if art_def.element != eng_el {
        let mut extras: Vec<String> = art_def
            .fields
            .get("extra_elements")
            .and_then(DataVal::as_list)
            .map(|list| {
                list.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        if !extras.iter().any(|e| e == eng_el) {
            extras.push(eng_el.to_owned());
        }
        ov.insert("extra_elements".to_owned(), json!(extras));
    }
    let mut tags = art_def.tags.clone();
    if !tags.iter().any(|t| t == eng_el) {
        tags.push(eng_el.to_owned());
        ov.insert("tags".to_owned(), json!(tags));
    }
    (!ov.is_empty()).then_some(Value::Object(ov))
}
