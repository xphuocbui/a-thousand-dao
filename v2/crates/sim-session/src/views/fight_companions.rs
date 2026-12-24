//! Companion compilation helpers for `fight_compile.rs` (v1 `FighterCompiler::compile_companions` parity).

use serde_json::{Value, json};
use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::beasts::{BeastRecordView, loyalty_min_for};
use sim_rules::cultivation::ladder;
use sim_rules::dao::capability_param_f64;
use sim_rules::dao::person_capabilities;
use sim_state::WorldDb;

/// Builds `companions` JSON entries with real `c`, `dtype`, `cd`, `tags`, and `comp_id`
/// so `sim-combat` deals real companion damage with loyalty, +1 realm cap, and diminishing returns.
#[must_use]
pub(super) fn collect_companions_json(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
) -> Vec<Value> {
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

    let mut loyal_beasts: Vec<&PersonRecord> = Vec::new();
    for &bid in db.living() {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.is_beast || !b.alive || b.owner_id.as_deref() != Some(person.id.as_str()) {
            continue;
        }
        if !b.hatched.unwrap_or(true) || !b.active_in_combat.unwrap_or(true) {
            continue;
        }
        let loy = b
            .extras
            .get("loyalty")
            .and_then(Value::as_f64)
            .unwrap_or(80.0);
        let bview = BeastRecordView {
            id: b.id.clone(),
            name: b.name.clone(),
            realm_index: b.realm_index,
            loyalty: loy,
            alive: b.alive,
            hatched: b.hatched.unwrap_or(true),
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
            let nx = x
                .extras
                .get("is_natal")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let ny = y
                .extras
                .get("is_natal")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            ny.cmp(&nx).then_with(|| x.id.cmp(&y.id))
        });
        kept_plus_one = Some(plus_ones[0].id.clone());
    }

    struct Eligible<'a> {
        rec: &'a PersonRecord,
        is_natal: bool,
        c_raw: f64,
        has_explicit: bool,
        natal_pct: f64,
    }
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
        let is_natal = b
            .extras
            .get("is_natal")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let natal_pct = b
            .extras
            .get("natal_bond_pct")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let loy = b
            .extras
            .get("loyalty")
            .and_then(Value::as_f64)
            .unwrap_or(80.0);
        let loy_mult = 0.85 + 0.15 * gmath::clamp_f64((loy - 30.0) / 70.0, 0.0, 1.0);
        let injured = b
            .extras
            .get("injured_seasons")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0;
        let inj_mult = if injured { inj_mult_cfg } else { 1.0 };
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
            natal_pct,
        });
    }
    eligible.sort_by(|x, y| {
        y.is_natal
            .cmp(&x.is_natal)
            .then_with(|| y.c_raw.total_cmp(&x.c_raw))
            .then_with(|| x.rec.id.cmp(&y.rec.id))
    });

    let mut comps = Vec::new();
    for (idx, ent) in eligible.iter().enumerate() {
        let dr_mult = if ent.has_explicit {
            1.0
        } else {
            mb_mults.get(idx).copied().unwrap_or(mb_floor)
        };
        let c_comp = ent.c_raw * dr_mult;
        let cd = basic_cd / (1.0 + ent.natal_pct / 100.0).max(0.01);
        let dtype = ent
            .rec
            .extras
            .get("combat_dtype")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or("phys");
        let comp_id = format!("beast:{}", ent.rec.id);
        let mut tags = vec!["companion".to_owned(), "beast".to_owned()];
        if let Some(arr) = ent.rec.extras.get("tags").and_then(Value::as_array) {
            for tv in arr {
                if let Some(ts) = tv.as_str().filter(|s| !s.is_empty())
                    && !tags.iter().any(|x| x == ts)
                {
                    tags.push(ts.to_owned());
                }
            }
        }
        if !tags.iter().any(|x| x == &comp_id) {
            tags.push(comp_id.clone());
        }
        comps.push(json!({
            "c": c_comp,
            "dtype": dtype,
            "cd": cd,
            "tags": tags,
            "comp_id": comp_id,
            "comp_name": ent.rec.name,
            "comp_kind": "beast",
            "count": 1,
            "share_dr_applied": true,
        }));
    }

    // Active spirit insect colonies (`linh_trung`).
    let insect_share_base = cfg_f(i_cfg, "swarm_base_share", 0.25);
    let insect_pop_ref = cfg_f(i_cfg, "swarm_pop_ref", 40.0).max(1.0);
    if let Some(arr) = person.insect_colonies.as_ref().and_then(Value::as_array) {
        for c in arr {
            let deployed = c
                .get("deployed")
                .or_else(|| c.get("active"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let dormant = c.get("dormant").and_then(Value::as_bool).unwrap_or(false);
            if !deployed || dormant {
                continue;
            }
            let pop = c
                .get("population")
                .or_else(|| c.get("count"))
                .and_then(Value::as_u64)
                .unwrap_or(10) as f64;
            if pop <= 0.0 {
                continue;
            }
            let id = c.get("id").and_then(Value::as_str).unwrap_or("swarm");
            let r_i = c
                .get("realm_index")
                .and_then(Value::as_i64)
                .unwrap_or(0)
                .clamp(0, (u_table.len().saturating_sub(1)) as i64) as usize;
            let u_ratio = u_table[r_i] / u_owner;
            let c_swarm = (u_ratio * insect_share_base * (pop / insect_pop_ref).sqrt()).max(0.05);
            let comp_id = format!("insect:{id}");
            comps.push(json!({
                "c": c_swarm,
                "dtype": c.get("dtype").and_then(Value::as_str).unwrap_or("phys"),
                "cd": basic_cd,
                "tags": ["companion", "insect", "swarm", comp_id],
                "comp_id": comp_id,
                "comp_name": c.get("species").and_then(Value::as_str).unwrap_or("swarm"),
                "comp_kind": "insect",
                "count": pop as u64,
                "share_dr_applied": true,
            }));
        }
    }
    comps
}

fn u_table_from_gd(gd: &GameData) -> Vec<f64> {
    if !gd.combat_engine.u.is_empty() {
        gd.combat_engine.u.clone()
    } else {
        vec![10.0, 40.0, 160.0, 640.0, 2560.0]
    }
}

fn cfg_f(cfg: &sim_core::OrdMap<String, DataVal>, key: &str, default: f64) -> f64 {
    cfg.get(&key.to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

pub(super) fn slotted_tech_keys(person: &PersonRecord) -> Vec<String> {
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

pub(super) fn build_side_tree_views(
    person: &PersonRecord,
    owned_items: &[sim_data::ItemRecord],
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
            sim_rules::dao::side_tree::TechEntryView {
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
        .map(|it| sim_rules::dao::side_tree::ItemEntryView {
            id: it.id.clone(),
            name: it.name.clone().unwrap_or_default(),
            kind: it.kind.clone().unwrap_or_default(),
            named: it.named.clone(),
            base: it.base.clone().unwrap_or_default(),
            family: it.family_id.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0).max(0) as u32,
            side_tree_template: None,
            destroyed: it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null()),
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    (techs, items, slotted_tech_keys(person))
}

pub(super) fn parse_side_tree_ranks(
    person: &PersonRecord,
) -> sim_core::OrdMap<String, sim_core::OrdMap<String, u32>> {
    let mut out = sim_core::OrdMap::new();
    let Some(obj) = person.side_tree_ranks.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (tid, nv) in obj {
        let Some(nodes) = nv.as_object() else {
            continue;
        };
        let mut inner = sim_core::OrdMap::new();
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
        let active = crate::views::extract_masteries(person);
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

pub(super) fn collect_side_tree_mods(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[sim_data::ItemRecord],
    equipped_ids: &[String],
    eq_cfg: &sim_rules::items::EquipConfig,
    pre_sheet: &sim_rules::character::stat_sheet::StatSheet,
) -> (
    Vec<sim_rules::character::stat_sheet::ModSource>,
    Vec<sim_rules::character::stat_sheet::ModSource>,
) {
    use sim_core::OrdMap;
    use sim_rules::character::stat_sheet::{ModKind, ModSource};
    use sim_rules::dao::side_tree::{LoadoutView, collect_mods as side_tree_collect_mods};
    use sim_rules::items::{ControlOptions, controlled as controlled_items};
    let side_ranks = parse_side_tree_ranks(person);
    if side_ranks.is_empty() {
        return (Vec::new(), Vec::new());
    }
    let (tech_views, item_views, slotted_cp) = build_side_tree_views(person, owned_items);
    let base_tt = sim_rules::character::rules::than_thuc(person, gd, pre_sheet).total;
    let pre_ctrl = controlled_items(
        person,
        gd,
        owned_items,
        equipped_ids,
        &ControlOptions {
            base_than_thuc: base_tt,
            extra_artifact_slots: gmath::floori(pre_sheet.total("artifact_slots")),
            single_artifact: pre_sheet.has_flag("single_artifact"),
            cfg: eq_cfg,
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

pub(super) fn character_mod_keys(gd: &GameData) -> Vec<String> {
    let mut out = Vec::new();
    for sec in ["passive", "static"] {
        if let Some(map) = gd
            .combat_engine
            .character_mods
            .get(&sec.to_owned())
            .and_then(DataVal::as_map)
        {
            for k in map.keys() {
                if !out.iter().any(|x: &String| x == k) {
                    out.push(k.clone());
                }
            }
        }
    }
    if out.is_empty() {
        out.extend(gd.combat_engine.mod_keys.iter().cloned());
    }
    out
}

pub(super) fn weapon_element_art_override(
    gd: &GameData,
    it: &sim_data::ItemRecord,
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
    let art_def = gd.combat_arts.get_by_key(art_id)?;
    let mut ov = serde_json::Map::new();
    if art_def.element.is_empty() {
        ov.insert("element".to_owned(), json!(eng_el));
    } else if art_def.element != eng_el {
        ov.insert("extra_elements".to_owned(), json!([eng_el]));
    }
    let mut tags = art_def.tags.clone();
    if !tags.iter().any(|t| t == eng_el) {
        tags.push(eng_el.to_owned());
        ov.insert("tags".to_owned(), json!(tags));
    }
    (!ov.is_empty()).then_some(Value::Object(ov))
}

pub(super) fn push_lib_art(
    gd: &GameData,
    aid: &str,
    common: bool,
    cap: usize,
    seen: &mut Vec<String>,
    arts: &mut Vec<Value>,
    extra: Option<Value>,
) {
    if arts.len() >= cap
        || gd.combat_arts.get_by_key(aid).is_none()
        || seen.iter().any(|x| x == aid)
    {
        return;
    }
    seen.push(aid.to_owned());
    let mut obj = serde_json::Map::new();
    obj.insert("lib".to_owned(), json!(aid));
    if common {
        obj.insert("is_common_rolled".to_owned(), json!(true));
    }
    if let Some(Value::Object(ex)) = extra {
        for (k, v) in ex {
            obj.insert(k, v);
        }
    }
    arts.push(Value::Object(obj));
}
