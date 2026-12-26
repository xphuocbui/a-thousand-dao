//! Shared `CongPhap` def builder, `thien_phu` roller, starter purse, and gate-fate helpers
//! extracted from `worldgen_cast_builds.rs` to keep both files `<= 780` LOC.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, gmath};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, ThienPhuRecord,
};
use sim_data::{
    CongPhapTemplateDef, DataVal, GameData, HistoryPersonDef, ItemRecord, NamedItemDef,
    PersonRecord,
};
use sim_rules::items::slots::EquipConfig;
use sim_state::WorldDb;
use sim_world::build_gen::person_has_capability;
use sim_world::economy::data_val_to_json;

use super::super::worldgen_npc_builds::root_state_of;

/// Extracts a string ID from a `DataVal` that is either a bare string or an object with `"id"`.
pub(crate) fn extract_dv_id(v: &DataVal) -> Option<String> {
    v.as_str()
        .or_else(|| v.get("id").and_then(DataVal::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Returns `true` when `ndef` is explicitly unique OR `grade + rarity_offset >= unique_rarity_min`
/// (matching v1 `item_factory.gd:793-799`).
pub(crate) fn is_unique_named(gd: &GameData, ndef: &NamedItemDef) -> bool {
    if ndef.unique {
        return true;
    }
    let cfg = &gd.items_artifacts.named;
    let offset = cfg
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let min_r = cfg
        .get("unique_rarity_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    i64::from(ndef.grade) + offset >= min_r
}

/// Returns `true` when `ndef` may be instantiated in `db` at `current_year`
/// (matching v1 `item_factory.gd:1585-1603`).
pub(crate) fn is_named_item_available(
    gd: &GameData,
    db: &WorldDb,
    ndef: &NamedItemDef,
    current_year: i64,
) -> bool {
    if !is_unique_named(gd, ndef) {
        return true;
    }
    let wait = gd
        .items_artifacts
        .named
        .get("unique_return_years")
        .and_then(DataVal::as_i64)
        .unwrap_or(50);
    let nid = ndef.id.as_str();
    let leg_k = ndef.legendary_key.as_str();
    for (_, it) in db.items.iter() {
        let matched = it.named.as_deref() == Some(nid)
            || it.template_id.as_deref() == Some(nid)
            || (!leg_k.is_empty()
                && (it.named.as_deref() == Some(leg_k)
                    || it.template_id.as_deref() == Some(leg_k)));
        if matched {
            let Some(dy) = it.extras.get("destroyed_year").and_then(Value::as_i64) else {
                return false;
            };
            if current_year - dy < wait {
                return false;
            }
        }
    }
    true
}

/// Builds a canonical named-artifact [`ItemRecord`] with scaled `attack`/`defense`,
/// `named = Some(ndef.id)`, string-ID `arts`/`reserve_arts`/`wards`, `effects`, `rarity`, `value`,
/// and `v_q0` (matching v1 `item_factory.gd:760-788`).
pub(crate) fn build_named_item_record(
    gd: &GameData,
    iid: ItemId,
    ndef: &NamedItemDef,
    tier: i64,
    owner_id: Option<String>,
    lost: bool,
    mut extras: OrdMap<String, Value>,
) -> ItemRecord {
    let tier_idx = tier.clamp(0, 4);
    let grade_i64 = i64::from(ndef.grade);
    let offset = gd
        .items_artifacts
        .named
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let base_dv = gd
        .items_artifacts
        .bases
        .iter()
        .find(|b| b.get("id").and_then(DataVal::as_str) == Some(ndef.base.as_str()));
    let grade_dv = gd
        .items_artifacts
        .grades
        .iter()
        .find(|g| g.get("rank").and_then(DataVal::as_i64) == Some(grade_i64));
    let tier_dv = gd.items_artifacts.tiers.get(tier_idx as usize);
    let g_pm = grade_dv
        .and_then(|g| g.get("power_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let g_vm = grade_dv
        .and_then(|g| g.get("value_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let t_ps = tier_dv
        .and_then(|t| t.get("power_scale"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let t_vs = tier_dv
        .and_then(|t| t.get("value_scale"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let scale = g_pm * t_ps;
    let base_atk = base_dv
        .and_then(|b| b.get("attack"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let base_def = base_dv
        .and_then(|b| b.get("defense"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let base_val = base_dv
        .and_then(|b| b.get("base_value"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let val = (base_val * g_vm * t_vs + 0.5).floor().max(1.0);
    if !ndef.lore.is_empty() && !extras.contains_key("lore") {
        extras.insert("lore".to_owned(), Value::String(ndef.lore.clone()));
    }
    let modifiers = (!ndef.modifiers.is_empty()).then(|| {
        Value::Array(
            ndef.modifiers
                .iter()
                .map(|m| json!({"key": m.key, "value": m.value, "scope": m.scope}))
                .collect(),
        )
    });
    let arts_list: Vec<Value> = ndef
        .arts
        .iter()
        .filter_map(extract_dv_id)
        .map(Value::String)
        .collect();
    let reserve_list: Vec<Value> = ndef
        .reserve_arts
        .iter()
        .filter_map(extract_dv_id)
        .map(Value::String)
        .collect();
    let wards_list: Vec<Value> = ndef
        .wards
        .iter()
        .filter(|w| !w.id.is_empty())
        .map(|w| Value::String(w.id.clone()))
        .collect();
    let effects = (!ndef.effects.is_empty())
        .then(|| Value::Array(ndef.effects.iter().map(data_val_to_json).collect()));
    ItemRecord {
        id: iid.to_string(),
        template_id: Some(ndef.id.clone()),
        owner_id,
        kind: Some("artifact".to_owned()),
        name: Some(ndef.name.clone()),
        named: Some(ndef.id.clone()),
        unique: is_unique_named(gd, ndef).then_some(true),
        lost: lost.then_some(true),
        base: (!ndef.base.is_empty()).then(|| ndef.base.clone()),
        element: (!ndef.element.is_empty()).then(|| ndef.element.clone()),
        attack: Some(base_atk * scale),
        defense: Some(base_def * scale),
        modifiers,
        effects,
        arts: (!arts_list.is_empty()).then_some(Value::Array(arts_list)),
        reserve_arts: (!reserve_list.is_empty()).then_some(Value::Array(reserve_list)),
        wards: (!wards_list.is_empty()).then_some(Value::Array(wards_list)),
        tier: Some(tier_idx),
        grade: Some(grade_i64),
        rarity: Some((grade_i64 + offset).clamp(1, 5)),
        value: Some(val),
        v_q0: Some(val),
        qty: Some(1.0),
        extras,
        ..ItemRecord::default()
    }
}

/// Builds a materialized [`PersonTechDefRecord`] from a [`CongPhapTemplateDef`] so
/// `cong_phap_progress::add_mastery`, `technique_entry`, and `fight_compile` all work identically to v1.
pub(crate) fn build_tech_def_from_template(
    gd: &GameData,
    tpl: &CongPhapTemplateDef,
    adapted_copy: bool,
) -> PersonTechDefRecord {
    let names = tpl
        .names
        .as_list()
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let layers = tpl.layers.as_i64().unwrap_or(6).max(1);
    let abilities = tpl
        .abilities
        .iter()
        .filter_map(|ab| {
            let aid = ab.get("ability_id").and_then(DataVal::as_str)?.to_owned();
            let ul = ab
                .get("unlock_layer")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            Some(ItemAbilityEntry {
                ability_id: aid,
                unlock_layer: ul,
            })
        })
        .collect();
    let bonuses = tpl
        .bonuses
        .iter()
        .filter_map(|bn| {
            let stat = bn.get("stat").and_then(DataVal::as_str)?.to_owned();
            let value = bn.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            Some(ItemBonusEntry { stat, value })
        })
        .collect();
    let passives =
        (!tpl.passives.is_empty()).then(|| tpl.passives.iter().map(data_val_to_json).collect());
    let tier_name = gd
        .items_cong_phap
        .tiers
        .get(tpl.tier as usize)
        .and_then(|t| t.get("name").and_then(DataVal::as_str))
        .unwrap_or("")
        .to_owned();
    let origin = tpl
        .origin
        .as_str()
        .filter(|s| !s.is_empty())
        .unwrap_or("authored")
        .to_owned();
    PersonTechDefRecord {
        tech_id: tpl.id.clone(),
        name: tpl.name.clone(),
        tier: i64::from(tpl.tier),
        tier_name,
        tech_kind: tpl.tech_kind.clone(),
        layers,
        names,
        origin,
        adapted_copy,
        abilities,
        bonuses,
        effects: tpl.effects.iter().map(data_val_to_json).collect(),
        passives,
        seal_clusters: tpl.seal_clusters.iter().map(data_val_to_json).collect(),
    }
}

/// Rolls the canonical `thien_phu` innate talents by iterating `character_attributes.json:thien_phu`
/// (`RC05-P3-11`; falls back to the 6 v1 keys when the list is empty).
pub(crate) fn roll_thien_phu_6(gd: &GameData, rng: &mut GodotPcg32) -> ThienPhuRecord {
    let roll_cfg = gd.character_attributes.sections.get("roll");
    let mean = roll_cfg
        .and_then(|r| r.get("mean").and_then(DataVal::as_f64))
        .unwrap_or(45.0) as f32;
    let sd = roll_cfg
        .and_then(|r| r.get("sd").and_then(DataVal::as_f64))
        .unwrap_or(16.0) as f32;
    let min_v = roll_cfg
        .and_then(|r| r.get("min").and_then(DataVal::as_f64))
        .unwrap_or(1.0);
    let max_v = roll_cfg
        .and_then(|r| r.get("max").and_then(DataVal::as_f64))
        .unwrap_or(100.0);
    let mut draw = || f64::from(rng.randfn(mean, sd)).round().clamp(min_v, max_v);
    let mut tp = ThienPhuRecord::default();
    let mut set_stat = |id: &str| {
        let v = draw();
        match id {
            "ngo_tinh" => tp.ngo_tinh = v,
            "can_cot" => tp.can_cot = v,
            "than_hon" => tp.than_hon = v,
            "khi_van" => tp.khi_van = v,
            "dao_tam" => tp.dao_tam = v,
            "mi_luc" => tp.mi_luc = v,
            _ => {}
        }
    };
    if let Some(defs) = gd
        .character_attributes
        .sections
        .get("thien_phu")
        .and_then(DataVal::as_list)
        .filter(|l| !l.is_empty())
    {
        for d in defs {
            if let Some(id) = d.get("id").and_then(DataVal::as_str) {
                set_stat(id);
            }
        }
    } else {
        for id in [
            "ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc",
        ] {
            set_stat(id);
        }
    }
    tp
}

/// Computes a starter purse from `economy.json:money.{reserve_by_realm, purse_start}`.
pub(crate) fn starter_purse_for_realm(gd: &GameData, realm_idx: i64, rng: &mut GodotPcg32) -> f64 {
    let idx = realm_idx.clamp(0, 4) as usize;
    let money = gd.economy.sections.get("money");
    let reserve = money
        .and_then(|m| m.get("reserve_by_realm"))
        .and_then(DataVal::as_list)
        .and_then(|arr| arr.get(idx))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| [20.0, 160.0, 1_200.0, 8_000.0, 60_000.0][idx]);
    let (lo, hi) = money
        .and_then(|m| m.get("purse_start"))
        .and_then(DataVal::as_list)
        .filter(|arr| arr.len() >= 2)
        .map_or((0.5, 1.5), |arr| {
            let a = arr[0].as_f64().unwrap_or(0.5);
            let b = arr[1].as_f64().unwrap_or(1.5).max(a);
            (a, b)
        });
    let mult = lo + f64::from(rng.randf()) * (hi - lo);
    (reserve * mult * 100.0).round() / 100.0
}

pub(super) fn authored_gate_fate(hp: &HistoryPersonDef, realm_idx: i64) -> Option<bool> {
    let raw = hp.extra.get("fates")?;
    let val = match raw {
        DataVal::Map(m) => m.get(&realm_idx.to_string())?,
        DataVal::List(l) => l.get(usize::try_from(realm_idx).ok()?)?,
        _ => return None,
    };
    if let Some(b) = val.as_bool() {
        return Some(b);
    }
    match val.as_str()?.trim().to_ascii_lowercase().as_str() {
        "will" => Some(true),
        "won't" | "wont" => Some(false),
        _ => None,
    }
}

pub(crate) fn realm_climb_years(gd: &GameData, realm_idx: i64) -> f64 {
    let spy = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|s| s.get("seasons_per_year"))
        .and_then(DataVal::as_f64)
        .unwrap_or(4.0)
        .max(1.0);
    let raw_ns = gd
        .world_generation
        .sections
        .get("tick")
        .and_then(|t| t.get("npc_cultivation_seasons_per_stage"));
    let ns = match raw_ns {
        Some(DataVal::List(l)) if !l.is_empty() => l
            .get((realm_idx.max(0) as usize).min(l.len() - 1))
            .and_then(DataVal::as_f64)
            .unwrap_or(14.0),
        Some(v) => v.as_f64().unwrap_or(14.0),
        None => 14.0,
    }
    .max(1.0);
    (ns * 3.0) / spy
}

pub(crate) fn way_matches_element(req: &DataVal, el: &str) -> bool {
    match req {
        DataVal::Null => true,
        DataVal::Map(m) => match m.get("elements") {
            Some(DataVal::List(l)) => l.iter().any(|v| v.as_str() == Some(el)),
            Some(DataVal::Map(em)) => em.contains_key(el),
            None => m.get("elements_any").is_none_or(|any| match any {
                DataVal::List(l) => l.iter().any(|v| v.as_str() == Some(el)),
                DataVal::Map(em) => em.contains_key(el),
                _ => true,
            }),
            _ => false,
        },
        _ => false,
    }
}

/// Reserves `min(c_dao, floor(share * pts))` for abstract Dao way ONLY when `ways_unlocked` is
/// non-empty and `way_nodes_open` is empty (`dao_way.gd:3292`, `RC505-P1-18`, `RC14-5B-08`).
pub(crate) fn npc_point_split_map_points(gd: &GameData, rec: &PersonRecord, total_pts: i64) -> i64 {
    let has_ways = rec
        .ways_unlocked
        .as_ref()
        .and_then(Value::as_array)
        .is_some_and(|a| !a.is_empty());
    let has_open_way_nodes = rec.way_nodes_open.as_ref().is_some_and(|v| match v {
        Value::Object(m) => m
            .values()
            .any(|arr| arr.as_array().is_some_and(|a| !a.is_empty())),
        Value::Array(a) => !a.is_empty(),
        _ => false,
    });
    if has_ways && !has_open_way_nodes && total_pts > 0 {
        let c_cost = i64::from(gd.dao_constants.dao_node_cost.max(1));
        let n_count = i64::from(gd.dao_constants.dao_node_count.max(2));
        let c_dao = (n_count - 1) * c_cost;
        let share = if gd.dao_constants.npc_dao_share > 0.0 {
            gd.dao_constants.npc_dao_share.clamp(0.0, 0.99)
        } else {
            0.25
        };
        let p_npc = ((total_pts as f64) * share).floor().min(c_dao as f64) as i64;
        (total_pts - p_npc).max(1)
    } else {
        total_pts
    }
}

/// Computes extra artifact slot cap including divine-sense slots and Capabilities #2 (`+1`, `+20%`
/// divine sense), #3 (`+1`), and #17 (`-1`) (`RC14-5B-34`).
pub(crate) fn extra_slot_cap(gd: &GameData, p: &PersonRecord, eq_cfg: &EquipConfig) -> i64 {
    let r_idx = p.realm_index.max(0) as usize;
    let realm_extra = eq_cfg
        .extra_slots_by_realm
        .get(r_idx.min(eq_cfg.extra_slots_by_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(2);
    let ds_ref = eq_cfg
        .ds_ref_by_realm
        .get(r_idx.min(eq_cfg.ds_ref_by_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(1.0);
    let than_hon = p.thien_phu.as_ref().map_or(45.0, |tp| tp.than_hon);
    let tt_mult = gd
        .realms
        .iter()
        .nth(r_idx)
        .map_or(1.0, |(_, _, r)| r.than_thuc_mult.max(0.1));
    let has_cap2 = person_has_capability(p, 2);
    let tt_cap2 = if has_cap2 {
        1.0 + sim_rules::dao::capability_param_f64(gd, 2, "than_thuc_pct", 20.0) / 100.0
    } else {
        1.0
    };
    let ds = than_hon * tt_mult * tt_cap2;
    let sense_step = eq_cfg.artifact_slot_sense_step * ds_ref;
    let sense_slots = if sense_step > 0.0 {
        gmath::floori(ds / sense_step + 1e-9).max(0)
    } else {
        0
    };
    let cap2_slots = if has_cap2 {
        sim_rules::dao::capability_param_f64(gd, 2, "slots", 1.0) as i64
    } else {
        0
    };
    let cap3_slots = if person_has_capability(p, 3) {
        sim_rules::dao::capability_param_f64(gd, 3, "slots", 1.0) as i64
    } else {
        0
    };
    let cap17_slots = if person_has_capability(p, 17) {
        sim_rules::dao::capability_param_f64(gd, 17, "bonus_slots", -1.0) as i64
    } else {
        0
    };
    (realm_extra + sense_slots + cap2_slots + cap3_slots + cap17_slots).max(0)
}

/// Attunes the highest-priority equipped non-0/0 artifact as Natal Treasure for living Core
/// Formation+ (`realm_index >= 2`) NPCs (`build_generator.gd:3345-3447`).
pub(crate) fn attune_npc_natal(
    rec: &mut PersonRecord,
    gd: &GameData,
    db: &WorldDb,
    eq_cfg: &EquipConfig,
    now_season: i64,
) {
    if !rec.alive || rec.is_player || rec.is_beast || rec.realm_index < 2 {
        return;
    }
    let Some(eq_arr) = rec.equipped.as_ref().and_then(Value::as_array) else {
        return;
    };
    if eq_arr.is_empty() {
        return;
    }
    type NatalKey = (i64, i64, i64, i64, i64, usize);
    let mut best: Option<(NatalKey, String)> = None;
    for (eq_idx, raw) in eq_arr.iter().enumerate() {
        let Some(iid_s) = raw.as_str() else {
            continue;
        };
        let Some(iid) = iid_s.parse::<ItemId>().ok() else {
            continue;
        };
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.kind.as_deref() != Some("artifact") {
            continue;
        }
        let atk = it.attack.unwrap_or(0.0);
        let def = it.defense.unwrap_or(0.0);
        if atk <= 0.0 && def <= 0.0 {
            continue;
        }
        let cat = if it.unique == Some(true) {
            2
        } else if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            1
        } else {
            0
        };
        let is_weapon = i64::from(it.base.as_deref().is_some_and(|b| {
            eq_cfg
                .base_roles
                .get(b)
                .is_some_and(|rs| rs.iter().any(|r| r == "weapon" || r == "attack"))
        }));
        let tier = it.tier.unwrap_or(0);
        let grade = it.grade.unwrap_or(0);
        let stat_key = if cat == 0 {
            ((atk + def) * 100.0).round() as i64
        } else {
            0
        };
        let rank_key = (cat, is_weapon, tier, grade, stat_key, usize::MAX - eq_idx);
        if best.as_ref().is_none_or(|(bk, _)| rank_key > *bk) {
            best = Some((rank_key, iid_s.to_owned()));
        }
    }
    let Some((_, target_id)) = best else {
        return;
    };
    let wg_nb = gd.world_generation.sections.get("npc_builds");
    let frac = wg_nb
        .and_then(|c| c.get("natal_tenure_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.50);
    let cf_min_age = gd
        .world_generation
        .sections
        .get("people")
        .and_then(|p| p.get("age_min_by_realm"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(2))
        .and_then(DataVal::as_f64)
        .unwrap_or(80.0);
    let spy = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|c| c.get("seasons_per_year"))
        .and_then(DataVal::as_f64)
        .unwrap_or(4.0)
        .max(1.0);
    let tenure = (frac * (rec.age - cf_min_age).max(0.0) * spy).floor() as i64;
    let mult = if person_has_capability(rec, 3) { 2 } else { 1 };
    rec.natal_item_id = Some(target_id);
    rec.natal_seasons = Some(0.0);
    rec.natal_paused = Some(false);
    rec.natal_anchor_season = Some(now_season);
    rec.natal_base_seasons = Some((tenure * mult).max(0));
}

/// Populates `talisman_pouch` for eligible living NPCs (`phu_luc >= 1` or `talisman_maker` trait)
/// matching `build_generator.gd:6090-6186`.
pub(crate) fn populate_npc_talisman_pouch(
    rec: &mut PersonRecord,
    gd: &GameData,
    db: &mut WorldDb,
    seed: u64,
) {
    if !rec.alive || rec.is_player || rec.is_beast || gd.crafting_talismans.talismans.is_empty() {
        return;
    }
    let phu_luc_lv = rec
        .skills
        .as_ref()
        .and_then(|sk| sk.get("phu_luc"))
        .map_or(0, |e| e.level);
    let has_tm = rec.npc_traits.as_ref().is_some_and(|nt| {
        nt.calling.as_deref() == Some("talisman_maker")
            || nt.personality.iter().any(|x| x == "talisman_maker")
            || nt.path.iter().any(|x| x == "talisman_maker")
            || nt.gained.iter().any(|g| g.id == "talisman_maker")
    });
    if phu_luc_lv < 1 && !has_tm {
        return;
    }
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let r = rec.realm_index.clamp(0, max_r);
    let n_templates = if r <= 1 { 1usize } else { 2usize };
    let lower_chance = gd
        .world_generation
        .sections
        .get("npc_builds")
        .and_then(|c| c.get("talisman_lower_tier_chance"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.35)
        .clamp(0.0, 1.0);
    let pouch_qty = (1 + phu_luc_lv / 3).clamp(1, 3);
    let root = root_state_of(rec.linh_can.as_ref());
    let has_el_purity = |el: &str| -> bool {
        if el.is_empty() {
            return true;
        }
        root.elements.get(el).copied().unwrap_or(0.0) > 0.0
            || root.variants.get(el).copied().unwrap_or(0.0) > 0.0
            || root.road.get(el).copied().unwrap_or(0.0) > 0.0
    };
    let mut pool: Vec<&sim_data::TalismanDef> = gd
        .crafting_talismans
        .talismans
        .iter()
        .filter_map(|(_, _, t)| {
            if t.id.is_empty()
                || t.id == "pha_canh"
                || t.category == "breakthrough"
                || t.fields
                    .get("requires_pattern")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false)
                || t.fields
                    .get("is_phu_bao")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false)
            {
                return None;
            }
            let dual = t
                .fields
                .get("dual_use_combat")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            if t.category != "slotted_combat" && t.category != "fight_prep" && !dual {
                return None;
            }
            let fixed_mode = t
                .fields
                .get("tier_mode")
                .and_then(DataVal::as_str)
                .is_some_and(|m| m == "fixed");
            if fixed_mode
                && t.fields
                    .get("fixed_tier")
                    .and_then(DataVal::as_i64)
                    .is_some_and(|ft| ft > r)
            {
                return None;
            }
            if !has_el_purity(&t.element) {
                return None;
            }
            Some(t)
        })
        .collect();
    if pool.is_empty() {
        return;
    }
    let val_scale: Vec<f64> = gd
        .crafting_talismans
        .config
        .get("talisman_value_scale")
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| vec![1.0, 6.0, 35.0, 200.0, 1200.0]);
    let mut rng = GodotPcg32::keyed_str(&format!("{seed}:npc_talisman:{}:{r}", rec.id));
    let mut pouch_ids: Vec<Value> = Vec::with_capacity(n_templates);
    for _ in 0..n_templates {
        if pool.is_empty() {
            break;
        }
        let idx = rng.rand_bounded(pool.len() as u32) as usize;
        let picked = pool.remove(idx);
        if picked.use_kind == "prep_offense" || picked.use_kind == "prep_defense" {
            let u = picked.use_kind.as_str();
            pool.retain(|x| x.use_kind != u);
        }
        let drop_tier = i64::from(r > 0 && f64::from(rng.randf()) < lower_chance);
        let pouch_tier = (r - drop_tier).clamp(0, r);
        let base_val = picked
            .fields
            .get("base_value")
            .and_then(DataVal::as_f64)
            .unwrap_or(10.0);
        let mult = val_scale
            .get((pouch_tier as usize).min(val_scale.len().saturating_sub(1)))
            .copied()
            .unwrap_or(1.0);
        let Some(iid) = ItemId::from_u32(db.alloc_id("items")) else {
            continue;
        };
        let iid_s = iid.to_string();
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid_s.clone(),
                template_id: Some(picked.id.clone()),
                name: Some(picked.name.clone()),
                name_en: (!picked.name_en.is_empty()).then(|| picked.name_en.clone()),
                kind: Some("talisman".to_owned()),
                owner_id: Some(rec.id.clone()),
                element: (!picked.element.is_empty()).then(|| picked.element.clone()),
                tier: Some(pouch_tier),
                qty: Some(pouch_qty as f64),
                value: Some((base_val * mult).round().max(1.0)),
                ..ItemRecord::default()
            },
        );
        pouch_ids.push(Value::String(iid_s));
    }
    if !pouch_ids.is_empty() {
        rec.talisman_pouch = Some(Value::Array(pouch_ids));
    }
}
